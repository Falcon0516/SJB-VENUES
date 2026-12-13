"""Integration test for media presign -> MinIO upload -> worker variant processing -> HTTP read."""

import io
import json
from collections.abc import AsyncIterator
from pathlib import Path

import httpx
import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.adapters.storage import S3StorageAdapter
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.models.venues import VenueMedia
from app.core.redis import get_redis
from app.main import create_app
from app.modules.media.seeder import seed_media_from_manifest
from app.modules.media.tasks import process_venue_media_record
from scripts.seed_catalog import run_seed_catalog
from tests.conftest import FakeAdapterBundle


@pytest.fixture
def minio_settings(test_settings: Settings) -> Settings:
    # Inside Docker Compose, MinIO is reachable on http://minio:9000
    return test_settings.model_copy(
        update={
            "s3_endpoint": "http://minio:9000",
            "s3_public_endpoint": "http://minio:9000",
            "cdn_base_url": "http://minio:9000/public-media",
        }
    )


@pytest.fixture
async def minio_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    minio_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> AsyncIterator[tuple[AsyncClient, AdapterRegistry, Settings]]:
    real_storage = S3StorageAdapter(minio_settings)
    if not await real_storage.ping():
        pytest.skip("MinIO container is not reachable")

    adapters = AdapterRegistry(
        auth=fake_adapters.auth,
        payment=fake_adapters.payment,
        sms=fake_adapters.sms,
        email=fake_adapters.email,
        storage=real_storage,
        push=fake_adapters.push,
        llm=fake_adapters.llm,
    )
    app = create_app(minio_settings)

    async def _db() -> AsyncIterator[AsyncSession]:
        yield seeded_db

    async def _redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _db
    app.dependency_overrides[get_redis] = _redis
    app.dependency_overrides[get_settings] = lambda: minio_settings
    app.dependency_overrides[get_adapters] = lambda: adapters

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver") as c:
        yield c, adapters, minio_settings


async def test_real_minio_presign_upload_worker_variants_and_reorder(
    minio_client: tuple[AsyncClient, AdapterRegistry, Settings],
    seeded_db: AsyncSession,
) -> None:
    client, adapters, cfg = minio_client
    await run_seed_catalog(seeded_db)

    login = await client.post(
        "/api/v1/staff/auth/login",
        json={"email": "principal@sjbit.edu.in", "password": "SjbPrincipal@2026!"},
    )
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    headers = {"Authorization": f"Bearer {verify.json()['access_token']}"}

    aud = (await client.get("/api/v1/venues/main-auditorium")).json()
    venue_id = aud["id"]

    # Create a real 1600x1066 PNG with EXIF comment
    img = Image.new("RGB", (1600, 1066), (176, 141, 87))
    exif = Image.Exif()
    exif[0x010E] = "MinIO EXIF Test"
    buf = io.BytesIO()
    img.save(buf, format="JPEG", exif=exif.tobytes(), quality=85)
    raw_jpeg = buf.getvalue()

    presign = await client.post(
        "/api/v1/admin/media/presign",
        json={
            "filename": "auditorium_fixture.jpg",
            "mime": "image/jpeg",
            "size_bytes": len(raw_jpeg),
            "purpose": "venue_photo",
        },
        headers=headers,
    )
    assert presign.status_code == 200
    put_url = presign.json()["upload_url"]
    skey = presign.json()["storage_key"]

    # Upload directly to MinIO using the SigV4 presigned PUT URL
    async with httpx.AsyncClient() as minio_http:
        put_res = await minio_http.put(
            put_url, content=raw_jpeg, headers={"Content-Type": "image/jpeg"}
        )
        assert put_res.status_code in (200, 204)

    # Complete upload -> enqueues processing
    comp = await client.post(
        f"/api/v1/admin/venues/{venue_id}/media",
        json={
            "storage_key": skey,
            "kind": "photo",
            "caption": "Main stage",
            "alt_text": "Stage alt",
            "is_cover": True,
            "process_sync": False,
        },
        headers=headers,
    )
    assert comp.status_code == 201
    media_id = comp.json()["id"]
    assert comp.json()["status"] == "processing"

    # Run the worker media processor against MinIO
    media_row = (
        await seeded_db.execute(select(VenueMedia).where(VenueMedia.id == media_id))
    ).scalar_one()
    await process_venue_media_record(
        seeded_db, media=media_row, adapters=adapters, settings=cfg
    )
    await seeded_db.commit()

    assert media_row.blurhash is not None
    assert media_row.url_variants["status"] == "ready"
    async with httpx.AsyncClient() as minio_http:
        for variant_name in ("thumb", "card", "hero", "full"):
            var_url = media_row.url_variants[variant_name]
            get_res = await minio_http.get(var_url)
            assert get_res.status_code == 200
            assert b"MinIO EXIF Test" not in get_res.content

    # Upload a second photo synchronously and test reorder + cover + delete
    presign2 = await client.post(
        "/api/v1/admin/media/presign",
        json={"filename": "second.jpg", "mime": "image/jpeg", "size_bytes": len(raw_jpeg)},
        headers=headers,
    )
    async with httpx.AsyncClient() as minio_http:
        await minio_http.put(
            presign2.json()["upload_url"],
            content=raw_jpeg,
            headers={"Content-Type": "image/jpeg"},
        )
    comp2 = await client.post(
        f"/api/v1/admin/venues/{venue_id}/media",
        json={"storage_key": presign2.json()["storage_key"], "kind": "photo", "process_sync": True},
        headers=headers,
    )
    assert comp2.status_code == 201
    media2_id = comp2.json()["id"]

    reordered = await client.put(
        f"/api/v1/admin/venues/{venue_id}/media/reorder",
        json={"media_ids": [media2_id, media_id]},
        headers=headers,
    )
    assert reordered.status_code == 200
    assert [m["id"] for m in reordered.json()] == [media2_id, media_id]

    cov = await client.post(
        f"/api/v1/admin/venues/{venue_id}/media/{media2_id}/cover", headers=headers
    )
    assert cov.status_code == 200
    assert cov.json()["is_cover"] is True

    deleted = await client.delete(
        f"/api/v1/admin/venues/{venue_id}/media/{media_id}", headers=headers
    )
    assert deleted.status_code == 200


async def test_seed_media_from_manifest_with_minio(
    minio_client: tuple[AsyncClient, AdapterRegistry, Settings],
    seeded_db: AsyncSession,
    tmp_path: Path,
) -> None:
    _client, adapters, cfg = minio_client
    await run_seed_catalog(seeded_db)

    # Create temporary fixture manifest with 1 venue image and 1 addon image
    venues_dir = tmp_path / "venues"
    addons_dir = tmp_path / "addons"
    venues_dir.mkdir()
    addons_dir.mkdir()

    v_img = Image.new("RGB", (1400, 933), (20, 35, 60))
    v_img.save(venues_dir / "boardroom_01.webp", format="WEBP")
    a_img = Image.new("RGB", (1200, 1200), (176, 141, 87))
    a_img.save(addons_dir / "chairs.webp", format="WEBP")

    manifest = {
        "version": 1,
        "venues": [
            {
                "asset_id": "boardroom_01",
                "venue_slug": "board-room",
                "kind": "photo",
                "sort_order": 0,
                "is_cover": True,
                "caption": "Board Room",
                "alt_text": "Board Room alt",
                "full": {"path": "venues/boardroom_01.webp"},
            }
        ],
        "addons": [
            {
                "asset_id": "chairs",
                "addon_slug": "chairs",
                "alt_text": "Chairs",
                "full": {"path": "addons/chairs.webp"},
            }
        ],
    }
    (tmp_path / "manifest.json").write_text(json.dumps(manifest))

    stats1 = await seed_media_from_manifest(
        seeded_db, storage=adapters.storage, settings=cfg, assets_dir=tmp_path
    )
    assert stats1 == {"venues_uploaded": 1, "addons_uploaded": 1}

    # Idempotent re-run skips already seeded items
    stats2 = await seed_media_from_manifest(
        seeded_db, storage=adapters.storage, settings=cfg, assets_dir=tmp_path
    )
    assert stats2 == {"venues_uploaded": 0, "addons_uploaded": 0}

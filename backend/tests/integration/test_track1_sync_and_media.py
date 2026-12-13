"""Integration tests for Track 1: multipart media upload, venue/catalog/CMS sync, and invoice branding."""

import io
import uuid
from datetime import UTC, datetime, timedelta

from httpx import AsyncClient
from PIL import Image
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.enums import ErrorCode
from app.core.models.venues import Addon, Facility
from app.core.publishing import EntityPublishingService, entity_storage_key
from app.modules.invoices.renderer import extract_pdf_text
from app.modules.invoices.service import build_preview_sample_data, render_preview_raw
from app.modules.invoices.template_schema import DEFAULT_INVOICE_TEMPLATE_DICT
from scripts.seed_catalog import run_seed_catalog
from tests.conftest import FakeAdapterBundle


async def _staff_headers(client: AsyncClient, email: str = "super@sjbit.edu.in", password: str = "SjbSuper@2026!") -> dict[str, str]:
    login = await client.post(
        "/api/v1/staff/auth/login", json={"email": email, "password": password}
    )
    assert login.status_code == 200
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200
    return {"Authorization": f"Bearer {verify.json()['access_token']}"}


def _make_jpeg_bytes(width: int = 1400, height: int = 900) -> bytes:
    img = Image.new("RGB", (width, height), (20, 35, 60))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=85)
    return buf.getvalue()


async def test_admin_media_upload_presign_validation_and_cleanup(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    await run_seed_catalog(seeded_db)
    headers = await _staff_headers(api_client)

    aud = (await api_client.get("/api/v1/venues/main-auditorium")).json()
    venue_id = aud["id"]
    addon_id = aud["addons"][0]["id"]

    # 1. presign_upload normalizes image/jpg -> image/jpeg and allows SVG on logo
    jpg_presign = await api_client.post(
        "/api/v1/admin/media/presign",
        json={"filename": "photo.jpg", "mime": "image/jpg", "size_bytes": 14 * 1024 * 1024, "purpose": "venue_photo"},
        headers=headers,
    )
    assert jpg_presign.status_code == 200
    assert jpg_presign.json()["headers"]["Content-Type"] == "image/jpeg"

    svg_presign = await api_client.post(
        "/api/v1/admin/media/presign",
        json={"filename": "brand.svg", "mime": "image/svg+xml", "size_bytes": 2048, "purpose": "logo"},
        headers=headers,
    )
    assert svg_presign.status_code == 200

    # 2. Validation failure on <1200px image deletes leaked object and returns descriptive message
    small_key = "uploads/venue_photo/small-test.jpg"
    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_bucket,
        key=small_key,
        data=_make_jpeg_bytes(600, 400),
        content_type="image/jpeg",
    )
    bad_venue_media = await api_client.post(
        f"/api/v1/admin/venues/{venue_id}/media",
        json={"storage_key": small_key, "kind": "photo"},
        headers=headers,
    )
    assert bad_venue_media.status_code == 422
    assert "Image too small (minimum 1200px long edge)" in bad_venue_media.json()["message"]
    assert (test_settings.s3_bucket, small_key) not in fake_adapters.storage.objects

    # 3. Missing addon photo storage_key returns 422 UPLOAD_INVALID (not 500)
    missing_addon = await api_client.post(
        f"/api/v1/admin/addons/{addon_id}/photo",
        json={"storage_key": "uploads/addon_photo/does-not-exist.jpg"},
        headers=headers,
    )
    assert missing_addon.status_code == 422
    assert missing_addon.json()["code"] == ErrorCode.UPLOAD_INVALID

    # 4. Single-hop POST /admin/media/upload for venue photo creates VenueMedia & cleans up on delete
    up_venue = await api_client.post(
        "/api/v1/admin/media/upload",
        data={
            "purpose": "venue_photo",
            "venue_id": venue_id,
            "kind": "photo",
            "caption": "Stage panoramic",
            "alt_text": "Stage view",
            "is_cover": "true",
        },
        files={"file": ("stage.jpg", _make_jpeg_bytes(1400, 900), "image/jpg")},
        headers=headers,
    )
    assert up_venue.status_code == 200, up_venue.text
    v_body = up_venue.json()
    assert v_body["public_url"] == v_body["url"]
    assert v_body["venue_media"] is not None
    assert v_body["venue_media"]["is_cover"] is True
    assert set(v_body["url_variants"]).issuperset({"thumb", "card", "hero", "full"})
    media_id = v_body["venue_media"]["id"]
    stored_key = v_body["storage_key"]
    assert (test_settings.s3_bucket, stored_key) in fake_adapters.storage.objects

    del_resp = await api_client.delete(
        f"/api/v1/admin/venues/{venue_id}/media/{media_id}",
        headers=headers,
    )
    assert del_resp.status_code == 200
    assert (test_settings.s3_bucket, stored_key) not in fake_adapters.storage.objects

    # 5. Single-hop POST /admin/media/upload for addon updates Addon.photo_url & syncs _entity:addon:{id}
    up_addon = await api_client.post(
        "/api/v1/admin/media/upload",
        data={"purpose": "addon_photo", "addon_id": addon_id, "alt_text": "Chair photo"},
        files={"file": ("addon.jpg", _make_jpeg_bytes(600, 600), "image/jpeg")},
        headers=headers,
    )
    assert up_addon.status_code == 200, up_addon.text
    a_body = up_addon.json()
    assert a_body["public_url"]

    addon_row = (await seeded_db.execute(select(Addon).where(Addon.id == uuid.UUID(addon_id)))).scalar_one()
    assert addon_row.photo_url is not None
    pub_addon_block = await EntityPublishingService.get_published_row(
        seeded_db, entity_storage_key("addon", addon_id)
    )
    if pub_addon_block is not None:
        assert pub_addon_block.content["photo_url"] == addon_row.photo_url

    # 6. Single-hop SVG logo upload sanitizes script tags
    up_svg = await api_client.post(
        "/api/v1/admin/media/upload",
        data={"purpose": "logo"},
        files={
            "file": (
                "logo.svg",
                b'<svg viewBox="0 0 24 24"><script>alert(1)</script><circle cx="12" cy="12" r="10"/></svg>',
                "image/svg+xml",
            )
        },
        headers=headers,
    )
    assert up_svg.status_code == 200, up_svg.text
    svg_key = up_svg.json()["storage_key"]
    saved_svg = fake_adapters.storage.objects[(test_settings.s3_bucket, svg_key)][0]
    assert b"<script>" not in saved_svg


async def test_venue_patch_syncs_entity_snapshot_invalidates_cache_and_exposes_draft_state(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    headers = await _staff_headers(api_client)

    # Warm public cache
    warm = await api_client.get("/api/v1/venues/main-auditorium")
    assert warm.status_code == 200
    venue_id = warm.json()["id"]

    # PATCH /admin/venues/{id} updates description, rules_text, seating_layouts, video_url, tour_360_url
    patch_resp = await api_client.patch(
        f"/api/v1/admin/venues/{venue_id}",
        json={
            "description": "<p>Refreshed auditorium acoustics and seating.</p>",
            "rules_text": "<p>No outside catering allowed.</p>",
            "seating_layouts": {"theatre": 1000, "banquet": 400},
            "video_url": "https://cdn.example.com/auditorium.mp4",
            "tour_360_url": "https://cdn.example.com/tour360",
        },
        headers=headers,
    )
    assert patch_resp.status_code == 200, patch_resp.text
    patched = patch_resp.json()
    assert patched["seating_layouts"] == {"theatre": 1000, "banquet": 400}
    assert patched["video_url"] == "https://cdn.example.com/auditorium.mp4"
    assert patched["tour_360_url"] == "https://cdn.example.com/tour360"

    # Public GET /venues/{slug} immediately reflects updates (cache invalidated & _entity:venue:{id} synced)
    public_after = await api_client.get("/api/v1/venues/main-auditorium")
    assert public_after.status_code == 200
    pub_json = public_after.json()
    assert "Refreshed auditorium acoustics" in pub_json["description"]
    assert "No outside catering allowed" in (pub_json["rules_text"] or "")
    assert pub_json["seating_layouts"] == {"theatre": 1000, "banquet": 400}
    assert pub_json["video_url"] == "https://cdn.example.com/auditorium.mp4"
    assert pub_json["tour_360_url"] == "https://cdn.example.com/tour360"

    pub_block = await EntityPublishingService.get_published_row(
        seeded_db, entity_storage_key("venue", venue_id)
    )
    assert pub_block is not None
    assert "Refreshed auditorium acoustics" in pub_block.content["description"]

    # Pending draft exposes has_pending_draft + pending_draft_content + hydrated addons & facilities on /admin/venues
    draft_resp = await api_client.put(
        f"/api/v1/admin/venues/{venue_id}/draft",
        json={"name": "Main Auditorium (Draft Preview)"},
        headers=headers,
    )
    assert draft_resp.status_code == 200

    admin_detail = await api_client.get(f"/api/v1/admin/venues/{venue_id}", headers=headers)
    assert admin_detail.status_code == 200
    detail_json = admin_detail.json()
    assert detail_json["has_pending_draft"] is True
    assert detail_json["pending_draft_content"]["name"] == "Main Auditorium (Draft Preview)"
    assert len(detail_json["addons"]) >= 1
    assert len(detail_json["facilities"]) >= 1

    admin_list = await api_client.get("/api/v1/admin/venues", headers=headers)
    assert admin_list.status_code == 200
    aud_row = next(v for v in admin_list.json() if v["id"] == venue_id)
    assert aud_row["has_pending_draft"] is True
    assert aud_row["pending_draft_content"]["name"] == "Main Auditorium (Draft Preview)"


async def test_admin_cms_returns_populated_content_and_preserves_structured_keys(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    headers = await _staff_headers(api_client)

    # 1. GET /admin/cms returns content, title, body_html without N+1 calls
    cms_list = await api_client.get("/api/v1/admin/cms", headers=headers)
    assert cms_list.status_code == 200
    by_key = {item["key"]: item for item in cms_list.json()}
    assert "terms" in by_key
    assert by_key["terms"]["title"]
    assert by_key["terms"]["body_html"]
    assert by_key["terms"]["content"]["body_html"] == by_key["terms"]["body_html"]
    assert "groups" in by_key["faqs"]["content"]
    assert "items" in by_key["banners"]["content"]

    # 2. Save draft with unsafe script in terms body_html -> sanitized cleanly
    terms_draft = await api_client.put(
        "/api/v1/admin/cms/terms/draft",
        json={
            "content": {
                "title": "Updated Campus Terms",
                "body_html": "<p>Clean clause.</p><script>alert(1)</script>",
            }
        },
        headers=headers,
    )
    assert terms_draft.status_code == 200
    assert "<script>" not in terms_draft.json()["preview"]["content"]["body_html"]

    # GET /admin/cms reflects pending draft_content in content while pending
    cms_with_draft = await api_client.get("/api/v1/admin/cms", headers=headers)
    terms_summary = next(i for i in cms_with_draft.json() if i["key"] == "terms")
    assert terms_summary["has_pending_draft"] is True
    assert terms_summary["draft_content"]["title"] == "Updated Campus Terms"
    assert terms_summary["content"]["title"] == "Updated Campus Terms"

    # 3. FAQ groups & Banner items preserved on draft save + publish
    faq_groups = [{"title": "General", "items": [{"q": "Q1?", "a": "A1."}]}]
    faq_draft = await api_client.put(
        "/api/v1/admin/cms/faqs/draft",
        json={"content": {"groups": faq_groups}},
        headers=headers,
    )
    assert faq_draft.status_code == 200
    assert faq_draft.json()["preview"]["content"]["groups"] == faq_groups

    faq_pub = await api_client.post(
        "/api/v1/admin/cms/faqs/publish",
        json={"confirmation_token": faq_draft.json()["confirmation_token"]},
        headers=headers,
    )
    assert faq_pub.status_code == 200
    public_faqs = await api_client.get("/api/v1/content/faqs")
    assert public_faqs.status_code == 200
    assert public_faqs.json()["content"]["groups"] == faq_groups


async def test_invoice_branding_logo_and_signature_data_uri_embedding(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    redis_client,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    headers = await _staff_headers(api_client)
    # Upload valid PNG logo into storage and set branding.logo_url
    png_buf = io.BytesIO()
    Image.new("RGBA", (160, 64), (15, 34, 56, 255)).save(png_buf, format="PNG")
    logo_key = "media/logo/test-inst-logo.png"
    logo_url = await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_bucket,
        key=logo_key,
        data=png_buf.getvalue(),
        content_type="image/png",
    )

    upd = await api_client.put(
        "/api/v1/admin/branding",
        json={"value": {"logo_url": logo_url}},
        headers=headers,
    )
    assert upd.status_code == 200

    # Set signature image_media_id to both a valid key and verify missing object never breaks PDF
    defn = dict(DEFAULT_INVOICE_TEMPLATE_DICT)
    sig_key = "media/signature/test-sig.png"
    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_bucket,
        key=sig_key,
        data=png_buf.getvalue(),
        content_type="image/png",
    )
    defn["sections"] = [
        ({**s, "image_media_id": sig_key} if s["type"] == "signature" else s)
        for s in defn["sections"]
    ]

    sample_data = await build_preview_sample_data(
        seeded_db, redis_client, test_settings, fake_adapters.registry, defn
    )
    assert sample_data["institution"]["logo_data_uri"].startswith("data:image/png;base64,")
    assert sample_data["signature_data_uri"].startswith("data:image/png;base64,")

    pdf_bytes, mime = render_preview_raw(defn, output_format="pdf", sample_data=sample_data)
    assert mime == "application/pdf"
    assert pdf_bytes.startswith(b"%PDF-")
    assert "SJB/2026-27/00001" in extract_pdf_text(pdf_bytes)

    # Missing object never breaks invoice rendering
    defn_missing = dict(DEFAULT_INVOICE_TEMPLATE_DICT)
    defn_missing["sections"] = [
        ({**s, "image_media_id": "media/signature/missing.png"} if s["type"] == "signature" else s)
        for s in defn_missing["sections"]
    ]
    await api_client.put(
        "/api/v1/admin/branding",
        json={"value": {"logo_url": "http://localhost:9000/public-media/media/logo/missing.png"}},
        headers=headers,
    )
    sample_missing = await build_preview_sample_data(
        seeded_db, redis_client, test_settings, fake_adapters.registry, defn_missing
    )
    assert "logo_data_uri" not in sample_missing["institution"]
    assert "signature_data_uri" not in sample_missing
    pdf_missing, _ = render_preview_raw(defn_missing, output_format="pdf", sample_data=sample_missing)
    assert pdf_missing.startswith(b"%PDF-")


async def test_venue_detail_cover_media_delete_promotes_cover_and_disables_http_cache(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    headers = await _staff_headers(api_client)

    csc_res = await api_client.get("/api/v1/venues/csc-seminar-hall")
    assert csc_res.status_code == 200
    assert "no-store" in csc_res.headers.get("cache-control", "")
    venue_id = csc_res.json()["id"]

    # Upload 2 photos: photo_1 (cover) and photo_2 (non-cover)
    png_1 = io.BytesIO()
    Image.new("RGB", (1280, 720), (30, 50, 80)).save(png_1, format="PNG")
    png_2 = io.BytesIO()
    Image.new("RGB", (1280, 720), (90, 60, 40)).save(png_2, format="PNG")

    up1 = await api_client.post(
        "/api/v1/admin/media/upload",
        data={"purpose": "venue_photo", "venue_id": venue_id, "is_cover": "true", "caption": "Old cover"},
        files={"file": ("old_cover.png", png_1.getvalue(), "image/png")},
        headers=headers,
    )
    assert up1.status_code == 200, up1.text
    id1 = up1.json()["venue_media"]["id"]

    up2 = await api_client.post(
        "/api/v1/admin/media/upload",
        data={"purpose": "venue_photo", "venue_id": venue_id, "is_cover": "false", "caption": "New workshop"},
        files={"file": ("workshop.png", png_2.getvalue(), "image/png")},
        headers=headers,
    )
    assert up2.status_code == 200, up2.text
    id2 = up2.json()["venue_media"]["id"]

    detail_before = await api_client.get("/api/v1/venues/csc-seminar-hall")
    assert detail_before.status_code == 200
    assert detail_before.json()["cover_media"]["id"] == id1
    assert detail_before.json()["media"][0]["id"] == id1

    # Delete the cover photo -> id1 must be gone completely and id2 promoted to cover
    del_resp = await api_client.delete(
        f"/api/v1/admin/venues/{venue_id}/media/{id1}",
        headers=headers,
    )
    assert del_resp.status_code == 200, del_resp.text

    detail_after = await api_client.get("/api/v1/venues/csc-seminar-hall")
    assert detail_after.status_code == 200
    after_ids = [m["id"] for m in detail_after.json()["media"]]
    assert id1 not in after_ids
    assert detail_after.json()["cover_media"]["id"] == id2
    assert detail_after.json()["media"][0]["id"] == id2

    list_after = await api_client.get("/api/v1/venues")
    assert list_after.status_code == 200
    csc_summary = next(v for v in list_after.json()["items"] if v["slug"] == "csc-seminar-hall")
    assert csc_summary["cover_media"]["id"] == id2


async def test_renter_profile_media_min_dimensions_and_renter_type_update(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    _ = seeded_db
    otp_req = await api_client.post(
        "/api/v1/auth/email/request-otp",
        json={"email": "akshay.test@example.com"},
    )
    assert otp_req.status_code == 200

    # Verify with email directly via dev OTP helper? Use seed renter user via login
    login_resp = await api_client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    assert login_resp.status_code == 200, login_resp.text
    token = login_resp.json()["access_token"]
    renter_headers = {"Authorization": f"Bearer {token}"}

    # Upload a compact 96x96 profile photo and 160x160 banner (previously rejected under 128/320)
    small_avatar = io.BytesIO()
    Image.new("RGBA", (96, 96), (20, 40, 80, 255)).save(small_avatar, format="PNG")
    up_avatar = await api_client.post(
        "/api/v1/me/media/upload",
        data={"purpose": "profile_photo"},
        files={"file": ("avatar.png", small_avatar.getvalue(), "image/png")},
        headers=renter_headers,
    )
    assert up_avatar.status_code == 200, up_avatar.text

    small_banner = io.BytesIO()
    Image.new("RGBA", (160, 120), (40, 80, 120, 255)).save(small_banner, format="PNG")
    up_banner = await api_client.post(
        "/api/v1/me/media/upload",
        data={"purpose": "institution_banner"},
        files={"file": ("banner.png", small_banner.getvalue(), "image/png")},
        headers=renter_headers,
    )
    assert up_banner.status_code == 200, up_banner.text

    patch_resp = await api_client.patch(
        "/api/v1/me/profile",
        json={
            "renter_type": "external_individual",
            "organisation": "Akshay Robotics Lab",
            "profession": "Founder",
            "extra": {"website_url": "https://akshay.example.org"},
        },
        headers=renter_headers,
    )
    assert patch_resp.status_code == 200, patch_resp.text
    prof = patch_resp.json()
    assert prof["renter_type"] == "external_individual"
    assert prof["organisation"] == "Akshay Robotics Lab"
    assert prof["profession"] == "Founder"
    assert prof["extra"]["website_url"] == "https://akshay.example.org"


async def test_create_venue_initializes_pricing_catalogue_publishing_and_syncs_public(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    await run_seed_catalog(seeded_db)
    headers = await _staff_headers(api_client)

    fac_row = (await seeded_db.execute(select(Facility).limit(1))).scalar_one()
    addon_row = (await seeded_db.execute(select(Addon).limit(1))).scalar_one()

    create_resp = await api_client.post(
        "/api/v1/admin/venues",
        json={
            "name": "ECE Department Venue",
            "category": "seminar_hall",
            "description": "<p>Electronics and Communication flagship auditorium-grade hall.</p>",
            "capacity": 220,
            "location_text": "ECE Block, 1st Floor, SJBIT Campus",
            "booking_mode": "instant",
            "status": "active",
            "buffer_minutes": 30,
            "min_lead_hours": 12,
            "max_advance_days": 60,
            "max_duration_hours": 12,
            "tags": ["ece", "seminar", "ac"],
            "rules_text": "<p>Clean up whiteboards after use.</p>",
            "cleaning_fee_paise": 40_000,
            "seating_layouts": {"theatre": 220, "classroom": 130},
            "department_code": "ECE",
            "hod_name": "Dr. Kavitha Rao",
            "hod_phone": "+91 98450 55566",
            "hod_email": "hod.ece@sjbit.edu.in",
            "facility_ids": [str(fac_row.id)],
            "addon_ids": [str(addon_row.id)],
            "hourly_paise": 250_000,
            "half_day_paise": 900_000,
            "full_day_paise": 1_600_000,
            "publish_immediately": True,
        },
        headers=headers,
    )
    assert create_resp.status_code == 201, create_resp.text
    created = create_resp.json()
    venue_id = created["id"]
    slug = created["slug"]
    assert slug == "ece-department-venue"
    assert created["department_code"] == "ECE"
    assert created["hod_name"] == "Dr. Kavitha Rao"
    assert len(created["facilities"]) == 1
    assert len(created["addons"]) == 1
    assert {rc["renter_category"] for rc in created["rate_cards"]} == {
        "external_organisation",
        "external_individual",
        "internal",
    }

    # Upload live cover photo via multipart upload and mark as cover
    up = await api_client.post(
        "/api/v1/admin/media/upload",
        data={"purpose": "venue_photo"},
        files={"file": ("ece-hall.jpg", _make_jpeg_bytes(1200, 800), "image/jpeg")},
        headers=headers,
    )
    assert up.status_code == 200, up.text
    add_media = await api_client.post(
        f"/api/v1/admin/venues/{venue_id}/media",
        json={
            "storage_key": up.json()["storage_key"],
            "kind": "photo",
            "is_cover": True,
            "process_sync": True,
        },
        headers=headers,
    )
    assert add_media.status_code == 201, add_media.text
    media_id = add_media.json()["id"]

    # Immediate reflection in public list + detail + pricing quote + rate cards + customiser
    pub_list = await api_client.get("/api/v1/venues?limit=100")
    assert pub_list.status_code == 200
    found_summary = next(
        (v for v in pub_list.json()["items"] if v["id"] == venue_id), None
    )
    assert found_summary is not None
    assert found_summary["cover_media"]["id"] == media_id
    assert found_summary["starting_price_paise"] > 0

    pub_detail = await api_client.get(f"/api/v1/venues/{slug}")
    assert pub_detail.status_code == 200
    assert pub_detail.json()["seating_layouts"] == {"theatre": 220, "classroom": 130}

    rate_cards = await api_client.get("/api/v1/admin/pricing/rate-cards", headers=headers)
    assert rate_cards.status_code == 200
    assert any(rc["venue_id"] == venue_id for rc in rate_cards.json())

    start_at = (datetime.now(UTC) + timedelta(days=10)).replace(
        hour=4, minute=0, second=0, microsecond=0
    )
    quote_resp = await api_client.post(
        "/api/v1/pricing/quote",
        json={
            "venue_id": venue_id,
            "renter_category": "external_organisation",
            "starts_at": start_at.isoformat(),
            "ends_at": (start_at + timedelta(hours=3)).isoformat(),
        },
    )
    assert quote_resp.status_code == 200, quote_resp.text
    assert quote_resp.json()["total_paise"] > 0

    rec_resp = await api_client.post(
        "/api/v1/customiser/recommend",
        json={
            "answers": {
                "attendees": 200,
                "duration_hours": 3,
                "event_type": "seminar",
            }
        },
    )
    assert rec_resp.status_code == 200, rec_resp.text
    assert any(r["venue"]["id"] == venue_id for r in rec_resp.json()["results"])

    # Auto-disambiguate slug when creating another hall with the same name and no explicit slug
    second_resp = await api_client.post(
        "/api/v1/admin/venues",
        json={
            "name": "ECE Department Venue",
            "category": "seminar_hall",
            "description": "<p>Second wing seminar room.</p>",
            "capacity": 80,
            "location_text": "ECE Block, 2nd Floor",
            "booking_mode": "request",
        },
        headers=headers,
    )
    assert second_resp.status_code == 201, second_resp.text
    assert second_resp.json()["slug"] == "ece-department-venue-2"
    assert second_resp.json()["approval_policy_id"] is not None

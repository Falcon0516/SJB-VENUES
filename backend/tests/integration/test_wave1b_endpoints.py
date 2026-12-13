"""Integration tests for Wave 1B: Tailscale dual-host media proxy, profile/media, document vault, invoice PDF, and add-on stock."""

import io
import uuid
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import pytest
from httpx import AsyncClient
from PIL import Image
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.enums import BookingStatus, ErrorCode, InvoiceKind, PaymentMethod, PaymentStatus
from app.core.models.auth import User
from app.core.models.bookings import Booking
from app.core.models.content import Document
from app.core.models.payments import Invoice, Payment
from app.core.models.venues import Addon, Venue, VenueAddon, VenueMedia
from app.core.time import build_pg_tstzrange
from scripts.seed_catalog import run_seed_catalog
from tests.conftest import FakeAdapterBundle

IST = ZoneInfo("Asia/Kolkata")


def _make_webp_bytes(width: int = 800, height: int = 600, color: tuple[int, int, int] = (20, 40, 70)) -> bytes:
    img = Image.new("RGB", (width, height), color)
    buf = io.BytesIO()
    img.save(buf, format="WEBP", quality=85)
    return buf.getvalue()


async def _renter_headers(
    client: AsyncClient, email: str = "renter.org@example.com"
) -> dict[str, str]:
    resp = await client.post(
        "/api/v1/auth/login", json={"identifier": email, "password": "SjbRenter@2026!"}
    )
    assert resp.status_code == 200
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


async def _staff_headers(
    client: AsyncClient, email: str = "principal@sjbit.edu.in", password: str = "SjbPrincipal@2026!"
) -> dict[str, str]:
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


def test_tailscale_settings_defaults(monkeypatch: pytest.MonkeyPatch) -> None:
    for var in ("PUBLIC_BASE_URL", "S3_PUBLIC_ENDPOINT", "CDN_BASE_URL", "ALLOWED_ORIGINS"):
        monkeypatch.delenv(var, raising=False)
    s = Settings(_env_file=None)
    assert s.public_base_url == "http://100.91.58.36:8000"
    assert s.s3_public_endpoint == "http://100.91.58.36:9000"
    assert s.cdn_base_url == "http://100.91.58.36:9000/public-media"
    assert "http://100.91.58.36:8080" in s.allowed_origins
    assert "http://localhost:8080" in s.allowed_origins


async def test_dual_host_media_proxy_rewrite_addon_stock_and_signature_presign(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    await run_seed_catalog(seeded_db)

    # Seed public media for main-auditorium and photo_url on an addon
    venue = (
        await seeded_db.execute(select(Venue).where(Venue.slug == "main-auditorium"))
    ).scalar_one()
    media_key = "media/venues/test/hero_dual.webp"
    webp_bytes = _make_webp_bytes(1200, 800)
    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_bucket,
        key=media_key,
        data=webp_bytes,
        content_type="image/webp",
    )
    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_private_bucket,
        key="secret/private.pdf",
        data=b"%PDF-1.4 secret",
        content_type="application/pdf",
    )

    vm = VenueMedia(
        venue_id=venue.id,
        storage_key="seed/sources/test.webp",
        url_variants={
            "status": "ready",
            "hero": f"http://localhost:9000/public-media/{media_key}",
            "card": f"http://100.91.58.36:9000/public-media/{media_key}",
        },
        sort_order=0,
        is_cover=True,
        kind="photo",
    )
    seeded_db.add(vm)

    addon_row = (
        await seeded_db.execute(
            select(Addon)
            .join(VenueAddon, VenueAddon.addon_id == Addon.id)
            .where(VenueAddon.venue_id == venue.id)
            .limit(1)
        )
    ).scalar_one()
    addon_row.photo_url = f"http://localhost:9000/public-media/{media_key}"
    await seeded_db.commit()

    # 1. Request via Tailscale Host -> rewritten to 100.91.58.36:8000/api/v1/public-media/...
    tail_resp = await api_client.get(
        "/api/v1/venues/main-auditorium",
        headers={"Host": "100.91.58.36:8000"},
    )
    assert tail_resp.status_code == 200
    assert tail_resp.headers["content-type"].startswith("application/json")
    tail_data = tail_resp.json()
    assert (
        tail_data["media"][0]["url_variants"]["hero"]
        == f"http://100.91.58.36:8000/api/v1/public-media/{media_key}"
    )
    assert (
        tail_data["media"][0]["url_variants"]["card"]
        == f"http://100.91.58.36:8000/api/v1/public-media/{media_key}"
    )
    assert len(tail_data["addons"]) > 0
    matched_addon = next(a for a in tail_data["addons"] if a["id"] == str(addon_row.id))
    assert matched_addon["available_stock"] == addon_row.stock
    assert (
        matched_addon["photo_url"]
        == f"http://100.91.58.36:8000/api/v1/public-media/{media_key}"
    )

    # 2. Same Redis-cached response requested via localhost -> dynamically rewritten to localhost:8000!
    local_resp = await api_client.get(
        "/api/v1/venues/main-auditorium",
        headers={"Host": "localhost:8000"},
    )
    assert local_resp.status_code == 200
    assert local_resp.headers["content-type"].startswith("application/json")
    local_data = local_resp.json()

    # 2b. Category filtering is case/space-insensitive (e.g. Auditorium, Seminar hall)
    aud_resp = await api_client.get("/api/v1/venues?category=Auditorium")
    assert aud_resp.status_code == 200
    assert aud_resp.headers["content-type"].startswith("application/json")
    assert len(aud_resp.json()["items"]) == 1
    assert aud_resp.json()["items"][0]["slug"] == "main-auditorium"

    sem_resp = await api_client.get("/api/v1/venues?category=Seminar%20hall")
    assert sem_resp.status_code == 200
    assert len(sem_resp.json()["items"]) >= 1
    assert all(i["category"] == "seminar_hall" for i in sem_resp.json()["items"])

    # 2c. Ephemeral Chrome Flutter-Web localhost ports pass CORS preflight in local env
    cors_resp = await api_client.options(
        "/api/v1/staff/auth/login",
        headers={
            "Origin": "http://localhost:62226",
            "Access-Control-Request-Method": "POST",
            "Access-Control-Request-Headers": "content-type,authorization",
        },
    )
    assert cors_resp.status_code == 200
    assert cors_resp.headers.get("access-control-allow-origin") == "http://localhost:62226"
    assert (
        local_data["media"][0]["url_variants"]["hero"]
        == f"http://localhost:8000/api/v1/public-media/{media_key}"
    )

    # 3. Proxy route serves public media with Content-Type and Cache-Control
    proxy_ok = await api_client.get(f"/api/v1/public-media/{media_key}")
    assert proxy_ok.status_code == 200
    assert proxy_ok.content == webp_bytes
    assert proxy_ok.headers["content-type"].startswith("image/webp")
    assert "max-age=86400" in proxy_ok.headers["cache-control"]

    # 4. Path traversal & private bucket isolation
    assert (await api_client.get("/api/v1/public-media/..%2Fsecret/private.pdf")).status_code == 404
    assert (await api_client.get("/api/v1/public-media/secret/private.pdf")).status_code == 404

    # 5. Admin presign accepts signature purpose and preserves presigned upload_url query params
    staff_hdrs = await _staff_headers(api_client)
    sig_presign = await api_client.post(
        "/api/v1/admin/media/presign",
        json={
            "filename": "principal_sig.png",
            "mime": "image/png",
            "size_bytes": 12000,
            "purpose": "signature",
        },
        headers={**staff_hdrs, "Host": "100.91.58.36:8000"},
    )
    assert sig_presign.status_code == 200
    sig_json = sig_presign.json()
    assert "?sig=put" in sig_json["upload_url"]
    assert sig_json["public_url"].startswith("http://100.91.58.36:8000/api/v1/public-media/")


async def test_renter_profile_and_me_media_upload(
    api_client: AsyncClient,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    hdrs = await _renter_headers(api_client)

    # 1. GET /me/profile returns full profile
    get_res = await api_client.get("/api/v1/me/profile", headers=hdrs)
    assert get_res.status_code == 200
    prof = get_res.json()
    assert prof["email"] == "renter.org@example.com"
    assert prof["full_name"]

    # Set a notification preference first to prove PATCH /me/profile preserves reserved extra keys
    pref_res = await api_client.put(
        "/api/v1/me/notification-preferences",
        json={"quiet_hours_enabled": False, "muted_channels": ["sms"]},
        headers=hdrs,
    )
    assert pref_res.status_code == 200

    # 2. PATCH /me/profile validates GSTIN & updates profile + extra
    bad_gst = await api_client.patch(
        "/api/v1/me/profile",
        json={"gstin": "INVALIDGSTIN123"},
        headers=hdrs,
    )
    assert bad_gst.status_code == 422

    patch_res = await api_client.patch(
        "/api/v1/me/profile",
        json={
            "full_name": "Dr. Ananya Rao",
            "profession": "Event Convener",
            "organisation": "Karnataka Tech Guild",
            "org_description": "Annual engineering summit organiser",
            "gstin": "27AAPFU0939F1ZV",
            "billing_address": "MG Road, Bengaluru",
            "extra": {"designation": "Director"},
        },
        headers=hdrs,
    )
    assert patch_res.status_code == 200
    updated = patch_res.json()
    assert updated["full_name"] == "Dr. Ananya Rao"
    assert updated["gstin"] == "27AAPFU0939F1ZV"
    assert updated["billing_state_code"] == "27"
    assert updated["billing_state_name"] == "Maharashtra"
    assert updated["extra"]["designation"] == "Director"
    assert updated["extra"]["notification_preferences"]["muted_channels"] == ["sms"]

    # 3. Presign + complete profile_photo
    img_bytes = _make_webp_bytes(400, 400)
    pre = await api_client.post(
        "/api/v1/me/media/presign",
        json={
            "filename": "avatar.webp",
            "mime": "image/webp",
            "size_bytes": len(img_bytes),
            "purpose": "profile_photo",
        },
        headers=hdrs,
    )
    assert pre.status_code == 200
    skey = pre.json()["storage_key"]
    assert skey.startswith("users/")
    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_bucket,
        key=skey,
        data=img_bytes,
        content_type="image/webp",
    )

    comp = await api_client.post(
        "/api/v1/me/media/complete",
        json={"storage_key": skey, "purpose": "profile_photo"},
        headers=hdrs,
    )
    assert comp.status_code == 200
    assert comp.json()["purpose"] == "profile_photo"
    assert "/api/v1/public-media/" in comp.json()["url"]

    # Cross-user storage key rejected
    cross_comp = await api_client.post(
        "/api/v1/me/media/complete",
        json={"storage_key": f"users/{uuid.uuid4()}/profile_photo/other.webp", "purpose": "profile_photo"},
        headers=hdrs,
    )
    assert cross_comp.status_code == 403

    # 4. Direct multipart upload for institution_banner
    banner_bytes = _make_webp_bytes(800, 400, (176, 141, 87))
    up = await api_client.post(
        "/api/v1/me/media/upload",
        data={"purpose": "institution_banner"},
        files={"file": ("banner.webp", banner_bytes, "image/webp")},
        headers=hdrs,
    )
    assert up.status_code == 200
    assert up.json()["purpose"] == "institution_banner"

    final_prof = (await api_client.get("/api/v1/me/profile", headers=hdrs)).json()
    assert final_prof["photo_url"] == comp.json()["url"]
    assert final_prof["banner_url"] == up.json()["url"]


async def test_private_document_vault_booking_attachment_and_staff_verification(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    await run_seed_catalog(seeded_db)
    org_hdrs = await _renter_headers(api_client, "renter.org@example.com")
    ind_hdrs = await _renter_headers(api_client, "renter.person@example.com")
    staff_hdrs = await _staff_headers(api_client)

    # 1. Presign + register private document
    pdf_bytes = b"%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF\n"
    pre = await api_client.post(
        "/api/v1/me/documents/presign",
        json={
            "filename": "gst_cert.pdf",
            "mime": "application/pdf",
            "size_bytes": len(pdf_bytes),
            "kind": "gst_certificate",
        },
        headers=org_hdrs,
    )
    assert pre.status_code == 200
    pre_json = pre.json()
    assert pre_json["bucket"] == test_settings.s3_private_bucket
    assert pre_json["public_url"] is None
    assert pre_json["storage_key"].startswith("private-docs/users/")

    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_private_bucket,
        key=pre_json["storage_key"],
        data=pdf_bytes,
        content_type="application/pdf",
    )

    reg = await api_client.post(
        "/api/v1/me/documents",
        json={
            "storage_key": pre_json["storage_key"],
            "kind": "gst_certificate",
            "file_name": "gst_cert.pdf",
            "mime": "application/pdf",
            "size_bytes": len(pdf_bytes),
        },
        headers=org_hdrs,
    )
    assert reg.status_code == 201
    doc1 = reg.json()
    assert doc1["file_name"] == "gst_cert.pdf"
    assert doc1["verified"] is False
    assert doc1["status"] == "pending"
    assert f"/api/v1/me/documents/{doc1['id']}/download" in doc1["preview_url"]

    # 2. Direct single-hop multipart upload
    up = await api_client.post(
        "/api/v1/me/documents/upload",
        data={"kind": "id_proof"},
        files={"file": ("id_card.png", b"\x89PNG\r\n\x1a\nfake", "image/png")},
        headers=org_hdrs,
    )
    assert up.status_code == 201
    doc2 = up.json()

    # 3. List documents (owner only)
    list_org = await api_client.get("/api/v1/me/documents", headers=org_hdrs)
    assert list_org.status_code == 200
    assert {d["id"] for d in list_org.json()} == {doc1["id"], doc2["id"]}
    assert (await api_client.get("/api/v1/me/documents", headers=ind_hdrs)).json() == []

    # 4. Download permissions (owner + staff allowed, other renter 403)
    dl_owner = await api_client.get(f"/api/v1/me/documents/{doc1['id']}/download", headers=org_hdrs)
    assert dl_owner.status_code == 200
    assert dl_owner.content == pdf_bytes
    assert (
        await api_client.get(f"/api/v1/me/documents/{doc1['id']}/download", headers=ind_hdrs)
    ).status_code == 403

    # 5. Attach doc1 to a booking -> doc1 cannot be deleted, doc2 (unattached) can be deleted
    venue = (
        await seeded_db.execute(select(Venue).where(Venue.slug == "main-auditorium"))
    ).scalar_one()
    starts = (datetime.now(IST) + timedelta(days=10)).replace(
        hour=10, minute=0, second=0, microsecond=0
    )
    ends = starts + timedelta(hours=3)
    bk_res = await api_client.post(
        "/api/v1/bookings",
        json={
            "venue_id": str(venue.id),
            "starts_at": starts.isoformat(),
            "ends_at": ends.isoformat(),
            "attendees": 120,
            "event_details": {"title": "Doc Attachment Conf"},
            "document_ids": [doc1["id"]],
        },
        headers={**org_hdrs, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert bk_res.status_code == 201
    booking_id = bk_res.json()["id"]

    del_attached = await api_client.delete(
        f"/api/v1/me/documents/{doc1['id']}", headers=org_hdrs
    )
    assert del_attached.status_code == 409

    del_unattached = await api_client.delete(
        f"/api/v1/me/documents/{doc2['id']}", headers=org_hdrs
    )
    assert del_unattached.status_code == 200

    # 6. Staff detail exposes API proxy preview_url, downloads binary, and verifies/rejects doc
    staff_bk = await api_client.get(f"/api/v1/staff/bookings/{booking_id}", headers=staff_hdrs)
    assert staff_bk.status_code == 200
    staff_doc = next(d for d in staff_bk.json()["documents"] if d["id"] == doc1["id"])
    assert f"/api/v1/staff/documents/{doc1['id']}/download" in staff_doc["preview_url"]
    assert staff_doc["presigned_url"] is not None

    staff_dl = await api_client.get(
        f"/api/v1/staff/documents/{doc1['id']}/download", headers=staff_hdrs
    )
    assert staff_dl.status_code == 200
    assert staff_dl.content == pdf_bytes

    ver_ok = await api_client.patch(
        f"/api/v1/staff/documents/{doc1['id']}",
        json={"verified": True, "note": "GSTIN verified"},
        headers=staff_hdrs,
    )
    assert ver_ok.status_code == 200
    assert ver_ok.json()["verified"] is True
    assert ver_ok.json()["status"] == "verified"

    ver_rej = await api_client.patch(
        f"/api/v1/staff/documents/{doc1['id']}",
        json={"verified": False, "note": "Blurry scan"},
        headers=staff_hdrs,
    )
    assert ver_rej.status_code == 200
    assert ver_rej.json()["verified"] is False
    assert ver_rej.json()["status"] == "rejected"
    assert ver_rej.json()["rejection_reason"] == "Blurry scan"
    _ = select(Document)


async def test_renter_binary_invoice_pdf_and_booking_detail_hydration(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    org_hdrs = await _renter_headers(api_client, "renter.org@example.com")
    ind_hdrs = await _renter_headers(api_client, "renter.person@example.com")
    staff_hdrs = await _staff_headers(api_client, "finance@sjbit.edu.in", "SjbFinance@2026!")

    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    venue = (
        await seeded_db.execute(select(Venue).where(Venue.slug == "board-room"))
    ).scalar_one()

    # 1. Seeded-style confirmed booking with minimal Invoice snapshot (pdf_key=None)
    s1 = datetime(2026, 12, 22, 10, 0, tzinfo=IST)
    e1 = datetime(2026, 12, 22, 13, 0, tzinfo=IST)
    b1 = Booking(
        user_id=renter.id,
        venue_id=venue.id,
        renter_type="external_organisation",
        starts_at=s1,
        ends_at=e1,
        buffer_minutes=30,
        blocked_during=build_pg_tstzrange(s1, e1, 30),
        status=BookingStatus.CONFIRMED.value,
        price_snapshot={"rental_paise": 300_000, "subtotal_paise": 300_000, "tax_paise": 54_000},
        total_paise=354_000,
        event_details={"title": "Board Review"},
        attendees=20,
    )
    seeded_db.add(b1)
    await seeded_db.flush()

    pay = Payment(
        booking_id=b1.id,
        provider="mock",
        amount_paise=354_000,
        status=PaymentStatus.CAPTURED.value,
        method=PaymentMethod.UPI.value,
    )
    seeded_db.add(pay)
    await seeded_db.flush()

    inv = Invoice(
        number="SJB/2026-27/09901",
        booking_id=b1.id,
        payment_id=pay.id,
        kind=InvoiceKind.TAX_INVOICE.value,
        template_version=1,
        template_snapshot={},
        data_snapshot={"invoice_number": "SJB/2026-27/09901", "booking_reference": b1.reference},
        pdf_key=None,
        pdf_url=None,
        totals={"total_paise": 354_000},
    )
    seeded_db.add(inv)
    await seeded_db.commit()

    # Booking detail populates invoice_url matching Host
    detail = await api_client.get(
        f"/api/v1/bookings/{b1.id}",
        headers={**org_hdrs, "Host": "100.91.58.36:8000"},
    )
    assert detail.status_code == 200
    assert (
        detail.json()["invoice_url"]
        == f"http://100.91.58.36:8000/api/v1/bookings/{b1.id}/invoice/pdf"
    )

    # Renter downloads binary PDF cleanly
    pdf_resp = await api_client.get(f"/api/v1/bookings/{b1.id}/invoice/pdf", headers=org_hdrs)
    assert pdf_resp.status_code == 200
    assert pdf_resp.headers["content-type"] == "application/pdf"
    assert "attachment;" in pdf_resp.headers["content-disposition"]
    assert pdf_resp.content.startswith(b"%PDF-")

    # Receipt alias & staff INVOICES_VIEW access work; other renter gets 403
    receipt_resp = await api_client.get(
        f"/api/v1/bookings/{b1.id}/receipt/pdf", headers=staff_hdrs
    )
    assert receipt_resp.status_code == 200
    assert receipt_resp.content.startswith(b"%PDF-")

    assert (
        await api_client.get(f"/api/v1/bookings/{b1.id}/invoice/pdf", headers=ind_hdrs)
    ).status_code == 403

    # 2. Confirmed booking with no Invoice row yet renders PDF receipt on the fly; Draft returns 404
    s2 = datetime(2026, 12, 23, 10, 0, tzinfo=IST)
    e2 = datetime(2026, 12, 23, 12, 0, tzinfo=IST)
    b_conf = Booking(
        user_id=renter.id,
        venue_id=venue.id,
        renter_type="external_organisation",
        starts_at=s2,
        ends_at=e2,
        buffer_minutes=30,
        blocked_during=build_pg_tstzrange(s2, e2, 30),
        status=BookingStatus.CONFIRMED.value,
        price_snapshot={"rental_paise": 200_000},
        total_paise=236_000,
        event_details={"title": "Confirmed Without Row"},
        attendees=15,
    )
    b_draft = Booking(
        user_id=renter.id,
        venue_id=venue.id,
        renter_type="external_organisation",
        starts_at=s2 + timedelta(days=1),
        ends_at=e2 + timedelta(days=1),
        buffer_minutes=30,
        blocked_during=build_pg_tstzrange(s2 + timedelta(days=1), e2 + timedelta(days=1), 30),
        status=BookingStatus.DRAFT.value,
        price_snapshot={"rental_paise": 200_000},
        total_paise=236_000,
        event_details={"title": "Unpaid Draft"},
        attendees=15,
    )
    seeded_db.add_all([b_conf, b_draft])
    await seeded_db.commit()

    conf_pdf = await api_client.get(f"/api/v1/bookings/{b_conf.id}/invoice/pdf", headers=org_hdrs)
    assert conf_pdf.status_code == 200
    assert conf_pdf.content.startswith(b"%PDF-")

    draft_pdf = await api_client.get(f"/api/v1/bookings/{b_draft.id}/invoice/pdf", headers=org_hdrs)
    assert draft_pdf.status_code == 404
    assert draft_pdf.json()["code"] == ErrorCode.NOT_FOUND

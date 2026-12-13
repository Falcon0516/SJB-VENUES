"""Tests for notification templates, email assets, quiet hours, FCM devices, and worker jobs."""

from datetime import UTC, datetime

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    ErrorCode,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
)
from app.core.models.auth import User
from app.core.models.content import NotificationLog
from app.modules.notifications import service as notification_service
from app.workers.jobs.notifications import execute_notification_dispatch
from tests.unit.notifications.conftest import auth_headers_for_user


async def test_notification_templates_seed_edit_preview_test_send_and_assets(
    notif_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters,
) -> None:
    admin_user = (
        await seeded_db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()
    finance_user = (
        await seeded_db.execute(select(User).where(User.email == "finance@sjbit.edu.in"))
    ).scalar_one()
    a_headers = auth_headers_for_user(admin_user)
    f_headers = auth_headers_for_user(finance_user)

    # Permission check: finance lacks notifications.edit
    deny = await notif_client.get("/api/v1/admin/notification-templates", headers=f_headers)
    assert deny.status_code == 403

    # All 19 events x 4 channels seeded
    list_resp = await notif_client.get("/api/v1/admin/notification-templates", headers=a_headers)
    assert list_resp.status_code == 200
    data = list_resp.json()
    templates = data["templates"]
    assert len(templates) == len(NotificationEvent) * 4
    assert len(data["variables_catalogue"]) >= 15

    sms_templates = [t for t in templates if t["channel"] == NotificationChannel.SMS.value]
    assert len(sms_templates) == len(NotificationEvent)
    assert all(t["dlt_template_id"] for t in sms_templates)

    # Email assets served cleanly
    for fname in ("header_navy.webp", "footer_ivory.webp"):
        asset_resp = await notif_client.get(f"/api/v1/notifications/assets/{fname}")
        assert asset_resp.status_code == 200
        assert asset_resp.headers["content-type"] == "image/webp"

    # Invalid Jinja / XSS rejected with TEMPLATE_INVALID
    email_tpl = next(
        t
        for t in templates
        if t["event"] == NotificationEvent.BOOKING_REQUESTED.value
        and t["channel"] == NotificationChannel.EMAIL.value
    )
    bad_edit = await notif_client.put(
        f"/api/v1/admin/notification-templates/{email_tpl['id']}",
        headers=a_headers,
        json={"body_template": "Hello {{ broken_unclosed"},
    )
    assert bad_edit.status_code == 422
    assert bad_edit.json()["code"] == ErrorCode.TEMPLATE_INVALID

    xss_edit = await notif_client.put(
        f"/api/v1/admin/notification-templates/{email_tpl['id']}",
        headers=a_headers,
        json={"body_template": "Hello <script>alert(1)</script>"},
    )
    assert xss_edit.status_code == 422
    assert xss_edit.json()["code"] == ErrorCode.TEMPLATE_INVALID

    # Valid edit + preview + test-send
    upd = await notif_client.put(
        f"/api/v1/admin/notification-templates/{email_tpl['id']}",
        headers=a_headers,
        json={
            "subject": "Updated request {{ booking_ref }}",
            "body_template": "Dear {{ renter_name }}, your request for {{ venue }} is logged.",
        },
    )
    assert upd.status_code == 200
    assert upd.json()["status"] == "published"

    prev = await notif_client.post(
        f"/api/v1/admin/notification-templates/{email_tpl['id']}/preview",
        headers=a_headers,
        json={
            "subject": "Preview {{ booking_ref }}",
            "body_template": "Dear {{ renter_name }}, venue {{ venue }} <safe>",
            "variables": {"renter_name": "Ananya", "venue": "Main Auditorium", "booking_ref": "VH-1"},
        },
    )
    assert prev.status_code == 200
    assert "header_navy.webp" in prev.json()["body_html"]
    assert "footer_ivory.webp" in prev.json()["body_html"]
    assert "#0F2238" in prev.json()["body_html"]
    assert "#B08D57" in prev.json()["body_html"]
    assert "&lt;safe&gt;" in prev.json()["body_html"]

    tsend = await notif_client.post(
        f"/api/v1/admin/notification-templates/{email_tpl['id']}/test-send",
        headers=a_headers,
        json={"recipient_email": "test.recipient@example.com"},
    )
    assert tsend.status_code == 200
    assert tsend.json()["status"] == NotificationDeliveryStatus.SENT.value
    assert len(fake_adapters.email.sent) == 1
    assert "header_navy.webp" in fake_adapters.email.sent[0]["body_html"]


async def test_devices_preferences_quiet_hours_in_app_and_staff_dispatch(
    notif_client: AsyncClient,
    seeded_db: AsyncSession,
    redis_client,
    fake_adapters,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    admin_user = (
        await seeded_db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()
    r_headers = auth_headers_for_user(renter)
    a_headers = auth_headers_for_user(admin_user)

    # Clean any residual in-app logs from earlier test runs before asserting exact counts
    from sqlalchemy import delete

    await seeded_db.execute(
        delete(NotificationLog).where(NotificationLog.user_id == renter.id)
    )
    await seeded_db.flush()

    # Register FCM device token
    dev_resp = await notif_client.post(
        "/api/v1/me/devices",
        headers=r_headers,
        json={"token": "fcm_token_device_12345", "platform": "android", "device_name": "Pixel 8"},
    )
    assert dev_resp.status_code == 200
    assert len(dev_resp.json()) == 1

    # Update notification preferences (quiet hours 22:00 - 07:00 IST)
    pref_resp = await notif_client.put(
        "/api/v1/me/notification-preferences",
        headers=r_headers,
        json={
            "quiet_hours_enabled": True,
            "quiet_start_hour": 22,
            "quiet_end_hour": 7,
            "muted_events": [],
            "muted_channels": [],
        },
    )
    assert pref_resp.status_code == 200

    # 18:00 UTC = 23:30 IST (inside quiet hours!)
    quiet_utc = datetime(2026, 12, 10, 18, 0, tzinfo=UTC)

    # Non-urgent event (reminder_24h) -> SMS & push skipped due to quiet hours; email & in_app sent
    logs_quiet = await notification_service.dispatch_event(
        seeded_db,
        redis_client,
        fake_adapters.registry,
        event=NotificationEvent.REMINDER_24H,
        user_id=renter.id,
        context={"booking_ref": "VH-2026-0099", "venue": "Main Auditorium", "date": "11 Dec 2026"},
        now_override=quiet_utc,
    )
    by_ch = {log.channel: log for log in logs_quiet}
    assert by_ch[NotificationChannel.SMS.value].status == NotificationDeliveryStatus.SKIPPED.value
    assert by_ch[NotificationChannel.PUSH.value].status == NotificationDeliveryStatus.SKIPPED.value
    assert by_ch[NotificationChannel.EMAIL.value].status == NotificationDeliveryStatus.SENT.value
    assert by_ch[NotificationChannel.IN_APP.value].status == NotificationDeliveryStatus.DELIVERED.value

    # Urgent event (payment_received) bypasses quiet hours!
    logs_urgent = await notification_service.dispatch_event(
        seeded_db,
        redis_client,
        fake_adapters.registry,
        event=NotificationEvent.PAYMENT_RECEIVED,
        user_id=renter.id,
        context={
            "booking_ref": "VH-2026-0099",
            "venue": "Main Auditorium",
            "date": "11 Dec 2026",
            "amount": "₹48,808",
        },
        now_override=quiet_utc,
    )
    from app.core.config import Settings
    from app.workers.jobs.sms_queue import drain_sms_queue_job

    by_ch_urg = {log.channel: log for log in logs_urgent}
    assert by_ch_urg[NotificationChannel.SMS.value].status == NotificationDeliveryStatus.QUEUED.value
    assert by_ch_urg[NotificationChannel.PUSH.value].status == NotificationDeliveryStatus.SENT.value
    drain_result = await drain_sms_queue_job(
        {},
        db=seeded_db,
        redis=redis_client,
        adapters=fake_adapters.registry,
        settings=Settings(sms_rate_limit_seconds=0.0),
    )
    assert drain_result["sent"] >= 1
    await seeded_db.refresh(by_ch_urg[NotificationChannel.SMS.value])
    assert by_ch_urg[NotificationChannel.SMS.value].status == NotificationDeliveryStatus.SENT.value
    assert len(fake_adapters.sms.sent_messages) >= 1
    assert fake_adapters.sms.sent_messages[-1]["dlt_template_id"] == "1107160000000000006"

    # In-app unread count, list, mark read, read-all
    unread = await notif_client.get("/api/v1/me/notifications/unread-count", headers=r_headers)
    assert unread.status_code == 200
    assert unread.json()["unread_count"] == 2

    my_list = await notif_client.get("/api/v1/me/notifications", headers=r_headers)
    assert my_list.status_code == 200
    first_id = my_list.json()["items"][0]["id"]

    mark_one = await notif_client.post(
        f"/api/v1/me/notifications/{first_id}/read", headers=r_headers
    )
    assert mark_one.status_code == 200
    assert mark_one.json()["read_at"] is not None

    mark_all = await notif_client.post("/api/v1/me/notifications/read-all", headers=r_headers)
    assert mark_all.status_code == 200
    assert mark_all.json()["marked_read"] == 1

    # Unregister device
    del_dev = await notif_client.delete("/api/v1/me/devices/fcm_token_device_12345", headers=r_headers)
    assert del_dev.status_code == 204

    # Staff notification fan-out (request_received_staff -> bookings.approve staff)
    staff_logs = await notification_service.dispatch_event(
        seeded_db,
        redis_client,
        fake_adapters.registry,
        event=NotificationEvent.REQUEST_RECEIVED_STAFF,
        user_id=None,
        context={
            "renter_name": "Bengaluru Tech Summit Org",
            "venue": "Main Auditorium",
            "date": "15 Dec 2026",
            "booking_ref": "VH-2026-0100",
            "amount": "₹48,808",
        },
    )
    assert len(staff_logs) > 0
    staff_inbox = await notif_client.get("/api/v1/staff/notifications", headers=a_headers)
    assert staff_inbox.status_code == 200
    assert any("VH-2026-0100" in item["body"] for item in staff_inbox.json()["items"])

    admin_logs = await notif_client.get("/api/v1/admin/notification-logs", headers=a_headers)
    assert admin_logs.status_code == 200
    assert len(admin_logs.json()["items"]) >= 4


async def test_notification_worker_dispatch_job(
    seeded_db: AsyncSession,
    redis_client,
    fake_adapters,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.person@example.com"))
    ).scalar_one()
    queued = NotificationLog(
        user_id=renter.id,
        event=NotificationEvent.BOOKING_REQUESTED.value,
        channel=NotificationChannel.EMAIL.value,
        recipient=renter.email or "renter.person@example.com",
        subject="Worker Queued Notice",
        body="Your booking request has been queued cleanly.",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    seeded_db.add(queued)
    await seeded_db.flush()

    status_out = await execute_notification_dispatch(
        seeded_db,
        redis_client,
        fake_adapters.registry,
        notification_log_id=str(queued.id),
    )
    assert status_out == NotificationDeliveryStatus.SENT.value
    assert len(fake_adapters.email.sent) == 1
    assert "header_navy.webp" in fake_adapters.email.sent[0]["body_html"]

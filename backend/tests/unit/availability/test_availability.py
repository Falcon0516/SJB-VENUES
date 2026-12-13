"""Tests for availability rules, buffers, blackouts, holds, blocks, search, and staff calendar."""


from freezegun import freeze_time as _freeze_time
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import BookingMode, ErrorCode
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import (
    build_a03_test_app,
    create_coordinator_with_token,
    login_renter,
    login_staff,
    open_a03_client,
    seed_venue_with_rates,
)


async def test_availability_rules_buffers_blackout_hours_window_capacity(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    # Freeze at 2026-12-10 04:00 UTC (09:30 IST Thursday)
    with _freeze_time("2026-12-10T04:00:00Z"):
        app = build_a03_test_app(
            test_settings=test_settings,
            db_session=seeded_db,
            redis_client=redis_client,
            fake_adapters=fake_adapters,
        )
        venue = await seed_venue_with_rates(
            seeded_db,
            slug="avail-hall",
            name="Availability Hall",
            capacity=100,
            buffer_minutes=30,
            min_lead_hours=24,
            max_advance_days=30,
            hours={
                "mon": {"open": "08:00", "close": "20:00", "closed": False},
                "tue": {"open": "08:00", "close": "20:00", "closed": False},
                "wed": {"open": "08:00", "close": "20:00", "closed": False},
                "thu": {"open": "08:00", "close": "20:00", "closed": False},
                "fri": {"open": "08:00", "close": "20:00", "closed": False},
                "sat": {"open": "08:00", "close": "20:00", "closed": False},
                "sun": {"open": "08:00", "close": "20:00", "closed": True},
                "blackout_dates": ["2026-12-25"],
            },
        )
        other_venue = await seed_venue_with_rates(
            seeded_db,
            slug="avail-other",
            name="Other Hall",
            capacity=200,
            booking_mode=BookingMode.INSTANT,
        )
        await seeded_db.commit()

        async with await open_a03_client(app) as client:
            renter_tok = await login_renter(client)
            renter2_tok = await login_renter(client, "renter.person@example.com")

            # 1. Lead time too short (only 2h ahead vs 24h required)
            r_lead = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-10T06:00:00Z",
                    "ends_at": "2026-12-10T08:00:00Z",
                    "attendees": 20,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-lead"},
            )
            assert r_lead.status_code == 422
            assert r_lead.json()["code"] == ErrorCode.LEAD_TIME_TOO_SHORT

            # 2. Outside advance window (35 days ahead > 30 days)
            r_win = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2027-01-15T04:30:00Z",
                    "ends_at": "2027-01-15T07:30:00Z",
                    "attendees": 20,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-win"},
            )
            assert r_win.status_code == 422
            assert r_win.json()["code"] == ErrorCode.OUTSIDE_BOOKING_WINDOW

            # 3. Duration exceeded (80 hours > 72h default)
            r_dur = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-14T04:30:00Z",
                    "ends_at": "2026-12-17T12:30:00Z",
                    "attendees": 20,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-dur"},
            )
            assert r_dur.status_code == 422
            assert r_dur.json()["code"] == ErrorCode.DURATION_EXCEEDED

            # 4. Capacity exceeded (150 > 100)
            r_cap = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-14T04:30:00Z",
                    "ends_at": "2026-12-14T07:30:00Z",
                    "attendees": 150,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-cap"},
            )
            assert r_cap.status_code == 422
            assert r_cap.json()["code"] == ErrorCode.CAPACITY_EXCEEDED

            # 5. Outside operating hours (Sunday 2026-12-13 closed; Friday 22:00 IST out of 08-20)
            r_sun = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-13T04:30:00Z",
                    "ends_at": "2026-12-13T07:30:00Z",
                    "attendees": 20,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-sun"},
            )
            assert r_sun.status_code == 422
            assert r_sun.json()["code"] == ErrorCode.OUTSIDE_OPERATING_HOURS

            r_late = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-14T13:30:00Z",  # 19:00 IST
                    "ends_at": "2026-12-14T16:30:00Z",  # 22:00 IST
                    "attendees": 20,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-late"},
            )
            assert r_late.status_code == 422
            assert r_late.json()["code"] == ErrorCode.OUTSIDE_OPERATING_HOURS

            # 6. Blackout date (2026-12-25)
            r_blk = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-25T04:30:00Z",
                    "ends_at": "2026-12-25T07:30:00Z",
                    "attendees": 20,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-blk"},
            )
            assert r_blk.status_code == 422
            assert r_blk.json()["code"] == ErrorCode.BLACKOUT_DATE

            # 7. Valid booking on Mon Dec 14 10:00-13:00 IST (04:30-07:30Z) -> buffers [04:00, 08:00)
            r_ok = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-14T04:30:00Z",
                    "ends_at": "2026-12-14T07:30:00Z",
                    "attendees": 40,
                    "event_details": {"title": "Secret Renter Event"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "rule-ok"},
            )
            assert r_ok.status_code == 201

            # Buffer conflict at 07:45-09:00Z (13:15-14:30 IST; buffer reaches 07:15Z < 08:00Z)
            r_buf = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-14T07:45:00Z",
                    "ends_at": "2026-12-14T09:00:00Z",
                    "attendees": 40,
                },
                headers={"Authorization": f"Bearer {renter2_tok}", "Idempotency-Key": "rule-buf"},
            )
            assert r_buf.status_code == 409
            assert r_buf.json()["code"] == ErrorCode.SLOT_UNAVAILABLE
            assert len(r_buf.json()["details"]["alternatives"]) >= 1

            # 8. Public availability endpoint returns anonymised "Unavailable", closed, blackout, hourly slots
            avail_resp = await client.get(
                f"/api/v1/venues/{venue.id}/availability?from=2026-12-13&to=2026-12-25&granularity=hour"
            )
            assert avail_resp.status_code == 200, avail_resp.text
            avail_json = avail_resp.json()
            assert "Secret Renter Event" not in avail_resp.text
            days_by_date = {d["date"]: d for d in avail_json["days"]}
            assert days_by_date["2026-12-13"]["status"] == "closed"
            assert days_by_date["2026-12-14"]["status"] == "partial"
            assert days_by_date["2026-12-14"]["booked_ranges"][0]["label"] == "Unavailable"
            assert len(days_by_date["2026-12-14"]["hourly_slots"]) == 12
            assert days_by_date["2026-12-25"]["status"] == "blackout"

            # 9. Search helper excludes busy venue and returns free venue
            search_resp = await client.get(
                "/api/v1/availability/search?starts_at=2026-12-14T04:30:00Z&ends_at=2026-12-14T07:30:00Z"
            )
            assert search_resp.status_code == 200
            assert str(other_venue.id) in search_resp.json()["available_venue_ids"]
            assert str(venue.id) not in search_resp.json()["available_venue_ids"]

            # 10. Redis hold blocks second user in checkout, allows owner, and deletes cleanly
            hold_resp = await client.post(
                "/api/v1/bookings/holds",
                json={
                    "venue_id": str(other_venue.id),
                    "starts_at": "2026-12-15T04:30:00Z",
                    "ends_at": "2026-12-15T07:30:00Z",
                },
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert hold_resp.status_code == 201
            hold_id = hold_resp.json()["hold_id"]

            hold_collide = await client.post(
                "/api/v1/bookings/holds",
                json={
                    "venue_id": str(other_venue.id),
                    "starts_at": "2026-12-15T05:00:00Z",
                    "ends_at": "2026-12-15T07:00:00Z",
                },
                headers={"Authorization": f"Bearer {renter2_tok}"},
            )
            assert hold_collide.status_code == 409
            assert hold_collide.json()["code"] == ErrorCode.SLOT_UNAVAILABLE

            assert (
                await client.delete(
                    f"/api/v1/bookings/holds/{hold_id}",
                    headers={"Authorization": f"Bearer {renter_tok}"},
                )
            ).status_code == 204


async def test_blocks_recurring_conflicts_and_staff_calendar_scope(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    with _freeze_time("2026-12-10T04:00:00Z"):
        app = build_a03_test_app(
            test_settings=test_settings,
            db_session=seeded_db,
            redis_client=redis_client,
            fake_adapters=fake_adapters,
        )
        v1 = await seed_venue_with_rates(seeded_db, slug="blk-v1", name="Block Hall 1")
        v2 = await seed_venue_with_rates(seeded_db, slug="blk-v2", name="Block Hall 2")
        _coord, coord_tok = await create_coordinator_with_token(seeded_db, allowed_venue=v1)
        await seeded_db.commit()

        async with await open_a03_client(app) as client:
            admin_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
            renter_tok = await login_renter(client)

            # Create an active booking on v1
            bk = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(v1.id),
                    "starts_at": "2026-12-14T04:30:00Z",
                    "ends_at": "2026-12-14T07:30:00Z",
                    "attendees": 30,
                    "event_details": {"title": "Existing Booking"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "blk-bk-1"},
            )
            assert bk.status_code == 201

            # Block overlapping existing booking with allow_conflicts=False -> 409 with conflicts list
            blk_conflict = await client.post(
                "/api/v1/staff/blocks",
                json={
                    "venue_id": str(v1.id),
                    "starts_at": "2026-12-14T05:00:00Z",
                    "ends_at": "2026-12-14T08:00:00Z",
                    "reason": "maintenance",
                    "title": "AC Repair",
                },
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert blk_conflict.status_code == 409
            assert len(blk_conflict.json()["details"]["conflicts"]) == 1
            assert "reschedule" in blk_conflict.json()["details"]["conflicts"][0]["options"]

            # Create recurring weekly maintenance blocks (2 weeks) on non-conflicting Tuesday
            rec_blk = await client.post(
                "/api/v1/admin/blocks",
                json={
                    "venue_id": str(v1.id),
                    "starts_at": "2026-12-15T04:30:00Z",
                    "ends_at": "2026-12-15T06:30:00Z",
                    "reason": "maintenance",
                    "title": "Weekly Deep Clean",
                    "recurring_weekly_count": 2,
                },
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert rec_blk.status_code == 201
            assert len(rec_blk.json()["blocks"]) == 2

            # Overlapping block on same slot -> 409 SLOT_UNAVAILABLE via blocks_no_overlap
            dup_blk = await client.post(
                "/api/v1/staff/blocks",
                json={
                    "venue_id": str(v1.id),
                    "starts_at": "2026-12-15T05:00:00Z",
                    "ends_at": "2026-12-15T07:00:00Z",
                    "reason": "exam",
                    "title": "Exam Overlap",
                },
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert dup_blk.status_code == 409

            # Staff calendar returns correct colour keys (`pending_hold`, `maintenance`)
            cal_resp = await client.get(
                f"/api/v1/staff/calendar?from=2026-12-14&to=2026-12-23&venues={v1.id}",
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert cal_resp.status_code == 200
            colors = {e["color_key"] for e in cal_resp.json()["events"]}
            assert "pending_hold" in colors
            assert "maintenance" in colors

            # Venue coordinator sees assigned v1, forbidden on unassigned v2
            coord_ok = await client.get(
                f"/api/v1/staff/calendar?from=2026-12-14&to=2026-12-23&venues={v1.id}",
                headers={"Authorization": f"Bearer {coord_tok}"},
            )
            assert coord_ok.status_code == 200
            coord_forbid = await client.get(
                f"/api/v1/staff/calendar?from=2026-12-14&to=2026-12-23&venues={v2.id}",
                headers={"Authorization": f"Bearer {coord_tok}"},
            )
            assert coord_forbid.status_code == 403

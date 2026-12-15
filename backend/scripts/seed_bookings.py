"""Idempotent demo bookings, approvals, payments, refunds, deposits, invoices, blocks & reviews seeder."""

from datetime import datetime, time, timedelta
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    ApprovalDecision,
    BlockReason,
    BookingEventType,
    BookingStatus,
    CallbackStatus,
    DepositStatus,
    InvoiceKind,
    PaymentMethod,
    PaymentStatus,
    RefundStatus,
    RenterCategory,
    ReviewStatus,
    StaffRoleName,
)
from app.core.models.auth import Profile, User
from app.core.models.bookings import Approval, Block, Booking, BookingAddon, BookingEvent
from app.core.models.content import CallbackRequest, Review
from app.core.models.payments import (
    Deposit,
    Invoice,
    InvoiceCounter,
    InvoiceTemplate,
    Payment,
    Refund,
)
from app.core.models.venues import Addon, ApprovalPolicy, RateCard, Venue, VenueAddon
from app.core.money import amount_in_words_inr
from app.core.time import IST, build_pg_tstzrange, ensure_utc, financial_year_label, to_ist, utc_now
from app.modules.bookings.pricing_bridge import derive_booking_ai_summary_and_keyword
from app.modules.pricing.calculator import (
    AddonPricingInput,
    RateCardInput,
    VenuePricingInput,
    calculate_quote,
)
from app.modules.settings.schemas import DepositPolicyConfig, TaxConfig


def _ist_slot(days_offset: int, start_hour: int, end_hour: int) -> tuple[datetime, datetime]:
    base_date = to_ist(utc_now()).date() + timedelta(days=days_offset)
    # Avoid Sunday closed day by shifting +1 day if Sunday
    if base_date.weekday() == 6:
        base_date += timedelta(days=1)
    s = ensure_utc(datetime.combine(base_date, time(start_hour, 0), tzinfo=IST))
    e = ensure_utc(datetime.combine(base_date, time(end_hour, 0), tzinfo=IST))
    return s, e


async def _allocate_invoice_number(db: AsyncSession, issued_at: datetime) -> str:
    fy = financial_year_label(issued_at)
    counter = (
        await db.execute(select(InvoiceCounter).where(InvoiceCounter.financial_year == fy))
    ).scalar_one_or_none()
    if counter is None:
        counter = InvoiceCounter(financial_year=fy, next_seq=1)
        db.add(counter)
        await db.flush()
    seq = counter.next_seq
    counter.next_seq += 1
    await db.flush()
    return f"SJB/{fy}/{seq:05d}"


async def run_seed_bookings(db: AsyncSession) -> dict[str, int]:
    """Create realistic bookings covering all 11 lifecycle statuses plus invoices, deposits, reviews, blocks."""
    existing_seed_keys = {
        b.event_details.get("seed_key")
        for b in (await db.execute(select(Booking))).scalars().all()
        if isinstance(b.event_details, dict) and b.event_details.get("seed_key")
    }

    venues = {v.slug: v for v in (await db.execute(select(Venue))).scalars().all()}
    addons = {a.slug: a for a in (await db.execute(select(Addon))).scalars().all()}
    policies = {p.name: p for p in (await db.execute(select(ApprovalPolicy))).scalars().all()}
    users = {u.email: u for u in (await db.execute(select(User))).scalars().all()}

    org_renter = users["renter.org@example.com"]
    ind_renter = users["renter.person@example.com"]
    cse_renter = users.get("renter.cse@example.com", org_renter)
    sports_renter = users.get("renter.sports@example.com", org_renter)
    club_renter = users.get("renter.club@example.com", org_renter)
    profiles_by_uid = {
        p.user_id: p for p in (await db.execute(select(Profile))).scalars().all()
    }
    principal_user = users["principal@sjbit.edu.in"]
    admin_user = principal_user
    finance_user = users["finance@sjbit.edu.in"]

    tpl = (
        await db.execute(
            select(InvoiceTemplate)
            .where(InvoiceTemplate.key == "default")
            .order_by(InvoiceTemplate.version.desc())
        )
    ).scalars().first()
    tpl_version = tpl.version if tpl else 1
    tpl_snapshot = dict(tpl.definition) if tpl else {}

    tax_cfg = TaxConfig(
        lines=[
            {"key": "rental", "label": "Venue rental", "sac": "997212", "rate_percent": 18},
            {"key": "addons", "label": "Add-ons and equipment", "sac": "997319", "rate_percent": 18},
            {"key": "cleaning", "label": "Cleaning charges", "sac": "998533", "rate_percent": 18},
        ]
    )
    deposit_cfg = DepositPolicyConfig()

    async def _quote_for(
        venue: Venue,
        renter_cat: RenterCategory,
        starts_at: datetime,
        ends_at: datetime,
        addon_specs: list[tuple[str, int]],
    ) -> tuple[dict[str, Any], int, int, list[tuple[Addon, int, int]]]:
        rc = (
            await db.execute(
                select(RateCard).where(
                    RateCard.venue_id == venue.id,
                    RateCard.renter_category == renter_cat.value,
                )
            )
        ).scalar_one()
        addon_inputs: list[AddonPricingInput] = []
        resolved_addons: list[tuple[Addon, int, int]] = []
        for a_slug, qty in addon_specs:
            a = addons[a_slug]
            va = (
                await db.execute(
                    select(VenueAddon).where(
                        VenueAddon.venue_id == venue.id, VenueAddon.addon_id == a.id
                    )
                )
            ).scalar_one_or_none()
            u_price = (
                va.price_override_paise
                if va and va.price_override_paise is not None
                else a.price_paise
            )
            addon_inputs.append(
                AddonPricingInput(
                    addon_id=a.id,
                    name=a.name,
                    unit=a.unit,
                    qty=qty,
                    unit_price_paise=u_price,
                    is_included=bool(va.is_included) if va else False,
                )
            )
            resolved_addons.append((a, qty, u_price))

        quote = calculate_quote(
            venue=VenuePricingInput(
                id=venue.id,
                name=venue.name,
                slug=venue.slug,
                cleaning_fee_paise=venue.cleaning_fee_paise,
                hours=dict(venue.hours),
                deposit_override=venue.deposit_override,
                cancellation_override=venue.cancellation_override,
                tags=list(venue.tags),
            ),
            rate_card=RateCardInput(
                renter_category=renter_cat,
                hourly_paise=rc.hourly_paise,
                half_day_paise=rc.half_day_paise,
                full_day_paise=rc.full_day_paise,
                half_day_hours=rc.half_day_hours,
                full_day_hours=rc.full_day_hours,
                weekend_rule=rc.weekend_rule,
                peak_rule=rc.peak_rule,
            ),
            renter_category=renter_cat,
            starts_at=starts_at,
            ends_at=ends_at,
            addons=addon_inputs,
            pricing_rules=[],
            tax_config=tax_cfg,
            deposit_policy=deposit_cfg,
            customer_state_code="29",
        )
        return quote.snapshot(), quote.total_paise, quote.deposit_paise, resolved_addons

    now = utc_now()
    created_bookings = 0

    scenarios: list[dict[str, Any]] = [
        {
            "seed_key": "demo-completed-auditorium",
            "venue": venues["main-auditorium"],
            "user": club_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(-14, 9, 15),
            "status": BookingStatus.COMPLETED.value,
            "attendees": 750,
            "title": "Bengaluru Civic Leadership Conclave",
            "purpose": "Civic leadership keynote summit with municipal planners and educators",
            "event_type": "conference",
            "addons": [("chairs", 25), ("wireless-mic", 2)],
            "needs_principal": True,
            "paid": True,
            "review": (5, "Immaculate auditorium acoustics and responsive campus engineering support."),
            "deposit_due_release": True,
        },
        {
            "seed_key": "demo-completed-gallery",
            "venue": venues["sjbit-gallery"],
            "user": ind_renter,
            "renter_cat": RenterCategory.EXTERNAL_INDIVIDUAL,
            "slot": _ist_slot(-9, 10, 14),
            "status": BookingStatus.COMPLETED.value,
            "attendees": 95,
            "title": "Kengeri Architectural Design Showcase",
            "purpose": "Curated architectural studio jury and regional design exhibition",
            "event_type": "exhibition",
            "addons": [("tables", 10), ("projector", 1)],
            "needs_principal": False,
            "paid": True,
            "review": (4, "Sunlit gallery space worked beautifully for our architectural boards."),
            "deposit_released": True,
        },
        {
            "seed_key": "demo-confirmed-future-dept",
            "venue": venues["dept-seminar-hall"],
            "user": cse_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(4, 10, 13),
            "status": BookingStatus.CONFIRMED.value,
            "attendees": 45,
            "title": "Embedded Systems Alumni Masterclass",
            "purpose": "Hands-on firmware & edge IoT mentoring session by CSE alumni",
            "event_type": "seminar",
            "addons": [("wireless-mic", 1)],
            "needs_principal": False,
            "paid": True,
        },
        {
            "seed_key": "demo-confirmed-past-boardroom",
            "venue": venues["board-room"],
            "user": club_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(-4, 14, 17),
            "status": BookingStatus.CONFIRMED.value,
            "attendees": 18,
            "title": "Rotary Quarterly Executive Board Review",
            "purpose": "Quarterly Rotary district community grants and CSR review meeting",
            "event_type": "meeting",
            "addons": [],
            "needs_principal": False,
            "paid": True,
        },
        {
            "seed_key": "demo-requested-needs-principal",
            "venue": venues["main-auditorium"],
            "user": org_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(8, 9, 17),
            "status": BookingStatus.REQUESTED.value,
            "attendees": 850,
            "title": "South India Inter-Collegiate Robotics Finals",
            "purpose": "Inter-collegiate autonomous robotics finals with 42 engineering teams",
            "event_type": "conference",
            "addons": [("chairs", 40), ("live-stream", 6), ("stage-extension", 1)],
            "needs_principal": True,
            "submitted_at_override": now - timedelta(hours=60),  # Waiting over 48h SLA!
        },
        {
            "seed_key": "demo-under-review-csc",
            "venue": venues["csc-seminar-hall"],
            "user": cse_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(6, 10, 16),
            "status": BookingStatus.UNDER_REVIEW.value,
            "attendees": 110,
            "title": "Cloud Native Developer Workshop",
            "purpose": "Full-day Kubernetes and cloud-native observability lab for developers",
            "event_type": "seminar",
            "addons": [("wireless-mic", 2), ("registration-desk", 1)],
            "needs_principal": False,
        },
        {
            "seed_key": "demo-needs-changes-gallery",
            "venue": venues["sjbit-gallery"],
            "user": ind_renter,
            "renter_cat": RenterCategory.EXTERNAL_INDIVIDUAL,
            "slot": _ist_slot(10, 10, 15),
            "status": BookingStatus.NEEDS_CHANGES.value,
            "attendees": 120,
            "title": "Regional Handloom & Craft Exhibition",
            "purpose": "Artisan handloom showcase featuring Karnataka weaving collectives",
            "event_type": "exhibition",
            "addons": [("tables", 15)],
            "needs_principal": False,
        },
        {
            "seed_key": "demo-approved-pay-now-stadium",
            "venue": venues["indoor-stadium"],
            "user": sports_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(12, 8, 18),
            "status": BookingStatus.APPROVED.value,
            "attendees": 600,
            "title": "Bengaluru District Badminton Open",
            "purpose": "District-level inter-club badminton championship across 4 courts",
            "event_type": "sports",
            "addons": [("speakers", 2), ("registration-desk", 2)],
            "needs_principal": True,
            "payment_deadline": now + timedelta(hours=20),
        },
        {
            "seed_key": "demo-payment-pending-boardroom",
            "venue": venues["board-room"],
            "user": ind_renter,
            "renter_cat": RenterCategory.EXTERNAL_INDIVIDUAL,
            "slot": _ist_slot(5, 10, 13),
            "status": BookingStatus.PAYMENT_PENDING.value,
            "attendees": 16,
            "title": "Startup Advisory Strategy Session",
            "purpose": "Seed-stage founder mentorship and quarterly roadmap review",
            "event_type": "meeting",
            "addons": [("projector", 1)],
            "needs_principal": False,
            "hold_expires_at": now + timedelta(minutes=12),
        },
        {
            "seed_key": "demo-draft-dept",
            "venue": venues["dept-seminar-hall"],
            "user": cse_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(15, 14, 18),
            "status": BookingStatus.DRAFT.value,
            "attendees": 50,
            "title": "Healthcare AI Round Table (Draft)",
            "purpose": "Clinical diagnostics AI faculty and industry research roundtable",
            "event_type": "seminar",
            "addons": [("podium", 1)],
            "needs_principal": False,
        },
        {
            "seed_key": "demo-rejected-stadium",
            "venue": venues["indoor-stadium"],
            "user": ind_renter,
            "renter_cat": RenterCategory.EXTERNAL_INDIVIDUAL,
            "slot": _ist_slot(18, 9, 17),
            "status": BookingStatus.REJECTED.value,
            "attendees": 700,
            "title": "Commercial Concert Night",
            "purpose": "Evening ticketed music performance with external sound rig",
            "event_type": "cultural",
            "addons": [],
            "needs_principal": True,
        },
        {
            "seed_key": "demo-expired-csc",
            "venue": venues["csc-seminar-hall"],
            "user": org_renter,
            "renter_cat": RenterCategory.EXTERNAL_ORGANISATION,
            "slot": _ist_slot(-6, 10, 14),
            "status": BookingStatus.EXPIRED.value,
            "attendees": 80,
            "title": "Unpaid Hackathon Briefing",
            "purpose": "24-hour IEEE student hackathon orientation and problem briefing",
            "event_type": "seminar",
            "addons": [],
            "needs_principal": False,
        },
        {
            "seed_key": "demo-cancelled-with-refund",
            "venue": venues["sjbit-gallery"],
            "user": ind_renter,
            "renter_cat": RenterCategory.EXTERNAL_INDIVIDUAL,
            "slot": _ist_slot(16, 10, 16),
            "status": BookingStatus.CANCELLED.value,
            "attendees": 100,
            "title": "Annual Alumni Photography Salon",
            "purpose": "Curated alumni documentary photography exhibition and talk",
            "event_type": "exhibition",
            "addons": [("tables", 8)],
            "needs_principal": False,
            "refunded": True,
        },
    ]

    for sc in scenarios:
        if sc["seed_key"] in existing_seed_keys:
            continue
        venue = sc["venue"]
        starts_at, ends_at = sc["slot"]
        snap, total_paise, deposit_paise, resolved_addons = await _quote_for(
            venue, sc["renter_cat"], starts_at, ends_at, sc["addons"]
        )
        policy = policies.get("Principal only") if sc["needs_principal"] else policies.get("Standard (either can approve)")
        submitted_at = sc.get("submitted_at_override") or (
            None if sc["status"] == BookingStatus.DRAFT.value else now - timedelta(hours=12)
        )
        sc_prof = profiles_by_uid.get(sc["user"].id)
        sc_org = (sc_prof.organisation if sc_prof and sc_prof.organisation else None) or sc["user"].name
        raw_ed = {
            "seed_key": sc["seed_key"],
            "title": sc["title"],
            "event_type": sc["event_type"],
            "purpose": sc.get("purpose") or f"Institutional community event: {sc['title']}",
            "organisation": sc_org,
        }
        ai_summary, ai_keyword = derive_booking_ai_summary_and_keyword(
            raw_ed,
            venue_name=venue.name,
            attendees=sc["attendees"],
            organisation=sc_org,
        )
        raw_ed["ai_summary"] = ai_summary
        raw_ed["ai_keyword"] = ai_keyword

        booking = Booking(
            user_id=sc["user"].id,
            venue_id=venue.id,
            renter_type=sc["renter_cat"].value,
            starts_at=starts_at,
            ends_at=ends_at,
            buffer_minutes=venue.buffer_minutes,
            blocked_during=build_pg_tstzrange(starts_at, ends_at, buffer_minutes=venue.buffer_minutes),
            status=sc["status"],
            version=1,
            price_snapshot=snap,
            total_paise=total_paise,
            event_details=raw_ed,
            attendees=sc["attendees"],
            approval_policy_snapshot=(
                {
                    "name": policy.name,
                    "mode": policy.mode,
                    "steps": policy.steps,
                    "sla_hours": policy.sla_hours,
                }
                if policy
                else None
            ),
            escalation_matches=(
                [{"rule_name": "Main Auditorium always needs Principal"}]
                if venue.slug == "main-auditorium"
                else (
                    [{"rule_name": "Attendance above 500 needs Principal"}]
                    if sc["attendees"] > 500
                    else []
                )
            ),
            needs_principal=sc["needs_principal"],
            hold_expires_at=sc.get("hold_expires_at"),
            payment_deadline=sc.get("payment_deadline"),
            submitted_at=submitted_at,
            confirmed_at=(now - timedelta(days=2) if sc.get("paid") else None),
            cancelled_at=(now - timedelta(hours=6) if sc["status"] == BookingStatus.CANCELLED.value else None),
            cancellation_reason=(
                "Organiser rescheduled external speaker panel."
                if sc["status"] == BookingStatus.CANCELLED.value
                else None
            ),
        )
        db.add(booking)
        await db.flush()

        for addon, qty, unit_price in resolved_addons:
            db.add(
                BookingAddon(
                    booking_id=booking.id,
                    addon_id=addon.id,
                    addon_name_snapshot=addon.name,
                    unit=addon.unit,
                    qty=qty,
                    unit_price_paise=unit_price,
                    total_paise=qty * unit_price,
                )
            )

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=sc["user"].id,
                type=BookingEventType.CREATED.value,
                from_status=None,
                to_status=BookingStatus.DRAFT.value,
                note="Booking initialised.",
            )
        )
        if sc["status"] != BookingStatus.DRAFT.value:
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=sc["user"].id,
                    type=BookingEventType.SUBMITTED.value,
                    from_status=BookingStatus.DRAFT.value,
                    to_status=BookingStatus.REQUESTED.value,
                    note="Submitted for processing.",
                )
            )

        # Approvals
        if sc["status"] in {BookingStatus.REQUESTED.value, BookingStatus.UNDER_REVIEW.value}:
            db.add(
                Approval(
                    booking_id=booking.id,
                    step_order=1,
                    required_role=StaffRoleName.PRINCIPAL.value,
                )
            )
        elif sc["status"] == BookingStatus.NEEDS_CHANGES.value:
            db.add(
                Approval(
                    booking_id=booking.id,
                    step_order=1,
                    required_role=StaffRoleName.PRINCIPAL.value,
                    decided_by=principal_user.id,
                    role=StaffRoleName.PRINCIPAL.value,
                    decision=ApprovalDecision.REQUEST_CHANGES.value,
                    reason="Please attach updated exhibition floor safety plan.",
                    decided_at=now - timedelta(hours=4),
                )
            )
        elif sc["status"] == BookingStatus.REJECTED.value:
            db.add(
                Approval(
                    booking_id=booking.id,
                    step_order=1,
                    required_role=StaffRoleName.PRINCIPAL.value,
                    decided_by=principal_user.id,
                    role=StaffRoleName.PRINCIPAL.value,
                    decision=ApprovalDecision.REJECT.value,
                    reason="Commercial ticketed concerts are outside campus policy.",
                    decided_at=now - timedelta(hours=8),
                )
            )
        elif sc["status"] in {
            BookingStatus.APPROVED.value,
            BookingStatus.CONFIRMED.value,
            BookingStatus.COMPLETED.value,
        }:
            db.add(
                Approval(
                    booking_id=booking.id,
                    step_order=1,
                    required_role=StaffRoleName.PRINCIPAL.value,
                    decided_by=principal_user.id,
                    role=StaffRoleName.PRINCIPAL.value,
                    decision=ApprovalDecision.APPROVE.value,
                    decided_at=now - timedelta(days=3),
                )
            )

        # Payments, deposits, invoices, credit note
        if sc.get("paid") or sc.get("refunded"):
            pay = Payment(
                booking_id=booking.id,
                provider="mock",
                razorpay_order_id=f"order_seed_{booking.id.hex[:12]}",
                razorpay_payment_id=f"pay_seed_{booking.id.hex[:12]}",
                amount_paise=total_paise,
                currency="INR",
                status=(
                    PaymentStatus.REFUNDED.value
                    if sc.get("refunded")
                    else PaymentStatus.CAPTURED.value
                ),
                method=PaymentMethod.UPI.value,
                receipt=booking.reference,
                captured_at=now - timedelta(days=3),
            )
            db.add(pay)
            await db.flush()

            inv_no = await _allocate_invoice_number(db, now)
            db.add(
                Invoice(
                    number=inv_no,
                    booking_id=booking.id,
                    payment_id=pay.id,
                    kind=InvoiceKind.TAX_INVOICE.value,
                    template_version=tpl_version,
                    template_snapshot=tpl_snapshot,
                    data_snapshot={
                        "invoice_number": inv_no,
                        "booking_reference": booking.reference,
                        "venue_name": venue.name,
                        "renter_name": sc["user"].name,
                        "price_snapshot": snap,
                        "amount_in_words": amount_in_words_inr(total_paise),
                    },
                    totals={
                        "subtotal_paise": snap["subtotal_paise"],
                        "tax_paise": snap["tax_paise"],
                        "deposit_paise": deposit_paise,
                        "total_paise": total_paise,
                    },
                    issued_at=now - timedelta(days=3),
                )
            )

            if deposit_paise > 0 and not sc.get("refunded"):
                dep_status = (
                    DepositStatus.RELEASED.value
                    if sc.get("deposit_released")
                    else DepositStatus.HELD.value
                )
                db.add(
                    Deposit(
                        booking_id=booking.id,
                        amount_paise=deposit_paise,
                        status=dep_status,
                        released_amount_paise=deposit_paise if sc.get("deposit_released") else 0,
                        released_by=finance_user.id if sc.get("deposit_released") else None,
                        released_at=(now - timedelta(days=2) if sc.get("deposit_released") else None),
                    )
                )

            if sc.get("refunded"):
                ref = Refund(
                    payment_id=pay.id,
                    booking_id=booking.id,
                    razorpay_refund_id=f"rfnd_seed_{booking.id.hex[:12]}",
                    amount_paise=total_paise,
                    reason="100% tier refund (>168h before start)",
                    status=RefundStatus.PROCESSED.value,
                    initiated_by=finance_user.id,
                    processed_at=now - timedelta(hours=5),
                )
                db.add(ref)
                await db.flush()
                cn_no = await _allocate_invoice_number(db, now)
                db.add(
                    Invoice(
                        number=cn_no,
                        booking_id=booking.id,
                        payment_id=pay.id,
                        refund_id=ref.id,
                        kind=InvoiceKind.CREDIT_NOTE.value,
                        template_version=tpl_version,
                        template_snapshot=tpl_snapshot,
                        data_snapshot={
                            "invoice_number": cn_no,
                            "original_invoice": inv_no,
                            "booking_reference": booking.reference,
                            "refund_paise": total_paise,
                            "amount_in_words": amount_in_words_inr(total_paise),
                        },
                        totals={"refund_paise": total_paise},
                        issued_at=now - timedelta(hours=5),
                    )
                )

        if "review" in sc:
            rating, comment = sc["review"]
            db.add(
                Review(
                    booking_id=booking.id,
                    user_id=sc["user"].id,
                    venue_id=venue.id,
                    rating=rating,
                    comment=comment,
                    status=ReviewStatus.PUBLISHED.value,
                )
            )
        created_bookings += 1

    # Seed one maintenance block and one institute priority reservation block
    existing_block_titles = {
        blk.title for blk in (await db.execute(select(Block))).scalars().all() if blk.title
    }
    if "Auditorium Acoustic Rig Annual Maintenance" not in existing_block_titles:
        m_start, m_end = _ist_slot(21, 8, 20)
        db.add(
            Block(
                venue_id=venues["main-auditorium"].id,
                range=build_pg_tstzrange(m_start, m_end),
                reason=BlockReason.MAINTENANCE.value,
                title="Auditorium Acoustic Rig Annual Maintenance",
                notes="Routine stage winch inspection and chiller servicing.",
                created_by=admin_user.id,
                is_active=True,
            )
        )
    if "Annual Convocation Rehearsal (Priority)" not in existing_block_titles:
        p_start, p_end = _ist_slot(25, 8, 20)
        db.add(
            Block(
                venue_id=venues["indoor-stadium"].id,
                range=build_pg_tstzrange(p_start, p_end),
                reason=BlockReason.PRIORITY_RESERVATION.value,
                title="Annual Convocation Rehearsal (Priority)",
                notes="Reserved by Principal's office for institute convocation setup.",
                created_by=principal_user.id,
                is_active=True,
            )
        )

    # Seed one callback request
    existing_cb = (
        await db.execute(
            select(CallbackRequest).where(
                CallbackRequest.phone == "+919900000001",
                CallbackRequest.preferred_slot == "10:00 AM",
            )
        )
    ).scalar_one_or_none()
    if existing_cb is None:
        db.add(
            CallbackRequest(
                user_id=org_renter.id,
                name=org_renter.name,
                phone="+919900000001",
                email=org_renter.email,
                preferred_slot="10:00 AM",
                notes="Would like to check backstage catering access for Robotics Finals.",
                status=CallbackStatus.PENDING.value,
                meeting_link="https://meet.sjbit.local/venue-desk-demo1",
            )
        )

    await db.commit()
    return {"created_bookings": created_bookings}

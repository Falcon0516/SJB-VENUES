"""Idempotent catalog, venue, rate card, rule, CMS, form, meeting slot, and notification seeder."""

import asyncio
import sys
import uuid
from pathlib import Path
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.core.database import get_engine, get_session_factory  # noqa: E402
from app.core.enums import (  # noqa: E402
    AddonUnit,
    AuthProvider,
    BookingMode,
    FormKey,
    Locale,
    NotificationChannel,
    NotificationEvent,
    PricingRuleScope,
    PricingRuleType,
    RenterCategory,
    StaffRoleName,
    UserRoleType,
    VenueStatus,
    VersionedDocStatus,
)
from app.core.logging import configure_logging, get_logger  # noqa: E402
from app.core.models.auth import Profile, StaffTotp, User  # noqa: E402
from app.core.models.content import (  # noqa: E402
    CmsBlock,
    ContentVersion,
    FormDefinition,
    FormVersion,
    MeetingSlot,
    NotificationTemplate,
)
from app.core.models.rbac import StaffRole, UserRole, UserVenueAssignment  # noqa: E402
from app.core.models.venues import (  # noqa: E402
    Addon,
    ApprovalPolicy,
    Facility,
    PricingRule,
    RateCard,
    Venue,
    VenueAddon,
    VenueFacility,
)
from app.core.publishing import EntityPublishingService  # noqa: E402
from app.core.security import encrypt_secret, hash_password  # noqa: E402
from app.core.seed import deterministic_dev_totp_secret, run_seed_min  # noqa: E402
from app.core.time import utc_now  # noqa: E402
from app.modules.venues.schemas import default_venue_hours  # noqa: E402

logger = get_logger("scripts.seed_catalog")

FACILITIES_DATA: list[dict[str, Any]] = [
    {"slug": "air-conditioning", "name": "Central Air Conditioning", "icon": "ac", "description": "Climate-controlled auditorium and seminar cooling.", "sort_order": 1},
    {"slug": "audio-system", "name": "Concert Sound System", "icon": "speakers", "description": "Line-array PA system with digital mixing console.", "sort_order": 2},
    {"slug": "projection", "name": "HD Laser Projection", "icon": "projector", "description": "High-lumen projection with motorized widescreen.", "sort_order": 3},
    {"slug": "stage-lighting", "name": "Stage Lighting Rig", "icon": "lighting", "description": "Programmable warm, cool, and spotlight stage lighting.", "sort_order": 4},
    {"slug": "green-rooms", "name": "Backstage Green Rooms", "icon": "door", "description": "Dedicated backstage prep and VIP waiting rooms.", "sort_order": 5},
    {"slug": "power-backup", "name": "DG Power Backup", "icon": "power", "description": "Automatic dual-generator uninterrupted campus power.", "sort_order": 6},
    {"slug": "wifi", "name": "High-Speed Campus Wi-Fi", "icon": "wifi", "description": "Dedicated event SSID with 1 Gbps campus fibre.", "sort_order": 7},
    {"slug": "wheelchair-access", "name": "Wheelchair Accessible", "icon": "accessibility", "description": "Step-free ramp entry, lift access, and reserved bays.", "sort_order": 8},
    {"slug": "parking", "name": "Visitor Parking", "icon": "parking", "description": "Dedicated visitor car and coach parking near entrance.", "sort_order": 9},
    {"slug": "acoustic-panelling", "name": "Acoustic Panelling", "icon": "acoustics", "description": "Timber-baffle acoustic treatment for crisp speech clarity.", "sort_order": 10},
    {"slug": "changing-rooms", "name": "Athlete Changing Rooms", "icon": "locker", "description": "Separate changing rooms and lockers for sports meets.", "sort_order": 11},
    {"slug": "video-conferencing", "name": "Hybrid Video Conferencing", "icon": "video_call", "description": "4K conference camera bar and tabletop beam mics.", "sort_order": 12},
]

ADDONS_DATA: list[dict[str, Any]] = [
    {"slug": "chairs", "name": "Extra Banquet Chairs", "description": "Stackable cushioned chairs arranged to your seating plan.", "icon": "chairs", "unit": AddonUnit.PIECE.value, "price_paise": 2_500, "min_qty": 1, "max_qty": 500, "stock": 500, "default_tags": ["seating", "conference", "auditorium"]},
    {"slug": "tables", "name": "Utility & Banquet Tables", "description": "6-foot folding tables with navy linen skirts.", "icon": "tables", "unit": AddonUnit.PIECE.value, "price_paise": 15_000, "min_qty": 1, "max_qty": 100, "stock": 100, "default_tags": ["seating", "exhibition", "registration"]},
    {"slug": "wireless-mic", "name": "Wireless Microphone", "description": "Dual-channel UHF handheld or lapel wireless microphone.", "icon": "mic", "unit": AddonUnit.EVENT.value, "price_paise": 50_000, "min_qty": 1, "max_qty": 10, "stock": 12, "default_tags": ["audio", "stage"]},
    {"slug": "podium", "name": "Speaker Podium with Mic", "description": "Hardwood lectern podium fitted with dual gooseneck mics.", "icon": "podium", "unit": AddonUnit.EVENT.value, "price_paise": 100_000, "min_qty": 1, "max_qty": 2, "stock": 3, "default_tags": ["stage", "conference"]},
    {"slug": "lighting", "name": "Additional Stage Lighting", "description": "Supplementary LED wash and truss spotlight package.", "icon": "lighting", "unit": AddonUnit.EVENT.value, "price_paise": 350_000, "min_qty": 1, "max_qty": 2, "stock": 2, "default_tags": ["stage", "cultural"]},
    {"slug": "projector", "name": "LCD / Laser Projector", "description": "Portable 6,000-lumen projector with tripod or truss mount.", "icon": "projector", "unit": AddonUnit.EVENT.value, "price_paise": 250_000, "min_qty": 1, "max_qty": 2, "stock": 4, "default_tags": ["visual", "seminar"]},
    {"slug": "live-stream", "name": "Live Streaming Crew", "description": "Multi-camera switcher, capture desk, and campus technician.", "icon": "live_stream", "unit": AddonUnit.HOUR.value, "price_paise": 200_000, "min_qty": 1, "max_qty": 12, "stock": 1, "default_tags": ["av", "broadcast"]},
    {"slug": "stage-extension", "name": "Modular Stage Extension", "description": "Carpeted 16x8 ft modular stage apron with steps.", "icon": "stage", "unit": AddonUnit.EVENT.value, "price_paise": 400_000, "min_qty": 1, "max_qty": 1, "stock": 1, "default_tags": ["stage", "auditorium"]},
    {"slug": "ac-boost", "name": "Extended AC Boost", "description": "Early pre-cooling and high-capacity chiller booster.", "icon": "ac", "unit": AddonUnit.HOUR.value, "price_paise": 150_000, "min_qty": 1, "max_qty": 12, "stock": None, "default_tags": ["comfort"]},
    {"slug": "power-backup", "name": "Dedicated DG Power Backup", "description": "Standby dedicated diesel generator operator coverage.", "icon": "power", "unit": AddonUnit.EVENT.value, "price_paise": 300_000, "min_qty": 1, "max_qty": 1, "stock": None, "default_tags": ["power"]},
    {"slug": "speakers", "name": "Portable PA Speaker Pair", "description": "Active tripod-mounted PA speakers for foyer or breakout.", "icon": "speakers", "unit": AddonUnit.EVENT.value, "price_paise": 200_000, "min_qty": 1, "max_qty": 4, "stock": 4, "default_tags": ["audio"]},
    {"slug": "registration-desk", "name": "Registration Desk Setup", "description": "Foyer check-in counter with linen drape and stanchions.", "icon": "desk", "unit": AddonUnit.EVENT.value, "price_paise": 80_000, "min_qty": 1, "max_qty": 4, "stock": 6, "default_tags": ["foyer", "conference"]},
]


def _venues_spec() -> list[dict[str, Any]]:
    hours = default_venue_hours()
    return [
        {
            "slug": "main-auditorium",
            "name": "Main Auditorium",
            "category": "auditorium",
            "description": (
                "<p>SJB Institute of Technology's flagship <strong>1,000-seat auditorium</strong> "
                "featuring tiered acoustic seating, a full proscenium stage, dedicated backstage "
                "green rooms, and concert-grade audio-visual infrastructure.</p>"
                "<p>Ideal for convocations, national symposia, annual cultural festivals, and "
                "large-scale corporate keynote summits.</p>"
            ),
            "capacity": 1000,
            "location_text": "Central Academic Block, Ground Floor, SJBIT Campus, Kengeri",
            "booking_mode": BookingMode.REQUEST.value,
            "policy_name": "Principal only",
            "status": VenueStatus.ACTIVE.value,
            "buffer_minutes": 45,
            "min_lead_hours": 360,
            "max_advance_days": 30,
            "max_duration_hours": 14,
            "hours": hours,
            "tags": ["main_auditorium", "needs_principal", "flagship", "auditorium", "ac", "stage"],
            "rules_text": (
                "<ul><li>No food or beverages inside tiered seating; catering permitted in the foyer atrium only.</li>"
                "<li>Stage rig setup must finish 30 minutes prior to doors opening.</li>"
                "<li>External organisations must upload an authorised event letter.</li></ul>"
            ),
            "cleaning_fee_paise": 200_000,
            "sort_order": 1,
            "seating_layouts": {"theatre": 1000, "convocation": 850, "conference": 600},
            "facility_slugs": [
                "air-conditioning",
                "audio-system",
                "projection",
                "stage-lighting",
                "green-rooms",
                "power-backup",
                "wifi",
                "wheelchair-access",
                "parking",
                "acoustic-panelling",
            ],
            "addon_slugs": [
                "chairs",
                "tables",
                "wireless-mic",
                "podium",
                "lighting",
                "projector",
                "live-stream",
                "stage-extension",
                "ac-boost",
                "power-backup",
                "registration-desk",
            ],
            "rates": {
                RenterCategory.EXTERNAL_ORGANISATION.value: {
                    "hourly_paise": 650_000,
                    "half_day_paise": 3_000_000,
                    "full_day_paise": 5_000_000,
                    "half_day_hours": 6,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 15, "days": ["sat", "sun"]},
                },
                RenterCategory.EXTERNAL_INDIVIDUAL.value: {
                    "hourly_paise": 550_000,
                    "half_day_paise": 2_550_000,
                    "full_day_paise": 4_250_000,
                    "half_day_hours": 6,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 15, "days": ["sat", "sun"]},
                },
                RenterCategory.INTERNAL.value: {
                    "hourly_paise": 0,
                    "half_day_paise": 0,
                    "full_day_paise": 0,
                    "half_day_hours": 6,
                    "full_day_hours": 10,
                },
            },
        },
        {
            "slug": "sjbit-gallery",
            "name": "SJBIT Gallery",
            "category": "gallery",
            "description": (
                "<p>A sunlit contemporary <strong>exhibition and lecture gallery</strong> seating "
                "up to 150 guests with flexible modular furniture, high-ceiling acoustics, and "
                "wide glass views over the landscaped atrium courtyard.</p>"
            ),
            "capacity": 150,
            "location_text": "BGS Atrium Wing, First Floor, SJBIT Campus, Kengeri",
            "booking_mode": BookingMode.REQUEST.value,
            "policy_name": "Standard (either can approve)",
            "status": VenueStatus.ACTIVE.value,
            "buffer_minutes": 30,
            "min_lead_hours": 24,
            "max_advance_days": 30,
            "max_duration_hours": 12,
            "hours": hours,
            "tags": ["gallery", "exhibition", "ac", "daylight"],
            "rules_text": "<ul><li>Adhesive mounting on architectural walls is prohibited; use free-standing easels.</li></ul>",
            "cleaning_fee_paise": 75_000,
            "sort_order": 2,
            "seating_layouts": {"theatre": 150, "classroom": 90, "banquet": 100, "cabaret": 80},
            "facility_slugs": [
                "air-conditioning",
                "audio-system",
                "projection",
                "wifi",
                "wheelchair-access",
                "parking",
                "power-backup",
            ],
            "addon_slugs": [
                "chairs",
                "tables",
                "wireless-mic",
                "podium",
                "projector",
                "speakers",
                "registration-desk",
                "live-stream",
            ],
            "rates": {
                RenterCategory.EXTERNAL_ORGANISATION.value: {
                    "hourly_paise": 250_000,
                    "half_day_paise": 1_000_000,
                    "full_day_paise": 1_800_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.EXTERNAL_INDIVIDUAL.value: {
                    "hourly_paise": 210_000,
                    "half_day_paise": 850_000,
                    "full_day_paise": 1_550_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.INTERNAL.value: {"hourly_paise": 0, "half_day_paise": 0, "full_day_paise": 0, "half_day_hours": 5, "full_day_hours": 10},
            },
        },
        {
            "slug": "csc-seminar-hall",
            "name": "CSC Seminar Hall",
            "category": "seminar_hall",
            "description": (
                "<p>A purpose-built <strong>120-seat technical seminar hall</strong> in the Computer "
                "Science block with tiered seating, dual laser projection, and gigabit campus Wi-Fi.</p>"
            ),
            "capacity": 120,
            "location_text": "Computer Science & Engineering Block, 2nd Floor, SJBIT Campus",
            "booking_mode": BookingMode.REQUEST.value,
            "policy_name": "Standard (either can approve)",
            "status": VenueStatus.ACTIVE.value,
            "buffer_minutes": 30,
            "min_lead_hours": 24,
            "max_advance_days": 30,
            "max_duration_hours": 12,
            "hours": hours,
            "tags": ["seminar", "tech", "ac", "hackathon"],
            "rules_text": "<ul><li>Coordinate AV console handover with the assigned venue coordinator 15 minutes early.</li></ul>",
            "cleaning_fee_paise": 50_000,
            "sort_order": 3,
            "seating_layouts": {"theatre": 120, "classroom": 80},
            "facility_slugs": [
                "air-conditioning",
                "audio-system",
                "projection",
                "wifi",
                "power-backup",
                "wheelchair-access",
                "acoustic-panelling",
            ],
            "addon_slugs": [
                "chairs",
                "tables",
                "wireless-mic",
                "podium",
                "projector",
                "live-stream",
                "registration-desk",
                "power-backup",
            ],
            "rates": {
                RenterCategory.EXTERNAL_ORGANISATION.value: {
                    "hourly_paise": 200_000,
                    "half_day_paise": 800_000,
                    "full_day_paise": 1_400_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.EXTERNAL_INDIVIDUAL.value: {
                    "hourly_paise": 170_000,
                    "half_day_paise": 680_000,
                    "full_day_paise": 1_200_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.INTERNAL.value: {"hourly_paise": 0, "half_day_paise": 0, "full_day_paise": 0, "half_day_hours": 5, "full_day_hours": 10},
            },
        },
        {
            "slug": "dept-seminar-hall",
            "name": "Department Seminar Hall",
            "category": "seminar_hall",
            "description": (
                "<p>An intimate <strong>60-seat academic seminar room</strong> with warm oak acoustic "
                "panelling and smart interactive display wall. Available for <strong>instant booking</strong>.</p>"
            ),
            "capacity": 60,
            "location_text": "Academic Block B, First Floor, SJBIT Campus, Kengeri",
            "booking_mode": BookingMode.INSTANT.value,
            "policy_name": None,
            "status": VenueStatus.ACTIVE.value,
            "buffer_minutes": 30,
            "min_lead_hours": 12,
            "max_advance_days": 30,
            "max_duration_hours": 10,
            "hours": hours,
            "tags": ["instant", "seminar", "workshop", "ac"],
            "rules_text": "<ul><li>Instant booking holds the slot for 15 minutes during payment checkout.</li></ul>",
            "cleaning_fee_paise": 35_000,
            "sort_order": 4,
            "seating_layouts": {"theatre": 60, "classroom": 45, "cabaret": 36},
            "facility_slugs": [
                "air-conditioning",
                "projection",
                "wifi",
                "power-backup",
                "wheelchair-access",
            ],
            "addon_slugs": [
                "chairs",
                "tables",
                "wireless-mic",
                "podium",
                "projector",
                "speakers",
                "registration-desk",
            ],
            "rates": {
                RenterCategory.EXTERNAL_ORGANISATION.value: {
                    "hourly_paise": 120_000,
                    "half_day_paise": 480_000,
                    "full_day_paise": 850_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.EXTERNAL_INDIVIDUAL.value: {
                    "hourly_paise": 100_000,
                    "half_day_paise": 400_000,
                    "full_day_paise": 720_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.INTERNAL.value: {"hourly_paise": 0, "half_day_paise": 0, "full_day_paise": 0, "half_day_hours": 5, "full_day_hours": 10},
            },
        },
        {
            "slug": "indoor-stadium",
            "name": "Indoor Stadium",
            "category": "sports",
            "description": (
                "<p>A spacious <strong>800-spectator indoor multipurpose arena</strong> with competition-grade "
                "maple hardwood flooring, high-bay daylighting, athlete changing rooms, and gallery bleachers.</p>"
            ),
            "capacity": 800,
            "location_text": "Sports & Recreation Complex, SJBIT Campus, Kengeri",
            "booking_mode": BookingMode.REQUEST.value,
            "policy_name": "Principal only",
            "status": VenueStatus.ACTIVE.value,
            "buffer_minutes": 45,
            "min_lead_hours": 48,
            "max_advance_days": 30,
            "max_duration_hours": 14,
            "hours": hours,
            "tags": ["sports", "arena", "needs_principal", "large"],
            "rules_text": "<ul><li>Non-marking athletic footwear is mandatory on the hardwood court surface.</li></ul>",
            "cleaning_fee_paise": 150_000,
            "sort_order": 5,
            "seating_layouts": {"theatre": 800, "tournament": 650},
            "facility_slugs": [
                "audio-system",
                "changing-rooms",
                "power-backup",
                "parking",
                "wheelchair-access",
                "wifi",
            ],
            "addon_slugs": [
                "chairs",
                "tables",
                "wireless-mic",
                "speakers",
                "lighting",
                "live-stream",
                "power-backup",
                "registration-desk",
            ],
            "rates": {
                RenterCategory.EXTERNAL_ORGANISATION.value: {
                    "hourly_paise": 450_000,
                    "half_day_paise": 2_000_000,
                    "full_day_paise": 3_500_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 15, "days": ["sat", "sun"]},
                },
                RenterCategory.EXTERNAL_INDIVIDUAL.value: {
                    "hourly_paise": 380_000,
                    "half_day_paise": 1_700_000,
                    "full_day_paise": 3_000_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 15, "days": ["sat", "sun"]},
                },
                RenterCategory.INTERNAL.value: {"hourly_paise": 0, "half_day_paise": 0, "full_day_paise": 0, "half_day_hours": 5, "full_day_hours": 10},
            },
        },
        {
            "slug": "board-room",
            "name": "Board Room",
            "category": "conference",
            "description": (
                "<p>A quiet, executive <strong>24-seat walnut conference suite</strong> equipped with "
                "integrated 4K video conferencing, acoustic ceiling baffles, and instantaneous booking confirmation.</p>"
            ),
            "capacity": 24,
            "location_text": "Administrative Block, First Floor, SJBIT Campus, Kengeri",
            "booking_mode": BookingMode.INSTANT.value,
            "policy_name": None,
            "status": VenueStatus.ACTIVE.value,
            "buffer_minutes": 15,
            "min_lead_hours": 6,
            "max_advance_days": 30,
            "max_duration_hours": 10,
            "hours": hours,
            "tags": ["instant", "executive", "conference", "ac"],
            "rules_text": "<ul><li>Instant booking available for board meetings, interviews, and executive reviews.</li></ul>",
            "cleaning_fee_paise": 25_000,
            "sort_order": 6,
            "seating_layouts": {"boardroom": 24},
            "facility_slugs": [
                "air-conditioning",
                "video-conferencing",
                "wifi",
                "power-backup",
                "acoustic-panelling",
                "wheelchair-access",
            ],
            "addon_slugs": [
                "wireless-mic",
                "projector",
                "ac-boost",
                "registration-desk",
            ],
            "rates": {
                RenterCategory.EXTERNAL_ORGANISATION.value: {
                    "hourly_paise": 100_000,
                    "half_day_paise": 400_000,
                    "full_day_paise": 700_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.EXTERNAL_INDIVIDUAL.value: {
                    "hourly_paise": 85_000,
                    "half_day_paise": 350_000,
                    "full_day_paise": 600_000,
                    "half_day_hours": 5,
                    "full_day_hours": 10,
                    "weekend_rule": {"type": "percent", "value": 10, "days": ["sat", "sun"]},
                },
                RenterCategory.INTERNAL.value: {"hourly_paise": 0, "half_day_paise": 0, "full_day_paise": 0, "half_day_hours": 5, "full_day_hours": 10},
            },
        },
    ]


CMS_DEFAULTS: dict[str, dict[str, Any]] = {
    "banners": {
        "items": [
            {
                "id": "banner-main-auditorium",
                "title": "Main Auditorium for landmark convocations",
                "subtitle": "1,000 tiered seats, concert acoustics, and dedicated campus support in Kengeri.",
                "link_slug": "main-auditorium",
                "order": 1,
                "active": True,
            },
            {
                "id": "banner-instant-rooms",
                "title": "Instant booking for seminar halls & board rooms",
                "subtitle": "Reserve the Board Room or Department Seminar Hall and confirm online in minutes.",
                "link_slug": "dept-seminar-hall",
                "order": 2,
                "active": True,
            },
            {
                "id": "banner-gallery",
                "title": "Curated gallery & exhibition colonnade",
                "subtitle": "Natural window light for technical expos, symposia, and institutional showcases.",
                "link_slug": "sjbit-gallery",
                "order": 3,
                "active": True,
            },
        ]
    },
    "faqs": {
        "groups": [
            {
                "title": "Booking & Approvals",
                "items": [
                    {
                        "q": "Which venues confirm instantly vs requiring office approval?",
                        "a": "The Department Seminar Hall and Board Room support instant booking. Larger venues like the Main Auditorium, SJBIT Gallery, CSC Seminar Hall, and Indoor Stadium require College Administration and/or Principal review.",
                    },
                    {
                        "q": "How far in advance can external organisations book?",
                        "a": "Standard advance booking is open up to 30 days ahead, subject to academic schedules and campus blackout dates.",
                    },
                ],
            },
            {
                "title": "Pricing, GST & Security Deposit",
                "items": [
                    {
                        "q": "Is the security deposit taxable or refundable?",
                        "a": "Security deposits are collected as a separate refundable line without GST and are released within 72 hours after event completion following venue inspection.",
                    },
                    {
                        "q": "Do external organisations receive a GST tax invoice?",
                        "a": "Yes. A downloadable GST tax invoice is generated immediately upon payment confirmation; enter your GSTIN in Profile before checkout if applicable.",
                    },
                ],
            },
        ]
    },
    "terms": {
        "title": "SJB Institute of Technology — Venue Booking Terms & Conditions",
        "body_html": (
            "<p>All external bookings at SJB Institute of Technology, Kengeri, Bengaluru are subject "
            "to institutional conduct guidelines, approved seating capacities, and operating hours.</p>"
            "<ul><li>No political rallies, fireworks, or open flames are permitted anywhere on campus.</li>"
            "<li>Equipment and furniture add-ons must be requested before final payment.</li>"
            "<li>Institute priority reservations take precedence in academic emergencies with a full refund.</li></ul>"
        ),
    },
    "privacy": {
        "title": "Privacy Policy",
        "body_html": (
            "<p>SJB Institute of Technology collects renter identity, organisation letters, GST billing details, "
            "and booking logs solely to administer venue approvals, payments, campus security passes, and statutory invoices.</p>"
        ),
    },
    "cancellation_policy": {
        "title": "Cancellation & Rescheduling Policy",
        "body_html": (
            "<p>Refund percentages are calculated automatically from the hours remaining before the scheduled "
            "event start time according to the live institutional tier schedule shown below.</p>"
        ),
        "note": "Placeholder institutional defaults — adjustable anytime in Super Admin.",
    },
    "empty_states": {
        "bookings_upcoming": "No upcoming events scheduled yet. Explore our campus venues to begin a reservation.",
        "bookings_pending": "All booking requests have been processed. Your new requests will appear here.",
        "favourites": "Save venues you revisit often so they stay one tap away.",
        "search_results": "No venues matched those filters. Try widening the capacity or date window.",
        "reviews": "No published reviews for this venue yet.",
    },
    "onboarding": {
        "steps": [
            {"numeral": "01", "title": "Explore", "line": "Browse verified campus halls with live pricing and availability."},
            {"numeral": "02", "title": "Customise", "line": "Describe your event or pick facilities and add-ons tailored to your guest count."},
            {"numeral": "03", "title": "Book", "line": "Request approval or confirm instantly, pay securely, and receive your QR pass."},
        ]
    },
}


CUSTOMISER_FORM_SCHEMA: dict[str, Any] = {
    "title": "Plan your event",
    "description": "Tell us your capacity, tech needs, and budget to find the best-fit campus venue.",
    "sections": [
        {"key": "event", "title": "Event & Audience", "order": 1},
        {"key": "stage_tech", "title": "Stage & Technology", "order": 2},
        {"key": "comfort", "title": "Comfort & Accessibility", "order": 3},
        {"key": "budget_time", "title": "Budget & Timing", "order": 4},
    ],
    "fields": [
        {
            "type": "single_choice",
            "key": "event_type",
            "label": "What type of event are you hosting?",
            "section": "event",
            "order": 1,
            "required": True,
            "maps_to": "category",
            "options": [
                {"value": "conference", "label": "Conference / Summit", "icon": "podium"},
                {"value": "seminar", "label": "Technical Seminar / Workshop", "icon": "projector"},
                {"value": "cultural", "label": "Annual Day / Cultural", "icon": "lighting"},
                {"value": "exhibition", "label": "Exhibition / Expo", "icon": "gallery"},
                {"value": "sports", "label": "Indoor Sports Meet", "icon": "sports"},
                {"value": "meeting", "label": "Executive Board Meeting", "icon": "meeting"},
            ],
        },
        {
            "type": "slider",
            "key": "occupancy",
            "label": "Expected attendance",
            "section": "event",
            "order": 2,
            "required": True,
            "min": 10,
            "max": 1000,
            "step": 10,
            "unit": "guests",
            "default": 100,
            "maps_to": "capacity",
        },
        {
            "type": "toggle",
            "key": "stage_area",
            "label": "Do you need a formal stage or podium area?",
            "section": "stage_tech",
            "order": 3,
            "default": False,
            "maps_to": "tag:stage",
        },
        {
            "type": "chips",
            "key": "facilities",
            "label": "Audio, visual & technical facilities needed",
            "section": "stage_tech",
            "order": 4,
            "multi": True,
            "maps_to": "facilities",
            "options": [
                {"value": "audio-system", "label": "Microphones & PA Speakers", "icon": "speakers"},
                {"value": "projection", "label": "LCD / Laser Projector", "icon": "projector"},
                {"value": "stage-lighting", "label": "Stage Lighting", "icon": "lighting"},
                {"value": "video-conferencing", "label": "Live Streaming / Hybrid AV", "icon": "video_call"},
                {"value": "wifi", "label": "High-Speed Wi-Fi", "icon": "wifi"},
            ],
        },
        {
            "type": "toggle",
            "key": "air_conditioning",
            "label": "Air conditioning required",
            "section": "comfort",
            "order": 5,
            "default": True,
            "maps_to": "facility:air-conditioning",
        },
        {
            "type": "toggle",
            "key": "accessibility_needs",
            "label": "Step-free wheelchair accessibility required",
            "section": "comfort",
            "order": 6,
            "default": False,
            "maps_to": "facility:wheelchair-access",
        },
        {
            "type": "number",
            "key": "budget_inr",
            "label": "Target rental budget (INR)",
            "help": "Approximate venue budget before refundable deposit.",
            "section": "budget_time",
            "order": 7,
            "min": 2000,
            "max": 500000,
            "step": 1000,
            "unit": "INR",
            "default": 40000,
            "maps_to": "budget_paise",
        },
        {
            "type": "dropdown",
            "key": "duration_mode",
            "label": "Preferred booking duration",
            "section": "budget_time",
            "order": 8,
            "required": True,
            "default": "half_day",
            "maps_to": "duration",
            "options": [
                {"value": "hourly", "label": "2–3 hours (hourly)"},
                {"value": "half_day", "label": "Half day (5–6 hours)"},
                {"value": "full_day", "label": "Full day (8–10 hours)"},
                {"value": "multi_day", "label": "Multi-day event"},
            ],
        },
        {
            "type": "text",
            "key": "date_window",
            "label": "Preferred date or weekend",
            "placeholder": "e.g., Next Saturday morning",
            "section": "budget_time",
            "order": 9,
            "maps_to": "date_window",
        },
    ],
}

PROFILE_FORM_SCHEMA: dict[str, Any] = {
    "title": "Renter Profile",
    "description": "Information shown to College Administration during booking review and GST invoicing.",
    "sections": [
        {"key": "personal", "title": "Personal & Visual", "order": 1},
        {"key": "organisation", "title": "Organisation & Billing", "order": 2},
    ],
    "fields": [
        {"type": "image_upload", "key": "photo_url", "label": "Profile photo", "section": "personal", "order": 1, "max_files": 1},
        {"type": "image_upload", "key": "banner_url", "label": "Institution banner", "section": "personal", "order": 2, "max_files": 1},
        {"type": "text", "key": "profession", "label": "Role / Profession", "section": "personal", "order": 3, "required": True},
        {"type": "text", "key": "organisation", "label": "Organisation / Institution name", "section": "organisation", "order": 4},
        {"type": "long_text", "key": "org_description", "label": "About your organisation", "section": "organisation", "order": 5, "max_length": 1000},
        {"type": "url", "key": "website_url", "label": "Organisation website", "placeholder": "https://example.org", "section": "organisation", "order": 6},
        {"type": "text", "key": "gstin", "label": "GSTIN (optional, for B2B tax invoice)", "section": "organisation", "order": 7, "max_length": 15},
        {"type": "long_text", "key": "billing_address", "label": "Billing address", "section": "organisation", "order": 8, "max_length": 500},
    ],
}


async def seed_coordinator_and_profile_updates(db: AsyncSession) -> None:
    coord_role = (
        await db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()

    coord_email = "coordinator@sjbit.edu.in"
    coord_user = (
        await db.execute(select(User).where(User.email == coord_email))
    ).scalar_one_or_none()
    if coord_user is None:
        coord_user = User(
            name="CSC Venue Coordinator (SJBIT)",
            email=coord_email,
            role_type=UserRoleType.STAFF.value,
            auth_providers=[AuthProvider.PASSWORD.value],
            password_hash=hash_password("SjbCoord@2026!"),
            is_verified=True,
        )
        db.add(coord_user)
        await db.flush()
        db.add(Profile(user_id=coord_user.id, organisation="SJB Institute of Technology"))
        db.add(UserRole(user_id=coord_user.id, role_id=coord_role.id))
        db.add(
            StaffTotp(
                user_id=coord_user.id,
                encrypted_secret=encrypt_secret(deterministic_dev_totp_secret(coord_email)),
                is_enabled=True,
                confirmed_at=utc_now(),
                recovery_codes_hashes=[],
            )
        )
        await db.flush()

    # Ensure all 5 demo renter profiles have distinct realistic organisations, professions, GSTINs, and addresses
    demo_profile_defaults: dict[str, dict[str, str | None]] = {
        "renter.org@example.com": {
            "organisation": "SJBIT IEEE Student Branch",
            "profession": "Chair, Student Chapter",
            "gstin": "29AAACI4321F1Z2",
            "billing_address": "IEEE Student Chapter Office, Academic Block A, Kengeri, Bengaluru 560060",
        },
        "renter.person@example.com": {
            "organisation": "Kengeri Fine Arts Collective",
            "profession": "Event Curator",
            "gstin": None,
            "billing_address": "No. 42, 4th Main, Kengeri Satellite Town, Bengaluru 560060",
        },
        "renter.cse@example.com": {
            "organisation": "CSE Research & Dev Forum",
            "profession": "Faculty Convener",
            "gstin": "29AAACS5521B1Z9",
            "billing_address": "Dept. of Computer Science & Engineering, SJBIT Campus, Bengaluru 560060",
        },
        "renter.sports@example.com": {
            "organisation": "Bengaluru District Sports Academy",
            "profession": "Tournament Director",
            "gstin": "29AABCB8821D1Z4",
            "billing_address": "No. 14, Sports Complex Road, Rajarajeshwari Nagar, Bengaluru 560098",
        },
        "renter.club@example.com": {
            "organisation": "Rotary Club of Kengeri",
            "profession": "Programme Convenor",
            "gstin": "29AABCR1234F1Z5",
            "billing_address": "No. 18, Mysore Road, Kengeri Satellite Town, Bengaluru 560060",
        },
    }
    for email, meta in demo_profile_defaults.items():
        renter_user = (
            await db.execute(select(User).where(User.email == email))
        ).scalar_one_or_none()
        if renter_user is None:
            continue
        prof = (
            await db.execute(select(Profile).where(Profile.user_id == renter_user.id))
        ).scalar_one_or_none()
        if prof is None:
            prof = Profile(user_id=renter_user.id)
            db.add(prof)
        is_legacy_org_stamp = email == "renter.org@example.com" and (
            prof.organisation in {"Rotary Club of Kengeri", "Karnataka Tech Association"}
            or prof.gstin == "29AABCR1234F1Z5"
        )
        if is_legacy_org_stamp or not prof.organisation:
            prof.organisation = meta["organisation"]
        if is_legacy_org_stamp or not prof.profession:
            prof.profession = meta["profession"]
        if (is_legacy_org_stamp or not prof.gstin) and meta["gstin"] is not None:
            prof.gstin = meta["gstin"]
        if is_legacy_org_stamp or not prof.billing_address:
            prof.billing_address = meta["billing_address"]
        if not prof.billing_state_code:
            prof.billing_state_code = "29"
        if not prof.billing_state_name:
            prof.billing_state_name = "Karnataka"
    await db.flush()


async def seed_facilities_and_addons(
    db: AsyncSession,
) -> tuple[dict[str, Facility], dict[str, Addon]]:
    existing_fac = {
        f.slug: f for f in (await db.execute(select(Facility))).scalars().all()
    }
    fac_map: dict[str, Facility] = {}
    for item in FACILITIES_DATA:
        fac = existing_fac.get(item["slug"])
        if fac is None:
            fac = Facility(**item)
            db.add(fac)
            await db.flush()
        fac_map[item["slug"]] = fac

    existing_addons = {
        a.slug: a for a in (await db.execute(select(Addon))).scalars().all()
    }
    addon_map: dict[str, Addon] = {}
    for item in ADDONS_DATA:
        addon = existing_addons.get(item["slug"])
        if addon is None:
            addon = Addon(**item)
            db.add(addon)
            await db.flush()
            await EntityPublishingService.record_initial_version(
                db,
                entity_type="addon",
                entity_id=str(addon.id),
                snapshot={
                    "slug": addon.slug,
                    "name": addon.name,
                    "unit": addon.unit,
                    "price_paise": addon.price_paise,
                    "min_qty": addon.min_qty,
                    "max_qty": addon.max_qty,
                    "stock": addon.stock,
                    "is_active": addon.is_active,
                },
                actor=None,
                status_val=VersionedDocStatus.PUBLISHED,
                change_note="Seeded catalogue item",
            )
        addon_map[item["slug"]] = addon
    return fac_map, addon_map


async def seed_venues_and_rates(
    db: AsyncSession,
    fac_map: dict[str, Facility],
    addon_map: dict[str, Addon],
) -> dict[str, Venue]:
    policies = {
        p.name: p for p in (await db.execute(select(ApprovalPolicy))).scalars().all()
    }
    existing_venues = {
        v.slug: v for v in (await db.execute(select(Venue))).scalars().all()
    }
    venue_map: dict[str, Venue] = {}

    for spec in _venues_spec():
        slug = str(spec["slug"])
        venue = existing_venues.get(slug)
        policy = policies.get(spec["policy_name"]) if spec["policy_name"] else None
        if venue is None:
            venue = Venue(
                slug=slug,
                name=spec["name"],
                category=spec["category"],
                description=spec["description"],
                capacity=spec["capacity"],
                location_text=spec["location_text"],
                booking_mode=spec["booking_mode"],
                approval_policy_id=policy.id if policy else None,
                status=spec["status"],
                buffer_minutes=spec["buffer_minutes"],
                min_lead_hours=spec["min_lead_hours"],
                max_advance_days=spec["max_advance_days"],
                max_duration_hours=spec["max_duration_hours"],
                hours=spec["hours"],
                tags=spec["tags"],
                rules_text=spec["rules_text"],
                cleaning_fee_paise=0,
                sort_order=spec["sort_order"],
            )
            db.add(venue)
            await db.flush()

            for f_slug in spec["facility_slugs"]:
                db.add(VenueFacility(venue_id=venue.id, facility_id=fac_map[f_slug].id))
            for a_slug in spec["addon_slugs"]:
                db.add(VenueAddon(venue_id=venue.id, addon_id=addon_map[a_slug].id))
            org_rates = spec["rates"][RenterCategory.EXTERNAL_ORGANISATION.value]
            for cat, rc_spec in spec["rates"].items():
                eff = (
                    org_rates
                    if cat == RenterCategory.EXTERNAL_INDIVIDUAL.value
                    else rc_spec
                )
                db.add(
                    RateCard(
                        venue_id=venue.id,
                        renter_category=cat,
                        hourly_paise=eff["hourly_paise"],
                        half_day_paise=eff["half_day_paise"],
                        full_day_paise=eff["full_day_paise"],
                        half_day_hours=eff["half_day_hours"],
                        full_day_hours=eff["full_day_hours"],
                        weekend_rule=eff.get("weekend_rule"),
                        is_active=True,
                    )
                )
            await EntityPublishingService.record_initial_version(
                db,
                entity_type="venue",
                entity_id=str(venue.id),
                snapshot={
                    "slug": venue.slug,
                    "name": venue.name,
                    "category": venue.category,
                    "description": venue.description,
                    "capacity": venue.capacity,
                    "location_text": venue.location_text,
                    "booking_mode": venue.booking_mode,
                    "approval_policy_id": str(venue.approval_policy_id) if venue.approval_policy_id else None,
                    "status": venue.status,
                    "buffer_minutes": venue.buffer_minutes,
                    "min_lead_hours": venue.min_lead_hours,
                    "max_advance_days": venue.max_advance_days,
                    "max_duration_hours": venue.max_duration_hours,
                    "hours": venue.hours,
                    "tags": venue.tags,
                    "rules_text": venue.rules_text,
                    "cleaning_fee_paise": venue.cleaning_fee_paise,
                    "sort_order": venue.sort_order,
                    "seating_layouts": spec["seating_layouts"],
                },
                actor=None,
                status_val=VersionedDocStatus.PUBLISHED,
                change_note="Initial seeded venue",
            )
        venue_map[slug] = venue

    # Assign coordinator@sjbit.edu.in to CSC Seminar Hall
    coord_user = (
        await db.execute(select(User).where(User.email == "coordinator@sjbit.edu.in"))
    ).scalar_one_or_none()
    csc_venue = venue_map.get("csc-seminar-hall")
    if coord_user is not None and csc_venue is not None:
        existing_assign = (
            await db.execute(
                select(UserVenueAssignment).where(
                    UserVenueAssignment.user_id == coord_user.id,
                    UserVenueAssignment.venue_id == csc_venue.id,
                )
            )
        ).scalar_one_or_none()
        if existing_assign is None:
            db.add(UserVenueAssignment(user_id=coord_user.id, venue_id=csc_venue.id))

    await db.flush()
    return venue_map


async def seed_pricing_rules(db: AsyncSession) -> None:
    existing = {
        r.name for r in (await db.execute(select(PricingRule))).scalars().all()
    }
    defaults: list[dict[str, Any]] = [
        {
            "name": "Multi-day conference discount (3+ days)",
            "scope": PricingRuleScope.GLOBAL.value,
            "type": PricingRuleType.DISCOUNT.value,
            "config": {"percent": 10, "min_duration_days": 3, "applies_to": "rental"},
            "priority": 10,
            "is_active": True,
        },
        {
            "name": "Academic Partner Promo Code",
            "scope": PricingRuleScope.GLOBAL.value,
            "type": PricingRuleType.DISCOUNT.value,
            "config": {"percent": 15, "code": "SJBPARTNER15", "applies_to": "rental"},
            "priority": 20,
            "is_active": True,
        },
    ]
    for item in defaults:
        if item["name"] not in existing:
            db.add(PricingRule(**item))
    await db.flush()


async def seed_cms_and_forms(db: AsyncSession) -> None:
    now = utc_now()
    for key, content in CMS_DEFAULTS.items():
        existing = (
            await db.execute(
                select(CmsBlock).where(
                    CmsBlock.key == key,
                    CmsBlock.locale == Locale.EN.value,
                    CmsBlock.version == 1,
                )
            )
        ).scalar_one_or_none()
        if existing is None:
            db.add(
                CmsBlock(
                    key=key,
                    locale=Locale.EN.value,
                    content=content,
                    version=1,
                    status=VersionedDocStatus.PUBLISHED.value,
                    published_at=now,
                )
            )
            db.add(
                ContentVersion(
                    content_key=key,
                    locale=Locale.EN.value,
                    version=1,
                    content=content,
                    status=VersionedDocStatus.PUBLISHED.value,
                    change_note="Seeded initial content",
                    created_at=now,
                )
            )

    forms_map = {
        FormKey.CUSTOMISER.value: CUSTOMISER_FORM_SCHEMA,
        FormKey.PROFILE.value: PROFILE_FORM_SCHEMA,
    }
    for fkey, fschema in forms_map.items():
        existing_form = (
            await db.execute(
                select(FormDefinition).where(
                    FormDefinition.key == fkey, FormDefinition.version == 1
                )
            )
        ).scalar_one_or_none()
        if existing_form is None:
            db.add(
                FormDefinition(
                    key=fkey,
                    version=1,
                    schema=fschema,
                    status=VersionedDocStatus.PUBLISHED.value,
                    published_at=now,
                )
            )
            db.add(
                FormVersion(
                    form_key=fkey,
                    version=1,
                    schema=fschema,
                    status=VersionedDocStatus.PUBLISHED.value,
                    change_note="Seeded initial form schema",
                    created_at=now,
                )
            )
    await db.flush()


async def seed_meeting_slots_and_notifications(db: AsyncSession) -> None:
    existing_slots = list((await db.execute(select(MeetingSlot))).scalars().all())
    if not existing_slots:
        for dow in range(6):  # Mon..Sat
            db.add(
                MeetingSlot(
                    day_of_week=dow,
                    start_time="10:00",
                    end_time="12:30",
                    slot_minutes=30,
                    is_active=True,
                )
            )
            db.add(
                MeetingSlot(
                    day_of_week=dow,
                    start_time="14:30",
                    end_time="17:00",
                    slot_minutes=30,
                    is_active=True,
                )
            )

    existing_tpls = {
        (t.event, t.channel, t.locale)
        for t in (await db.execute(select(NotificationTemplate))).scalars().all()
    }
    for event in NotificationEvent:
        title = event.value.replace("_", " ").title()
        for channel in NotificationChannel:
            key = (event.value, channel.value, Locale.EN.value)
            if key in existing_tpls:
                continue
            subj = (
                f"SJB Venue Hub: {title} ({{booking_reference}})"
                if channel == NotificationChannel.EMAIL
                else None
            )
            body = (
                f"Hello {{renter_name}}, update regarding {{venue_name}} "
                f"({{booking_reference}}): {title}. Schedule: {{schedule_ist}}."
            )
            db.add(
                NotificationTemplate(
                    event=event.value,
                    channel=channel.value,
                    locale=Locale.EN.value,
                    subject=subj,
                    body_template=body,
                    variables=[
                        "renter_name",
                        "venue_name",
                        "booking_reference",
                        "schedule_ist",
                        "payment_deadline_ist",
                        "amount_inr",
                    ],
                    is_active=True,
                )
            )
    await db.flush()


async def run_seed_catalog(db: AsyncSession) -> dict[str, uuid.UUID]:
    await seed_coordinator_and_profile_updates(db)
    fac_map, addon_map = await seed_facilities_and_addons(db)
    venue_map = await seed_venues_and_rates(db, fac_map, addon_map)
    await seed_pricing_rules(db)
    await seed_cms_and_forms(db)
    await seed_meeting_slots_and_notifications(db)
    await db.commit()
    return {slug: v.id for slug, v in venue_map.items()}


async def _main() -> None:
    configure_logging()
    factory = get_session_factory()
    async with factory() as session:
        await run_seed_min(session)
        venues = await run_seed_catalog(session)
    await get_engine().dispose()
    logger.info("seed_catalog_complete", venue_count=len(venues))


if __name__ == "__main__":
    asyncio.run(_main())

"""Hard filters, deterministic scoring, layout/add-on suggestions, and structured facts."""

import math
import uuid
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from typing import Any

from app.core.enums import RenterCategory
from app.core.models.venues import (
    Addon,
    Facility,
    PricingRule,
    RateCard,
    Venue,
    VenueAddon,
    VenueMedia,
)
from app.core.money import format_inr
from app.core.time import ensure_utc, to_ist
from app.modules.customiser.pricing_helper import AddonQuoteInput, estimate_venue_price
from app.modules.customiser.rules_parser import (
    normalize_customiser_answers,
    normalize_facility_slug,
    parse_with_rules,
    strip_html_text,
)
from app.modules.customiser.schemas import (
    BookingPrefill,
    BookingPrefillAddon,
    DateRangePrefill,
    MissingFieldPrompt,
    SuggestedAddon,
    VenueCoverInfo,
    VenueRecommendation,
    VenueSummary,
)

DEFAULT_WEIGHTS: dict[str, float] = {
    "capacity": 0.30,
    "facilities": 0.25,
    "budget": 0.20,
    "availability": 0.15,
    "extras": 0.10,
}

_FACILITY_ALIASES: dict[str, set[str]] = {
    "microphone": {"microphone", "microphones", "mic", "wireless_mic", "wireless-mic", "audio", "audio_system", "audio-system"},
    "speakers": {"speakers", "sound_system", "sound-system", "pa_system", "pa-system", "audio", "audio_system", "audio-system"},
    "audio": {"audio", "audio_system", "audio-system", "speakers", "microphone", "sound_system", "sound-system", "pa_system", "pa-system"},
    "lighting": {"lighting", "stage_lighting", "stage-lighting", "spotlights"},
    "projector": {"projector", "lcd_projector", "lcd-projector", "projection", "screen", "av", "display"},
    "live_streaming": {"live_streaming", "live-streaming", "live_stream", "live-stream", "livestream", "streaming", "recording", "video_conferencing", "video-conferencing"},
    "wifi": {"wifi", "wi-fi", "internet", "lan"},
    "power_backup": {"power_backup", "power-backup", "generator", "ups", "dg"},
    "green_room": {"green_room", "green-room", "green_rooms", "green-rooms", "backstage", "changing_room"},
    "changing_rooms": {"changing_rooms", "changing-rooms", "changing_room", "changing-room", "locker"},
    "parking": {"parking", "car_parking", "car-parking", "valet"},
    "stage": {"stage", "stage_area", "stage-area", "dais", "podium"},
    "ac": {"ac", "air_conditioning", "air-conditioning", "air_conditioned", "air-conditioned"},
    "accessibility": {"accessibility", "accessibility_needs", "wheelchair", "wheelchair_access", "wheelchair-access", "lift", "ramp"},
}

_DURATION_MODE_HOURS: dict[str, int] = {
    "hourly": 3,
    "half_day": 5,
    "full_day": 8,
    "multi_day": 16,
}

_SPORTS_KEYWORDS: frozenset[str] = frozenset(
    {
        "sports",
        "badminton",
        "table_tennis",
        "chess",
        "carrom",
        "basketball",
        "volleyball",
        "indoor_games",
        "tournament",
    }
)


def compute_base_rates(rate_cards: list[RateCard]) -> dict[str, dict[str, int | None]]:
    """Summarize hourly, half-day, and full-day base rates across renter categories."""
    summary: dict[str, dict[str, int | None]] = {}
    for rc in rate_cards:
        if rc.is_active is False:
            continue
        summary[rc.renter_category] = {
            "hourly_paise": int(rc.hourly_paise) if rc.hourly_paise is not None else None,
            "half_day_paise": int(rc.half_day_paise) if rc.half_day_paise is not None else None,
            "full_day_paise": int(rc.full_day_paise) if rc.full_day_paise is not None else None,
            "half_day_hours": int(rc.half_day_hours) if rc.half_day_hours is not None else 4,
            "full_day_hours": int(rc.full_day_hours) if rc.full_day_hours is not None else 8,
        }
    return summary


@dataclass(slots=True)
class VenueCandidateData:
    venue: Venue
    cover_media: VenueMedia | None
    facilities: list[Facility]
    addons: list[tuple[Addon, VenueAddon]]
    rate_cards: list[RateCard]
    is_free: bool = True
    nearest_alt_start: datetime | None = None
    nearest_alt_end: datetime | None = None
    description: str = ""
    rules_text: str | None = None
    category: str | None = None
    tags: list[str] = field(default_factory=list)
    seating_layouts: dict[str, int] = field(default_factory=dict)
    booking_mode: str = "request"
    facility_names: list[str] = field(default_factory=list)
    facility_slugs: list[str] = field(default_factory=list)
    base_rates: dict[str, dict[str, int | None]] = field(default_factory=dict)

    def __post_init__(self) -> None:
        if not self.description and self.venue.description:
            self.description = strip_html_text(self.venue.description)
        if self.rules_text is None and self.venue.rules_text:
            cleaned = strip_html_text(self.venue.rules_text)
            self.rules_text = cleaned or None
        if self.category is None:
            self.category = self.venue.category
        if not self.tags and self.venue.tags:
            self.tags = [str(t) for t in self.venue.tags]
        if self.booking_mode == "request" and self.venue.booking_mode:
            self.booking_mode = self.venue.booking_mode
        if not self.facility_names and self.facilities:
            self.facility_names = [f.name for f in self.facilities]
        if not self.facility_slugs and self.facilities:
            self.facility_slugs = [f.slug for f in self.facilities]
        if not self.base_rates and self.rate_cards:
            self.base_rates = compute_base_rates(self.rate_cards)


VenueCandidate = VenueCandidateData


def normalize_weights(raw_weights: dict[str, Any] | None) -> dict[str, float]:
    base = dict(DEFAULT_WEIGHTS)
    if raw_weights:
        for k in base:
            if k in raw_weights and raw_weights[k] is not None:
                base[k] = max(0.0, float(raw_weights[k]))
    total = sum(base.values())
    if total <= 0:
        return dict(DEFAULT_WEIGHTS)
    return {k: v / total for k, v in base.items()}


def extract_venue_feature_slugs(venue: Venue, facilities: list[Facility]) -> set[str]:
    slugs: set[str] = set()
    for f in facilities:
        raw = f.slug.lower()
        slugs.add(raw)
        slugs.add(raw.replace("-", "_"))
        slugs.add(normalize_facility_slug(raw))
    for tag in venue.tags or []:
        raw_t = str(tag).lower()
        slugs.add(raw_t)
        slugs.add(raw_t.replace("-", "_"))
        slugs.add(normalize_facility_slug(raw_t))
    if venue.category:
        slugs.add(venue.category.lower())
    expanded = set(slugs)
    for canonical, aliases in _FACILITY_ALIASES.items():
        if slugs & aliases or canonical in slugs:
            expanded.add(canonical)
            expanded.update(aliases)
    return expanded


def compute_capacity_fit(capacity: int, attendees: int | None) -> float:
    if attendees is None or attendees <= 0:
        return 0.85
    ratio = capacity / attendees
    if ratio < 0.90:
        return 0.0
    if ratio < 1.0:
        # Tight fit: 0.45 .. 0.69 (always strictly below exact/comfortable fit)
        return round(0.45 + (ratio - 0.90) * 2.4, 4)
    if ratio <= 1.4:
        return 1.0
    # Monotonic decay outside 1.4x
    return round(max(0.20, 1.0 - 0.15 * (ratio - 1.4)), 4)


def compute_facility_match(
    venue_features: set[str],
    requested_facilities: list[str],
    stage_needed: bool | None,
) -> tuple[float, list[str], list[str]]:
    """Return (score, matched_slugs, missing_required_slugs)."""
    reqs: list[str] = []
    for raw in requested_facilities:
        if not raw:
            continue
        norm = normalize_facility_slug(str(raw))
        if norm not in reqs:
            reqs.append(norm)
    if stage_needed is True and "stage" not in reqs:
        reqs.append("stage")

    if not reqs:
        return 1.0, [], []

    matched: list[str] = []
    missing: list[str] = []
    for req in reqs:
        aliases = _FACILITY_ALIASES.get(req, {req, req.replace("_", "-"), req.replace("-", "_")})
        if venue_features & aliases or req in venue_features:
            matched.append(req)
        else:
            missing.append(req)

    return round(len(matched) / len(reqs), 4), matched, missing


def _venue_searchable_corpus(cand: VenueCandidateData) -> str:
    parts: list[str] = [
        cand.venue.name,
        cand.venue.slug.replace("-", " "),
        cand.category or "",
        cand.venue.department_code or "",
        cand.venue.location_text,
        " ".join(cand.tags),
        cand.description or strip_html_text(cand.venue.description),
        cand.rules_text or strip_html_text(cand.venue.rules_text),
        " ".join(cand.facility_names),
        " ".join(cand.facility_slugs),
        " ".join(cand.seating_layouts.keys()),
    ]
    return " ".join(p for p in parts if p).lower()


def _is_sports_venue(cand: VenueCandidateData, corpus: str) -> bool:
    cat = (cand.category or "").lower()
    if cat in {"sports", "arena", "stadium"}:
        return True
    sports_markers = {"sports", "arena", "stadium", "court", "hardwood", "changing-rooms", "changing_rooms", "indoor_games"}
    tag_set = {t.lower() for t in cand.tags}
    fac_set = {s.lower() for s in cand.facility_slugs}
    if tag_set & sports_markers or fac_set & sports_markers:
        return True
    return any(
        tok in corpus
        for tok in (
            "hardwood court",
            "indoor multipurpose arena",
            "sports meet",
            "bleachers",
            "badminton",
            "table tennis",
            "indoor stadium",
        )
    )


def _matches_preferred_venue(venue: Venue, preferred_lower: set[str]) -> bool:
    if not preferred_lower:
        return False
    name_l = venue.name.strip().lower()
    slug_l = venue.slug.strip().lower()
    dept_l = (venue.department_code or "").strip().lower()
    if name_l in preferred_lower or slug_l in preferred_lower:
        return True
    if dept_l and dept_l in preferred_lower:
        return True
    if any("ise" in p for p in preferred_lower) and (
        dept_l == "ise" or "ise" in name_l or "information science" in name_l
    ):
        return True
    if any(tok in p for p in preferred_lower for tok in ("csc", "cse")) and (
        dept_l in {"csc", "cse"} or "csc" in name_l or "cse" in name_l
    ):
        return True
    return any("department" in p or "dept" in p for p in preferred_lower) and (
        "department" in name_l or "dept" in slug_l or dept_l in {"dept", "department"}
    )


def compute_activity_suitability(
    cand: VenueCandidateData,
    *,
    event_type: str | None,
    activity_keywords: list[str],
) -> tuple[float, list[str]]:
    """Score how well a venue's category, description, facilities, and rules match an activity."""
    et = (event_type or "").lower()
    kw_set = {str(k).lower() for k in activity_keywords if k}
    if et:
        kw_set.add(et)
    if not kw_set:
        return 0.8, []

    corpus = _venue_searchable_corpus(cand)
    cat = (cand.category or "").lower()
    reasons: list[str] = []

    is_sports = bool(kw_set & _SPORTS_KEYWORDS)
    if is_sports:
        sports_capable = _is_sports_venue(cand, corpus)
        board_games_only = kw_set.issubset({"chess", "carrom", "indoor_games", "sports", "tournament"}) and bool(
            kw_set & {"chess", "carrom"}
        )
        if sports_capable:
            sport_labels = [
                k.replace("_", " ")
                for k in activity_keywords
                if k in _SPORTS_KEYWORDS and k not in {"sports", "tournament"}
            ]
            if sport_labels:
                reasons.append(
                    f"{cand.venue.name} is an indoor sports arena suited for {', '.join(sport_labels)}."
                )
            else:
                reasons.append(f"{cand.venue.name} is built for indoor sports and tournaments.")
            return 1.0, reasons
        if board_games_only and cat in {"seminar_hall", "gallery"}:
            return 0.55, [f"{cand.venue.name} can host quiet tabletop games, though {cat.replace('_', ' ')} lacks athletic court flooring."]
        return 0.15, []

    if kw_set & {"cultural", "convocation", "ceremony"}:
        if cat == "auditorium" or ("stage" in corpus and ("acoustic" in corpus or "green" in corpus)):
            reasons.append(f"{cand.venue.name} has stage and acoustic setup suited for cultural or convocation events.")
            return 1.0, reasons
        if cat in {"seminar_hall", "gallery"}:
            return 0.55, []
        return 0.4, []

    if kw_set & {"hackathon", "seminar", "workshop", "conference", "symposium"}:
        if cat in {"seminar_hall", "auditorium", "conference"} or any(
            k in corpus for k in ("hackathon", "seminar", "workshop", "conference", "projection")
        ):
            reasons.append(f"{cand.venue.name} is equipped for academic talks, workshops, or hackathons.")
            return 0.98, reasons
        return 0.4, []

    if "exhibition" in kw_set:
        if cat == "gallery" or "exhibition" in corpus:
            reasons.append(f"{cand.venue.name} offers open exhibition layout and daylighting.")
            return 1.0, reasons
        return 0.6, []

    if "meeting" in kw_set:
        if "board" in cand.venue.name.lower() or "boardroom" in corpus or cat == "conference":
            reasons.append(f"{cand.venue.name} is tailored for executive meetings and discussions.")
            return 1.0, reasons
        return 0.7 if cand.venue.capacity <= 100 else 0.3, []

    return 0.8, []


def compute_budget_fit(cost_paise: int, budget_paise: int | None) -> float:
    if budget_paise is None or budget_paise <= 0:
        return 0.85
    ratio = cost_paise / budget_paise
    if ratio <= 1.0:
        # Monotonically higher as cost is lower within budget (0.75 .. 1.0)
        return round(1.0 - 0.25 * ratio, 4)
    if ratio <= 1.15:
        # Over budget within 15% tolerance: drops smoothly from 0.60 to 0.25
        return round(0.60 - ((ratio - 1.0) / 0.15) * 0.35, 4)
    return 0.0


def compute_availability_fit(
    is_free: bool,
    *,
    requested_start: datetime | None,
    nearest_alt_start: datetime | None,
) -> float:
    if is_free:
        return 1.0 if requested_start is not None else 0.9
    if nearest_alt_start is not None and requested_start is not None:
        hours_away = abs((ensure_utc(nearest_alt_start) - ensure_utc(requested_start)).total_seconds()) / 3600.0
        return round(max(0.20, 0.58 - min(0.38, hours_away / 240.0)), 4)
    return 0.0


def compute_extras_fit(
    venue_features: set[str],
    *,
    ac_pref: bool | None,
    accessibility_pref: bool | None,
    power_backup_pref: bool | None,
) -> float:
    score_parts: list[float] = []

    has_ac = bool(venue_features & _FACILITY_ALIASES["ac"])
    has_access = bool(venue_features & _FACILITY_ALIASES["accessibility"])
    has_parking = bool(venue_features & _FACILITY_ALIASES["parking"])
    has_power = bool(venue_features & _FACILITY_ALIASES["power_backup"])

    if ac_pref is True:
        score_parts.append(1.0 if has_ac else 0.1)
    elif ac_pref is False:
        score_parts.append(0.9 if not has_ac else 0.7)
    else:
        score_parts.append(0.8 if has_ac else 0.4)

    if accessibility_pref is True:
        score_parts.append(1.0 if has_access else 0.1)
    else:
        score_parts.append(0.8 if has_access else 0.4)

    if power_backup_pref is True:
        score_parts.append(1.0 if has_power else 0.1)
    else:
        score_parts.append(0.8 if has_power else 0.4)

    score_parts.append(0.9 if has_parking else 0.4)
    return round(sum(score_parts) / len(score_parts), 4)


def suggest_layout(
    *,
    event_type: str | None,
    attendees: int,
    venue_category: str | None,
) -> str:
    et = (event_type or "").lower()
    cat = (venue_category or "").lower()
    if "board" in cat or et == "meeting":
        return "boardroom" if attendees <= 30 else "u_shape"
    if et in {"workshop", "training", "hackathon"}:
        return "classroom" if attendees <= 200 else "theatre"
    if et == "sports" or "stadium" in cat:
        return "court"
    if et == "exhibition":
        return "exhibition"
    if et in {"ceremony", "cultural", "convocation", "conference", "seminar", "symposium"}:
        return "theatre"
    if attendees <= 25:
        return "boardroom"
    return "theatre"


def suggest_addons_for_venue(
    *,
    candidate: VenueCandidateData,
    attendees: int,
    requested_facilities: list[str],
    event_type: str | None,
) -> list[AddonQuoteInput]:
    """Select sensible add-ons with quantities from the venue's linked add-ons."""
    selected: list[AddonQuoteInput] = []
    req_set = {f.lower() for f in requested_facilities}
    et = (event_type or "").lower()

    for addon, venue_addon in candidate.addons:
        if addon.is_active is False or venue_addon.is_included is True:
            continue
        slug = addon.slug.lower()
        name_l = addon.name.lower()
        tags = {t.lower() for t in (addon.default_tags or [])}
        max_q = venue_addon.max_qty_override or addon.max_qty
        min_q = max(1, addon.min_qty)

        qty = 0
        if ("chair" in slug or "chair" in name_l) and attendees > 0 and et != "sports":
            # Suggest extra chairs sensibly bounded by min/max & stock
            target = min(max_q, max(min_q, min(50, max(10, attendees // 10))))
            qty = target
        elif ("mic" in slug or "microphone" in name_l) and (
            "microphone" in req_set or et in {"conference", "seminar", "cultural", "convocation", "workshop"}
        ):
            qty = min(max_q, max(min_q, 2))
        elif ("projector" in slug or "lcd" in slug) and (
            "projector" in req_set or et in {"conference", "seminar", "workshop", "symposium"}
        ) or ("podium" in slug or "lectern" in slug) and et in {"conference", "seminar", "convocation", "ceremony"} or ("light" in slug) and ("lighting" in req_set or et in {"cultural", "convocation"}) or ("stream" in slug or "streaming" in tags) and ("live_streaming" in req_set or et == "webinar") or ("power" in slug or "backup" in slug) and "power_backup" in req_set:
            qty = min(max_q, max(min_q, 1))

        if qty > 0:
            if addon.stock is not None:
                qty = min(qty, addon.stock)
            if qty >= min_q:
                selected.append(AddonQuoteInput(addon=addon, venue_addon=venue_addon, qty=qty))

    return selected


def build_missing_preferences(answers: dict[str, Any]) -> list[MissingFieldPrompt]:
    norm = normalize_customiser_answers(answers)
    facs = {normalize_facility_slug(str(f)) for f in (norm.get("facilities") or [])}
    prompts: list[MissingFieldPrompt] = []
    if norm.get("power_backup") is None and "power_backup" not in facs:
        prompts.append(
            MissingFieldPrompt(
                key="power_backup",
                prompt="You did not mention power backup. Include it?",
            )
        )
    if norm.get("accessibility") is None and "accessibility" not in facs:
        prompts.append(
            MissingFieldPrompt(
                key="accessibility",
                prompt="Do any guests require wheelchair or lift accessibility?",
            )
        )
    if norm.get("ac") is None and "ac" not in facs:
        prompts.append(
            MissingFieldPrompt(
                key="ac",
                prompt="Would you prefer an air-conditioned hall?",
            )
        )
    return prompts[:3]


def parse_recommend_inputs(answers: dict[str, Any]) -> dict[str, Any]:
    """Normalise heterogeneous answers dict from guided or describe mode."""
    norm = normalize_customiser_answers(answers)

    attendees_raw = norm.get("occupancy") or norm.get("attendees") or 0
    try:
        attendees = max(0, int(attendees_raw))
    except (TypeError, ValueError):
        attendees = 0

    budget_paise: int | None = (
        int(norm["budget_paise"]) if norm.get("budget_paise") is not None else None
    )

    duration_raw = norm.get("duration_hours") or norm.get("duration")
    if duration_raw is None and norm.get("duration_mode"):
        duration_raw = _DURATION_MODE_HOURS.get(str(norm["duration_mode"]).lower(), 5)
    if duration_raw is None:
        duration_raw = 4
    try:
        duration_hours = max(1, min(72, int(duration_raw)))
    except (TypeError, ValueError):
        duration_hours = 4

    facilities_raw = norm.get("facilities") or []
    facilities = (
        [normalize_facility_slug(str(f)) for f in facilities_raw if str(f).strip()]
        if isinstance(facilities_raw, list)
        else []
    )

    starts_at: datetime | None = None
    ends_at: datetime | None = None
    dw = norm.get("date_window")
    if isinstance(dw, dict):
        if dw.get("starts_at"):
            starts_at = ensure_utc(datetime.fromisoformat(str(dw["starts_at"])))
        if dw.get("ends_at"):
            ends_at = ensure_utc(datetime.fromisoformat(str(dw["ends_at"])))
    elif isinstance(dw, str) and dw.strip():
        sub_parsed = parse_with_rules(dw)
        sub_dw = sub_parsed.fields.get("date_window")
        if isinstance(sub_dw, dict):
            if sub_dw.get("starts_at"):
                starts_at = ensure_utc(datetime.fromisoformat(str(sub_dw["starts_at"])))
            if sub_dw.get("ends_at"):
                ends_at = ensure_utc(datetime.fromisoformat(str(sub_dw["ends_at"])))
    elif norm.get("starts_at"):
        starts_at = ensure_utc(datetime.fromisoformat(str(norm["starts_at"])))
        if norm.get("ends_at"):
            ends_at = ensure_utc(datetime.fromisoformat(str(norm["ends_at"])))

    if starts_at is not None and ends_at is None:
        ends_at = starts_at + timedelta(hours=duration_hours)
    elif starts_at is not None and ends_at is not None:
        diff_h = round((ends_at - starts_at).total_seconds() / 3600)
        if diff_h >= 1:
            duration_hours = diff_h

    renter_cat = str(norm.get("renter_type") or RenterCategory.EXTERNAL_ORGANISATION.value)
    if renter_cat not in {
        RenterCategory.EXTERNAL_ORGANISATION.value,
        RenterCategory.EXTERNAL_INDIVIDUAL.value,
        RenterCategory.INTERNAL.value,
    }:
        renter_cat = RenterCategory.EXTERNAL_ORGANISATION.value

    activity_raw = norm.get("activity_keywords") or []
    activity_keywords = (
        [str(a).lower() for a in activity_raw if str(a).strip()]
        if isinstance(activity_raw, list)
        else []
    )
    preferred_raw = norm.get("preferred_venue_names") or []
    preferred_venue_names = (
        [str(v) for v in preferred_raw if str(v).strip()]
        if isinstance(preferred_raw, list)
        else []
    )

    return {
        "attendees": attendees,
        "budget_paise": budget_paise,
        "duration_hours": duration_hours,
        "facilities": facilities,
        "stage": norm.get("stage"),
        "ac": norm.get("ac"),
        "accessibility": norm.get("accessibility"),
        "power_backup": norm.get("power_backup"),
        "event_type": norm.get("event_type"),
        "activity_keywords": activity_keywords,
        "preferred_venue_names": preferred_venue_names,
        "starts_at": starts_at,
        "ends_at": ends_at,
        "renter_category": renter_cat,
    }


def within_operating_hours(
    venue: Venue,
    starts_at: datetime,
    ends_at: datetime,
    default_hours: dict[str, Any],
) -> bool:
    hours_cfg = venue.hours or default_hours or {}
    if not hours_cfg:
        return True
    start_ist = to_ist(starts_at)
    end_ist = to_ist(ends_at)
    if start_ist.date() != end_ist.date():
        # Multi-day bookings check start day open
        day_key = start_ist.strftime("%a").lower()[:3]
        day_cfg = hours_cfg.get(day_key)
        return not (isinstance(day_cfg, dict) and day_cfg.get("closed") is True)

    day_key = start_ist.strftime("%a").lower()[:3]
    day_cfg = hours_cfg.get(day_key)
    if not isinstance(day_cfg, dict):
        return True
    if day_cfg.get("closed") is True:
        return False
    open_str = str(day_cfg.get("open", "08:00"))
    close_str = str(day_cfg.get("close", "20:00"))
    try:
        oh, om = map(int, open_str.split(":"))
        ch, cm = map(int, close_str.split(":"))
    except ValueError:
        return True
    start_mins = start_ist.hour * 60 + start_ist.minute
    end_mins = end_ist.hour * 60 + end_ist.minute
    return start_mins >= (oh * 60 + om) and end_mins <= (ch * 60 + cm)


def within_booking_window(
    venue: Venue,
    starts_at: datetime,
    ends_at: datetime,
    *,
    now_utc: datetime,
    global_min_lead_hours: int,
    global_advance_days: int,
    global_max_duration_hours: int,
) -> bool:
    min_lead = max(venue.min_lead_hours, global_min_lead_hours)
    max_days = min(venue.max_advance_days, global_advance_days)
    max_dur = venue.max_duration_hours or global_max_duration_hours

    dur_hours = (ends_at - starts_at).total_seconds() / 3600.0
    if dur_hours <= 0 or dur_hours > max_dur:
        return False
    if starts_at < now_utc + timedelta(hours=min_lead):
        return False
    return to_ist(starts_at).date() <= (to_ist(now_utc) + timedelta(days=max_days)).date()


def score_candidates(
    candidates: list[VenueCandidateData],
    *,
    answers: dict[str, Any],
    weights: dict[str, Any] | None,
    pricing_rules: list[PricingRule],
    tax_config: dict[str, Any],
    deposit_policy: dict[str, Any],
    default_hours: dict[str, Any],
    global_min_lead_hours: int = 24,
    global_advance_days: int = 30,
    global_max_duration_hours: int = 72,
    now_utc: datetime | None = None,
    allow_alternatives: bool = False,
) -> tuple[list[VenueRecommendation], str | None]:
    """Apply hard filters and deterministic weighted scoring across candidate venues."""
    parsed = parse_recommend_inputs(answers)
    attendees: int = parsed["attendees"]
    budget_paise: int | None = parsed["budget_paise"]
    duration_hours: int = parsed["duration_hours"]
    requested_facilities: list[str] = parsed["facilities"]
    stage_needed: bool | None = parsed["stage"]
    ac_pref: bool | None = parsed["ac"]
    accessibility_pref: bool | None = parsed["accessibility"]
    power_backup_pref: bool | None = parsed["power_backup"]
    event_type: str | None = parsed["event_type"]
    activity_keywords: list[str] = parsed["activity_keywords"]
    preferred_venue_names: list[str] = parsed["preferred_venue_names"]
    starts_at: datetime | None = parsed["starts_at"]
    ends_at: datetime | None = parsed["ends_at"]
    renter_category: str = parsed["renter_category"]

    is_sports_query = (
        (event_type or "").lower() == "sports"
        or bool(set(activity_keywords) & _SPORTS_KEYWORDS)
    )
    preferred_lower = {v.strip().lower() for v in preferred_venue_names}

    norm_w = normalize_weights(weights)
    now = ensure_utc(now_utc) if now_utc else datetime.now(UTC)
    missing_prefs = build_missing_preferences(answers)

    results: list[VenueRecommendation] = []
    excluded_for_availability = 0

    for cand in candidates:
        venue = cand.venue
        # Hard filter 1: capacity (with up to 10% tight tolerance)
        is_tight = False
        if attendees > 0:
            min_cap = math.ceil(attendees * 0.90)
            if venue.capacity < min_cap:
                continue
            is_tight = venue.capacity < attendees

        # Hard filter 2: booking window & operating hours
        if starts_at is not None and ends_at is not None:
            if not within_booking_window(
                venue,
                starts_at,
                ends_at,
                now_utc=now,
                global_min_lead_hours=global_min_lead_hours,
                global_advance_days=global_advance_days,
                global_max_duration_hours=global_max_duration_hours,
            ):
                continue
            if not within_operating_hours(venue, starts_at, ends_at, default_hours):
                continue

        # Hard filter 3: availability in requested window
        is_alt = False
        eff_start = starts_at
        eff_end = ends_at
        if starts_at is not None and not cand.is_free:
            excluded_for_availability += 1
            if not allow_alternatives or cand.nearest_alt_start is None or cand.nearest_alt_end is None:
                continue
            is_alt = True
            eff_start = cand.nearest_alt_start
            eff_end = cand.nearest_alt_end

        # Hard filter 4: required facilities present
        venue_features = extract_venue_feature_slugs(venue, cand.facilities)
        facility_score, matched_facs, missing_facs = compute_facility_match(
            venue_features, requested_facilities, stage_needed
        )
        if missing_facs:
            continue

        # Price calculation
        rate_card = next(
            (
                rc
                for rc in cand.rate_cards
                if rc.renter_category == renter_category and rc.is_active is not False
            ),
            None,
        )
        if rate_card is None and cand.rate_cards:
            rate_card = next((rc for rc in cand.rate_cards if rc.is_active is not False), None)

        suggested_addon_inputs = suggest_addons_for_venue(
            candidate=cand,
            attendees=attendees,
            requested_facilities=requested_facilities,
            event_type=event_type,
        )
        estimate = estimate_venue_price(
            venue=venue,
            rate_card=rate_card,
            duration_hours=duration_hours,
            renter_category=renter_category,
            starts_at=eff_start,
            addons=suggested_addon_inputs,
            pricing_rules=pricing_rules,
            tax_config=tax_config,
            deposit_policy=deposit_policy,
        )

        # Hard filter 5: budget <= budget * 1.15
        is_over_budget = False
        if budget_paise is not None and budget_paise > 0:
            max_allowed = (budget_paise * 115) // 100
            if estimate.estimated_cost_paise > max_allowed:
                continue
            is_over_budget = estimate.estimated_cost_paise > budget_paise

        # Deterministic score components
        cap_score = compute_capacity_fit(venue.capacity, attendees if attendees > 0 else None)
        corpus = _venue_searchable_corpus(cand)
        is_sports_cand = _is_sports_venue(cand, corpus)
        is_preferred_venue = _matches_preferred_venue(venue, preferred_lower)
        wants_indoor_stadium = any("stadium" in p for p in preferred_lower)
        if (
            (is_sports_query and is_sports_cand)
            or (is_preferred_venue and (is_sports_cand or wants_indoor_stadium))
        ) and (attendees <= 0 or venue.capacity >= attendees):
            cap_score = max(0.85, cap_score)

        bud_score = compute_budget_fit(estimate.estimated_cost_paise, budget_paise)
        avail_score = compute_availability_fit(
            not is_alt,
            requested_start=starts_at,
            nearest_alt_start=cand.nearest_alt_start if is_alt else None,
        )
        extras_score = compute_extras_fit(
            venue_features,
            ac_pref=ac_pref,
            accessibility_pref=accessibility_pref,
            power_backup_pref=power_backup_pref,
        )
        activity_score, activity_reasons = compute_activity_suitability(
            cand,
            event_type=event_type,
            activity_keywords=activity_keywords,
        )

        weighted_base = (
            norm_w["capacity"] * cap_score
            + norm_w["facilities"] * facility_score
            + norm_w["budget"] * bud_score
            + norm_w["availability"] * avail_score
            + norm_w["extras"] * extras_score
        )
        if is_sports_query or activity_keywords:
            total_score = 0.65 * weighted_base + 0.35 * activity_score
        elif event_type:
            total_score = 0.88 * weighted_base + 0.12 * activity_score
        else:
            total_score = weighted_base

        if is_preferred_venue:
            total_score = min(1.0, max(total_score + 0.25, 0.95))

        match_percent = min(100, max(0, round(total_score * 100)))

        flags: list[str] = []
        if is_tight:
            flags.append("tight_capacity")
        if is_over_budget:
            flags.append("over_budget")
        if is_alt:
            flags.append("alternative_slot")

        layout = suggest_layout(
            event_type=event_type,
            attendees=attendees,
            venue_category=venue.category,
        )

        cover_info: VenueCoverInfo | None = None
        if cand.cover_media is not None:
            variants = {
                str(k): str(v)
                for k, v in (cand.cover_media.url_variants or {}).items()
                if isinstance(v, str)
            }
            cover_info = VenueCoverInfo(
                url=variants.get("card") or variants.get("hero") or variants.get("full"),
                blurhash=cand.cover_media.blurhash,
                variants=variants,
            )

        suggested_addons = [
            SuggestedAddon(
                addon_id=item.addon.id,
                slug=item.addon.slug,
                name=item.addon.name,
                unit=item.addon.unit,
                qty=item.qty,
                unit_price_paise=(
                    0
                    if (item.venue_addon and item.venue_addon.is_included)
                    else int(
                        item.venue_addon.price_override_paise
                        if (item.venue_addon and item.venue_addon.price_override_paise is not None)
                        else item.addon.price_paise
                    )
                ),
                total_paise=(
                    0
                    if (item.venue_addon and item.venue_addon.is_included)
                    else int(
                        item.venue_addon.price_override_paise
                        if (item.venue_addon and item.venue_addon.price_override_paise is not None)
                        else item.addon.price_paise
                    )
                    * (item.qty * duration_hours if item.addon.unit == "hour" else item.qty)
                ),
            )
            for item in suggested_addon_inputs
        ]

        alt_label = (
            f"{to_ist(eff_start).strftime('%a %d %b, %I:%M %p')} – {to_ist(eff_end).strftime('%I:%M %p IST')}"
            if is_alt and eff_start and eff_end
            else None
        )

        reasons_facts: dict[str, Any] = {
            "venue_name": venue.name,
            "venue_capacity": venue.capacity,
            "venue_category": cand.category,
            "attendees": attendees,
            "is_tight": is_tight,
            "estimated_cost_paise": estimate.estimated_cost_paise,
            "estimated_cost_inr": format_inr(estimate.estimated_cost_paise),
            "subtotal_paise": estimate.subtotal_paise,
            "tax_paise": estimate.tax_paise,
            "deposit_paise": estimate.deposit_paise,
            "budget_paise": budget_paise,
            "budget_inr": format_inr(budget_paise) if budget_paise is not None else None,
            "is_over_budget": is_over_budget,
            "matched_facilities": matched_facs,
            "has_stage": bool(venue_features & _FACILITY_ALIASES["stage"]),
            "has_ac": bool(venue_features & _FACILITY_ALIASES["ac"]),
            "has_accessibility": bool(venue_features & _FACILITY_ALIASES["accessibility"]),
            "suggested_layout": layout,
            "available_for_window": not is_alt,
            "is_alternative_slot": is_alt,
            "alternative_window_label": alt_label,
            "activity_reasons": activity_reasons,
            "rules_note": cand.rules_text or None,
            "is_preferred_venue": is_preferred_venue,
            "is_sports_venue": is_sports_cand,
        }

        prefill = BookingPrefill(
            venue_id=venue.id,
            attendees=attendees,
            range=(
                DateRangePrefill(starts_at=eff_start, ends_at=eff_end)
                if eff_start is not None and eff_end is not None
                else None
            ),
            addons=[BookingPrefillAddon(addon_id=sa.addon_id, qty=sa.qty) for sa in suggested_addons],
            layout=layout,
            event_type=event_type,
        )

        label = "Good fit"
        if is_alt:
            label = "Nearest open slot"
        elif is_tight:
            label = "Tight capacity fit"
        elif is_over_budget:
            label = "Slightly over budget"
        elif match_percent >= 80:
            label = "Strong match"

        results.append(
            VenueRecommendation(
                venue=VenueSummary(
                    id=venue.id,
                    slug=venue.slug,
                    name=venue.name,
                    category=venue.category,
                    location_text=venue.location_text,
                    cover=cover_info,
                    capacity=venue.capacity,
                    booking_mode=venue.booking_mode,
                ),
                match_percent=match_percent,
                label=label,
                reasons=[],
                reasons_facts=reasons_facts,
                estimated_cost_paise=estimate.estimated_cost_paise,
                subtotal_paise=estimate.subtotal_paise,
                tax_paise=estimate.tax_paise,
                deposit_paise=estimate.deposit_paise,
                breakdown=estimate.breakdown,
                suggested_layout=layout,
                suggested_addons=suggested_addons,
                missing_preferences=missing_prefs,
                flags=flags,
                is_tight=is_tight,
                is_over_budget=is_over_budget,
                is_alternative_slot=is_alt,
                score_components={
                    "capacity_fit": cap_score,
                    "facility_match": facility_score,
                    "budget_fit": bud_score,
                    "availability_fit": avail_score,
                    "extras": extras_score,
                    "activity_fit": activity_score,
                },
                prefill=prefill,
            )
        )

    results.sort(
        key=lambda r: (
            bool(r.reasons_facts.get("is_preferred_venue")),
            bool(is_sports_query and r.reasons_facts.get("is_sports_venue")),
            r.match_percent,
            -r.estimated_cost_paise,
        ),
        reverse=True,
    )
    if results and not results[0].is_alternative_slot and not results[0].is_tight and not results[0].is_over_budget:
        results[0].label = "Best match"

    alternatives_note: str | None = None
    if allow_alternatives and results and any(r.is_alternative_slot for r in results):
        alternatives_note = (
            "No venue was free for your exact requested time; showing the nearest available slots instead."
        )
    elif not results and excluded_for_availability > 0:
        alternatives_note = (
            "Matching venues are booked during your requested window. Try adjusting the date or duration."
        )

    return results, alternatives_note


# Keep uuid import explicit for type checking
_ = uuid.UUID

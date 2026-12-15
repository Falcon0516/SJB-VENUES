"""Venue/department HOD phone resolution, E.164 normalization, and role-based SMS target routing."""

import json
import re
from dataclasses import dataclass
from typing import Any, Literal

from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.enums import NotificationEvent
from app.core.models.venues import Venue
from app.modules.settings import repository as settings_repository
from app.modules.settings import service as settings_service

_STRIP_PHONE_RE = re.compile(r"[\s\-().]+")
_INDIAN_10_RE = re.compile(r"^[6-9]\d{9}$")
_INDIAN_12_RE = re.compile(r"^91[6-9]\d{9}$")
_INDIAN_11_ZERO_RE = re.compile(r"^0[6-9]\d{9}$")
_E164_DIGITS_RE = re.compile(r"^\+[1-9]\d{7,14}$")

_CSC_TOKEN_RE = re.compile(r"(?:^|[^a-z])(csc|cse)(?:[^a-z]|$)")
_ISE_TOKEN_RE = re.compile(r"(?:^|[^a-z])ise(?:[^a-z]|$)")

_CAMPUS_WIDE_TOKENS: tuple[str, ...] = (
    "auditorium",
    "gallery",
    "open-ground",
    "open ground",
    "stadium",
    "board-room",
    "board room",
    "boardroom",
)
_CAMPUS_WIDE_DEPT_CODES: frozenset[str] = frozenset(
    {
        "AUDITORIUM",
        "AUD",
        "GALLERY",
        "STADIUM",
        "BOARD_ROOM",
        "OPEN_GROUND",
        "CAMPUS",
        "GENERAL",
    }
)

PAYMENT_SMS_EVENTS: frozenset[str] = frozenset(
    {
        NotificationEvent.PAYMENT_RECEIVED.value,
        NotificationEvent.PAYMENT_FAILED.value,
        NotificationEvent.REFUND_ISSUED.value,
        NotificationEvent.DEPOSIT_RELEASED.value,
    }
)

CANONICAL_DEPARTMENT_HODS: tuple[tuple[str, str], ...] = (
    ("CSE", "CSE / CSC Department HOD"),
    ("ISE", "ISE Department HOD"),
    ("DEPT_SEMINAR", "Department Seminar Hall HOD"),
    ("ECE", "ECE Department HOD"),
    ("MECH", "Mechanical Department HOD"),
)

_SLUG_TO_SETTING_ATTR: dict[str, tuple[str, str]] = {
    "csc-seminar-hall": ("hod_phone_cse", "CSE HOD"),
    "main-auditorium": ("hod_phone_auditorium", "Auditorium HOD"),
    "sjbit-gallery": ("hod_phone_gallery", "Gallery HOD"),
    "dept-seminar-hall": ("hod_phone_dept_seminar", "Dept Seminar HOD"),
    "indoor-stadium": ("hod_phone_stadium", "Stadium HOD"),
    "board-room": ("hod_phone_board_room", "Board Room HOD"),
}

_DEPT_TO_SETTING_ATTR: dict[str, tuple[str, str]] = {
    "CSE": ("hod_phone_cse", "CSE HOD"),
    "CSC": ("hod_phone_cse", "CSE HOD"),
    "AUDITORIUM": ("hod_phone_auditorium", "Auditorium HOD"),
    "GALLERY": ("hod_phone_gallery", "Gallery HOD"),
    "DEPT_SEMINAR": ("hod_phone_dept_seminar", "Dept Seminar HOD"),
    "STADIUM": ("hod_phone_stadium", "Stadium HOD"),
    "BOARD_ROOM": ("hod_phone_board_room", "Board Room HOD"),
}


@dataclass(frozen=True, slots=True)
class HODTarget:
    """Resolved Head of Department / venue contact target for SMS alerts."""

    name: str
    phone: str
    email: str | None = None
    label: str = ""


@dataclass(frozen=True, slots=True)
class VenueSmsClassification:
    """Role-routing classification for a campus venue."""

    is_campus_wide: bool
    is_csc: bool
    is_ise: bool
    is_dept_seminar: bool
    department_codes: tuple[str, ...]


@dataclass(frozen=True, slots=True)
class SmsRecipientTarget:
    """Role-tagged SMS recipient resolved for a venue/event."""

    role: Literal["principal", "management", "hod"]
    phone: str
    label: str
    name: str
    email: str | None = None


def normalize_e164_phone(raw: str | None) -> str | None:
    """Normalize Indian/international phone strings to E.164 (e.g. +919876543210)."""
    if not raw:
        return None
    cleaned = _STRIP_PHONE_RE.sub("", str(raw).strip())
    if not cleaned:
        return None
    if cleaned.startswith("+"):
        body = cleaned[1:]
        if not body.isdigit():
            return None
        digits_only = f"+{body}"
        return digits_only if _E164_DIGITS_RE.match(digits_only) else None

    if not cleaned.isdigit():
        return None
    if _INDIAN_10_RE.match(cleaned):
        return f"+91{cleaned}"
    if _INDIAN_11_ZERO_RE.match(cleaned):
        return f"+91{cleaned[1:]}"
    if _INDIAN_12_RE.match(cleaned):
        return f"+{cleaned}"
    if 8 <= len(cleaned) <= 15 and not cleaned.startswith("0"):
        return f"+{cleaned}"
    return None


def _parse_hod_phones_json(raw_json: str | None) -> dict[str, Any]:
    if not raw_json:
        return {}
    try:
        parsed = json.loads(raw_json)
        return parsed if isinstance(parsed, dict) else {}
    except Exception:
        return {}


def _extract_json_entry(
    mapping: dict[str, Any],
    *,
    keys: tuple[str, ...],
    default_name: str,
    default_email: str | None,
    default_label: str,
) -> HODTarget | None:
    lowered_map = {str(k).strip().lower(): v for k, v in mapping.items()}
    for key in keys:
        if not key:
            continue
        entry = mapping.get(key)
        if entry is None:
            entry = lowered_map.get(key.lower())
        if entry is None:
            continue
        if isinstance(entry, dict):
            phone = normalize_e164_phone(str(entry.get("phone") or ""))
            if phone:
                return HODTarget(
                    name=str(entry.get("name") or default_name),
                    phone=phone,
                    email=str(entry.get("email")) if entry.get("email") else default_email,
                    label=str(entry.get("label") or default_label),
                )
        else:
            phone = normalize_e164_phone(str(entry))
            if phone:
                return HODTarget(
                    name=default_name,
                    phone=phone,
                    email=default_email,
                    label=default_label,
                )
    return None


def resolve_venue_hod_target(venue: Venue, settings: Settings) -> HODTarget | None:
    """Resolve venue HOD contact using DB column -> typed settings -> JSON map."""
    slug_norm = (venue.slug or "").strip().lower()
    dept_norm = (venue.department_code or "").strip().upper()
    default_label = venue.department_code or venue.slug or venue.name
    default_name = (venue.hod_name or "").strip() or f"HOD ({venue.department_code or venue.name})"
    default_email = (venue.hod_email or "").strip() or None

    # 1. Explicit venue.hod_phone
    direct_phone = normalize_e164_phone(venue.hod_phone)
    if direct_phone:
        return HODTarget(
            name=default_name,
            phone=direct_phone,
            email=default_email,
            label=default_label,
        )

    # 2. Typed settings.hod_phone_* mapped by venue.slug or venue.department_code
    setting_match = _SLUG_TO_SETTING_ATTR.get(slug_norm) or _DEPT_TO_SETTING_ATTR.get(dept_norm)
    if setting_match is not None:
        attr_name, fallback_title = setting_match
        env_phone = normalize_e164_phone(getattr(settings, attr_name, ""))
        if env_phone:
            return HODTarget(
                name=(venue.hod_name or "").strip() or fallback_title,
                phone=env_phone,
                email=default_email,
                label=default_label,
            )

    # 3. JSON settings.hod_phones_json
    json_map = _parse_hod_phones_json(getattr(settings, "hod_phones_json", "{}"))
    if json_map:
        lookup_keys = tuple(
            k
            for k in (
                venue.slug or "",
                slug_norm,
                venue.department_code or "",
                dept_norm,
                str(venue.id),
            )
            if k
        )
        target = _extract_json_entry(
            json_map,
            keys=lookup_keys,
            default_name=default_name,
            default_email=default_email,
            default_label=default_label,
        )
        if target is not None:
            return target

    return None


async def list_all_hod_targets(db: AsyncSession, settings: Settings) -> list[HODTarget]:
    """List deduplicated HOD SMS targets across all active venues and configured fallback maps."""
    venues = list(
        (
            await db.execute(
                select(Venue)
                .where(Venue.archived_at.is_(None))
                .order_by(Venue.sort_order.asc(), Venue.name.asc())
            )
        )
        .scalars()
        .all()
    )
    targets: list[HODTarget] = []
    seen_phones: set[str] = set()

    for venue in venues:
        target = resolve_venue_hod_target(venue, settings)
        if target is not None and target.phone not in seen_phones:
            seen_phones.add(target.phone)
            targets.append(target)

    for slug, (attr_name, fallback_title) in _SLUG_TO_SETTING_ATTR.items():
        phone = normalize_e164_phone(getattr(settings, attr_name, ""))
        if phone and phone not in seen_phones:
            seen_phones.add(phone)
            targets.append(HODTarget(name=fallback_title, phone=phone, email=None, label=slug))

    json_map = _parse_hod_phones_json(getattr(settings, "hod_phones_json", "{}"))
    for key, entry in json_map.items():
        if isinstance(entry, dict):
            phone = normalize_e164_phone(str(entry.get("phone") or ""))
            name = str(entry.get("name") or f"HOD ({key})")
            email = str(entry.get("email")) if entry.get("email") else None
            label = str(entry.get("label") or key)
        else:
            phone = normalize_e164_phone(str(entry))
            name = f"HOD ({key})"
            email = None
            label = str(key)
        if phone and phone not in seen_phones:
            seen_phones.add(phone)
            targets.append(HODTarget(name=name, phone=phone, email=email, label=label))

    return targets


async def _read_setting_raw(
    db: AsyncSession, redis: Redis | None, key: str, default: Any = None
) -> Any:
    row = await settings_repository.get_setting_row(db, key)
    if row is not None:
        return row.value
    if redis is not None:
        try:
            return await settings_service.get_setting_value(db, redis, key)
        except Exception:
            pass
    return default


async def _read_setting_phone_str(db: AsyncSession, redis: Redis | None, key: str) -> str:
    val = await _read_setting_raw(db, redis, key, "")
    return str(val or "")


def _normalize_phone_list(raw: Any) -> list[str]:
    items: list[str] = []
    if isinstance(raw, (list, tuple)):
        candidates = [str(item) for item in raw]
    elif isinstance(raw, str):
        candidates = [part for part in re.split(r"[,;\n]+", raw) if part.strip()]
    else:
        candidates = []

    for candidate in candidates:
        norm = normalize_e164_phone(candidate)
        if norm and norm not in items:
            items.append(norm)
    return items


def classify_venue_sms_scope(venue: Venue) -> VenueSmsClassification:
    """Classify venue as campus-wide vs department seminar hall (CSC/CSE, ISE, Dept Seminar, etc.)."""
    slug = (venue.slug or "").strip().lower()
    name = (venue.name or "").strip().lower()
    category = (venue.category or "").strip().lower()
    dept = (venue.department_code or "").strip().upper()
    combined = f"{slug} {name}"

    is_csc = bool(_CSC_TOKEN_RE.search(combined)) or dept in {"CSC", "CSE"}
    is_ise = bool(_ISE_TOKEN_RE.search(combined)) or dept == "ISE"
    has_campus_wide_hint = any(
        tok in combined or tok in category for tok in _CAMPUS_WIDE_TOKENS
    )
    is_campus_wide = (
        has_campus_wide_hint or dept in _CAMPUS_WIDE_DEPT_CODES
    ) and not (is_csc or is_ise)

    is_dept_seminar = (not is_campus_wide) and (
        is_csc
        or is_ise
        or "dept-seminar" in slug
        or "department-seminar" in slug
        or "dept seminar" in name
        or "department seminar" in name
        or category == "seminar_hall"
        or "seminar" in combined
        or (bool(dept) and dept not in _CAMPUS_WIDE_DEPT_CODES)
    )

    codes: list[str] = []
    if is_dept_seminar:
        if dept and dept not in _CAMPUS_WIDE_DEPT_CODES:
            codes.append(dept)
        if is_csc:
            for c in ("CSE", "CSC"):
                if c not in codes:
                    codes.append(c)
        if is_ise and "ISE" not in codes:
            codes.append("ISE")
        if (
            "dept-seminar" in slug
            or "department-seminar" in slug
            or "dept seminar" in name
            or "department seminar" in name
        ) and "DEPT_SEMINAR" not in codes:
            codes.append("DEPT_SEMINAR")
        if not codes:
            codes.append("DEPT_SEMINAR")

    return VenueSmsClassification(
        is_campus_wide=is_campus_wide,
        is_csc=is_csc,
        is_ise=is_ise,
        is_dept_seminar=is_dept_seminar,
        department_codes=tuple(codes),
    )


def resolve_staff_escalation_phones(
    settings: Settings,
    *,
    db_principal_phone: str | None = None,
    db_admin_phone: str | None = None,
) -> list[str]:
    """Return deduplicated normalized escalation phones (Principal + Admin office)."""
    principal = normalize_e164_phone(db_principal_phone) or normalize_e164_phone(
        getattr(settings, "principal_phone", "")
    )
    admin = normalize_e164_phone(db_admin_phone) or normalize_e164_phone(
        getattr(settings, "admin_office_phone", "")
    )
    phones: list[str] = []
    for norm in (principal, admin):
        if norm and norm not in phones:
            phones.append(norm)
    return phones


async def resolve_principal_phones_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[str]:
    """Resolve deduplicated E.164 Principal phones from DB settings with .env fallback."""
    list_raw = await _read_setting_raw(db, redis, "notifications.principal_phones", [])
    phones = _normalize_phone_list(list_raw)
    if not phones:
        single_raw = await _read_setting_phone_str(db, redis, "notifications.principal_phone")
        phones = _normalize_phone_list(single_raw)
    if not phones:
        phones = _normalize_phone_list(getattr(settings, "principal_phone", ""))
    return phones


async def resolve_management_phones_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[str]:
    """Resolve deduplicated E.164 College Management phones from DB settings with .env fallback."""
    list_raw = await _read_setting_raw(db, redis, "notifications.management_phones", [])
    phones = _normalize_phone_list(list_raw)
    if not phones:
        single_raw = await _read_setting_phone_str(db, redis, "notifications.admin_office_phone")
        phones = _normalize_phone_list(single_raw)
    if not phones:
        phones = _normalize_phone_list(getattr(settings, "admin_office_phone", ""))
    return phones


async def resolve_department_hods_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> dict[str, dict[str, str]]:
    """Resolve department HOD contact directory keyed by uppercase department code."""
    _ = settings
    raw = await _read_setting_raw(db, redis, "notifications.department_hods", {})
    if not isinstance(raw, dict):
        return {}
    out: dict[str, dict[str, str]] = {}
    for raw_code, entry in raw.items():
        if not isinstance(entry, dict):
            continue
        code = str(raw_code or entry.get("department_code") or "").strip().upper()
        if not code:
            continue
        norm_phone = normalize_e164_phone(
            str(entry.get("hod_phone") or entry.get("phone") or "")
        )
        out[code] = {
            "department_code": code,
            "label": str(entry.get("label") or f"{code} HOD").strip(),
            "name": str(entry.get("hod_name") or entry.get("name") or f"{code} HOD").strip(),
            "phone": norm_phone or "",
            "email": str(entry.get("hod_email") or entry.get("email") or "").strip(),
        }
    return out


async def resolve_escalation_phone_pair_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> tuple[str | None, str | None]:
    """Resolve normalized (principal_phone, admin_office_phone) from DB settings with .env fallback."""
    principals = await resolve_principal_phones_from_db(db, redis, settings)
    managements = await resolve_management_phones_from_db(db, redis, settings)
    return (
        principals[0] if principals else None,
        managements[0] if managements else None,
    )


async def resolve_staff_escalation_phones_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[str]:
    """Return deduplicated normalized escalation phones reading DB overrides first, then .env."""
    principals = await resolve_principal_phones_from_db(db, redis, settings)
    managements = await resolve_management_phones_from_db(db, redis, settings)
    phones: list[str] = []
    for norm in (*principals, *managements):
        if norm and norm not in phones:
            phones.append(norm)
    return phones


async def resolve_venue_sms_targets(
    venue: Venue,
    db: AsyncSession,
    settings: Settings,
    *,
    event_type: str | NotificationEvent,
    redis: Redis | None = None,
) -> list[SmsRecipientTarget]:
    """Resolve deduplicated role-tagged SMS recipients for a venue and lifecycle event.

    Rules:
    - Payment events (`payment_received`, `payment_failed`, `refund_issued`, `deposit_released`):
      Principal + College Management ONLY (strictly excludes HODs).
    - Venue booking/approval/cancellation/reschedule events:
      Principal + College Management ALWAYS on every venue, PLUS matching Department HOD
      for department seminar halls (`CSC Seminar Hall`, `ISE Seminar Hall`, `Department Seminar Hall`, etc.).
      Campus-wide venues (`Main Auditorium`, `SJBIT Gallery`, `Open Ground`, `Indoor Stadium`, `Board Room`)
      notify Principal + College Management ONLY.
    """
    principals = await resolve_principal_phones_from_db(db, redis, settings)
    managements = await resolve_management_phones_from_db(db, redis, settings)

    targets: list[SmsRecipientTarget] = []
    seen_phones: set[str] = set()

    for phone in principals:
        if phone not in seen_phones:
            seen_phones.add(phone)
            targets.append(
                SmsRecipientTarget(
                    role="principal",
                    phone=phone,
                    label="Principal",
                    name="Principal",
                )
            )

    for phone in managements:
        if phone not in seen_phones:
            seen_phones.add(phone)
            targets.append(
                SmsRecipientTarget(
                    role="management",
                    phone=phone,
                    label="College Management",
                    name="College Management",
                )
            )

    ev_norm = str(event_type or "").strip().lower()
    if ev_norm in PAYMENT_SMS_EVENTS:
        return targets

    classification = classify_venue_sms_scope(venue)
    if not classification.is_dept_seminar:
        return targets

    dept_hods = await resolve_department_hods_from_db(db, redis, settings)
    hod_found = False
    for code in classification.department_codes:
        entry = dept_hods.get(code)
        if entry and entry.get("phone"):
            hod_phone = entry["phone"]
            hod_found = True
            if hod_phone not in seen_phones:
                seen_phones.add(hod_phone)
                targets.append(
                    SmsRecipientTarget(
                        role="hod",
                        phone=hod_phone,
                        label=entry.get("label") or f"{code} HOD",
                        name=entry.get("name") or f"{code} HOD",
                        email=entry.get("email") or None,
                    )
                )
            break

    if not hod_found:
        fallback_hod = resolve_venue_hod_target(venue, settings)
        if fallback_hod is not None and fallback_hod.phone not in seen_phones:
            seen_phones.add(fallback_hod.phone)
            targets.append(
                SmsRecipientTarget(
                    role="hod",
                    phone=fallback_hod.phone,
                    label=fallback_hod.label or venue.name,
                    name=fallback_hod.name,
                    email=fallback_hod.email,
                )
            )

    return targets

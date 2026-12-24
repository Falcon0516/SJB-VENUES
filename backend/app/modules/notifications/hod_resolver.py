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
_MECH_TOKEN_RE = re.compile(r"(?:^|[^a-z])(mech|mechanical)(?:[^a-z]|$)")
_ECE_TOKEN_RE = re.compile(r"(?:^|[^a-z])ece(?:[^a-z]|$)")
_CIVIL_TOKEN_RE = re.compile(r"(?:^|[^a-z])civil(?:[^a-z]|$)")
_AIML_TOKEN_RE = re.compile(r"(?:^|[^a-z])(aiml|ai-ml|ai\s*&\s*ml)(?:[^a-z]|$)")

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
    ("MECH", "Mechanical Department HOD"),
    ("ECE", "ECE Department HOD"),
    ("CIVIL", "Civil Department HOD"),
    ("AIML", "AI & ML Department HOD"),
    ("DEPT_SEMINAR", "Department Seminar Hall HOD"),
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
    is_mech = bool(_MECH_TOKEN_RE.search(combined)) or dept in {"MECH", "MECHANICAL"}
    is_ece = bool(_ECE_TOKEN_RE.search(combined)) or dept == "ECE"
    is_civil = bool(_CIVIL_TOKEN_RE.search(combined)) or dept == "CIVIL"
    is_aiml = bool(_AIML_TOKEN_RE.search(combined)) or dept in {"AIML", "AI_ML"}
    has_campus_wide_hint = any(
        tok in combined or tok in category for tok in _CAMPUS_WIDE_TOKENS
    )
    is_campus_wide = (
        has_campus_wide_hint or dept in _CAMPUS_WIDE_DEPT_CODES
    ) and not (is_csc or is_ise or is_mech or is_ece or is_civil or is_aiml)

    is_dept_seminar = (not is_campus_wide) and (
        is_csc
        or is_ise
        or is_mech
        or is_ece
        or is_civil
        or is_aiml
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
        if is_mech and "MECH" not in codes:
            codes.append("MECH")
        if is_ece and "ECE" not in codes:
            codes.append("ECE")
        if is_civil and "CIVIL" not in codes:
            codes.append("CIVIL")
        if is_aiml and "AIML" not in codes:
            codes.append("AIML")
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


async def _resolve_staff_users_by_routing_role(
    db: AsyncSession,
    routing_role: str,
) -> list[tuple[str, str, str | None, str | None]]:
    """Return (name, e164_phone, email, department_code) for active staff matching routing_role."""
    from app.core.enums import StaffRoleName, UserRoleType
    from app.core.models.auth import Profile, User
    from app.core.models.rbac import StaffRole, UserRole

    role_norm = routing_role.strip().lower()
    stmt = (
        select(User, Profile, StaffRole.name)
        .outerjoin(Profile, Profile.user_id == User.id)
        .outerjoin(UserRole, UserRole.user_id == User.id)
        .outerjoin(StaffRole, StaffRole.id == UserRole.role_id)
        .where(
            User.role_type == UserRoleType.STAFF.value,
            User.is_blocked.is_(False),
            User.archived_at.is_(None),
        )
    )
    rows = (await db.execute(stmt)).all()
    results: list[tuple[str, str, str | None, str | None]] = []
    seen: set[tuple[str, str]] = set()
    for user, profile, staff_role_name in rows:
        phone = normalize_e164_phone(user.phone)
        if not phone:
            continue
        extra = profile.extra if profile and isinstance(profile.extra, dict) else {}
        explicit_roles = [
            str(r).strip().lower()
            for r in (extra.get("sms_routing_roles") or [])
            if str(r).strip()
        ]
        designation = str(extra.get("designation") or "").strip().lower()
        dept_code = str(extra.get("department_code") or "").strip().upper() or None
        matched = False
        if role_norm == "principal":
            matched = (
                "principal" in explicit_roles
                or staff_role_name == StaffRoleName.PRINCIPAL.value
                or designation == "principal"
            )
        elif role_norm == "management":
            matched = (
                "management" in explicit_roles
                or staff_role_name == StaffRoleName.ADMINISTRATION.value
            )
        elif role_norm == "hod":
            matched = "hod" in explicit_roles or "hod" in designation
        if matched:
            key = (phone, dept_code or "")
            if key not in seen:
                seen.add(key)
                results.append((user.name, phone, user.email, dept_code))
    return results


async def _resolve_phone_display_names(
    db: AsyncSession,
    phones: list[str],
) -> dict[str, str]:
    """Map normalized E.164 phone numbers to active staff display names where available."""
    if not phones:
        return {}
    from app.core.enums import UserRoleType
    from app.core.models.auth import User

    rows = (
        await db.execute(
            select(User.name, User.phone).where(
                User.role_type == UserRoleType.STAFF.value,
                User.archived_at.is_(None),
                User.phone.is_not(None),
            )
        )
    ).all()
    out: dict[str, str] = {}
    phone_set = set(phones)
    for name, raw_phone in rows:
        norm = normalize_e164_phone(raw_phone)
        if norm and norm in phone_set and name and norm not in out:
            out[norm] = str(name).strip()
    return out


async def resolve_principal_phones_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[str]:
    """Resolve deduplicated E.164 Principal phones: DB settings -> active staff -> .env."""
    list_raw = await _read_setting_raw(db, redis, "notifications.principal_phones", None)
    phones = _normalize_phone_list(list_raw) if list_raw is not None else []
    if not phones:
        single_raw = await _read_setting_phone_str(db, redis, "notifications.principal_phone")
        phones = _normalize_phone_list(single_raw)
    if not phones:
        staff_principals = await _resolve_staff_users_by_routing_role(db, "principal")
        for _, p, _, _ in staff_principals:
            if p not in phones:
                phones.append(p)
    if not phones:
        phones = _normalize_phone_list(getattr(settings, "principal_phone", ""))
    return phones


async def resolve_management_phones_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[str]:
    """Resolve deduplicated E.164 Management phones: DB settings -> active staff -> .env."""
    list_raw = await _read_setting_raw(db, redis, "notifications.management_phones", None)
    phones = _normalize_phone_list(list_raw) if list_raw is not None else []
    if not phones:
        single_raw = await _read_setting_phone_str(db, redis, "notifications.admin_office_phone")
        phones = _normalize_phone_list(single_raw)
    if not phones:
        staff_mgmt = await _resolve_staff_users_by_routing_role(db, "management")
        for _, p, _, _ in staff_mgmt:
            if p not in phones:
                phones.append(p)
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


async def resolve_effective_venue_hod_target(
    venue: Venue,
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> HODTarget | None:
    """Resolve venue HOD contact using DB department_hods -> venue.hod_phone -> staff HOD -> .env -> JSON."""
    classification = classify_venue_sms_scope(venue)
    dept_hods = await resolve_department_hods_from_db(db, redis, settings)

    # 1. Check authoritative DB department_hods directory for classified department codes
    lookup_codes = list(classification.department_codes)
    venue_dept = (venue.department_code or "").strip().upper()
    if venue_dept and venue_dept not in lookup_codes:
        lookup_codes.insert(0, venue_dept)
    for code in lookup_codes:
        entry = dept_hods.get(code)
        if entry and entry.get("phone"):
            return HODTarget(
                name=entry.get("name") or f"{code} HOD",
                phone=entry["phone"],
                email=entry.get("email") or None,
                label=entry.get("label") or f"{code} HOD",
            )

    # 2. Check explicit venue override column / .env / JSON map
    direct_target = resolve_venue_hod_target(venue, settings)
    if direct_target is not None:
        return direct_target

    # 3. Check active staff directory HODs matching venue department code(s)
    if lookup_codes:
        staff_hods = await _resolve_staff_users_by_routing_role(db, "hod")
        code_set = set(lookup_codes)
        for name, phone, email, staff_dept in staff_hods:
            if staff_dept and staff_dept in code_set:
                return HODTarget(
                    name=name,
                    phone=phone,
                    email=email,
                    label=f"{staff_dept} HOD",
                )

    return None


async def list_all_hod_targets_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[HODTarget]:
    """List deduplicated HOD SMS targets from DB department_hods, venues, staff directory, and fallbacks."""
    targets: list[HODTarget] = []
    seen_phones: set[str] = set()

    dept_hods = await resolve_department_hods_from_db(db, redis, settings)
    for code, entry in dept_hods.items():
        phone = entry.get("phone") or ""
        if phone and phone not in seen_phones:
            seen_phones.add(phone)
            targets.append(
                HODTarget(
                    name=entry.get("name") or f"{code} HOD",
                    phone=phone,
                    email=entry.get("email") or None,
                    label=entry.get("label") or f"{code} HOD",
                )
            )

    staff_hods = await _resolve_staff_users_by_routing_role(db, "hod")
    for name, phone, email, dept_code in staff_hods:
        if phone and phone not in seen_phones:
            seen_phones.add(phone)
            targets.append(
                HODTarget(
                    name=name,
                    phone=phone,
                    email=email,
                    label=f"{dept_code} HOD" if dept_code else name,
                )
            )

    for fallback in await list_all_hod_targets(db, settings):
        if fallback.phone not in seen_phones:
            seen_phones.add(fallback.phone)
            targets.append(fallback)

    return targets


async def sync_staff_contact_to_sms_routing(
    db: AsyncSession,
    *,
    actor_id: Any,
    user_name: str,
    user_email: str | None,
    old_phone: str | None,
    new_phone: str | None,
    old_sms_roles: set[str],
    new_sms_roles: set[str],
    old_department_code: str | None,
    new_department_code: str | None,
) -> tuple[list[str], list[str]]:
    """Atomically keep Principal, Management, and Department HOD SMS settings in sync with Staff Directory.

    Returns (updated_setting_keys, updated_venue_slugs) for post-commit cache invalidation.
    """
    setting_keys_updated: list[str] = []
    venue_slugs_updated: list[str] = []
    old_norm = normalize_e164_phone(old_phone)
    new_norm = normalize_e164_phone(new_phone)

    async def _sync_role_phone_list(
        *,
        role_key: str,
        list_key: str,
        single_key: str,
        role_label: str,
    ) -> None:
        had_role = role_key in old_sms_roles
        has_role = role_key in new_sms_roles
        if not had_role and not has_role:
            return
        raw_list = await _read_setting_raw(db, None, list_key, None)
        if raw_list is not None:
            phones = _normalize_phone_list(raw_list)
        else:
            raw_single = await _read_setting_phone_str(db, None, single_key)
            phones = _normalize_phone_list(raw_single)

        before_phones = list(phones)
        # Remove old phone when changed or role was unassigned
        if old_norm and old_norm in phones and (not has_role or old_norm != new_norm):
            phones = [p for p in phones if p != old_norm]
        # Add/promote new phone when role is active
        if has_role and new_norm:
            phones = [p for p in phones if p != new_norm]
            phones.insert(0, new_norm)

        if phones != before_phones or (has_role and new_norm and raw_list is None):
            await settings_repository.upsert_setting(
                db,
                key=list_key,
                value=phones,
                updated_by=actor_id,
                change_note=f"Synced {role_label} phone from Staff Directory ({user_name})",
            )
            await settings_repository.upsert_setting(
                db,
                key=single_key,
                value=phones[0] if phones else "",
                updated_by=actor_id,
                change_note=f"Synced primary {role_label} phone from Staff Directory ({user_name})",
            )
            setting_keys_updated.extend([list_key, single_key])

    await _sync_role_phone_list(
        role_key="principal",
        list_key="notifications.principal_phones",
        single_key="notifications.principal_phone",
        role_label="Principal",
    )
    await _sync_role_phone_list(
        role_key="management",
        list_key="notifications.management_phones",
        single_key="notifications.admin_office_phone",
        role_label="College Management",
    )

    had_hod = "hod" in old_sms_roles
    has_hod = "hod" in new_sms_roles
    old_dept = (old_department_code or "").strip().upper()
    new_dept = (new_department_code or "").strip().upper()
    if had_hod or has_hod:
        dept_row = await settings_repository.get_setting_row(db, "notifications.department_hods")
        dept_map: dict[str, dict[str, str]] = (
            dict(dept_row.value) if dept_row is not None and isinstance(dept_row.value, dict) else {}
        )
        dept_changed = False
        canonical_labels = dict(CANONICAL_DEPARTMENT_HODS)
        active_venues = list(
            (await db.execute(select(Venue).where(Venue.archived_at.is_(None)))).scalars().all()
        )

        # If moved off old dept or HOD role removed, clear old phone only if it belonged to this staff member
        if had_hod and old_dept and (not has_hod or old_dept != new_dept):
            existing_old = (
                dict(dept_map.get(old_dept) or {})
                if isinstance(dept_map.get(old_dept), dict)
                else {}
            )
            stored_old_phone = normalize_e164_phone(
                str(existing_old.get("hod_phone") or existing_old.get("phone") or "")
            )
            if stored_old_phone and old_norm and stored_old_phone == old_norm:
                existing_old["hod_phone"] = ""
                dept_map[old_dept] = existing_old
                dept_changed = True
            for v in active_venues:
                v_cls = classify_venue_sms_scope(v)
                if (
                    v_cls.is_dept_seminar
                    and old_dept in v_cls.department_codes
                    and old_norm is not None
                    and normalize_e164_phone(v.hod_phone) == old_norm
                ):
                    v.hod_phone = None
                    venue_slugs_updated.append(v.slug)

        # Assign/update new department HOD entry and matching department seminar halls
        if has_hod and new_dept:
            dept_map[new_dept] = {
                "department_code": new_dept,
                "label": canonical_labels.get(new_dept, f"{new_dept} HOD"),
                "hod_name": user_name,
                "hod_phone": new_norm or "",
                "hod_email": (user_email or "").strip(),
            }
            dept_changed = True
            from app.core.publishing import EntityPublishingService, entity_storage_key

            for v in active_venues:
                v_cls = classify_venue_sms_scope(v)
                if v_cls.is_dept_seminar and new_dept in v_cls.department_codes:
                    if not v.department_code:
                        v.department_code = new_dept
                    v.hod_name = user_name or None
                    v.hod_phone = new_norm
                    v.hod_email = (user_email or "").strip() or None
                    storage_key = entity_storage_key("venue", v.id)
                    for block in (
                        await EntityPublishingService.get_draft_row(db, storage_key),
                        await EntityPublishingService.get_published_row(db, storage_key),
                    ):
                        if block is not None and isinstance(block.content, dict):
                            block.content = {
                                **block.content,
                                "department_code": v.department_code,
                                "hod_name": v.hod_name,
                                "hod_phone": v.hod_phone,
                                "hod_email": v.hod_email,
                            }
                    if v.slug not in venue_slugs_updated:
                        venue_slugs_updated.append(v.slug)

        if dept_changed:
            await settings_repository.upsert_setting(
                db,
                key="notifications.department_hods",
                value=dept_map,
                updated_by=actor_id,
                change_note=f"Synced HOD contact from Staff Directory ({user_name})",
            )
            setting_keys_updated.append("notifications.department_hods")

    return setting_keys_updated, venue_slugs_updated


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
    display_names = await _resolve_phone_display_names(db, [*principals, *managements])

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
                    name=display_names.get(phone, "Principal"),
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
                    name=display_names.get(phone, "College Management"),
                )
            )

    ev_norm = str(event_type or "").strip().lower()
    if ev_norm in PAYMENT_SMS_EVENTS:
        return targets

    classification = classify_venue_sms_scope(venue)
    if not classification.is_dept_seminar:
        return targets

    hod_target = await resolve_effective_venue_hod_target(venue, db, redis, settings)
    if hod_target is not None and hod_target.phone not in seen_phones:
        seen_phones.add(hod_target.phone)
        targets.append(
            SmsRecipientTarget(
                role="hod",
                phone=hod_target.phone,
                label=hod_target.label or venue.name,
                name=hod_target.name,
                email=hod_target.email,
            )
        )

    return targets

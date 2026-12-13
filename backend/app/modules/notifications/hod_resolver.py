"""Venue HOD phone resolution, E.164 normalization, and staff escalation phone helpers."""

import json
import re
from dataclasses import dataclass
from typing import Any

from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.models.venues import Venue
from app.modules.settings import repository as settings_repository
from app.modules.settings import service as settings_service

_STRIP_PHONE_RE = re.compile(r"[\s\-().]+")
_INDIAN_10_RE = re.compile(r"^[6-9]\d{9}$")
_INDIAN_12_RE = re.compile(r"^91[6-9]\d{9}$")
_INDIAN_11_ZERO_RE = re.compile(r"^0[6-9]\d{9}$")
_E164_DIGITS_RE = re.compile(r"^\+[1-9]\d{7,14}$")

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


async def _read_setting_phone_str(db: AsyncSession, redis: Redis | None, key: str) -> str:
    if redis is not None:
        val = await settings_service.get_setting_value(db, redis, key)
        return str(val or "")
    row = await settings_repository.get_setting_row(db, key)
    return str(row.value or "") if row is not None else ""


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


async def resolve_escalation_phone_pair_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> tuple[str | None, str | None]:
    """Resolve normalized (principal_phone, admin_office_phone) from DB settings with .env fallback."""
    db_principal = await _read_setting_phone_str(db, redis, "notifications.principal_phone")
    db_admin = await _read_setting_phone_str(db, redis, "notifications.admin_office_phone")
    principal = normalize_e164_phone(db_principal) or normalize_e164_phone(
        getattr(settings, "principal_phone", "")
    )
    admin = normalize_e164_phone(db_admin) or normalize_e164_phone(
        getattr(settings, "admin_office_phone", "")
    )
    return principal, admin


async def resolve_staff_escalation_phones_from_db(
    db: AsyncSession,
    redis: Redis | None,
    settings: Settings,
) -> list[str]:
    """Return deduplicated normalized escalation phones reading DB overrides first, then .env."""
    principal, admin = await resolve_escalation_phone_pair_from_db(db, redis, settings)
    phones: list[str] = []
    for norm in (principal, admin):
        if norm and norm not in phones:
            phones.append(norm)
    return phones

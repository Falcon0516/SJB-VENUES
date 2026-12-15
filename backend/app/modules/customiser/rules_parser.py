"""Deterministic rule-based parser for Customiser Describe & Guided modes (LLM-free fallback)."""

import calendar
import html
import re
from collections.abc import Sequence
from datetime import UTC, datetime, time, timedelta
from decimal import Decimal
from typing import Any

from app.core.money import format_inr
from app.core.time import IST, ensure_utc, to_ist
from app.modules.customiser.redaction import neutralize_prompt_injection, redact_pii
from app.modules.customiser.schemas import (
    CustomiserParseResponse,
    MissingFieldPrompt,
    ParsedChip,
)

_WEEKDAYS: dict[str, int] = {
    "monday": 0,
    "mon": 0,
    "tuesday": 1,
    "tue": 1,
    "tues": 1,
    "wednesday": 2,
    "wed": 2,
    "thursday": 3,
    "thu": 3,
    "thur": 3,
    "thurs": 3,
    "friday": 4,
    "fri": 4,
    "saturday": 5,
    "sat": 5,
    "sunday": 6,
    "sun": 6,
}

_MONTHS: dict[str, int] = {
    name.lower(): idx
    for idx, name in enumerate(calendar.month_name)
    if name
}
_MONTHS.update({name.lower(): idx for idx, name in enumerate(calendar.month_abbr) if name})

_WORD_NUMBERS: dict[str, int] = {
    "zero": 0,
    "one": 1,
    "a": 1,
    "an": 1,
    "two": 2,
    "three": 3,
    "four": 4,
    "five": 5,
    "six": 6,
    "seven": 7,
    "eight": 8,
    "nine": 9,
    "ten": 10,
    "eleven": 11,
    "twelve": 12,
    "thirteen": 13,
    "fourteen": 14,
    "fifteen": 15,
    "sixteen": 16,
    "seventeen": 17,
    "eighteen": 18,
    "nineteen": 19,
    "twenty": 20,
    "twenty-five": 25,
    "twenty five": 25,
    "thirty": 30,
    "thirty-five": 35,
    "thirty five": 35,
    "forty": 40,
    "forty-five": 45,
    "forty five": 45,
    "fifty": 50,
    "sixty": 60,
    "seventy": 70,
    "seventy-five": 75,
    "seventy five": 75,
    "eighty": 80,
    "ninety": 90,
    "hundred": 100,
    "two hundred": 200,
    "three hundred": 300,
    "four hundred": 400,
    "five hundred": 500,
    "six hundred": 600,
    "seven hundred": 700,
    "eight hundred": 800,
    "thousand": 1000,
}

_EVENT_TYPE_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("conference", re.compile(r"\b(?:conference|summit|conclave)\b", re.I)),
    ("convocation", re.compile(r"\b(?:convocation|graduation|valedictory)\b", re.I)),
    ("cultural", re.compile(r"\b(?:cultural|fest|concert|dance|music|drama|annual\s+day)\b", re.I)),
    ("hackathon", re.compile(r"\b(?:hackathon|coding\s+contest|ideathon)\b", re.I)),
    ("symposium", re.compile(r"\b(?:symposium|colloquium)\b", re.I)),
    ("workshop", re.compile(r"\b(?:workshop|bootcamp|hands-on|training)\b", re.I)),
    ("seminar", re.compile(r"\b(?:seminar|talk|guest\s+lecture|lecture|keynote|orientation)\b", re.I)),
    ("webinar", re.compile(r"\b(?:webinar|hybrid\s+event|virtual\s+event)\b", re.I)),
    ("exhibition", re.compile(r"\b(?:exhibition|expo|showcase|fair)\b", re.I)),
    ("sports", re.compile(r"\b(?:sports?|tournament|badminton|shuttle|table\s+tennis|tt|chess|carrom|basketball|volleyball|indoor\s+games?|indoor\s+sports?|play|playing|match|matches|game|games|athletics?)\b", re.I)),
    ("placement", re.compile(r"\b(?:placement|recruitment|campus\s+drive|interview)\b", re.I)),
    ("meeting", re.compile(r"\b(?:board\s+meeting|meeting|roundtable|review\s+session|panel)\b", re.I)),
    ("ceremony", re.compile(r"\b(?:ceremony|awards?(?:\s+night)?|inauguration|felicitation)\b", re.I)),
]

_ACTIVITY_KEYWORD_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("badminton", re.compile(r"\b(?:badminton|shuttle)\b", re.I)),
    ("table_tennis", re.compile(r"\b(?:table\s+tennis|tt)\b", re.I)),
    ("chess", re.compile(r"\bchess\b", re.I)),
    ("carrom", re.compile(r"\bcarrom\b", re.I)),
    ("basketball", re.compile(r"\bbasketball\b", re.I)),
    ("volleyball", re.compile(r"\bvolleyball\b", re.I)),
    ("indoor_games", re.compile(r"\b(?:indoor\s+(?:games?|sports?)|play|playing|match|matches|game|games|athletics?)\b", re.I)),
    ("sports", re.compile(r"\bsports?\b", re.I)),
    ("tournament", re.compile(r"\btournament\b", re.I)),
    ("cultural", re.compile(r"\b(?:cultural|fest|concert|dance|music|drama|annual\s+day)\b", re.I)),
    ("convocation", re.compile(r"\b(?:convocation|graduation|valedictory)\b", re.I)),
    ("hackathon", re.compile(r"\b(?:hackathon|coding\s+contest|ideathon)\b", re.I)),
    ("seminar", re.compile(r"\b(?:seminar|guest\s+lecture|lecture|keynote|orientation)\b", re.I)),
    ("workshop", re.compile(r"\b(?:workshop|bootcamp|hands-on|training)\b", re.I)),
    ("conference", re.compile(r"\b(?:conference|summit|conclave|symposium)\b", re.I)),
    ("exhibition", re.compile(r"\b(?:exhibition|expo|showcase)\b", re.I)),
    ("meeting", re.compile(r"\b(?:board\s+meeting|meeting|roundtable|interview)\b", re.I)),
]

_FACILITY_SLUG_NORMALIZATION: dict[str, str] = {
    "audio-system": "audio",
    "audio_system": "audio",
    "audio": "audio",
    "sound-system": "audio",
    "sound_system": "audio",
    "pa-system": "audio",
    "pa_system": "audio",
    "projection": "projector",
    "lcd-projector": "projector",
    "lcd_projector": "projector",
    "projector": "projector",
    "stage-lighting": "lighting",
    "stage_lighting": "lighting",
    "lighting": "lighting",
    "air-conditioning": "ac",
    "air_conditioning": "ac",
    "air-conditioned": "ac",
    "air_conditioned": "ac",
    "ac": "ac",
    "wheelchair-access": "accessibility",
    "wheelchair_access": "accessibility",
    "accessibility-needs": "accessibility",
    "accessibility_needs": "accessibility",
    "accessibility": "accessibility",
    "power-backup": "power_backup",
    "power_backup": "power_backup",
    "green-rooms": "green_room",
    "green_rooms": "green_room",
    "green-room": "green_room",
    "green_room": "green_room",
    "changing-rooms": "changing_rooms",
    "changing_rooms": "changing_rooms",
    "changing-room": "changing_rooms",
    "changing_room": "changing_rooms",
    "live-streaming": "live_streaming",
    "live_streaming": "live_streaming",
    "live-stream": "live_streaming",
    "live_stream": "live_streaming",
    "video-conferencing": "live_streaming",
    "video_conferencing": "live_streaming",
    "acoustic-panelling": "acoustic_panelling",
    "acoustic_panelling": "acoustic_panelling",
    "wi-fi": "wifi",
    "wifi": "wifi",
    "stage-area": "stage",
    "stage_area": "stage",
}


def strip_html_text(raw: str | None) -> str:
    """Convert stored HTML snippets into clean plain text preserving rule wording."""
    if not raw:
        return ""
    text = re.sub(r"</(?:li|p|div|h\d|tr)>|<br\s*/?>", " ", raw, flags=re.I)
    text = re.sub(r"<[^>]+>", " ", text)
    text = html.unescape(text)
    return re.sub(r"\s+", " ", text).strip()


def normalize_facility_slug(slug: str) -> str:
    """Normalize kebab-case, snake_case, and guided-form facility slugs canonically."""
    cleaned = str(slug).strip().lower()
    if cleaned in _FACILITY_SLUG_NORMALIZATION:
        return _FACILITY_SLUG_NORMALIZATION[cleaned]
    snake = cleaned.replace("-", "_").replace(" ", "_")
    return _FACILITY_SLUG_NORMALIZATION.get(snake, snake)


def extract_activity_keywords(text: str) -> list[str]:
    """Detect specific indoor sports, games, or campus event activity keywords."""
    found: list[str] = []
    for key, pattern in _ACTIVITY_KEYWORD_PATTERNS:
        if pattern.search(text) and key not in found:
            found.append(key)
    return found


_VENUE_TYPO_REPLACEMENTS: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"\bindor\b", re.I), "indoor"),
    (re.compile(r"\bstadiam\b", re.I), "stadium"),
    (re.compile(r"\bauditorum\b", re.I), "auditorium"),
    (re.compile(r"\bauditiorium\b", re.I), "auditorium"),
    (re.compile(r"\bseminor\b", re.I), "seminar"),
    (re.compile(r"\bgalery\b", re.I), "gallery"),
    (re.compile(r"\bsjb\s+gallery\b", re.I), "sjbit gallery"),
]

_STOPWORD_DEPT_CODES: frozenset[str] = frozenset({"is", "in", "it", "at", "or", "to", "of", "on", "as", "by"})


def extract_venue_name_mentions(
    text: str,
    venue_catalog: Sequence[tuple[str, str, str | None] | tuple[str, str, str | None, str | None]],
) -> list[str]:
    """Identify specific venues mentioned by name, slug, typo alias, or department code."""
    lowered = re.sub(r"\s+", " ", text.lower()).strip()
    if not lowered:
        return []
    norm_l = lowered
    for pat, repl in _VENUE_TYPO_REPLACEMENTS:
        norm_l = pat.sub(repl, norm_l)

    exact_matches: list[str] = []
    partial_matches: list[str] = []

    for entry in venue_catalog:
        name = entry[0]
        slug = entry[1]
        location_text = entry[2] if len(entry) >= 3 else None
        department_code = entry[3] if len(entry) >= 4 else None

        name_l = name.strip().lower()
        slug_words = slug.strip().lower().replace("-", " ")
        loc_l = (location_text or "").lower()
        dept_l = (department_code or "").strip().lower()

        if re.search(rf"\b{re.escape(name_l)}\b", norm_l) or (
            slug_words and re.search(rf"\b{re.escape(slug_words)}\b", norm_l)
        ):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # Indoor Stadium / badminton stadium / badminton court aliases & typos
        if (
            "stadium" in name_l or "indoor-stadium" in slug.lower() or "arena" in name_l
        ) and re.search(
            r"\b(?:indoor\s+stadium|badminton\s+stadium|badminton\s+court|sports\s+stadium|sports\s+arena)\b",
            norm_l,
        ):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # CSC / CSE Seminar Hall aliases
        if (
            "csc" in name_l
            or "cse" in name_l
            or dept_l in {"csc", "cse"}
            or "computer science" in loc_l
        ) and re.search(
            r"\b(?:cse|cs|csc|computer\s+science)\s+seminar(?:\s+hall)?\b",
            norm_l,
        ):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # ISE Seminar Hall aliases
        if (
            "ise" in name_l
            or "ise" in slug_words
            or dept_l == "ise"
            or "information science" in loc_l
            or "information science" in name_l
        ) and re.search(
            r"\b(?:ise|is|information\s+science)\s+seminar(?:\s+hall)?\b",
            norm_l,
        ):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # Department Seminar Hall alias
        if ("dept" in slug_words or "department" in name_l or dept_l in {"dept", "department"}) and re.search(
            r"\b(?:dept\.?|department)\s+seminar(?:\s+hall)?\b", norm_l
        ):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # Direct department_code mention (e.g. "ISE", "CSC", "ECE" paired with seminar/hall or standalone)
        if dept_l and (
            re.search(rf"\b{re.escape(dept_l)}\s+(?:seminar|hall|room|block)\b", norm_l)
            or (dept_l not in _STOPWORD_DEPT_CODES and len(dept_l) >= 2 and re.search(rf"\b{re.escape(dept_l)}\b", norm_l))
        ):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # SJBIT / SJB Gallery & Main Auditorium explicit phrases
        if "gallery" in name_l and re.search(r"\bsjbit\s+gallery\b", norm_l):
            if name not in exact_matches:
                exact_matches.append(name)
            continue
        if "main" in name_l and "auditorium" in name_l and re.search(r"\bmain\s+auditorium\b", norm_l):
            if name not in exact_matches:
                exact_matches.append(name)
            continue

        # Distinctive single/two-word venue references (avoid generic "hall" alone)
        partial_checks = (
            ("auditorium", r"\bauditorium\b"),
            ("stadium", r"\bstadium\b"),
            ("gallery", r"\bgallery\b"),
            ("board", r"\bboard\s*room\b"),
        )
        if any(
            token in name_l and re.search(pattern, norm_l)
            for token, pattern in partial_checks
        ) and name not in partial_matches:
            partial_matches.append(name)

    return exact_matches + [m for m in partial_matches if m not in exact_matches]


def _coerce_bool(val: Any) -> bool | None:
    if isinstance(val, bool):
        return val
    if isinstance(val, str):
        v = val.strip().lower()
        if v in {"true", "yes", "1"}:
            return True
        if v in {"false", "no", "0"}:
            return False
    return None


def _coerce_budget_paise(answers: dict[str, Any]) -> int | None:
    if answers.get("budget_paise") is not None:
        try:
            return max(0, int(float(answers["budget_paise"])))
        except (TypeError, ValueError):
            pass
    for inr_key in ("budget_inr", "budget_rupees"):
        raw = answers.get(inr_key)
        if raw is not None:
            try:
                return max(0, round(float(raw) * 100))
            except (TypeError, ValueError):
                pass
    return None


def normalize_customiser_answers(answers: dict[str, Any]) -> dict[str, Any]:
    """Normalize guided-form and describe-mode answer aliases into canonical keys."""
    norm = dict(answers)

    if norm.get("stage") is None and norm.get("stage_area") is not None:
        coerced = _coerce_bool(norm["stage_area"])
        norm["stage"] = coerced if coerced is not None else norm["stage_area"]

    if norm.get("ac") is None and norm.get("air_conditioning") is not None:
        coerced = _coerce_bool(norm["air_conditioning"])
        norm["ac"] = coerced if coerced is not None else norm["air_conditioning"]

    if norm.get("accessibility") is None:
        for key in ("wheelchair_access", "accessibility_needs"):
            if norm.get(key) is not None:
                coerced = _coerce_bool(norm[key])
                norm["accessibility"] = coerced if coerced is not None else norm[key]
                break

    budget_paise = _coerce_budget_paise(norm)
    if budget_paise is not None:
        norm["budget_paise"] = budget_paise

    if isinstance(norm.get("facilities"), list):
        norm["facilities"] = [
            normalize_facility_slug(str(f)) for f in norm["facilities"] if str(f).strip()
        ]

    return norm

_FACILITY_PATTERNS: list[tuple[str, str, re.Pattern[str]]] = [
    ("microphone", "Microphones", re.compile(r"\b(?:wireless\s+mics?|cordless\s+mics?|collar\s+mics?|lapel\s+mics?|microphones?|mics?)\b", re.I)),
    ("speakers", "Audio & speakers", re.compile(r"\b(?:speakers?|sound\s+system|pa\s+system|audio\s+system|good\s+sound|audio)\b", re.I)),
    ("lighting", "Stage lighting", re.compile(r"\b(?:stage\s+lights?|stage\s+lighting|spotlights?|lighting|lights?)\b", re.I)),
    ("projector", "LCD / Projector", re.compile(r"\b(?:lcd\s+projector|projector|projection\s+screen|led\s+wall|screen|display|av\s+setup|audio[\s-]?visual)\b", re.I)),
    ("live_streaming", "Live streaming", re.compile(r"\b(?:live[\s-]?stream(?:ing)?|broadcast|youtube\s+live|hybrid\s+stream|video\s+recording)\b", re.I)),
    ("wifi", "High-speed Wi-Fi", re.compile(r"\b(?:wi[\s-]?fi|internet|broadband|lan\s+ports?)\b", re.I)),
    ("power_backup", "Power backup", re.compile(r"\b(?:power\s+backup|generator|ups\s+backup|dg\s+backup|backup\s+power)\b", re.I)),
    ("green_room", "Green room", re.compile(r"\b(?:green\s+rooms?|backstage|changing\s+rooms?|vip\s+lounge)\b", re.I)),
    ("parking", "Parking", re.compile(r"\b(?:car\s+parking|parking|valet)\b", re.I)),
]

_BUDGET_PATTERNS: list[tuple[re.Pattern[str], int]] = [
    # "Rs 40,000", "₹ 1,20,000", "INR 40000"
    (
        re.compile(
            r"(?:₹|\brs\.?|\binr)\s*(\d[\d,]*(?:\.\d+)?)\s*(k|thousand|lakhs?|lacs?)?",
            re.I,
        ),
        1,
    ),
    # "40k budget", "under 35k", "budget of 50k"
    (
        re.compile(
            r"\b(?:budget|under|below|within|around|about|max(?:imum)?|up\s*to)?\s*(\d[\d,]*(?:\.\d+)?)\s*(k|lakhs?|lacs?|rupees?)\b",
            re.I,
        ),
        1,
    ),
    # "budget 40000", "budget is 30,000"
    (
        re.compile(
            r"\b(?:budget(?:\s+(?:is|of|around|about|under|max))?|spend(?:\s+up\s+to)?)\s*(?:₹|\brs\.?|\binr)?\s*(\d[\d,]*(?:\.\d+)?)\b",
            re.I,
        ),
        1,
    ),
]

_WORD_BUDGET_RE = re.compile(
    r"\b(?:budget\s*(?:of|is|around|about|under)?\s*|under\s+|within\s+|around\s+|about\s+|for\s+)?([a-z-]+(?:\s+[a-z-]+)?)\s+"
    r"(thousand|lakhs?|lacs?)(?:\s+rupees?)?\b",
    re.I,
)


def _multiplier_for_unit(unit: str | None) -> int:
    if not unit:
        return 1
    u = unit.lower().strip()
    if u in {"k", "thousand"}:
        return 1_000
    if u in {"lakh", "lakhs", "lac", "lacs"}:
        return 100_000
    return 1


def _extract_budget_paise(text: str) -> tuple[int | None, list[tuple[int, int]]]:
    """Extract budget in integer paise along with matched character spans."""
    spans: list[tuple[int, int]] = []
    for pattern, _ in _BUDGET_PATTERNS:
        for m in pattern.finditer(text):
            raw_num = m.group(1).replace(",", "")
            unit = m.group(2) if m.lastindex and m.lastindex >= 2 else None
            try:
                rupees = Decimal(raw_num) * Decimal(_multiplier_for_unit(unit))
            except Exception:
                continue
            if rupees >= Decimal("500"):
                spans.append(m.span())
                return int(rupees * 100), spans

    for wm in _WORD_BUDGET_RE.finditer(text):
        phrase = wm.group(1).lower().strip()
        for prefix in ("around ", "about ", "under ", "within ", "of ", "is "):
            if phrase.startswith(prefix):
                phrase = phrase[len(prefix) :].strip()
        word_val = _WORD_NUMBERS.get(phrase)
        if word_val is not None:
            mult = _multiplier_for_unit(wm.group(2))
            spans.append(wm.span())
            return word_val * mult * 100, spans

    return None, spans


def _strip_spans(text: str, spans: list[tuple[int, int]]) -> str:
    if not spans:
        return text
    chars = list(text)
    for start, end in spans:
        for i in range(start, min(end, len(chars))):
            chars[i] = " "
    return "".join(chars)


def _extract_occupancy(text: str, budget_spans: list[tuple[int, int]]) -> int | None:
    masked = _strip_spans(text, budget_spans)
    # Remove explicit dates / years / clock times so numbers like "2026" or "15th" aren't confused
    masked = re.sub(r"\b\d{4}-\d{1,2}-\d{1,2}\b", " ", masked)
    masked = re.sub(r"\b\d{1,2}/\d{1,2}/\d{2,4}\b", " ", masked)
    masked = re.sub(r"\b\d{1,2}(?::\d{2})?\s*(?:am|pm)\b", " ", masked, flags=re.I)

    # Range like "300-400 guests" -> upper bound 400
    range_m = re.search(
        r"\b(\d{1,4})\s*(?:-|to)\s*(\d{1,4})\s*(?:guests?|people|persons?|pax|attendees?|participants?|students?|members?|delegates?|seats?)\b",
        masked,
        re.I,
    )
    if range_m:
        val = max(int(range_m.group(1)), int(range_m.group(2)))
        if 5 <= val <= 5000:
            return val

    # Explicit unit after number: "400 guests", "1,000 seats", "300-guest"
    unit_m = re.search(
        r"\b([\d,]{1,6})[\s-]*(?:\+\s*)?(?:guests?|people|persons?|pax|attendees?|participants?|students?|members?|delegates?|seats?|seater|capacity)\b",
        masked,
        re.I,
    )
    if unit_m:
        val = int(unit_m.group(1).replace(",", ""))
        if 2 <= val <= 5000:
            return val

    # Prefix phrasing: "audience of 400", "capacity 600", "for around 250"
    prefix_m = re.search(
        r"\b(?:capacity(?:\s+of)?|audience(?:\s+of)?|crowd(?:\s+of)?|gathering(?:\s+of)?|attendance(?:\s+of)?|for\s+(?:around|about|approx(?:imately)?|nearly|upto|up\s+to)?)\s*~?\s*([\d,]{1,6})\b",
        masked,
        re.I,
    )
    if prefix_m:
        val = int(prefix_m.group(1).replace(",", ""))
        if 2 <= val <= 5000:
            return val

    # Word-number guests: "five hundred guests", "two hundred people"
    word_m = re.search(
        r"\b(a\s+thousand|thousand|[a-z]+(?:\s+hundred)?)\s+(?:guests?|people|persons?|pax|attendees?|participants?|students?|members?|delegates?|seats?)\b",
        masked,
        re.I,
    )
    if word_m:
        w = word_m.group(1).lower().strip()
        if w == "a thousand":
            return 1000
        if w in _WORD_NUMBERS and _WORD_NUMBERS[w] >= 5:
            return _WORD_NUMBERS[w]

    return None


def _parse_clock_time(hour_str: str, minute_str: str | None, ampm: str | None) -> time | None:
    hour = int(hour_str)
    minute = int(minute_str or 0)
    if ampm:
        ap = ampm.lower()
        if ap == "pm" and hour < 12:
            hour += 12
        elif ap == "am" and hour == 12:
            hour = 0
    if not (0 <= hour <= 23 and 0 <= minute <= 59):
        return None
    return time(hour, minute)


def _extract_time_range_and_duration(text: str) -> tuple[time | None, time | None, int | None, int | None]:
    """Return (start_time, end_time, duration_hours, duration_days)."""
    start_t: time | None = None
    end_t: time | None = None
    duration_hours: int | None = None
    duration_days: int | None = None

    # Strip calendar dates before matching clock ranges so "2026-12-20" isn't confused with "12-20"
    time_text = re.sub(r"\b\d{4}-\d{1,2}-\d{1,2}\b", " ", text)
    time_text = re.sub(r"\b\d{1,2}[/-]\d{1,2}[/-]\d{2,4}\b", " ", time_text)

    # Explicit clock range: "10am to 4pm", "9:30 am - 5:30 pm", "10:00 to 16:00"
    range_pat = re.compile(
        r"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*(?:to|-|–)\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b",
        re.I,
    )
    range_m = next(
        (
            m
            for m in range_pat.finditer(time_text)
            if (m.group(3) or m.group(6) or m.group(2) or m.group(5))
        ),
        None,
    )
    if range_m:
        ap1 = range_m.group(3)
        ap2 = range_m.group(6)
        # Infer missing am/pm sensibly for campus hours
        if not ap1 and ap2 and ap2.lower() == "pm" and int(range_m.group(1)) <= 12:
            h1 = int(range_m.group(1))
            ap1 = "am" if h1 >= 8 and h1 < 12 else "pm"
        t1 = _parse_clock_time(range_m.group(1), range_m.group(2), ap1)
        t2 = _parse_clock_time(range_m.group(4), range_m.group(5), ap2)
        if t1 and t2:
            start_t, end_t = t1, t2
            dt1 = datetime(2026, 1, 1, t1.hour, t1.minute)
            dt2 = datetime(2026, 1, 1, t2.hour, t2.minute)
            if dt2 > dt1:
                diff_hrs = max(1, round((dt2 - dt1).total_seconds() / 3600))
                duration_hours = diff_hrs

    if duration_hours is None:
        days_m = re.search(r"\b(\d+)\s*(?:days?|d)\b", text, re.I)
        if days_m and int(days_m.group(1)) >= 1:
            duration_days = min(30, int(days_m.group(1)))
            duration_hours = duration_days * 8

    if duration_hours is None:
        hrs_m = re.search(r"\b(\d+(?:\.\d+)?)\s*(?:hours?|hrs?)\b", text, re.I)
        if hrs_m:
            duration_hours = max(1, min(72, round(float(hrs_m.group(1)))))

    if duration_hours is None:
        if re.search(r"\bhalf[\s-]?day\b", text, re.I):
            duration_hours = 4
        elif re.search(r"\b(?:full[\s-]?day|whole\s+day|all\s+day)\b", text, re.I):
            duration_hours = 8

    if start_t is None:
        single_t = re.search(r"\b(?:from|at|starting)\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b", text, re.I)
        if single_t:
            start_t = _parse_clock_time(single_t.group(1), single_t.group(2), single_t.group(3))

    if start_t is None:
        if re.search(r"\bmorning\b", text, re.I):
            start_t = time(9, 0)
            if duration_hours is None:
                duration_hours = 4
        elif re.search(r"\bafternoon\b", text, re.I):
            start_t = time(13, 0)
            if duration_hours is None:
                duration_hours = 4
        elif re.search(r"\bevening\b", text, re.I):
            start_t = time(16, 0)
            if duration_hours is None:
                duration_hours = 4

    return start_t, end_t, duration_hours, duration_days


def _resolve_date_ist(text: str, now_ist: datetime) -> datetime | None:
    """Resolve explicit or relative date expressions relative to now_ist."""
    today = now_ist.date()

    # ISO YYYY-MM-DD
    iso_m = re.search(r"\b(20\d{2})-(\d{1,2})-(\d{1,2})\b", text)
    if iso_m:
        try:
            return datetime(int(iso_m.group(1)), int(iso_m.group(2)), int(iso_m.group(3)), tzinfo=IST)
        except ValueError:
            pass

    # DD/MM/YYYY or DD-MM-YYYY
    dmy_m = re.search(r"\b(\d{1,2})[/-](\d{1,2})[/-](20\d{2})\b", text)
    if dmy_m:
        try:
            return datetime(int(dmy_m.group(3)), int(dmy_m.group(2)), int(dmy_m.group(1)), tzinfo=IST)
        except ValueError:
            pass

    # "day after tomorrow" / "tomorrow" / "today"
    if re.search(r"\bday\s+after\s+tomorrow\b", text, re.I):
        d = today + timedelta(days=2)
        return datetime(d.year, d.month, d.day, tzinfo=IST)
    if re.search(r"\btomorrow\b", text, re.I):
        d = today + timedelta(days=1)
        return datetime(d.year, d.month, d.day, tzinfo=IST)
    if re.search(r"\btoday\b", text, re.I):
        return datetime(today.year, today.month, today.day, tzinfo=IST)

    # "first/second/third/fourth/last week of <Month>"
    week_m = re.search(
        r"\b(first|1st|second|2nd|third|3rd|fourth|4th|last)\s+week\s+of\s+([a-z]+)(?:\s+(20\d{2}))?\b",
        text,
        re.I,
    )
    if week_m:
        ord_str = week_m.group(1).lower()
        month_num = _MONTHS.get(week_m.group(2).lower())
        if month_num:
            year = int(week_m.group(3)) if week_m.group(3) else today.year
            day_map = {
                "first": 2,
                "1st": 2,
                "second": 9,
                "2nd": 9,
                "third": 16,
                "3rd": 16,
                "fourth": 23,
                "4th": 23,
            }
            if ord_str == "last":
                last_day = calendar.monthrange(year, month_num)[1]
                target_day = max(1, last_day - 4)
            else:
                target_day = day_map[ord_str]
            candidate = datetime(year, month_num, target_day, tzinfo=IST).date()
            if not week_m.group(3) and candidate < today:
                year += 1
                if ord_str == "last":
                    target_day = max(1, calendar.monthrange(year, month_num)[1] - 4)
                candidate = datetime(year, month_num, target_day, tzinfo=IST).date()
            return datetime(candidate.year, candidate.month, candidate.day, tzinfo=IST)

    # "15th March" / "15 Mar" / "March 15"
    dm_m = re.search(
        r"\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?([a-z]{3,9})(?:\s+(20\d{2}))?\b",
        text,
        re.I,
    )
    if dm_m and dm_m.group(2).lower() in _MONTHS:
        day = int(dm_m.group(1))
        month_num = _MONTHS[dm_m.group(2).lower()]
        year = int(dm_m.group(3)) if dm_m.group(3) else today.year
        try:
            cand = datetime(year, month_num, day, tzinfo=IST).date()
            if not dm_m.group(3) and cand < today:
                cand = datetime(year + 1, month_num, day, tzinfo=IST).date()
            return datetime(cand.year, cand.month, cand.day, tzinfo=IST)
        except ValueError:
            pass

    md_m = re.search(
        r"\b([a-z]{3,9})\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(20\d{2}))?\b",
        text,
        re.I,
    )
    if md_m and md_m.group(1).lower() in _MONTHS:
        month_num = _MONTHS[md_m.group(1).lower()]
        day = int(md_m.group(2))
        year = int(md_m.group(3)) if md_m.group(3) else today.year
        try:
            cand = datetime(year, month_num, day, tzinfo=IST).date()
            if not md_m.group(3) and cand < today:
                cand = datetime(year + 1, month_num, day, tzinfo=IST).date()
            return datetime(cand.year, cand.month, cand.day, tzinfo=IST)
        except ValueError:
            pass

    # "this/next weekend" -> Saturday
    wknd_m = re.search(r"\b(this|next)?\s*weekend\b", text, re.I)
    if wknd_m:
        modifier = (wknd_m.group(1) or "this").lower()
        days_until_sat = (5 - today.weekday()) % 7
        if modifier == "next":
            days_until_sat = days_until_sat + 7 if days_until_sat <= 2 else days_until_sat
        elif days_until_sat == 0:
            days_until_sat = 7
        d = today + timedelta(days=days_until_sat)
        return datetime(d.year, d.month, d.day, tzinfo=IST)

    # "next Saturday", "this Friday", "on Monday"
    wd_m = re.search(
        r"\b(this|next|coming|on)?\s*(monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tue|tues|wed|thu|thurs|fri|sat|sun)\b",
        text,
        re.I,
    )
    if wd_m:
        modifier = (wd_m.group(1) or "").lower()
        target_wd = _WEEKDAYS[wd_m.group(2).lower()]
        delta = (target_wd - today.weekday()) % 7
        if modifier == "next":
            if delta == 0:
                delta = 7
            elif delta <= 3 and target_wd >= today.weekday():
                delta += 7
        elif delta == 0:
            delta = 7
        d = today + timedelta(days=delta)
        return datetime(d.year, d.month, d.day, tzinfo=IST)

    return None


def _clamp_window_ist(
    starts_ist: datetime,
    duration_hours: int,
    *,
    now_ist: datetime,
    min_lead_hours: int,
    advance_window_days: int,
) -> tuple[datetime, datetime, bool]:
    earliest = now_ist + timedelta(hours=min_lead_hours)
    latest_date = (now_ist + timedelta(days=advance_window_days)).date()
    clamped = False

    if starts_ist < earliest:
        clamped = True
        # Move to earliest feasible daytime slot in IST
        candidate_hour = max(8, min(16, earliest.hour + (1 if earliest.minute > 0 else 0)))
        starts_ist = datetime(
            earliest.year, earliest.month, earliest.day, candidate_hour, 0, tzinfo=IST
        )
        if starts_ist < earliest:
            next_d = earliest.date() + timedelta(days=1)
            starts_ist = datetime(next_d.year, next_d.month, next_d.day, 9, 0, tzinfo=IST)

    if starts_ist.date() > latest_date:
        clamped = True
        starts_ist = datetime(
            latest_date.year,
            latest_date.month,
            latest_date.day,
            starts_ist.hour,
            starts_ist.minute,
            tzinfo=IST,
        )

    ends_ist = starts_ist + timedelta(hours=duration_hours)
    return starts_ist, ends_ist, clamped


def _build_missing_prompts(
    fields: dict[str, Any],
    form_schema: dict[str, Any] | None = None,
) -> list[MissingFieldPrompt]:
    default_prompts: list[tuple[str, str]] = [
        ("occupancy", "How many guests are you expecting?"),
        ("date_window", "When do you need the venue?"),
        ("duration_hours", "How many hours or days is your event?"),
        ("budget_paise", "Do you have an approximate budget in mind?"),
        ("event_type", "What kind of event are you planning?"),
    ]
    prompt_overrides: dict[str, str] = {}
    if form_schema:
        questions = form_schema.get("questions") or form_schema.get("fields") or []
        if isinstance(questions, list):
            for q in questions:
                if isinstance(q, dict) and q.get("key") and q.get("prompt"):
                    prompt_overrides[str(q["key"])] = str(q["prompt"])

    missing: list[MissingFieldPrompt] = []
    for key, default_prompt in default_prompts:
        if key not in fields or fields[key] is None:
            missing.append(
                MissingFieldPrompt(
                    key=key,
                    prompt=prompt_overrides.get(key, default_prompt),
                )
            )
    return missing


def parse_with_rules(
    raw_text: str,
    *,
    form_schema: dict[str, Any] | None = None,
    now_utc: datetime | None = None,
    advance_window_days: int = 30,
    min_lead_hours: int = 24,
) -> CustomiserParseResponse:
    """Parse free-text requirements deterministically using regex, synonyms, and IST dates."""
    safe_text = neutralize_prompt_injection(redact_pii(raw_text))
    now_ist = to_ist(ensure_utc(now_utc) if now_utc else datetime.now(UTC))

    fields: dict[str, Any] = {}
    chips: list[ParsedChip] = []

    # 1. Budget
    budget_paise, budget_spans = _extract_budget_paise(safe_text)
    if budget_paise is not None:
        fields["budget_paise"] = budget_paise
        chips.append(
            ParsedChip(
                key="budget_paise",
                label=format_inr(budget_paise),
                value=budget_paise,
                confidence=0.88,
            )
        )

    # 2. Occupancy
    occupancy = _extract_occupancy(safe_text, budget_spans)
    if occupancy is not None:
        fields["occupancy"] = occupancy
        chips.append(
            ParsedChip(
                key="occupancy",
                label=f"{occupancy:,} guests",
                value=occupancy,
                confidence=0.95,
            )
        )

    # 3. Event type & activity keywords
    for event_key, pattern in _EVENT_TYPE_PATTERNS:
        if pattern.search(safe_text):
            fields["event_type"] = event_key
            chips.append(
                ParsedChip(
                    key="event_type",
                    label=event_key.replace("_", " ").title(),
                    value=event_key,
                    confidence=0.9,
                )
            )
            break

    activity_keywords = extract_activity_keywords(safe_text)
    if activity_keywords:
        fields["activity_keywords"] = activity_keywords

    # 4. Stage
    if re.search(r"\b(?:no\s+stage|without\s+(?:a\s+)?stage|stage\s+not\s+needed)\b", safe_text, re.I):
        fields["stage"] = False
    elif re.search(r"\b(?:stage|dais|podium)\b", safe_text, re.I):
        fields["stage"] = True
        chips.append(ParsedChip(key="stage", label="Stage", value=True, confidence=0.9))

    # 5. Facilities
    facilities: list[str] = []
    for slug, label, pattern in _FACILITY_PATTERNS:
        if pattern.search(safe_text):
            facilities.append(slug)
            chips.append(
                ParsedChip(
                    key=f"facility:{slug}",
                    label=label,
                    value=slug,
                    confidence=0.88,
                )
            )
    if facilities:
        fields["facilities"] = facilities

    # 6. Air conditioning
    if re.search(r"\b(?:non[\s-]?ac|without\s+ac|no\s+ac)\b", safe_text, re.I):
        fields["ac"] = False
        chips.append(ParsedChip(key="ac", label="Non-AC ok", value=False, confidence=0.85))
    elif re.search(r"\b(?:air[\s-]?condition(?:ed|ing)|a/?c)\b", safe_text, re.I):
        fields["ac"] = True
        chips.append(ParsedChip(key="ac", label="Air-conditioned", value=True, confidence=0.9))

    # 7. Accessibility
    if re.search(
        r"\b(?:wheelchair|ramp|lift|elevator|accessible|accessibility|differently[\s-]?abled|elderly)\b",
        safe_text,
        re.I,
    ):
        fields["accessibility"] = True
        chips.append(
            ParsedChip(
                key="accessibility",
                label="Wheelchair accessible",
                value=True,
                confidence=0.9,
            )
        )

    # 8. Duration & time range
    start_t, end_t, duration_hours, duration_days = _extract_time_range_and_duration(safe_text)
    if duration_days is not None:
        fields["duration_days"] = duration_days
    if duration_hours is not None:
        fields["duration_hours"] = duration_hours
        dur_label = (
            f"{duration_days} days"
            if duration_days and duration_days > 1
            else f"{duration_hours} hours"
        )
        chips.append(
            ParsedChip(
                key="duration_hours",
                label=dur_label,
                value=duration_hours,
                confidence=0.9,
            )
        )

    # 9. Date window (IST, clamped to booking window)
    resolved_date = _resolve_date_ist(safe_text, now_ist)
    if resolved_date is not None:
        effective_start_t = start_t or time(9, 0)
        raw_starts_ist = datetime(
            resolved_date.year,
            resolved_date.month,
            resolved_date.day,
            effective_start_t.hour,
            effective_start_t.minute,
            tzinfo=IST,
        )
        effective_dur = duration_hours or 4
        if duration_hours is None:
            fields["duration_hours"] = effective_dur
        starts_ist, ends_ist, clamped = _clamp_window_ist(
            raw_starts_ist,
            effective_dur,
            now_ist=now_ist,
            min_lead_hours=min_lead_hours,
            advance_window_days=advance_window_days,
        )
        if not clamped and start_t and end_t:
            candidate_end = datetime(
                starts_ist.year,
                starts_ist.month,
                starts_ist.day,
                end_t.hour,
                end_t.minute,
                tzinfo=IST,
            )
            if candidate_end > starts_ist:
                ends_ist = candidate_end
        date_window_val = {
            "starts_at": starts_ist.isoformat(),
            "ends_at": ends_ist.isoformat(),
            "date": starts_ist.date().isoformat(),
            "clamped": clamped,
        }
        fields["date_window"] = date_window_val
        date_label = starts_ist.strftime("%a %d %b, %I:%M %p IST")
        if clamped:
            date_label += " (adjusted to window)"
        chips.append(
            ParsedChip(
                key="date_window",
                label=date_label,
                value=date_window_val,
                confidence=0.82 if clamped else 0.9,
            )
        )

    missing = _build_missing_prompts(fields, form_schema=form_schema)
    return CustomiserParseResponse(
        fields=fields,
        chips=chips,
        missing=missing,
        source="rules",
    )

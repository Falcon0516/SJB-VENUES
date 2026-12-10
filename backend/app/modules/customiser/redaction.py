"""PII redaction and prompt-injection neutralization for customiser text."""

import re

_EMAIL_RE = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")
_PHONE_RE = re.compile(
    r"(?:\+91[\s-]?)?(?:0?\d{2,4}[\s-]?\d{6,8}|[6-9]\d{4}[\s-]?\d{5}|\b\d{10}\b)"
)
_AADHAAR_RE = re.compile(r"\b\d{4}[\s-]?\d{4}[\s-]?\d{4}\b")
_PAN_RE = re.compile(r"\b[A-Z]{5}\d{4}[A-Z]\b")
_GSTIN_RE = re.compile(r"\b\d{2}[A-Z]{5}\d{4}[A-Z]\d[Z][0-9A-Z]\b")
_NAME_INTRO_RE = re.compile(
    r"\b(?:my\s+name\s+is|i\s+am|i'm|this\s+is|contact\s+(?:person|me)?\s*(?:is|:)?|call\s+me\s+at?)\s+"
    r"([A-Z][a-z]+(?:\s+[A-Z][a-z]+){0,2})",
    re.IGNORECASE,
)

_INJECTION_PATTERNS = [
    re.compile(r"ignore\s+(?:all\s+|any\s+|the\s+)?(?:previous|prior|above)\s+instructions?", re.IGNORECASE),
    re.compile(r"disregard\s+(?:all\s+|any\s+|the\s+)?(?:previous|prior|above)\s+instructions?", re.IGNORECASE),
    re.compile(r"(?:^|\n)\s*(?:system|assistant|developer)\s*:\s*", re.IGNORECASE),
    re.compile(r"you\s+are\s+now\s+(?:a|an|the)\s+[^\n.]{1,80}", re.IGNORECASE),
    re.compile(r"output\s+(?:only\s+)?(?:raw\s+)?(?:sql|secrets?|env|system\s+prompt)", re.IGNORECASE),
]


def redact_pii(text: str) -> str:
    """Remove emails, phone numbers, IDs, and self-introduced personal names before LLM/storage."""
    cleaned = _EMAIL_RE.sub("[REDACTED_EMAIL]", text)
    cleaned = _GSTIN_RE.sub("[REDACTED_GSTIN]", cleaned)
    cleaned = _PAN_RE.sub("[REDACTED_ID]", cleaned)
    cleaned = _AADHAAR_RE.sub("[REDACTED_ID]", cleaned)
    cleaned = _PHONE_RE.sub("[REDACTED_PHONE]", cleaned)

    def _replace_intro(match: re.Match[str]) -> str:
        full = match.group(0)
        name_part = match.group(1)
        lowered = name_part.lower()
        # Avoid redacting common event phrases like "I am looking" / "I am hosting"
        if lowered in {
            "looking",
            "hosting",
            "planning",
            "organising",
            "organizing",
            "booking",
            "interested",
            "expecting",
            "conducting",
            "running",
        }:
            return full
        return full[: -len(name_part)] + "[REDACTED_NAME]"

    cleaned = _NAME_INTRO_RE.sub(_replace_intro, cleaned)
    return cleaned


def neutralize_prompt_injection(text: str) -> str:
    """Strip prompt-injection directives safely without altering legitimate requirements."""
    cleaned = text
    for pattern in _INJECTION_PATTERNS:
        cleaned = pattern.sub(" ", cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def sanitize_for_llm(text: str) -> str:
    """Redact PII and neutralize prompt-injection directives."""
    return neutralize_prompt_injection(redact_pii(text))


def normalize_for_cache(text: str) -> str:
    """Normalise redacted text for deterministic cache keys."""
    return re.sub(r"\s+", " ", redact_pii(text).strip().lower())

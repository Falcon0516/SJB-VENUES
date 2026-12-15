"""Shared structured AI block formatting engine for Renter and Principal/Staff assistants."""

import re
from typing import Any, Literal

from pydantic import BaseModel, Field

from app.adapters.llm import strip_think_blocks


class AiFormattedBlock(BaseModel):
    """UI-ready visual block emitted by Renter Concierge and Staff/Principal AI."""

    kind: Literal[
        "summary",
        "bullets",
        "metrics",
        "slot_list",
        "profile_card",
        "clarification",
        "actions",
    ]
    title: str | None = None
    body: str | None = None
    items: list[dict[str, Any]] = Field(default_factory=list)
    badges: list[str] = Field(default_factory=list)


_HEADING_RE = re.compile(r"^\s{0,3}(#{1,4})\s+(.+?)\s*#*\s*$")
_BOLD_HEADING_RE = re.compile(r"^\s*\*\*([^*:\n]{2,80}):?\*\*\s*$")
_BULLET_RE = re.compile(r"^\s*(?:[-*•]+|\d+[.)])\s+(.+?)\s*$")
_KV_LINE_RE = re.compile(
    r"^(?:\*\*([^*:\n]{1,48}):\*\*|\*\*([^*:\n]{1,48})\*\*:|([A-Za-z][A-Za-z0-9 &/_()-]{1,40}):)\s+(.+)$"
)
_INLINE_METRIC_SEG_RE = re.compile(
    r"^\*\*([^*:\n]{1,40}):?\*\*:?\s*(.+)$|^([A-Za-z][A-Za-z0-9 &/_-]{1,32}):\s+(.+)$"
)
_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?])\s+(?=[A-Z₹0-9])")
_MATCH_BADGE_RE = re.compile(r"\((\d{1,3}%\s*match)\s*(?:·\s*([^)]+))?\)", re.IGNORECASE)


def _strip_md_emphasis(text: str) -> str:
    cleaned = re.sub(r"\*\*([^*]+)\*\*", r"\1", text)
    cleaned = re.sub(r"`([^`]+)`", r"\1", cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def _infer_tone(text: str) -> str | None:
    lowered = text.lower()
    if any(w in lowered for w in ("fail", "blocked", "conflict", "rejected", "over_budget", "warning")):
        if any(w in lowered for w in ("fail", "blocked", "conflict", "rejected")):
            return "red"
        return "amber"
    if any(w in lowered for w in ("warn", "pending", "needs", "tight", "caution", "clarif")):
        return "amber"
    if any(w in lowered for w in ("pass", "verified", "free", "available", "confirmed", "best match", "strong")):
        return "green"
    return None


def _parse_inline_metrics_line(line: str) -> list[dict[str, Any]] | None:
    """Convert lines like '**Capacity:** 800 · **Mode:** Request' into metric items."""
    if "·" not in line and "|" not in line:
        return None
    parts = [p.strip() for p in re.split(r"\s*[·|]\s*", line) if p.strip()]
    if len(parts) < 2:
        return None
    items: list[dict[str, Any]] = []
    for part in parts:
        m = _INLINE_METRIC_SEG_RE.match(part)
        if not m:
            return None
        label = _strip_md_emphasis(m.group(1) or m.group(3) or "")
        value = _strip_md_emphasis(m.group(2) or m.group(4) or "")
        if not label or not value:
            return None
        tone = _infer_tone(f"{label} {value}") or "navy"
        items.append({"label": label, "value": value, "tone": tone})
    return items


def _parse_bullet_item(raw_line: str) -> dict[str, Any]:
    """Parse a single markdown bullet/numbered line into structured UI item fields."""
    m_bullet = _BULLET_RE.match(raw_line)
    content = m_bullet.group(1).strip() if m_bullet else raw_line.strip()

    # Check numbered/bulleted venue match format: **Venue Name** (95% match · Capacity 800 · Est. ₹20,000)
    match_badge = _MATCH_BADGE_RE.search(content)
    if match_badge and content.startswith("**"):
        lead_end = content.find("**", 2)
        if lead_end > 2:
            venue_name = content[2:lead_end].strip()
            badge_str = match_badge.group(1).strip()
            rest_in_parens = (match_badge.group(2) or "").strip()
            after = content[match_badge.end() :].strip(" -–—·")
            detail_parts = [p for p in (rest_in_parens, _strip_md_emphasis(after)) if p]
            item: dict[str, Any] = {
                "label": venue_name,
                "badge": badge_str,
                "tone": "green" if badge_str.startswith(("8", "9", "100")) else "navy",
            }
            if detail_parts:
                item["detail"] = " · ".join(detail_parts)
            return item

    kv = _KV_LINE_RE.match(content)
    if kv:
        label = _strip_md_emphasis(kv.group(1) or kv.group(2) or kv.group(3) or "")
        rest = _strip_md_emphasis(kv.group(4) or "")
        item = {"label": label}
        tone = _infer_tone(f"{label} {rest}")
        if tone:
            item["tone"] = tone
        if len(rest) <= 55 and not rest.endswith("."):
            item["value"] = rest
        else:
            item["detail"] = rest
        return item

    clean = _strip_md_emphasis(content)
    item = {"label": clean}
    tone = _infer_tone(clean)
    if tone:
        item["tone"] = tone
    return item


def _split_sections(text: str) -> list[tuple[str | None, list[str]]]:
    sections: list[tuple[str | None, list[str]]] = []
    current_title: str | None = None
    current_lines: list[str] = []

    for raw_line in text.splitlines():
        stripped = raw_line.strip()
        h_match = _HEADING_RE.match(raw_line)
        b_match = _BOLD_HEADING_RE.match(raw_line) if not h_match else None
        if h_match:
            if current_title is not None or current_lines:
                sections.append((current_title, current_lines))
            current_title = _strip_md_emphasis(h_match.group(2))
            current_lines = []
        elif b_match:
            if current_title is not None or current_lines:
                sections.append((current_title, current_lines))
            current_title = _strip_md_emphasis(b_match.group(1))
            current_lines = []
        else:
            if stripped or current_lines:
                current_lines.append(raw_line.rstrip())

    if current_title is not None or current_lines:
        sections.append((current_title, current_lines))
    return sections


def _section_to_blocks(
    title: str | None,
    lines: list[str],
    *,
    is_first: bool,
) -> list[AiFormattedBlock]:
    blocks: list[AiFormattedBlock] = []
    para_lines: list[str] = []
    bullet_lines: list[str] = []
    inline_metrics: list[dict[str, Any]] = []

    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        if _BULLET_RE.match(line):
            bullet_lines.append(line)
            continue
        metric_items = _parse_inline_metrics_line(stripped)
        if metric_items is not None:
            inline_metrics.extend(metric_items)
            continue
        para_lines.append(_strip_md_emphasis(stripped))

    prose = " ".join(para_lines).strip()

    if prose and not bullet_lines:
        sentences = _SENTENCE_SPLIT_RE.split(prose)
        if title is None and (len(sentences) > 2 or len(prose) > 240):
            lead = " ".join(sentences[:2]).strip()
            rest = sentences[2:]
            blocks.append(
                AiFormattedBlock(
                    kind="summary",
                    title="Summary" if is_first else None,
                    body=lead,
                )
            )
            if rest:
                blocks.append(
                    AiFormattedBlock(
                        kind="bullets",
                        title="Key Points",
                        items=[{"label": s.strip()} for s in rest if s.strip()],
                    )
                )
        else:
            blocks.append(
                AiFormattedBlock(
                    kind="summary",
                    title=title or ("Summary" if is_first else None),
                    body=prose,
                )
            )
    elif bullet_lines and not prose:
        blocks.append(
            AiFormattedBlock(
                kind="bullets",
                title=title or "Highlights",
                items=[_parse_bullet_item(b) for b in bullet_lines],
            )
        )
    elif bullet_lines and prose:
        if title is None and is_first:
            blocks.append(AiFormattedBlock(kind="summary", title="Summary", body=prose))
            blocks.append(
                AiFormattedBlock(
                    kind="bullets",
                    title="Top Matches",
                    items=[_parse_bullet_item(b) for b in bullet_lines],
                )
            )
        else:
            blocks.append(
                AiFormattedBlock(
                    kind="bullets",
                    title=title,
                    body=prose,
                    items=[_parse_bullet_item(b) for b in bullet_lines],
                )
            )

    if inline_metrics:
        blocks.append(
            AiFormattedBlock(
                kind="metrics",
                title=f"{title} — Snapshot" if (title and not blocks) else None,
                items=inline_metrics,
            )
        )

    return blocks


def structure_markdown_to_blocks(
    text: str,
    *,
    extra_blocks: list[AiFormattedBlock] | None = None,
) -> list[AiFormattedBlock]:
    """Transform any LLM/rules Markdown text plus optional rich blocks into clean visual blocks."""
    cleaned = strip_think_blocks(text or "").replace("\r\n", "\n").strip()
    extras = list(extra_blocks or [])

    parsed_blocks: list[AiFormattedBlock] = []
    if cleaned:
        sections = _split_sections(cleaned)
        for idx, (title, lines) in enumerate(sections):
            parsed_blocks.extend(_section_to_blocks(title, lines, is_first=(idx == 0)))

    if not extras:
        return parsed_blocks

    clarifications = [b for b in extras if b.kind == "clarification"]
    extra_metrics = [b for b in extras if b.kind == "metrics"]
    middle_cards = [b for b in extras if b.kind in {"profile_card", "slot_list"}]
    other_extras = [b for b in extras if b.kind in {"summary", "bullets"}]
    tail_actions = [b for b in extras if b.kind == "actions"]

    has_clarification = bool(clarifications)
    filtered_parsed: list[AiFormattedBlock] = []
    for blk in parsed_blocks:
        # Avoid echoing a duplicate "Confirmation needed" prose block when a rich clarification card exists
        if (
            has_clarification
            and blk.kind == "summary"
            and (blk.title or "").strip().lower().startswith("confirmation needed")
        ):
            continue
        # Avoid redundant inline metrics block when structured metrics block is already provided
        if extra_metrics and blk.kind == "metrics":
            continue
        filtered_parsed.append(blk)

    ordered: list[AiFormattedBlock] = []
    ordered.extend(clarifications)

    first_summary_idx = next(
        (i for i, b in enumerate(filtered_parsed) if b.kind == "summary"),
        None,
    )
    if first_summary_idx is not None:
        ordered.append(filtered_parsed[first_summary_idx])
        remaining_parsed = [
            b for i, b in enumerate(filtered_parsed) if i != first_summary_idx
        ]
    else:
        remaining_parsed = filtered_parsed

    ordered.extend(extra_metrics)
    ordered.extend(middle_cards)
    ordered.extend(remaining_parsed)
    ordered.extend(other_extras)
    ordered.extend(tail_actions)
    return ordered


def _format_item_markdown(kind: str, item: dict[str, Any]) -> str:
    label = str(item.get("label") or item.get("venue") or item.get("name") or "").strip()
    value = str(item.get("value") or item.get("window") or "").strip()
    detail = str(item.get("detail") or "").strip()
    badge = str(item.get("badge") or "").strip()
    route = str(item.get("route") or "").strip()

    suffix_parts: list[str] = []
    if badge:
        suffix_parts.append(f"[{badge}]")
    if value and detail:
        body = f"{value} — {detail}"
    elif value:
        body = value
    elif detail:
        body = detail
    else:
        body = ""

    if kind == "actions" and route:
        return f"- **{label or 'Action'}** ({route})"

    if label and body:
        line = f"- **{label}:** {body}"
    elif label:
        line = f"- {label}"
    elif body:
        line = f"- {body}"
    else:
        return ""

    if suffix_parts:
        line = f"{line} {' '.join(suffix_parts)}"
    return line


def blocks_to_markdown(blocks: list[AiFormattedBlock]) -> str:
    """Render structured AI blocks back into clean, human-readable Markdown."""
    sections: list[str] = []
    for block in blocks:
        lines: list[str] = []
        if block.title:
            lines.append(f"### {block.title}")
        if block.badges:
            lines.append(" · ".join(f"`{b}`" for b in block.badges))
        if block.body:
            lines.append(block.body.strip())
        if block.items:
            if block.kind == "metrics":
                metric_bits = [
                    f"**{it.get('label')}:** {it.get('value')}"
                    for it in block.items
                    if it.get("label") and it.get("value") is not None
                ]
                if metric_bits:
                    lines.append(" · ".join(metric_bits))
            else:
                for it in block.items:
                    rendered = _format_item_markdown(block.kind, it)
                    if rendered:
                        lines.append(rendered)
        if lines:
            sections.append("\n".join(lines))
    return "\n\n".join(sections)

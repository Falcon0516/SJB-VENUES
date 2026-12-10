"""Unit tests for HTML/SVG sanitizer, diff summary, confirmation tokens, and form schemas."""

import pytest
from pydantic import ValidationError

from app.core.enums import ErrorCode
from app.core.errors import AppError
from app.core.publishing import (
    compute_diff,
    generate_confirmation_token,
    sanitize_html,
    sanitize_svg,
    verify_confirmation_token,
)
from app.modules.forms.schemas import FormSchemaDocument


def test_html_sanitizer_strips_xss_and_keeps_safe_markup() -> None:
    dirty = (
        '<h3>Main Hall</h3><p>Welcome <strong>guests</strong>!</p>'
        '<script>alert("xss")</script>'
        '<img src=x onerror="alert(1)" />'
        '<a href="javascript:alert(1)" onclick="hack()">bad</a>'
        '<a href="https://sjbit.edu.in" title="Campus">SJBIT</a>'
    )
    clean = sanitize_html(dirty)
    assert "<script>" not in clean
    assert "alert(" not in clean
    assert "onerror" not in clean
    assert "javascript:" not in clean
    assert "<h3>Main Hall</h3>" in clean
    assert "<strong>guests</strong>" in clean
    assert '<a href="https://sjbit.edu.in" rel="noopener noreferrer" title="Campus">SJBIT</a>' in clean


def test_svg_sanitizer_strips_scripts_and_rejects_doctype() -> None:
    dirty_svg = (
        '<svg viewBox="0 0 24 24">'
        '<script>evil()</script>'
        '<path d="M2 2 L20 20" stroke="#000" onclick="steal()" />'
        '<foreignObject><div>bad</div></foreignObject>'
        "</svg>"
    )
    clean = sanitize_svg(dirty_svg)
    assert "<script" not in clean
    assert "foreignobject" not in clean.lower()
    assert "onclick" not in clean
    assert "M2 2 L20 20" in clean

    with pytest.raises(AppError) as exc:
        sanitize_svg('<!DOCTYPE svg><svg><path d="M0 0"/></svg>')
    assert exc.value.code == ErrorCode.VALIDATION_ERROR


def test_compute_diff_and_confirmation_token() -> None:
    before = {"name": "Old Hall", "capacity": 100, "obsolete": True}
    after = {"name": "New Hall", "capacity": 100, "extra": "yes"}
    diffs = compute_diff(before, after)
    by_field = {d.field: d for d in diffs}
    assert by_field["name"].change_type == "modified"
    assert by_field["name"].before == "Old Hall"
    assert by_field["name"].after == "New Hall"
    assert by_field["obsolete"].change_type == "removed"
    assert by_field["extra"].change_type == "added"
    assert "capacity" not in by_field

    token = generate_confirmation_token("venue", "123", after, secret_key="unit-secret")
    verify_confirmation_token(token, "venue", "123", after, secret_key="unit-secret")

    with pytest.raises(AppError) as missing_exc:
        verify_confirmation_token(None, "venue", "123", after, secret_key="unit-secret")
    assert missing_exc.value.code == ErrorCode.VALIDATION_ERROR

    with pytest.raises(AppError) as stale_exc:
        verify_confirmation_token(
            token, "venue", "123", {"name": "Changed Again"}, secret_key="unit-secret"
        )
    assert stale_exc.value.code == ErrorCode.VERSION_CONFLICT


def test_form_schema_discriminated_union_validation() -> None:
    doc = FormSchemaDocument.model_validate(
        {
            "title": "Customiser",
            "fields": [
                {"type": "number", "key": "guests", "label": "Guests", "min": 10, "max": 1000, "step": 10},
                {"type": "slider", "key": "budget", "label": "Budget", "min": 1000, "max": 50000},
                {
                    "type": "single_choice",
                    "key": "event_type",
                    "label": "Event",
                    "options": [{"value": "conf", "label": "Conference"}],
                },
                {
                    "type": "multi_choice",
                    "key": "extras",
                    "label": "Extras",
                    "options": [{"value": "mic", "label": "Mic"}],
                },
                {
                    "type": "chips",
                    "key": "tags",
                    "label": "Tags",
                    "options": [{"value": "ac", "label": "AC"}],
                },
                {
                    "type": "dropdown",
                    "key": "duration",
                    "label": "Duration",
                    "options": [{"value": "half", "label": "Half Day"}],
                },
                {"type": "toggle", "key": "stage", "label": "Need stage", "default": True},
                {"type": "text", "key": "title", "label": "Title", "min_length": 2, "max_length": 100},
                {"type": "long_text", "key": "notes", "label": "Notes"},
                {"type": "image_upload", "key": "logo", "label": "Logo"},
                {"type": "url", "key": "website", "label": "Website"},
            ],
        }
    )
    assert len(doc.fields) == 11

    # Duplicate keys rejected
    with pytest.raises(ValidationError):
        FormSchemaDocument.model_validate(
            {
                "title": "Bad",
                "fields": [
                    {"type": "text", "key": "dup", "label": "A"},
                    {"type": "toggle", "key": "dup", "label": "B"},
                ],
            }
        )

    # Slider max < min rejected
    with pytest.raises(ValidationError):
        FormSchemaDocument.model_validate(
            {
                "title": "Bad Slider",
                "fields": [{"type": "slider", "key": "s1", "label": "S", "min": 100, "max": 50}],
            }
        )

    # Choice field missing options rejected
    with pytest.raises(ValidationError):
        FormSchemaDocument.model_validate(
            {
                "title": "Bad Choice",
                "fields": [{"type": "chips", "key": "c1", "label": "C", "options": []}],
            }
        )

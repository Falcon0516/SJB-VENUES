"""PDF (Jinja2 + WeasyPrint) and XLSX (openpyxl / OOXML fallback) report exporters."""

import asyncio
import html
import io
import zipfile
from typing import Any
from xml.sax.saxutils import escape as xml_escape

from jinja2 import Environment, select_autoescape

from app.core.money import format_inr
from app.core.time import format_ist_display, to_ist
from app.modules.reports.schemas import ReportResponse, ReportType

_JINJA_ENV = Environment(autoescape=select_autoescape(["html", "xml"]))

_PDF_TEMPLATE = _JINJA_ENV.from_string(
    """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<style>
  @page { size: A4; margin: 16mm 14mm; }
  body {
    font-family: 'Inter', 'DejaVu Sans', sans-serif;
    color: #14233C;
    background: #FFFFFF;
    font-size: 10.5px;
    line-height: 1.45;
  }
  .header {
    border-bottom: 2px solid #B88A44;
    padding-bottom: 10px;
    margin-bottom: 16px;
    display: flex;
    justify-content: space-between;
    align-items: flex-end;
  }
  .brand-title {
    font-size: 16px;
    font-weight: 700;
    color: #14233C;
    margin: 0;
  }
  .brand-sub {
    font-size: 9.5px;
    color: #5C6B82;
    margin: 2px 0 0 0;
  }
  .report-meta {
    text-align: right;
    font-size: 9.5px;
    color: #5C6B82;
  }
  .report-title {
    font-size: 14px;
    font-weight: 700;
    color: #0D1829;
    margin: 0 0 8px 0;
  }
  .summary-box {
    background: #FAF7F2;
    border: 1px solid #E5DFD3;
    border-left: 3px solid #B88A44;
    padding: 10px 12px;
    margin-bottom: 14px;
  }
  table {
    width: 100%;
    border-collapse: collapse;
    margin-top: 8px;
    margin-bottom: 16px;
  }
  th {
    background: #14233C;
    color: #FAF7F2;
    text-align: left;
    padding: 6px 8px;
    font-size: 9.5px;
    font-weight: 600;
  }
  td {
    border-bottom: 1px solid #E5DFD3;
    padding: 6px 8px;
    font-size: 9.5px;
  }
  tr:nth-child(even) td {
    background: #FCFBF8;
  }
  .footer {
    margin-top: 20px;
    padding-top: 8px;
    border-top: 1px solid #E5DFD3;
    font-size: 8.5px;
    color: #5C6B82;
    text-align: center;
  }
</style>
</head>
<body>
  <div class="header">
    <div>
      <div class="brand-title">{{ institution_name }}</div>
      <div class="brand-sub">{{ address }}</div>
    </div>
    <div class="report-meta">
      <div><strong>{{ report_label }}</strong></div>
      <div>Period: {{ from_label }} to {{ to_label }}</div>
      <div>Generated: {{ generated_label }}</div>
    </div>
  </div>

  <h2 class="report-title">{{ report_label }}</h2>

  {% if summary_text %}
  <div class="summary-box">{{ summary_text }}</div>
  {% endif %}

  {% for section in sections %}
  <h3>{{ section.title }}</h3>
  <table>
    <thead>
      <tr>
        {% for col in section.headers %}
        <th>{{ col }}</th>
        {% endfor %}
      </tr>
    </thead>
    <tbody>
      {% if section.rows %}
        {% for row in section.rows %}
        <tr>
          {% for cell in row %}
          <td>{{ cell }}</td>
          {% endfor %}
        </tr>
        {% endfor %}
      {% else %}
        <tr><td colspan="{{ section.headers|length }}">No records in selected period.</td></tr>
      {% endif %}
    </tbody>
  </table>
  {% endfor %}

  <div class="footer">{{ footer_text }}</div>
</body>
</html>"""
)


def _format_cell_value(key: str, val: Any) -> str:
    if val is None:
        return "-"
    if key.endswith("_paise") and isinstance(val, int):
        return format_inr(val)
    if isinstance(val, bool):
        return "Yes" if val else "No"
    if isinstance(val, float):
        return f"{val:.2f}"
    return str(val)


def _extract_sections(report: ReportResponse) -> tuple[str | None, list[dict[str, Any]]]:
    data = report.data
    summary_text: str | None = None
    sections: list[dict[str, Any]] = []

    if report.report_type == ReportType.UTILISATION:
        summary_text = (
            f"Overall utilisation: {data.get('overall_utilisation_percent', 0)}% "
            f"({data.get('total_booked_hours', 0)}h booked / {data.get('total_available_hours', 0)}h available)"
        )
        venues = data.get("venues", [])
        sections.append(
            {
                "title": "Utilisation by Venue",
                "headers": ["Venue", "Bookings", "Booked Hours", "Available Hours", "Utilisation %"],
                "rows": [
                    [
                        v["venue_name"],
                        v["booking_count"],
                        v["booked_hours"],
                        v["available_hours"],
                        f"{v['utilisation_percent']}%",
                    ]
                    for v in venues
                ],
            }
        )
    elif report.report_type == ReportType.REVENUE:
        summary_text = (
            f"Gross: {format_inr(int(data.get('gross_paise', 0)))} | "
            f"Refunds: {format_inr(int(data.get('refunds_paise', 0)))} | "
            f"Net Revenue: {format_inr(int(data.get('net_paise', 0)))}"
        )
        sections.append(
            {
                "title": "Revenue by Venue",
                "headers": ["Venue", "Bookings", "Gross", "Refunds", "Net"],
                "rows": [
                    [
                        r["venue_name"],
                        r["booking_count"],
                        format_inr(int(r["gross_paise"])),
                        format_inr(int(r["refunds_paise"])),
                        format_inr(int(r["net_paise"])),
                    ]
                    for r in data.get("by_venue", [])
                ],
            }
        )
        sections.append(
            {
                "title": "Revenue by Add-on",
                "headers": ["Add-on", "Quantity", "Total"],
                "rows": [
                    [a["addon_name"], a["qty"], format_inr(int(a["total_paise"]))]
                    for a in data.get("by_addon", [])
                ],
            }
        )
    elif report.report_type == ReportType.PEAK_HOURS:
        summary_text = (
            f"Peak Hour: {data.get('peak_hour_label') or 'N/A'} | "
            f"Peak Day: {data.get('peak_weekday') or 'N/A'}"
        )
        sections.append(
            {
                "title": "Bookings by Hour (IST)",
                "headers": ["Hour", "Bookings", "Booked Hours"],
                "rows": [
                    [h["label"], h["booking_count"], h["booked_hours"]]
                    for h in data.get("by_hour", [])
                ],
            }
        )
    elif report.report_type == ReportType.APPROVAL_TURNAROUND:
        summary_text = (
            f"Decided: {data.get('total_decided', 0)} | "
            f"Median: {data.get('overall_median_hours', 0)}h | "
            f"P90: {data.get('overall_p90_hours', 0)}h"
        )
        sections.append(
            {
                "title": "Turnaround by Role",
                "headers": ["Role", "Decided", "Median (h)", "P90 (h)", "SLA Breaches"],
                "rows": [
                    [
                        r["role"],
                        r["decided_count"],
                        r["median_hours"],
                        r["p90_hours"],
                        r["sla_breach_count"],
                    ]
                    for r in data.get("by_role", [])
                ],
            }
        )
    elif report.report_type == ReportType.INTERNAL_VS_EXTERNAL:
        sections.append(
            {
                "title": "Bookings by Renter Segment",
                "headers": ["Segment", "Bookings", "Hours", "Revenue", "Share %"],
                "rows": [
                    [
                        s["segment"],
                        s["booking_count"],
                        s["booked_hours"],
                        format_inr(int(s["revenue_paise"])),
                        f"{s['share_percent']}%",
                    ]
                    for s in data.get("segments", [])
                ],
            }
        )
    elif report.report_type == ReportType.TOP_RENTERS:
        sections.append(
            {
                "title": "Top Renters",
                "headers": ["Name", "Organisation", "Type", "Bookings", "Cancelled", "Total"],
                "rows": [
                    [
                        r["name"],
                        r.get("organisation") or "-",
                        r.get("renter_type") or "-",
                        r["booking_count"],
                        r["cancelled_count"],
                        format_inr(int(r["total_paise"])),
                    ]
                    for r in data.get("renters", [])
                ],
            }
        )
    elif report.report_type == ReportType.CANCELLATIONS_AND_REFUNDS:
        summary_text = (
            f"Total Bookings: {data.get('total_bookings', 0)} | "
            f"Cancelled: {data.get('cancelled_count', 0)} ({data.get('cancellation_rate_percent', 0)}%) | "
            f"Refunded: {format_inr(int(data.get('total_refunded_paise', 0)))}"
        )
        sections.append(
            {
                "title": "Refunds by Status",
                "headers": ["Status", "Count", "Amount"],
                "rows": [
                    [r["status"], r["count"], format_inr(int(r["amount_paise"]))]
                    for r in data.get("refunds_by_status", [])
                ],
            }
        )
    elif report.report_type == ReportType.DEPOSITS:
        summary_text = (
            f"Held: {format_inr(int(data.get('held_paise', 0)))} | "
            f"Released: {format_inr(int(data.get('released_paise', 0)))} | "
            f"Eligible for Release: {data.get('eligible_for_release_count', 0)}"
        )
        sections.append(
            {
                "title": "Security Deposits",
                "headers": ["Booking Ref", "Venue", "Renter", "Amount", "Status", "Eligible"],
                "rows": [
                    [
                        d["booking_reference"],
                        d["venue_name"],
                        d["renter_name"],
                        format_inr(int(d["amount_paise"])),
                        d["status"],
                        "Yes" if d["is_eligible_for_release"] else "No",
                    ]
                    for d in data.get("items", [])
                ],
            }
        )
    elif report.report_type == ReportType.EXECUTIVE_SUMMARY:
        summary_text = str(data.get("summary_paragraph") or "")
        nums = data.get("numbers", {})
        sections.append(
            {
                "title": "Principal Headline Metrics",
                "headers": ["Metric", "Value"],
                "rows": [
                    ["Total Bookings", nums.get("total_bookings", 0)],
                    ["Confirmed Bookings", nums.get("confirmed_bookings", 0)],
                    ["Net Revenue", format_inr(int(nums.get("net_revenue_paise", 0)))],
                    ["Utilisation", f"{nums.get('utilisation_percent', 0)}%"],
                    ["Pending Principal Approvals", nums.get("pending_principal_approvals", 0)],
                    ["Median Turnaround (Hours)", nums.get("median_turnaround_hours", 0)],
                ],
            }
        )
    else:
        sections.append(
            {
                "title": report.report_type.value.replace("_", " ").title(),
                "headers": ["Field", "Value"],
                "rows": [[k, _format_cell_value(k, v)] for k, v in data.items()],
            }
        )

    return summary_text, sections


def _render_pdf_sync(report: ReportResponse, branding: dict[str, Any]) -> bytes:
    from weasyprint import HTML

    summary_text, sections = _extract_sections(report)
    rendered_html = _PDF_TEMPLATE.render(
        institution_name=branding.get("institution_name", "SJB Institute of Technology"),
        address=branding.get(
            "address",
            "No. 67, BGS Health & Education City, Uttarahalli Road, Kengeri, Bengaluru 560060",
        ),
        footer_text=branding.get(
            "invoice_footer",
            "SJB Venue Hub — Institutional Management Report",
        ),
        report_label=report.report_type.value.replace("_", " ").title(),
        from_label=to_ist(report.filters.from_dt).strftime("%d %b %Y"),
        to_label=to_ist(report.filters.to_dt).strftime("%d %b %Y"),
        generated_label=format_ist_display(report.generated_at),
        summary_text=summary_text,
        sections=sections,
    )
    pdf_bytes: bytes = HTML(string=rendered_html).write_pdf()
    return pdf_bytes


def _col_letter(idx: int) -> str:
    res = ""
    n = idx + 1
    while n > 0:
        n, rem = divmod(n - 1, 26)
        res = chr(65 + rem) + res
    return res


def _build_minimal_ooxml_xlsx(sheets: list[tuple[str, list[list[Any]]]]) -> bytes:
    """Build a valid multi-sheet .xlsx OOXML archive with zero external dependencies."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr(
            "_rels/.rels",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            "</Relationships>",
        )

        sheet_overrides = "".join(
            f'<Override PartName="/xl/worksheets/sheet{i}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            for i in range(1, len(sheets) + 1)
        )
        zf.writestr(
            "[Content_Types].xml",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            f"{sheet_overrides}</Types>",
        )

        zf.writestr(
            "xl/styles.xml",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
            '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
            '<fills count="1"><fill><patternFill patternType="none"/></fill></fills>'
            '<borders count="1"><border/></borders>'
            '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
            '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
            '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
            "</styleSheet>",
        )

        wb_sheets = []
        wb_rels = []
        for idx, (raw_name, rows) in enumerate(sheets, start=1):
            clean_name = xml_escape(raw_name[:31].replace("/", "-").replace("\\", "-"))
            wb_sheets.append(f'<sheet name="{clean_name}" sheetId="{idx}" r:id="rId{idx}"/>')
            wb_rels.append(
                f'<Relationship Id="rId{idx}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet{idx}.xml"/>'
            )

            row_xml: list[str] = []
            for r_idx, row in enumerate(rows, start=1):
                cells_xml: list[str] = []
                style_attr = ' s="1"' if r_idx == 1 else ""
                for c_idx, val in enumerate(row):
                    ref = f"{_col_letter(c_idx)}{r_idx}"
                    if isinstance(val, (int, float)) and not isinstance(val, bool):
                        cells_xml.append(f'<c r="{ref}"{style_attr}><v>{val}</v></c>')
                    else:
                        txt = xml_escape(str(val if val is not None else ""))
                        cells_xml.append(
                            f'<c r="{ref}" t="inlineStr"{style_attr}><is><t>{txt}</t></is></c>'
                        )
                row_xml.append(f'<row r="{r_idx}">{"".join(cells_xml)}</row>')

            zf.writestr(
                f"xl/worksheets/sheet{idx}.xml",
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
                f'<sheetData>{"".join(row_xml)}</sheetData></worksheet>',
            )

        wb_rels.append(
            f'<Relationship Id="rId{len(sheets) + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        )
        zf.writestr(
            "xl/_rels/workbook.xml.rels",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            f'{"".join(wb_rels)}</Relationships>',
        )
        zf.writestr(
            "xl/workbook.xml",
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            f'<sheets>{"".join(wb_sheets)}</sheets></workbook>',
        )

    return buf.getvalue()


def _render_xlsx_sync(report: ReportResponse) -> bytes:
    summary_text, sections = _extract_sections(report)
    sheets: list[tuple[str, list[list[Any]]]] = []

    if summary_text:
        sheets.append(
            (
                "Summary",
                [
                    ["Report", report.report_type.value],
                    ["From", to_ist(report.filters.from_dt).isoformat()],
                    ["To", to_ist(report.filters.to_dt).isoformat()],
                    ["Summary", summary_text],
                ],
            )
        )
    for sec in sections:
        rows: list[list[Any]] = [list(sec["headers"]), *[list(r) for r in sec["rows"]]]
        sheets.append((str(sec["title"]), rows))
    if not sheets:
        sheets.append(("Report", [["Status", "No data"]]))

    try:
        import openpyxl  # type: ignore[import-untyped]

        wb = openpyxl.Workbook()
        first = True
        for title, rows in sheets:
            ws = wb.active if first else wb.create_sheet()
            first = False
            assert ws is not None
            ws.title = title[:31]
            for row in rows:
                ws.append(row)
        out = io.BytesIO()
        wb.save(out)
        return out.getvalue()
    except ImportError:
        return _build_minimal_ooxml_xlsx(sheets)


async def render_report_pdf(report: ReportResponse, branding: dict[str, Any]) -> bytes:
    return await asyncio.to_thread(_render_pdf_sync, report, branding)


async def render_report_xlsx(report: ReportResponse) -> bytes:
    return await asyncio.to_thread(_render_xlsx_sync, report)


_ = html.escape

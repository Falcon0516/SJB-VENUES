"""Deterministic Jinja2 + WeasyPrint PDF renderer, QR generator, and Page-1 PNG preview."""

import base64
import contextlib
import copy
import io
import re
import zlib
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import qrcode
import weasyprint
from jinja2 import Environment, FileSystemLoader, select_autoescape
from PIL import Image, ImageDraw, ImageFont
from qrcode.image.pil import PilImage

from app.core.money import format_inr
from app.modules.invoices.template_schema import InvoiceTemplateDefinition

TEMPLATES_DIR = Path(__file__).resolve().parents[2] / "templates"
DEJAVU_SANS = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
DEJAVU_SANS_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
DEJAVU_SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf"
DEJAVU_SERIF_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"


@dataclass(slots=True)
class RenderedInvoice:
    pdf_bytes: bytes
    page_count: int
    png_page1_bytes: bytes | None
    html: str


def _jinja_env() -> Environment:
    env = Environment(
        loader=FileSystemLoader(str(TEMPLATES_DIR)),
        autoescape=select_autoescape(enabled_extensions=("html", "j2", "xml"), default=True),
    )
    env.filters["inr"] = lambda paise: format_inr(int(paise or 0))
    return env


def generate_qr_data_uri(payload: str) -> str:
    """Generate a high-contrast navy-on-white QR PNG encoded as a data URI."""
    qr = qrcode.QRCode(version=None, box_size=5, border=2)
    qr.add_data(payload)
    qr.make(fit=True)
    img = qr.make_image(
        image_factory=PilImage,
        fill_color="#0F2238",
        back_color="#FFFFFF",
    )
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    encoded = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:image/png;base64,{encoded}"


def _safe_url_fetcher(url: str, timeout: int = 5, ssl_context: Any = None) -> dict[str, Any]:
    """Restrict WeasyPrint asset fetching strictly to inline data: URIs (SSRF-safe)."""
    _ = (timeout, ssl_context)
    if url.startswith("data:"):
        return dict(weasyprint.default_url_fetcher(url))
    raise ValueError(f"Blocked external resource fetch in invoice PDF: {url}")


def _decode_data_uri_image(uri: str) -> Image.Image | None:
    if not uri.startswith("data:image/"):
        return None
    _, _, b64 = uri.partition(",")
    if not b64:
        return None
    try:
        raw = base64.b64decode(b64)
        return Image.open(io.BytesIO(raw)).convert("RGBA")
    except Exception:
        return None


def _load_pil_font(size_px: int, *, serif: bool = False, bold: bool = False) -> Any:
    if serif:
        path = DEJAVU_SERIF_BOLD if bold else DEJAVU_SERIF
    else:
        path = DEJAVU_SANS_BOLD if bold else DEJAVU_SANS
    try:
        return ImageFont.truetype(path, max(8, size_px))
    except OSError:
        return ImageFont.load_default()


def _color_tuple(rgba: Any) -> tuple[int, int, int, int] | None:
    if rgba is None:
        return None
    try:
        r = int(round(float(rgba[0]) * 255))
        g = int(round(float(rgba[1]) * 255))
        b = int(round(float(rgba[2]) * 255))
        a = int(round(float(rgba[3]) * 255))
        return (r, g, b, a)
    except Exception:
        return None


def _render_page1_png(page: Any, data: dict[str, Any], scale: float = 1.35) -> bytes:
    """Rasterize WeasyPrint laid-out Page 1 box tree into PNG bytes via Pillow."""
    width = max(1, int(round(float(page.width) * scale)))
    height = max(1, int(round(float(page.height) * scale)))
    canvas = Image.new("RGBA", (width, height), (255, 255, 255, 255))
    draw = ImageDraw.Draw(canvas)

    qr_img = _decode_data_uri_image(str(data.get("qr_data_uri") or ""))
    logo_img = _decode_data_uri_image(
        str((data.get("institution") or {}).get("logo_data_uri") or "")
    )

    def _walk(box: Any) -> None:
        style = getattr(box, "style", None)
        x0 = float(getattr(box, "position_x", 0.0)) * scale
        y0 = float(getattr(box, "position_y", 0.0)) * scale
        bw = float(getattr(box, "width", 0.0)) * scale
        bh = float(getattr(box, "height", 0.0)) * scale

        if style is not None and bw > 0 and bh > 0:
            bg = _color_tuple(style.get("background_color"))
            if bg and bg[3] > 0:
                draw.rectangle([x0, y0, x0 + bw, y0 + bh], fill=bg)

            for side, coords in (
                ("top", (x0, y0, x0 + bw, y0)),
                ("bottom", (x0, y0 + bh, x0 + bw, y0 + bh)),
                ("left", (x0, y0, x0, y0 + bh)),
                ("right", (x0 + bw, y0, x0 + bw, y0 + bh)),
            ):
                b_width = float(style.get(f"border_{side}_width", 0) or 0)
                if b_width > 0:
                    bc = _color_tuple(style.get(f"border_{side}_color")) or (200, 200, 200, 255)
                    if bc[3] > 0:
                        draw.line(coords, fill=bc, width=max(1, int(round(b_width * scale))))

        cls_name = type(box).__name__
        if cls_name == "ReplacedBox" and bw > 4 and bh > 4:
            # Paste QR or logo if present
            candidate = qr_img if abs(bw - bh) < 12 and qr_img is not None else logo_img
            if candidate is not None:
                resized = candidate.resize((max(1, int(bw)), max(1, int(bh))))
                canvas.alpha_composite(resized, (int(x0), int(y0)))

        text = getattr(box, "text", None)
        if text and style is not None:
            font_size = int(round(float(style.get("font_size", 12)) * scale * 0.85))
            font_family = str(style.get("font_family", ""))
            font_weight = style.get("font_weight", 400)
            is_bold = (
                font_weight in ("bold", "bolder")
                or (isinstance(font_weight, (int, float)) and font_weight >= 600)
            )
            is_serif = "Fraunces" in font_family or "Serif" in font_family
            font = _load_pil_font(font_size, serif=is_serif, bold=is_bold)
            fg = _color_tuple(style.get("color")) or (20, 32, 46, 255)
            draw.text((x0, y0), str(text), fill=fg, font=font)

        for child in getattr(box, "children", ()):
            _walk(child)

    _walk(page._page_box)
    out = io.BytesIO()
    canvas.convert("RGB").save(out, format="PNG", optimize=True)
    return out.getvalue()


def render_invoice_html(
    template_def: InvoiceTemplateDefinition,
    data: dict[str, Any],
) -> str:
    """Render an invoice/credit-note HTML document from template JSON and data snapshot."""
    ctx_data = copy.deepcopy(data)
    verify_url = str(ctx_data.get("verification_url") or "")
    if verify_url and not ctx_data.get("qr_data_uri"):
        ctx_data["qr_data_uri"] = generate_qr_data_uri(verify_url)

    ordered_sections = sorted(template_def.sections, key=lambda s: s.order)
    env = _jinja_env()
    template = env.get_template("invoices/invoice.html.j2")
    return template.render(
        tpl=template_def,
        ordered_sections=ordered_sections,
        data=ctx_data,
    )


def render_invoice_pdf(
    template_def: InvoiceTemplateDefinition,
    data: dict[str, Any],
    *,
    include_page1_png: bool = False,
) -> RenderedInvoice:
    """Render deterministic PDF bytes (and optional Page 1 PNG) with WeasyPrint."""
    ctx_data = copy.deepcopy(data)
    verify_url = str(ctx_data.get("verification_url") or "")
    if verify_url and not ctx_data.get("qr_data_uri"):
        ctx_data["qr_data_uri"] = generate_qr_data_uri(verify_url)

    html = render_invoice_html(template_def, ctx_data)
    doc = weasyprint.HTML(string=html, url_fetcher=_safe_url_fetcher).render()
    pdf_bytes = doc.write_pdf()
    page_count = len(doc.pages)

    png_bytes: bytes | None = None
    if include_page1_png and doc.pages:
        png_bytes = _render_page1_png(doc.pages[0], ctx_data)

    return RenderedInvoice(
        pdf_bytes=pdf_bytes,
        page_count=page_count,
        png_page1_bytes=png_bytes,
        html=html,
    )


def extract_pdf_text(pdf_bytes: bytes) -> str:
    """Extract Unicode text from WeasyPrint PDF bytes using embedded ToUnicode CMaps."""
    streams = re.findall(rb"stream\n(.*?)\nendstream", pdf_bytes, re.S)
    decompressed: list[str] = []
    for raw_stream in streams:
        try:
            text = zlib.decompress(raw_stream).decode("latin1", errors="ignore")
            decompressed.append(text)
        except Exception:
            continue

    cmap: dict[str, str] = {}
    for s in decompressed:
        for block in re.findall(r"beginbfchar(.*?)endbfchar", s, re.S):
            for m in re.finditer(r"<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>", block):
                src_hex, dst_hex = m.group(1).upper(), m.group(2)
                with contextlib.suppress(Exception):
                    cmap[src_hex] = bytes.fromhex(dst_hex).decode("utf-16-be", errors="ignore")
        for block in re.findall(r"beginbfrange(.*?)endbfrange", s, re.S):
            for m in re.finditer(
                r"<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>", block
            ):
                start = int(m.group(1), 16)
                end = int(m.group(2), 16)
                target = int(m.group(3), 16)
                width = len(m.group(1))
                for offset in range(max(0, end - start + 1)):
                    codepoint = target + offset
                    if 0 <= codepoint <= 0x10FFFF:
                        cmap[f"{start + offset:0{width}X}"] = chr(codepoint)

    chunks: list[str] = []
    for s in decompressed:
        if "BT" in s and ("TJ" in s or "Tj" in s):
            for hex_run in re.findall(r"<([0-9A-Fa-f]+)>", s):
                upper = hex_run.upper()
                if upper in cmap:
                    chunks.append(cmap[upper])
                else:
                    # 4-hex CID glyphs concatenated inside [<0036002d...>]
                    for idx in range(0, len(upper), 4):
                        cid = upper[idx : idx + 4]
                        if cid in cmap:
                            chunks.append(cmap[cid])
            chunks.append("\n")

    return "".join(chunks)

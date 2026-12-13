"""Pillow-based image validation, EXIF stripping, WebP/AVIF variant creation, blurhash, and dominant color."""

import hashlib
import io
from dataclasses import dataclass
from typing import Any

import blurhash
from fastapi import status
from PIL import Image, ImageOps, UnidentifiedImageError, features

from app.adapters.storage import StorageAdapter
from app.core.enums import ErrorCode
from app.core.errors import AppError

MAX_IMAGE_BYTES = 15 * 1024 * 1024
MAX_IMAGE_PIXELS = 40_000_000
MIN_PHOTO_LONG_SIDE = 1200

ALLOWED_IMAGE_MIMES = frozenset({"image/jpeg", "image/png", "image/webp", "image/avif"})
ALLOWED_VIDEO_MIMES = frozenset({"video/mp4", "video/webm"})

VARIANT_LONG_SIDES: dict[str, int] = {
    "thumb": 320,
    "card": 640,
    "hero": 1280,
    "full": 2400,
}

_FORMAT_TO_MIME = {
    "JPEG": "image/jpeg",
    "PNG": "image/png",
    "WEBP": "image/webp",
    "AVIF": "image/avif",
}


@dataclass(frozen=True, slots=True)
class ValidatedImageInfo:
    width: int
    height: int
    format_name: str
    mime: str
    size_bytes: int


@dataclass(frozen=True, slots=True)
class ProcessedMediaResult:
    width: int
    height: int
    size_bytes: int
    mime: str
    blurhash_str: str
    dominant_color: str
    url_variants: dict[str, Any]


def _extract_dominant_color(img: Image.Image) -> str:
    rgb = img.convert("RGB").resize((16, 16), Image.Resampling.BILINEAR)
    quantized = rgb.quantize(colors=4, method=Image.Quantize.MEDIANCUT)
    palette = quantized.getpalette() or []
    counts = quantized.getcolors() or []
    if not counts or not palette:
        px = rgb.getpixel((0, 0))
        if isinstance(px, tuple) and len(px) >= 3:
            return f"#{px[0]:02X}{px[1]:02X}{px[2]:02X}"
        return "#14233C"
    best_count, best_idx = max(counts, key=lambda item: item[0])
    _ = best_count
    if isinstance(best_idx, int):
        idx = best_idx * 3
        if idx + 2 < len(palette):
            r, g, b = palette[idx], palette[idx + 1], palette[idx + 2]
            return f"#{r:02X}{g:02X}{b:02X}"
    return "#14233C"


def _strip_exif_and_normalize(
    raw_bytes: bytes, *, min_long_side: int, max_bytes: int = MAX_IMAGE_BYTES
) -> tuple[Image.Image, ValidatedImageInfo]:
    if len(raw_bytes) == 0:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded file is empty.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if len(raw_bytes) > max_bytes:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"Image exceeds maximum allowed size of {max_bytes // (1024 * 1024)} MB.",
            details={"size_bytes": len(raw_bytes), "max_bytes": max_bytes},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    prev_max_pixels = Image.MAX_IMAGE_PIXELS
    Image.MAX_IMAGE_PIXELS = MAX_IMAGE_PIXELS
    try:
        with Image.open(io.BytesIO(raw_bytes)) as opened:
            fmt = (opened.format or "").upper()
            if fmt not in _FORMAT_TO_MIME:
                raise AppError(
                    ErrorCode.UPLOAD_INVALID,
                    "Unsupported image format. Allowed: JPEG, PNG, WebP, AVIF.",
                    details={"detected_format": fmt},
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                )
            w, h = opened.size
            if w * h > MAX_IMAGE_PIXELS:
                raise AppError(
                    ErrorCode.UPLOAD_INVALID,
                    "Image pixel dimensions exceed safe limit.",
                    details={"width": w, "height": h, "max_pixels": MAX_IMAGE_PIXELS},
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                )
            opened.load()
            transposed = ImageOps.exif_transpose(opened)
            w_t, h_t = transposed.size
            if max(w_t, h_t) < min_long_side:
                raise AppError(
                    ErrorCode.UPLOAD_INVALID,
                    f"Image too small (minimum {min_long_side}px long edge). Please upload a higher-resolution photo.",
                    details={"width": w_t, "height": h_t, "min_long_side": min_long_side},
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                )
            has_alpha = transposed.mode in {"RGBA", "LA", "PA"} or (
                transposed.mode == "P" and "transparency" in transposed.info
            )
            target_mode = "RGBA" if has_alpha else "RGB"
            converted = transposed.convert(target_mode)
            # Rebuild clean Image from raw pixel bytes to guarantee zero EXIF/metadata remnants
            clean_img = Image.frombytes(target_mode, converted.size, converted.tobytes())
            return clean_img, ValidatedImageInfo(
                width=w_t,
                height=h_t,
                format_name=fmt,
                mime=_FORMAT_TO_MIME[fmt],
                size_bytes=len(raw_bytes),
            )
    except Image.DecompressionBombError as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Image rejected by decompression-bomb guard.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc
    except UnidentifiedImageError as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded file is not a valid image.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc
    finally:
        Image.MAX_IMAGE_PIXELS = prev_max_pixels


def validate_image_bytes(
    raw_bytes: bytes,
    *,
    min_long_side: int = MIN_PHOTO_LONG_SIDE,
    max_bytes: int = MAX_IMAGE_BYTES,
) -> ValidatedImageInfo:
    """Validate image bytes (MIME, size <= max_bytes, decompression bomb, min dimensions)."""
    _img, info = _strip_exif_and_normalize(
        raw_bytes, min_long_side=min_long_side, max_bytes=max_bytes
    )
    return info


def _resize_to_long_side(img: Image.Image, target_long_side: int) -> Image.Image:
    w, h = img.size
    cur_long = max(w, h)
    if cur_long <= target_long_side:
        return img.copy()
    scale = target_long_side / cur_long
    new_w = max(1, round(w * scale))
    new_h = max(1, round(h * scale))
    return img.resize((new_w, new_h), Image.Resampling.LANCZOS)


def _encode_image(img: Image.Image, fmt: str) -> bytes:
    buf = io.BytesIO()
    if fmt == "WEBP":
        img.save(buf, format="WEBP", quality=84, method=4)
    elif fmt == "AVIF":
        img.save(buf, format="AVIF", quality=62)
    else:
        img.save(buf, format=fmt)
    return buf.getvalue()


async def process_image_to_storage(
    raw_bytes: bytes,
    *,
    prefix_key: str,
    storage: StorageAdapter,
    bucket: str,
    min_long_side: int = MIN_PHOTO_LONG_SIDE,
    max_bytes: int = MAX_IMAGE_BYTES,
    include_avif: bool = True,
    alt_text: str | None = None,
) -> ProcessedMediaResult:
    """Validate image, strip EXIF, generate WebP (+AVIF) variants, blurhash, and upload to storage."""
    clean_img, info = _strip_exif_and_normalize(
        raw_bytes, min_long_side=min_long_side, max_bytes=max_bytes
    )
    content_hash = hashlib.sha256(raw_bytes).hexdigest()[:16]

    bh_img = clean_img.convert("RGB")
    bh_img.thumbnail((64, 64), Image.Resampling.BILINEAR)
    bh_str = str(blurhash.encode(bh_img, 4, 3))
    dominant = _extract_dominant_color(clean_img)

    avif_supported = bool(include_avif and features.check("avif"))
    variants_urls: dict[str, Any] = {
        "status": "ready",
        "dominant_color": dominant,
        "content_hash": content_hash,
    }
    if alt_text is not None:
        variants_urls["alt_text"] = alt_text

    avif_urls: dict[str, str] = {}
    clean_prefix = prefix_key.strip("/")

    for variant_name, target_px in VARIANT_LONG_SIDES.items():
        resized = _resize_to_long_side(clean_img, target_px)
        webp_bytes = _encode_image(resized, "WEBP")
        webp_key = f"{clean_prefix}/{variant_name}_{content_hash}.webp"
        variants_urls[variant_name] = await storage.put_bytes(
            bucket=bucket,
            key=webp_key,
            data=webp_bytes,
            content_type="image/webp",
        )
        if avif_supported and variant_name in {"card", "hero"}:
            try:
                avif_bytes = _encode_image(resized, "AVIF")
                avif_key = f"{clean_prefix}/{variant_name}_{content_hash}.avif"
                avif_urls[variant_name] = await storage.put_bytes(
                    bucket=bucket,
                    key=avif_key,
                    data=avif_bytes,
                    content_type="image/avif",
                )
            except Exception:
                pass

    if avif_urls:
        variants_urls["avif"] = avif_urls

    return ProcessedMediaResult(
        width=info.width,
        height=info.height,
        size_bytes=info.size_bytes,
        mime="image/webp",
        blurhash_str=bh_str,
        dominant_color=dominant,
        url_variants=variants_urls,
    )

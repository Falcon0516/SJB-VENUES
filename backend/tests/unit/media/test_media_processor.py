"""Unit tests for media validation, EXIF stripping, WebP variants, blurhash, and bomb guards."""

import io

import pytest
from PIL import Image

from app.core.enums import ErrorCode
from app.core.errors import AppError
from app.modules.media.processor import (
    MAX_IMAGE_BYTES,
    process_image_to_storage,
    validate_image_bytes,
)
from tests.conftest import InMemoryStorageAdapter


def _make_jpeg_with_exif(width: int, height: int) -> bytes:
    img = Image.new("RGB", (width, height), (20, 35, 60))
    exif = Image.Exif()
    exif[0x010E] = "Sensitive Camera GPS EXIF Payload"
    exif[0x010F] = "TestMaker"
    buf = io.BytesIO()
    img.save(buf, format="JPEG", exif=exif.tobytes(), quality=85)
    return buf.getvalue()


async def test_media_pipeline_strips_exif_builds_4_variants_and_blurhash() -> None:
    raw_bytes = _make_jpeg_with_exif(1600, 1200)
    assert b"Sensitive Camera GPS" in raw_bytes

    storage = InMemoryStorageAdapter()
    result = await process_image_to_storage(
        raw_bytes,
        prefix_key="media/venues/test-v/test-m",
        storage=storage,
        bucket="public-media",
        min_long_side=1200,
        alt_text="Auditorium view",
    )
    assert result.width == 1600
    assert result.height == 1200
    assert result.mime == "image/webp"
    assert len(result.blurhash_str) >= 6
    assert result.dominant_color.startswith("#")
    assert len(result.dominant_color) == 7

    uv = result.url_variants
    assert uv["status"] == "ready"
    assert uv["alt_text"] == "Auditorium view"
    for variant in ("thumb", "card", "hero", "full"):
        assert variant in uv

    # Inspect stored variant bytes in fake storage to ensure EXIF stripped and expected dimensions
    expected_max_sides = {"thumb": 320, "card": 640, "hero": 1280, "full": 1600}
    for (bucket, key), (variant_bytes, content_type) in storage.objects.items():
        assert bucket == "public-media"
        if key.endswith(".webp"):
            assert content_type == "image/webp"
            assert b"Sensitive Camera GPS" not in variant_bytes
            with Image.open(io.BytesIO(variant_bytes)) as var_im:
                assert not var_im.getexif()
                for vname, max_px in expected_max_sides.items():
                    if f"/{vname}_" in key:
                        assert max(var_im.size) == max_px


def test_media_validation_rejects_small_corrupt_oversized_and_decompression_bomb() -> None:
    # Too small (< 1200 px long side)
    small_bytes = _make_jpeg_with_exif(800, 600)
    with pytest.raises(AppError) as small_exc:
        validate_image_bytes(small_bytes, min_long_side=1200)
    assert small_exc.value.code == ErrorCode.UPLOAD_INVALID

    # Corrupt / spoofed bytes
    with pytest.raises(AppError) as corrupt_exc:
        validate_image_bytes(b"not an image at all", min_long_side=320)
    assert corrupt_exc.value.code == ErrorCode.UPLOAD_INVALID

    # Oversized > 15 MB
    oversized = b"0" * (MAX_IMAGE_BYTES + 10)
    with pytest.raises(AppError) as big_exc:
        validate_image_bytes(oversized, min_long_side=320)
    assert big_exc.value.code == ErrorCode.UPLOAD_INVALID

    # Decompression bomb (> 40M pixels in PNG header)
    bomb_img = Image.new("1", (7000, 7000), 0)  # 49M pixels, tiny 1-bit PNG!
    buf = io.BytesIO()
    bomb_img.save(buf, format="PNG")
    with pytest.raises(AppError) as bomb_exc:
        validate_image_bytes(buf.getvalue(), min_long_side=100)
    assert bomb_exc.value.code == ErrorCode.UPLOAD_INVALID

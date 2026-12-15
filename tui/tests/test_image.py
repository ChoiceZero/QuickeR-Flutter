"""Ported from test/qr_image_test.dart, using the Flutter app's own fixtures."""

import io
import re
from pathlib import Path

import pytest
from PIL import Image

from quicker_tui.content import build_vcard, is_vcard, parse_vcard
from quicker_tui.qrimage import (
    BOX_SIZE,
    StlBuilder,
    decode_qr_bytes,
    decode_qr_image,
    half_block_rows,
    qr_colors_of,
    qr_contrast_warning,
    qr_matrix,
    read_embedded_content,
    readable_colors,
    render_qr,
)

FIXTURES = Path(__file__).resolve().parents[2] / "test" / "fixtures"


def pixels(png: bytes) -> str:
    """Decodes the pixels only, never the embedded chunk."""
    return decode_qr_image(Image.open(io.BytesIO(png)))


def test_rendered_qr_scans_and_carries_content():
    png = render_qr("https://example.com/hello").png
    assert pixels(png) == "https://example.com/hello"
    assert read_embedded_content(png) == "https://example.com/hello"
    assert Image.open(io.BytesIO(png)).width % BOX_SIZE == 0


def test_unicode_content_survives():
    text = "Kaixo! ¿Qué tal? 日本語 😀"
    assert pixels(render_qr(text).png) == text
    assert read_embedded_content(render_qr(text).png) == text


def test_qr_with_logo_still_scans():
    logo = Image.new("RGB", (64, 64), (230, 30, 80))
    buf = io.BytesIO()
    logo.save(buf, "PNG")
    png = render_qr("https://example.com/with-logo", logo=buf.getvalue()).png
    assert pixels(png) == "https://example.com/with-logo"


def test_inverted_colors_are_read():
    m = qr_matrix("light on dark")
    n = len(m)
    img = Image.new("RGB", (n * 8, n * 8), (0, 0, 0))
    px = img.load()
    for y in range(n * 8):
        for x in range(n * 8):
            if m[y // 8][x // 8]:
                px[x, y] = (255, 255, 255)
    assert decode_qr_image(img) == "light on dark"


def test_unreadable_colors_are_swapped_or_reset():
    assert readable_colors("x", 0xFFFFFF, 0x000000) == (0x000000, 0xFFFFFF)
    assert readable_colors("x", 0x777777, 0x777777) == (0x000000, 0xFFFFFF)
    assert readable_colors("x", 0x1E3A8A, 0xFDE68A) == (0x1E3A8A, 0xFDE68A)


def test_contrast_warnings():
    assert qr_contrast_warning(0x000000, 0xFFFFFF) is None
    assert qr_contrast_warning(0x777777, 0x888888) == 1


def test_colors_read_back_from_image():
    png = render_qr("colors", fill=0x1E3A8A, back=0xFDE68A).png
    assert qr_colors_of(Image.open(io.BytesIO(png))) == ("#1e3a8a", "#fde68a")


@pytest.mark.skipif(not FIXTURES.is_dir(), reason="fixtures live in the Flutter tree")
def test_codes_made_by_python_version_and_other_apps():
    def read(name):
        return decode_qr_bytes((FIXTURES / name).read_bytes(), name)

    assert read("python_wifi.png") == "WIFI:T:WPA;S:Guest Net;P:hunter22;;"
    assert read("colored.jpg") == "https://example.com/jpg"
    assert read("plain.webp") == "webp content"
    assert read("python_made.png")


def test_contact_round_trip_through_qr():
    card = build_vcard(first="Ana", last="Pérez; Ruiz", phone="+34 600")
    decoded = pixels(render_qr(card).png)
    assert is_vcard(decoded)
    assert parse_vcard(decoded)["name"] == "Ana Pérez; Ruiz"


def test_half_block_rows_pair_rows():
    m = [[True, False], [False, True], [True, True]]
    assert half_block_rows(m) == [[(True, False), (False, True)], [(True, False), (True, False)]]


def _model_png(tmp_path, m):
    img = Image.new("RGB", (len(m), len(m)))
    px = img.load()
    for y, row in enumerate(m):
        for x, dark in enumerate(row):
            v = 0 if dark else 255
            px[x, y] = (v, v, v)
    p = tmp_path / "model.png"
    img.save(p)
    return str(p)


def test_stl_builds_closed_model(tmp_path):
    m = qr_matrix("3D", quiet_zone=1)
    dark = sum(v for r in m for v in r)
    out = StlBuilder(base_height=2, pillar_height=1, pixel_size=0.5).generate(
        _model_png(tmp_path, m), str(tmp_path / "model.stl")
    )
    text = Path(out).read_text()
    assert text.startswith("solid qr_code\n") and text.endswith("endsolid qr_code\n")
    assert text.count("facet normal") == 2 * (6 + 5 * dark)
    heights = {float(x) for x in re.findall(r"vertex \S+ \S+ (\S+)", text)}
    assert heights == {0.0, 2.0, 3.0}


def test_stl_inverted_raises_light_modules(tmp_path):
    m = qr_matrix("3D", quiet_zone=1)
    light = sum(not v for r in m for v in r)
    out = StlBuilder(invert=True).generate(_model_png(tmp_path, m), str(tmp_path / "inv.stl"))
    assert Path(out).read_text().count("facet normal") == 2 * (6 + 5 * light)


def test_missing_qr_cannot_be_exported(tmp_path):
    with pytest.raises(FileNotFoundError):
        StlBuilder().generate(str(tmp_path / "nope.png"), str(tmp_path / "x.stl"))
    assert not (tmp_path / "x.stl").exists()

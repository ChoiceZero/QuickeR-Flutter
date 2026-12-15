"""QR images: rendering, reading back, colors, terminal grids and STL export.

Mirrors lib/src/qr_image.dart: the same 10 px modules, 4-module border and the
same "QuickeR" PNG text chunk, so codes made here open in the Flutter app
without decoding and the other way around.
"""

from __future__ import annotations

import base64
import io
import math
import struct
from dataclasses import dataclass
from pathlib import Path

import segno
from PIL import Image, PngImagePlugin

ERROR_CORRECTION_LEVELS = {"L (7%)": "l", "M (15%)": "m", "Q (25%)": "q", "H (30%)": "h"}
TEXT_KEY = "QuickeR"
BOX_SIZE = 10
BORDER = 4

# ---------------------------------------------------------------------------
# Colors
# ---------------------------------------------------------------------------


def hex_of(rgb: int) -> str:
    return f"#{rgb & 0xFFFFFF:06x}"


def parse_color(s: str | None) -> int | None:
    """'#rgb', '#rrggbb', '#aarrggbb', black or white into 0xRRGGBB."""
    if s is None:
        return None
    v = s.strip().lower()
    names = {"black": 0x000000, "white": 0xFFFFFF}
    if v in names:
        return names[v]
    if not v.startswith("#"):
        return None
    h = v[1:]
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    if len(h) == 8:
        h = h[2:]
    if len(h) != 6:
        return None
    try:
        return int(h, 16)
    except ValueError:
        return None


def _rgb(c: int) -> tuple[int, int, int]:
    return (c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF


def relative_luminance(c: int) -> float:
    def lin(x: int) -> float:
        v = x / 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4

    r, g, b = _rgb(c)
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def contrast_ratio(a: int, b: int) -> float:
    l1, l2 = relative_luminance(a), relative_luminance(b)
    return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)


def qr_contrast_warning(fill: int, back: int) -> int | None:
    ratio = contrast_ratio(fill, back)
    if ratio < 2.0:
        return 1
    if ratio < 2.5:
        return 2
    return None


def readable_colors(data: str, fill: int, back: int) -> tuple[int, int]:
    def readable(f: int, b: int) -> bool:
        return relative_luminance(f) < relative_luminance(b) and contrast_ratio(f, b) > 1.15

    if readable(fill, back) or not data:
        return fill, back
    if readable(back, fill):
        return back, fill
    return 0x000000, 0xFFFFFF


# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------


def qr_matrix(data: str, level: str = "m", quiet_zone: int = BORDER) -> list[list[bool]]:
    code = segno.make_qr(data, error=level, boost_error=False)
    inner = [[bool(v) for v in row] for row in code.matrix]
    n = len(inner)
    size = n + 2 * quiet_zone
    out = [[False] * size for _ in range(size)]
    for y in range(n):
        for x in range(n):
            out[y + quiet_zone][x + quiet_zone] = inner[y][x]
    return out


@dataclass
class RenderResult:
    png: bytes
    fill: int
    back: int
    matrix: list[list[bool]]


def render_qr(
    data: str,
    level: str = "m",
    fill: int = 0x000000,
    back: int = 0xFFFFFF,
    logo: bytes | None = None,
) -> RenderResult:
    """Draws the code like the Flutter app and returns PNG bytes."""
    if logo is not None:
        level = "h"
    fill, back = readable_colors(data, fill, back)
    matrix = qr_matrix(data, level)
    n = len(matrix)
    small = Image.new("RGB", (n, n), _rgb(back))
    px = small.load()
    fc = _rgb(fill)
    for y, row in enumerate(matrix):
        for x, dark in enumerate(row):
            if dark:
                px[x, y] = fc
    image = small.resize((n * BOX_SIZE, n * BOX_SIZE), Image.NEAREST)
    if logo is not None:
        _add_logo(image, logo, n, 0.22)
    info = PngImagePlugin.PngInfo()
    info.add_text(TEXT_KEY, base64.b64encode(data.encode("utf-8")).decode("ascii"))
    buf = io.BytesIO()
    image.save(buf, "PNG", pnginfo=info)
    return RenderResult(buf.getvalue(), fill, back, matrix)


def _add_logo(qr: Image.Image, logo_bytes: bytes, modules: int, ratio: float) -> None:
    logo_modules = math.floor(modules * ratio)
    if logo_modules % 2 == 0:
        logo_modules -= 1
    logo_modules = max(logo_modules, 1)
    px = logo_modules * BOX_SIZE
    try:
        logo = Image.open(io.BytesIO(logo_bytes)).convert("RGBA").resize((px, px), Image.BILINEAR)
    except Exception:
        return
    x, y = (qr.width - px) // 2, (qr.height - px) // 2
    qr.paste((255, 255, 255), (x, y, x + px, y + px))
    qr.paste(logo, (x, y), logo)


# ---------------------------------------------------------------------------
# Reading back
# ---------------------------------------------------------------------------


def read_embedded_content(data: bytes) -> str | None:
    """The content QuickeR stored in a PNG it made, without decoding pixels."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    pos = 8
    while pos + 8 <= len(data):
        (length,) = struct.unpack(">I", data[pos : pos + 4])
        ctype = data[pos + 4 : pos + 8]
        start = pos + 8
        if start + length > len(data):
            return None
        if ctype == b"tEXt":
            chunk = data[start : start + length]
            key, sep, value = chunk.partition(b"\0")
            if sep and key.decode("latin-1") == TEXT_KEY:
                try:
                    return base64.b64decode(value).decode("utf-8")
                except Exception:
                    return None
        if ctype in (b"IDAT", b"IEND"):
            return None
        pos = start + length + 4
    return None


def _opaque(image: Image.Image) -> Image.Image:
    if image.mode in ("RGBA", "LA") or (image.mode == "P" and "transparency" in image.info):
        rgba = image.convert("RGBA")
        out = Image.new("RGB", rgba.size, (255, 255, 255))
        out.paste(rgba, mask=rgba.split()[3])
        return out
    return image.convert("RGB")


def _open_image(data: bytes, path: str | None = None) -> Image.Image | None:
    if path and Path(path).suffix.lower() == ".svg" or data.lstrip()[:5] in (b"<?xml", b"<svg "):
        try:
            import cairosvg  # optional

            data = cairosvg.svg2png(bytestring=data)
        except Exception:
            return None
    try:
        image = Image.open(io.BytesIO(data))
        image.load()
        return image
    except Exception:
        return None


def decode_qr_image(image: Image.Image) -> str:
    import zxingcpp

    src = _opaque(image)
    if max(src.size) > 1600:
        src.thumbnail((1600, 1600))
    gray = src.convert("L")
    for candidate in (gray, Image.eval(gray, lambda v: 255 - v)):
        try:
            results = zxingcpp.read_barcodes(candidate, formats=zxingcpp.BarcodeFormat.QRCode)
        except Exception:
            results = []
        for r in results:
            if r.text:
                return r.text
    return ""


def decode_qr_bytes(data: bytes, path: str | None = None) -> str:
    embedded = read_embedded_content(data)
    if embedded is not None:
        return embedded
    image = _open_image(data, path)
    return decode_qr_image(image) if image is not None else ""


def qr_colors_of(image: Image.Image | None) -> tuple[str, str]:
    if image is None:
        return "#000000", "#ffffff"
    src = _opaque(image)
    src.thumbnail((400, 400), Image.NEAREST)
    colors = src.getcolors(maxcolors=1 << 24) or []
    if len(colors) < 2:
        return "#000000", "#ffffff"
    colors.sort(key=lambda c: -c[0])
    to_int = lambda c: (c[0] << 16) | (c[1] << 8) | c[2]  # noqa: E731
    return hex_of(to_int(colors[1][1])), hex_of(to_int(colors[0][1]))


@dataclass
class QrFileInfo:
    content: str
    fill: str
    back: str


def inspect_qr_bytes(data: bytes, path: str | None = None) -> QrFileInfo:
    try:
        embedded = read_embedded_content(data)
        image = _open_image(data, path)
        content = (
            embedded
            if embedded is not None
            else (decode_qr_image(image) if image is not None else "")
        )
        fill, back = qr_colors_of(image)
        return QrFileInfo(content, fill, back)
    except Exception:
        return QrFileInfo("", "#000000", "#ffffff")


# ---------------------------------------------------------------------------
# Terminal grids
# ---------------------------------------------------------------------------


def half_block_rows(matrix: list[list[bool]]) -> list[list[tuple[bool, bool]]]:
    """Pairs of rows -> (top, bottom) per column, for '▀' rendering."""
    rows = []
    for y in range(0, len(matrix), 2):
        top = matrix[y]
        bottom = matrix[y + 1] if y + 1 < len(matrix) else [False] * len(top)
        rows.append(list(zip(top, bottom, strict=True)))
    return rows


def matrix_from_image(path: str, threshold: int = 128) -> list[list[bool]] | None:
    """The module grid of a saved code: one cell per module, dark = True.

    QuickeR's own PNGs are re-rendered from their content; other images are
    sampled on their module grid when it can be found, else downscaled.
    """
    try:
        data = Path(path).read_bytes()
    except OSError:
        return None
    embedded = read_embedded_content(data)
    if embedded is not None:
        try:
            return qr_matrix(embedded)
        except Exception:
            pass
    image = _open_image(data, path)
    if image is None:
        return None
    gray = _opaque(image).convert("L")
    w, h = gray.size
    side = min(w, h)
    target = 57 + 2 * BORDER
    step = max(1, side // target)
    gray = gray.resize((w // step, h // step), Image.NEAREST)
    px = gray.load()
    return [[px[x, y] < threshold for x in range(gray.width)] for y in range(gray.height)]


# ---------------------------------------------------------------------------
# STL export
# ---------------------------------------------------------------------------


class StlBuilder:
    """ASCII STL: a base slab and one raised block per dark (or light) pixel."""

    def __init__(
        self,
        base_height: float = 2,
        pillar_height: float = 2,
        pixel_size: float = 0.2,
        threshold: int = 128,
        invert: bool = False,
    ):
        self.base_height = base_height
        self.pillar_height = pillar_height
        self.pixel_size = pixel_size
        self.threshold = threshold
        self.invert = invert

    def matrix_of(self, image: Image.Image) -> list[list[bool]]:
        gray = _opaque(image).convert("L")
        px = gray.load()
        out = []
        for y in range(gray.height):
            row = []
            for x in range(gray.width):
                dark = px[x, y] < self.threshold
                row.append(not dark if self.invert else dark)
            out.append(row)
        return out

    def generate(self, image_path: str, output_path: str) -> str:
        p = Path(image_path)
        if not p.exists():
            raise FileNotFoundError(f"QR code image not found: {image_path}")
        image = _open_image(p.read_bytes(), image_path)
        if image is None:
            raise ValueError(f"Not an image: {image_path}")
        with open(output_path, "w", encoding="ascii", newline="\n") as f:
            self.write_stl(self.matrix_of(image), f)
        return output_path

    @staticmethod
    def _f(v: float) -> str:
        return f"{v:.6f}"

    def _facet(self, out, n, a, b, c) -> None:
        f = self._f
        out.write(
            f"  facet normal {f(n[0])} {f(n[1])} {f(n[2])}\n"
            "    outer loop\n"
            f"      vertex {f(a[0])} {f(a[1])} {f(a[2])}\n"
            f"      vertex {f(b[0])} {f(b[1])} {f(b[2])}\n"
            f"      vertex {f(c[0])} {f(c[1])} {f(c[2])}\n"
            "    endloop\n"
            "  endfacet\n"
        )

    def _quad(self, out, p0, p1, p2, p3) -> None:
        u = [p1[i] - p0[i] for i in range(3)]
        v = [p2[i] - p0[i] for i in range(3)]
        n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]
        length = math.sqrt(sum(x * x for x in n))
        if length:
            n = [x / length for x in n]
        self._facet(out, n, p0, p1, p2)
        self._facet(out, n, p0, p2, p3)

    def write_stl(self, bw: list[list[bool]], out) -> None:
        h = len(bw)
        w = len(bw[0]) if h else 0
        s, base_h = self.pixel_size, self.base_height
        top_h = self.base_height + self.pillar_height
        W, H = w * s, h * s
        out.write("solid qr_code\n")
        q = self._quad
        q(out, [0, 0, base_h], [W, 0, base_h], [W, H, base_h], [0, H, base_h])
        q(out, [0, 0, 0], [0, H, 0], [W, H, 0], [W, 0, 0])
        for e in ([0.0, 0.0, W, 0.0], [W, 0.0, W, H], [W, H, 0.0, H], [0.0, H, 0.0, 0.0]):
            q(out, [e[0], e[1], 0], [e[2], e[3], 0], [e[2], e[3], base_h], [e[0], e[1], base_h])
        for y in range(h):
            for x in range(w):
                if not bw[y][x]:
                    continue
                x0, x1, y0, y1 = x * s, (x + 1) * s, y * s, (y + 1) * s
                q(out, [x0, y0, top_h], [x1, y0, top_h], [x1, y1, top_h], [x0, y1, top_h])
                q(out, [x0, y0, base_h], [x1, y0, base_h], [x1, y0, top_h], [x0, y0, top_h])
                q(out, [x1, y0, base_h], [x1, y1, base_h], [x1, y1, top_h], [x1, y0, top_h])
                q(out, [x1, y1, base_h], [x0, y1, base_h], [x0, y1, top_h], [x1, y1, top_h])
                q(out, [x0, y1, base_h], [x0, y0, base_h], [x0, y0, top_h], [x0, y1, top_h])
        out.write("endsolid qr_code\n")

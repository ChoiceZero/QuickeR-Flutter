"""The QR library: images in qr_codes/ and pinned_qr_codes/ plus a cache of
what each holds. Same layout and cache file as the Flutter app."""

from __future__ import annotations

import json
import re
import shutil
import sys
import zipfile
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path, PurePosixPath

from .content import display_name_of, kind_of, parse_qr_content
from .qrimage import (
    ERROR_CORRECTION_LEVELS,
    QrFileInfo,
    hex_of,
    inspect_qr_bytes,
    parse_color,
    render_qr,
)
from .storage import ACCEPTED_FILETYPES, AppPaths

INVALID_NAME_CHARS = "\\/:*\"<>|'"


def has_invalid_name_chars(name: str) -> bool:
    return any(c in INVALID_NAME_CHARS for c in name)


def suggested_tag_for(content: str) -> str:
    """A tag name for a scanned code: what it is about, file-name safe."""
    name = display_name_of(content)
    try:
        q = parse_qr_content(content)
        if q.kind == "link" and not q.str("title"):
            from urllib.parse import urlsplit

            url = q.str("url")
            host = urlsplit(url if "://" in url else f"https://{url}").hostname
            if host:
                name = host[4:] if host.startswith("www.") else host
    except Exception:
        pass
    name = "".join(" " if c in INVALID_NAME_CHARS else c for c in name)
    name = re.sub(r"\s+", " ", name).strip()
    return name[:40].strip() if len(name) > 40 else name


def _file_time(st) -> float:
    return st.st_ctime if sys.platform.startswith("win") else st.st_mtime


def _ms(st) -> int:
    ns = st.st_ctime_ns if sys.platform.startswith("win") else st.st_mtime_ns
    return ns // 1_000_000


def format_date(d: datetime) -> str:
    return d.strftime("%Y-%m-%d")


def format_time(d: datetime) -> str:
    return d.strftime("%H:%M:%S")


@dataclass
class QrEntry:
    id: str
    path: Path
    content: str
    fill: str
    back: str
    created: datetime
    size: int
    pinned: bool = False
    display_name: str = field(init=False)
    kind: str = field(init=False)

    def __post_init__(self):
        self._refresh()

    def _refresh(self) -> None:
        self.display_name = display_name_of(self.content)
        self.kind = kind_of(self.content)

    @property
    def ext(self) -> str:
        return self.path.suffix

    @property
    def size_label(self) -> str:
        def r(v: float) -> str:
            x = round(v * 100) / 100
            return str(int(x)) + ".0" if x == int(x) else str(x)

        if self.size < 1024 * 1024:
            return f"{r(self.size / 1024)} KB"
        return f"{r(self.size / (1024 * 1024))} MB"

    @property
    def date_label(self) -> str:
        return format_date(self.created)

    @property
    def date_time_label(self) -> str:
        return f"{format_date(self.created)} {format_time(self.created)}"

    def matches(self, query: str) -> bool:
        q = query.lower()
        return q in self.id.lower() or q in self.display_name.lower() or q in self.content.lower()


class Backgrounds:
    """Which code uses which picture in resources/ (kept in step on rename/delete)."""

    def __init__(self, paths: AppPaths):
        self.paths = paths
        self.by_qr: dict[str, str] = {}

    def load(self) -> None:
        try:
            j = json.loads(self.paths.backgrounds_path.read_text(encoding="utf-8"))
            self.by_qr = {k: v for k, v in j.items() if isinstance(v, str)}
        except Exception:
            self.by_qr = {}

    def _save(self) -> None:
        try:
            self.paths.backgrounds_path.write_text(json.dumps(self.by_qr), encoding="utf-8")
        except Exception:
            pass

    def name_of(self, qr_id: str) -> str | None:
        return self.by_qr.get(qr_id)

    def set(self, qr_id: str, name: str | None) -> None:
        if name is None:
            if self.by_qr.pop(qr_id, None) is None:
                return
        else:
            self.by_qr[qr_id] = name
        self._save()

    def renamed(self, old: str, new: str) -> None:
        name = self.by_qr.pop(old, None)
        if name is None:
            return
        self.by_qr[new] = name
        self._save()

    def keep_only(self, ids) -> None:
        keep = set(ids)
        before = len(self.by_qr)
        self.by_qr = {k: v for k, v in self.by_qr.items() if k in keep}
        if len(self.by_qr) != before:
            self._save()


class Library:
    def __init__(self, paths: AppPaths):
        self.paths = paths
        self.backgrounds = Backgrounds(paths)
        self.entries: list[QrEntry] = []
        self.newest_first = True
        self.loaded = False
        self._cache: dict[str, dict] = {}

    # -- cache --------------------------------------------------------------

    @staticmethod
    def _key(path: Path) -> str:
        return f"{path.parent.name}/{path.name}"

    def _load_cache(self) -> None:
        try:
            j = json.loads(self.paths.index_path.read_text(encoding="utf-8"))
            self._cache = {
                k: v
                for k, v in j.items()
                if isinstance(v, dict)
                and isinstance(v.get("size"), int)
                and isinstance(v.get("mtime"), int)
                and isinstance(v.get("content"), str)
            }
        except Exception:
            self._cache = {}

    def _save_cache(self) -> None:
        try:
            self.paths.index_path.write_text(json.dumps(self._cache), encoding="utf-8")
        except Exception:
            pass

    def _remember(self, e: QrEntry) -> None:
        st = e.path.stat()
        self._cache[self._key(e.path)] = {
            "size": st.st_size,
            "mtime": _ms(st),
            "content": e.content,
            "fill": e.fill,
            "back": e.back,
        }
        self._save_cache()

    # -- loading ------------------------------------------------------------

    def load(self) -> None:
        self.paths.ensure()
        self._load_cache()
        found: list[tuple[Path, bool, object]] = []
        for d, pinned in ((self.paths.pinned_dir, True), (self.paths.qr_dir, False)):
            if not d.is_dir():
                continue
            for f in d.iterdir():
                if f.is_file() and f.suffix.lower() in ACCEPTED_FILETYPES:
                    found.append((f, pinned, f.stat()))
        missing = [
            p
            for p, _, st in found
            if (c := self._cache.get(self._key(p))) is None
            or c["size"] != st.st_size
            or c["mtime"] != _ms(st)
        ]
        if missing:
            for p, info in zip(missing, self._inspect_all(missing), strict=True):
                st = p.stat()
                self._cache[self._key(p)] = {
                    "size": st.st_size,
                    "mtime": _ms(st),
                    "content": info.content,
                    "fill": info.fill,
                    "back": info.back,
                }
        keys = {self._key(p) for p, _, _ in found}
        stale = [k for k in self._cache if k not in keys]
        for k in stale:
            del self._cache[k]
        if missing or stale:
            self._save_cache()
        self.entries = []
        for p, pinned, st in found:
            c = self._cache[self._key(p)]
            if c["content"]:
                self.entries.append(self._entry_of(p, pinned, st, c))
        self._sort()
        self.backgrounds.load()
        self.backgrounds.keep_only(e.id for e in self.entries)
        self.loaded = True

    @staticmethod
    def _entry_of(p: Path, pinned: bool, st, c: dict) -> QrEntry:
        return QrEntry(
            id=p.stem,
            path=p,
            content=c["content"],
            fill=c.get("fill", "#000000"),
            back=c.get("back", "#ffffff"),
            created=datetime.fromtimestamp(_file_time(st)),
            size=st.st_size,
            pinned=pinned,
        )

    @staticmethod
    def _inspect_all(files: list[Path]) -> list[QrFileInfo]:
        def one(p: Path) -> QrFileInfo:
            try:
                return inspect_qr_bytes(p.read_bytes(), str(p))
            except Exception:
                return QrFileInfo("", "#000000", "#ffffff")

        with ThreadPoolExecutor(max_workers=4) as pool:
            return list(pool.map(one, files))

    def _sort(self) -> None:
        self.entries.sort(key=lambda e: e.created, reverse=self.newest_first)

    def toggle_order(self) -> None:
        self.newest_first = not self.newest_first
        self._sort()

    # -- names --------------------------------------------------------------

    def free_id(self, base: str, ext: str | None = None) -> str:
        def taken(i: str) -> bool:
            if ext is None:
                return self.paths.image_path_of(i) is not None
            return (self.paths.qr_dir / f"{i}{ext}").exists() or (
                self.paths.pinned_dir / f"{i}{ext}"
            ).exists()

        qid, counter = base, 1
        while taken(qid):
            qid = f"{base}_{counter}"
            counter += 1
        return qid

    @staticmethod
    def time_id(now: datetime | None = None) -> str:
        t = now or datetime.now()
        return f"{t.year}{t.month}{t.day}{t.hour}{t.minute}{t.second}"

    def rename_problem(self, e: QrEntry, name: str) -> str | None:
        """empty | unchanged | invalid | taken, or None when name can be used."""
        if not name:
            return "empty"
        if name == e.id:
            return "unchanged"
        if has_invalid_name_chars(name):
            return "invalid"
        if self.paths.image_path_of(name) is not None:
            return "taken"
        return None

    # -- changes ------------------------------------------------------------

    def create(self, tag: str, png: bytes, content: str, fill: str, back: str) -> QrEntry:
        qid = self.free_id(tag or self.time_id())
        path = self.paths.qr_dir / f"{qid}.png"
        path.write_bytes(png)
        st = path.stat()
        e = QrEntry(
            qid, path, content, fill, back, datetime.fromtimestamp(_file_time(st)), st.st_size
        )
        self.entries.append(e)
        self._sort()
        self._remember(e)
        return e

    def create_from_content(self, tag: str, content: str) -> QrEntry:
        r = render_qr(content, ERROR_CORRECTION_LEVELS["M (15%)"])
        return self.create(tag, r.png, content, hex_of(r.fill), hex_of(r.back))

    def regenerate(
        self,
        e: QrEntry,
        content: str | None = None,
        fill: str | None = None,
        back: str | None = None,
    ) -> None:
        """Draws e again (keeping its date and place) and saves it as PNG."""
        data = content if content is not None else e.content
        f = parse_color(fill if fill is not None else e.fill)
        b = parse_color(back if back is not None else e.back)
        r = render_qr(
            data,
            ERROR_CORRECTION_LEVELS["M (15%)"],
            0x000000 if f is None else f,
            0xFFFFFF if b is None else b,
        )
        old = e.path
        new = old.with_name(f"{e.id}.png")
        new.write_bytes(r.png)
        try:
            ts = e.created.timestamp()
            import os

            os.utime(new, (ts, ts))
        except Exception:
            pass
        if new != old:
            old.unlink(missing_ok=True)
        self._cache.pop(self._key(old), None)
        e.path = new
        e.content = data
        e.fill = hex_of(r.fill)
        e.back = hex_of(r.back)
        e.size = new.stat().st_size
        e._refresh()
        self._remember(e)

    def toggle_pin(self, e: QrEntry) -> None:
        target = self.paths.qr_dir if e.pinned else self.paths.pinned_dir
        target.mkdir(parents=True, exist_ok=True)
        old_key = self._key(e.path)
        new = target / e.path.name
        e.path.rename(new)
        e.path = new
        e.pinned = not e.pinned
        self._cache.pop(old_key, None)
        self._remember(e)

    def rename(self, e: QrEntry, name: str) -> None:
        old_key, old_id = self._key(e.path), e.id
        new = e.path.with_name(f"{name}{e.ext}")
        e.path.rename(new)
        e.id, e.path = name, new
        self.backgrounds.renamed(old_id, name)
        self._cache.pop(old_key, None)
        self._remember(e)

    def delete(self, e: QrEntry) -> None:
        e.path.unlink(missing_ok=True)
        if e in self.entries:
            self.entries.remove(e)
        self._cache.pop(self._key(e.path), None)
        self._save_cache()
        self.backgrounds.set(e.id, None)

    def clear(self) -> None:
        for d in (self.paths.qr_dir, self.paths.pinned_dir):
            if d.exists():
                shutil.rmtree(d)
            d.mkdir(parents=True, exist_ok=True)
        self.entries = []
        self._cache = {}
        self._save_cache()
        self.backgrounds.keep_only([])

    def import_image(self, src: str | Path) -> QrEntry | None:
        src = Path(src)
        ext = src.suffix.lower()
        if ext not in ACCEPTED_FILETYPES:
            raise ValueError("Unsupported file type.")
        qid = self.free_id(src.stem, ext=ext)
        dest = self.paths.qr_dir / f"{qid}{ext}"
        shutil.copyfile(src, dest)
        info = self._inspect_all([dest])[0]
        if not info.content:
            dest.unlink()
            return None
        st = dest.stat()
        e = self._entry_of(
            dest, False, st, {"content": info.content, "fill": info.fill, "back": info.back}
        )
        self.entries.append(e)
        self._sort()
        self._remember(e)
        return e

    def import_zip(self, zip_path: str | Path) -> list[str]:
        skipped: list[str] = []
        with zipfile.ZipFile(zip_path) as z:
            for item in z.infolist():
                if item.is_dir():
                    continue
                name = item.filename
                ext = PurePosixPath(name).suffix
                if ext.lower() not in ACCEPTED_FILETYPES:
                    skipped.append(name)
                    continue
                d = (
                    self.paths.pinned_dir
                    if name.startswith("pinned_qr_codes/")
                    else self.paths.qr_dir
                )
                base = PurePosixPath(name).stem
                dest = d / f"{base}{ext}"
                counter = 1
                while dest.exists():
                    dest = d / f"{base}_{counter}{ext}"
                    counter += 1
                dest.write_bytes(z.read(item))
        self.load()
        return skipped

    def export_zip(self, folder: str | Path) -> Path:
        zip_path = Path(folder) / "QuickeR_Library.zip"
        with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
            for d, arc in (
                (self.paths.qr_dir, "qr_codes"),
                (self.paths.pinned_dir, "pinned_qr_codes"),
            ):
                if not d.is_dir():
                    continue
                for f in sorted(d.iterdir()):
                    if f.is_file() and f.suffix.lower() in ACCEPTED_FILETYPES:
                        z.write(f, f"{arc}/{f.name}")
        return zip_path

"""Where QuickeR keeps its data (shared with the Flutter app) and settings.json."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ACCEPTED_FILETYPES = (".png", ".jpg", ".jpeg", ".webp", ".svg")

DEFAULT_SETTINGS: dict[str, object] = {
    "Theme_color": "#ff1e88e5",
    "Appearance": "System",
    "First_run": "True",
    "GridMode": "True",
    "Check_updates": True,
    "Language": "en",
}

THEME_COLORS = [
    0x1E88E5,
    0x43A047,
    0xFFD54C,
    0xFF9800,
    0xEF5350,
    0x9C27B0,
    0xC2185B,
    0x00ACC1,
    0x5C6BC0,
    0x00897B,
    0x7CB342,
]


def default_data_dir() -> Path:
    env = os.environ
    if override := env.get("QUICKER_DATA_DIR"):
        return Path(override)
    if sys.platform == "darwin":
        return (
            Path(env.get("HOME", "~")).expanduser() / "Library" / "Application Support" / "QuickeR"
        )
    if sys.platform.startswith("win"):
        base = env.get("LOCALAPPDATA") or env.get("APPDATA") or env.get("USERPROFILE") or "."
        return Path(base) / "QuickeR"
    xdg = env.get("XDG_DATA_HOME")
    base = Path(xdg) if xdg else Path(env.get("HOME", ".")) / ".local" / "share"
    return base / "QuickeR"


class AppPaths:
    def __init__(self, data_dir: Path | str):
        self.data_dir = Path(data_dir)
        self.qr_dir = self.data_dir / "qr_codes"
        self.pinned_dir = self.data_dir / "pinned_qr_codes"
        self.settings_path = self.data_dir / "settings.json"
        self.log_dir = self.data_dir / "logs"
        self.index_path = self.data_dir / "library_index.json"
        self.resources_dir = self.data_dir / "resources"
        self.backgrounds_path = self.data_dir / "backgrounds.json"

    @classmethod
    def resolve(cls) -> AppPaths:
        paths = cls(default_data_dir())
        paths.ensure()
        return paths

    def ensure(self) -> None:
        for d in (self.qr_dir, self.pinned_dir, self.resources_dir):
            d.mkdir(parents=True, exist_ok=True)
        if not self.settings_path.exists():
            self.settings_path.write_text(json.dumps(DEFAULT_SETTINGS), encoding="utf-8")

    def image_path_of(self, qr_id: str) -> Path | None:
        for d in (self.qr_dir, self.pinned_dir):
            for ext in ACCEPTED_FILETYPES:
                candidate = d / f"{qr_id}{ext}"
                if candidate.exists():
                    return candidate
        return None


def truthy(v: object) -> bool:
    """Python-style truthiness; older files hold "True" as a string."""
    return bool(v) if v is not None else False


class Settings:
    def __init__(self, path: Path):
        self.path = Path(path)

    def read(self) -> dict:
        try:
            return dict(json.loads(self.path.read_text(encoding="utf-8")))
        except Exception:
            return dict(DEFAULT_SETTINGS)

    def write(self, data: dict) -> None:
        self.path.write_text(json.dumps(data, indent=4, ensure_ascii=False), encoding="utf-8")

    def set(self, key: str, value: object) -> None:
        data = self.read()
        data[key] = value
        self.write(data)

    @property
    def first_run(self) -> bool:
        return truthy(self.read().get("First_run"))

    @property
    def check_updates(self) -> bool:
        v = self.read().get("Check_updates", True)
        return v not in (False, "False", "false")


def pictures_folder() -> Path:
    home = Path(os.environ.get("HOME") or os.environ.get("USERPROFILE") or ".")
    if sys.platform.startswith("linux"):
        try:
            r = subprocess.run(
                ["xdg-user-dir", "PICTURES"], capture_output=True, text=True, timeout=3
            )
            out = r.stdout.strip()
            if r.returncode == 0 and out:
                return Path(out)
        except Exception:
            pass
    return home / "Pictures"


def default_browse_dir() -> Path:
    return Path(os.environ.get("HOME") or os.environ.get("USERPROFILE") or ".")

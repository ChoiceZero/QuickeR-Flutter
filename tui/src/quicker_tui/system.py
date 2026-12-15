"""Talking to the system: opening things, crash logs, version and updates."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import traceback
import urllib.request
from datetime import datetime
from importlib import metadata
from pathlib import Path

from .content import display_name_of, kind_of, open_target_of
from .library import has_invalid_name_chars

REPO_SLUG = "ChoiceZero/QuickeR-Flutter"
REPO_URL = f"https://github.com/{REPO_SLUG}"
ISSUES_URL = f"{REPO_URL}/issues"
LICENSE_URL = f"{REPO_URL}/blob/main/LICENSE"
RELEASES_API_URL = f"https://api.github.com/repos/{REPO_SLUG}/releases?per_page=20"
WEB_APP_URL = "https://choicezero.github.io/QuickeR-Web/"
COFFEE_URL = "https://www.buymeacoffee.com/choicezero"
SPONSORS_URL = "https://github.com/sponsors/ChoiceZero"
AUTHOR_URL = "https://github.com/ChoiceZero"


def app_version() -> str:
    try:
        return metadata.version("quicker-tui")
    except metadata.PackageNotFoundError:
        return "0.0.0"


def open_external(target: str) -> bool:
    """Opens a URL or file with the desktop's default handler."""
    try:
        if sys.platform.startswith("win"):
            os.startfile(target)  # type: ignore[attr-defined]
            return True
        cmd = ["open", target] if sys.platform == "darwin" else ["xdg-open", target]
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True
    except Exception:
        return False


def open_qr(content: str) -> bool:
    """Opens a QR in the app made for it; contacts/events go through a file."""
    kind = kind_of(content)
    if kind in ("contact", "event"):
        contact = kind == "contact"
        name = display_name_of(content).strip()
        if not name or has_invalid_name_chars(name) or len(name) > 60:
            name = "contact" if contact else "event"
        d = Path(tempfile.gettempdir()) / "QuickeR"
        d.mkdir(parents=True, exist_ok=True)
        f = d / f"{name}{'.vcf' if contact else '.ics'}"
        f.write_text(content, encoding="utf-8")
        return open_external(str(f))
    target = open_target_of(content)
    return open_external(target) if target else False


# ---------------------------------------------------------------------------
# Crash logs (same folder and names as the Flutter app)
# ---------------------------------------------------------------------------


def list_logs(log_dir: Path) -> list[Path]:
    if not log_dir.is_dir():
        return []
    return sorted(
        (p for p in log_dir.iterdir() if p.name.startswith("crash-") and p.suffix == ".log"),
        key=lambda p: p.name,
        reverse=True,
    )


def write_crash_log(log_dir: Path, exc: BaseException) -> Path | None:
    try:
        log_dir.mkdir(parents=True, exist_ok=True)
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        p = log_dir / f"crash-{stamp}.log"
        with p.open("a", encoding="utf-8") as f:
            f.write(f"QuickeR TUI {app_version()} on {sys.platform}\n")
            f.write("".join(traceback.format_exception(exc)))
        for old in list_logs(log_dir)[10:]:
            old.unlink(missing_ok=True)
        return p
    except Exception:
        return None


# ---------------------------------------------------------------------------
# Updates
# ---------------------------------------------------------------------------


def parse_version(v: str) -> list[int] | None:
    m = re.match(r"^v?(\d+(?:\.\d+)*)", v.strip())
    return [int(x) for x in m.group(1).split(".")] if m else None


def latest_stable_release(releases: list) -> tuple[str, str, str] | None:
    """(name, version, url) of the newest stable release."""
    best_v = None
    best = None
    for r in releases:
        if not isinstance(r, dict):
            continue
        tag = r.get("tag_name") or ""
        name = r.get("name") or tag
        if r.get("draft") or r.get("prerelease") or "beta" in name.lower():
            continue
        v = parse_version(tag)
        if v is None:
            continue
        if best_v is None or v > best_v:
            best_v = v
            best = (name, tag[1:] if tag.startswith("v") else tag, r.get("html_url") or "")
    return best


def newer_release(current: str) -> tuple[str, str, str] | None:
    req = urllib.request.Request(
        RELEASES_API_URL,
        headers={"Accept": "application/vnd.github+json", "User-Agent": "QuickeR-update-check"},
    )
    with urllib.request.urlopen(req, timeout=10) as res:
        latest = latest_stable_release(json.loads(res.read().decode("utf-8")))
    cur = parse_version(current)
    if latest is None or cur is None:
        return None
    lv = parse_version(latest[1])
    return latest if lv is not None and lv > cur else None

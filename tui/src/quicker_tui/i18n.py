"""UI translations, shared with the Flutter app (assets/translations.json).

English text is the key everywhere (tr("Save QR")); a missing entry falls back
to the English text, exactly like lib/src/i18n.dart.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

DEFAULT_LANGUAGE = "en"

languages: dict[str, str] = {DEFAULT_LANGUAGE: "English"}
_strings: dict[str, dict[str, str]] = {}
_table: dict[str, str] = {}
code = DEFAULT_LANGUAGE


def _translations_file() -> Path | None:
    here = Path(__file__).resolve().parent
    for candidate in (
        here / "translations.json",  # installed wheel
        here.parents[2] / "assets" / "translations.json",  # repo checkout
    ):
        if candidate.is_file():
            return candidate
    return None


def load(text: str | None = None) -> None:
    global languages, _strings
    if text is None:
        f = _translations_file()
        text = f.read_text(encoding="utf-8") if f else "{}"
    try:
        data = json.loads(text)
        langs = dict(data.get("languages") or {})
        languages = {DEFAULT_LANGUAGE: "English"} if DEFAULT_LANGUAGE not in langs else {}
        languages.update(langs)
        _strings = {k: dict(v) for k, v in (data.get("strings") or {}).items()}
    except Exception:
        languages = {DEFAULT_LANGUAGE: "English"}
        _strings = {}
    try:
        extra = json.loads((Path(__file__).with_name("tui_translations.json")).read_text("utf-8"))
        for k, v in (extra.get("strings") or {}).items():
            _strings.setdefault(k, dict(v))
    except Exception:
        pass
    set_language(code)


def set_language(new_code: str | None) -> str:
    global code, _table
    c = new_code if new_code in languages else DEFAULT_LANGUAGE
    code = c
    _table = {} if c == DEFAULT_LANGUAGE else {k: v[c] for k, v in _strings.items() if v.get(c)}
    return c


def tr(text: str, values: dict[str, object] | None = None) -> str:
    translated = _table.get(text, text)
    if not values:
        return translated
    return re.sub(
        r"\{(\w+)\}",
        lambda m: str(values[m.group(1)]) if m.group(1) in values else m.group(0),
        translated,
    )


load()

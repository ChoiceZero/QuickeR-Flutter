"""Building, reading and editing QR payloads.

A line-for-line port of lib/src/qr_content.dart and lib/src/qr_edit.dart, so
the terminal app reads and writes codes exactly like the Flutter app.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from dataclasses import field as dc_field
from urllib.parse import quote as _urlquote
from urllib.parse import urlencode

from .i18n import tr

# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

_LINE_BREAK = re.compile(r"\r\n|\n|\r")
_FOLD = re.compile(r"\r?\n[ \t]")


def partition(s: str, sep: str) -> tuple[str, str, str]:
    return s.partition(sep)


def rpartition(s: str, sep: str) -> tuple[str, str, str]:
    return s.rpartition(sep)


def split_lines(s: str) -> list[str]:
    return _LINE_BREAK.split(s)


def unquote(s: str, plus: bool = False) -> str:
    """Percent-decodes like Python's unquote, keeping malformed escapes."""
    if plus:
        s = s.replace("+", " ")
    if "%" not in s:
        return s
    out = bytearray()
    raw = s.encode("utf-8")
    i = 0
    while i < len(raw):
        b = raw[i]
        if b == 0x25 and i + 2 < len(raw):
            h = raw[i + 1 : i + 3]
            if re.fullmatch(rb"[0-9a-fA-F]{2}", h):
                out.append(int(h, 16))
                i += 3
                continue
        out.append(b)
        i += 1
    return out.decode("utf-8", errors="replace")


def quote(s: str) -> str:
    """Percent-encodes with '/' as the only safe extra (like the Dart port)."""
    return _urlquote(s, safe="/~")


def parse_qsl(query: str) -> list[tuple[str, str]]:
    pairs = []
    for part in query.split("&"):
        if not part:
            continue
        k, sep, v = part.partition("=")
        if not sep or not v:
            continue
        pairs.append((unquote(k, plus=True), unquote(v, plus=True)))
    return pairs


# ---------------------------------------------------------------------------
# iCalendar dates
# ---------------------------------------------------------------------------

_ICS = re.compile(r"^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2}))?")


def format_ics_datetime(value: str) -> str:
    m = _ICS.match(value.strip())
    if not m:
        return value
    date = f"{m[1]}-{m[2]}-{m[3]}"
    if m[4] is None:
        return date
    return tr("Day: {date} Time: {time}", {"date": date, "time": f"{m[4]}:{m[5]}"})


def ics_edit_value(raw: str) -> str:
    m = _ICS.match(raw.strip())
    if not m:
        return raw
    date = f"{m[1]}-{m[2]}-{m[3]}"
    return date if m[4] is None else f"{date} {m[4]}:{m[5]}"


# ---------------------------------------------------------------------------
# vCard
# ---------------------------------------------------------------------------


def is_vcard(text: str) -> bool:
    return text.lstrip().upper().startswith("BEGIN:VCARD")


def vcard_escape(value: str | None) -> str:
    return (
        (value or "")
        .strip()
        .replace("\\", "\\\\")
        .replace(";", "\\;")
        .replace(",", "\\,")
        .replace("\r\n", "\\n")
        .replace("\n", "\\n")
        .replace("\r", "\\n")
    )


def vcard_unescape(value: str | None) -> str:
    return re.sub(
        r"\\([\s\S])",
        lambda m: "\n" if m.group(1) in ("n", "N") else m.group(1),
        value or "",
    )


def vcard_split(value: str, sep: str = ";") -> list[str]:
    parts: list[str] = []
    current: list[str] = []
    i = 0
    while i < len(value):
        ch = value[i]
        if ch == "\\" and i + 1 < len(value):
            current.append(value[i : i + 2])
            i += 2
            continue
        if ch == sep:
            parts.append("".join(current))
            current = []
        else:
            current.append(ch)
        i += 1
    parts.append("".join(current))
    return parts


def build_vcard(
    first: str = "",
    last: str = "",
    org: str = "",
    job_title: str = "",
    phone: str = "",
    email: str = "",
    website: str = "",
    street: str = "",
    city: str = "",
    postal: str = "",
    country: str = "",
) -> str:
    first, last = first.strip(), last.strip()
    full = " ".join(p for p in (first, last) if p)
    lines = [
        "BEGIN:VCARD",
        "VERSION:3.0",
        f"N:{vcard_escape(last)};{vcard_escape(first)};;;",
        f"FN:{vcard_escape(full)}",
    ]
    if org.strip():
        lines.append(f"ORG:{vcard_escape(org)}")
    if job_title.strip():
        lines.append(f"TITLE:{vcard_escape(job_title)}")
    if phone.strip():
        lines.append(f"TEL;TYPE=CELL:{phone.strip()}")
    if email.strip():
        lines.append(f"EMAIL;TYPE=INTERNET:{email.strip()}")
    if website.strip():
        lines.append(f"URL:{website.strip()}")
    if any(v.strip() for v in (street, city, postal, country)):
        lines.append(
            f"ADR;TYPE=HOME:;;{vcard_escape(street)};{vcard_escape(city)};;"
            f"{vcard_escape(postal)};{vcard_escape(country)}"
        )
    lines.append("END:VCARD")
    return "\r\n".join(lines)


def _empty_contact() -> dict:
    return {
        "name": "",
        "org": "",
        "title": "",
        "phones": [],
        "emails": [],
        "urls": [],
        "address": "",
        "note": "",
    }


def _padded(parts: list[str], n: int) -> list[str]:
    return (parts + [""] * n)[:n]


def parse_vcard(text: str) -> dict:
    unfolded = _FOLD.sub("", text)
    props = []
    for line in split_lines(unfolded):
        if ":" not in line:
            continue
        head, _, value = line.partition(":")
        name = head.split(";")[0].split(".")[-1].strip().upper()
        props.append((name, value.strip()))
    c = _empty_contact()
    structured = ""
    for name, value in props:
        if name == "FN" and not c["name"]:
            c["name"] = vcard_unescape(value).strip()
        elif name == "N" and not structured:
            p = [vcard_unescape(x).strip() for x in _padded(vcard_split(value), 5)]
            structured = " ".join(x for x in (p[3], p[1], p[2], p[0], p[4]) if x)
        elif name == "ORG" and not c["org"]:
            c["org"] = ", ".join(
                x for x in (vcard_unescape(v).strip() for v in vcard_split(value)) if x
            )
        elif name == "TITLE" and not c["title"]:
            c["title"] = vcard_unescape(value).strip()
        elif name == "TEL" and value:
            c["phones"].append(vcard_unescape(value).strip())
        elif name == "EMAIL" and value:
            c["emails"].append(vcard_unescape(value).strip())
        elif name == "URL" and value:
            c["urls"].append(value)
        elif name == "ADR" and not c["address"]:
            p = [vcard_unescape(x).strip() for x in _padded(vcard_split(value), 7)]
            city_line = " ".join(x for x in (p[5], p[3]) if x)
            c["address"] = ", ".join(x for x in (p[0], p[1], p[2], city_line, p[4], p[6]) if x)
        elif name == "NOTE" and not c["note"]:
            c["note"] = vcard_unescape(value).strip()
    if not c["name"]:
        c["name"] = structured
    return c


# ---------------------------------------------------------------------------
# Parsing
# ---------------------------------------------------------------------------

CRYPTO_SCHEMES = {
    "bitcoin": "Bitcoin",
    "bitcoincash": "Bitcoin Cash",
    "litecoin": "Litecoin",
    "ethereum": "Ethereum",
    "dogecoin": "Dogecoin",
    "dash": "Dash",
    "monero": "Monero",
    "zcash": "Zcash",
    "solana": "Solana",
    "lightning": "Lightning",
    "ripple": "XRP",
    "cardano": "Cardano",
    "tron": "Tron",
}

_APP_SCHEMES = {
    "magnet",
    "spotify",
    "facetime",
    "facetime-audio",
    "skype",
    "sip",
    "sips",
    "callto",
    "whatsapp",
    "tg",
    "market",
    "itms-apps",
    "intent",
    "maps",
}

_SWISS_LINES = {"iban": 3, "name": 5, "amount": 18, "currency": 19}


def _after_prefix(text: str, prefixes: list[str]) -> str | None:
    for prefix in prefixes:
        if len(text) >= len(prefix) and text[: len(prefix)].upper() == prefix.upper():
            return text[len(prefix) :]
    return None


def _unescape(value: str) -> str:
    return re.sub(r"\\([\s\S])", lambda m: m.group(1), value)


def _key_values(body: str) -> list[tuple[str, str]]:
    pairs = []
    for part in vcard_split(body):
        if ":" not in part:
            continue
        key, _, raw = part.partition(":")
        value = _unescape(raw)
        if len(value) >= 2 and value.startswith('"') and value.endswith('"'):
            value = value[1:-1]
        pairs.append((key.strip().upper(), value))
    return pairs


def _first_wins(pairs: list[tuple[str, str]]) -> dict[str, str]:
    m: dict[str, str] = {}
    for k, v in pairs:
        m.setdefault(k, v)
    return m


def _uri_query(query: str) -> dict[str, str]:
    params: dict[str, str] = {}
    for part in query.split("&"):
        key, _, value = part.partition("=")
        if key and key.lower() not in params:
            params[key.lower()] = unquote(value, plus=True)
    return params


def _contact_from_pairs(pairs, names: dict[str, str]) -> dict:
    c = _empty_contact()
    first = last = ""
    for key, raw in pairs:
        value = raw.strip()
        f = names.get(key)
        if not value or f is None:
            continue
        if f in ("phones", "emails", "urls"):
            c[f].append(value)
        elif f == "first":
            first = first or value
        elif f == "last":
            last = last or value
        elif not c[f]:
            c[f] = value
    c["name"] = " ".join(p for p in (first, last) if p)
    return c


def _parse_mecard(body: str) -> dict:
    pairs = []
    for key, value in _key_values(body):
        if key == "N" and "," in value:
            last, _, first = value.partition(",")
            pairs += [("FIRST", first), ("N", last)]
        else:
            pairs.append((key, value))
    return _contact_from_pairs(
        pairs,
        {
            "FIRST": "first",
            "N": "last",
            "ORG": "org",
            "TEL": "phones",
            "EMAIL": "emails",
            "URL": "urls",
            "ADR": "address",
            "NOTE": "note",
        },
    )


def _parse_bizcard(body: str) -> dict:
    return _contact_from_pairs(
        _key_values(body),
        {
            "N": "first",
            "X": "last",
            "T": "title",
            "C": "org",
            "B": "phones",
            "M": "phones",
            "E": "emails",
            "A": "address",
        },
    )


def _parse_event(text: str) -> dict:
    unfolded = _FOLD.sub("", text)
    wanted = {
        "SUMMARY": "summary",
        "LOCATION": "location",
        "DTSTART": "start",
        "DTEND": "end",
        "DESCRIPTION": "description",
    }
    event = {v: "" for v in wanted.values()}
    for line in split_lines(unfolded):
        head, sep, value = line.partition(":")
        key = wanted.get(head.split(";")[0].strip().upper())
        if sep and key and not event[key]:
            event[key] = vcard_unescape(value).strip()
    return event


def _parse_sms(rest: str, plus_prefix: bool) -> dict:
    if "?" in rest:
        number, _, query = rest.partition("?")
        message = _uri_query(query).get("body", "")
    else:
        number, _, message = rest.partition(":")
    number = unquote(number).strip().rstrip(";")
    if plus_prefix and number and number[0].isdigit():
        number = "+" + number
    return {"number": number, "message": message}


def _parse_geo(rest: str) -> dict:
    coords, _, query = rest.partition("?")
    lat, _, lng = coords.split(";")[0].partition(",")
    place = _uri_query(query).get("q", "")
    label = re.search(r"\((.*)\)\s*$", place)
    if label:
        place = label.group(1)
    return {"lat": lat.strip(), "lng": lng.split(",")[0].strip(), "place": place.strip()}


def _parse_otpauth(text: str) -> dict:
    rest = text.partition("://")[2]
    rest = rest.partition("#")[0]
    before, _, query = rest.partition("?")
    slash = before.find("/")
    netloc = before if slash < 0 else before[:slash]
    path = "" if slash < 0 else before[slash:]
    params = {k.lower(): v for k, v in parse_qsl(query)}
    label = unquote(path.lstrip("/"))
    issuer, _, account = label.rpartition(":")
    return {
        "type": netloc.upper(),
        "issuer": params.get("issuer") or issuer.strip(),
        "account": account.strip(),
        "secret": params.get("secret", ""),
    }


def _parse_epc(raw: list[str]) -> dict:
    lines = [line.strip() for line in raw] + [""] * 12
    amount = lines[7]
    currency = amount[:3] if len(amount) >= 3 else amount
    if currency and currency.isalpha():
        amount = f"{amount[len(currency) :]} {currency.upper()}"
    return {
        "name": lines[5],
        "iban": lines[6],
        "bic": lines[4],
        "amount": amount.strip(),
        "reference": lines[9] or lines[10],
    }


def _parse_swiss(raw: list[str]) -> dict:
    lines = [line.strip() for line in raw] + [""] * 32
    return {
        "name": lines[5],
        "iban": lines[3],
        "bic": "",
        "amount": " ".join(x for x in (lines[18], lines[19]) if x),
        "reference": lines[28] or lines[29],
    }


def _is_epc(lines: list[str]) -> bool:
    return (
        len(lines) >= 7
        and lines[0].strip() == "BCD"
        and lines[3].strip().upper() in ("SCT", "INST")
    )


def _is_swiss(lines: list[str]) -> bool:
    return len(lines) >= 20 and lines[0].strip() == "SPC" and lines[1].strip().startswith("02")


@dataclass
class ParsedQr:
    kind: str
    fields: dict = dc_field(default_factory=dict)
    format: str = ""

    def str(self, key: str) -> str:
        v = self.fields.get(key)
        return v if isinstance(v, str) else ""

    def list(self, key: str) -> list[str]:
        v = self.fields.get(key)
        return v if isinstance(v, list) else []


def parse_qr_content(text: str | None) -> ParsedQr:
    raw = text or ""
    stripped = raw.strip()
    upper = stripped.upper()
    lines = split_lines(stripped)

    if is_vcard(stripped):
        return ParsedQr("contact", parse_vcard(stripped), "vcard")
    if (rest := _after_prefix(stripped, ["MECARD:"])) is not None:
        return ParsedQr("contact", _parse_mecard(rest), "mecard")
    if (rest := _after_prefix(stripped, ["BIZCARD:"])) is not None:
        return ParsedQr("contact", _parse_bizcard(rest), "bizcard")
    if (rest := _after_prefix(stripped, ["WIFI:"])) is not None:
        f = _first_wins(_key_values(rest))
        security = f.get("T", "").strip()
        is_open = security.upper() == "NOPASS"
        return ParsedQr(
            "wifi",
            {
                "ssid": f.get("S", ""),
                "security": "" if is_open else security,
                "password": "" if is_open else f.get("P", ""),
                "hidden": f.get("H", "").strip().lower() == "true",
            },
            "wifi",
        )
    if upper.startswith("BEGIN:VCALENDAR") or upper.startswith("BEGIN:VEVENT"):
        return ParsedQr("event", _parse_event(stripped), "event")
    if (rest := _after_prefix(stripped, ["mailto:"])) is not None:
        to, _, query = rest.partition("?")
        params = _uri_query(query)
        decoded = unquote(to).strip()
        return ParsedQr(
            "email",
            {
                "to": decoded or params.get("to", ""),
                "subject": params.get("subject", ""),
                "body": params.get("body", ""),
            },
            "mailto",
        )
    if (rest := _after_prefix(stripped, ["MATMSG:"])) is not None:
        f = _first_wins(_key_values(rest))
        return ParsedQr(
            "email",
            {"to": f.get("TO", ""), "subject": f.get("SUB", ""), "body": f.get("BODY", "")},
            "matmsg",
        )
    if (rest := _after_prefix(stripped, ["SMTP:"])) is not None:
        to, _, r1 = rest.partition(":")
        subject, _, body = r1.partition(":")
        return ParsedQr("email", {"to": to, "subject": subject, "body": body}, "smtp")
    if (rest := _after_prefix(stripped, ["SMSTO:", "MMSTO:"])) is not None:
        return ParsedQr(
            "sms",
            _parse_sms(rest, plus_prefix=stripped.startswith("SMSTO")),
            "smsuri" if "?" in rest else "sms",
        )
    if (rest := _after_prefix(stripped, ["SMS:", "MMS:"])) is not None:
        return ParsedQr(
            "sms", _parse_sms(rest, plus_prefix=False), "smsuri" if "?" in rest else "sms"
        )
    if (rest := _after_prefix(stripped, ["tel:"])) is not None:
        return ParsedQr("phone", {"number": unquote(rest.lstrip("/")).strip()}, "tel")
    if (rest := _after_prefix(stripped, ["geo:"])) is not None:
        return ParsedQr("geo", _parse_geo(rest), "geo")
    if upper.startswith("OTPAUTH://"):
        return ParsedQr("otp", _parse_otpauth(stripped), "otpauth")
    scheme, sep, after = stripped.partition(":")
    no_space = not re.search(r"\s", stripped)
    if sep and scheme.lower() in CRYPTO_SCHEMES and no_space:
        address, _, query = after.lstrip("/").partition("?")
        params = {k.lower(): v for k, v in parse_qsl(query)}
        return ParsedQr(
            "crypto",
            {
                "currency": CRYPTO_SCHEMES[scheme.lower()],
                "address": address,
                "amount": params.get("amount", ""),
                "label": params.get("label", ""),
                "message": params.get("message", ""),
            },
            "crypto",
        )
    if _is_epc(lines):
        return ParsedQr("payment", _parse_epc(lines), "epc")
    if _is_swiss(lines):
        return ParsedQr("payment", _parse_swiss(lines), "swiss")
    if (rest := _after_prefix(stripped, ["MEBKM:"])) is not None:
        f = _first_wins(_key_values(rest))
        return ParsedQr("link", {"url": f.get("URL", ""), "title": f.get("TITLE", "")}, "mebkm")
    if (rest := _after_prefix(stripped, ["URLTO:"])) is not None:
        return ParsedQr("link", {"url": rest.strip(), "title": ""}, "urlto")
    if (
        re.fullmatch(r"[a-z][a-z0-9+.\-]*://\S+", stripped, re.I)
        or re.fullmatch(r"www\.\S+", stripped, re.I)
        or (sep and scheme.lower() in _APP_SCHEMES and no_space)
    ):
        return ParsedQr("link", {"url": stripped, "title": ""}, "link")
    return ParsedQr("text", {"text": raw}, "text")


def kind_of(content: str) -> str:
    try:
        return parse_qr_content(content).kind
    except Exception:
        return "text"


def display_name_of(content: str) -> str:
    try:
        p = parse_qr_content(content)
    except Exception:
        return content

    def join(parts, sep):
        return sep.join(x for x in parts if x)

    k = p.kind
    if k == "contact":
        name = p.str("name") or tr("Contact")
    elif k == "wifi":
        name = p.str("ssid")
    elif k == "event":
        name = p.str("summary") or tr("Event")
    elif k == "email":
        name = p.str("to")
    elif k in ("sms", "phone"):
        name = p.str("number")
    elif k == "geo":
        name = p.str("place") or join([p.str("lat"), p.str("lng")], ",")
    elif k == "otp":
        name = join([p.str("issuer"), p.str("account")], " · ")
    elif k == "crypto":
        name = p.str("label") or p.str("address")
    elif k == "payment":
        name = p.str("name") or p.str("iban")
    elif k == "link":
        name = p.str("title") or p.str("url")
    else:
        name = ""
    return name or content


# ---------------------------------------------------------------------------
# Editing (qr_edit.dart)
# ---------------------------------------------------------------------------


class QrEditError(Exception):
    """Why an edited value can't be written; the message is translated."""


_REQUIRED = {
    "contact": {"name"},
    "wifi": {"ssid"},
    "email": {"to"},
    "sms": {"number"},
    "phone": {"number"},
    "geo": {"lat", "lng"},
    "otp": {"secret"},
    "crypto": {"address"},
    "payment": {"name", "iban"},
    "link": {"url"},
    "text": {"text"},
}


def _split_name(name: str) -> tuple[str, str]:
    words = name.split()
    if len(words) < 2:
        return name, ""
    return " ".join(words[:-1]), words[-1]


def _plain_head(head: str) -> str:
    def keep(p: str) -> bool:
        u = p.strip().upper()
        return not (
            u.startswith("ENCODING=") or u.startswith("CHARSET=") or u == "QUOTED-PRINTABLE"
        )

    return ";".join(p for p in head.split(";") if keep(p))


class _Lines:
    def __init__(self, text: str, end: str):
        self.lines = split_lines(_FOLD.sub("", text))
        self.end = end

    @staticmethod
    def name_of(line: str) -> str:
        return line.partition(":")[0].split(";")[0].split(".")[-1].strip().upper()

    def find(self, prop: str, n: int = 0) -> int:
        seen = 0
        for i, line in enumerate(self.lines):
            _, sep, value = line.partition(":")
            if not sep or self.name_of(line) != prop or not value.strip():
                continue
            if seen == n:
                return i
            seen += 1
        return -1

    def put(self, prop: str, value: str, n: int = 0, head: str | None = None) -> None:
        i = self.find(prop, n)
        if not value:
            if i >= 0:
                del self.lines[i]
            return
        if i >= 0:
            h = head if head is not None else _plain_head(self.lines[i].partition(":")[0])
            self.lines[i] = f"{h}:{value}"
            return
        at = -1
        for j in range(len(self.lines) - 1, -1, -1):
            if self.lines[j].strip().upper() == self.end:
                at = j
                break
        self.lines.insert(len(self.lines) if at < 0 else at, f"{head or prop}:{value}")

    def value_of(self, i: int) -> str:
        return "" if i < 0 else self.lines[i].partition(":")[2]

    def head_of(self, i: int) -> str:
        return "" if i < 0 else self.lines[i].partition(":")[0]

    def __str__(self) -> str:
        return "\r\n".join(self.lines)


def _edit_vcard(text: str, key: str, value: str, index: int) -> str:
    v = _Lines(text, "END:VCARD")
    if key == "name":
        first, last = _split_name(value)
        v.put("FN", vcard_escape(value))
        v.put("N", f"{vcard_escape(last)};{vcard_escape(first)};;;")
    elif key == "org":
        v.put("ORG", vcard_escape(value))
    elif key == "title":
        v.put("TITLE", vcard_escape(value))
    elif key == "note":
        v.put("NOTE", vcard_escape(value))
    elif key == "address":
        v.put("ADR", f";;{vcard_escape(value)};;;;" if value else "")
    elif key == "phones":
        v.put("TEL", vcard_escape(value), n=index)
    elif key == "emails":
        v.put("EMAIL", vcard_escape(value), n=index)
    elif key == "urls":
        v.put("URL", value, n=index)
    return str(v)


def _edit_event(text: str, key: str, value: str) -> str:
    v = _Lines(text, "END:VEVENT")
    prop = {
        "summary": "SUMMARY",
        "location": "LOCATION",
        "description": "DESCRIPTION",
        "start": "DTSTART",
        "end": "DTEND",
    }[key]
    if prop not in ("DTSTART", "DTEND"):
        v.put(prop, vcard_escape(value))
        return str(v)
    if not value:
        v.put(prop, "")
        return str(v)
    m = re.fullmatch(r"(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T]+(\d{1,2}):(\d{2}))?", value)
    month = int(m[2]) if m else 0
    day = int(m[3]) if m else 0
    hour = int(m[4]) if m and m[4] else 0
    minute = int(m[5]) if m and m[5] else 0
    if not m or not 1 <= month <= 12 or not 1 <= day <= 31 or hour > 23 or minute > 59:
        raise QrEditError(tr("Please enter a date like 2026-01-31 or 2026-01-31 09:30."))
    date = f"{m[1]}{m[2].zfill(2)}{m[3].zfill(2)}"
    i = v.find(prop)
    utc = v.value_of(i).strip().upper().endswith("Z")
    params = [
        p
        for p in (prop if i < 0 else _plain_head(v.head_of(i))).split(";")
        if p.strip().upper() != "VALUE=DATE"
    ]
    if m[4] is None:
        params.append("VALUE=DATE")
        v.put(prop, date, head=";".join(params))
    else:
        v.put(
            prop,
            f"{date}T{m[4].zfill(2)}{m[5].zfill(2)}00{'Z' if utc else ''}",
            head=";".join(params),
        )
    return str(v)


def _kv_escape(v: str) -> str:
    return re.sub(r'[\\;,:"]', lambda m: "\\" + m.group(0), v)


class _KeyValues:
    def __init__(self, body: str):
        self.parts = vcard_split(body)

    @staticmethod
    def key_of(part: str) -> str:
        return part.partition(":")[0].strip().upper()

    def find(self, keys: set[str], n: int = 0) -> int:
        seen = 0
        for i, part in enumerate(self.parts):
            _, sep, value = part.partition(":")
            if not sep or self.key_of(part) not in keys or not value:
                continue
            if seen == n:
                return i
            seen += 1
        return -1

    def put(self, key, value, n=0, alternatives=frozenset(), raw=False) -> None:
        i = self.find({key, *alternatives}, n)
        if not value:
            if i >= 0:
                del self.parts[i]
            return
        escaped = value if raw else _kv_escape(value)
        if i >= 0:
            self.parts[i] = f"{self.parts[i].partition(':')[0]}:{escaped}"
            return
        at = len(self.parts)
        while at > 0 and not self.parts[at - 1].strip():
            at -= 1
        self.parts.insert(at, f"{key}:{escaped}")

    def get(self, key: str) -> str:
        i = self.find({key})
        return "" if i < 0 else self.parts[i].partition(":")[2]

    def __str__(self) -> str:
        return ";".join(self.parts)


def _edit_mecard(body: str, key: str, value: str, index: int) -> str:
    kv = _KeyValues(body)
    if key == "name":
        first, last = _split_name(value)
        kv.put(
            "N",
            _kv_escape(first) if not last else f"{_kv_escape(last)},{_kv_escape(first)}",
            raw=True,
        )
    elif key == "phones":
        kv.put("TEL", value, n=index)
    elif key == "emails":
        kv.put("EMAIL", value, n=index)
    elif key == "urls":
        kv.put("URL", value, n=index)
    else:
        kv.put({"org": "ORG", "title": "TITLE", "address": "ADR", "note": "NOTE"}[key], value)
    return str(kv)


def _edit_bizcard(body: str, key: str, value: str, index: int) -> str:
    kv = _KeyValues(body)
    if key == "name":
        first, last = _split_name(value)
        kv.put("N", first)
        kv.put("X", last)
    elif key == "phones":
        kv.put("B", value, n=index, alternatives={"M"})
    elif key == "emails":
        kv.put("E", value, n=index)
    else:
        kv.put({"org": "C", "title": "T", "address": "A"}[key], value)
    return str(kv)


def _edit_wifi(body: str, key: str, value: str) -> str:
    kv = _KeyValues(body)
    is_open = kv.get("T").upper() == "NOPASS" or not kv.get("T")
    if key == "ssid":
        kv.put("S", value)
    elif key == "password":
        if not value:
            kv.put("T", "nopass")
            kv.put("P", "")
        else:
            if is_open:
                kv.put("T", "WPA")
            kv.put("P", value)
    elif key == "security":
        if not value or value.upper() == "NOPASS":
            kv.put("T", "nopass")
            kv.put("P", "")
        else:
            kv.put("T", value)
    elif key == "hidden":
        kv.put("H", "true" if value == "true" else "")
    return str(kv)


class _Query:
    def __init__(self, query: str):
        self.pairs = [p for p in query.split("&") if p]

    def _find(self, name: str) -> int:
        for i, p in enumerate(self.pairs):
            if p.partition("=")[0].lower() == name.lower():
                return i
        return -1

    def has(self, name: str) -> bool:
        return self._find(name) >= 0

    def put(self, name: str, value: str) -> None:
        i = self._find(name)
        if not value:
            if i >= 0:
                del self.pairs[i]
            return
        pair = f"{self.pairs[i].partition('=')[0] if i >= 0 else name}={quote(value)}"
        if i >= 0:
            self.pairs[i] = pair
        else:
            self.pairs.append(pair)

    def __str__(self) -> str:
        return "" if not self.pairs else "?" + "&".join(self.pairs)


def _edit_mailto(text: str, key: str, value: str) -> str:
    to, _, query = text[7:].partition("?")
    q = _Query(query)
    address = to
    if key == "to":
        if not unquote(to).strip() and q.has("to"):
            q.put("to", value)
        else:
            address = value
    else:
        q.put(key, value)
    return f"{text[:7]}{address}{q}"


def _edit_sms_uri(text: str, key: str, value: str) -> str:
    head, _, rest = text.partition(":")
    number, _, query = rest.partition("?")
    q = _Query(query)
    if key == "number":
        return f"{head}:{value}{q}"
    q.put("body", value)
    return f"{head}:{number}{q}"


def _check_number(value: str) -> None:
    if value:
        try:
            float(value)
        except ValueError:
            raise QrEditError(tr("Please enter a number.")) from None


def _edit_geo(text: str, key: str, value: str) -> str:
    coords, _, query = text[4:].partition("?")
    main, semi, extra = coords.partition(";")
    q = _Query(query)
    parts = main.split(",") + ["", ""]
    count = max(2, min(3, len(main.split(","))))
    if key == "lat":
        _check_number(value)
        parts[0] = value
    elif key == "lng":
        _check_number(value)
        parts[1] = value
    elif key == "place":
        q.put("q", value)
    return f"{text[:4]}{','.join(parts[:count])}{semi}{extra}{q}"


def _edit_otpauth(text: str, key: str, value: str) -> str:
    before_fragment, hash_, fragment = text.partition("#")
    head, _, query = before_fragment.partition("?")
    slash = head.find("/", len("otpauth://"))
    base = head if slash < 0 else head[:slash]
    label = "" if slash < 0 else unquote(head[slash + 1 :])
    issuer, colon, account = label.rpartition(":")
    q = _Query(query)
    if key == "issuer":
        if colon:
            issuer = value
        if q.has("issuer") or not colon:
            q.put("issuer", value)
    elif key == "account":
        account = value
    elif key == "secret":
        q.put("secret", value.replace(" ", "").upper())
    new_label = (
        f"{quote(issuer.strip())}:{quote(account.strip())}"
        if colon and issuer.strip()
        else quote(account.strip())
    )
    return f"{base}/{new_label}{q}{hash_}{fragment}"


def _edit_crypto(text: str, key: str, value: str) -> str:
    scheme, _, after = text.partition(":")
    rest = after.lstrip("/")
    slashes = after[: len(after) - len(rest)]
    address, _, query = rest.partition("?")
    q = _Query(query)
    if key == "address":
        address = value
    elif key == "amount":
        _check_number(value)
        q.put("amount", value)
    else:
        q.put(key, value)
    return f"{scheme}:{slashes}{address}{q}"


def _edit_payment_lines(
    text, key, value, field_lines, amount_line, currency_line, reference_lines
) -> str:
    newline = "\r\n" if "\r\n" in text else "\n"
    lines = split_lines(text)

    def set_(i: int, v: str) -> None:
        while len(lines) <= i:
            lines.append("")
        lines[i] = v

    def at(i: int) -> str:
        return lines[i].strip() if i < len(lines) else ""

    if key == "amount":
        if not value:
            set_(amount_line, "")
        else:
            m = re.fullmatch(r"([A-Za-z]{3})?\s*(\d+(?:[.,]\d{1,2})?)\s*([A-Za-z]{3})?", value)
            if not m:
                raise QrEditError(tr("Please enter an amount like 12.50 EUR."))
            if currency_line is not None:
                old = at(currency_line)
            else:
                mm = re.match(r"[A-Za-z]{3}", at(amount_line))
                old = mm.group(0) if mm else ""
            currency = (m[1] or m[3] or old or "EUR").upper()
            amount = m[2].replace(",", ".")
            if currency_line is not None:
                set_(amount_line, amount)
                set_(currency_line, currency)
            else:
                set_(amount_line, f"{currency}{amount}")
    elif key == "reference":
        structured, free = reference_lines
        set_(structured if at(structured) else free, value)
    elif key == "iban":
        set_(field_lines["iban"], value.replace(" ", "").upper())
    else:
        set_(field_lines[key], value)
    return newline.join(lines)


def edit_qr_content(content: str, key: str, value: str, index: int = 0) -> str:
    """content with field key (item index of a list field) set to value."""
    q = parse_qr_content(content)
    if q.kind != "text":
        value = value.strip()
    if not value and key in _REQUIRED.get(q.kind, set()):
        raise QrEditError(tr("This field cannot be empty."))
    text = content.strip()
    f = q.format
    if f == "vcard":
        return _edit_vcard(text, key, value, index)
    if f == "mecard":
        return text[:7] + _edit_mecard(text[7:], key, value, index)
    if f == "bizcard":
        return text[:8] + _edit_bizcard(text[8:], key, value, index)
    if f == "wifi":
        return text[:5] + _edit_wifi(text[5:], key, value)
    if f == "event":
        return _edit_event(text, key, value)
    if f == "mailto":
        return _edit_mailto(text, key, value)
    if f == "matmsg":
        kv = _KeyValues(text[7:])
        kv.put({"to": "TO", "subject": "SUB", "body": "BODY"}[key], value)
        return text[:7] + str(kv)
    if f == "smtp":
        fl = {**q.fields, key: value}
        return f"{text[:5]}{fl['to']}:{fl['subject']}:{fl['body']}"
    if f == "sms":
        fl = {**q.fields, key: value}
        head = text.partition(":")[0]
        return f"{head}:{fl['number']}:{fl['message']}"
    if f == "smsuri":
        return _edit_sms_uri(text, key, value)
    if f == "tel":
        return text[:4] + value
    if f == "geo":
        return _edit_geo(text, key, value)
    if f == "otpauth":
        return _edit_otpauth(text, key, value)
    if f == "crypto":
        return _edit_crypto(text, key, value)
    if f == "epc":
        return _edit_payment_lines(
            text, key, value, {"bic": 4, "name": 5, "iban": 6}, 7, None, (9, 10)
        )
    if f == "swiss":
        return _edit_payment_lines(
            text,
            key,
            value,
            {"iban": _SWISS_LINES["iban"], "name": _SWISS_LINES["name"]},
            _SWISS_LINES["amount"],
            _SWISS_LINES["currency"],
            (28, 29),
        )
    if f == "mebkm":
        kv = _KeyValues(text[6:])
        kv.put({"url": "URL", "title": "TITLE"}[key], value)
        return text[:6] + str(kv)
    if f == "urlto":
        return text[:6] + value
    return value


# ---------------------------------------------------------------------------
# Builders for the creator
# ---------------------------------------------------------------------------


def build_otpauth(issuer: str, account: str, secret: str) -> str:
    i, a = issuer.strip(), account.strip()
    label = quote(a) if not i else f"{quote(i)}:{quote(a)}"
    params = [f"secret={quote(secret.replace(' ', '').upper())}"]
    if i:
        params.append(f"issuer={quote(i)}")
    return f"otpauth://totp/{label}?{'&'.join(params)}"


def build_crypto_uri(
    scheme: str, address: str, amount: str = "", label: str = "", message: str = ""
) -> str:
    params = [
        f"{k}={quote(v.strip())}"
        for k, v in (("amount", amount), ("label", label), ("message", message))
        if v.strip()
    ]
    return f"{scheme}:{address.strip()}" + (f"?{'&'.join(params)}" if params else "")


def build_epc(name: str, iban: str, bic: str = "", amount: str = "", reference: str = "") -> str:
    a = amount.strip().replace(",", ".")
    return "\n".join(
        [
            "BCD",
            "002",
            "1",
            "SCT",
            bic.strip(),
            name.strip(),
            iban.replace(" ", "").upper(),
            f"EUR{a}" if a else "",
            "",
            "",
            reference.strip(),
        ]
    )


# ---------------------------------------------------------------------------
# Opening
# ---------------------------------------------------------------------------


def open_target_of(content: str) -> str | None:
    """What opening a QR launches on a computer, or None (desktop rules)."""
    try:
        q = parse_qr_content(content)
    except Exception:
        return None
    text = content.strip()
    k = q.kind
    if k == "link":
        url = q.str("url")
        return url if re.match(r"[a-z][a-z0-9+.\-]*:", url, re.I) else f"https://{url}"
    if k == "phone":
        return "tel:" + q.str("number").replace(" ", "")
    if k == "sms":
        msg = q.str("message")
        return (
            "sms:"
            + q.str("number").replace(" ", "")
            + (f"?body={_urlquote(msg, safe='')}" if msg else "")
        )
    if k == "email":
        params = [f"{n}={_urlquote(q.str(n), safe='')}" for n in ("subject", "body") if q.str(n)]
        return f"mailto:{q.str('to')}" + (f"?{'&'.join(params)}" if params else "")
    if k == "geo":
        lat, lng = q.str("lat"), q.str("lng")
        try:
            float(lat), float(lng)
        except ValueError:
            return None
        return "https://www.google.com/maps/search/?" + urlencode(
            {"api": "1", "query": f"{lat},{lng}"}
        )
    if k in ("otp", "crypto"):
        return text
    return None


def can_open(content: str) -> bool:
    return kind_of(content) in ("contact", "event") or open_target_of(content) is not None


# ---------------------------------------------------------------------------
# Detail rows (detail_rows.dart)
# ---------------------------------------------------------------------------

KIND_ICONS = {
    "contact": "👤",
    "wifi": "📶",
    "event": "📅",
    "email": "✉",
    "sms": "💬",
    "phone": "📞",
    "geo": "🧭",
    "otp": "🔑",
    "crypto": "₿",
    "payment": "🏦",
    "link": "🔗",
    "text": "📝",
}


@dataclass
class DetailRow:
    value: str
    label: str
    field: str = ""
    index: int = 0
    edit_value: str | None = None
    editor: str = "text"  # text | multiline | choice | none
    choices: list[tuple[str, str]] = dc_field(default_factory=list)
    hint: str | None = None

    def __post_init__(self):
        if self.edit_value is None:
            self.edit_value = self.value

    @property
    def editable(self) -> bool:
        return self.editor != "none" and bool(self.field)


def qr_detail_rows(q: ParsedQr) -> list[DetailRow]:
    R = DetailRow
    date_hint = "2026-01-31 09:30"
    k = q.kind
    if k == "contact":
        rows = [
            R(q.str("name"), tr("Full name"), "name"),
            R(q.str("org"), tr("Organization"), "org"),
            R(q.str("title"), tr("Job title"), "title"),
            *[R(v, tr("Phone number"), "phones", i) for i, v in enumerate(q.list("phones"))],
            *[R(v, tr("Email address"), "emails", i) for i, v in enumerate(q.list("emails"))],
            *[R(v, tr("Website"), "urls", i) for i, v in enumerate(q.list("urls"))],
            R(q.str("address"), tr("Address"), "address"),
            R(q.str("note"), tr("Note"), "note", editor="multiline"),
        ]
    elif k == "wifi":
        protos = list(dict.fromkeys(["WPA", "WPA2", "WPA3", "WEP", q.str("security")]))
        rows = [
            R(q.str("ssid"), tr("Network name"), "ssid"),
            R(
                q.str("security"),
                tr("Protocol"),
                "security",
                editor="choice",
                choices=[(p, p) for p in protos if p] + [("nopass", tr("No password"))],
            ),
            R(
                q.str("password") or tr("No password"),
                tr("Password"),
                "password",
                edit_value=q.str("password"),
            ),
            R(
                tr("Yes") if q.fields.get("hidden") is True else "",
                tr("Hidden network"),
                "hidden",
                edit_value="true",
                editor="choice",
                choices=[("true", tr("Yes")), ("false", tr("No"))],
            ),
        ]
    elif k == "event":
        rows = [
            R(q.str("summary"), tr("Event name"), "summary"),
            R(q.str("location"), tr("Location name"), "location"),
            R(
                format_ics_datetime(q.str("start")),
                tr("Start time"),
                "start",
                edit_value=ics_edit_value(q.str("start")),
                hint=date_hint,
            ),
            R(
                format_ics_datetime(q.str("end")),
                tr("End time"),
                "end",
                edit_value=ics_edit_value(q.str("end")),
                hint=date_hint,
            ),
            R(q.str("description"), tr("Description"), "description", editor="multiline"),
        ]
    elif k == "email":
        rows = [
            R(q.str("to"), tr("Receiver's address"), "to"),
            R(q.str("subject"), tr("Subject"), "subject"),
            R(q.str("body"), tr("Body"), "body", editor="multiline"),
        ]
    elif k == "sms":
        rows = [
            R(q.str("number"), tr("Receiver's phone number"), "number"),
            R(q.str("message"), tr("Preset message"), "message", editor="multiline"),
        ]
    elif k == "phone":
        rows = [R(q.str("number"), tr("Phone number"), "number")]
    elif k == "geo":
        rows = [
            R(q.str("lat"), tr("Latitude"), "lat"),
            R(q.str("lng"), tr("Longitude"), "lng"),
            R(q.str("place"), tr("Location name"), "place"),
        ]
    elif k == "otp":
        rows = [
            R(q.str("issuer"), tr("Issuer"), "issuer"),
            R(q.str("account"), tr("Account"), "account"),
            R(q.str("secret"), tr("Secret key"), "secret"),
        ]
    elif k == "crypto":
        rows = [
            R(
                q.str("address"),
                tr("{currency} address", {"currency": q.str("currency")}),
                "address",
            ),
            R(q.str("amount"), tr("Amount"), "amount"),
            R(q.str("label"), tr("Recipient"), "label"),
            R(q.str("message"), tr("Note"), "message"),
        ]
    elif k == "payment":
        rows = [
            R(q.str("name"), tr("Recipient"), "name"),
            R(q.str("iban"), "IBAN", "iban"),
            R(q.str("bic"), "BIC", "bic"),
            R(q.str("amount"), tr("Amount"), "amount", hint="12.50 EUR"),
            R(q.str("reference"), tr("Reference"), "reference"),
        ]
    elif k == "link":
        rows = [
            R(q.str("title"), tr("Title"), "title"),
            R(q.str("url"), tr("Content"), "url"),
        ]
    else:
        rows = [R(q.str("text"), tr("Content"), "text", editor="multiline")]
    return [r for r in rows if r.value]

"""What the creator holds and the content it builds (CreateForm in create.dart)."""

from __future__ import annotations

import re
from dataclasses import dataclass, field

from .content import CRYPTO_SCHEMES, build_crypto_uri, build_epc, build_otpauth, build_vcard, quote
from .i18n import tr

QR_TYPES = [
    "Text/URL",
    "WIFI",
    "Email",
    "Phone",
    "Location",
    "SMS",
    "Event",
    "Contact",
    "2FA",
    "Crypto",
    "Payment",
]

WIFI_PROTOCOLS = ["WPA2", "WPA", "WEP", "No password"]


def qr_type_label(t: str) -> str:
    return {
        "WIFI": tr("WIFI"),
        "Email": tr("Email"),
        "Phone": tr("Phone"),
        "Location": tr("Location"),
        "SMS": tr("SMS"),
        "Event": tr("Event"),
        "Contact": tr("Contact"),
        "2FA": tr("Two-factor (2FA)"),
        "Crypto": tr("Crypto"),
        "Payment": tr("Bank payment (SEPA)"),
    }.get(t, tr("Text/URL"))


@dataclass
class FieldSpec:
    key: str
    label: str
    kind: str = "input"  # input | multiline | select | switch
    placeholder: str = ""
    choices: list[tuple[str, str]] = field(default_factory=list)
    when: str | None = None  # another key that must be truthy / not "No password"


def fields_for(t: str) -> list[FieldSpec]:
    """The fields the creator shows for a type, in the Flutter app's order."""
    F = FieldSpec
    if t == "WIFI":
        return [
            F("wifi_name", tr("Network name"), placeholder=tr("Enter network name")),
            F(
                "wifi_protocol",
                tr("WIFI security protocol"),
                "select",
                choices=[
                    (p, tr("No password") if p == "No password" else p) for p in WIFI_PROTOCOLS
                ],
            ),
            F(
                "wifi_password",
                tr("WIFI password"),
                placeholder=tr("Enter network password"),
                when="wifi_protocol",
            ),
        ]
    if t == "Email":
        return [
            F("email_address", tr("Address"), placeholder=tr("Enter address")),
            F("email_advanced", tr("Advanced options"), "switch"),
            F(
                "email_subject",
                tr("Subject"),
                placeholder=tr("Enter subject"),
                when="email_advanced",
            ),
            F(
                "email_body",
                tr("Body"),
                "multiline",
                placeholder=tr("Enter body"),
                when="email_advanced",
            ),
        ]
    if t == "Phone":
        return [
            F("phone_prefix", "+", placeholder="34"),
            F("phone_number", tr("Phone number"), placeholder=tr("Enter phone number")),
        ]
    if t == "SMS":
        return [
            F("sms_prefix", "+", placeholder="34"),
            F("sms_number", tr("Phone number"), placeholder=tr("Enter phone number")),
            F("sms_message", tr("Message"), "multiline", placeholder=tr("Enter message")),
        ]
    if t == "Location":
        return [
            F("lat", tr("Latitude"), placeholder="43.2630"),
            F("lng", tr("Longitude"), placeholder="-2.9350"),
        ]
    if t == "Event":
        return [
            F("event_title", tr("Event title"), placeholder=tr("Event title")),
            F("event_location", tr("Location"), placeholder=tr("Location name")),
            F("event_start_date", tr("Date period") + " (1/2)", placeholder="2026-01-31"),
            F("event_end_date", tr("Date period") + " (2/2)", placeholder="2026-01-31"),
            F("event_start_time", tr("Start time"), placeholder="09:30"),
            F("event_end_time", tr("End time"), placeholder="10:30"),
        ]
    if t == "Contact":
        return [
            F("c_first", tr("First name"), placeholder=tr("First name")),
            F("c_last", tr("Last name"), placeholder=tr("Last name")),
            F("c_org", tr("Organization (optional)"), placeholder=tr("Organization (optional)")),
            F("c_job", tr("Job title (optional)"), placeholder=tr("Job title (optional)")),
            F("c_prefix", "+", placeholder="34"),
            F("c_phone", tr("Phone number (optional)"), placeholder=tr("Phone number (optional)")),
            F(
                "c_email",
                tr("Email address (optional)"),
                placeholder=tr("Email address (optional)"),
            ),
            F("c_website", tr("Website (optional)"), placeholder=tr("Website (optional)")),
            F("c_street", tr("Street (optional)"), placeholder=tr("Street (optional)")),
            F("c_city", tr("City (optional)"), placeholder=tr("City (optional)")),
            F("c_postal", tr("Postal code (optional)"), placeholder=tr("Postal code (optional)")),
            F("c_country", tr("Country (optional)"), placeholder=tr("Country (optional)")),
        ]
    if t == "2FA":
        return [
            F("otp_issuer", tr("Issuer (optional)"), placeholder=tr("Issuer (optional)")),
            F("otp_account", tr("Account"), placeholder=tr("Account")),
            F("otp_secret", tr("Secret key"), placeholder=tr("Secret key")),
        ]
    if t == "Crypto":
        return [
            F("crypto_scheme", tr("Currency"), "select", choices=list(CRYPTO_SCHEMES.items())),
            F("crypto_address", tr("Wallet address"), placeholder=tr("Wallet address")),
            F("crypto_amount", tr("Amount (optional)"), placeholder="0.001"),
            F("crypto_label", tr("Recipient (optional)"), placeholder=tr("Recipient (optional)")),
        ]
    if t == "Payment":
        return [
            F("pay_name", tr("Recipient"), placeholder=tr("Recipient")),
            F("pay_iban", "IBAN", placeholder="ES91 2100 0418 4502 0005 1332"),
            F("pay_bic", tr("BIC (optional)"), placeholder=tr("BIC (optional)")),
            F("pay_amount", tr("Amount (optional)"), placeholder="12.50"),
            F("pay_reference", tr("Reference (optional)"), placeholder=tr("Reference (optional)")),
        ]
    return [F("url", tr("Content"), "multiline", placeholder=tr("Enter URL or text here"))]


DEFAULTS = {"wifi_protocol": "WPA2", "crypto_scheme": "bitcoin", "email_advanced": False}

_DATE = re.compile(r"^(\d{4})-(\d{1,2})-(\d{1,2})$")
_TIME = re.compile(r"^(\d{1,2}):(\d{2})$")


def _ymd(s: str) -> str | None:
    m = _DATE.match(s.strip())
    if not m or not 1 <= int(m[2]) <= 12 or not 1 <= int(m[3]) <= 31:
        return None
    return f"{m[1]}{m[2].zfill(2)}{m[3].zfill(2)}"


def _hms(s: str) -> str | None:
    m = _TIME.match(s.strip())
    if not m or int(m[1]) > 23 or int(m[2]) > 59:
        return None
    return f"{m[1].zfill(2)}{m[2]}00"


@dataclass
class CreateForm:
    type: str = "Text/URL"
    values: dict = field(default_factory=lambda: dict(DEFAULTS))
    tag: str = ""
    error_correction: str = "M (15%)"
    fill: str = "#000000"
    back: str = "#ffffff"
    logo_path: str = ""

    def v(self, key: str) -> str:
        val = self.values.get(key, "")
        return val if isinstance(val, str) else ""

    def set_type(self, t: str) -> None:
        self.type = t
        self.values = dict(DEFAULTS)

    def visible(self, spec: FieldSpec) -> bool:
        if spec.when is None:
            return True
        val = self.values.get(spec.when)
        if spec.when == "wifi_protocol":
            return val != "No password"
        return bool(val)

    def build_content(self) -> str:
        v, t = self.v, self.type
        if t == "WIFI":
            proto = self.values.get("wifi_protocol", "WPA2")
            if proto != "No password":
                return f"WIFI:S:{v('wifi_name')};T:{proto};P:{v('wifi_password')};;"
            return f"WIFI:S:{v('wifi_name')};T:nopass;;"
        if t == "Email":
            if not self.values.get("email_advanced"):
                return f"mailto:{v('email_address')}"
            params = "&".join(
                p
                for p in (
                    f"subject={quote(v('email_subject'))}" if v("email_subject") else "",
                    f"body={quote(v('email_body'))}" if v("email_body") else "",
                )
                if p
            )
            return f"mailto:{v('email_address')}" + (f"?{params}" if params else "")
        if t == "Phone":
            return f"tel:+{v('phone_prefix')}{v('phone_number')}"
        if t == "SMS":
            return f"SMSTO:{v('sms_prefix')}{v('sms_number')}:{v('sms_message')}"
        if t == "Location":
            return f"geo:{v('lat')},{v('lng')}"
        if t == "Contact":
            phone = ""
            if v("c_phone").strip():
                prefix = v("c_prefix").strip()
                phone = f"+{prefix}{v('c_phone').strip()}" if prefix else v("c_phone").strip()
            return build_vcard(
                first=v("c_first"),
                last=v("c_last"),
                org=v("c_org"),
                job_title=v("c_job"),
                phone=phone,
                email=v("c_email"),
                website=v("c_website"),
                street=v("c_street"),
                city=v("c_city"),
                postal=v("c_postal"),
                country=v("c_country"),
            )
        if t == "Event":
            head = (
                "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\n"
                f"SUMMARY:{v('event_title')}\r\nLOCATION:{v('event_location')}\r\n"
            )
            sd, ed = _ymd(v("event_start_date")), _ymd(v("event_end_date"))
            st, et = _hms(v("event_start_time")), _hms(v("event_end_time"))
            if sd and ed and st and et:
                return f"{head}DTSTART:{sd}T{st}\r\nDTEND:{ed}T{et}\r\nEND:VEVENT\r\nEND:VCALENDAR"
            return f"{head}END:VEVENT\r\nEND:VCALENDAR"
        if t == "2FA":
            return build_otpauth(v("otp_issuer"), v("otp_account"), v("otp_secret"))
        if t == "Crypto":
            return build_crypto_uri(
                self.values.get("crypto_scheme", "bitcoin"),
                v("crypto_address"),
                amount=v("crypto_amount"),
                label=v("crypto_label"),
            )
        if t == "Payment":
            return build_epc(
                v("pay_name"),
                v("pay_iban"),
                bic=v("pay_bic"),
                amount=v("pay_amount"),
                reference=v("pay_reference"),
            )
        return v("url")

    @property
    def is_complete(self) -> bool:
        v, t = self.v, self.type
        if t == "WIFI":
            if not v("wifi_name"):
                return False
            return self.values.get("wifi_protocol") == "No password" or bool(v("wifi_password"))
        if t == "Email":
            return bool(v("email_address"))
        if t == "Phone":
            return bool(v("phone_number") and v("phone_prefix"))
        if t == "SMS":
            return bool(v("sms_number") and v("sms_prefix") and v("sms_message"))
        if t == "Location":
            return bool(v("lat") and v("lng"))
        if t == "Contact":
            return bool(v("c_first").strip() or v("c_last").strip())
        if t == "Event":
            return bool(
                v("event_title")
                and v("event_location")
                and _ymd(v("event_start_date"))
                and _ymd(v("event_end_date"))
                and _hms(v("event_start_time"))
                and _hms(v("event_end_time"))
            )
        if t == "2FA":
            return bool(v("otp_account").strip() and v("otp_secret").strip())
        if t == "Crypto":
            amount = v("crypto_amount").strip()
            if not v("crypto_address").strip():
                return False
            if not amount:
                return True
            try:
                float(amount)
                return True
            except ValueError:
                return False
        if t == "Payment":
            return bool(
                v("pay_name").strip()
                and v("pay_iban").strip()
                and re.fullmatch(r"(\d+([.,]\d{1,2})?)?", v("pay_amount").strip())
            )
        return bool(v("url"))

    def reset(self) -> None:
        self.tag = ""
        self.values = dict(DEFAULTS)

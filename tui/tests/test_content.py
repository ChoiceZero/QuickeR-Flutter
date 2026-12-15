"""Ported from test/qr_content_test.dart: same inputs, same expectations."""

import pytest

from quicker_tui.content import (
    build_vcard,
    display_name_of,
    format_ics_datetime,
    parse_qr_content,
    parse_vcard,
    qr_detail_rows,
)

parse = parse_qr_content


@pytest.mark.parametrize(
    "text,ssid,security,password",
    [
        ("WIFI:S:Home;T:WPA;P:secret;;", "Home", "WPA", "secret"),
        ("WIFI:T:WPA;S:Home;P:secret;;", "Home", "WPA", "secret"),
        ("wifi:P:secret;S:Home;T:WPA2;H:false;;", "Home", "WPA2", "secret"),
        (r'WIFI:S:"My\;Net";T:WEP;P:p\:a\\ss;;', "My;Net", "WEP", r"p:a\ss"),
        ("WIFI:T:nopass;S:Open Cafe;;", "Open Cafe", "", ""),
        ("WIFI:S:NoType;P:pw;;", "NoType", "", "pw"),
    ],
)
def test_wifi_in_any_field_order(text, ssid, security, password):
    w = parse(text)
    assert w.kind == "wifi"
    assert [w.str("ssid"), w.str("security"), w.str("password")] == [ssid, security, password]


def test_hidden_wifi_is_flagged():
    assert parse("WIFI:T:WPA;S:Lab;P:x;H:true;;").fields["hidden"] is True


@pytest.mark.parametrize(
    "text,to,subject,body",
    [
        ("mailto:ana@example.com", "ana@example.com", "", ""),
        (
            "MAILTO:ana@example.com?body=Hi%20there&subject=Lunch",
            "ana@example.com",
            "Lunch",
            "Hi there",
        ),
        ("mailto:?to=ana@example.com&subject=C%2B%2B+talk", "ana@example.com", "C++ talk", ""),
        (
            r"MATMSG:TO:ana@example.com;SUB:Lunch;BODY:See you\; at noon;;",
            "ana@example.com",
            "Lunch",
            "See you; at noon",
        ),
        ("SMTP:ana@example.com:Lunch:See you", "ana@example.com", "Lunch", "See you"),
    ],
)
def test_email_formats(text, to, subject, body):
    e = parse(text)
    assert e.kind == "email"
    assert e.fields == {"to": to, "subject": subject, "body": body}


@pytest.mark.parametrize(
    "text,number,message",
    [
        ("SMSTO:34600111222:Hello", "+34600111222", "Hello"),
        ("SMSTO:+34600111222:Hi: there", "+34600111222", "Hi: there"),
        ("smsto:600111222:Hello", "600111222", "Hello"),
        ("SMS:+1555123:Ping", "+1555123", "Ping"),
        ("sms:+1555123?body=Call%20me", "+1555123", "Call me"),
        ("sms:+1555123;?body=Call%20me", "+1555123", "Call me"),
        ("MMSTO:+1555123:Pic", "+1555123", "Pic"),
    ],
)
def test_sms_formats(text, number, message):
    s = parse(text)
    assert s.kind == "sms"
    assert s.fields == {"number": number, "message": message}


def test_phone_in_any_case():
    assert parse("tel:+34600111222").fields == {"number": "+34600111222"}
    assert parse("TEL:+1-555-0100").kind == "phone"
    assert parse("TEL:+1-555-0100").fields == {"number": "+1-555-0100"}


@pytest.mark.parametrize(
    "text,lat,lng,place",
    [
        ("geo:43.26,-2.93", "43.26", "-2.93", ""),
        ("GEO:43.26,-2.93,120", "43.26", "-2.93", ""),
        ("geo:43.26,-2.93?q=Guggenheim+Bilbao", "43.26", "-2.93", "Guggenheim Bilbao"),
        ("geo:0,0?q=43.26,-2.93(Museum)", "0", "0", "Museum"),
        ("geo:43.26,-2.93;u=35", "43.26", "-2.93", ""),
    ],
)
def test_geo_with_altitude_and_labels(text, lat, lng, place):
    g = parse(text)
    assert g.kind == "geo"
    assert g.fields == {"lat": lat, "lng": lng, "place": place}


def test_event_with_parameters_and_folded_lines():
    ics = (
        "BEGIN:VEVENT\r\nUID:42\r\nSUMMARY:Team\r\n  sync\r\n"
        "DTSTART;TZID=Europe/Madrid:20261201T093000\r\nDTEND;VALUE=DATE:20261202\r\n"
        "LOCATION:Room 4\\, floor 2\r\nEND:VEVENT"
    )
    e = parse(ics)
    assert e.kind == "event"
    assert e.str("summary") == "Team sync"
    assert e.str("location") == "Room 4, floor 2"
    assert format_ics_datetime(e.str("start")) == "Day: 2026-12-01 Time: 09:30"
    assert format_ics_datetime(e.str("end")) == "2026-12-02"


def test_quicker_event_without_times():
    e = parse(
        "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Party\r\nLOCATION:Home\r\nEND:VEVENT\r\nEND:VCALENDAR"
    )
    assert [e.kind, e.str("summary"), e.str("location"), e.str("start")] == [
        "event",
        "Party",
        "Home",
        "",
    ]


def test_mecard_contact():
    c = parse(
        r"MECARD:N:Doe,John;TEL:+1555;TEL:+1666;EMAIL:j@x.com;URL:http\://x.com;ADR:1 Main St;;"
    )
    assert c.kind == "contact"
    assert c.str("name") == "John Doe"
    assert c.list("phones") == ["+1555", "+1666"]
    assert c.list("emails") == ["j@x.com"]
    assert c.list("urls") == ["http://x.com"]
    assert c.str("address") == "1 Main St"


def test_bizcard_contact():
    c = parse("BIZCARD:N:Ana;X:Ruiz;T:CTO;C:Acme;B:+3460;E:ana@acme.io;;")
    assert c.kind == "contact"
    assert [c.str("name"), c.str("title"), c.str("org")] == ["Ana Ruiz", "CTO", "Acme"]
    assert c.list("phones") == ["+3460"]
    assert c.list("emails") == ["ana@acme.io"]


def test_two_factor_setup_code():
    o = parse("otpauth://totp/GitHub:alice%40example.com?secret=JBSWY3DP&issuer=GitHub&digits=6")
    assert o.kind == "otp"
    assert [o.str("issuer"), o.str("account"), o.str("secret"), o.str("type")] == [
        "GitHub",
        "alice@example.com",
        "JBSWY3DP",
        "TOTP",
    ]


def test_crypto_payment():
    c = parse(
        "bitcoin:bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh?amount=0.01&label=Shop&message=Order%2042"
    )
    assert c.kind == "crypto"
    assert c.fields == {
        "currency": "Bitcoin",
        "address": "bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh",
        "amount": "0.01",
        "label": "Shop",
        "message": "Order 42",
    }


def test_sepa_payment():
    p = parse("BCD\n002\n1\nSCT\nBPOTBEB1\nRed Cross\nBE72000000001616\nEUR12.50\n\n\nDonation\n")
    assert p.kind == "payment"
    assert [p.str("name"), p.str("iban"), p.str("amount"), p.str("reference")] == [
        "Red Cross",
        "BE72000000001616",
        "12.50 EUR",
        "Donation",
    ]


@pytest.mark.parametrize(
    "text,kind",
    [
        ("https://example.com", "link"),
        ("HTTP://EXAMPLE.COM/A", "link"),
        ("market://details?id=io.github.choicezero", "link"),
        ("www.example.com", "link"),
        ("Visit http://x.com today", "text"),
        ("Dash: see you at 5", "text"),
        ("just some text", "text"),
        ("", "text"),
    ],
)
def test_links_and_text(text, kind):
    assert parse(text).kind == kind


@pytest.mark.parametrize(
    "text",
    [
        "WIFI:",
        "MECARD:",
        "mailto:",
        "SMSTO:",
        "tel:",
        "geo:",
        "BEGIN:VEVENT",
        "otpauth://",
        "bitcoin:",
        "BCD\n\n\nSCT\n\n\n\n",
    ],
)
def test_empty_payloads_still_give_rows(text):
    assert all(r.value for r in qr_detail_rows(parse(text)))


def test_display_names():
    assert display_name_of("otpauth://totp/GitHub:alice?secret=JBSWY3DP") == "GitHub · alice"
    assert display_name_of("https://example.com") == "https://example.com"
    assert display_name_of("MECARD:N:Doe,John;TEL:+1555;;") == "John Doe"


def test_vcard_round_trip_keeps_escaped_fields():
    card = build_vcard(
        first="Ana",
        last="Pérez; Ruiz",
        org="Cafe, Bar & Co",
        job_title="Owner",
        phone="+34 600 000 000",
        email="ana@example.com",
        website="https://example.com",
        street="Main St 1",
        city="Bilbao",
        postal="48001",
        country="Spain",
    )
    c = parse_vcard(card)
    assert c["name"] == "Ana Pérez; Ruiz"
    assert c["org"] == "Cafe, Bar & Co"
    assert c["phones"] == ["+34 600 000 000"]
    assert "Bilbao" in c["address"]

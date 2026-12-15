"""Ported from test/qr_edit_test.dart: editing keeps a code's structure."""

import pytest

from quicker_tui.content import (
    QrEditError,
    build_crypto_uri,
    build_epc,
    build_otpauth,
    display_name_of,
    edit_qr_content,
    ics_edit_value,
    open_target_of,
    parse_qr_content,
)


def edited(content, key, value, index=0):
    before = parse_qr_content(content)
    out = edit_qr_content(content, key, value, index=index)
    after = parse_qr_content(out)
    assert after.kind == before.kind, out
    assert after.format == before.format, out
    return after


def test_mebkm_bookmark():
    q = parse_qr_content("MEBKM:TITLE:QuickeR;URL:https\\://x.dev;;")
    assert [q.kind, q.str("title"), q.str("url")] == ["link", "QuickeR", "https://x.dev"]
    assert display_name_of("MEBKM:TITLE:QuickeR;URL:x.dev;;") == "QuickeR"


def test_urlto_and_app_schemes():
    assert parse_qr_content("URLTO:example.com").str("url") == "example.com"
    for uri in ["magnet:?xt=urn:btih:abc", "spotify:track:123", "whatsapp://send?phone=1"]:
        assert parse_qr_content(uri).kind == "link", uri
    assert parse_qr_content("note: buy milk").kind == "text"


def test_lightning_invoices_are_crypto():
    q = parse_qr_content("lightning:lnbc10u1pabc")
    assert [q.kind, q.str("currency"), q.str("address")] == ["crypto", "Lightning", "lnbc10u1pabc"]


def test_swiss_qr_bill():
    lines = [""] * 32
    lines[0], lines[1], lines[2] = "SPC", "0200", "1"
    lines[3] = "CH4431999123000889012"
    lines[4] = "S"
    lines[5] = "Robert Schneider AG"
    lines[18], lines[19] = "1949.75", "CHF"
    lines[27] = "QRR"
    lines[28] = "210000000003139471430009017"
    lines[30] = "EPD"
    text = "\r\n".join(lines)
    q = parse_qr_content(text)
    assert (q.kind, q.format) == ("payment", "swiss")
    assert q.str("name") == "Robert Schneider AG"
    assert q.str("iban") == "CH4431999123000889012"
    assert q.str("amount") == "1949.75 CHF"
    assert q.str("reference") == "210000000003139471430009017"
    assert edited(text, "amount", "20 EUR").str("amount") == "20 EUR"
    assert edited(text, "name", "Ada").str("name") == "Ada"


VCARD = (
    "BEGIN:VCARD\r\nVERSION:3.0\r\nN:Lovelace;Ada;;;\r\nFN:Ada Lovelace\r\n"
    "ORG:Engines\r\nTEL;TYPE=CELL:+44 1\r\nTEL;TYPE=WORK:+44 2\r\n"
    "EMAIL:ada@example.com\r\nBDAY:1815-12-10\r\nEND:VCARD"
)


def test_vcard_name_phone_and_org():
    assert edited(VCARD, "name", "Augusta King").str("name") == "Augusta King"
    out = edit_qr_content(VCARD, "name", "Augusta King")
    assert "N:King;Augusta;;;" in out
    assert "BDAY:1815-12-10" in out
    assert edited(VCARD, "phones", "+44 3", index=1).list("phones") == ["+44 1", "+44 3"]
    assert "TEL;TYPE=WORK:+44 3" in edit_qr_content(VCARD, "phones", "+44 3", index=1)
    assert edited(VCARD, "org", "Analytical; Ltd").str("org") == "Analytical; Ltd"


def test_emptied_phone_removed_required_name_not():
    assert edited(VCARD, "phones", "", index=0).list("phones") == ["+44 2"]
    with pytest.raises(QrEditError):
        edit_qr_content(VCARD, "name", " ")


def test_vcard_21_quoted_printable_becomes_plain():
    v21 = (
        "BEGIN:VCARD\nVERSION:2.1\nFN;ENCODING=QUOTED-PRINTABLE:Ana=20Ruiz\n"
        "NOTE;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:x\nEND:VCARD"
    )
    out = edit_qr_content(v21, "note", "Café")
    assert "NOTE:Café" in out
    assert parse_qr_content(out).str("note") == "Café"


def test_mecard_and_bizcard_keep_format():
    me = r"MECARD:N:Doe,John;TEL:123;EMAIL:j@d.com;BDAY:19900101;;"
    assert edited(me, "name", "Jane Roe").str("name") == "Jane Roe"
    assert edited(me, "phones", "456").list("phones") == ["456"]
    assert edited(me, "note", "a;b").str("note") == "a;b"
    assert "BDAY:19900101" in edit_qr_content(me, "phones", "456")
    biz = "BIZCARD:N:Sean;X:Owen;T:Engineer;C:Google;B:+12125551212;;"
    assert edited(biz, "name", "Ana Ruiz").str("name") == "Ana Ruiz"
    assert edited(biz, "phones", "+1").list("phones") == ["+1"]
    assert edited(biz, "title", "Boss").str("title") == "Boss"


WIFI = "WIFI:S:Home;T:WPA;P:secret;;"


def test_wifi_fields():
    assert edited(WIFI, "ssid", "My;Net").str("ssid") == "My;Net"
    assert edited(WIFI, "password", "p:w").str("password") == "p:w"
    assert edited(WIFI, "security", "WEP").str("security") == "WEP"
    assert edited(WIFI, "hidden", "true").fields["hidden"] is True


def test_removing_password_opens_network_and_back():
    opened = edit_qr_content(WIFI, "password", "")
    assert opened == "WIFI:S:Home;T:nopass;;"
    closed = parse_qr_content(edit_qr_content(opened, "password", "x"))
    assert [closed.str("security"), closed.str("password")] == ["WPA", "x"]


def test_event_text_and_dates():
    ev = (
        "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Party\r\n"
        "DTSTART:20260131T093000Z\r\nDTEND;VALUE=DATE:20260201\r\n"
        "UID:abc\r\nEND:VEVENT\r\nEND:VCALENDAR"
    )
    assert edited(ev, "summary", "Big, party").str("summary") == "Big, party"
    assert edited(ev, "start", "2026-02-03 18:05").str("start") == "20260203T180500Z"
    out = edit_qr_content(ev, "end", "2026-02-04 10:00")
    assert "DTEND:20260204T100000" in out
    assert "UID:abc" in out
    assert ics_edit_value("20260131T093000Z") == "2026-01-31 09:30"
    assert ics_edit_value("20260201") == "2026-02-01"
    assert "DTSTART;VALUE=DATE:20260301" in edit_qr_content(ev, "start", "2026-03-01")
    with pytest.raises(QrEditError):
        edit_qr_content(ev, "start", "tomorrow")


def test_mailto_keeps_cc():
    m = "mailto:a@b.com?cc=c@d.com&subject=Hi"
    assert (
        edit_qr_content(m, "subject", "Hello there")
        == "mailto:a@b.com?cc=c@d.com&subject=Hello%20there"
    )
    assert edited(m, "body", "x+y").str("body") == "x+y"
    assert edited(m, "to", "z@b.com").str("to") == "z@b.com"


def test_matmsg_and_smtp():
    assert edited("MATMSG:TO:a@b.com;SUB:Hi;BODY:Yo;;", "body", "Hey;you").str("body") == "Hey;you"
    assert edited("SMTP:a@b.com:Hi:Yo", "subject", "Lunch").str("subject") == "Lunch"


def test_sms_in_both_forms():
    assert edited("SMSTO:+34600:Hola", "message", "Adios").str("message") == "Adios"
    assert edited("SMSTO:34600:Hola", "message", "Adios").str("number") == "+34600"
    uri = edited("sms:+1555?body=Hi", "message", "Bye now")
    assert [uri.str("number"), uri.str("message")] == ["+1555", "Bye now"]
    assert edited("sms:+1555?body=Hi", "number", "+1666").str("number") == "+1666"


def test_phone():
    assert edited("tel:+1555", "number", "+1 666").str("number") == "+1 666"


def test_geo_keeps_rest_and_checks_numbers():
    g = "geo:43.03,-2.77;u=35?z=10"
    assert edited(g, "lat", "40.4").str("lat") == "40.4"
    assert edit_qr_content(g, "lng", "-3.7") == "geo:43.03,-3.7;u=35?z=10"
    assert edited(g, "place", "Madrid centre").str("place") == "Madrid centre"
    with pytest.raises(QrEditError):
        edit_qr_content(g, "lat", "north")


def test_otpauth_keeps_parameters():
    otp = "otpauth://totp/ACME:ana@x.com?secret=JBSWY3DP&issuer=ACME&digits=8"
    out = edit_qr_content(otp, "issuer", "Acme Co")
    assert "digits=8" in out
    q = parse_qr_content(out)
    assert [q.str("issuer"), q.str("account")] == ["Acme Co", "ana@x.com"]
    assert edited(otp, "account", "bob").str("account") == "bob"
    assert edited(otp, "secret", "abcd efgh").str("secret") == "ABCDEFGH"


def test_crypto():
    c = "bitcoin:1abc?amount=0.1&label=Ana&r=https://x"
    assert edited(c, "amount", "0.5").str("amount") == "0.5"
    assert "r=https://x" in edit_qr_content(c, "label", "Bob")
    assert edited(c, "address", "1xyz").str("address") == "1xyz"


def test_epc_payment_lines():
    epc = "BCD\n002\n1\nSCT\nBFSWDE33\nRed Cross\nDE12 3456\nEUR12.5\n\n\nThanks"
    assert edited(epc, "amount", "20,75").str("amount") == "20.75 EUR"
    assert edited(epc, "iban", "de99 0000").str("iban") == "DE990000"
    assert edited(epc, "reference", "Gift").str("reference") == "Gift"
    with pytest.raises(QrEditError):
        edit_qr_content(epc, "amount", "lots")


def test_links_and_text():
    assert edit_qr_content("https://a.com", "url", "https://b.com") == "https://b.com"
    assert edited("MEBKM:TITLE:A;URL:a.com;;", "title", "B").str("title") == "B"
    assert edit_qr_content("hello", "text", " two\nlines") == " two\nlines"


def test_new_creator_kinds_read_back():
    otp = parse_qr_content(build_otpauth("ACME Co", "ana", "jbsw y3dp"))
    assert [otp.kind, otp.str("issuer"), otp.str("account"), otp.str("secret")] == [
        "otp",
        "ACME Co",
        "ana",
        "JBSWY3DP",
    ]
    c = parse_qr_content(build_crypto_uri("bitcoin", "1abc", amount="0.2"))
    assert [c.kind, c.str("address"), c.str("amount")] == ["crypto", "1abc", "0.2"]
    p = parse_qr_content(build_epc("Ana", "es91 2100", amount="5,5", reference="Rent"))
    assert [p.kind, p.str("name"), p.str("iban"), p.str("amount"), p.str("reference")] == [
        "payment",
        "Ana",
        "ES912100",
        "5.5 EUR",
        "Rent",
    ]


def test_open_targets_desktop():
    assert open_target_of("www.example.com") == "https://www.example.com"
    assert open_target_of("https://a.com/x?y=1") == "https://a.com/x?y=1"
    assert open_target_of("MEBKM:TITLE:A;URL:a.com;;") == "https://a.com"
    assert open_target_of("tel:+1 555") == "tel:+1555"
    assert open_target_of("SMSTO:+34600:Hola tú") == "sms:+34600?body=Hola%20t%C3%BA"
    assert open_target_of("MATMSG:TO:a@b.com;SUB:Hi there;;") == "mailto:a@b.com?subject=Hi%20there"
    assert "google.com/maps" in open_target_of("geo:1.5,2")
    assert open_target_of("bitcoin:1abc?amount=1") == "bitcoin:1abc?amount=1"


def test_nothing_to_launch():
    assert open_target_of("WIFI:S:x;T:nopass;;") is None
    assert open_target_of("just text") is None
    assert open_target_of("geo:north,south") is None

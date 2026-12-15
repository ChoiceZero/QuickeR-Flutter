"""The library on disk: same layout and cache as the Flutter app."""

import io
import json
import os
import zipfile
from pathlib import Path

import pytest
from PIL import Image

from quicker_tui.creator import CreateForm
from quicker_tui.library import Library, suggested_tag_for
from quicker_tui.qrimage import read_embedded_content, render_qr

FIXTURES = Path(__file__).resolve().parents[2] / "test" / "fixtures"


@pytest.fixture
def lib(tmp_path):
    from quicker_tui.storage import AppPaths

    library = Library(AppPaths(tmp_path / "data"))
    library.load()
    return library


def test_importing_image_without_qr_adds_nothing(lib, tmp_path):
    photo = tmp_path / "photo.png"
    Image.new("RGB", (120, 80), (200, 120, 40)).save(photo)
    assert lib.import_image(photo) is None
    assert lib.entries == []
    assert list(lib.paths.qr_dir.iterdir()) == []


@pytest.mark.skipif(not FIXTURES.is_dir(), reason="fixtures live in the Flutter tree")
def test_importing_qr_image_from_another_app(lib):
    e = lib.import_image(FIXTURES / "python_wifi.png")
    assert e is not None
    assert e.id == "python_wifi"
    assert e.display_name == "Guest Net"
    assert lib.entries == [e]


def test_create_pin_rename_delete_and_cache(lib):
    r = render_qr("https://example.com")
    e = lib.create("Site", r.png, "https://example.com", "#000000", "#ffffff")
    assert e.path == lib.paths.qr_dir / "Site.png"
    # a second code with the same name gets a free one
    assert lib.create("Site", r.png, "x", "#000000", "#ffffff").id == "Site_1"

    lib.toggle_pin(e)
    assert e.pinned and e.path.parent == lib.paths.pinned_dir

    assert lib.rename_problem(e, "") == "empty"
    assert lib.rename_problem(e, "Site") == "unchanged"
    assert lib.rename_problem(e, "a/b") == "invalid"
    assert lib.rename_problem(e, "Site_1") == "taken"
    lib.rename(e, "Home page")
    assert e.path.name == "Home page.png"

    cache = json.loads(lib.paths.index_path.read_text())
    assert cache["pinned_qr_codes/Home page.png"]["content"] == "https://example.com"

    # A fresh library reads the same state back from disk.
    again = Library(lib.paths)
    again.load()
    assert {(x.id, x.pinned) for x in again.entries} == {("Home page", True), ("Site_1", False)}

    lib.delete(e)
    assert not e.path.exists()
    assert [x.id for x in lib.entries] == ["Site_1"]


def test_regenerate_keeps_date_and_converts_to_png(lib, tmp_path):
    jpg = tmp_path / "code.jpg"
    Image.open(io.BytesIO(render_qr("old").png)).convert("RGB").save(jpg)
    e = lib.import_image(jpg)
    assert e is not None and e.ext == ".jpg"
    created = e.created
    lib.regenerate(e, content="new", fill="#1e3a8a")
    assert e.ext == ".png"
    assert not (lib.paths.qr_dir / "code.jpg").exists()
    assert read_embedded_content(e.path.read_bytes()) == "new"
    assert e.fill == "#1e3a8a"
    assert abs(e.created.timestamp() - created.timestamp()) < 1
    assert abs(os.stat(e.path).st_mtime - created.timestamp()) < 1


def test_zip_export_and_import_round_trip(lib, tmp_path):
    for i in range(3):
        lib.create(f"c{i}", render_qr(f"code {i}").png, f"code {i}", "#000000", "#ffffff")
    lib.toggle_pin(lib.entries[0])
    out = tmp_path / "out"
    out.mkdir()
    z = lib.export_zip(out)
    with zipfile.ZipFile(z) as f:
        names = sorted(f.namelist())
    assert len(names) == 3 and any(n.startswith("pinned_qr_codes/") for n in names)

    lib.clear()
    assert lib.entries == []
    with zipfile.ZipFile(z, "a") as f:
        f.writestr("notes.txt", "skip me")
    skipped = lib.import_zip(z)
    assert skipped == ["notes.txt"]
    assert sorted(e.content for e in lib.entries) == ["code 0", "code 1", "code 2"]
    assert sum(e.pinned for e in lib.entries) == 1


def test_search_matches_id_name_and_content(lib):
    e = lib.create(
        "Wifi",
        render_qr("WIFI:S:Home;T:WPA;P:pw;;").png,
        "WIFI:S:Home;T:WPA;P:pw;;",
        "#000000",
        "#ffffff",
    )
    assert e.matches("wifi") and e.matches("home") and e.matches("pw")
    assert not e.matches("nothing")


def test_suggested_tag():
    assert suggested_tag_for("https://www.example.com/a/b") == "example.com"
    assert suggested_tag_for("WIFI:S:Home/Net;T:WPA;P:x;;") == "Home Net"


@pytest.mark.parametrize(
    "type_,values,expected",
    [
        (
            "WIFI",
            {"wifi_name": "Home", "wifi_protocol": "WPA2", "wifi_password": "pw"},
            "WIFI:S:Home;T:WPA2;P:pw;;",
        ),
        ("WIFI", {"wifi_name": "Cafe", "wifi_protocol": "No password"}, "WIFI:S:Cafe;T:nopass;;"),
        ("Email", {"email_address": "a@b.c"}, "mailto:a@b.c"),
        (
            "Email",
            {"email_address": "a@b.c", "email_advanced": True, "email_subject": "Hi there"},
            "mailto:a@b.c?subject=Hi%20there",
        ),
        ("Phone", {"phone_prefix": "34", "phone_number": "600"}, "tel:+34600"),
        (
            "SMS",
            {"sms_prefix": "34", "sms_number": "600", "sms_message": "Hola"},
            "SMSTO:34600:Hola",
        ),
        ("Location", {"lat": "1.5", "lng": "2"}, "geo:1.5,2"),
        (
            "Event",
            {
                "event_title": "Party",
                "event_location": "Home",
                "event_start_date": "2026-1-31",
                "event_end_date": "2026-02-01",
                "event_start_time": "9:30",
                "event_end_time": "10:00",
            },
            "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Party\r\nLOCATION:Home\r\n"
            "DTSTART:20260131T093000\r\nDTEND:20260201T100000\r\nEND:VEVENT\r\nEND:VCALENDAR",
        ),
    ],
)
def test_creator_builds_the_same_content_as_flutter(type_, values, expected):
    f = CreateForm()
    f.set_type(type_)
    f.values.update(values)
    assert f.build_content() == expected
    assert f.is_complete


def test_creator_required_fields():
    f = CreateForm()
    assert not f.is_complete
    f.set_type("Crypto")
    f.values.update(crypto_address="1abc", crypto_amount="lots")
    assert not f.is_complete
    f.values["crypto_amount"] = "0.5"
    assert f.is_complete and f.build_content() == "bitcoin:1abc?amount=0.5"

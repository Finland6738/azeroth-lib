"""tools/build_test_addon.py: the option --interface. Run by Tests/run_tests.py, which gives each test the folder of Ace3."""
import contextlib
import importlib.util
import io
import os
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "Tests", "ingame", "AzerothLibTest")
TOCS = ("AzerothLibTest.toc", "AzerothLibTest_Camelot.toc")


def builder():
    spec = importlib.util.spec_from_file_location("azlib_builder", os.path.join(ROOT, "tools", "build_test_addon.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def read(*parts):
    with open(os.path.join(*parts), "rb") as f:
        return f.read()


def build(*argv):
    with contextlib.redirect_stdout(io.StringIO()):
        return builder().main(list(argv))


def with_number(toc, number):
    source = read(SOURCE, toc)
    assert source.count(b"## Interface: 16001") == 1
    return source.replace(b"## Interface: 16001", b"## Interface: 16001, " + number)


def test_interface_number(ace3):
    before = [read(SOURCE, toc) for toc in TOCS]
    with tempfile.TemporaryDirectory() as out:
        folder = os.path.join(out, "AzerothLibTest")
        assert build("--interface", "120107", out) == 0
        for toc in TOCS:
            assert read(folder, toc) == with_number(toc, b"120107"), toc
        # five digits, as the Classic clients have, and the option after the folder
        assert build(out, "--interface", "11509") == 0
        for toc in TOCS:
            assert read(folder, toc) == with_number(toc, b"11509"), toc
        # a number the TOC has already is not written twice
        assert build("--interface", "16001", out) == 0
        assert read(folder, TOCS[0]) == read(SOURCE, TOCS[0])
    assert [read(SOURCE, toc) for toc in TOCS] == before, "the source was written"


def test_example_addon(ace3):
    source = os.path.join(ROOT, "Examples", "AzerothLibExample")
    with tempfile.TemporaryDirectory() as out:
        folder = os.path.join(out, "AzerothLibExample")
        assert build("--interface", "120107", out) == 0
        for toc in ("AzerothLibExample.toc", "AzerothLibExample_Camelot.toc"):
            assert b"## Interface: 16001, 120107" in read(folder, toc), toc
        assert build(out) == 0
        for name in os.listdir(source):
            assert read(folder, name) == read(source, name), name
        assert read(folder, "LICENSE") == read(ROOT, "LICENSE")
        # only the two libraries the modules need
        assert sorted(os.listdir(os.path.join(folder, "Libs"))) == ["AzerothLib", "ChatThrottleLib", "LibStub"]


def test_without_interface_number(ace3):
    with tempfile.TemporaryDirectory() as out:
        folder = os.path.join(out, "AzerothLibTest")
        assert build("--interface", "120107", out) == 0
        assert build(out) == 0     # over the folder of the other client: as the source again
        for name in os.listdir(SOURCE):
            assert read(folder, name) == read(SOURCE, name), name


def test_wrong_interface_number(ace3):
    wrong = ["", "12", "1201", "1234567", "12.0.0", "12010a", "-120107", "120107, 120200", "\uff11\uff12\uff10\uff11\uff10\uff17"]
    with tempfile.TemporaryDirectory() as out:
        for argv in [["--interface", value, out] for value in wrong] + [[out, "--interface"]]:
            try:
                build(*argv)
            except SystemExit as stop:
                assert "5 or 6 digits" in str(stop.code), (argv, stop.code)
            else:
                raise AssertionError(f"accepted: {argv}")
        assert os.listdir(out) == [], "a refused number built something"

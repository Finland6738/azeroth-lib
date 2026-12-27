"""tools/read_game_report.py, on invented folders of a game. Run by Tests/run_tests.py."""
import contextlib
import importlib.util
import io
import os
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GOOD = "== Module checks: 51 passed, 0 failed, 0 not run =="
CHECKED = '["loading"] = {\n["screens"] = 2,\n["failed"] = 0,\n["unjudged"] = 0,\n},\n'      # a loading screen was checked


def reader():
    spec = importlib.util.spec_from_file_location("azlib_reader", os.path.join(ROOT, "tools", "read_game_report.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def saved(go=GOOD, example="== Errors: none ==", more="", loading=CHECKED):
    """As the client writes it: with tabs or none, a comma after each value and the number of a list in a remark."""
    return (f'\nAzerothLibTestDB = {{\n["go"] = {{\n["last"] = {{\n["text"] = {quoted(go)},\n["seconds"] = 5,\n}},\n}},\n'
            f'["example"] = {{\n{{\n["text"] = {quoted(example)},\n["seconds"] = 480,\n}}, -- [1]\n{{\n["text"] = {quoted(example)},\n'
            f'["seconds"] = 790,\n}}, -- [2]\n}},\n["play"] = {{\n}},\n{loading}{more}}}\nAzerothLibTestAce = nil\n')


def read(text, *options, account="GRIMWALD", character="Zorvah-Quillmane"):
    with tempfile.TemporaryDirectory() as game:
        folder = os.path.join(game, "WTF", "Account", account)
        os.makedirs(os.path.join(folder, "SavedVariables"))
        own = os.path.join(folder, "42", character, "SavedVariables")
        os.makedirs(own)
        with open(os.path.join(own, "AzerothLibTest.lua"), "w", encoding="utf-8") as f:
            f.write("this is not the file\n")
        if text is not None:
            with open(os.path.join(folder, "SavedVariables", "AzerothLibTest.lua"), "w", encoding="utf-8") as f:
                f.write(text)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = reader().main([game, *options])
    for name in ("grimwald", "zorvah", "quillmane"):
        assert name not in out.getvalue().lower(), "a name is written"
    return code, out.getvalue()


def test_reads_what_the_client_writes(ace3):
    found = reader().read_lua('A = {\n["a|cff\\"b\\\\\\n\\195\\160"] = -1.5,\n{\n1, -- [1]\n}, -- [1]\n[7] = true,\n["odd"] = -nan(ind),\n["none"] = nil,\n}\nB = 3\n')
    assert found == {"A": {'a|cff"b\\\n\xc3\xa0': -1.5, 1: {1: 1.0}, 7: True, "odd": None, "none": None}, "B": 3.0}, found


def test_all_is_well(ace3):
    code, out = read(saved())
    assert code == 0, out
    assert "51 passed, 0 failed, 0 not run" in out and "Errors: none" in out and "none found" in out, out


def test_what_failed_is_said(ace3):
    code, out = read(saved("== Module checks: 49 passed, 1 failed, 0 not run ==\n[passed] module: a: b\n[failed] module: c: d\n[not run] client: e: f"))
    assert code == 1 and "[failed] module: c: d" in out and "module: a" not in out and "client: e" not in out, out
    assert "module: a" in read(saved(GOOD + "\n[passed] module: a: b"), "--all")[1]
    code, out = read(saved("== Module checks: 49 passed, 0 failed, 1 not run ==\n[not run] module: c: d"))
    assert code == 1 and "[not run] module: c: d" in out, out
    code, out = read(saved(example="== Errors: 1, 3 in all =="))
    assert code == 1 and "Errors: 1, 3 in all" in out, out
    code, out = read(saved(more='["game"] = {\n["list"] = {\n{\n["text"] = "x is nil",\n["times"] = 2,\n["stack"] = "s",\n},\n},\n},\n'))
    assert code == 1 and "2 time(s): x is nil" in out, out
    code, out = read(saved(more='["errors"] = {\n{\n["text"] = "a timer: y",\n},\n},\n'))
    assert code == 1 and "test addon: a timer: y" in out, out


def test_the_loading_screen_and_the_time_are_said(ace3):
    code, out = read(saved())
    assert code == 0 and "done and passed, 2 loading screen(s)." in out, out
    assert "was on for 21 minute(s) in all. The page asks for 30: 9 to go." in out, out
    code, out = read(saved(loading=""))
    assert code == 1 and "NOT DONE" in out and "did not count" not in out, out
    code, out = read(saved(loading='["loading"] = {\n["screens"] = 0,\n["unjudged"] = 3,\n},\n'))
    assert code == 1 and "NOT DONE" in out and "3 loading screen(s) did not count" in out, out
    code, out = read(saved(loading='["loading"] = {\n["screens"] = 4,\n["failed"] = 1,\n},\n'))
    assert code == 1 and "done and FAILED. After 1 of 4" in out, out
    # also the starts whose report is not kept any more
    code, out = read(saved(more='["played"] = 600,\n'))
    assert code == 0 and "was on for 31 minute(s) in all. The page asks for 30: reached." in out, out


def test_a_check_that_failed_while_playing(ace3):
    more = '["after a boss"] = {\n["last"] = {\n["text"] = "[failed] module: x: y",\n["seconds"] = 125,\n},\n},\n'
    code, out = read(saved(more=more))
    assert code == 1 and "after a boss, 2 min after the start: " in out and "[failed] module: x: y" in out, out


def test_a_session_that_was_not_finished(ace3):
    run = ('AzerothLibTestDB = {\n["run"] = {\n["name"] = "go",\n["parts"] = {\n["store"] = {\n["lines"] = {\n{\n["title"] = "module: t",\n'
           '["status"] = "failed",\n["value"] = "v",\n},\n},\n},\n},\n},\n}\n')
    code, out = read(run)
    assert code == 1 and "not finished" in out and "store: [failed] module: t: v" in out, out
    code, out = read("AzerothLibTestDB = nil\n")
    assert code == 1 and "never typed" in out, out


def test_a_name_that_is_left_is_found_and_not_written(ace3):
    for text, what in (("by Quillmane", "folder of a character"), ("in GRIMWALD/x", "folder of the account")):
        code, out = read(saved(example="== Errors: none ==\n" + text))
        assert code == 1 and "FOUND" in out and "example 1: the " + what in out, out
    assert read(saved(example="== Errors: none ==\nQuillmanes"))[0] == 0, "a part of a longer word does not count"


def test_nothing_there(ace3):
    try:
        read(None)
    except SystemExit as e:
        assert "was the game closed" in str(e.code)
    else:
        raise AssertionError("it must say that there is no file")

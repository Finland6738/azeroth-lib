"""Reads what the test addon saved in the game: for the coordinating session, after the owner's session (docs/checklists/M6.md).

Usage: python -I -X utf8 tools/read_game_report.py <folder of the game, its WTF, or an AzerothLibTest.lua> [--all]
Run it with the game closed: the client writes the file when it closes, and at each /reload. It only reads.
It prints the state of the checks, whether a loading screen was checked while the player played, how long the example addon was
on in all, how long the frames were while the player played and how much of that the two addons can explain, every line that failed or was left out, the errors of the library, and what each report of the example addon says of
errors. --all prints every report whole. Then it looks in the reports for the names of the folders of the account
and of its characters: a report must hold none. It says where one was found and never writes the name.
The exit code is 0 when the checks were finished, nothing failed, nothing was left out, a loading screen was checked and passed, and
no name was found. The time with the example on and the frames are only said.
"""
import os
import re
import sys

FILE = "AzerothLibTest.lua"
WANTED = 30      # minutes with the example addon on (docs/checklists/M6.md)
TOKEN = re.compile(r'\s*(?:--[^\n]*\n\s*)*("(?:[^"\\]|\\.)*"|[{}\[\]=,;]|[^\s{}\[\]=,;"]+)', re.S)
ESCAPES = {"n": "\n", "r": "\r", "t": "\t", "a": "\a", "b": "\b", "f": "\f", "v": "\v"}


def text_of(token):
    return re.sub(r"\\(\d{1,3}|.)", lambda m: chr(int(m[1])) if m[1].isdigit() else ESCAPES.get(m[1], m[1]), token[1:-1], flags=re.S)


def read_lua(source):
    """The variables of a file of saved variables, name -> value. A table is a dict; one without keys has 1, 2, 3."""
    tokens = [m[1] for m in TOKEN.finditer(source)]
    at = 0

    def value():
        nonlocal at
        token = tokens[at]
        at += 1
        if token != "{":
            if token.startswith('"'):
                return text_of(token)
            try:
                return {"true": True, "false": False, "nil": None}[token]
            except KeyError:
                try:
                    return float(token)
                except ValueError:
                    return None      # such as -nan(ind), which a client may write
        table, n = {}, 0
        while tokens[at] != "}":
            if tokens[at] == "[":
                at += 1
                key = value()
                if tokens[at:at + 2] != ["]", "="]:
                    raise ValueError("this is no file of saved variables")
                at += 2
            elif tokens[at + 1] == "=":
                key = tokens[at]
                at += 2
            else:
                n += 1
                key = n
            table[int(key) if isinstance(key, float) and key.is_integer() else key] = value()
            if tokens[at] in ",;":
                at += 1
        at += 1
        return table

    found = {}
    while at < len(tokens):
        name = tokens[at]
        if tokens[at + 1:at + 2] != ["="]:
            raise ValueError("this is no file of saved variables")
        at += 2
        found[name] = value()
    return found


def saved_files(where):
    """Every saved file of the test addon under `where`; of an account, not of a character."""
    if os.path.isfile(where):
        return [where]
    found = []
    for folder, _, names in os.walk(where):
        parts = os.path.normpath(folder).split(os.sep)
        if FILE in names and parts[-1] == "SavedVariables" and parts[-3:-2] == ["Account"]:
            found.append(os.path.join(folder, FILE))
    return sorted(found)


def folder_names(path):
    """The words in the names of the folders of the account and of its characters: {word: what it is}."""
    account = os.path.dirname(os.path.dirname(os.path.abspath(path)))
    if os.path.basename(os.path.dirname(account)) != "Account":
        return {}
    words = {}

    def add(name, what):
        for word in [name] + re.split(r"[\s\-#]+", name):
            if len(word) > 2 and not word.isdigit():
                words.setdefault(word.lower(), what)

    add(os.path.basename(account), "the folder of the account")
    for server in os.scandir(account):
        if server.is_dir() and server.name != "SavedVariables":
            add(server.name, "a folder of the account")
            for character in os.scandir(server.path):
                if character.is_dir():
                    add(character.name, "the folder of a character")
    return words


def table(value):
    return value if isinstance(value, dict) else {}


def number(value):
    return value if isinstance(value, float) else 0.0


def loading_screens(db):
    """What the file says of the check of a loading screen, in plain words, and whether it passed."""
    saved = table(db.get("loading"))
    screens, failed, unjudged = (int(number(saved.get(key))) for key in ("screens", "failed", "unjudged"))
    if failed:
        return (f"The check of a loading screen: done and FAILED. After {failed} of {screens} loading screen(s) the addon had "
                "been told that the guild was gone.", False)
    if screens:
        return f"The check of a loading screen: done and passed, {screens} loading screen(s).", True
    more = f" {unjudged} loading screen(s) did not count: no guild before and after." if unjudged else ""
    return ("The check of a loading screen: NOT DONE. The new test addon must be installed, one loading screen gone through (a "
            "dungeon, a boat), and the game closed." + more, False)


def time_on(db):
    """How long the example addon was on in all the starts, in plain words."""
    entries = [v for k, v in table(db.get("example")).items() if isinstance(k, int)]
    minutes = int((number(db.get("played")) + sum(number(table(e).get("seconds")) for e in entries)) // 60)
    return (f"The example addon was on for {minutes} minute(s) in all. The page asks for {WANTED}: "
            + ("reached." if minutes >= WANTED else f"{WANTED - minutes} to go."))


def frame_times(db):
    """How long the frames were while the owner played, and how much of that the two addons can explain, in plain words."""
    kept = [table(v) for k, v in sorted((k, v) for k, v in table(db.get("meter")).items() if isinstance(k, int))]
    if not kept:
        return ("Frames while the owner played: NOT MEASURED. The new test addon must be installed, then the game played and "
                "closed.")

    def total(key, at=None):
        return int(sum(number(e.get(key)) if at is None else number(table(e.get(key)).get(at)) for e in kept))

    lines = [f"Frames while the owner played: {total('frames')} in {total('measured') // 60} minute(s), {len(kept)} start(s)."]
    for i, limit in enumerate((20, 50, 100, 250), 1):
        lines.append(f"  over {limit} ms: {total('over', i)} (at or near a loading screen {total('near', i)}, in a fight "
                     f"{total('fight', i)}, in an instance {total('inside', i)})")
    lines.append(f"  the longest: {max(number(e.get('worst')) for e in kept):.0f} ms away from loading screens, "
                 f"{max(number(e.get('worstNear')) for e in kept):.0f} ms at or near one")

    def asked(entries, how):
        if not entries:
            return
        sums = {key: sum(number(table(e.get("asked")).get(key)) for e in entries) for key in ("frames", "part", "most", "all")}
        lines.append(f"  Of {sums['frames']:.0f} frame(s) over 50 ms, the two addons had 5 ms or more in {sums['part']:.0f} and "
                     f"half of the frame or more in {sums['most']:.0f} ({how}).")
        return sums

    profiled = [e for e in kept if e.get("how") == "profiler"]
    sums = asked(profiled, "the client's profiler")
    if sums:
        lines.append(f"  All addons together had half of the frame or more in {sums['all']:.0f} of them.")

        def over(who, at):
            values = [table(table(e.get("addons")).get(who)) if who.startswith("Azeroth") else table(e.get(who)) for e in profiled]
            return f"{sum(max(number(v.get(at)), 0) for v in values):.0f}"

        for who, name in (("AzerothLibExample", "AzerothLibExample"), ("AzerothLibTest", "AzerothLibTest"),
                          ("all", "all addons"), ("game", "the whole game")):
            lines.append(f"  Since the login or /reload, {name} took over 5 ms in {over(who, 3)} frame(s), over 50 ms in {over(who, 5)}, "
                         f"over 100 ms in {over(who, 6)}.")
    timed = [e for e in kept if e.get("how") != "profiler"]
    if timed:
        why = next((e["why"] for e in timed if isinstance(e.get("why"), str)), "no reason was kept")
        lines.append(f"  The client's profiler could not be used ({why}): the entry points of the two addons were timed.")
        asked(timed, "their entry points only")
        lines.append(f"  Their longest call took {max(number(e.get('longestCall')) for e in timed):.1f} ms.")
    lines.append("  A game in the background draws fewer frames by its own setting: a long frame may only mean another window in front.")
    return "\n".join(lines)


def reports(db):
    """(title, text, minutes after the start) of every report in the file: the latest of each key, and each one of the example."""
    out = []

    def add(title, entry):
        seconds = entry.get("seconds")
        if isinstance(entry.get("text"), str):
            out.append((title, entry["text"], int(seconds // 60) if isinstance(seconds, float) else 0))

    for key, entry in db.items():
        add(str(key), table(table(entry).get("last")))
    for i, entry in sorted((k, v) for k, v in table(db.get("example")).items() if isinstance(k, int)):
        add(f"example {i}" + (" (older: the game was left in a fight)" if table(entry).get("fight") else ""), table(entry))
    for i, entry in sorted((k, v) for k, v in table(db.get("meter")).items() if isinstance(k, int)):
        add(f"frames {i}", table(entry))
    return out


def notable(text):
    return [line for line in text.split("\n") if line.startswith("[failed]") or line.startswith("[not run] module:")]


def show(path, whole):
    """Prints what the file says. True when all is well."""
    with open(path, encoding="utf-8", errors="replace") as f:
        db = table(read_lua(f.read()).get("AzerothLibTestDB"))
    found = reports(db)
    texts = {title: text for title, text, _ in found}
    run = table(db.get("run"))
    well = True
    if "go" in texts:
        counts = re.search(r"^== Module checks: (\d+) passed, (\d+) failed, (\d+) not run ==$", texts["go"], re.M)
        print("The checks are finished: " + (counts[0].strip("= ") if counts else "no count"))
        well = bool(counts) and counts[2] == counts[3] == "0"
    else:
        well = False
        print("The checks are not finished." if run.get("name") == "go" else "/aztest go was never typed, or never saved.")
        for key, part in table(run.get("parts")).items():
            for line in table(table(part).get("lines")).values():
                if table(line).get("status") == "failed":
                    print(f"  {key}: [failed] {line.get('title')}: {line.get('value')}")
    said, passed = loading_screens(db)
    well = well and passed
    print(said)
    print(time_on(db))
    print(frame_times(db))
    for title, text, minutes in found:
        lines = notable(text)
        errors = re.search(r"^== Errors[^\n]*", text, re.M) if title.startswith("example") else None
        print(f"\n{title}, {minutes} min after the start: {len(text)} bytes" + (f"; {errors[0].strip('= ')}" if errors else ""))
        if title.startswith("example") and not (errors and "none" in errors[0]):
            well = False
        if any(line.startswith("[failed] module:") for line in lines):
            well = False
        for line in lines if not whole else []:
            print("  " + line)
        if whole:
            print(text)
    for entry in table(table(db.get("game")).get("list")).values():
        well = False
        print(f"\nAn error of the library reached the game, {entry.get('times', 0):.0f} time(s): {entry.get('text')}\n  {entry.get('stack')}")
    for entry in table(db.get("errors")).values():
        well = False
        print(f"\nAn error of the test addon: {entry.get('text')}")
    names = folder_names(path)
    left = {(title, what) for title, text, _ in found for word, what in names.items()
            if re.search(r"(?<!\w)" + re.escape(word) + r"(?!\w)", text.lower())}
    print(f"\nNames of {len(names)} words of the folders looked for in {len(found)} report(s): " + ("none found" if not left else "FOUND"))
    for title, what in sorted(left):
        print(f"  {title}: {what}")
    return well and not left


def main(argv):
    whole = "--all" in argv
    rest = [a for a in argv if a != "--all"]
    if len(rest) != 1 or rest[0].startswith("-"):
        sys.exit(__doc__)
    files = saved_files(rest[0])
    if not files:
        sys.exit(f"No {FILE} in the SavedVariables of an account there: was the game closed, or /reload typed, after the checks?")
    well = True
    for i, path in enumerate(files):
        if len(files) > 1:
            print(f"{'' if i == 0 else chr(10)}#### File {i + 1} of {len(files)}")
        well = show(path, whole) and well
    return 0 if well else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

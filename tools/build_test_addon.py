"""Builds the folders of the test addon and of the example addon, ready for the game.

Usage: python tools/build_test_addon.py [--interface <number>] [destination]
Without a destination the folders are build/AzerothLibTest and build/AzerothLibExample, which git ignores. With one, such
as the Interface/AddOns folder of a client, they are in <destination>. Files are written over, nothing is deleted.
AzerothLibTest holds the addon of Tests/ingame/AzerothLibTest, the modules and the Ace3 files the tests use (read from the
folder in AZLIB_ACE3, or from Tests/.libs, where they are downloaded the first time). AzerothLibExample holds the addon of
Examples/AzerothLibExample, the modules, and only LibStub and ChatThrottleLib.

The TOC files of the source name the interface of WoW Forever only. A client that is not Forever loads the addon when the
TOC names its own number too: --interface adds it to the TOC files of the folder it builds, never to the source. In the
game of that client, /dump select(4, GetBuildInfo()) says the number.
"""
import importlib.util
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "AzerothLibTest"
SOURCE = os.path.join(ROOT, "Tests", "ingame", NAME)
EXAMPLE = "AzerothLibExample"
EXAMPLE_SOURCE = os.path.join(ROOT, "Examples", EXAMPLE)
# Where the example has the two libraries it needs, as the manual of Installation says: path in Ace3 -> path in the addon
EXAMPLE_LIBS = {"LibStub/LibStub.lua": "Libs/LibStub/LibStub.lua",
                "AceComm-3.0/ChatThrottleLib.lua": "Libs/ChatThrottleLib/ChatThrottleLib.lua"}


def tests():
    """Tests/run_tests.py, which knows the files of Ace3 and where they are."""
    spec = importlib.util.spec_from_file_location("azlib_run_tests", os.path.join(ROOT, "Tests", "run_tests.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def add_interface(toc, number):
    """Writes number after those of the "## Interface" line of toc, unless it is there."""
    with open(toc, encoding="utf-8", newline="") as f:
        text = f.read()

    def more(line):
        numbers = [n.strip() for n in line.group(2).split(",") if n.strip()]
        if number not in numbers:
            numbers.append(number)
        return line.group(1) + ", ".join(numbers)

    text, found = re.subn(r"(?m)^(## Interface: *)([0-9, ]+)", more, text)
    if not found:
        sys.exit(f"No line of the interface in {toc}")
    with open(toc, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def library():
    """The modules and the licence, as (source, path in the addon)."""
    copies = []
    for module in os.listdir(ROOT):
        if module.startswith("AzerothLib-") and os.path.isdir(os.path.join(ROOT, module)):
            copies += [(os.path.join(ROOT, module, name), f"Libs/AzerothLib/{module}/{name}")
                       for name in os.listdir(os.path.join(ROOT, module))]
    copies.append((os.path.join(ROOT, "LICENSE"), "Libs/AzerothLib/LICENSE"))
    return copies


def write(folder, copies, interface):
    for source, name in copies:
        target = os.path.join(folder, name)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(source, target)
        if interface and name.endswith(".toc"):
            add_interface(target, interface)


def build(ace3, ace3_files, destination, interface=None):
    """Writes destination/AzerothLibTest and destination/AzerothLibExample, and returns their paths."""
    test = [(os.path.join(SOURCE, name), name) for name in os.listdir(SOURCE)]
    test += [(os.path.join(ace3, name), "Libs/" + name) for name in ace3_files]
    example = [(os.path.join(EXAMPLE_SOURCE, name), name) for name in os.listdir(EXAMPLE_SOURCE)]
    example += [(os.path.join(ace3, name), target) for name, target in EXAMPLE_LIBS.items()]
    example.append((os.path.join(ROOT, "LICENSE"), "LICENSE"))
    folders = []
    for name, own in ((NAME, test), (EXAMPLE, example)):
        folders.append(os.path.join(destination, name))
        write(folders[-1], own + library(), interface)
    return folders


def arguments(argv):
    """The destination and the number of --interface, each None when not given."""
    rest, interface = list(argv), None
    if "--interface" in rest:
        at = rest.index("--interface")
        interface = rest[at + 1] if at + 1 < len(rest) else ""
        if not re.fullmatch("[0-9]{5,6}", interface):
            sys.exit(f'--interface takes the number of the client, 5 or 6 digits such as 120107, not "{interface}". '
                     "In the game: /dump select(4, GetBuildInfo())")
        del rest[at:at + 2]
    if len(rest) > 1 or (rest and rest[0].startswith("-")):
        sys.exit(__doc__)
    return (rest[0] if rest else None), interface


def main(argv):
    destination, interface = arguments(argv)
    if destination is not None and not os.path.isdir(destination):
        sys.exit(f"No such folder: {destination}")
    run_tests = tests()
    folders = build(run_tests.ace3_folder(), run_tests.ACE3_FILES,
                    destination if destination is not None else os.path.join(ROOT, "build"), interface)
    for folder in folders:
        print(f"Built: {os.path.abspath(folder)}" + (f" (interface {interface} added)" if interface else ""))
    if destination is None:
        print("Copy these folders into Interface/AddOns of the game client, or name that folder as the argument.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

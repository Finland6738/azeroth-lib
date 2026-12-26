"""Builds the folder of the test addon, ready for the game.

Usage: python tools/build_test_addon.py [destination]
Without an argument the folder is build/AzerothLibTest, which git ignores. With one, such as the Interface/AddOns folder
of a client, it is <destination>/AzerothLibTest. Files are written over, nothing is deleted.
It holds the addon of Tests/ingame/AzerothLibTest, the three modules and the Ace3 files the tests use (read from the
folder in AZLIB_ACE3, or from Tests/.libs, where they are downloaded the first time).
"""
import importlib.util
import os
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "AzerothLibTest"
SOURCE = os.path.join(ROOT, "Tests", "ingame", NAME)


def tests():
    """Tests/run_tests.py, which knows the files of Ace3 and where they are."""
    spec = importlib.util.spec_from_file_location("azlib_run_tests", os.path.join(ROOT, "Tests", "run_tests.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def build(ace3, ace3_files, destination):
    """Writes destination/AzerothLibTest and returns its path."""
    folder = os.path.join(destination, NAME)
    copies = [(os.path.join(SOURCE, name), name) for name in os.listdir(SOURCE)]
    copies += [(os.path.join(ace3, name), "Libs/" + name) for name in ace3_files]
    for module in os.listdir(ROOT):
        if module.startswith("AzerothLib-") and os.path.isdir(os.path.join(ROOT, module)):
            copies += [(os.path.join(ROOT, module, name), f"Libs/AzerothLib/{module}/{name}")
                       for name in os.listdir(os.path.join(ROOT, module))]
    copies.append((os.path.join(ROOT, "LICENSE"), "Libs/AzerothLib/LICENSE"))
    for source, name in copies:
        target = os.path.join(folder, name)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(source, target)
    return folder


def main(argv):
    if len(argv) > 1:
        sys.exit(__doc__)
    if argv and not os.path.isdir(argv[0]):
        sys.exit(f"No such folder: {argv[0]}")
    run_tests = tests()
    folder = build(run_tests.ace3_folder(), run_tests.ACE3_FILES, argv[0] if argv else os.path.join(ROOT, "build"))
    print(f"Built: {os.path.abspath(folder)}")
    if not argv:
        print("Copy this folder into Interface/AddOns of the game client, or name that folder as the argument.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

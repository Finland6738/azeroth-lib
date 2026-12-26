"""Offline tests of AzerothLib: the libraries run in Lua 5.1 (through lupa) on a small mock client.

Usage: python -X utf8 Tests/run_tests.py [filter]     filter: only the tests whose "file > test" holds this text
ChatThrottleLib and AceComm-3.0 are the real ones, of the tag the addons pin. They are read from the folder named by
AZLIB_ACE3, or from Tests/.libs, where they are downloaded the first time.
The test addon is built in a temporary folder by tools/build_test_addon.py: its tests read it as "built/...".
Exit code: 0 all passed, 1 a test failed or none ran, 2 the tests could not start.
"""
import importlib.util
import os
import sys
import tempfile
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ACE3_URL = "https://raw.githubusercontent.com/WoWUIDev/Ace3/Release-r1403/"
ACE3_FILES = ["LibStub/LibStub.lua", "CallbackHandler-1.0/CallbackHandler-1.0.lua", "AceComm-3.0/ChatThrottleLib.lua",
              "AceComm-3.0/AceComm-3.0.lua"]


def ace3_folder():
    if os.environ.get("AZLIB_ACE3"):
        return os.environ["AZLIB_ACE3"]
    folder = os.path.join(HERE, ".libs")
    for name in ACE3_FILES:
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            with urllib.request.urlopen(ACE3_URL + name, timeout=60) as response:
                data = response.read()
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as f:
                f.write(data)
    return folder


def build_test_addon(ace3, destination):
    path = os.path.join(ROOT, "tools", "build_test_addon.py")
    spec = importlib.util.spec_from_file_location("azlib_build_test_addon", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.build(ace3, ACE3_FILES, destination)


def main(argv):
    try:
        from lupa import lua51
    except ImportError:
        sys.exit("lupa is required: python -m pip install lupa==2.8")
    with tempfile.TemporaryDirectory() as built:
        ace3 = ace3_folder()
        build_test_addon(ace3, built)
        return run(lua51, ace3, built, argv)


def run(lua51, ace3, built, argv):

    # encoding=None: Lua strings are bytes
    lua = lua51.LuaRuntime(encoding=None, unpack_returned_tuples=True, register_eval=False, register_builtins=False)

    def read_file(name):
        name = name.decode("utf-8")
        base, rel = ROOT, name
        if name.startswith("ace3/"):
            base, rel = ace3, name[5:]
        elif name.startswith("built/"):
            base, rel = built, name[6:]
        with open(os.path.join(base, rel), "rb") as f:
            return f.read()

    def log(text):
        print(text.decode("utf-8", "replace"))

    tests = [n for n in sorted(os.listdir(HERE)) if n.startswith("test_") and n.endswith(".lua")]
    load = lua.eval(b"function(src, name) return assert(loadstring(src, name)) end")
    harness = load(read_file(b"Tests/harness.lua"), b"@Tests/harness.lua")
    passed, failed = harness(read_file, log, lua.table_from([t.encode() for t in tests]), (argv[0] if argv else "").encode())
    print(f"{passed} passed, {failed} failed")
    return 1 if failed or not passed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

"""Offline tests of AzerothLib: the libraries run in Lua 5.1 (through lupa) on a small mock client.

Usage: python -X utf8 Tests/run_tests.py [filter]     filter: only the tests whose "file > test" holds this text
The tests are those of Tests/test_*.lua and, for the tools written in Python, the functions test_* of Tests/test_*.py.
ChatThrottleLib, AceComm-3.0 and AceDB-3.0 are the real ones, of the tag the addons pin. They are read from the folder named by
AZLIB_ACE3, or from Tests/.libs/<tag>, where they are downloaded the first time. ACE3_TAG below is the one place that
names the version: tools/check_docs.py fails when a document names another.
The test addon is built in a temporary folder by tools/build_test_addon.py: its tests read it as "built/...".
A file of the first release is read from its tag, as "v0.1.0/...": the tests load the modules of today over it.
Tests/encoding.lua is the C_EncodingUtil of the mock client; the zlib and the Base64 in it are those of Python.
Tests/intl.lua is its C_Intl; the letters are those of the Unicode of Python.
Exit code: 0 all passed, 1 a test failed or none ran, 2 the tests could not start.
"""
import base64
import binascii
import http.client
import importlib.util
import os
import subprocess
import sys
import tempfile
import time
import traceback
import unicodedata
import urllib.error
import urllib.request
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ACE3_TAG = "Release-r1403"
ACE3_URL = f"https://raw.githubusercontent.com/WoWUIDev/Ace3/{ACE3_TAG}/"
ACE3_FILES = ["LibStub/LibStub.lua", "CallbackHandler-1.0/CallbackHandler-1.0.lua", "AceComm-3.0/ChatThrottleLib.lua",
              "AceComm-3.0/AceComm-3.0.lua", "AceDB-3.0/AceDB-3.0.lua"]


def fetch(url, waits=(2, 4, 8)):
    """The bytes at url. A failure that may pass (network, 429, 5xx) is tried again after each of the waits, in seconds."""
    for wait in (*waits, None):
        try:
            with urllib.request.urlopen(url, timeout=60) as response:
                return response.read()
        except (OSError, http.client.HTTPException) as error:
            permanent = isinstance(error, urllib.error.HTTPError) and error.code < 500 and error.code != 429
            if permanent or wait is None:
                raise
            print(f"{url}: {error}; trying again in {wait} s", file=sys.stderr)
            time.sleep(wait)


def save(path, data):
    """Writes path whole or not at all."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    handle, part = tempfile.mkstemp(dir=os.path.dirname(path), suffix=".part")
    try:
        with os.fdopen(handle, "wb") as f:
            f.write(data)
        os.replace(part, path)
    finally:
        if os.path.exists(part):
            os.remove(part)


def ace3_folder():
    if os.environ.get("AZLIB_ACE3"):
        return os.environ["AZLIB_ACE3"]
    folder = os.path.join(HERE, ".libs", ACE3_TAG)
    for name in ACE3_FILES:
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            save(path, fetch(ACE3_URL + name))
    return folder


def build_test_addon(ace3, destination):
    path = os.path.join(ROOT, "tools", "build_test_addon.py")
    spec = importlib.util.spec_from_file_location("azlib_build_test_addon", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.build(ace3, ACE3_FILES, destination)


def released_file(tag, path):
    """The bytes of a file as a release had it: from the tag, so that no copy of old code is kept here."""
    result = subprocess.run(["git", "show", f"{tag}:{path}"], cwd=ROOT, capture_output=True)
    if result.returncode:
        raise FileNotFoundError(f"{path} of {tag}: git fetch --tags, then try again ({result.stderr.decode(errors='replace').strip()})")
    return result.stdout


def zip_bytes(data, bits):
    """data compressed: bits as in zlib, -15 for raw Deflate, 15 for Zlib, 31 for Gzip."""
    packer = zlib.compressobj(wbits=bits)
    return packer.compress(data) + packer.flush()


def unzip_bytes(data, bits):
    """What zip_bytes packed, or None when it is damaged. What is behind its end is not looked at."""
    reader = zlib.decompressobj(bits)
    try:
        out = reader.decompress(data)
    except zlib.error:
        return None
    return out if reader.eof else None


def from_base64(text):
    try:
        return base64.b64decode(text, validate=True)
    except binascii.Error:
        return None


def letters(change):
    """change, a function on texts, for the bytes of Lua. None for bytes that are no UTF-8."""
    def changed(data, *more):
        try:
            return change(data.decode("utf-8"), *(m.decode() for m in more)).encode("utf-8")
        except UnicodeDecodeError:
            return None
    return changed


def python_tests(ace3, only):
    """The tests of the tools, in Tests/test_*.py: each function test_... gets the folder of Ace3."""
    passed = failed = 0
    for name in sorted(os.listdir(HERE)):
        if not (name.startswith("test_") and name.endswith(".py")):
            continue
        spec = importlib.util.spec_from_file_location("azlib_" + name[:-3], os.path.join(HERE, name))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        for test, fn in list(vars(module).items()):
            if test.startswith("test_") and only in f"{name} > {test}":
                try:
                    fn(ace3)
                    passed += 1
                except (Exception, SystemExit):
                    failed += 1
                    print(f"FAIL {name} > {test}")
                    traceback.print_exc(file=sys.stdout)
    return passed, failed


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
        if name.startswith("v0.1.0/"):
            return released_file("v0.1.0", name[7:])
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
    encoding = load(read_file(b"Tests/encoding.lua"), b"@Tests/encoding.lua")(zip_bytes, unzip_bytes, base64.b64encode, from_base64)
    intl = load(read_file(b"Tests/intl.lua"), b"@Tests/intl.lua")(
        letters(str.lower), letters(str.upper), letters(str.casefold), letters(lambda text, form: unicodedata.normalize(form, text)))
    only = argv[0] if argv else ""
    passed, failed = harness(read_file, log, lua.table_from([t.encode() for t in tests]), only.encode(), encoding, intl)
    more_passed, more_failed = python_tests(ace3, only)
    passed, failed = passed + more_passed, failed + more_failed
    print(f"{passed} passed, {failed} failed")
    return 1 if failed or not passed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

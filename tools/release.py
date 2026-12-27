"""What the package holds, and the files of a release. No network.

Usage: python -I -X utf8 tools/release.py
           checks that .pkgmeta lets through the modules and the licence, and nothing else
       python -I -X utf8 tools/release.py TAG [--out FOLDER] [--allow-empty-notes]
           the same check, then writes FOLDER/AzerothLib-TAG.zip and FOLDER/notes.md (FOLDER: build/release)

The files are those git knows or would add, without what .pkgmeta ignores and without anything whose name begins with a
dot: what the BigWigs packager takes from this repository for an addon that names it under externals.
TAG is vX.Y.Z, or a pre-release: -alpha, -beta or -rc, with an optional .N. The notes are the section of CHANGELOG.md
for X.Y.Z; a pre-release may take "Unreleased" instead. --allow-empty-notes is for a run that publishes nothing.
In a GitHub workflow "prerelease=true|false" is added to the outputs of the step.
Exit code: 0 all good, 1 a problem, listed one per line.
"""
import argparse
import fnmatch
import os
import re
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "AzerothLib"      # the folder inside the zip
REPOSITORY = "https://github.com/Finland6738/azeroth-lib"
MODULE = r"AzerothLib-[A-Za-z]+-\d+\.\d+"
EXPECTED = re.compile(rf"LICENSE|{MODULE}/[^/]+\.(lua|xml)")
NUMBER = r"(0|[1-9][0-9]*)"
TAG = re.compile(rf"v({NUMBER}\.{NUMBER}\.{NUMBER})(-(alpha|beta|rc)(\.{NUMBER})?)?")


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


def repository_files():
    out = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard"], cwd=ROOT,
                         capture_output=True, text=True, check=True).stdout
    return sorted({f for f in out.splitlines() if f and os.path.isfile(os.path.join(ROOT, f))})


def ignore_patterns(pkgmeta):
    """The entries of the `ignore:` list of a .pkgmeta."""
    patterns, inside = [], False
    for line in pkgmeta.splitlines():
        line = line.split("#")[0].rstrip()
        if line and not line.startswith((" ", "-")):
            inside = line == "ignore:"
        elif inside and line.lstrip().startswith("- "):
            patterns.append(line.lstrip()[2:].strip().strip("\"'").removesuffix("/*"))
    return patterns


def shipped(files, patterns):
    """The files of the package: an entry of `ignore:` is a file, a folder, or a pattern where * crosses folders."""
    return [f for f in files
            if not any(part.startswith(".") for part in f.split("/"))
            and not any(fnmatch.fnmatchcase(f, p) or fnmatch.fnmatchcase(f, p + "/*") for p in patterns)]


def package_problems(files, package):
    """files: all the files of the repository. package: those that would be in the zip."""
    problems = [f"package: {f} would be shipped: list it under ignore in .pkgmeta, or make tools/release.py expect it"
                for f in package if not EXPECTED.fullmatch(f)]
    modules = sorted({f.split("/")[0] for f in files if re.match(MODULE + "/", f)})
    if not modules:
        problems.append("package: no module folder")
    needed = ["LICENSE"] + [f"{m}/{m}.{ext}" for m in modules for ext in ("lua", "xml")]
    problems.extend(f"package: {f} is missing" for f in needed if f not in package)
    return problems


def notes_for(changelog, version, prerelease):
    """The text of the section "## X.Y.Z" (or "## vX.Y.Z", with anything after a space); else, for a pre-release,
    of "## Unreleased". None when there is no such section or it is empty."""
    sections = {}
    for part in re.split(r"^## +", changelog, flags=re.M)[1:]:
        title, _, body = part.partition("\n")
        words = title.split()
        if words:
            sections[words[0].strip("[]").removeprefix("v")] = body.strip()
    return sections.get(version) or (sections.get("Unreleased") if prerelease else None) or None


def full_links(notes, tag):
    """The links to files of the repository with their whole address at that tag: the page of a release has no folder
    they could start from."""
    return re.sub(r"\]\((?!#|[a-z][a-z0-9+.-]*:)([^)\s]+)\)", rf"]({REPOSITORY}/blob/{tag}/\1)", notes)


def self_test(problems):
    """The rules above on made-up repositories."""
    good = ["LICENSE", "AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua", "AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.xml"]
    patterns = ignore_patterns("package-as: x\nignore:\n  - Tests\n  # a comment\n  - README.md\n")
    for extra, expected in (([], 0), (["Tests/ingame/a.lua", "README.md", ".github/a.yml", ".gitignore"], 0),
                            (["NOTES.md"], 1), (["examples/a.lua"], 1), (["AzerothLib-Bus-1.0/notes.txt"], 1),
                            (["AzerothLib-New-1.0/AzerothLib-New-1.0.lua"], 1)):     # a module without its .xml
        files = good + extra
        got = package_problems(files, shipped(files, patterns))
        if len(got) != expected:
            problems.append(f"tools/release.py: package check gave {got} for {extra}, expected {expected} problem(s)")
    log = "# Log\n\n## Unreleased\n\n- new\n\n## v1.2.0 — 2000-01-01\n\n- old\n\n## 1.1.0\n"
    for version, prerelease, expected in (("1.2.0", False, "- old"), ("1.2.0", True, "- old"), ("1.3.0", True, "- new"),
                                          ("1.3.0", False, None), ("1.1.0", False, None)):
        if notes_for(log, version, prerelease) != expected:
            problems.append(f"tools/release.py: wrong notes for {version}, pre-release {prerelease}")
    links = "[a](docs/a.md#b) [c](https://example.org/d) [e](#f)"
    if full_links(links, "v1.2.0") != f"[a]({REPOSITORY}/blob/v1.2.0/docs/a.md#b) [c](https://example.org/d) [e](#f)":
        problems.append("tools/release.py: wrong links in the notes")
    for tag, expected in (("v0.1.0", True), ("v0.1.0-beta.1", True), ("v1.0.0-rc", True), ("v1.0.0-alpha.0", True),
                          ("v1", False), ("v1.0", False), ("v01.0.0", False), ("v1.0.0-preview", False),
                          ("v1.0.0-beta1", False), ("v1.0.0\n", False), ("1.0.0", False)):
        if bool(TAG.fullmatch(tag)) != expected:
            problems.append(f"tools/release.py: the tag {tag!r} should be {'accepted' if expected else 'refused'}")


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("tag", nargs="?")
    parser.add_argument("--out", default=os.path.join(ROOT, "build", "release"))
    parser.add_argument("--allow-empty-notes", action="store_true")
    args = parser.parse_args(argv)

    problems = []
    self_test(problems)
    files = repository_files()
    package = shipped(files, ignore_patterns(read(".pkgmeta")))
    problems += package_problems(files, package)

    notes = prerelease = None
    if args.tag is not None:
        match = TAG.fullmatch(args.tag)
        if not match:
            problems.append(f"tag: {args.tag!r} is not vX.Y.Z, optionally with -alpha, -beta or -rc and .N")
        else:
            version, prerelease = match.group(1), match.group(5) is not None
            notes = notes_for(read("CHANGELOG.md"), version, prerelease)
            if not notes and args.allow_empty_notes:
                notes = "No notes."
            if not notes:
                problems.append(f"CHANGELOG.md: no text under ## {version}" + (" or ## Unreleased" if prerelease else ""))

    for problem in problems:
        print(problem)
    print(f"Package: {len(package)} files, {len(problems)} problem(s).")
    if problems or args.tag is None:
        return 1 if problems else 0

    os.makedirs(args.out, exist_ok=True)
    archive = os.path.join(args.out, f"{NAME}-{args.tag}.zip")
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
        for f in package:
            z.write(os.path.join(ROOT, f), f"{NAME}/{f}")
            print(f"  {NAME}/{f}")
    with open(os.path.join(args.out, "notes.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(full_links(notes, args.tag) + "\n")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as f:
            f.write(f"prerelease={'true' if prerelease else 'false'}\n")
    print(f"Built: {os.path.abspath(archive)}" + (" (pre-release)" if prerelease else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

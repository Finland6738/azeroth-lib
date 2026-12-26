"""Documentation checks run by CI and before every pull request.

  1. Every relative link in a Markdown file points to an existing file (anchors are not checked).
  2. Every page of docs/wiki/ is listed in docs/wiki/_Sidebar.md; every link to a wiki page and its anchor exists; no
     [[Text|Page]] link inside a table row (the | splits the cell); no relative link to a repository file other than an
     image (the wiki sync publishes images only).
  3. docs/adr/README.md lists every ADR, and docs/roadmap/README.md and ROADMAP.md every milestone file.
  4. Privacy: no email address (except noreply ones) and no personal path.
  5. Text files use LF line endings.
  6. Where a version of Ace3 is named (r1234), it is the one of ACE3_TAG in Tests/run_tests.py. The changelog, the
     roadmap and the ADRs tell what was true when written and are not checked.

Usage: python -I -X utf8 tools/check_docs.py      (exit code 0 = all good, 1 = problems, listed one per line)
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXT_EXT = (".md", ".py", ".yml", ".yaml", ".lua", ".toc", ".xml", ".html", ".css", ".js", ".sh", ".json", ".txt",
            ".gitignore", ".gitattributes", ".pkgmeta")
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)|!\[[^\]]*\]\(([^)\s]+)\)")
WIKI_LINK = re.compile(r"\[\[(?:[^\]|]*\|)?([^\]]+)\]\]")
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
PERSONAL_PATH = re.compile(r"(?<![A-Za-z])[A-Za-z]:[\\/](?:Users|Documents|repository|Program|Blizzard|SteamLibrary)"
                           r"|/home/[a-z]|/Users/[A-Za-z]", re.IGNORECASE)
ALLOWED_EMAIL = ("users.noreply.github.com", "example.com", "noreply@anthropic.com")


def tracked_files():
    out = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard"], cwd=ROOT,
                         capture_output=True, text=True, check=True).stdout
    return [f for f in out.splitlines() if f and os.path.isfile(os.path.join(ROOT, f))]


def read(path):
    with open(os.path.join(ROOT, path), "rb") as f:
        return f.read()


def check_links(md_files, problems):
    for path in md_files:
        text = read(path).decode("utf-8", errors="replace")
        text = re.sub(r"```.*?```", "", text, flags=re.S)       # skip code blocks
        text = re.sub(r"`[^`\n]*`", "", text)                   # skip inline code
        base = os.path.dirname(os.path.join(ROOT, path))
        for m in LINK.finditer(text):
            target = m.group(1) or m.group(2)
            if re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I) or target.startswith("#"):
                continue
            target = target.split("#")[0].split("?")[0]
            if not target:
                continue
            if path.startswith("docs/wiki/") and "/" not in target and "." not in target:
                continue   # a wiki page link, checked below
            if not os.path.exists(os.path.normpath(os.path.join(base, target))):
                problems.append(f"{path}: broken link -> {target}")


def check_wiki(problems):
    folder = os.path.join(ROOT, "docs", "wiki")
    if not os.path.isdir(folder):
        problems.append("docs/wiki/ is missing")
        return
    pages = {f[:-3] for f in os.listdir(folder) if f.endswith(".md")}
    if "Home" not in pages:
        problems.append("docs/wiki/Home.md is missing")
    sidebar = read("docs/wiki/_Sidebar.md").decode("utf-8") if "_Sidebar" in pages else ""
    listed = set(WIKI_LINK.findall(sidebar)) | set(re.findall(r"\]\(([A-Za-z0-9-]+)\)", sidebar))
    for page in sorted(pages - {"_Sidebar", "_Footer"}):
        if page not in listed:
            problems.append(f"docs/wiki/{page}.md is not listed in docs/wiki/_Sidebar.md")


WIKI_URL = "https://github.com/Finland6738/azeroth-lib/wiki/"
WIKI_TAG = re.compile(r"\[\[(?:[^\]|]*\|)?([^\]]+)\]\]")
TABLE_WIKI_TAG = re.compile(r"\[\[[^\]]*\|[^\]]*\]\]")
MD_LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)")


def anchor(heading):
    """The anchor GitHub gives a heading: lower case, punctuation dropped, spaces to hyphens."""
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", lambda m: m.group(1), heading.strip().lower())
    text = re.sub(r"[`*_]", "", text)
    return re.sub(r"[^\w\- ]", "", text).replace(" ", "-")


def wiki_problems(texts):
    """texts: {page name: Markdown text} of docs/wiki. Returns what would break the published wiki:
    - a [[Text|Page]] link inside a table row: the | splits the cell and the link shows as text;
    - a relative Markdown link to a page, [Text](Page): it breaks where the page is served at /wiki (the Home, and the
      sidebar shown there); write [[Text|Page]], or the full wiki address inside a table;
    - a relative link to a repository file other than an image: the wiki sync publishes images only;
    - a link (wiki tag, full wiki address or #anchor) to a page or an anchor that does not exist."""
    problems = []
    anchors = {}
    bodies = {}
    for page, text in texts.items():
        body = re.sub(r"```.*?```", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
        anchors[page] = {anchor(m.group(1)) for m in re.finditer(r"^#{1,6}\s+(.+?)\s*#*$", body, re.M)}
        bodies[page] = re.sub(r"`[^`\n]*`", "", body)
    for page in sorted(texts):
        where = f"docs/wiki/{page}.md"
        body = bodies[page]
        for number, line in enumerate(body.splitlines(), 1):
            if line.lstrip().startswith("|") and TABLE_WIKI_TAG.search(line):
                problems.append(f"{where}:{number}: [[Text|Page]] inside a table breaks the cell, write"
                                f" [Text]({WIKI_URL}Page)")
        refs = [(m.start(), m.group(1)) for m in WIKI_TAG.finditer(body)]
        for m in MD_LINK.finditer(body):     # a link may run over two lines
            target, number = m.group(1), body.count("\n", 0, m.start()) + 1
            if target.startswith(WIKI_URL):
                refs.append((m.start(), target[len(WIKI_URL):]))
            elif target.startswith("#"):
                refs.append((m.start(), page + target))
            elif re.match(r"^[A-Za-z0-9-]+(#.*)?$", target):
                problems.append(f"{where}:{number}: relative page link ({target}) breaks on the wiki's front page,"
                                " write [[Text|Page]] (or the full wiki address inside a table)")
            elif not re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I):
                problems.append(f"{where}:{number}: relative link {target} does not work on the published wiki,"
                                " use the full GitHub address")
        for start, ref in refs:
            number = body.count("\n", 0, start) + 1
            target, _, part = ref.strip().partition("#")
            target = target.strip() or page
            if target not in texts:
                problems.append(f"{where}:{number}: link to a missing wiki page -> {ref}")
            elif part and part.lower() not in anchors[target]:
                problems.append(f"{where}:{number}: link to a missing anchor -> {ref}")
    return problems


def check_wiki_links(problems):
    folder = os.path.join(ROOT, "docs", "wiki")
    texts = {f[:-3]: read(f"docs/wiki/{f}").decode("utf-8") for f in os.listdir(folder) if f.endswith(".md")}
    problems.extend(wiki_problems(texts))
    # the check's own cases: (pages, expected number of problems)
    url = WIKI_URL
    cases = [
        ({"Home": "[[Settings]] and [[the settings|Settings]]", "Settings": ""}, 0),
        ({"Home": f"| a | [Settings]({url}Settings) |", "Settings": ""}, 0),
        ({"Home": "| a | [[Settings|Settings]] |", "Settings": ""}, 1),
        ({"Home": "| a | [[Settings]] |", "Settings": ""}, 0),
        ({"Home": "[x](Settings)", "Settings": ""}, 1),
        ({"Home": "[[Missing]]"}, 1),
        ({"Home": f"[x]({url}Missing)"}, 1),
        ({"Home": f"[x]({url}Settings#the-window)", "Settings": "## The window"}, 0),
        ({"Home": f"[x]({url}Settings#the-door)", "Settings": "## The window"}, 1),
        ({"Home": "[[Card|Settings#combat-view]]", "Settings": "## Combat view"}, 0),
        ({"Home": "## Start here\n[x](#start-here) [y](#nowhere)"}, 1),
        ({"Home": "![logo](../../assets/logo.webp) [x](../adr/0001.md) [y](https://example.com)"}, 1),
        ({"Home": "`| [[a|b]] |`"}, 0),
        ({"Home": "## Why did we lose aggro?\n[[x|Home#why-did-we-lose-aggro]]"}, 0),
    ]
    for texts_, expected in cases:
        got = len(wiki_problems(texts_))
        if got != expected:
            problems.append(f"tools/check_docs.py: wiki check gave {got} problem(s) for {texts_}, expected {expected}")


def check_adr_index(problems):
    folder = os.path.join(ROOT, "docs", "adr")
    files = sorted(f for f in os.listdir(folder) if re.match(r"^\d{4}-.+\.md$", f))
    index = read("docs/adr/README.md").decode("utf-8")
    listed = set(re.findall(r"\((\d{4}-[^)]+\.md)\)", index))
    for f in files:
        if f not in listed:
            problems.append(f"docs/adr/README.md does not list {f}")
    for f in sorted(listed - set(files)):
        problems.append(f"docs/adr/README.md lists a missing ADR: {f}")


def check_text_files(files, problems):
    for path in files:
        if not path.endswith(TEXT_EXT) and os.path.basename(path) not in TEXT_EXT:
            continue
        data = read(path)
        if b"\r\n" in data:
            problems.append(f"{path}: CRLF line endings (use LF)")
        text = data.decode("utf-8", errors="replace")
        if path == "tools/check_docs.py":
            continue   # this file contains the patterns themselves
        for m in EMAIL.finditer(text):
            if not m.group(0).lower().endswith(ALLOWED_EMAIL):
                problems.append(f"{path}: email address -> {m.group(0)}")
        for m in PERSONAL_PATH.finditer(text):
            problems.append(f"{path}: personal path -> {m.group(0)}")


def check_ace3_version(files, problems):
    match = re.search(r'^ACE3_TAG = "Release-(r\d+)"', read("Tests/run_tests.py").decode("utf-8"), re.M)
    if not match:
        problems.append("Tests/run_tests.py: no ACE3_TAG")
        return
    for path in files:
        if path == "CHANGELOG.md" or path.startswith(("docs/roadmap/", "docs/adr/")) or path == "tools/check_docs.py":
            continue
        if not path.endswith(TEXT_EXT):
            continue
        for found in re.findall(r"\br\d{4}\b", read(path).decode("utf-8", errors="replace")):
            if found != match.group(1):
                problems.append(f"{path}: names Ace3 {found}, the tests use {match.group(1)} (Tests/run_tests.py)")


def check_milestones(problems):
    folder = os.path.join(ROOT, "docs", "roadmap")
    files = {f for f in os.listdir(folder) if re.match(r"^M\d+-.+\.md$", f)}
    for index, pattern in (("docs/roadmap/README.md", r"\((M\d+-[^)]+\.md)\)"), ("ROADMAP.md", r"\(docs/roadmap/(M\d+-[^)]+\.md)\)")):
        listed = set(re.findall(pattern, read(index).decode("utf-8")))
        for f in sorted(files - listed):
            problems.append(f"{index} does not list {f}")


def main():
    problems = []
    files = tracked_files()
    check_links([f for f in files if f.endswith(".md")], problems)
    check_wiki(problems)
    check_wiki_links(problems)
    check_adr_index(problems)
    check_text_files(files, problems)
    check_milestones(problems)
    check_ace3_version(files, problems)
    for p in problems:
        print(p)
    print(f"{len(files)} files checked, {len(problems)} problem(s).")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

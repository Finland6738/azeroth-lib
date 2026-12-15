# 0002. The GitHub wiki is generated from docs/wiki

- Status: Accepted
- Date: 2026-12-15

## Context

The manual must change together with the code and be checked like it. The GitHub wiki is a separate repository with no
pull requests and no checks.

## Decision

1. `docs/wiki/` is the only source. `tools/sync_wiki.py` publishes it, and the workflow *Wiki sync* runs it at every change on
   `main`. A change made on GitHub's wiki is overwritten.
2. The manual is the one place that describes every function. README shows a first example and links to it.
3. `tools/check_docs.py` checks links, sidebar and anchors; the tests compile every Lua example of the README and of the manual,
   and run the addon of *Getting started*.

## Consequences

- The manual always matches `main`, so before a release it may describe what the last tag does not have.
- The pages are in English only.

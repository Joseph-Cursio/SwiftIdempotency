#!/usr/bin/env python3
"""Check the relative links in the repo's Markdown files, anchors included.

Usage:
    python3 scripts/check-doc-links.py [ROOT]

ROOT defaults to the repository root (the parent of this script's folder).
The script checks every tracked or untracked-but-not-ignored *.md file and
prints how many relative links it checked, then one line per broken link:

    docs/tiers.md:42: ../README.md#no-such-heading (no such anchor)

It exits 1 when any link is broken, 0 otherwise.

What it checks, which DocCitationTests does not (issue #34):
  * links to a file in the same folder (`tiers.md`, with no `/`);
  * the `#fragment` of a link to a Markdown file, against the anchors GitHub
    generates for that file's headings, `-1`, `-2`... for repeats included.
    A bare `#fragment` is checked against the file it's in.

How it reads Markdown:
  * Only inline links, `[text](target)`, with no spaces in the target. Link
    titles, `<...>` targets and reference-style links are not checked.
  * Targets with a URL scheme (`https:`, `mailto:`...) are skipped.
  * Text in fenced code blocks is ignored, both for links and for headings.
  * A heading's anchor is its text lowercased, with link syntax reduced to the
    link text, every character other than a letter, digit, `_`, `-` or space
    dropped, and each space turned into `-` (so " — " becomes "--").
  * `%20` and other escapes in the path are decoded before the file is looked
    up; the fragment is compared as written.

A missing file is not broken when the document carries a
`<!-- pruned-docs: <sha> ... -->` marker and the path can be read at one of
those commits (`git show <sha>^:<path>` or `<sha>:<path>`), the same rule
DocCitationTests applies. That needs full git history; in a shallow clone those
links show as broken. Per-line `git show` recovery pointers are not looked for.

DocCitationTests stays the gate that `swift test` runs; this is a manual
check, useful until #34 teaches the test the same rules.
"""

import os
import re
import subprocess
import sys
from urllib.parse import unquote

FENCE = re.compile(r'^\s*(```+|~~~+)')
HEADING = re.compile(r'^(#{1,6}) (.+?)\s*#*\s*$')
LINK = re.compile(r'\]\(([^)\s]+)\)')
SCHEME = re.compile(r'^[a-z][a-z0-9+.-]*:')
PRUNED = re.compile(r'<!-- pruned-docs:(.*?)-->', re.DOTALL)
SHA = re.compile(r'^[0-9a-fA-F]{7,}$')


def fence_mask(lines):
    """True for each line inside, or delimiting, a fenced code block."""
    mask, inside, marker = [], False, None
    for line in lines:
        match = FENCE.match(line)
        if match:
            token = match.group(1)
            if not inside:
                inside, marker = True, token[0] * 3
                mask.append(True)
                continue
            if token.startswith(marker):
                inside = False
                mask.append(True)
                continue
        mask.append(inside)
    return mask


def slug(title):
    """The anchor GitHub generates for a heading's text."""
    text = title.strip().lower()
    text = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', text)
    text = re.sub(r'[^\w\- ]', '', text)
    return text.replace(' ', '-')


def anchors(path):
    """Every anchor in a Markdown file, numbering repeated headings."""
    with open(path, encoding='utf-8') as handle:
        lines = handle.read().split('\n')
    mask = fence_mask(lines)
    seen, result = {}, set()
    for index, line in enumerate(lines):
        if mask[index]:
            continue
        match = HEADING.match(line)
        if not match:
            continue
        base = slug(match.group(2))
        count = seen.get(base, 0)
        result.add(base if count == 0 else f'{base}-{count}')
        seen[base] = count + 1
    return result


def markdown_files(root):
    """Tracked, and untracked but not ignored, *.md files under root."""
    def git_ls(*args):
        return subprocess.run(['git', 'ls-files', *args, '*.md'], cwd=root,
                              capture_output=True, text=True, check=True).stdout.splitlines()
    names = set(git_ls()) | set(git_ls('--others', '--exclude-standard'))
    return sorted(name for name in names if os.path.exists(os.path.join(root, name)))


def pruned_shas(text):
    """The commits a `pruned-docs` marker names, if the document has one."""
    match = PRUNED.search(text)
    return [word for word in match.group(1).split() if SHA.match(word)] if match else []


def readable_at(root, rel, target, shas):
    """Can `target`, cited from `rel`, be read at one of `shas`?"""
    joined = os.path.normpath(os.path.join(os.path.dirname(rel), target))
    candidates = {joined.rstrip('/'), target.rstrip('/')}
    for sha in shas:
        for revision in (f'{sha}^', sha):
            for candidate in candidates:
                result = subprocess.run(['git', 'cat-file', '-e', f'{revision}:{candidate}'],
                                        cwd=root, capture_output=True)
                if result.returncode == 0:
                    return True
    return False


def check(root):
    """Return (links checked, list of broken-link lines)."""
    broken, total, cache = [], 0, {}
    for rel in markdown_files(root):
        path = os.path.join(root, rel)
        with open(path, encoding='utf-8') as handle:
            text = handle.read()
        lines = text.split('\n')
        shas = pruned_shas(text)
        mask = fence_mask(lines)
        for index, line in enumerate(lines):
            if mask[index]:
                continue
            for match in LINK.finditer(line):
                target = match.group(1)
                if SCHEME.match(target):
                    continue
                total += 1
                file_part, _, fragment = target.partition('#')
                file_part = unquote(file_part)
                if file_part:
                    resolved = os.path.normpath(os.path.join(os.path.dirname(path), file_part))
                else:
                    resolved = path
                where = f'{rel}:{index + 1}: {target}'
                if not os.path.exists(resolved):
                    if shas and readable_at(root, rel, file_part, shas):
                        continue
                    broken.append(f'{where} (no such file)')
                    continue
                if fragment and resolved.endswith('.md'):
                    if resolved not in cache:
                        cache[resolved] = anchors(resolved)
                    if fragment not in cache[resolved]:
                        broken.append(f'{where} (no such anchor)')
    return total, broken


def main():
    default_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    root = sys.argv[1] if len(sys.argv) > 1 else default_root
    total, broken = check(root)
    print(f'{total} relative links checked, {len(broken)} broken')
    for line in broken:
        print(f'  {line}')
    return 1 if broken else 0


if __name__ == '__main__':
    sys.exit(main())

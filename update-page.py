#!/usr/bin/env python3
"""Writes a release into the website, so that the page doesn't have to request anything.

Usage: update-page.py PAGE NAME COMMIT DATE < download links, one per line
Links without a file in this release stay as they are, e.g. when there is no macOS build yet.
"""
import html
import re
import sys

page, name, commit, date = sys.argv[1:]
urls = sys.stdin.read().split()

with open(page, encoding='utf-8', newline='') as file:
    content = file.read()

updated = 0


def update_link(match):
    global updated
    found = [url for url in urls if url.endswith('-' + match['file'])]
    if len(found) != 1:
        return match[0]
    updated += 1
    return f'href="{html.escape(found[0])}" data-file="{match["file"]}"'


content = re.sub(r'href="[^"]*" data-file="(?P<file>[^"]+)"', update_link, content)

link = f'<a href="https://github.com/FreeTubeApp/FreeTube/commit/{html.escape(commit)}">{html.escape(commit[:7])}</a>'
details = {'build-date': html.escape(date), 'build-name': html.escape(name), 'build-commit': link}
lines = 0
for key, value in details.items():
    content, count = re.subn(f'(<dd id="{key}">).*?(</dd>)', lambda match: match[1] + value + match[2], content)
    lines += count

if updated == 0 or lines != len(details):
    sys.exit(f'The page was not updated: {updated} links, {lines} details')

with open(page, 'w', encoding='utf-8', newline='') as file:
    file.write(content)

print(f'{updated} links updated')

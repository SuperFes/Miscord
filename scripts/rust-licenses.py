#!/usr/bin/env python3
"""Writes the licences of the Rust crates built into Miscord, for its About
page: app/assets/licenses/rust.json, a list of {"crates": [...], "text": ...}
with crates that share a licence text grouped together.

Run it after changing core/Cargo.lock:  scripts/rust-licenses.py
It reads only what cargo has fetched (`cargo fetch` first if a crate is
missing), and every target's crates are included, Android's and Windows' too.
LiveKit's WebRTC brings its own LICENSE.md, one section per library in it;
it's read from a build's output, so build the Rust library once first.
"""
import html
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'app/assets/licenses/rust.json'

# Files a crate keeps its licence in, most specific first.
NAMES = re.compile(r'^(LICEN[CS]E|COPYING|NOTICE|COPYRIGHT)([-_.].*)?$', re.I)


def main():
    meta = json.loads(subprocess.check_output(
        ['cargo', 'metadata', '--format-version', '1', '--locked'], cwd=ROOT / 'core'))
    packages = {p['id']: p for p in meta['packages']}
    nodes = {n['id']: n for n in meta['resolve']['nodes']}

    # What the bridge library pulls in to run, not tests or the workspace's tools.
    start = next(p['id'] for p in meta['packages'] if p['name'] == 'miscord_bridge')
    seen, todo = set(), [start]
    while todo:
        id = todo.pop()
        if id in seen:
            continue
        seen.add(id)
        for dep in nodes[id]['deps']:
            if any(k['kind'] != 'dev' for k in dep['dep_kinds']):
                todo.append(dep['pkg'])

    # A licence named in a crate's manifest that it ships no file for: its
    # text where the licence's text is the same for everyone (Apache, MPL),
    # taken from crates that do ship it.
    common = {}
    for id in seen:
        p = packages[id]
        lic = p.get('license') or ''
        if lic in ('Apache-2.0', 'MPL-2.0'):
            folder = Path(p['manifest_path']).parent
            files = [f for f in folder.iterdir() if f.is_file() and NAMES.match(f.name)]
            if len(files) == 1:
                text = files[0].read_text(errors='replace').strip().replace('\r\n', '\n')
                common.setdefault(lic, {}).setdefault(text, 0)
                common[lic][text] += 1
    standard = {lic: max(t, key=t.get) for lic, t in common.items()}

    texts = {}
    missing = []
    for id in seen:
        p = packages[id]
        if p['source'] is None:  # Miscord's own crates
            continue
        name = f"{p['name']} {p['version']}"
        folder = Path(p['manifest_path']).parent
        files = sorted(f for f in folder.iterdir() if f.is_file() and NAMES.match(f.name))
        if p.get('license_file'):
            files = [folder / p['license_file']] + [f for f in files if f != folder / p['license_file']]
        if not files:
            missing.append((name, p.get('license')))
            ids = re.split(r'\s+OR\s+|/', p.get('license') or '')
            if (lic := next((i for i in ids if i in standard), None)):
                texts.setdefault(standard[lic], []).append(name)
            else:
                where = p.get('repository') or f'https://crates.io/crates/{p["name"]}'
                texts.setdefault(f"Licensed under {p.get('license') or 'its own terms'}: {where}", []).append(name)
            continue
        for f in files:
            text = f.read_text(errors='replace').strip().replace('\r\n', '\n')
            texts.setdefault(text, []).append(name)

    webrtc = sorted((ROOT / 'core/target').glob('*/build/scratch/*/out/livekit_webrtc/livekit/*/*/LICENSE.md'))
    if not webrtc:
        sys.exit('No LiveKit WebRTC LICENSE.md under core/target; build the Rust library first')
    # Sections like "# webrtc" with the licence fenced below.
    for name, text in re.findall(r'^# (.+?)\n```\n(.*?)\n```', webrtc[0].read_text(), re.M | re.S):
        texts.setdefault(html.unescape(text).strip(), []).append(f'{name.strip()} (in WebRTC)')

    out = [{'crates': sorted(set(c)), 'text': t} for t, c in texts.items()]
    out.sort(key=lambda e: e['crates'][0])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')) + '\n')
    crates = len({c for e in out for c in e['crates']})
    print(f'{crates} crates, {len(out)} licence texts, {OUT.stat().st_size // 1024} KiB -> {OUT.relative_to(ROOT)}')
    for name, licence in missing:
        print(f'  no licence file: {name} ({licence})', file=sys.stderr)


main()

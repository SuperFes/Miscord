#!/usr/bin/env python3
"""Makes core/crates/miscord-core/data/cmudict.gz, the English word list
Piper voices read with, from the CMU Pronouncing Dictionary (BSD licence,
copied beside it as CMUDICT-LICENSE and into the app's licences): each word's first pronunciation,
"word<TAB>PHONES" a line, comments dropped.

    python3 -I scripts/cmudict.py <cmudict.dict> <LICENSE>

From https://github.com/cmusphinx/cmudict, at the commit in COMMIT below.
"""
import gzip
import re
import shutil
import sys
from pathlib import Path

COMMIT = "74790861f652b15e4ac49015a90074ad62a27690"

dict_path, licence = sys.argv[1], sys.argv[2]
out = Path(__file__).resolve().parent.parent / "core/crates/miscord-core/data"
seen = set()
lines = []
for line in open(dict_path, encoding="utf-8"):
    line = line.split("#", 1)[0].strip()
    if not line:
        continue
    word, phones = line.split(" ", 1)
    word = re.sub(r"\(\d+\)$", "", word).lower()
    if word in seen or not re.fullmatch(r"[a-z][a-z'.-]*", word):
        continue
    seen.add(word)
    lines.append(f"{word}\t{phones.strip()}\n")
with gzip.GzipFile(out / "cmudict.gz", "wb", compresslevel=9, mtime=0) as f:
    f.write("".join(lines).encode())
shutil.copy(licence, out / "CMUDICT-LICENSE")
shutil.copy(licence, out.parent.parent.parent.parent / "app/assets/licenses/cmudict.txt")
print(len(lines), "words")

#!/usr/bin/env python3
"""Offline byte-for-byte proof for the exact live Word Atlas multiply release.
No database/provider/network access or claims of rights review.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSET = ROOT / "assets/data/ielts_open_topics.json"
LF = "43716dba9626efca0c103a5d41344324bbce2d2df9270b52f50829938b1484f1"
LIVE_CRLF = "4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb"
EXCERPT = "0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad"

raw = ASSET.read_bytes()
lf = raw.replace(b"\r\n", b"\n")
assert b"\r" not in lf and lf.count(b"\n") == 12943
crlf = lf.replace(b"\n", b"\r\n")
assert raw in (lf, crlf), "Mixed line endings are not the proven checkout"
assert len(lf) == 564022 and hashlib.sha256(lf).hexdigest() == LF
assert len(crlf) == 576965 and hashlib.sha256(crlf).hexdigest() == LIVE_CRLF
data = json.loads(lf)
assert data == json.loads(crlf)
matches = [(topic, word) for topic in data for word in topic["words"]
           if word["id"] == 57431460993]
assert len(matches) == 1
topic, word = matches[0]
assert topic["id"] == "IELTS_OPEN_EDUCATION"
assert word["title"] == "multiply" and word["source_id"] == "word_atlas_cc_by_4"
assert word["source_entry_id"] == "multiply"
assert word["source_sense_index"] == word["source_example_index"] == 0
assert hashlib.sha256(word["example"].encode("utf-8")).hexdigest() == EXCERPT
print("PASS exact LF and live CRLF publication hashes; same JSON and one exact English example")

#!/usr/bin/env python3
"""Offline lexical Segment QA for the thirteen complete + two partial stored IPA source categories.

Requires libflite 2.2 + CMU US slt shared libraries. No network, audio files,
learner content, or external provider. This checks engine phone labels, not
acoustic articulation, speaker output, or clinical pronunciation accuracy.
"""
import ctypes as c
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "lib/features/skills/listening/data/ipa_mock_data.dart"
EXPECTED = {
    "b-p-big-vs-pig": {"b", "p"},
    "k-g-cold-vs-gold": {"k", "g"},
    "m-n-mine-vs-nine": {"m", "n"},
    "cheap-vs-sheep": {"ch", "sh"},
    "s-z-bus-vs-buzz": {"s", "z"},
    "sing-vs-thing": {"s", "th"},
    "wet-vs-wait": {"eh", "ey"},
    "f-h-fat-vs-hat": {"f", "hh"},
    "f-p-fan-vs-pan": {"f", "p"},
    "so-vs-show": {"s", "sh"},
    "tank-vs-thank": {"t", "th"},
    "i-vs-ee-it-vs-eat": {"ih", "iy"},
    "want-vs-wont": {"aa", "ow"},
}

# Exact, independently reviewed subsets. Unlisted question IDs remain device-only.
PARTIAL = {
    "cat-vs-cut": ({"ae", "ah"}, {"cat_vs_cut_q5"}),
    "h-r-hat-vs-rat": ({"hh", "r"}, {"h_r_hat_vs_rat_q3"}),
}

def source_pairs():
    data = SOURCE.read_text(encoding="utf-8")
    categories = {}
    for cat in re.finditer(
        r"IpaMinimalPairCategory\(\s*id: '([^']+)',"
        r"[\s\S]*?questions: \[([\s\S]*?)\n\s*\],\s*\),", data):
        category, questions = cat.groups()
        if category not in EXPECTED and category not in PARTIAL:
            continue
        rows = re.findall(
            r"IpaQuestion\(\s*id: '([^']+)',\s*wordA: '([^']+)',"
            r"\s*ipaA: '[^']+',\s*wordB: '((?:\\'|[^'])+)',"
            r"\s*ipaB: '[^']+',\s*targetWord: '[^']+'", questions)
        if len(rows) != 10 or len({row[0] for row in rows}) != 10:
            raise ValueError(f"Incomplete exact category: {category}")
        if category in PARTIAL:
            excluded = PARTIAL[category][1]
            prefix = category.replace("-", "_")
            expected_ids = {f"{prefix}_q{i}" for i in range(1, 11)}
            if {row[0] for row in rows} != expected_ids or not excluded.issubset(expected_ids):
                raise ValueError(f"Partial exact IDs changed: {category}")
            rows = [row for row in rows if row[0] not in excluded]
            if len(rows) != 9:
                raise ValueError(f"Invalid partial count: {category}")
        categories[category] = [
            (qid, a, b.replace("\\'", "'")) for qid, a, b in rows
        ]
    if set(categories) != set(EXPECTED) | set(PARTIAL):
        raise ValueError("Missing exact source category")
    return categories

def engine():
    f = c.CDLL("libflite.so.1", mode=c.RTLD_GLOBAL)
    voice_lib = c.CDLL("libflite_cmu_us_slt.so.1")
    f.flite_init()
    voice_lib.register_cmu_us_slt.argtypes = [c.c_char_p]
    voice_lib.register_cmu_us_slt.restype = c.c_void_p
    voice = voice_lib.register_cmu_us_slt(None)
    for name, args, result in [
        ("flite_synth_text", [c.c_char_p, c.c_void_p], c.c_void_p),
        ("utt_relation", [c.c_void_p, c.c_char_p], c.c_void_p),
        ("relation_head", [c.c_void_p], c.c_void_p),
        ("item_next", [c.c_void_p], c.c_void_p),
        ("item_feat_string", [c.c_void_p, c.c_char_p], c.c_char_p),
        ("delete_utterance", [c.c_void_p], None),
    ]:
        fn = getattr(f, name)
        fn.argtypes = args
        fn.restype = result
    return f, voice

def run():
    categories = source_pairs()
    f, voice = engine()
    cache = {}

    def phones(word):
        if word not in {"he's", "won't"} and not re.fullmatch(r"[a-z]+", word):
            raise ValueError("Not a single lowercase common-word input")
        if word not in cache:
            utterance = f.flite_synth_text(word.encode("ascii"), voice)
            if not utterance:
                raise ValueError("Synthetic utterance unavailable")
            try:
                relation = f.utt_relation(utterance, b"Segment")
                if not relation:
                    raise ValueError("Segment relation unavailable")
                item = f.relation_head(relation)
                out = []
                while item:
                    phone = f.item_feat_string(item, b"name").decode("ascii")
                    if phone != "pau":
                        out.append(phone)
                    item = f.item_next(item)
                if not out:
                    raise ValueError("Empty phone labels")
                cache[word] = out
            finally:
                f.delete_utterance(utterance)
        return cache[word]

    output = []
    for category, rows in categories.items():
        for qid, a, b in rows:
            first, second = phones(a), phones(b)
            differences = [(x, y) for x, y in zip(first, second) if x != y]
            ok = (
                len(first) == len(second)
                and len(differences) == 1
                and set(differences[0]) == (PARTIAL[category][0] if category in PARTIAL else EXPECTED[category])
            )
            output.append({
                "category_id": category, "question_id": qid,
                "word_a": a, "phones_a": first, "word_b": b,
                "phones_b": second, "intended_single_contrast": ok,
            })
    passed = sum(row["intended_single_contrast"] for row in output)
    print(json.dumps({
        "engine": "libflite / CMU US slt (Segment label audit)",
        "cases": len(output), "passed": passed, "rows": output,
    }, ensure_ascii=False, indent=2))
    return 0 if passed == len(output) else 1

if __name__ == "__main__":
    sys.exit(run())

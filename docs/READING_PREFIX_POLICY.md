# Cambridge 15 Test 4: explicit prefix policy

The authorized source for `cam-15-4` contains two fill-in questions (6 and 8)
with three slash-separated prefixes in parentheses followed by a common stem.
Both question groups specify no more than two words. The explanations mention
a prefixed form but do not explicitly state that the stem alone is accepted.
The source also uses other parentheses notation and contains no editorial
notation guide. A two-word limit does not establish which shorter answers
are accepted.

**Decision for this release:** accept the three explicitly recorded two-word
forms per question (six forms in total), including the canonical first form
and both listed alternatives. Do not infer bare stems solely from parentheses.
The scorer continues to compare the source-derived allowed forms, trimmed
and case-insensitive, rather than generating additional synonyms.

The offline tool's default output is metadata and its conservative mapping
does **not** confirm an operator's policy. After reviewing that policy, use
the mutually exclusive `--confirm-explicit-prefix-alternatives` option
when the exact private artifact generation is separately authorized:

```sh
python tool/prepare_reading_full_exam.py \
  --confirm-explicit-prefix-alternatives \
  --write-private-sql /restricted/operator-directory/reading-full.sql
```

The artifact must stay outside the repository, mode 0600, and is created
exclusively without overwriting a file. It records the reviewed policy in a
comment; default metadata reports the policy and whether it was confirmed.
An optional bare-stem mode still requires a distinct
`--confirm-optional-prefixes` flag and explicit source confirmation; the two
flags cannot be combined. Both expected alternate-question counts are pinned
so changed notation fails closed. The SHA-bound release uses the actual answer
map and source fingerprint, so a policy that adds forms changes the release SHA.

This decision concerns scoring correctness, not source ownership or access.
It does not authorize applying pending SQL, staging a live release or opening
public grading. Follow the separate [release preflight](READING_FULL_EXAM_RELEASE.md),
operator approval, disabled SHA staging and designated-account verification
before any public activation.

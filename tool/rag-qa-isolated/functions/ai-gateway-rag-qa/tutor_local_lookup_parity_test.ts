import asset from '../../../../assets/data/tutor_local_lookup_v2.json' with { type: 'json' };
import fixture from '../../../../test/fixtures/tutor_local_lookup_cases.json' with { type: 'json' };
import { retrieveTutorNote, tutorLocalLookupSnapshot } from './tutor_rag.ts';

function check(value: unknown, label: string): asserts value {
  if (!value) throw new Error(label);
}
async function hash(text: string) {
  return [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))]
    .map(v => v.toString(16).padStart(2, '0')).join('');
}

Deno.test('bundled local source lookup has exact seven-note TS source/rule and version identity', async () => {
  const snapshot = tutorLocalLookupSnapshot();
  const { normalization: _normalization, corpusSha256, ...sourceRules } = asset;
  check(JSON.stringify(sourceRules) === JSON.stringify(snapshot),
    'local source or retrieval rule changed without TS parity');
  const sorted = snapshot.notes.slice().sort((a,b) => a.id.localeCompare(b.id));
  check(await hash(JSON.stringify(sorted)) === corpusSha256 &&
    corpusSha256 === '814ae97ae7ff9dc30c3c170e780f5b181ac6e08890f3ace7ced928afd585b052',
    'seven-note version digest');
  check(await hash(JSON.stringify(asset, null, 2) + '\n') ===
    'fa240bbed29228bbc567e50fbbaa96186a1b0ad3e4ad059e44f96bae65d9e08b', 'pinned local asset digest');
});

// Derive each Unicode fold from the same lowercase/NFD/mark-stripping
// contract used by the TS query normalizer. Dart needs no locale-specific
// normalization dependency or external service to search its local copy.
Deno.test('all non-ASCII fold and combining-mark ranges match the TS normalization contract', () => {
  const folds: Record<string,string> = {};
  const marks: number[][] = [];
  let start = -1, previous = -2;
  for (let cp = 128; cp <= 0x10ffff; cp++) {
    if (cp >= 0xd800 && cp <= 0xdfff) continue;
    const raw = String.fromCodePoint(cp).toLowerCase().normalize('NFD')
      .replace(/\p{M}/gu,'').replace(/đ/g,'d').replace(/[^a-z0-9]+/g,' ');
    if (raw === '') {
      if (start < 0) start = cp;
      else if (cp !== previous + 1) { marks.push([start,previous]); start = cp; }
      previous = cp;
    } else if (raw !== ' ') folds[cp] = raw;
  }
  if (start >= 0) marks.push([start,previous]);
  check(JSON.stringify(asset.normalization) === JSON.stringify({
    version:'nfd-ascii-v1', fold:folds, marks,
  }), `normalization table mismatch (expected ${Object.keys(folds).length} folds and ${marks.length} ranges; actual ${Object.keys(asset.normalization.fold).length} and ${asset.normalization.marks.length})`);
});

Deno.test('same 92 authored local lookup fixtures match actual TS runtime retrieval', () => {
  check(fixture.schemaVersion === 'tutor-local-parity.v1' && fixture.cases.length === 92, 'fixture version/count');
  for (const { question, expected } of fixture.cases) {
    check((retrieveTutorNote(question)?.id ?? null) === expected, question);
  }
});

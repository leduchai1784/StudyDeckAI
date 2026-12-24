import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { pathToFileURL } from 'node:url';

// Offline metadata-only audit. No answers, content text, SQL, or network output.
const normalize = value => typeof value === 'string' ? value.trim().replace(/\s+/g, ' ').toLowerCase() : '';
const present = value => typeof value === 'string' && value.trim().length > 0;
const sequence = count => Array.from({length: count}, (_, i) => i + 1);
const numberOf = q => Number(q.number ?? q.id);
const groupOf = q => q.blockId || q.groupId;
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const romanCodes = ['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x', 'xi', 'xii', 'xiii', 'xiv', 'xv', 'xvi', 'xvii', 'xviii', 'xix', 'xx', 'xxi', 'xxii', 'xxiii', 'xxiv', 'xxv', 'xxvi'];
function codedBank(raw, mode) {
  if (!Array.isArray(raw) || raw.length < 2 || raw.length > 26) return null;
  const pattern = mode === 'roman' ? /^([ivx]+)=\s*(.+)$/i :
    mode === 'equals' ? /^([A-Z])=\s*(.+)$/ : /^([A-Z])[.)]\s+(.+)$/;
  const parsed = raw.map((v, i) => {
    const m = typeof v === 'string' ? v.trim().match(pattern) : null;
    if (!m || (mode === 'roman' ? m[1].toLowerCase() !== romanCodes[i] :
      m[1] !== String.fromCharCode(65 + i)) || !present(m[2]) || m[2].length > 512 ||
      /[<>]/.test(m[2])) return null;
    return {code: normalize(m[1]), label: normalize(m[2])};
  });
  return parsed.some(v => v === null) || new Set(parsed.map(v => v.label)).size !== parsed.length ? null : parsed;
}
function configMatches(bank, config, field) {
  if (!bank || !Array.isArray(config?.[field])) return false;
  const labels = config[field].map(normalize);
  return equal(bank.map(v => v.label), labels);
}

function auditReading(document) {
  if (!Array.isArray(document)) throw new Error('Invalid catalog');
  const testIds = new Set(), passageIds = new Set(), canonicalIds = new Set();
  const result = [];
  for (const exam of document) {
    const id = exam.testId;
    if (!present(id) || testIds.has(id)) throw new Error('Missing or duplicate test ID');
    testIds.add(id);
    const parts = exam.passages;
    if (!Array.isArray(parts)) throw new Error('Missing passages');
    const inventory = [];
    if (exam.totalQuestions !== 40 || !equal(parts.map(p => Number(p.partNumber)).sort((a,b)=>a-b), [1,2,3])) inventory.push('exam_inventory');
    const rows = [];
    for (const part of parts) {
      if (!present(part.youpassId) || passageIds.has(part.youpassId)) throw new Error('Missing or duplicate passage ID');
      passageIds.add(part.youpassId);
      if (!present(part.title) || !present(part.contentHtml)) inventory.push('empty_passage');
      for (const q of part.questions ?? []) {
        const n = numberOf(q);
        if (!Number.isInteger(n) || n < 1 || n > 40 || canonicalIds.has(id + '_q' + n)) throw new Error('Missing or duplicate canonical question ID');
        canonicalIds.add(id + '_q' + n);
        rows.push(q);
      }
    }
    if (!equal(rows.map(numberOf), sequence(40))) inventory.push('question_sequence');
    const groups = new Map();
    for (const q of rows) {
      const g = groupOf(q);
      if (g) groups.set(g, [...(groups.get(g) ?? []), q]);
    }
    const types = Object.create(null), displayTypes = Object.create(null), blockers = Object.create(null), review = [], compatible = [];
    const add = (reason, n) => (blockers[reason] ??= []).push(n);
    for (const q of rows) {
      const n = numberOf(q), answer = normalize(q.correctAnswer), group = groups.get(groupOf(q)) ?? [];
      const heads = group.filter(x => present(x.displayType) && x._blockConfig);
      const head = heads.length === 1 ? heads[0] : null;
      const config = head?._blockConfig;
      const groupNumbers = group.map(numberOf);
      const validGroup = !!head && Number.isInteger(config.qStart) && Number.isInteger(config.qEnd) && config.qStart >= 1 && config.qEnd <= 40 &&
        config.qEnd >= config.qStart && equal(groupNumbers, sequence(config.qEnd - config.qStart + 1).map(i => i + config.qStart - 1)) &&
        groupNumbers[0] === numberOf(head);
      const kind = q.type, display = head?.displayType ?? 'unknown';
      types[kind] = (types[kind] ?? 0) + 1;
      displayTypes[display] = (displayTypes[display] ?? 0) + 1;
      const reasons = new Set(), v1 = new Set();
      if (!validGroup) reasons.add('group_identity_or_range');
      if (!answer) reasons.add('missing_key');
      if (!present(q.question_text) && !present(q.questionHtml)) reasons.add('missing_individual_prompt');
      if (!present(q.explanation)) reasons.add('missing_explanation');
      if (display === 'multiple-choice-2' || display === 'multi-choice-2') reasons.add('paired_selection_needs_pair_scorer');
      if (kind === 'tfng' || kind === 'ynng') {
        const allowed = kind === 'tfng' ? ['true','false','not given'] : ['yes','no','not given'];
        if (answer && !allowed.includes(answer)) reasons.add('truth_type_mismatch');
      } else if (kind === 'multiple-choice') {
        if (!reasons.has('paired_selection_needs_pair_scorer')) {
          const bank = codedBank(q.options, 'choice');
          if (!bank) reasons.add('choice_bank_missing_or_invalid');
          else if (answer && !bank.some(x => x.code === answer)) reasons.add('choice_key_outside_bank');
        }
      } else if (kind === 'matching-info') {
        v1.add('v1_matching_not_supported');
        if (display === 'matching-heading') {
          const bank = codedBank(head?.options, 'roman');
          if (!configMatches(bank, config, 'headings')) reasons.add('heading_bank_missing_or_mismatch');
          else if (answer && !bank.some(x => x.code === answer)) reasons.add('heading_key_outside_bank');
        } else {
          // Section labels alone are not the explicit reviewed option bank.
          reasons.add('section_label_mapping_needs_review');
        }
      } else if (kind === 'fill-blank') {
        if (display === 'sentence-ending' || display === 'matching-feature') {
          v1.add('v1_group_choice_not_prepared');
          const field = display === 'sentence-ending' ? 'sentenceEndings' : 'featureOptions';
          const bank = codedBank(head?.options, 'equals');
          if (!configMatches(bank, config, field)) reasons.add('group_choice_bank_missing_or_mismatch');
          else if (answer && !bank.some(x => x.code === answer)) reasons.add('group_choice_key_outside_bank');
        } else if (display === 'summary-completion' && config?.summaryMode === 'list') {
          const bank = codedBank(head?.options, 'equals');
          if (!configMatches(bank, config, 'phraseOptions') ||
              !equal(head?.phraseOptions?.map(normalize), config?.phraseOptions?.map(normalize))) reasons.add('summary_bank_missing_or_mismatch');
          else if (answer && bank.filter(x => x.label === answer).length !== 1) reasons.add('summary_key_not_unique');
        } else {
          // Do not infer any alternate spelling, prefix, slash, or option mapping.
          if (answer && !/^[A-Za-z0-9][A-Za-z0-9'’ -]{0,119}$/.test(q.correctAnswer.trim())) reasons.add('variant_policy_needs_review');
          if (q.options?.length || /^[A-Z]$/.test(q.correctAnswer?.trim() ?? '')) reasons.add('unresolved_fill_option_bank');
        }
      } else reasons.add('unknown_question_type');
      for (const reason of [...reasons, ...v1]) add(reason, n);
      if (reasons.size === 0) review.push(n);
      if (reasons.size === 0 && v1.size === 0) compatible.push(n);
    }
    result.push({id, passages: parts.length, questions: rows.length, inventory, types, displayTypes,
      groups: groups.size, structuralRows: review, v1ShapeRows: compatible, blockers});
  }
  return {examCount: result.length, passageCount: passageIds.size, questionCount: canonicalIds.size,
    live: 'not contacted', rights: 'not verified for grading', activation: 'not performed', exams: result};
}

export { auditReading };
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const bytes = readFileSync(new URL('../assets/data/reading_tests.json', import.meta.url));
  const result = auditReading(JSON.parse(bytes));
  console.log(JSON.stringify({sourceSha256: createHash('sha256').update(bytes).digest('hex'), ...result}, null, 2));
}

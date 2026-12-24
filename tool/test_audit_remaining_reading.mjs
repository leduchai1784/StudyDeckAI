import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
import { auditReading } from './audit_remaining_reading.mjs';

const sourceBytes = readFileSync(new URL('../assets/data/reading_tests.json', import.meta.url));
const original = () => JSON.parse(sourceBytes);
const one = () => original().filter(exam => exam.testId === 'cam-15-3');
const resultOf = document => auditReading(document).exams[0];
const questions = document => document[0].passages.flatMap(part => part.questions);
test('actual catalog identity and count, excluding the one already authorized', () => {
  const result = auditReading(original());
  assert.equal(result.examCount, 11);
  assert.equal(result.passageCount, 33);
  assert.equal(result.questionCount, 440);
  assert.equal(result.exams.filter(exam => exam.id !== 'cam-15-4').length, 10);
  assert.ok(result.exams.every(exam => exam.inventory.length === 0));
});
test('one structural candidate, not scored or approved', () => {
  const result = auditReading(original());
  const remaining = result.exams.filter(exam => exam.id !== 'cam-15-4');
  assert.deepEqual(remaining.filter(exam => exam.structuralRows.length === 40).map(exam => exam.id), ['cam-15-3']);
  assert.ok(remaining.every(exam => exam.v1ShapeRows.length < 40));
  const candidate = remaining.find(exam => exam.id === 'cam-15-3');
  assert.equal(candidate.v1ShapeRows.length, 28);
  assert.deepEqual(candidate.blockers.v1_matching_not_supported, [14,15,16,17,18,19,20]);
  assert.deepEqual(candidate.blockers.v1_group_choice_not_prepared, [27,28,29,30,31]);
  assert.equal(result.activation, 'not performed');
});
test('all absent keys stay unavailable', () => {
  const exam = auditReading(original()).exams.find(x => x.id === 'cam-14-2');
  assert.equal(exam.structuralRows.length, 0);
  assert.equal(exam.blockers.missing_key.length, 40);
  assert.equal(exam.blockers.missing_explanation.length, 40);
});
test('duplicate or incomplete identity fails closed', () => {
  const doc = one();
  questions(doc)[1].number = 1;
  assert.throws(() => auditReading(doc), /canonical question ID/);
  const incomplete = one();
  incomplete[0].passages[0].questions.pop();
  assert.ok(resultOf(incomplete).inventory.includes('question_sequence'));
});
test('shared paired groups are never treated as independently scored rows', () => {
  const exam = auditReading(original()).exams.find(x => x.id === 'cam-14-4');
  assert.deepEqual(exam.blockers.paired_selection_needs_pair_scorer, [23,24,25,26]);
});
test('heading code and group labels must bind to actual public options', () => {
  const doc = one();
  const rows = questions(doc);
  rows[14].correctAnswer = 'unmapped-private-key';
  assert.deepEqual(resultOf(doc).blockers.heading_key_outside_bank, [15]);
  rows[13]._blockConfig.headings[0] = 'different-public-label';
  assert.deepEqual(resultOf(doc).blockers.heading_bank_missing_or_mismatch, [14,15,16,17,18,19,20]);
});
test('sentence-ending bank mismatch blocks every member, not just group head', () => {
  const doc = one();
  questions(doc)[26].options.pop();
  assert.deepEqual(resultOf(doc).blockers.group_choice_bank_missing_or_mismatch, [27,28,29,30,31]);
});
test('summary candidate needs a unique key-to-label mapping', () => {
  const doc = one();
  questions(doc)[31].correctAnswer = 'unknown-private-key';
  assert.deepEqual(resultOf(doc).blockers.summary_key_not_unique, [32]);
});
test('missing individual prompt and unreviewed variants remain explicit', () => {
  const doc = one();
  const rows = questions(doc);
  rows[7].question_text = '';
  rows[7].questionHtml = '';
  rows[7].correctAnswer = 'ambiguous-private-key/alternate';
  const output = resultOf(doc);
  assert.deepEqual(output.blockers.missing_individual_prompt, [8]);
  assert.deepEqual(output.blockers.variant_policy_needs_review, [8]);
});
test('invalid group range stops structural mapping and private strings never leak', () => {
  const doc = one();
  const rows = questions(doc);
  rows[13]._blockConfig.qEnd = 999999999;
  rows[14].correctAnswer = 'never-print-private-key-1391';
  rows[14].explanation = 'never-print-private-explanation-1392';
  const result = resultOf(doc);
  assert.deepEqual(result.blockers.group_identity_or_range, [14,15,16,17,18,19,20]);
  assert.ok(!JSON.stringify(result).includes('never-print'));
});

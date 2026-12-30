import assert from 'node:assert/strict';
import {extractPrivatePdf} from '../web/private_pdf/bridge.mjs';

// Header validation should run at/below the limit, before loading PDF workers.
for (const size of [256 * 1024 + 1, 5 * 1024 * 1024 - 1, 5 * 1024 * 1024]) {
  assert.deepEqual(await extractPrivatePdf(new Uint8Array(size)), {status: 'invalid'});
}
assert.deepEqual(await extractPrivatePdf(new Uint8Array(5 * 1024 * 1024 + 1)),
  {status: 'too_large'});
console.log('PASS PDF file-size boundary: >256 KB through 5 MB; reject 5 MB + 1.');

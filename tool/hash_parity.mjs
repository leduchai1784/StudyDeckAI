// PostgreSQL built-in SHA-256 and native-jsonb parity measurement; no deployment.
import { readFileSync,writeFileSync } from 'node:fs';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
const base=new URL('../docs/dataset-integration/evidence/phase3_6/',import.meta.url);
const input=JSON.parse(readFileSync(new URL('hash-vectors.json',base),'utf8'));
const db=new PGlite();
try {
  await db.exec(`create function pg_temp.sorted_json(value jsonb) returns text language plpgsql as $$
    declare output text; begin
    case jsonb_typeof(value)
    when 'object' then select '{'||coalesce(string_agg(to_json(key)::text||':'||pg_temp.sorted_json(v),',' order by key collate "C"),'')||'}'
      into output from jsonb_each(value) t(key,v);
    when 'array' then select '['||coalesce(string_agg(pg_temp.sorted_json(v),',' order by n),'')||']'
      into output from jsonb_array_elements(value) with ordinality t(v,n);
    else output:=value::text;
    end case;return output;end $$;`);
  const records=[];
  for(const v of input.records) {
    const row=(await db.query(`select encode(sha256(convert_to($1,'UTF8')),'hex') as hash,
      pg_temp.sorted_json(($1::jsonb)) as native`,[v.canonical])).rows[0];
    records.push({name:v.name,canonical_byte_hash_pass:row.hash===v.sha256,native_canonical_match:row.native===v.canonical,native:row.native});
  }
  const files=[];
  for(const v of input.files) {
    const row=(await db.query("select encode(sha256($1::bytea),'hex') as hash",[new Uint8Array(v.bytes)])).rows[0];
    files.push({name:v.name,pass:row.hash===v.sha256});
  }
  const report={postgres:(await db.query('select version()')).rows[0].version,records,files};
  writeFileSync(new URL('hash-postgres.json',base),JSON.stringify(report,null,2)+'\n');
  console.log(JSON.stringify(report));
  if(records.some(x=>!x.canonical_byte_hash_pass)||files.some(x=>!x.pass))process.exitCode=1;
} finally {await db.close();}

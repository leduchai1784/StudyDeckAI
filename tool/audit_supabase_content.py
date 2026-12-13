"""Read-only audit: inspect local seed literals and optionally read REST IDs.

Never executes SQL or writes to Supabase. REST counts/IDs are only RLS-visible.
The lexer supports the INSERT ... VALUES form in this repo, not arbitrary SQL.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'SUPABASE_CONTENT_AUDIT.json'
TOKEN = re.compile(r"--[^\n]*|/\*.*?\*/|\$\$.*?\$\$|'(?:''|[^'])*'|\"(?:\"\"|[^\"])*\"|[A-Za-z_][A-Za-z_0-9]*|[0-9]+|[^\s]", re.S)


def tokens(sql):
    return [t for t in TOKEN.findall(sql) if not t.startswith(('--', '/*'))]


def scalar(parts):
    if len(parts) == 1 and parts[0].startswith("'"):
        return parts[0][1:-1].replace("''", "'")
    if len(parts) == 1 and parts[0].isdigit():
        return int(parts[0])
    return None  # expressions (e.g. NOW()) are deliberately not evaluated


def inspect_sql(path):
    sql = path.read_text(encoding='utf8')
    ts = tokens(sql)
    tables = {}
    created = []
    i = 0
    while i < len(ts) - 2:
        if ts[i].upper() == 'CREATE' and ts[i+1].upper() == 'TABLE':
            j = i + 2
            if [t.upper() for t in ts[j:j+3]] == ['IF', 'NOT', 'EXISTS']:
                j += 3
            name = ts[j]
            if ts[j+1] == '.':
                name = ts[j+2]
            created.append(name.strip('"'))
        if ts[i].upper() != 'INSERT' or ts[i+1].upper() != 'INTO':
            i += 1
            continue
        j = i + 2
        name = ts[j].strip('"')
        j += 1
        if ts[j] == '.':
            name = ts[j+1].strip('"')
            j += 2
        if ts[j] != '(':
            raise ValueError('Unsupported INSERT syntax in ' + path.name)
        end = ts.index(')', j)
        columns = [t.strip('"') for t in ts[j+1:end] if t != ',']
        j = end + 1
        if ts[j].upper() != 'VALUES':
            raise ValueError('Only VALUES inserts supported: ' + path.name)
        j += 1
        table = tables.setdefault(name, {'insert_statements': 0, 'rows': [], 'columns': []})
        table['insert_statements'] += 1
        table['columns'] = sorted(set(table['columns']) | set(columns))
        while ts[j] == '(':
            j += 1
            depth = 1
            cells, cell = [], []
            while depth:
                t = ts[j]
                j += 1
                if t == '(':
                    depth += 1
                if t == ')':
                    depth -= 1
                if depth == 0:
                    cells.append(scalar(cell))
                elif t == ',' and depth == 1:
                    cells.append(scalar(cell))
                    cell = []
                else:
                    cell.append(t)
            if len(cells) != len(columns):
                raise ValueError('Column/value mismatch: ' + path.name)
            table['rows'].append(dict(zip(columns, cells)))
            if ts[j] != ',':
                break
            j += 1
        i = j
    for table in tables.values():
        ids = [row['id'] for row in table['rows'] if row.get('id') is not None]
        table['rows_without_literal_id'] = len(table['rows']) - len(ids)
        table['row_count'] = len(table.pop('rows'))
        table['unique_id_count'] = len(set(ids))
        table['duplicate_ids'] = [key for key, count in Counter(ids).items() if count > 1]
        table['ids'] = sorted(set(ids), key=str)
    return {'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'created_tables': sorted(set(created)), 'seed_tables': tables}


def probe(url, key, table, metadata_only=False):
    headers = {'apikey': key, 'Authorization': 'Bearer ' + key}
    if not metadata_only:
        headers['Prefer'] = 'count=exact'
    try:
        ids, offset = [], 0
        while True:
            query = '?select=id&order=id&limit=' + ('0' if metadata_only else '1000') + '&offset=' + str(offset)
            request = urllib.request.Request(url + '/rest/v1/' + table + query, headers=headers)
            with urllib.request.urlopen(request, timeout=12) as response:
                rows = json.load(response)
                status = response.status
                content_range = response.headers.get('Content-Range')
            if metadata_only:
                return table, {'http_status': status, 'scope': 'endpoint probe only; no IDs or records fetched'}
            ids.extend(row['id'] for row in rows)
            total = content_range.rsplit('/', 1)[-1] if content_range else None
            complete = total is not None and total.isdigit() and int(total) == len(ids)
            if complete or not rows or total is None or not total.isdigit() or len(ids) > int(total):
                return table, {'http_status': status, 'content_range': content_range, 'returned_ids': ids, 'complete_visible_ids': complete, 'interpretation': 'RLS-visible IDs only; not proof of full table contents; separate pages are not a transactional snapshot'}
            offset += len(rows)
    except urllib.error.HTTPError as error:
        try:
            code = json.loads(error.read()).get('code')
        except (ValueError, AttributeError):
            code = None
        return table, {'http_status': error.code, 'postgrest_code': code, 'interpretation': 'unverified; never infer absence from access failure'}
    except Exception as error:
        return table, {'error_type': type(error).__name__, 'interpretation': 'unverified connectivity'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--live', action='store_true', help='Read-only GET of IDs, using app anon key')
    args = parser.parse_args()
    result = {'checked_at_utc': datetime.now(timezone.utc).isoformat(), 'sql': {p.name: inspect_sql(p) for p in sorted(ROOT.glob('*.sql'))}, 'supabase': {'state': 'not_requested'}}
    if args.live:
        config = (ROOT / 'lib/app/config/supabase_config.dart').read_text(encoding='utf8')
        url = re.search(r"url\s*=\s*'([^']+)'", config).group(1)
        key = re.search(r"anonKey\s*=\s*'([^']+)'", config).group(1)
        tables = sorted({name for doc in result['sql'].values() for name in doc['created_tables'] + list(doc['seed_tables'])})
        ai_tables = ['documents', 'document_chunks', 'recommendations', 'learning_logs', 'quiz_results', 'quiz_answers', 'vocabulary', 'writing_submissions', 'listening_exercises']
        with ThreadPoolExecutor(max_workers=4) as pool:
            result['supabase'] = {'state': 'probed_with_app_anon', 'tables': dict(pool.map(lambda name: probe(url, key, name), tables)), 'ai_endpoints': dict(pool.map(lambda name: probe(url, key, name, metadata_only=True), ai_tables))}
        for doc in result['sql'].values():
            for name, seed in doc['seed_tables'].items():
                remote = result['supabase']['tables'][name]
                if remote.get('complete_visible_ids'):
                    local_ids, remote_ids = set(seed['ids']), set(remote['returned_ids'])
                    seed['live_comparison'] = {'matching_ids': len(local_ids & remote_ids), 'not_visible_ids': sorted(local_ids - remote_ids, key=str), 'remote_ids_outside_this_seed': len(remote_ids - local_ids), 'content_comparison': 'not_performed', 'scope': 'anon RLS-visible rows only; not evidence of physical absence'}
    OUTPUT.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
    for filename, doc in result['sql'].items():
        print(filename, {name: {'rows': table['row_count'], 'unique_ids': table['unique_id_count']} for name, table in doc['seed_tables'].items()})
    if args.live:
        print('Remote:', {table: info.get('http_status', info.get('error_type')) for table, info in result['supabase']['tables'].items()})
    print(OUTPUT.name)


if __name__ == '__main__':
    main()

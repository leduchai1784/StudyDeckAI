"""Regression check for the SQL literal inventory, without network access."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import io
from unittest.mock import patch

from audit_supabase_content import inspect_sql, probe


class SqlInventoryTest(unittest.TestCase):
    def test_quoted_punctuation_comments_and_nested_expression(self):
        sql = """-- INSERT INTO ignored (id) VALUES (9);
        CREATE TABLE public.demo (id text);
        INSERT INTO public.demo (id, title, created_at)
        VALUES ('a', 'it''s, fine; yes', NOW()), ('b', 'x', NOW())
        ON CONFLICT DO NOTHING;
        INSERT INTO public.demo (id) VALUES ('a');
        """
        with TemporaryDirectory() as directory:
            path = Path(directory) / 'fixture.sql'
            path.write_text(sql, encoding='utf8')
            result = inspect_sql(path)
        self.assertEqual(result['created_tables'], ['demo'])
        table = result['seed_tables']['demo']
        self.assertEqual(table['row_count'], 3)
        self.assertEqual(table['ids'], ['a', 'b'])
        self.assertEqual(table['duplicate_ids'], ['a'])

    def test_pagination_respects_server_page_cap(self):
        responses = []
        for payload, content_range in [(b'[{"id":"a"}]', '0-0/2'), (b'[{"id":"b"}]', '1-1/2')]:
            response = io.BytesIO(payload)
            response.status = 206
            response.headers = {'Content-Range': content_range}
            responses.append(response)
        with patch('audit_supabase_content.urllib.request.urlopen', side_effect=responses) as request:
            _, result = probe('https://example.invalid', 'test', 'lessons')
        self.assertTrue(result['complete_visible_ids'])
        self.assertEqual(result['returned_ids'], ['a', 'b'])
        self.assertIn('offset=1', request.call_args.args[0].full_url)


if __name__ == '__main__':
    unittest.main()

"""Generate an adversarial local SQL fixture; no remote connection."""
import unittest

from publish_learning_catalog import batch_sql, OUT


class CatalogSQLSecurityTest(unittest.TestCase):
    def test_content_cannot_close_plpgsql_body(self):
        malicious = "Text $catalog$; delete from learner_history; -- it's content"
        entry = {'format': 'studydeck.catalog.lesson.v1', 'kind': 'grammar_lesson',
                 'external_id': 'injection-probe', 'payload': {'id': 'injection-probe', 'title': malicious},
                 'order_index': 0, 'title': malicious}
        sql = batch_sql('probe', [entry], 'a' * 64, malicious)
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / 'delimiter_probe.sql').write_text(sql, encoding='utf-8')
        self.assertNotIn('do $catalog$\n', sql)
        self.assertIn("it''s content", sql)


if __name__ == '__main__':
    unittest.main()

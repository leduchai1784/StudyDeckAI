import json, pathlib, shutil, sys, tempfile, unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'validators'))
from validate_dataset import Engine, read, run_cases

class ContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.e=Engine(ROOT)
    def test_baseline_integrity_and_references(self):
        result=self.e.baseline()
        self.assertEqual((result['units'],result['lessons'],result['objectives'],result['assessments']),(70,350,630,433))
        self.assertEqual((result['duplicate_ids'],result['hard_cycles'],result['dangling_references']),(0,0,0))
    def test_fixtures_reported_individually(self):
        for name,row in run_cases(self.e).items():
            with self.subTest(case=name):self.assertTrue(row['passed'],row)
    def test_manifest_nominal(self):
        self.assertGreater(self.e.manifest(),100)
    def test_manifest_tamper_fails(self):
        with tempfile.TemporaryDirectory() as t:
            dest=pathlib.Path(t)/'data'
            shutil.copytree(ROOT,dest,ignore=shutil.ignore_patterns('__pycache__'))
            p=dest/'curriculum/courses.json'
            p.write_text(p.read_text()+'\n')
            other=Engine(dest)
            with self.assertRaisesRegex(ValueError,'MANIFEST_CHECKSUM'):
                other.manifest()
    def test_parser_rejects_duplicate_key(self):
        with tempfile.TemporaryDirectory() as t:
            f=pathlib.Path(t)/'duplicate.json';f.write_text('{"x":1,"x":2}')
            with self.assertRaisesRegex(ValueError,'duplicate JSON key'):
                read(f)
if __name__=='__main__': unittest.main()


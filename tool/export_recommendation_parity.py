"""Export synthetic golden cases using the unchanged offline Python ranker.

No Cloud, provider, actual learner data or approval changes. Run from repo root.
"""
from dataclasses import asdict, replace
from datetime import datetime, timezone, timedelta
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from offline_recommendation.data import load_catalog, load_profiles
from offline_recommendation.engine import Ranker, Profile

now = datetime(2026, 12, 15, 12, tzinfo=timezone.utc)
catalog = load_catalog('offline_recommendation/fixtures/catalog.synthetic.json')
profiles = load_profiles('offline_recommendation/fixtures/profiles.synthetic.json')
profiles += [Profile('synthetic.missing'), Profile('synthetic.observed-empty', in_progress={}, due_at={}),
             Profile('synthetic.due', level='A1', completed=(catalog[0].content_id,),
                     due_at={catalog[0].content_id: now-timedelta(days=2)})]
ranker = Ranker()
cases = []
for profile in profiles:
    for method in ('knowledge', 'content', 'hybrid'):
        for allow in (False, True):
            cases.append(dict(name=f'{profile.profile_id}/{method}/{allow}',
                              profile=asdict(profile),
                              method=method, k=5, now=now.isoformat(), allow_synthetic=allow,
                              expected=ranker.rank(catalog, profile, method, 5, now, allow)))
# Explicit fail-closed flags and missing metadata on otherwise eligible fixture.
base = catalog[0]
for field, value in dict(review_status='pending_review', rights_verified=False, usable=False,
                         app_ready=False, expert_approved=False, access_allowed=False,
                         minutes=None, prerequisites=None, level=None).items():
    rows = [replace(base, **{field:value})]
    profile = Profile('synthetic.gates', level='A1')
    cases.append(dict(name='gate/'+field, catalog=[asdict(c) for c in rows], profile=asdict(profile),
                      method='hybrid', k=5, now=now.isoformat(), allow_synthetic=True,
                      expected=ranker.rank(rows, profile, now=now, allow_synthetic=True)))
target = Path('docs/fixtures/recommendation-parity.synthetic.json')
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(json.dumps({'synthetic':True, 'catalog':[asdict(c) for c in catalog],
                              'source':'unchanged offline_recommendation.engine.Ranker',
                              'cases':cases}, default=lambda v:v.isoformat(), ensure_ascii=False, indent=2)+'\n',encoding='utf-8')
print(f'{len(cases)} synthetic parity cases -> {target}')

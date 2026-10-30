#!/usr/bin/env python3
"""Fail unless every hand-written domain/application file is 100% line/function/region covered."""
import json
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parents[1]
reports = list((root / '.build').glob('*/debug/codecov/StillAuthenticator.json'))
if not reports:
    raise SystemExit('No fresh coverage report. Run scripts/test.sh first.')
report = max(reports, key=lambda p: p.stat().st_mtime)
data = json.loads(report.read_text())['data'][0]
files = [f for f in data['files'] if '/Sources/Authenticator' in f['filename']]
expected = set(p.resolve() for p in (root / 'Sources').rglob('*.swift'))
if expected != set(Path(f['filename']).resolve() for f in files):
    raise SystemExit('Coverage report does not contain every production package source.')
failures = []
result = {'scope': 'All hand-written Sources/ production files. SwiftUI/platform adapters are reported separately by Xcode.', 'files': []}
for file in files:
    summary = file['summary']
    result['files'].append({'file': str(Path(file['filename']).relative_to(root)), 'summary': summary})
    stats = []
    for metric in ['lines', 'functions', 'regions']:
        value = summary[metric]
        stats.append(f'{metric} {value["covered"]}/{value["count"]}')
        if value['covered'] != value['count']:
            failures.append(f'{file["filename"]}: {metric}')
    print(f'{Path(file["filename"]).name}: ' + ', '.join(stats))
out = root / 'TestEvidence'
out.mkdir(exist_ok=True)
(out / 'package-coverage.json').write_text(json.dumps(result, indent=2) + '\n')
if failures:
    raise SystemExit('100% gate failed: ' + '; '.join(failures))
print('PASS: 100% lines, functions and regions for every domain/application source file.')

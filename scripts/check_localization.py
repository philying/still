#!/usr/bin/env python3
"""Check complete Chinese/English catalog coverage for every application localization key."""
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]
catalog = json.loads((root/'Still/Resources/Localizable.xcstrings').read_text())['strings']
prefixes = 'action|lock|home|code|add|camera|settings|language|sync|migration|backup|restore|deleted|error|membership'
required = set()
for directory in ['Still', 'Sources/AuthenticatorApplication']:
    for path in (root/directory).rglob('*.swift'):
        source = path.read_text()
        for match in re.finditer(r'"((?:'+prefixes+r')\.[^"\n]*)"', source):
            if re.search(r'system(?:Name|Image):\s*$', source[max(0, match.start()-30):match.start()]):
                continue
            required.add(re.sub(r'\\\([^)]*\)', '%lld', match.group(1)))
missing = required - catalog.keys()
for key, value in catalog.items():
    for language in ['en', 'zh-Hans']:
        if not value.get('localizations', {}).get(language, {}).get('stringUnit', {}).get('value'):
            missing.add(key + ':' + language)
if missing:
    raise SystemExit('Missing localizations: '+', '.join(sorted(missing)))
print(f'PASS: {len(required)} referenced keys; {len(catalog)} catalog entries have Chinese and English translations.')

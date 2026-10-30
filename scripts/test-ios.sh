#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
device_name="${1:-iPhone 18 Pro}"
simulator_id="$(python3 - "$device_name" <<'PY'
import json, subprocess, sys
name = sys.argv[1]
def sim(*args): return subprocess.check_output(['xcrun', 'simctl', *args], text=True)
runtimes = [r for r in json.loads(sim('list','runtimes','-j'))['runtimes'] if r.get('isAvailable') and '.iOS-' in r['identifier']]
if not runtimes:
    raise SystemExit('No iOS runtime. Install with: xcodebuild -downloadPlatform iOS -architectureVariant arm64')
runtime = max(runtimes, key=lambda r: tuple(map(int, r['version'].split('.'))))
devices = json.loads(sim('list','devices','available','-j'))['devices'].get(runtime['identifier'], [])
matching = [d for d in devices if d['name'] in [name, 'STILL '+name]]
if matching:
    print(matching[0]['udid'])
else:
    types = json.loads(sim('list','devicetypes','-j'))['devicetypes']
    device_type = next((d['identifier'] for d in types if d['name'] == name), None)
    if not device_type: raise SystemExit('Requested simulator device type is unavailable: '+name)
    print(sim('create','STILL '+name, device_type, runtime['identifier']).strip())
PY
)"
mkdir -p TestEvidence
result="TestEvidence/$(echo "$device_name" | tr ' ' '-')-$(date +%Y%m%d-%H%M%S).xcresult"
xcodebuild -project Still.xcodeproj -scheme Still \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath DerivedData -enableCodeCoverage YES \
    -resultBundlePath "$result" CODE_SIGNING_ALLOWED=NO test
xcrun xccov view --report --json "$result" > "${result%.xcresult}-coverage.json"
echo "Native UI tests and complete app coverage: $result"

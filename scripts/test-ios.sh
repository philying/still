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
devices = json.loads(sim('list','devices','available','-j'))['devices']
for runtime in sorted(runtimes, key=lambda r: tuple(map(int, r['version'].split('.'))), reverse=True):
    matching = [d for d in devices.get(runtime['identifier'], []) if d['name'] in [name, 'STILL '+name]]
    if matching:
        print(matching[0]['udid'])
        break
    supported = next((t for t in runtime.get('supportedDeviceTypes', []) if t['name'] == name), None)
    if supported:
        print(sim('create', 'STILL '+name, supported['identifier'], runtime['identifier']).strip())
        break
else:
    raise SystemExit('No installed iOS runtime supports the requested simulator: '+name)
PY
)"
mkdir -p TestEvidence
result="TestEvidence/$(echo "$device_name" | tr ' ' '-')-$(date +%Y%m%d-%H%M%S).xcresult"
xcodebuild -project Still.xcodeproj -scheme Still \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath DerivedData -parallel-testing-enabled NO -enableCodeCoverage YES \
    -resultBundlePath "$result" CODE_SIGNING_ALLOWED=NO test
xcrun xccov view --report --json "$result" > "${result%.xcresult}-coverage.json"
echo "Native UI tests and complete app coverage: $result"

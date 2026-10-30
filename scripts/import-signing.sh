#!/bin/bash
set -euo pipefail
: "${CERTIFICATE_BASE64:?Missing distribution certificate}"
: "${CERTIFICATE_PASSWORD:?Missing certificate password}"
: "${PROFILE_BASE64:?Missing provisioning profile}"
: "${KEYCHAIN_PASSWORD:?Missing temporary keychain password}"
python3 - <<'PY'
import base64,os
from pathlib import Path
for env,name in [('CERTIFICATE_BASE64','still-signing.p12'),('PROFILE_BASE64','still-profile.mobileprovision')]:
 p=Path(os.environ['RUNNER_TEMP'])/name
 p.write_bytes(base64.b64decode(os.environ[env],validate=True)); p.chmod(0o600)
PY
keychain="$RUNNER_TEMP/still-signing.keychain-db"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$keychain"
security import "$RUNNER_TEMP/still-signing.p12" -P "$CERTIFICATE_PASSWORD" -A -t cert -f pkcs12 -k "$keychain"
security set-key-partition-list -S apple-tool:,apple:,codesign: -k "$KEYCHAIN_PASSWORD" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"
security cms -D -i "$RUNNER_TEMP/still-profile.mobileprovision" > "$RUNNER_TEMP/still-profile.plist"
python3 - <<'PY'
import os,plistlib,shutil,re
from pathlib import Path
p=plistlib.loads((Path(os.environ['RUNNER_TEMP'])/'still-profile.plist').read_bytes())
team=os.environ['APPLE_TEAM_ID']; bundle=os.environ['APP_BUNDLE_ID']; name=os.environ['APP_PROFILE_NAME']
if not re.fullmatch(r'[A-Z0-9]{10}',team): raise SystemExit('Invalid team ID')
if not re.fullmatch(r'[A-Za-z0-9.-]+',bundle): raise SystemExit('Invalid bundle ID')
if not re.fullmatch(r'[A-Za-z0-9 _.-]+',name): raise SystemExit('Unsupported profile name characters')
if team not in p['TeamIdentifier'] or p['Name']!=name: raise SystemExit('Profile identity mismatch')
if p['Entitlements']['application-identifier']!=team+'.'+bundle: raise SystemExit('Profile bundle mismatch')
if p.get('ProvisionedDevices') or p.get('ProvisionsAllDevices'): raise SystemExit('An App Store distribution profile is required')
dest=Path.home()/'Library/MobileDevice/Provisioning Profiles'/(p['UUID']+'.mobileprovision')
dest.parent.mkdir(parents=True,exist_ok=True)
shutil.copyfile(Path(os.environ['RUNNER_TEMP'])/'still-profile.mobileprovision',dest)
(Path(os.environ['RUNNER_TEMP'])/'still-profile-path').write_text(str(dest))
PY
rm -f "$RUNNER_TEMP/still-profile.plist"

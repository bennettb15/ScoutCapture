#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ssd_root="/Volumes/Samsung 4TB/Codex/tmp"
pilot_root="${ssd_root}/ScoutCapture/live-pilot"
derived_data="${ssd_root}/DerivedData/LivePilot"
app_path="${derived_data}/Build/Products/Debug-iphonesimulator/ScoutCapture.app"
publishable_key="${SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY:-}"

if [[ ! -d "/Volumes/Samsung 4TB" ]]; then
  echo "Samsung SSD is not mounted." >&2
  exit 1
fi
if [[ -z "${publishable_key}" || "${publishable_key}" == *$'\n'* ]]; then
  echo "Set a single-line SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY before building." >&2
  exit 1
fi
mkdir -p "${pilot_root}"
export SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY="${publishable_key}"
python3 - "${repo_root}/ScoutCapture/Info.plist" "${pilot_root}/Info-Live.plist" <<'PY'
import os
import plistlib
import sys
from pathlib import Path

source, target = map(Path, sys.argv[1:])
with source.open("rb") as stream:
    values = plistlib.load(stream)
values["SCOUTCAPTURE_BACKEND_PROFILE"] = "live"
values["CFBundleDisplayName"] = "Scout 2 Live Pilot"
values["SUPABASE_URL"] = "https://chlvazmtucoszicehtnm.supabase.co"
values["SUPABASE_ANON_KEY"] = os.environ["SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY"]
with target.open("wb") as stream:
    plistlib.dump(values, stream)
PY

xcodebuild \
  -project "${repo_root}/ScoutCapture.xcodeproj" \
  -scheme ScoutCapture \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "${derived_data}" \
  -jobs 1 \
  CODE_SIGNING_ALLOWED=NO \
  INFOPLIST_FILE="${pilot_root}/Info-Live.plist" \
  INFOPLIST_KEY_CFBundleDisplayName="Scout 2 Live Pilot" \
  PRODUCT_BUNDLE_IDENTIFIER=com.scoutsystems.scoutcapture.v2livepilot \
  build > "${pilot_root}/build.log" 2>&1

python3 - "${app_path}/Info.plist" <<'PY'
import plistlib
import sys
from pathlib import Path

with Path(sys.argv[1]).open("rb") as stream:
    values = plistlib.load(stream)
expected = {
    "CFBundleIdentifier": "com.scoutsystems.scoutcapture.v2livepilot",
    "CFBundleShortVersionString": "2.0.0",
    "CFBundleVersion": "1",
    "SUPABASE_URL": "https://chlvazmtucoszicehtnm.supabase.co",
    "SCOUTCAPTURE_BACKEND_PROFILE": "live",
    "CFBundleDisplayName": "Scout 2 Live Pilot",
}
for key, value in expected.items():
    if str(values.get(key)) != value:
        raise SystemExit(f"Unexpected {key} in live pilot bundle")
if values.get("SUPABASE_ANON_KEY") != __import__("os").environ["SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY"]:
    raise SystemExit("Live publishable key mismatch in pilot bundle")
print("Validated unsigned 2.0 live pilot bundle; no app was installed")
PY

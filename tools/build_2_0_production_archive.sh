#!/usr/bin/env bash
set -euo pipefail

mode="${1:---check}"
if [[ "${mode}" != "--check" && "${mode}" != "--archive" ]]; then
  echo "Usage: $0 [--check|--archive]" >&2
  exit 2
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ssd_root="/Volumes/Samsung 4TB/Codex/tmp"
release_root="${ssd_root}/ScoutCapture/2.0-production-candidate"
derived_data="${ssd_root}/DerivedData/ProductionRelease"
build_number="${SCOUTCAPTURE_BUILD_NUMBER:-1}"
version="2.0.1"
archive_path="${release_root}/ScoutCapture-${version}-${build_number}-production.xcarchive"
info_path="${release_root}/Info-Live-Production-${build_number}.plist"
log_path="${release_root}/archive-production-${build_number}.log"
live_url="https://chlvazmtucoszicehtnm.supabase.co"
bundle_id="com.scoutsystems.scoutcapture.dev"

if [[ ! -d "/Volumes/Samsung 4TB" ]]; then
  echo "Samsung SSD is not mounted; refusing to build on the internal drive." >&2
  exit 1
fi
if [[ ! "${build_number}" =~ ^[1-9][0-9]*$ ]]; then
  echo "SCOUTCAPTURE_BUILD_NUMBER must be a positive integer." >&2
  exit 1
fi
python3 - "${repo_root}/ScoutCapture/Assets.xcassets/AppIconProduction.appiconset" <<'PY'
import json
import sys
from pathlib import Path
icon_set = Path(sys.argv[1])
contents = json.loads((icon_set / "Contents.json").read_text())
images = [row["filename"] for row in contents["images"] if row.get("filename")]
if not images or any("Red" in name or not (icon_set / name).is_file() for name in images):
    raise SystemExit("Production icon asset is missing or points to a red test image")
PY

if [[ "${mode}" == "--check" ]]; then
  echo "Production archive settings ready: ${version} (${build_number}), ${bundle_id}, live backend, AppIconProduction."
  echo "Run with --archive and SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY to create a local archive."
  exit 0
fi

publishable_key="${SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY:-}"
if [[ -z "${publishable_key}" || "${publishable_key}" == *$'\n'* ]]; then
  echo "Set a single-line SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY before archiving." >&2
  exit 1
fi
if [[ -e "${archive_path}" ]]; then
  echo "Archive already exists: ${archive_path}. Increment SCOUTCAPTURE_BUILD_NUMBER for a new upload." >&2
  exit 1
fi
mkdir -p "${release_root}" "${derived_data}"
export SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY="${publishable_key}"
python3 - "${repo_root}/ScoutCapture/Info.plist" "${info_path}" "${live_url}" <<'PY'
import os
import plistlib
import sys
from pathlib import Path
source, target = map(Path, sys.argv[1:3])
with source.open("rb") as stream:
    values = plistlib.load(stream)
values["SCOUTCAPTURE_BACKEND_PROFILE"] = "live"
values["CFBundleDisplayName"] = "Scout Capture"
values["SUPABASE_URL"] = sys.argv[3]
values["SUPABASE_ANON_KEY"] = os.environ["SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY"]
with target.open("wb") as stream:
    plistlib.dump(values, stream)
PY

xcodebuild \
  -project "${repo_root}/ScoutCapture.xcodeproj" \
  -scheme ScoutCapture \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "${derived_data}" \
  -archivePath "${archive_path}" \
  -jobs 1 \
  INFOPLIST_FILE="${info_path}" \
  INFOPLIST_KEY_CFBundleDisplayName="Scout Capture" \
  PRODUCT_BUNDLE_IDENTIFIER="${bundle_id}" \
  ASSETCATALOG_COMPILER_APPICON_NAME=AppIconProduction \
  MARKETING_VERSION="${version}" \
  CURRENT_PROJECT_VERSION="${build_number}" \
  archive > "${log_path}" 2>&1

python3 - "${archive_path}/Products/Applications/ScoutCapture.app/Info.plist" "${version}" "${build_number}" "${bundle_id}" "${live_url}" <<'PY'
import os
import plistlib
import sys
from pathlib import Path
with Path(sys.argv[1]).open("rb") as stream:
    values = plistlib.load(stream)
expected = {
    "CFBundleShortVersionString": sys.argv[2],
    "CFBundleVersion": sys.argv[3],
    "CFBundleIdentifier": sys.argv[4],
    "SUPABASE_URL": sys.argv[5],
    "SCOUTCAPTURE_BACKEND_PROFILE": "live",
    "CFBundleDisplayName": "Scout Capture",
    "SUPABASE_ANON_KEY": os.environ["SCOUTCAPTURE_LIVE_PUBLISHABLE_KEY"],
}
for key, value in expected.items():
    if str(values.get(key)) != value:
        raise SystemExit(f"Unexpected {key} in production archive")
for variant in ("CFBundleIcons", "CFBundleIcons~ipad"):
    icon = values.get(variant, {}).get("CFBundlePrimaryIcon", {})
    if icon.get("CFBundleIconName") != "AppIconProduction":
        raise SystemExit(f"Unexpected {variant} in production archive")
print("Validated production archive: version, bundle ID, live backend, publishable key, and blue icon selection.")
PY
printf 'Archive: %s\n' "${archive_path}"

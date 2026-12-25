#!/usr/bin/env bash
# Builds Zalla for the simulator, runs unit tests and UI tests, and saves screenshots.
# No Apple team, no provisioning profile, no App Store Connect.
set -euo pipefail

cd "$(dirname "$0")/.."
export HOMEBREW_NO_AUTO_UPDATE=1
export NSUnbufferedIO=YES

SHOTS="$PWD/artifacts/ios-screenshots"
mkdir -p "$SHOTS" artifacts
INFO="$SHOTS/run-info.txt"

pick_xcode() {
  python3 - <<'PY'
import glob, os, re
best = None
for path in glob.glob("/Applications/Xcode*.app"):
    nums = [int(n) for n in re.findall(r"\d+", os.path.basename(path))]
    if not nums or nums[0] < 26:
        continue
    ver = tuple(nums)
    if best is None or ver > best[0]:
        best = (ver, path)
print(best[1] if best else "/Applications/Xcode.app")
PY
}

XCODE_APP="$(pick_xcode)"
export DEVELOPER_DIR="$XCODE_APP/Contents/Developer"
sudo xcode-select -s "$DEVELOPER_DIR"
{
  echo "xcode=$XCODE_APP"
  xcodebuild -version
  xcrun simctl list runtimes
} | tee "$INFO"

if ! command -v xcodegen >/dev/null 2>&1; then
  brew install xcodegen
fi
xcodegen generate

# ImageMagick is optional. Intel Homebrew builds it from source and can exit after a link conflict.
# The huge-image fixture only needs a solid JPEG, which sips can write.
if [ ! -f tools/ios-preview-fixtures/huge.jpg ]; then
  python3 - <<'PY'
from pathlib import Path
width = height = 4096
ppm = Path("/tmp/zalla-huge.ppm")
with ppm.open("wb") as handle:
    handle.write(f"P6\n{width} {height}\n255\n".encode())
    handle.write(bytes((0xC0, 0x39, 0x2B)) * (width * height))
PY
  sips -s format jpeg /tmp/zalla-huge.ppm --out tools/ios-preview-fixtures/huge.jpg >/dev/null
fi

python3 tools/ios-preview-server.py 8765 >"$SHOTS/preview-server.log" 2>&1 &
SERVER_PID=$!
trap 'kill "$SERVER_PID" >/dev/null 2>&1 || true' EXIT
SERVER_OK=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if curl -fsS "http://127.0.0.1:8765/fixed-dark.html" >/dev/null; then
    SERVER_OK=1
    break
  fi
  sleep 0.3
done
if [ "$SERVER_OK" -ne 1 ]; then
  echo "The local preview server did not start." | tee -a "$INFO"
  cat "$SHOTS/preview-server.log" || true
  exit 1
fi
echo "http://127.0.0.1:8765" > artifacts/ios-preview-base.txt
export ZALLA_SCREENSHOT_DIR="$SHOTS"

DEVICE_LINE="$(python3 - <<'PY'
import json, subprocess
raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
data = json.loads(raw)
best = None
for runtime, devices in data.get("devices", {}).items():
    if "iOS" not in runtime:
        continue
    tail = runtime.split("iOS-")[-1]
    parts = tuple(int(p) for p in tail.split("-") if p.isdigit())
    if not parts or parts[0] < 26:
        continue
    for device in devices:
        if not device.get("isAvailable", True):
            continue
        name = device["name"]
        if not name.startswith("iPhone"):
            continue
        rank = 3 if name == "iPhone 17" else 2 if name.startswith("iPhone 17") else 1
        key = (parts, rank)
        if best is None or key > best[0]:
            best = (key, device["udid"], name, ".".join(str(p) for p in parts))
if not best:
    raise SystemExit("No iPhone simulator on iOS 26 or newer")
print("|".join([best[1], best[2], best[3]]))
PY
)"
UDID="${DEVICE_LINE%%|*}"
REST="${DEVICE_LINE#*|}"
DEVICE_NAME="${REST%%|*}"
DEVICE_OS="${REST##*|}"
echo "simulator=$DEVICE_NAME iOS $DEVICE_OS $UDID" | tee -a "$INFO"
DEST="platform=iOS Simulator,id=$UDID"

defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
killall Simulator >/dev/null 2>&1 || true
xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
xcrun simctl erase "$UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
# Leave the simulator on Light. Tests that need a dark Zalla pass -zallaAppearance Dark.
# Audit 7 keeps Appearance on System, so it follows this Light setting.
xcrun simctl ui "$UDID" appearance light || true
xcrun simctl privacy "$UDID" grant photos com.zalla.browser || true
xcrun simctl privacy "$UDID" grant camera com.zalla.browser || true
xcrun simctl privacy "$UDID" grant microphone com.zalla.browser || true
xcrun simctl biometry "$UDID" enroll || true

SIGN_NONE=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="")
SIGN_ADHOC=(CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=YES DEVELOPMENT_TEAM="")
SIGN=("${SIGN_NONE[@]}")

run_xcode() {
  local config="$1"
  local action="$2"
  shift 2
  xcodebuild "$action" \
    -project Zalla.xcodeproj \
    -scheme Zalla \
    -configuration "$config" \
    -destination "$DEST" \
    -derivedDataPath DerivedData \
    COMPILER_INDEX_STORE_ENABLE=NO \
    "$@"
}

set +e
run_xcode Release build "${SIGN_NONE[@]}" >"$SHOTS/release-build.log" 2>&1
RELEASE_STATUS=$?
set -e
if [ "$RELEASE_STATUS" -ne 0 ]; then
  if grep -E -q "requires a development team|CodeSign error|No profiles|No signing certificate|errSec|Provisioning profile" "$SHOTS/release-build.log"; then
    echo "Release build needs an ad hoc simulator signature. Retrying without a team." | tee -a "$INFO"
    SIGN=("${SIGN_ADHOC[@]}")
    run_xcode Release build "${SIGN_ADHOC[@]}" >"$SHOTS/release-build.log" 2>&1
  else
    echo "Release build failed. See artifacts/ios-screenshots/release-build.log" | tee -a "$INFO"
    tail -n 80 "$SHOTS/release-build.log"
    exit "$RELEASE_STATUS"
  fi
fi

BIN="$(find DerivedData/Build/Products/Release-iphonesimulator -type f -name Zalla -path '*.app/Zalla' -print -quit)"
if [ -z "$BIN" ]; then
  echo "The Release app binary was not produced." | tee -a "$INFO"
  exit 1
fi
if strings "$BIN" | grep -q "zallaSkipOnboarding"; then
  echo "The Release app still contains the debug launch flag." | tee -a "$INFO"
  exit 1
fi
echo "release binary has no debug launch flag" | tee -a "$INFO"

set +e
# Timeouts stop a stuck UI test from holding the simulator job open.
run_xcode Debug test \
  -parallel-testing-enabled NO \
  -maximum-concurrent-test-simulator-destinations 1 \
  -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 600 \
  -maximum-test-execution-time-allowance 2400 \
  -skip-testing:ZallaUITests/AppStoreCaptureTests \
  "${SIGN[@]}" \
  2>&1 | tee "$SHOTS/xcodebuild.log"
TEST_STATUS=${PIPESTATUS[0]}
set -e
echo "xcodebuild test exit $TEST_STATUS" | tee -a "$INFO"

# App Store captures use their own simulator so the QA suite can stay on iPhone 17.
APPSTORE_LINE="$(python3 - <<'PY'
import json, subprocess
raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
data = json.loads(raw)
best = None
fallback = None
for runtime, devices in data.get("devices", {}).items():
    if "iOS" not in runtime:
        continue
    tail = runtime.split("iOS-")[-1]
    parts = tuple(int(p) for p in tail.split("-") if p.isdigit())
    if not parts or parts[0] < 26:
        continue
    for device in devices:
        if not device.get("isAvailable", True):
            continue
        name = device["name"]
        row = (parts, device["udid"], name, ".".join(str(p) for p in parts))
        if name == "iPhone 17 Pro Max" and (best is None or parts > best[0]):
            best = row
        if name == "iPhone 17" and (fallback is None or parts > fallback[0]):
            fallback = row
chosen = best or fallback
if not chosen:
    raise SystemExit("No iPhone 17 Pro Max or iPhone 17 simulator on iOS 26 or newer")
print("|".join([chosen[1], chosen[2], chosen[3]]))
PY
)"
APPSTORE_UDID="${APPSTORE_LINE%%|*}"
APPSTORE_REST="${APPSTORE_LINE#*|}"
APPSTORE_NAME="${APPSTORE_REST%%|*}"
APPSTORE_OS="${APPSTORE_REST##*|}"
echo "appstore simulator=$APPSTORE_NAME iOS $APPSTORE_OS $APPSTORE_UDID" | tee -a "$INFO"
if [ "$APPSTORE_UDID" != "$UDID" ]; then
  xcrun simctl boot "$APPSTORE_UDID" || true
  xcrun simctl bootstatus "$APPSTORE_UDID" -b
fi
xcrun simctl ui "$APPSTORE_UDID" appearance dark || true
if ! xcrun simctl status_bar "$APPSTORE_UDID" override \
  --time "9:41" \
  --dataNetwork wifi \
  --wifiMode active \
  --wifiBars 3 \
  --cellularMode active \
  --cellularBars 4 \
  --batteryState charged \
  --batteryLevel 100; then
  echo "Could not set the App Store status bar." | tee -a "$INFO"
  exit 1
fi

# The burn confirmation tap waits for the fire to finish, so a watcher captures
# the simulator after the test marks the burn ready. xcodebuild stays in the
# foreground, the same way the earlier App Store screenshots were taken.
rm -f "$SHOTS/appstore/burn-ready" "$SHOTS/appstore"/burn-sample-*.png
(
  for _ in $(seq 1 12000); do
    if [ -f "$SHOTS/appstore/burn-ready" ]; then
      sleep 0.15
      for n in 1 2 3 4 5 6 7 8; do
        xcrun simctl io "$APPSTORE_UDID" screenshot "$SHOTS/appstore/burn-sample-$n.png" >/dev/null 2>&1 || true
      done
      exit 0
    fi
    sleep 0.05
  done
) &
BURN_WATCH_PID=$!

set +e
xcodebuild test \
  -project Zalla.xcodeproj \
  -scheme Zalla \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$APPSTORE_UDID" \
  -derivedDataPath DerivedData \
  -parallel-testing-enabled NO \
  -maximum-concurrent-test-simulator-destinations 1 \
  -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 600 \
  -maximum-test-execution-time-allowance 900 \
  -only-testing:ZallaUITests/AppStoreCaptureTests \
  COMPILER_INDEX_STORE_ENABLE=NO \
  "${SIGN[@]}" \
  2>&1 | tee "$SHOTS/appstore-xcodebuild.log"
APPSTORE_STATUS=${PIPESTATUS[0]}
set -e
kill "$BURN_WATCH_PID" 2>/dev/null || true
wait "$BURN_WATCH_PID" 2>/dev/null || true
echo "appstore xcodebuild test exit $APPSTORE_STATUS" | tee -a "$INFO"
xcrun simctl status_bar "$APPSTORE_UDID" clear || true

APPSTORE_DIR="$SHOTS/appstore"
MISSING=0
for name in zalla-gg newtab-space newtab-volcano theme-packs app-icon burn-volcano theme-list settings-home privacy-security menu-bottom paywall; do
  file="$APPSTORE_DIR/${name}.png"
  if [ ! -s "$file" ]; then
    echo "missing appstore/${name}.png" | tee -a "$INFO"
    MISSING=1
    continue
  fi
  size="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixelWidth|pixelHeight/ { printf "%s ", $2 }')"
  echo "appstore/${name}.png $size" | tee -a "$INFO"
  if [ "$name" = "burn-volcano" ] && [ "$(wc -c < "$file" | tr -d ' ')" -lt 200000 ]; then
    echo "appstore/burn-volcano.png is too small to be a flame frame" | tee -a "$INFO"
    MISSING=1
  fi
done
if [ "$APPSTORE_STATUS" -ne 0 ] || [ "$MISSING" -ne 0 ]; then
  TEST_STATUS=1
fi

montage_area() {
  local dir="$1"
  local name
  name="$(basename "$dir")"
  local geom="220x480+4+4"
  if [ "$name" = "browsing" ] || [ "$name" = "audits" ]; then
    geom="300x650+6+6"
  fi
  local files=()
  while IFS= read -r file; do
    files+=("$file")
  done < <(find "$dir" -maxdepth 1 -name '*.png' | sort)
  if [ "${#files[@]}" -eq 0 ]; then
    return
  fi
  if command -v magick >/dev/null 2>&1; then
    magick montage "${files[@]}" -tile 4x -geometry "$geom" -background '#111111' -fill white \
      -pointsize 14 -label '%t' "$SHOTS/contact-sheets/${name}.png" || true
  fi
}

mkdir -p "$SHOTS/contact-sheets"
shopt -s nullglob
for dir in "$SHOTS"/*/; do
  [ "$(basename "$dir")" = "contact-sheets" ] && continue
  montage_area "$dir"
done
shopt -u nullglob
export SHOTS
BEFORE_DIR="$PWD/tools/ios-preview-before"
if [ -d "$BEFORE_DIR" ]; then
  mkdir -p "$SHOTS/before"
  cp "$BEFORE_DIR"/*.png "$SHOTS/before/" 2>/dev/null || true
fi
python3 - <<'PY'
import os, shutil, subprocess
shots = os.environ["SHOTS"]
before = os.path.join(shots, "before")
after = os.path.join(shots, "fixes")
out = os.path.join(shots, "contact-sheets", "fixes.png")
pairs = []
seen = set()
if os.path.isdir(before):
    for name in sorted(os.listdir(before)):
        if not name.endswith(".png"):
            continue
        seen.add(name)
        left = os.path.join(before, name)
        right = os.path.join(after, name)
        if os.path.isfile(right):
            pairs.extend([left, right])
        else:
            pairs.append(left)
if os.path.isdir(after):
    for name in sorted(os.listdir(after)):
        if name.endswith(".png") and name not in seen:
            pairs.append(os.path.join(after, name))
if pairs and shutil.which("magick"):
    subprocess.run(["magick", "montage", *pairs, "-tile", "2x", "-geometry", "280x600+8+8",
                    "-background", "#111111", "-fill", "white", "-pointsize", "16", "-label", "%t", out],
                   check=False)
polish = os.path.join(shots, "polish")
polish_out = os.path.join(shots, "contact-sheets", "polish-101.png")
if os.path.isdir(polish):
    files = [os.path.join(polish, name) for name in sorted(os.listdir(polish)) if name.endswith(".png")]
    if files:
        if shutil.which("magick"):
            subprocess.run(["magick", "montage", *files, "-tile", "2x", "-geometry", "280x600+8+8",
                            "-background", "#111111", "-fill", "white", "-pointsize", "16", "-label", "%t", polish_out],
                           check=False)
PY

if command -v magick >/dev/null 2>&1 && compgen -G "$SHOTS/contact-sheets/*.png" >/dev/null; then
  magick montage "$SHOTS/contact-sheets"/*.png -tile 2x -geometry 900x+10+10 \
    -background '#111111' "$SHOTS/contact-sheets/index.png" || true
fi

exit "$TEST_STATUS"

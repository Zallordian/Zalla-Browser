#!/bin/bash
# Install the Xcode Metal Toolchain on Codemagic macOS builders.
# Xcode 26/27 can download MetalToolchain and still leave `xcrun metal` unusable
# in headless CI when the asset build (for example 27B47) does not match Xcode
# (for example 27B52) or when the DMG is not auto-mounted.
set -euo pipefail

metal_ready() {
  xcrun metal --version >/dev/null 2>&1
}

print_metal_version() {
  echo "Metal Toolchain is available:"
  xcrun metal --version
}

first_path() {
  # Print the first matching path from stdin without tripping pipefail on SIGPIPE.
  awk 'NF { print; exit }'
}

find_metal_dmg() {
  local download_log="${1:-}"
  local dmg=""

  if [ -n "$download_log" ] && [ -f "$download_log" ]; then
    dmg="$(grep -E 'Downloaded asset to:' "$download_log" | sed -E 's/.*Downloaded asset to:[[:space:]]*//' | first_path || true)"
    if [ -n "$dmg" ] && [ -f "$dmg" ]; then
      printf '%s\n' "$dmg"
      return 0
    fi
    if [ -n "$dmg" ]; then
      echo "Download log named a DMG that is not readable yet: $dmg" >&2
    fi
  fi

  echo "Searching /System/Library/AssetsV2/com_apple_MobileAsset_MetalToolchain for a .dmg..." >&2
  dmg="$(find /System/Library/AssetsV2/com_apple_MobileAsset_MetalToolchain -type f -name '*.dmg' 2>/dev/null | first_path || true)"
  if [ -z "$dmg" ]; then
    dmg="$(sudo find /System/Library/AssetsV2/com_apple_MobileAsset_MetalToolchain -type f -name '*.dmg' 2>/dev/null | first_path || true)"
  fi
  if [ -n "$dmg" ] && [ -f "$dmg" ]; then
    printf '%s\n' "$dmg"
    return 0
  fi
  return 1
}

install_from_dmg() {
  local DMG="$1"
  local xctoolchain=""
  local dest_dir
  local dest

  echo "Using Metal Toolchain DMG: $DMG"
  mkdir -p /tmp/metal-toolchain-mnt
  hdiutil detach /tmp/metal-toolchain-mnt >/dev/null 2>&1 || true

  if ! hdiutil attach -nobrowse -readonly -mountpoint /tmp/metal-toolchain-mnt "$DMG"; then
    echo "Retrying DMG attach with sudo..."
    sudo hdiutil attach -nobrowse -readonly -mountpoint /tmp/metal-toolchain-mnt "$DMG"
  fi

  xctoolchain="$(find /tmp/metal-toolchain-mnt -name 'Metal.xctoolchain' 2>/dev/null | first_path || true)"
  if [ -z "$xctoolchain" ]; then
    echo "Metal.xctoolchain was not found under /tmp/metal-toolchain-mnt:"
    find /tmp/metal-toolchain-mnt -maxdepth 5 -print || true
    hdiutil detach /tmp/metal-toolchain-mnt >/dev/null 2>&1 || hdiutil detach /tmp/metal-toolchain-mnt -force >/dev/null 2>&1 || true
    return 1
  fi

  dest_dir="$(xcode-select -p)/Toolchains"
  dest="$dest_dir/Metal.xctoolchain"
  echo "Installing $xctoolchain -> $dest"
  if mkdir -p "$dest_dir" 2>/dev/null && rm -rf "$dest" 2>/dev/null && cp -R "$xctoolchain" "$dest" 2>/dev/null; then
    echo "Copied Metal.xctoolchain without sudo."
  else
    sudo mkdir -p "$dest_dir"
    sudo rm -rf "$dest"
    sudo cp -R "$xctoolchain" "$dest"
  fi

  hdiutil detach /tmp/metal-toolchain-mnt >/dev/null 2>&1 || hdiutil detach /tmp/metal-toolchain-mnt -force >/dev/null 2>&1 || sudo hdiutil detach /tmp/metal-toolchain-mnt -force >/dev/null 2>&1 || true
}

import_exported_toolchain() {
  local import_path=""
  local metadata=""
  local xcode_build=""
  local current=""

  echo "Exporting Metal Toolchain to /tmp/MetalExport..."
  rm -rf /tmp/MetalExport
  mkdir -p /tmp/MetalExport
  xcodebuild -downloadComponent metalToolchain -exportPath /tmp/MetalExport

  import_path="$(find /tmp/MetalExport -maxdepth 2 -type d -name '*.exportedBundle' 2>/dev/null | first_path || true)"
  if [ -z "$import_path" ]; then
    import_path="/tmp/MetalExport"
  fi

  metadata="$(find "$import_path" -name 'ExportMetadata.plist' 2>/dev/null | first_path || true)"
  xcode_build="$(xcodebuild -version | awk '/Build version/ { print $3; exit }')"
  echo "Xcode build ID: ${xcode_build:-<unknown>}"

  if [ -z "$metadata" ] || [ -z "$xcode_build" ]; then
    echo "Could not patch ExportMetadata.plist (metadata=${metadata:-missing}, build=${xcode_build:-missing})."
  else
    echo "Patching $metadata buildUpdateVersion to $xcode_build"
    current="$(/usr/libexec/PlistBuddy -c 'Print :buildUpdateVersion' "$metadata" 2>/dev/null || true)"
    echo "Current buildUpdateVersion: ${current:-<missing>}"
    if [ -n "$current" ] && [ "$current" != "$xcode_build" ]; then
      sed -i '' -e "s/${current}/${xcode_build}/g" "$metadata"
    fi
    if ! /usr/libexec/PlistBuddy -c "Set :buildUpdateVersion $xcode_build" "$metadata" 2>/dev/null; then
      /usr/libexec/PlistBuddy -c "Add :buildUpdateVersion string $xcode_build" "$metadata"
    fi
  fi

  echo "Importing Metal Toolchain from $import_path"
  if ! xcodebuild -importComponent metalToolchain -importPath "$import_path"; then
    echo "Retrying import with sudo..."
    sudo xcodebuild -importComponent metalToolchain -importPath "$import_path"
  fi

  # Refresh the per-user Xcode-to-Metal mapping used by xcrun.
  xcodebuild -showComponent MetalToolchain || true
}

echo "Xcode: $(xcode-select -p)"
xcodebuild -version || true

if metal_ready; then
  echo "Metal Toolchain is already installed."
  print_metal_version
  exit 0
fi

echo "Metal Toolchain is missing; downloading..."
DOWNLOAD_LOG="$(mktemp)"
set +e
xcodebuild -downloadComponent MetalToolchain 2>&1 | tee "$DOWNLOAD_LOG"
DOWNLOAD_RC=${PIPESTATUS[0]}
set -e
if [ "$DOWNLOAD_RC" -ne 0 ]; then
  echo "xcodebuild -downloadComponent MetalToolchain exited with $DOWNLOAD_RC"
fi

if metal_ready; then
  echo "Metal Toolchain is available after download."
  print_metal_version
  exit 0
fi

echo "xcrun metal still failed after download; mounting the downloaded DMG..."
DMG=""
if DMG="$(find_metal_dmg "$DOWNLOAD_LOG")"; then
  install_from_dmg "$DMG" || true
else
  echo "No Metal Toolchain DMG was found after download."
fi

if metal_ready; then
  echo "Metal Toolchain is available after installing Metal.xctoolchain."
  print_metal_version
  exit 0
fi

echo "xcrun metal still failed after copying Metal.xctoolchain; trying export/import fallback..."
import_exported_toolchain || true

echo "Verifying Metal Toolchain..."
if ! metal_ready; then
  echo "Metal Toolchain is still unavailable after download, DMG install, and import fallback."
  xcodebuild -showComponent MetalToolchain || true
  ls -la "$(xcode-select -p)/Toolchains" || true
  find /System/Library/AssetsV2/com_apple_MobileAsset_MetalToolchain -name '*.dmg' 2>/dev/null || true
  exit 1
fi

print_metal_version

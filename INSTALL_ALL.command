#!/bin/bash
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DL_DIR="$HERE/.downloads"
mkdir -p "$DL_DIR"

WEX_PKG_URL="https://github.com/b00t0x/WhateverXe-Graphics/releases/download/v0.4.6/WhateverXe-Graphics-0.4.6.pkg"
WEX_PKG_SHA="70d5045937c3d34dabf6c5b7faf001bec904f6c64b6c1d4d0d350bea62200933"
NM_TAR_URL="https://github.com/nullmoth/nvidia-macos-driver/releases/download/v3.4.1/nullmoth-nvidia-3.4.1.tar.gz"
NM_TAR_SHA="10919508bb2e3927e638f90b7b9e95af4aff96107fbd0821dea4c68866d55e2e"

echo "============================================================"
echo " Lenovo LOQ 15IRX9 — macOS Tahoe 26.7.3 All-In-One Installer"
echo "  - Intel UHD 0xA78B (Metal 2, 1536 MB)"
echo "  - NVIDIA RTX 3050 6GB 0x25EC (Metal 4, 6 GB)"
echo "  - Wi-Fi & Bluetooth (Realtek RTL8852BE)"
echo "  - Audio (SimpleHDA 1.0.3) + Trackpad (FTCS0038)"
echo "  - Lenovo Keyboard (Arabic PC, Ctrl+C/V, Ctrl+Space, PrtSc)"
echo "============================================================"
echo ""
echo "Requesting administrator privileges..."
sudo -v
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &

echo "[1/7] Checking / downloading large GPU packages..."
WEX_PKG="$DL_DIR/WhateverXe-Graphics-0.4.6.pkg"
if [ ! -f "$WEX_PKG" ] || [ "$(shasum -a 256 "$WEX_PKG" | awk '{print $1}')" != "$WEX_PKG_SHA" ]; then
    echo " -> Downloading WhateverXe-Graphics-0.4.6.pkg (91 MB)..."
    curl -fL --progress-bar "$WEX_PKG_URL" -o "$WEX_PKG"
    [ "$(shasum -a 256 "$WEX_PKG" | awk '{print $1}')" = "$WEX_PKG_SHA" ] || { echo "Checksum mismatch for WhateverXe-Graphics"; exit 1; }
fi

NM_TAR="$DL_DIR/nullmoth-nvidia-3.4.1.tar.gz"
if [ ! -f "$NM_TAR" ] || [ "$(shasum -a 256 "$NM_TAR" | awk '{print $1}')" != "$NM_TAR_SHA" ]; then
    echo " -> Downloading nullmoth-nvidia-3.4.1.tar.gz (181 MB)..."
    curl -fL --progress-bar "$NM_TAR_URL" -o "$NM_TAR"
    [ "$(shasum -a 256 "$NM_TAR" | awk '{print $1}')" = "$NM_TAR_SHA" ] || { echo "Checksum mismatch for NullMoth 3.4.1"; exit 1; }
fi

echo "[2/7] Finding and mounting macOS EFI partition..."
ROOT_DISK=$(diskutil info / | awk -F': *' '/Part of Whole/{print $2}')
if [ -n "$ROOT_DISK" ]; then
    PHYS_STORE=$(diskutil list "$ROOT_DISK" | awk '/Physical Store/{print $NF; exit}')
    [ -n "$PHYS_STORE" ] && EFI_WHOLE=$(diskutil info "$PHYS_STORE" | awk -F': *' '/Part of Whole/{print $2}') || EFI_WHOLE="$ROOT_DISK"
    EFI_SLICE=$(diskutil list "$EFI_WHOLE" | awk '/EFI/{print $NF; exit}')
fi
if [ -z "${EFI_SLICE:-}" ]; then
    EFI_SLICE=$(diskutil list | awk '/209\.7 MB/{print $NF; exit}')
fi
echo " -> Detected EFI: /dev/$EFI_SLICE"
sudo /sbin/fsck_msdos -y "/dev/r$EFI_SLICE" || true
sudo /usr/sbin/diskutil mount "/dev/$EFI_SLICE"

if [ -d /Volumes/EFI/EFI ]; then
    BK="$HOME/Desktop/EFI-Backup-$(date +%Y%m%d-%H%M%S)"
    echo " -> Backing up existing EFI to $BK"
    cp -R /Volumes/EFI/EFI "$BK"
fi

echo "[3/7] Installing OpenCore EFI..."
sudo rm -rf /Volumes/EFI/EFI
sudo cp -R "$HERE/EFI" /Volumes/EFI/EFI
sudo plutil -lint /Volumes/EFI/EFI/OC/config.plist

echo "[4/7] Installing WhateverXe-Graphics-0.4.6.pkg (Intel UHD 0xA78B Metal 2)..."
sudo /usr/sbin/installer -pkg "$WEX_PKG" -target /

echo "[5/7] Installing NullMoth 3.4.1 (NVIDIA RTX 3050 0x25EC Metal 4)..."
TMP_NM=$(mktemp -d /tmp/nullmoth-install.XXXXXX)
tar -xzf "$NM_TAR" -C "$TMP_NM"
sudo /bin/bash "$TMP_NM/pkgroot/install.sh" --payload "$TMP_NM/pkgroot" || true
rm -rf "$TMP_NM"

echo "[6/7] Rebuilding AuxiliaryKernelExtensions.kc (--no-authentication) for BOTH GPUs..."
WORK_KC=$(sudo /usr/bin/mktemp -d /Library/KernelCollections/.BothGPUs.XXXXXX)
ARGS=(create -n aux -x -z -V release -r /Library/Extensions --allow-missing-kdk)
for kext in /Library/Extensions/*.kext; do
    [ -d "$kext" ] && ARGS+=(-p "$kext")
done
sudo /usr/bin/kmutil "${ARGS[@]}" \
    -B /System/Library/KernelCollections/BootKernelExtensions.kc \
    -S /System/Library/KernelCollections/SystemKernelExtensions.kc \
    -A "$WORK_KC/AuxiliaryKernelExtensions.kc" --no-authentication
sudo /bin/chmod 0644 "$WORK_KC/AuxiliaryKernelExtensions.kc"
sudo /bin/mv -f "$WORK_KC/AuxiliaryKernelExtensions.kc" /Library/KernelCollections/AuxiliaryKernelExtensions.kc
sudo /bin/rm -rf "$WORK_KC"

echo "[7/7] Configuring Lenovo Keyboard (Arabic PC, Ctrl+C/V, Ctrl+Space, PrtSc) & Dock..."
mkdir -p "$HOME/Library/LaunchAgents"
cp "$HERE/Keyboard/com.lenovo.keyboard.plist" "$HOME/Library/LaunchAgents/com.lenovo.keyboard.plist"
/usr/bin/hidutil property --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x7000000E0,"HIDKeyboardModifierMappingDst":0x7000000E3},{"HIDKeyboardModifierMappingSrc":0x7000000E4,"HIDKeyboardModifierMappingDst":0x7000000E7},{"HIDKeyboardModifierMappingSrc":0x7000000E3,"HIDKeyboardModifierMappingDst":0x7000000E2},{"HIDKeyboardModifierMappingSrc":0x7000000E7,"HIDKeyboardModifierMappingDst":0x7000000E6},{"HIDKeyboardModifierMappingSrc":0x7000000E2,"HIDKeyboardModifierMappingDst":0x7000000E0},{"HIDKeyboardModifierMappingSrc":0x7000000E6,"HIDKeyboardModifierMappingDst":0x7000000E4},{"HIDKeyboardModifierMappingSrc":0x700000046,"HIDKeyboardModifierMappingDst":0x700000068}]}' >/dev/null
/usr/bin/swift -e 'import Carbon
if let src = (TISCreateInputSourceList([kTISPropertyInputSourceID as String: "com.apple.keylayout.ArabicPC"] as CFDictionary, true).takeRetainedValue() as? [TISInputSource])?.first { TISEnableInputSource(src) }
if let old = (TISCreateInputSourceList([kTISPropertyInputSourceID as String: "com.apple.keylayout.Arabic"] as CFDictionary, true).takeRetainedValue() as? [TISInputSource])?.first { TISDisableInputSource(old) }' || true

python3 - <<'PY'
import subprocess, plistlib
raw = subprocess.check_output(["defaults", "export", "com.apple.symbolichotkeys", "-"])
d = plistlib.loads(raw)
hk = d.setdefault("AppleSymbolicHotKeys", {})
hk["60"] = {"enabled": True, "value": {"parameters": [32, 49, 1048576], "type": "standard"}}
hk["64"] = {"enabled": True, "value": {"parameters": [32, 49, 524288], "type": "standard"}}
hk["184"] = {"enabled": True, "value": {"parameters": [65535, 105, 8388608], "type": "standard"}}
subprocess.run(["defaults", "import", "com.apple.symbolichotkeys", "-"], input=plistlib.dumps(d), check=True)
PY
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true

defaults write com.apple.dock magnification -bool true
defaults write com.apple.dock largesize -int 100
killall Dock || true

sync
echo ""
echo "============================================================"
echo " ALL DONE! Ensure BIOS Graphic Device = Dynamic Graphics."
echo " Please RESTART your laptop now."
echo "============================================================"
read -p "Press Enter to close..."

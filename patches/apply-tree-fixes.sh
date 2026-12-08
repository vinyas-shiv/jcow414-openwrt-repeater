#!/bin/sh
# Surgical in-tree fixes applied to UdayKhare09/jcow414-openwrt before compilation
set -eu

OPENWRT_DIR="${1:-.}"
cd "$OPENWRT_DIR"

echo "[1/4] Removing conflicting GPON gateway first-boot script (99-custom-setup)..."
rm -f files/etc/uci-defaults/99-custom-setup
rm -f files/usr/sbin/jiofiber-config

echo "[2/4] Patching target/linux/airoha/image/en7528.mk DEVICE_PACKAGES for lean Repeater..."
EN7528_MK="target/linux/airoha/image/en7528.mk"
if [ -f "$EN7528_MK" ]; then
    python3 - "$EN7528_MK" << 'PYEOF'
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
old = "DEVICE_PACKAGES := kmod-usb3 kmod-mt7603 kmod-mt7615e kmod-mt7663-firmware-ap \\\n\t\txpon-agent luci-app-xpon"
new = "DEVICE_PACKAGES := kmod-usb2 kmod-usb-ehci kmod-mt7603 kmod-mt7615e \\\n\t\tkmod-mt7663-firmware-ap kmod-mt7663-firmware-sta relayd uboot-envtools"
if old in txt:
    txt = txt.replace(old, new)
else:
    txt = txt.replace("xpon-agent luci-app-xpon", "kmod-mt7663-firmware-sta relayd uboot-envtools")
    txt = txt.replace("kmod-usb3", "kmod-usb2 kmod-usb-ehci")
p.write_text(txt, encoding="utf-8")
print("Patched DEVICE_PACKAGES in", p)
PYEOF
fi

echo "[3/4] Patching en7528_jiofiber.dtsi: disable idle xPON/BOSA heat & disable PCIe ASPM sleep..."
DTSI="target/linux/airoha/dts/en7528_jiofiber.dtsi"
if [ -f "$DTSI" ]; then
    python3 - "$DTSI" << 'PYEOF'
import re
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")

# 1. Disable xpon_phy and xpon nodes to save ~1.5-2W idle BOSA optical heat
txt = re.sub(
    r'(&xpon_phy\s*\{\s*)status\s*=\s*"okay";',
    r'\1status = "disabled";',
    txt,
)
txt = re.sub(
    r'(&xpon\s*\{\s*)status\s*=\s*"okay";',
    r'\1status = "disabled";',
    txt,
)

# 2. Ensure pcie_aspm=off in chosen bootargs to prevent mt7615e/MT7663 STA MCU sleep timeouts
if "pcie_aspm=off" not in txt:
    if 'bootargs = "' in txt:
        txt = txt.replace('bootargs = "', 'bootargs = "pcie_aspm=off ', 1)
    elif "chosen {" in txt:
        txt = txt.replace("chosen {", 'chosen {\n\t\tbootargs = "pcie_aspm=off";', 1)

p.write_text(txt, encoding="utf-8")
print("Patched xPON status and PCIe ASPM in", p)
PYEOF
fi

echo "[4/4] Forcing PKG_USE_MIPS16:=0 on glib2/libffi in feeds if present..."
for mk in feeds/packages/libs/glib2/Makefile feeds/packages/libs/libffi/Makefile; do
    if [ -f "$mk" ] && ! grep -q "PKG_USE_MIPS16:=0" "$mk"; then
        sed -i '/include $(INCLUDE_DIR)\/package.mk/i PKG_USE_MIPS16:=0' "$mk" || true
    fi
done

echo "[+] All JCOW414 repeater tree fixes applied cleanly."

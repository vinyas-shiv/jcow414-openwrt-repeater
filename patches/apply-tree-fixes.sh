#!/bin/sh
# Surgical in-tree fixes applied to UdayKhare09/jcow414-openwrt before compilation
set -eu

OPENWRT_DIR="${1:-.}"
cd "$OPENWRT_DIR"

echo "[1/6] Removing conflicting GPON gateway first-boot script (99-custom-setup)..."
rm -f files/etc/uci-defaults/99-custom-setup
rm -f files/usr/sbin/jiofiber-config

echo "[2/6] Patching target/linux/airoha Makefiles for lean Repeater..."
AIROHA_MK="target/linux/airoha/Makefile"
if [ -f "$AIROHA_MK" ]; then
    python3 - "$AIROHA_MK" << 'PYEOF'
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
txt = txt.replace("nand-utils \\\n\txpon-agent", "nand-utils")
txt = txt.replace("xpon-agent", "")
p.write_text(txt, encoding="utf-8")
print("Removed xpon-agent default from", p)
PYEOF
fi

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

echo "[3/6] Patching en7528_jiofiber.dtsi: disable idle xPON/BOSA heat & disable PCIe ASPM sleep..."
DTSI="target/linux/airoha/dts/en7528_jiofiber.dtsi"
if [ -f "$DTSI" ]; then
    python3 - "$DTSI" << 'PYEOF'
import re
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")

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

if "pcie_aspm=off" not in txt:
    if 'bootargs = "' in txt:
        txt = txt.replace('bootargs = "', 'bootargs = "pcie_aspm=off ', 1)
    elif "chosen {" in txt:
        txt = txt.replace("chosen {", 'chosen {\n\t\tbootargs = "pcie_aspm=off";', 1)

p.write_text(txt, encoding="utf-8")
print("Patched xPON status and PCIe ASPM in", p)
PYEOF
fi

echo "[4/6] Disabling MIPS16 globally in toolchain/Config.in and include/target.mk..."
if [ -f "toolchain/Config.in" ]; then
    python3 - "toolchain/Config.in" << 'PYEOF'
import re
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
txt = re.sub(
    r'(config USE_MIPS16\s+bool[^\n]+\s+depends on HAS_MIPS16\s+)default y',
    r'\1default n',
    txt,
)
p.write_text(txt, encoding="utf-8")
print("Set config USE_MIPS16 default n in", p)
PYEOF
fi

if [ -f "include/target.mk" ]; then
    python3 - "include/target.mk" << 'PYEOF'
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
if "# FEATURES += mips16" not in txt:
    txt = txt.replace("FEATURES += mips16", "# FEATURES += mips16")
p.write_text(txt, encoding="utf-8")
print("Removed mips16 feature flag in", p)
PYEOF
fi

echo "[5/6] Adding PKG_BUILD_FLAGS:=no-mips16 to glib2 Makefile if feeds are installed..."
GLIB_MK="feeds/packages/libs/glib2/Makefile"
if [ -f "$GLIB_MK" ]; then
    python3 - "$GLIB_MK" << 'PYEOF'
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
txt = txt.replace("PKG_USE_MIPS16:=0\n", "")
if "no-mips16" not in txt:
    if "PKG_BUILD_FLAGS:=" in txt:
        txt = txt.replace("PKG_BUILD_FLAGS:=", "PKG_BUILD_FLAGS:=no-mips16 ", 1)
    else:
        txt = txt.replace("include $(INCLUDE_DIR)/package.mk", "PKG_BUILD_FLAGS:=no-mips16\ninclude $(INCLUDE_DIR)/package.mk", 1)
p.write_text(txt, encoding="utf-8")
print("Added no-mips16 to PKG_BUILD_FLAGS in", p)
PYEOF
fi

echo "[6/6] Patching wifi-scripts common.uc for ucode b885dd0f RTM_SETLINK empty-ACK bug (Issue #9)..."
COMMON_UC="package/network/config/wifi-scripts/files/usr/share/hostap/common.uc"
if [ -f "$COMMON_UC" ]; then
    python3 - "$COMMON_UC" << 'PYEOF'
import sys
from pathlib import Path

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")

txt = txt.replace("!rtnl.request(", "false === rtnl.request(")

old_block = (
    "\tlet ret = rtnl.request(rtnl.const.RTM_SETLINK, 0, { dev: name, change: 1, flags: up ? 1 : 0 });\n"
    "\tif (!ret)\n"
    '\t\treturn rtnl.error() ?? "Could not set the interface flags";'
)
new_block = (
    "\trtnl.error();\n"
    "\tlet ret = rtnl.request(rtnl.const.RTM_SETLINK, 0, { dev: name, change: 1, flags: up ? 1 : 0 });\n"
    "\tif (!ret)\n"
    "\t\treturn rtnl.error();"
)

if old_block in txt:
    txt = txt.replace(old_block, new_block)
elif new_block not in txt:
    print("FATAL: Unexpected wdev_set_up() body in", p, file=sys.stderr)
    sys.exit(1)

p.write_text(txt, encoding="utf-8")
print("Patched RTM_SETLINK empty-ACK handling in", p)
PYEOF
fi

echo "[+] All JCOW414 repeater tree fixes applied cleanly."

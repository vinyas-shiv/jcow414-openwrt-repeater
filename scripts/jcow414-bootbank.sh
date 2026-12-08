#!/bin/sh
# Safe Dual-Bank Bootflag Inspector for Sercomm JCOW414 (EcoNet TcBoot)
# Fixes community Issue #14 where users lacked a safe utility to inspect Bank 1 vs Bank 2.

set -eu

RESERVE_MTD=$(awk -F: '/"reservearea"/{print $1}' /proc/mtd | head -n1)
if [ -z "$RESERVE_MTD" ]; then
    echo "Error: Could not find 'reservearea' in /proc/mtd."
    exit 1
fi

# EcoNet TcBoot stores bootflag at physical 0x0dfc0000 = reservearea (0x0ddc0000) + 0x200000
# 0x30 ('0') = Bank 1 (tclinux / OpenWrt), 0x31 ('1') = Bank 2 (tclinux_slave / Stock Jio OS)
FLAG_HEX=$(dd if="/dev/${RESERVE_MTD}" bs=1 skip=$((0x200000)) count=1 2>/dev/null | hexdump -v -e '1/1 "%02x"')

echo "Detected reservearea partition: /dev/${RESERVE_MTD}"
echo "Current bootflag byte at reservearea+0x200000 (0x0dfc0000): 0x${FLAG_HEX}"
case "$FLAG_HEX" in
    30|00) echo "Active next-boot bank: Bank 1 (tclinux — OpenWrt)" ;;
    31|01) echo "Active next-boot bank: Bank 2 (tclinux_slave — Factory Stock Firmware)" ;;
    *)     echo "Note: Non-standard bootflag value (0x${FLAG_HEX}); do not overwrite without verifying via TcBoot." ;;
esac

# jcow414-openwrt-repeater

Optimized OpenWrt Wireless Range Extender / Repeater firmware profile, thermal-safe RF calibration guards, and split-radio configuration for the **Sercomm JCOW414** (`airoha/en7528`).

## Overview

Community OpenWrt builds for the Sercomm JCOW414 target GPON ONT gateway operation and suffer from two primary issues when repurposed as a wireless repeater:

1. **Broken Wireless Client (STA) / Repeater Mode**:
   - Missing `kmod-mt7663-firmware-sta` (`mt7663pr2h.bin` client-mode offload firmware for the 5 GHz MediaTek MT7613BEN/MT7663 radio), `relayd`, `luci-proto-relay`, and `travelmate`.
   - Virtual interface (`VIF`) flag collisions when running `AP + STA` concurrently on a single radio without a distinct locally administered MAC address, plus 5 GHz association drops when upstream routers advertise 160 MHz (`VHT160`).
2. **Excessive Heating & RF PA Stress**:
   - Misaligned or fallback EEPROM power tables bypass board-specific `reservearea` (`nvmem`) TSSI calibration, over-driving the RF front-end.
   - Idle optical GPON MAC (`airoha-xpon`), EN7571 BOSA polling, and SuperSpeed USB 3.0 PHY polling add unnecessary heat inside the passively cooled enclosure.

## Hardware Target & Profile Roles

| Component | Hardware | Repeater Profile Role |
| :--- | :--- | :--- |
| **SoC** | EcoNet / Airoha EN7528HU (Dual-Core MIPS 1004Kc @ 900 MHz, 4 VPEs) | Flow-offloaded Layer-2/3 relay (`relayd` or 4addr WDS) |
| **Memory & Flash** | 512 MB DDR3 / 256 MB Dual-Bank SPI-NAND | ZRAM swap, `/tmp` RAM-only logs, Bank 1 (`tclinux`) active, Bank 2 (`tclinux_slave`) untouched |
| **2.4 GHz Wi-Fi** | MediaTek MT7603E (PCIe, 802.11b/g/n, 2T2R) | Local Client AP (`HT20`, safe 16 dBm TX cap) |
| **5 GHz Wi-Fi** | MediaTek MT7613BEN / MT7663 (`mt7615e`, 802.11a/n/ac, 2T2R) | Dedicated `VHT80` Wireless Backhaul (`STA`) using `mt7663pr2h.bin` |
| **LAN Switch** | Internal MT7530 4-Port Gigabit DSA (`lan1`-`lan4`) | Bridged Gigabit LAN ports for wired downstream devices |
| **Optical WAN** | EcoNet GPON MAC + EN7571 BOSA | Disabled in repeater builds to cut ~1.5-2 W idle heat |

## Repository Structure

- `configs/jcow414-repeater.diffconfig` — OpenWrt target & package selection (`kmod-mt7663-firmware-sta`, `relayd`, `travelmate`, `zram-swap`, `kmod-nft-offload`, xPON disabled).
- `files/etc/uci-defaults/99-jcow414-repeater` — First-boot UCI provisioning (flow offloading, packet steering, `IN` regulatory domain, `VHT80` cap, safe TX limits, `wwan` + `stabridge`).
- `files/etc/hotplug.d/ieee80211/90-eeprom-pa-guard` — Verifies valid `0x7603` / `0x7663` EEPROM calibration headers from `nvmem` and enforces a 12 dBm failsafe limit if invalid.
- `scripts/configure-uplink.sh` — Router CLI helper to bind an upstream 5 GHz or 2.4 GHz Wi-Fi network in Split-Radio `relayd` or `WDS (4addr)` mode.
- `scripts/thermal-eco-mode.sh` — Thermal sensor status & dynamic Eco TX power governor (`10 dBm` 2.4G / `15 dBm` 5G).
- `patches/README.md` — Device Tree (`en7528-sercomm-jcow414.dts`) checklist for `reservearea` `nvmem-cells`, disabling `&xpon`, and locking USB 2.0 `high-speed`.
- `.github/workflows/build-openwrt-repeater.yml` — Automated GitHub Actions firmware build workflow.

## Quick Usage After Flashing OpenWrt

Always flash OpenWrt only to Bank 1 (`tclinux`), keeping `bootloader`, `romfile`, `reservearea`, and Bank 2 (`tclinux_slave`) untouched. Once booted into OpenWrt (`192.168.1.1`), configure your upstream Wi-Fi backhaul over SSH:

```bash
/usr/sbin/configure-uplink.sh --band 5g --ssid "YourMainRouter_5G" --psk "YourWiFiPassword" --lan-ip 192.168.1.2
```

Pass `--wds` if your main router also runs OpenWrt with `WDS (4addr)` AP mode enabled. Sercomm JCOW414 (EcoNet EN7528HU)

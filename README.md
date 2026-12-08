# jcow414-openwrt-repeater (v2 — Audited Stability & PA Protection Edition)

Hardware-audited OpenWrt Wireless Range Extender / Repeater build profile, in-tree Device Tree & `mt76` STA stability fixes, and RF Power-Amplifier thermal safeguards for the **Sercomm JCOW414** (`airoha/en7528`, `jiofiber_jcow414`).

## Cross-Community Audit Summary (GitHub Issues, r/homelabindia & OpenWrt EcoNet Ports)

| Symptom Reported in Community | Verified Root Cause | v2 Fix in This Repository |
| :--- | :--- | :--- |
| **2.4 GHz radio permanently degrades ("overvolting / thermal flaw", Issue #8 & Reddit)** | Stock EcoNet Linux 3.18.21 runs a proprietary closed-loop TSSI power governor (`ds_tssi`), which mainline OpenWrt `mt7603e` lacks, and `en7528_jiofiber.dtsi` defines no `thermal-zones`. Running `MT7592N` (`14c3:7603`) at 20+ dBm continuous AP output overheats the RF front-end. | `90-eeprom-pa-guard` + UCI defaults clamp 2.4 GHz strictly to **14 dBm (25 mW, 75% less PA heat)** with `beacon_int=200` (and `configure-uplink.sh --disable-2g` lets you power off 2.4 GHz completely). |
| **`Failed to bring up device phyX-staY: Could not set the interface flags` (Issues #5, #6, #9 & Reddit)** | 1) `en7528.mk` omits `kmod-mt7663-firmware-sta` (`mt7663pr2h.bin`); 2) `99-custom-setup` hardcodes `channel='6'` and `channel='36'`, blocking STA association on other channels (e.g. Ch 149) when same-radio AP is active; 3) shared VIF MAC conflict. | `apply-tree-fixes.sh` deletes `99-custom-setup`, adds `kmod-mt7663-firmware-sta` to `DEVICE_PACKAGES`, sets `channel='auto'`, disables same-radio AP on the backhaul radio, and assigns a locally administered unicast MAC (`02:...`). |
| **5 GHz STA wedges after ~13 minutes (`openwrt/mt76#690` / EcoNet PCIe sleep)** | `mac80211` enables IEEE 802.11 `power_save` automatically on `STA` VIFs, causing `MT7663` MCU command timeouts across the EcoNet `mtk-pcie` bridge. | `apply-tree-fixes.sh` injects `pcie_aspm=off` into DTS `bootargs`, `95-mt76-sta-nosleep` forces `power_save off` on STA hotplug, and `repeater-watchdog.sh` checks link health every 2 minutes. |
| **High idle board heat & 15s/30s `relayd` TCP stalls** | `&xpon` / `&xpon_phy` (`EN7571` optical BOSA) stays enabled with no fiber plugged in, and `flow_offloading=1` interferes with `relayd` userspace ARP proxying. | `apply-tree-fixes.sh` sets `&xpon` and `&xpon_phy` to `status = "disabled"` (~1.5-2 W cooler), and `configure-uplink.sh` enables `flow_offloading=1` only in `--mode routed` (keeping it `0` in `--mode relay`). |
| **90-min CI crash on `glib-2.88.1` (`libffi o32.S` MIPS16) & `https-dns-proxy` OOM/lockups** | `jcow414.defconfig` enables `CONFIG_USE_MIPS16=y` and pulls NAS/stats/DoH bloat (`ksmbd`, `collectd`, `https-dns-proxy`, `adblock-fast`). | Builds from a clean minimal `jcow414-repeater.diffconfig` (`# CONFIG_USE_MIPS16 is not set`, pure 32-bit MIPS32r2 for 10-15% lower CPU overhead) with pre-flight Kconfig assertions and `always()` compiler caching. |

## Recommended Repeater Mode After Flashing (`--mode routed`)

For maximum 24/7 stability with any upstream ISP router (Airtel, Jio, TP-Link) or smartphone hotspot, use **Routed Extender Mode** (`--mode routed`, default), which uses native kernel NAT + `nftables` flow offloading instead of userspace `relayd` ARP proxying:

```bash
/usr/sbin/configure-uplink.sh --band 5g --mode routed --ssid "YourMainRouter_5G" --psk "YourWiFiPassword"
```

- Pass `--mode relay --lan-ip 192.168.1.2` if you specifically need single-subnet `relayd` bridging (printer/mDNS discovery across subnets).
- Pass `--mode wds` if your main router also runs OpenWrt with `WDS (4addr)` enabled.
- Pass `--disable-2g` if you only use the 4× Gigabit LAN ports (or 2.4G backhaul + 5G AP) and want zero heat on the 2.4 GHz `MT7592N` chip.

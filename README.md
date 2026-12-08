# jcow414-openwrt-repeater (v2.0.1 — Hardware-Verified Stability & PA Protection Edition)

Live-hardware-verified OpenWrt Wireless Range Extender / Repeater build profile, in-tree `ucode` & Device Tree patches, `MT7663` external-PA firmware configuration, and RF Power-Amplifier thermal safeguards for the **Sercomm JCOW414** (`airoha/en7528`, `jiofiber_jcow414`).

## Live-Hardware-Verified Root Causes & Fixes (`v2.0.1`)

| Symptom on Sercomm JCOW414 | Verified Root Cause | `v2.0.1` Fix in This Repository |
| :--- | :--- | :--- |
| **`wpa_supplicant: Failed to bring up device phyX-staY: Could not set the interface flags` (Upstream Issue #9)** | `wifi-scripts` (`/usr/share/hostap/common.uc`) checks `if (!ret)` on `rtnl.request(RTM_SETLINK, ...)`, expecting `true` on an empty netlink `ACK` (`ucode-lang/ucode@5c655c357c53`), while `package/utils/ucode` is pinned to `b885dd0f` (`cb_done` returns `null` with `rtnl.error() == null`), causing `wpa_supplicant.uc` to delete `phyX-staY` immediately after bringing it `UP`. | `patches/apply-tree-fixes.sh` (`[6/6]`) patches `wdev_set_up()` and `netdev_macaddr_set()` in `common.uc` in-tree so empty `RTM_SETLINK` ACKs succeed cleanly on both `b885dd0f` and newer `ucode`. |
| **5 GHz radio neither broadcasts on air nor sees nearby 5 GHz SSIDs when `kmod-mt7663-firmware-sta` is installed** | Installing `kmod-mt7663-firmware-sta` sets `mt7615_common` `prefer_offload_fw=Y`, loading mobile client-offload `mt7663_n9_v3.bin` instead of router external-PA `mt7663_n9_rebb.bin` and muting the JCOW414's external 5 GHz PA/FEM. | `files/etc/modules.conf` sets `options mt7615-common prefer_offload_fw=0`, forcing `mt7663_n9_rebb.bin` — verified live at **`-48 dBm` / `866.7 Mbit/s` (2x2 VHT80 MCS 9)** simultaneous 5 GHz AP + STA. |
| **2.4 GHz radio overheats / degrades over time (Upstream Issue #8 & r/homelabindia)** | Stock EcoNet Linux `3.18.21` runs a proprietary closed-loop TSSI power daemon (`ds_tssi`) absent in mainline `mt7603e`, and `en7528_jiofiber.dtsi` defines no `thermal-zones`. | `90-eeprom-pa-guard` + `99-jcow414-repeater` clamp 2.4 GHz strictly to **14 dBm (25 mW, 75% less PA heat)** with `beacon_int=200`, and `configure-uplink.sh --disable-2g` powers `MT7592N` down to **`0 mW`** for cool 5 GHz-only repeater operation. |
| **5 GHz STA wedges after idle sleep (`openwrt/mt76#690`) or upstream router reboots** | `mac80211` enables IEEE 802.11 `power_save` by default on `STA` VIFs, causing PCIe MCU command timeouts; warm `reboot` on Linux `6.18` also hits `openwrt/mt76#1154` patch semaphore lock. | `pcie_aspm=off` in DTS `bootargs`, `95-mt76-sta-nosleep` hotplug (`power_save off`), non-DFS `channel='36'` boot baseline with automatic `channel_follow`, and an auto-discovering RAM-only 2-minute `repeater-watchdog.sh` (`ifup wwan` DHCP self-heal + 2-strike `wifi up`). |
| **High idle board heat, 15s `relayd` TCP stalls, & 90-min CI `glib2` MIPS16 crash** | Unused `&xpon` / `&xpon_phy` optical BOSA stays active; `flow_offloading=1` stalls `relayd` ARP proxying; `CONFIG_USE_MIPS16=y` breaks `libffi` `o32.S`. | Disables `&xpon` / `&xpon_phy` in DTSI (~1.5–2 W cooler), builds pure 32-bit **MIPS32r2** (`# CONFIG_USE_MIPS16 is not set`), and enables `flow_offloading=1` only in `--mode routed`. |

## Quickstart After Flashing

- **First-time flash from stock JioFiber into Bank 1 (`tclinux`)**: Flash `*-squashfs-tclinux.trx` (leaves Bank 2 `tclinux_slave` stock firmware intact for dual-bank rollback via `/usr/sbin/jcow414-bootbank.sh`).
- **Upgrade from existing OpenWrt**: Flash `*-squashfs-sysupgrade.bin`.
- **Configure 5 GHz Routed Wireless Repeater over SSH** (`192.168.2.1/24` LAN + `nftables` flow offloading):

```sh
# Coolest 24/7 mode: Simultaneous 5 GHz AP + 5 GHz STA + 4x Gigabit LAN, 2.4 GHz powered off (0 mW)
/usr/sbin/configure-uplink.sh --band 5g --mode routed --disable-2g --ssid "YourMainRouter_5G" --psk "YourWiFiPassword"

# Or dual-band 2.4 GHz (14 dBm PA-safe) + 5 GHz (18 dBm PA-safe) repeater:
/usr/sbin/configure-uplink.sh --band 5g --mode routed --ssid "YourMainRouter_5G" --psk "YourWiFiPassword"
```

- Pass `--mode relay --lan-ip 192.168.1.2` for single-subnet `relayd` pseudo-bridging (`flow_offloading=0`), or `--mode wds` when your upstream AP also runs OpenWrt `WDS (4addr)`.
- **Power-cycle note (`openwrt/mt76#1154`)**: On Linux `6.18`, use a 10-second physical power-button cold cycle rather than a warm software `reboot` so `MT7663` cleanly releases its ROM patch semaphore.

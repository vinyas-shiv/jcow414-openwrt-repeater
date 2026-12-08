#!/bin/sh
# Configure Wireless Repeater / Range Extender on Sercomm JCOW414
# Modes:
#   --mode routed (Default & Most Stable: Sub-subnet 192.168.2.1/24 -> NAT to wwan with flow_offloading=1;
#                  works reliably with Airtel/Jio/ACT/TP-Link routers and Android/iOS hotspots)
#   --mode relay  (Same-subnet pseudo-bridge via relayd with flow_offloading=0)
#   --mode wds    (True transparent Layer-2 4addr bridge when upstream AP also runs OpenWrt WDS)

set -eu

BAND="5g"
MODE="routed"
SSID=""
PSK=""
ENC="psk2+ccmp"
LAN_IP=""
DISABLE_2G="0"
NO_SAME_RADIO_AP="0"

while [ $# -gt 0 ]; do
    case "$1" in
        --band) BAND="$2"; shift 2 ;;
        --mode) MODE="$2"; shift 2 ;;
        --ssid) SSID="$2"; shift 2 ;;
        --psk) PSK="$2"; shift 2 ;;
        --enc) ENC="$2"; shift 2 ;;
        --lan-ip) LAN_IP="$2"; shift 2 ;;
        --disable-2g) DISABLE_2G="1"; shift 1 ;;
        --no-same-radio-ap) NO_SAME_RADIO_AP="1"; shift 1 ;;
        *)
            echo "Usage: $0 --ssid <SSID> --psk <PASS> [--band 5g|2g] [--mode routed|relay|wds] [--lan-ip IP] [--disable-2g] [--no-same-radio-ap]"
            exit 1
            ;;
    esac
done

if [ -z "$SSID" ] || [ -z "$PSK" ]; then
    echo "Error: --ssid and --psk are required."
    exit 1
fi

if [ "$BAND" = "5g" ]; then
    STA_RADIO="radio1"
    STA_DEFAULT="default_radio1"
    BASE_CHAN="36"
    AP_RADIO="radio0"
    AP_DEFAULT="default_radio0"
else
    STA_RADIO="radio0"
    STA_DEFAULT="default_radio0"
    BASE_CHAN="1"
    AP_RADIO="radio1"
    AP_DEFAULT="default_radio1"
fi

# Stop Travelmate if active so native wpa_supplicant manages uplink_sta without trm disabling it
if [ -x /etc/init.d/travelmate ]; then
    /etc/init.d/travelmate stop 2>/dev/null || true
    uci -q set travelmate.global.trm_enabled='0' || true
fi

# Set non-DFS baseline channel (OpenWrt channel_follow / apsta_state automatically follows upstream STA channel)
uci set "wireless.${STA_RADIO}.channel=${BASE_CHAN}"
uci set "wireless.${STA_RADIO}.disabled=0"
[ "$BAND" = "5g" ] && uci -q delete wireless.radio1.beacon_int || true

if [ "$NO_SAME_RADIO_AP" = "1" ]; then
    uci set "wireless.${STA_DEFAULT}.disabled=1"
else
    uci set "wireless.${STA_DEFAULT}.disabled=0"
fi

if [ "$DISABLE_2G" = "1" ] && [ "$BAND" = "5g" ]; then
    uci set wireless.radio0.disabled='1'
    uci set wireless.default_radio0.disabled='1'
    echo "[*] 2.4 GHz radio disabled (--disable-2g): 5 GHz-Only AP+STA + Gigabit Ethernet mode (0 mW MT7592N PA heat)."
else
    uci set "wireless.${AP_RADIO}.disabled=0"
    uci set "wireless.${AP_DEFAULT}.disabled=0"
fi

# Omit explicit macaddr override so netifd wireless-macaddr.uc derives the 1-bit-flipped hardware-mask MAC (b6:...)
uci set wireless.uplink_sta=wifi-iface
uci set "wireless.uplink_sta.device=${STA_RADIO}"
uci set wireless.uplink_sta.mode='sta'
uci set "wireless.uplink_sta.ssid=${SSID}"
uci set "wireless.uplink_sta.encryption=${ENC}"
uci set "wireless.uplink_sta.key=${PSK}"
uci -q delete wireless.uplink_sta.macaddr || true
uci set wireless.uplink_sta.disabled='0'

case "$MODE" in
    routed)
        TARGET_IP="${LAN_IP:-192.168.2.1}"
        uci set wireless.uplink_sta.wds='0'
        uci set wireless.uplink_sta.network='wwan'
        uci set network.lan.proto='static'
        uci set "network.lan.ipaddr=${TARGET_IP}"
        uci set network.lan.netmask='255.255.255.0'
        uci -q delete dhcp.lan.ignore || true
        uci -q delete network.stabridge || true
        uci set firewall.@defaults[0].flow_offloading='1'
        echo "[*] Configured Routed Extender mode (LAN: ${TARGET_IP}/24 -> NAT wwan, flow_offloading=1)."
        ;;
    relay)
        TARGET_IP="${LAN_IP:-192.168.1.2}"
        uci set wireless.uplink_sta.wds='0'
        uci set wireless.uplink_sta.network='wwan'
        uci set network.lan.proto='static'
        uci set "network.lan.ipaddr=${TARGET_IP}"
        uci set dhcp.lan.ignore='1'
        uci set network.stabridge=interface
        uci set network.stabridge.proto='relay'
        uci -q delete network.stabridge.network || true
        uci add_list network.stabridge.network='lan'
        uci add_list network.stabridge.network='wwan'
        # Disable nftables flow_offloading so relayd ARP/route proxying never stalls
        uci set firewall.@defaults[0].flow_offloading='0'
        echo "[*] Configured Relayd Pseudo-Bridge mode (Mgmt IP: ${TARGET_IP}, flow_offloading=0)."
        ;;
    wds)
        uci set wireless.uplink_sta.wds='1'
        uci set wireless.uplink_sta.network='lan'
        uci set network.lan.proto='dhcp'
        uci set dhcp.lan.ignore='1'
        uci -q delete network.stabridge || true
        uci set firewall.@defaults[0].flow_offloading='0'
        echo "[*] Configured Native 4addr WDS Transparent Bridge mode on br-lan."
        ;;
    *)
        echo "Error: Unknown --mode '${MODE}' (expected routed, relay, or wds)."
        exit 1
        ;;
esac

uci commit
/etc/init.d/firewall reload 2>/dev/null || true
/etc/init.d/network reload
wifi reload
echo "[+] Applied cleanly. Verify link after ~15s with: iw dev && iw dev phy1-sta0 link"

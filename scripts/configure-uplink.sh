#!/bin/sh
# Configure Split-Radio Repeater Uplink on Sercomm JCOW414

set -e

BAND="5g"
SSID=""
PSK=""
ENC="psk2+ccmp"
LAN_IP="192.168.1.2"
USE_WDS="0"

while [ $# -gt 0 ]; do
    case "$1" in
        --band) BAND="$2"; shift 2 ;;
        --ssid) SSID="$2"; shift 2 ;;
        --psk) PSK="$2"; shift 2 ;;
        --enc) ENC="$2"; shift 2 ;;
        --lan-ip) LAN_IP="$2"; shift 2 ;;
        --wds) USE_WDS="1"; shift 1 ;;
        *) echo "Usage: $0 --band [5g|2g] --ssid <SSID> --psk <PASSWORD> [--enc psk2+ccmp] [--lan-ip 192.168.1.2] [--wds]"; exit 1 ;;
    esac
done

if [ -z "$SSID" ] || [ -z "$PSK" ]; then
    echo "Error: --ssid and --psk are required."
    exit 1
fi

if [ "$BAND" = "5g" ]; then
    STA_RADIO="radio1"
    STA_DEFAULT="default_radio1"
else
    STA_RADIO="radio0"
    STA_DEFAULT="default_radio0"
fi

BASE_MAC=$(cat /sys/class/ieee80211/phy0/macaddress 2>/dev/null || echo "02:14:41:00:00:01")
STA_MAC="02:$(echo "$BASE_MAC" | cut -d: -f2-6)"

uci set "wireless.${STA_DEFAULT}.disabled=1"
uci set "wireless.${STA_RADIO}.channel=auto"

uci set wireless.uplink_sta=wifi-iface
uci set "wireless.uplink_sta.device=${STA_RADIO}"
uci set wireless.uplink_sta.mode='sta'
uci set "wireless.uplink_sta.ssid=${SSID}"
uci set "wireless.uplink_sta.encryption=${ENC}"
uci set "wireless.uplink_sta.key=${PSK}"
uci set "wireless.uplink_sta.macaddr=${STA_MAC}"
uci set wireless.uplink_sta.disabled='0'

if [ "$USE_WDS" = "1" ]; then
    uci set wireless.uplink_sta.wds='1'
    uci set wireless.uplink_sta.network='lan'
    uci set network.lan.proto='dhcp'
    uci -q delete network.stabridge || true
else
    uci set wireless.uplink_sta.wds='0'
    uci set wireless.uplink_sta.network='wwan'
    uci set "network.lan.ipaddr=${LAN_IP}"
    uci set dhcp.lan.ignore='1'
    uci set network.stabridge=interface
    uci set network.stabridge.proto='relay'
    uci -q delete network.stabridge.network || true
    uci add_list network.stabridge.network='lan'
    uci add_list network.stabridge.network='wwan'
fi

uci commit
/etc/init.d/network reload
wifi reload
echo "Repeater uplink configured on ${STA_RADIO} for SSID '${SSID}'."

#!/bin/sh
# Thermal & Eco Power Governor for Sercomm JCOW414
# Usage: thermal-eco-mode.sh [status|eco|normal]

MODE="${1:-status}"

case "$MODE" in
    eco)
        uci set wireless.radio0.txpower='10'
        uci set wireless.radio1.txpower='14'
        uci commit wireless
        wifi reload
        logger -t thermal-eco "Eco Mode enabled (10 dBm 2.4G / 14 dBm 5G)"
        ;;
    normal)
        uci set wireless.radio0.txpower='14'
        uci set wireless.radio1.txpower='18'
        uci commit wireless
        wifi reload
        logger -t thermal-eco "Hardware-Safe Normal Mode enabled (14 dBm 2.4G / 18 dBm 5G)"
        ;;
    status|*)
        echo "=== JCOW414 Radio & Thermal Status ==="
        for z in /sys/class/thermal/thermal_zone*/temp /sys/class/hwmon/hwmon*/temp1_input; do
            [ -r "$z" ] || continue
            RAW=$(cat "$z")
            echo "${z}: $((RAW / 1000)) C"
        done
        iw dev 2>/dev/null | grep -E "phy#|Interface|type|channel|txpower" || true
        ;;
esac

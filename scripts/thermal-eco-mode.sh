#!/bin/sh
# Thermal & Eco Power Governor for Sercomm JCOW414
# Usage: thermal-eco-mode.sh [status|eco|normal]

MODE="${1:-status}"

case "$MODE" in
    eco)
        uci set wireless.radio0.txpower='10'
        uci set wireless.radio1.txpower='15'
        uci commit wireless
        wifi reload
        logger -t thermal-eco "Eco Thermal Mode enabled (10 dBm 2.4G / 15 dBm 5G)"
        ;;
    normal)
        uci set wireless.radio0.txpower='16'
        uci set wireless.radio1.txpower='20'
        uci commit wireless
        wifi reload
        logger -t thermal-eco "Balanced Normal Mode enabled (16 dBm 2.4G / 20 dBm 5G)"
        ;;
    status|*)
        for z in /sys/class/thermal/thermal_zone*/temp; do
            [ -r "$z" ] || continue
            RAW=$(cat "$z")
            echo "$(basename "$(dirname "$z")"): $((RAW / 1000)) C"
        done
        iw dev 2>/dev/null | grep -E "phy#|Interface|type|channel|txpower" || true
        ;;
esac

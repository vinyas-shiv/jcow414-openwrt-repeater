#!/bin/sh
# Lightweight RAM-only STA Link & MCU Health Watchdog (runs every 2 min via cron)
# Recovers automatically if upstream router reboots, changes channel, or mt76 STA drops.

[ "$(uci -q get wireless.uplink_sta.disabled)" = "0" ] || exit 0

STA_RADIO=$(uci -q get wireless.uplink_sta.device || echo "")
[ -n "$STA_RADIO" ] || exit 0

FAIL_FILE="/tmp/sta_watchdog_fails"
FAILS=$(cat "$FAIL_FILE" 2>/dev/null || echo "0")

STA_IF=$(iw dev 2>/dev/null | awk '/Interface/{iface=$2} /type managed/{print iface; exit}')

if [ -n "$STA_IF" ] && iw dev "$STA_IF" link 2>/dev/null | grep -q "Connected to"; then
    iw dev "$STA_IF" set power_save off 2>/dev/null || true
    [ "$FAILS" = "0" ] || echo "0" > "$FAIL_FILE"
    exit 0
fi

FAILS=$((FAILS + 1))
echo "$FAILS" > "$FAIL_FILE"

if [ "$FAILS" -ge 2 ]; then
    logger -t repeater-watchdog "STA interface (${STA_IF:-missing}) disconnected for ${FAILS} checks; reloading ${STA_RADIO}."
    echo "0" > "$FAIL_FILE"
    wifi up "$STA_RADIO" 2>/dev/null || wifi reload 2>/dev/null || true
fi

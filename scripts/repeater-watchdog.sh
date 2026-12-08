#!/bin/sh
# RAM-only 2-min STA & WWAN auto-heal watchdog
# Auto-discovers any active mode='sta' uplink (uplink_sta, trm_uplink*, wifinet*)

SEC=$(uci show wireless 2>/dev/null | \
  sed -n "s/^wireless\.\([^.]*\)\.mode='sta'$/\1/p")

STA_RADIO=""
for s in $SEC; do
  [ "$(uci -q get wireless.$s.disabled)" = "1" ] && continue
  r=$(uci -q get wireless.$s.device)
  [ "$(uci -q get wireless.$r.disabled)" = "1" ] && continue
  STA_RADIO="$r"
  break
done
[ -n "$STA_RADIO" ] || exit 0

FF="/tmp/sta_watchdog_fails"
FAILS=$(cat "$FF" 2>/dev/null || echo 0)
STA_IF=$(iw dev 2>/dev/null | \
  awk '/Interface/{i=$2} /type managed/{print i; exit}')

if [ -n "$STA_IF" ] && \
   iw dev "$STA_IF" link 2>/dev/null | grep -q "Connected to"
then
  iw dev "$STA_IF" set power_save off 2>/dev/null || true
  if ! ubus call network.interface.wwan status 2>/dev/null | \
       grep -q '"up": true'; then
    ifup wwan 2>/dev/null || true
  fi
  [ "$FAILS" = "0" ] || echo 0 > "$FF"
  exit 0
fi

FAILS=$((FAILS + 1))
echo "$FAILS" > "$FF"
if [ "$FAILS" -ge 2 ]; then
  logger -t repeater-watchdog \
    "STA (${STA_IF:-none}) down x${FAILS}; reloading $STA_RADIO"
  echo 0 > "$FF"
  wifi up "$STA_RADIO" 2>/dev/null || wifi reload 2>/dev/null
fi

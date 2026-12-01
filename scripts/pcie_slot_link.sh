#!/bin/bash

declare -A SLOT
while IFS='|' read -r num bus; do
  [ -n "$bus" ] && [ "$bus" != "0000:00:00.0" ] && SLOT[$bus]="$num"
done < <(dmidecode -t slot | awk '
  /^Handle/ {n=""}
  /Designation:/ {n=""; if ($0 ~ /Designation: *SLOT[0-9]+/) {match($0,/SLOT[0-9]+/); n=substr($0,RSTART+4,RLENGTH-4)}}
  /Bus Address:/ {if (n!="") print n"|"$3}')

ver() {
  case "$1" in
    2.5) echo "PCIe 1.0";; 5) echo "PCIe 2.0";; 8) echo "PCIe 3.0";;
    16) echo "PCIe 4.0";; 32) echo "PCIe 5.0";; 64) echo "PCIe 6.0";; *) echo "-";;
  esac
}

{
  lspci -D -nn | grep -Ev '\[0(600|604|580)\]' | while read -r bdf rest; do
    base=${bdf%.*}; fn=${bdf##*.}

    # 슬롯 찾기: 자기 자신 + 같은 장치의 .0 경로 기준
    slot=""
    for dev in "$bdf" "$base.0"; do
      [ -e "/sys/bus/pci/devices/$dev" ] || continue
      path=$(readlink -f /sys/bus/pci/devices/$dev)
      for c in $(echo "$path" | tr '/' ' '); do
        [ -n "${SLOT[$c]}" ] && slot="${SLOT[$c]}"
      done
      [ -n "$slot" ] && break
    done
    [[ "$slot" =~ ^[0-9]+$ ]] || continue      # PCIe 슬롯 1~13 장치만

    info=$(lspci -s "$bdf" -vv 2>/dev/null)
    cap_s=$(echo "$info" | grep -m1 -oP 'LnkCap:.*Speed\s*\K[0-9.]+(?=GT/s)')
    cap_w=$(echo "$info" | grep -m1 -oP 'LnkCap:.*Width\s*x\K[0-9]+')
    sta_s=$(echo "$info" | grep -m1 -oP 'LnkSta:\s*Speed\s*\K[0-9.]+(?=GT/s)')
    sta_w=$(echo "$info" | grep -m1 -oP 'LnkSta:.*Width\s*x\K[0-9]+')
    [ -z "$cap_s" ] && continue

    max="$(ver $cap_s) x${cap_w} (${cap_s}GT/s)"
    cur="$(ver $sta_s) x${sta_w:--} (${sta_s:--}GT/s)"

    # MAX와 CURRENT가 같으면 OK, 다르면 !
    status="OK"
    if [ "$cap_s" != "$sta_s" ] || [ "$cap_w" != "$sta_w" ]; then
      status="!"
    fi

    # 같은 장치에 PCI 기능이 2개 이상(듀얼 포트)이면 7-0, 7-1 표기
    nfn=$(ls /sys/bus/pci/devices/ | grep -c "^$base\.")
    label="$slot"
    [ "$nfn" -gt 1 ] && label="${slot}-${fn}"

    name=$(echo "$rest" | sed -E 's/^[^:]*: //; s/ \[[0-9a-f]{4}:[0-9a-f]{4}\].*//; s/ \([^)]*\)$//' | cut -c1-55)
    echo "$slot|$fn|$label|$name|$bdf|$max|$cur|$status"
  done | sort -t'|' -k1,1n -k2,2n | cut -d'|' -f3-
} | { echo "SLOT|NAME|BDF|MAX|CURRENT|STATUS"; cat; } | column -t -s'|' | sed '1a ------------------------------------------------------------------------------------------------------------------------------------'

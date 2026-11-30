#!/bin/bash

INTERFACE="eno1"
TARGET_NET="192.168.222.0/24"
SCAN_COUNT=2          # 스캔 반복 횟수 (결과 합산)
RETRY=5               # arp-scan 재시도 횟수
TIMEOUT=500           # 호스트당 타임아웃(ms)
LINE="-------------------------------------------------------------------"

# arp-scan 설치
if ! command -v arp-scan &> /dev/null; then
    apt-get install -y -qq arp-scan &> /dev/null
fi

# 스캔 여러 번 순차 수행 후 합침 (-g : 같은 IP의 중복 응답 제거)
echo
echo "Scanning network ($TARGET_NET) on $INTERFACE... (x${SCAN_COUNT})"
SCAN_RESULT=""
for ((i = 1; i <= SCAN_COUNT; i++)); do
    echo "  scan $i/$SCAN_COUNT"
    SCAN_RESULT+=$(sudo arp-scan -I "$INTERFACE" --bandwidth=1M -g -r "$RETRY" -t "$TIMEOUT" "$TARGET_NET" 2>/dev/null)
    SCAN_RESULT+=$'\n'
done

# 데이터 줄만 남기고(IP<TAB>MAC<TAB>...), MAC 소문자 통일, 중복 제거
SCAN_RESULT=$(echo "$SCAN_RESULT" \
    | awk -F'\t' 'NF>=2 && $1 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ {print $1"\t"tolower($2)}' \
    | sort -u -V)

echo -e "\n=== Scan Results ==="

NOT_FOUND_LIST=()

# '__MAC_LIST__' 이후의 항목을 순서대로 읽어서 검색
while read -r entry; do
    # 빈 줄이나 주석(#) 제외
    [[ -z "$entry" || "$entry" =~ ^# ]] && continue

    # [라벨] 형식이면 그대로 출력
    if [[ "$entry" =~ ^\[.*\]$ ]]; then
        echo "$entry"
        continue
    fi

    mac=$(echo "$entry" | tr 'A-Z' 'a-z')

    # MAC이 일치하는 IP만 추출 (정확히 일치)
    ips=$(echo "$SCAN_RESULT" | awk -F'\t' -v m="$mac" '$2==m {print $1}' | sort -V | paste -sd',' -)

    if [[ -n "$ips" ]]; then
        count=$(echo "$ips" | tr ',' '\n' | wc -l)
        printf "%-19s %s  (%s개)\n" "$entry" "$ips" "$count"
    else
        printf "%-19s NOT FOUND\n" "$entry"
        NOT_FOUND_LIST+=("$entry")
    fi
done < <(sed -n '/^__MAC_LIST__/,$p' "$0" | tail -n +2)

echo "$LINE"
if ((${#NOT_FOUND_LIST[@]} > 0)); then
    echo "NOT FOUND (${#NOT_FOUND_LIST[@]}개): ${NOT_FOUND_LIST[*]}"
else
    echo "모든 MAC을 찾았습니다."
fi
echo

exit 0

# =========================================================
# 아래에 스캔할 MAC 주소를 원하는 순서대로 추가
# [라벨] 형식의 줄은 구분용으로 그대로 출력됨
# =========================================================
__MAC_LIST__
[BMC]
90:5A:08:29:E2:92
[OS]
90:5A:08:C0:0F:82

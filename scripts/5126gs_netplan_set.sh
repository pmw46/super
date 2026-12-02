#!/bin/bash
set -euo pipefail

# ==============================================================
# [1] 공통 함수 : y/n 질문
#  - 기본값 없음 (엔터만 치면 다시 질문)
#  - y 면 return 0 (if 문 then 진입), n 이면 return 1
# ==============================================================
ask_yn() {
  local ans
  while true; do
    read -r -p "$1 [y/n]: " ans
    case "${ans,,}" in
      y|yes) return 0 ;;
      n|no)  return 1 ;;
      *) echo "y 또는 n 으로 입력하세요." ;;
    esac
  done
}

# ==============================================================
# [2] 공통 함수 : IP 형식 검사
#  - 숫자.숫자.숫자.숫자 형태이고 각 값이 255 이하인지 확인
# ==============================================================
valid_ip() {
  local ip=$1 o
  # 형식 검사
  [[ $ip =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
  # 각 옥텟 범위 검사 (10# : 08 같은 값을 8진수로 읽는 것 방지)
  IFS=. read -ra oct <<< "$ip"
  for o in "${oct[@]}"; do (( 10#$o <= 255 )) || return 1; done
}

# ==============================================================
# [3] 공통 함수 : IP 를 32비트 정수로 변환
#  - 서브넷 마스크 비트 연산용
# ==============================================================
ip_to_int() {
  local a b c d
  IFS=. read -r a b c d <<< "$1"
  echo $(( (10#$a << 24) | (10#$b << 16) | (10#$c << 8) | 10#$d ))
}

# ==============================================================
# [4] 공통 함수 : 서브넷 마스크 -> prefix 변환
#  - 예) 255.255.254.0 -> 23
#  - 1 이 앞에서부터 연속되지 않은 마스크는 실패(return 1)
# ==============================================================
mask_to_prefix() {
  local m inv p=0
  valid_ip "$1" || return 1
  m=$(ip_to_int "$1")
  # 0.0.0.0 거부
  (( m != 0 )) || return 1
  # 유효성 검사 (1 이 중간에 끊기면 거부)
  inv=$(( ~m & 0xFFFFFFFF ))
  (( (inv & (inv + 1)) == 0 )) || return 1
  # 앞에서부터 1 의 개수 = prefix
  while (( m & 0x80000000 )); do
    p=$(( p + 1 ))
    m=$(( (m << 1) & 0xFFFFFFFF ))
  done
  echo "$p"
}

# ==============================================================
# [5] bond0 설정 입력
#  - 기본값 : DHCP (static 전환용 주석 예시 포함)
#  - n 선택 시 : IP / 서브넷 / 게이트웨이 / DNS(선택) 입력
# ==============================================================
# 기본값 (DHCP)
BOND_NET="      dhcp4: true
#      addresses:
#        - 192.168.70.101/26
#      routes:
#        - to: default
#          via: 192.168.70.126
#      nameservers:
#        addresses:
#          - 168.126.63.1"

if ask_yn "bond0 를 DHCP 로 설정할까요? (y: DHCP / n: static)"; then
  echo ">> bond0: DHCP"
else
  # IP 주소 입력
  while true; do
    read -r -p "IP 주소 (예: 192.168.222.20): " BOND_IP
    valid_ip "$BOND_IP" && break
    echo "형식이 올바르지 않습니다."
  done

  # 서브넷 입력 (마스크 또는 prefix 숫자 -> prefix 로 변환)
  while true; do
    read -r -p "서브넷 (예: 255.255.254.0 또는 23 또는 /23): " BOND_MASK
    BOND_MASK=${BOND_MASK#/}   # 앞의 / 는 제거 (/23 -> 23)
    if [[ $BOND_MASK =~ ^[0-9]{1,2}$ ]] && (( BOND_MASK >= 1 && BOND_MASK <= 32 )); then
      BOND_PREFIX=$BOND_MASK
      break
    elif BOND_PREFIX=$(mask_to_prefix "$BOND_MASK"); then
      break
    fi
    echo "올바른 서브넷 마스크가 아닙니다."
  done

  # 게이트웨이 입력
  while true; do
    read -r -p "게이트웨이 (예: 192.168.222.1): " BOND_GW
    valid_ip "$BOND_GW" && break
    echo "형식이 올바르지 않습니다."
  done

  # static 설정으로 덮어쓰기
  BOND_NET="      dhcp4: false
      addresses:
        - ${BOND_IP}/${BOND_PREFIX}
      routes:
        - to: default
          via: ${BOND_GW}"

  # DNS 입력 (선택, 하나씩 입력하고 빈 엔터로 종료)
  if ask_yn "DNS 를 설정할까요?"; then
    dns_arr=()
    while true; do
      if (( ${#dns_arr[@]} == 0 )); then
        read -r -p "DNS 1 (예: 168.126.63.1): " d
      else
        read -r -p "DNS $(( ${#dns_arr[@]} + 1 )) (없으면 엔터): " d
        [[ -z $d ]] && break
      fi
      if valid_ip "$d"; then
        dns_arr+=("$d")
      else
        echo "형식이 올바르지 않습니다."
      fi
    done

    BOND_NET+="
      nameservers:
        addresses:"
    for d in "${dns_arr[@]}"; do
      BOND_NET+="
          - ${d}"
    done
  else
    # DNS 미설정 : 나중에 쓸 수 있게 주석 예시만 남김
    BOND_NET+="
#      nameservers:
#        addresses:
#          - 168.126.63.1"
  fi

  echo ">> bond0: static ${BOND_IP}/${BOND_PREFIX} / gw ${BOND_GW}"
fi

# ==============================================================
# [6] 기존 netplan 파일 백업
#  - .bak 이 없을 때만 생성 (처음 원본 보존)
# ==============================================================
[[ -f /etc/netplan/50-cloud-init.yaml.bak ]] || cp -p /etc/netplan/50-cloud-init.yaml /etc/netplan/50-cloud-init.yaml.bak

# ==============================================================
# [7] netplan 파일 작성
#  - bond0 부분은 [5] 에서 만든 ${BOND_NET} 으로 치환
#  - heredoc 에 따옴표가 없어서 본문의 $ 는 변수로 해석됨
# ==============================================================
cat <<EOF > /etc/netplan/50-cloud-init.yaml
network:
  version: 2
  ethernets:
    enp73s0f0np0:
      dhcp4: true
    enp73s0f1np1:
      dhcp4: true
    frontend0:
      dhcp4: false
      mtu: 9000
    frontend1:
      dhcp4: false
      mtu: 9000
    storage0:
      dhcp4: false
    storage1:
      dhcp4: false
    backend0:
      dhcp4: false
      dhcp6: false
      ignore-carrier: true
      optional: true
      mtu: 9100
#      addresses: [172.31.11.21/24]
    backend1:
      dhcp4: false
      dhcp6: false
      ignore-carrier: true
      optional: true
      mtu: 9100
#      addresses: [172.31.13.21/24]
    backend2:
      dhcp4: false
      dhcp6: false
      ignore-carrier: true
      optional: true
      mtu: 9100
#      addresses: [172.31.12.21/24]
    backend3:
      dhcp4: false
      dhcp6: false
      ignore-carrier: true
      optional: true
      mtu: 9100
#      addresses: [172.31.14.21/24]
  bonds:
    bond0:
      interfaces:
        - frontend0
        - frontend1
${BOND_NET}
      mtu: 9000
      parameters:
        mode: 802.3ad
        lacp-rate: fast
        transmit-hash-policy: layer3+4
        mii-monitor-interval: 100
EOF

# ==============================================================
# [8] netplan generate (문법 검사)
#  - 실제 네트워크에는 반영하지 않음
#  - 실패해도 스크립트가 바로 죽지 않도록 set +e 로 에러 메시지 확보
# ==============================================================
set +e
err_msg=$(netplan generate 2>&1)
rc=$?
set -e

if [[ $rc -ne 0 ]]; then
  echo "$err_msg"
  echo ""
  echo "netplan generate : FAIL"
  exit 1
fi

echo ""
echo "netplan generate : OK"

# ==============================================================
# [9] 작성 결과 확인
#  - bonds: 부터 파일 끝까지 출력 (입력값이 제대로 들어갔는지 확인)
# ==============================================================
echo ""
echo "---- 작성된 bond0 설정 ----"
sed -n '/^  bonds:/,$p' /etc/netplan/50-cloud-init.yaml
echo ""

# ==============================================================
# [10] netplan apply (확인 후 적용)
#  - y : 실제 네트워크에 반영 후 인터페이스 상태 출력
#  - n : 적용하지 않고 종료 (파일은 이미 변경된 상태)
# ==============================================================
if ask_yn "netplan 을 지금 적용할까요?"; then
  if netplan apply; then
    echo ""
    echo "netplan apply : OK"
  else
    echo ""
    echo "netplan apply : FAIL"
    exit 1
  fi
  echo ""
  ip -br link
else
  echo ""
  echo "적용하지 않았습니다. 나중에 수동으로 'netplan apply' 를 실행하세요."
		echo ""
fi

#!/bin/bash

ORANGE='\033[1;38;5;208m'
NC='\033[0m'

echo ""
echo "=========================================================="

for nic in $(ls /sys/class/net/ | grep -v lo); do
    # 물리 장치 여부 확인
    if [ ! -e /sys/class/net/$nic/device ]; then
        continue
    fi

    echo "Interface            : $nic"

    # PCI 주소 확인 후 Device 정보 추출 (PCI 버스 형식일 때만 lspci 실행)
    pci_addr=$(readlink -f /sys/class/net/$nic/device | awk -F/ '{print $NF}')
    if [[ "$pci_addr" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-9a-fA-F]$ ]]; then
        device_name=$(lspci -s "$pci_addr" 2>/dev/null | cut -d ' ' -f 2-)
        [ -z "$device_name" ] && device_name="N/A"
    else
        device_name="N/A (Non-PCI device: $pci_addr)"
    fi
    echo "Device               : $device_name"

    # Firmware 정보 추출 (버전 값만 주황색 출력)
    firmware_ver=$(ethtool -i "$nic" 2>/dev/null | awk -F: '/firmware-version/ {sub(/^[ \t]+/, "", $2); print $2}')
    [ -z "$firmware_ver" ] && firmware_ver="N/A"
    echo -e "Firmware             : ${ORANGE}${firmware_ver}${NC}"

    echo "=========================================================="
done

echo ""

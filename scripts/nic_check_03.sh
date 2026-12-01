#!/bin/bash

### 로그 저장 : /test/result/rbln_log/nic_check.log
### 터미널 화면에 결과 출력

### NIC_check ###
# 물리 NIC
# MAC 주소
# PCI 주소
# Slot
# Device
# Driver / Firmware
# Supported Speeds
# Link Speed
# IP Addr


#################################################################
# 로그 디렉토리 생성 및 파일 지정
#################################################################

LOG_DIR="/test/result/rbln_log"
LOG_FILE="$LOG_DIR/nic_check.log"

echo ""
echo "=========================================================="
echo ""

# 디렉토리 존재 여부 확인 및 생성 프로세스
if [ -d "$LOG_DIR" ]; then
    echo "[INFO] 디렉토리가 이미 존재하므로 생략합니다. ($LOG_DIR)"
else
    mkdir -p "$LOG_DIR"
    if [ $? -eq 0 ]; then
        echo "[SUCCESS] 디렉토리 생성 성공! ($LOG_DIR)"
    else
        echo "[FAILED] 디렉토리 생성 실패"
        exit 1
    fi
fi

echo ""

#################################################################
# NIC_check
#################################################################

{
    echo "=========================================================="
    echo " NIC Check Report - $(date '+%Y-%m-%d')"
    echo "=========================================================="

    for nic in $(ls /sys/class/net/ | grep -v lo); do
        # 물리 NIC 여부 확인
        if [ ! -e /sys/class/net/$nic/device ]; then
            continue
        fi

        echo "Interface            : $nic"

        # MAC 주소
        mac_addr=$(cat /sys/class/net/$nic/address 2>/dev/null || echo "N/A")
        echo "MAC Addr             : $mac_addr"

        # PCI 주소 (또는 USB/기타 버스 식별자)
        pci_addr=$(readlink -f /sys/class/net/$nic/device | awk -F/ '{print $NF}')
        echo "PCI Addr             : $pci_addr"

        # Slot
        if [[ "$pci_addr" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-9a-fA-F]$ ]]; then
            slot=$(sudo dmidecode -t slot | awk -v pci="$pci_addr" '
                BEGIN {slot="N/A"}
                /Designation:/ {slot_name=$2}
                $0 ~ pci {slot=slot_name}
                END {print slot}
            ')
            [ -z "$slot" ] && slot="N/A"
        else
            slot="N/A"
        fi
        echo "Slot                 : $slot"

        # Device (PCI 주소 형식일 때만 lspci 실행, USB 장치면 sysfs 제품명 조회)
        if [[ "$pci_addr" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-9a-fA-F]$ ]]; then
            device_name=$(lspci -s "$pci_addr" 2>/dev/null | cut -d ' ' -f 2-)
            [ -z "$device_name" ] && device_name="N/A"
        else
            usb_dev_path="/sys/class/net/$nic/device/.."
            manufacturer=$(cat "$usb_dev_path/manufacturer" 2>/dev/null)
            product=$(cat "$usb_dev_path/product" 2>/dev/null)
            device_name=$(echo "$manufacturer $product" | xargs)
            [ -z "$device_name" ] && device_name="N/A (Non-PCI)"
        fi
        echo "Device               : $device_name"

        # Driver / Firmware
        ethtool -i $nic 2>/dev/null | awk -F: '
            /driver/ {print "Driver               :" $2}
            /firmware-version/ {print "Firmware             :" $2}
        '

        # Supported Speeds (중복 제거 및 정렬하여 한 줄로 출력)
        supp_speeds=$(ethtool $nic 2>/dev/null | awk '
            /Supported link modes:/ { in_supp=1 }
            in_supp && (/Supports auto-negotiation:/ || /Supported pause frame use:/) { in_supp=0 }
            in_supp {
                for (i=1; i<=NF; i++) {
                    if (match($i, /([0-9]+)base/, m)) {
                        val = m[1] + 0
                        if (val >= 1000) {
                            speeds[val] = (val / 1000) "G"
                        } else {
                            speeds[val] = val "M"
                        }
                    }
                }
            }
            END {
                n = asorti(speeds, sorted_keys, "@val_num_asc")
                out = ""
                for (i=1; i<=n; i++) {
                    out = (out == "" ? "" : out ", ") speeds[sorted_keys[i]]
                }
                print (out == "" ? "N/A" : out)
            }
        ')
        echo "Supported Speeds     : $supp_speeds"

        # Link Speed
        link_speed=$(ethtool $nic 2>/dev/null | awk -F: '/Speed:/ {print $2}' | sed 's/^[ \t]*//')
        [ -z "$link_speed" ] && link_speed="Unknown!"
        echo "Link Speed           : $link_speed"

        # IP Addr
        ip_addr=$(ip -4 addr show $nic | grep -oP '(?<=inet\s)\d+(\.\d+){3}' || echo "None")
        echo "IP Addr              : ${ip_addr:-None}"

        echo "=========================================================="
    done
} | sed -e '1{/^$/d}' > "$LOG_FILE"

# 터미널 화면 출력
cat "$LOG_FILE"

echo ""
echo "[COMPLETE] NIC 체크 완료! 결과가 파일에 저장되었습니다."
echo ""
echo "로그 경로 : $LOG_FILE"
echo ""

#!/bin/bash
set -e

# 프롬프트 및 대화형 팝업 창 차단
export DEBIAN_FRONTEND=noninteractive

# 버전 설정
TARGET_VER="6.8.0-138-generic"

# 대상 커널 설치
apt update
apt install -y \
  linux-image-${TARGET_VER} \
  linux-headers-${TARGET_VER} \
  linux-modules-${TARGET_VER} \
  linux-modules-extra-${TARGET_VER}

# 타겟 커널 패키지 hold
apt-mark hold \
  linux-image-${TARGET_VER} \
  linux-headers-${TARGET_VER} \
  linux-modules-${TARGET_VER} \
  linux-modules-extra-${TARGET_VER}

# GRUB 설정 변경 (saved default만 사용, SAVEDEFAULT 제거)
sed -i '/^GRUB_SAVEDEFAULT=/d' /etc/default/grub
sed -i 's/^GRUB_DEFAULT=.*/GRUB_DEFAULT=saved/' /etc/default/grub

# GRUB 설정 갱신
update-grub

# GRUB 엔트리 존재 확인
ENTRY="Ubuntu, with Linux ${TARGET_VER}"
if ! grep -q "menuentry '${ENTRY}'" /boot/grub/grub.cfg; then
  echo ""
  echo "[ERROR] '${ENTRY}' 엔트리가 grub.cfg에 없습니다." >&2
  echo ""
  exit 1
fi

# 타겟 커널로 부팅 고정
grub-set-default "Advanced options for Ubuntu>Ubuntu, with Linux ${TARGET_VER}"

# 결과 확인
echo ""
echo "=============================="
echo "[INFO] hold 목록 :"
apt-mark showhold
echo "[INFO] GRUB saved_entry :"
grub-editenv list

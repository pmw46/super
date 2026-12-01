cd /etc/systemd/network/

# 기존에 잘못 만들어진 파일이나 빈 파일들 정리
rm -f [1-3]*.link

# 백엔드 (400G, 슬롯 번호 오름차순 : SLOT5 -> SLOT6 -> SLOT8 -> SLOT13)
cat << 'EOF' > 10-backend0.link
[Match]
Path=pci-0000:d5:00.0

[Link]
Name=backend0
EOF

cat << 'EOF' > 11-backend1.link
[Match]
Path=pci-0000:85:00.0

[Link]
Name=backend1
EOF

cat << 'EOF' > 12-backend2.link
[Match]
Path=pci-0000:53:00.0

[Link]
Name=backend2
EOF

cat << 'EOF' > 13-backend3.link
[Match]
Path=pci-0000:05:00.0

[Link]
Name=backend3
EOF

# 스토리지 (200G, SLOT7 듀얼 포트)
cat << 'EOF' > 20-storage0.link
[Match]
Path=pci-0000:a1:00.0

[Link]
Name=storage0
EOF

cat << 'EOF' > 21-storage1.link
[Match]
Path=pci-0000:a1:00.1

[Link]
Name=storage1
EOF

# 프론트엔드 (25G, AIOM 듀얼 포트)
cat << 'EOF' > 30-frontend0.link
[Match]
Path=pci-0000:71:00.0

[Link]
Name=frontend0
EOF

cat << 'EOF' > 31-frontend1.link
[Match]
Path=pci-0000:71:00.1

[Link]
Name=frontend1
EOF

# 설정 반영을 위한 initramfs 업데이트
echo "Updating initramfs..."
update-initramfs -u -k $(uname -r)
echo ""

echo "Done! Please reboot your system to apply network interface renaming."

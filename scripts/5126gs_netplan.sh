#!/bin/bash
set -euo pipefail

cp -p /etc/netplan/50-cloud-init.yaml /etc/netplan/50-cloud-init.yaml.bak

cat <<'EOF' > /etc/netplan/50-cloud-init.yaml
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
      dhcp4: true
#      addresses:
#        - 192.168.70.101/26
#      routes:
#        - to: default
#          via: 192.168.70.126
#      nameservers:
#        addresses:
#          - 168.126.63.1
      mtu: 9000
      parameters:
        mode: 802.3ad
        lacp-rate: fast
        transmit-hash-policy: layer3+4
        mii-monitor-interval: 100
EOF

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

echo "netplan generate : OK"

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

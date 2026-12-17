#!/bin/bash
# Dong goi GFN12.app da build thanh .deb cho thiet bi jailbreak
set -euo pipefail
cd "$(dirname "$0")/.."

APP=$(find build -type d -name "GFN12.app" -path "*Release-iphoneos*" | head -1)
[ -d "$APP" ] || { echo "Khong tim thay GFN12.app"; exit 1; }

rm -rf pkg && mkdir -p pkg/Applications
cp -R "$APP" pkg/Applications/GFN12.app
cp -R packaging/DEBIAN pkg/DEBIAN
chmod 755 pkg/DEBIAN/postinst pkg/DEBIAN/postrm

# Ky gia bang ldid (jailbreak khong kiem tra chu ky that)
ldid -Spackaging/entitlements.plist pkg/Applications/GFN12.app/GFN12

SIZE=$(du -sk pkg | cut -f1)
echo "Installed-Size: $SIZE" >> pkg/DEBIAN/control

mkdir -p out
# -Zgzip: dpkg tren iOS cu khong doc duoc zstd
VERSION=$(grep ^Version: packaging/DEBIAN/control | cut -d" " -f2)
dpkg-deb -Zgzip -b pkg "out/com.daley.gfn12_${VERSION}_iphoneos-arm.deb"
ls -la out/

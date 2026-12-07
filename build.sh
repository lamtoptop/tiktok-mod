#!/usr/bin/env bash
# Build ZakaTikTokMod.dylib bằng Theos.
#
# Cần: macOS hoặc Linux có Theos + iOS SDK 14.0+
#   export THEOS=$HOME/theos
#   bash build.sh
#
# Nếu bạn không có Mac: dùng GitHub Actions (file .github/workflows/build.yml)
# — đẩy repo lên GitHub là nó tự build và cho tải .dylib về.
set -e

cd "$(dirname "$0")"

if [ -z "$THEOS" ]; then
  for p in "$HOME/theos" "/opt/theos" "/var/theos"; do
    if [ -d "$p" ]; then THEOS="$p"; break; fi
  done
fi

if [ -z "$THEOS" ] || [ ! -d "$THEOS" ]; then
  cat <<'EOF'
[!] Chưa tìm thấy Theos.

Mac:
  brew install ldid xz
  git clone --recursive https://github.com/theos/theos.git ~/theos
  curl -L https://github.com/theos/sdks/archive/master.tar.gz | tar xz -C /tmp
  mv /tmp/sdks-master/iPhoneOS16.5.sdk ~/theos/sdks/
  export THEOS=~/theos

Không có Mac → đẩy repo này lên GitHub, workflow sẽ build hộ.
EOF
  exit 1
fi

export THEOS
export TARGET=iphone:clang:latest:14.0
export ARCHS=arm64

make clean || true
make FINALPACKAGE=1

mkdir -p dist
DYLIB=$(find .theos/obj -name '*.dylib' -type f | head -n 1)

if [ -z "$DYLIB" ]; then
  echo "[!] Không tìm thấy .dylib — xem log build ở trên."
  exit 1
fi

cp "$DYLIB" dist/ZakaTikTokMod.dylib
echo
echo "=== OK ==="
ls -lh dist/ZakaTikTokMod.dylib
echo
echo "Bước tiếp: mở TrollFools → chọn TikTok → Inject dylib → chọn file vừa build."

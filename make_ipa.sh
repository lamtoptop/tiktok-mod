#!/usr/bin/env bash
# make_ipa.sh — bơm ZakaTikTokMod.dylib vào TikTok .ipa ngay trên máy của bạn.
#
# Dùng khi bạn đã có 2 thứ:
#   1) ZakaTikTokMod.dylib  (tải từ GitHub Actions artifacts)
#   2) TikTok .ipa bản DECRYPT (không phải IPA tải từ App Store)
#
# Cách chạy (macOS, đã cài python3):
#   ./make_ipa.sh                          # tự tìm IPA trong ./ipa và dylib trong ./dist
#   ./make_ipa.sh TikTok_dec.ipa mod.dylib # chỉ định tay
#
# Kết quả: TikTok_dec_mod.ipa  -> kéo vào Sideloadly / Esign / TrollStore để cài.

set -euo pipefail
cd "$(dirname "$0")"

DY="${2:-}"
IPA="${1:-}"

if [ -z "$DY" ]; then
  DY=$(find . -maxdepth 2 -name '*.dylib' -type f | head -n 1 || true)
fi
if [ -z "$DY" ] || [ ! -f "$DY" ]; then
  echo "❌ Không thấy file .dylib."
  echo "   Tải ZakaTikTokMod.dylib từ GitHub Actions artifacts rồi bỏ vào thư mục này."
  exit 1
fi

if [ -z "$IPA" ]; then
  IPA=$(find ./ipa -maxdepth 2 -name '*.ipa' -type f 2>/dev/null | head -n 1 || true)
fi
if [ -z "$IPA" ] || [ ! -f "$IPA" ]; then
  echo "❌ Không thấy file .ipa."
  echo "   Bỏ IPA bản decrypted vào thư mục ./ipa/ rồi chạy lại."
  exit 1
fi

echo "→ dylib: $DY"
echo "→ ipa  : $IPA"
echo

mkdir -p dist_ipa
base=$(basename "$IPA" .ipa)
python3 inject_ipa.py "$IPA" "$DY" -o "dist_ipa/${base}_mod.ipa"

echo
echo "✅ Xong: dist_ipa/${base}_mod.ipa"
echo "   Cài bằng: TrollStore (IPA đã mod) | Sideloadly | Esign"

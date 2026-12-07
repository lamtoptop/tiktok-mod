#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
inject_ipa.py — bơm dylib vào TikTok .ipa (bản đã decrypt) để sideload.

Cách dùng:
    python3 inject_ipa.py TikTok_decrypted.ipa ZakaTikTokMod.dylib -o TikTok_mod.ipa

Sau đó đưa file .ipa kết quả vào Sideloadly / AltStore để ký + cài
(Sideloadly sẽ tự re-sign bằng Apple ID của bạn).

Yêu cầu: file .ipa đầu vào phải là bản DECRYPT (mua/ share bản "decrypted ipa",
hoặc tự dump từ máy đã jailbreak). IPA lấy từ App Store (bản mã hoá) thì bơm
dylib vào vẫn chạy sai / crash vì binary bị FairPlay encrypt.

Chỉ hỗ trợ Mach-O thin (arm64). Nếu binary là fat, dùng `lipo -thin arm64` trước.
"""

import argparse
import os
import plistlib
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF

DYLIB_INSTALL_PATH = "@executable_path/Frameworks/ZakaTikTokMod.dylib"


def align(value, a):
    return (value + a - 1) & ~(a - 1)


def build_lc_load_dylib(path_bytes):
    name = path_bytes + b"\x00"
    cmdsize = align(24 + len(name), 8)
    out = struct.pack("<IIIIII", LC_LOAD_DYLIB, cmdsize, 24, 2, 0x00010000, 0x00010000)
    out += name + b"\x00" * (cmdsize - 24 - len(name))
    assert len(out) == cmdsize
    return out


def inject_load_command(binary_path, install_path=DYLIB_INSTALL_PATH):
    with open(binary_path, "rb") as f:
        data = bytearray(f.read())

    if len(data) < 32:
        raise SystemExit("File binary quá nhỏ, không phải Mach-O.")

    magic_le = struct.unpack_from("<I", data, 0)[0]
    magic_be = struct.unpack_from(">I", data, 0)[0]

    if magic_be in (FAT_MAGIC, FAT_MAGIC_64):
        raise SystemExit(
            "Binary là fat (nhiều kiến trúc). Hãy tách trước:\n"
            "  lipo -thin arm64 <binary> -output <binary>.arm64\n"
            "rồi chạy lại tool này."
        )
    if magic_le != MH_MAGIC_64:
        raise SystemExit("Không phải Mach-O 64-bit (magic=0x%08x)." % magic_le)

    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    lc_start = 32
    lc_end = lc_start + sizeofcmds

    # tìm section đầu tiên có dữ liệu trong segment fileoff == 0 (__TEXT)
    off = lc_start
    min_section_off = None
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_SEGMENT_64:
            fileoff, = struct.unpack_from("<Q", data, off + 40)
            nsects, = struct.unpack_from("<I", data, off + 64)
            s = off + 72
            for _s in range(nsects):
                s_off, = struct.unpack_from("<I", data, s + 48)
                if fileoff == 0 and s_off > 0:
                    if min_section_off is None or s_off < min_section_off:
                        min_section_off = s_off
                s += 80
        if cmdsize < 8:
            raise SystemExit("Load command hỏng (cmdsize=%d)." % cmdsize)
        off += cmdsize

    if off != lc_end:
        raise SystemExit(
            "Header không nhất quán: đọc %d load command nhưng kết thúc ở offset %d, "
            "trong khi sizeofcmds báo %d. Dừng lại để không làm hỏng file." % (ncmds, off, lc_end)
        )

    if min_section_off is None:
        raise SystemExit("Không đọc được section đầu tiên của __TEXT.")

    payload = build_lc_load_dylib(install_path.encode("utf-8"))
    free = min_section_off - lc_end

    if free < len(payload):
        # header không đủ chỗ -> nhường cho insert_dylib (nó tự dời/nới header)
        tool = shutil.which("insert_dylib")
        if tool:
            print("[*] Header thiếu chỗ (%d/%d byte) -> dùng insert_dylib" % (free, len(payload)))
            res = subprocess.run(
                [tool, "--inplace", "--strip-codesig", "--all-yes", install_path, binary_path],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            )
            if res.returncode == 0:
                print("[+] insert_dylib OK")
                return
            print(res.stdout.decode("utf-8", "replace"))
            raise SystemExit("insert_dylib thất bại (exit %d)." % res.returncode)
        raise SystemExit(
            "Không đủ chỗ trong header (cần %d byte, còn %d).\n"
            "Cách xử lý: cài insert_dylib (brew install insert_dylib), hoặc inject bằng TrollFools / Azule."
            % (len(payload), free)
        )

    data[lc_end:lc_end + len(payload)] = payload
    struct.pack_into("<II", data, 16, ncmds + 1, sizeofcmds + len(payload))

    with open(binary_path, "wb") as f:
        f.write(data)

    print("[+] Đã chèn LC_LOAD_DYLIB (%d byte, còn trống %d)" % (len(payload), free))


def is_fat(binary_path):
    with open(binary_path, "rb") as f:
        head = f.read(4)
    return head in (b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf")


def thin_binary(binary_path):
    """App Store .ipa 有时是 fat (arm64 + arm64e). Tool chỉ xử lý thin."""
    if not is_fat(binary_path):
        return
    lipo = shutil.which("lipo")
    if not lipo:
        raise SystemExit(
            "Binary là fat (nhiều kiến trúc) và máy này không có lipo.\n"
            "Chạy tool trên macOS, hoặc tự chạy: lipo -thin arm64 <binary> -output <tên mới>\n"
            "rồi đổi tên lại cho khớp CFBundleExecutable."
        )
    tmp = binary_path + ".thin"
    subprocess.run([lipo, "-thin", "arm64", binary_path, "-output", tmp], check=True)
    os.replace(tmp, binary_path)
    print("[+] Binary fat -> đã tách arm64")


def find_app_dir(root):
    payload = os.path.join(root, "Payload")
    if not os.path.isdir(payload):
        raise SystemExit("Không thấy thư mục Payload/ trong IPA.")
    for name in os.listdir(payload):
        p = os.path.join(payload, name)
        if name.endswith(".app") and os.path.isdir(p):
            return p
    raise SystemExit("Không thấy file .app trong Payload/.")


def repack(src_dir, out_path):
    if os.path.exists(out_path):
        os.remove(out_path)
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for base, dirs, files in os.walk(src_dir):
            for d in dirs:
                full = os.path.join(base, d)
                rel = os.path.relpath(full, src_dir)
                zi = zipfile.ZipInfo(rel + "/")
                zi.external_attr = (0o40755 << 16) | 0x10
                z.writestr(zi, b"")
            for f in files:
                full = os.path.join(base, f)
                rel = os.path.relpath(full, src_dir)
                z.write(full, rel)
    print("[+] IPA mới: %s (%.1f MB)" % (out_path, os.path.getsize(out_path) / 1048576.0))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ipa", help="IPA đã decrypt")
    ap.add_argument("dylib", help="file .dylib build ra từ Theos")
    ap.add_argument("-o", "--output", default=None, help="IPA đầu ra")
    ap.add_argument("--install-path", default=DYLIB_INSTALL_PATH)
    args = ap.parse_args()

    out = args.output or (os.path.splitext(os.path.basename(args.ipa))[0] + "_mod.ipa")

    # tên file dylib thực tế phải khớp đường dẫn nhúng trong binary,
    # nếu không app sẽ không tìm thấy dylib lúc khởi động
    if args.install_path == DYLIB_INSTALL_PATH:
        args.install_path = "@executable_path/Frameworks/" + os.path.basename(args.dylib)

    tmp = tempfile.mkdtemp(prefix="zk_ipa_")
    try:
        with zipfile.ZipFile(args.ipa) as z:
            z.extractall(tmp)

        app_dir = find_app_dir(tmp)
        info_path = os.path.join(app_dir, "Info.plist")
        with open(info_path, "rb") as f:
            info = plistlib.load(f)
        exe_name = info.get("CFBundleExecutable")
        if not exe_name:
            raise SystemExit("Info.plist không có CFBundleExecutable.")
        exe_path = os.path.join(app_dir, exe_name)
        print("[*] App: %s" % os.path.basename(app_dir))
        print("[*] Binary: %s" % exe_name)

        thin_binary(exe_path)
        inject_load_command(exe_path, args.install_path)

        fw_dir = os.path.join(app_dir, "Frameworks")
        os.makedirs(fw_dir, exist_ok=True)
        shutil.copy2(args.dylib, os.path.join(fw_dir, os.path.basename(args.dylib)))
        print("[+] Copy dylib -> Frameworks/%s" % os.path.basename(args.dylib))

        repack(tmp, out)
        print("\nXong. Giờ mở Sideloadly, kéo file %s vào, nhập Apple ID để ký và cài." % out)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())

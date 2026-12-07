# STATUS — Zaka TikTok Mod (iOS)

## Phiên bản hiện tại: 2.1.0

### 2.1.0 (thêm 2026-12-07) — đường ra file .ipa cài được
- [x] Workflow GitHub đổi thành `build-tiktokmod`, làm **2 việc trong 1 lần chạy**:
      build dylib → nếu repo có `ipa/*.ipa` thì tự bơm luôn → artifact `TikTok-mod-ipa`
- [x] `inject_ipa.py` tự xử lý binary **fat** (arm64 + arm64e) bằng `lipo -thin`
      (bản trước gặp fat là báo lỗi, đứng giữa đường)
- [x] `inject_ipa.py` tự fallback sang `insert_dylib` khi header hết chỗ cho LC_LOAD_DYLIB
- [x] Thêm kiểm tra tính nhất quán header: nếu `sizeofcmds` không khớp số load command
      đọc được thì **dừng, không ghi file** (tránh làm hỏng binary trong im lặng)
- [x] `make_ipa.sh`: 1 lệnh trên máy Mac (tự tìm IPA trong `./ipa`, dylib trong `./dist`)
- [x] Thư mục `ipa/` + hướng dẫn
- [x] **Đã test**: tạo Mach-O 64-bit tổng hợp + IPA giả, chạy toàn bộ luồng bơm →
      ncmds 1→2, sizeofcmds 152→224, LC_LOAD_DYLIB 72 byte đúng đường dẫn,
      LC của `__TEXT` giữ nguyên, code segment từ offset 4096 **không đổi 1 byte**

### Đã làm
- [x] Hook engine viết lại: runtime swizzle thuần, **không dùng Logos / không link substrate**
      → dylib inject bằng TrollFools / Sideloadly đều chạy, không cần jailbreak
- [x] Hook động: mỗi lần gọi đều kiểm tra cờ trong config → tắt trong menu là trả về hàm gốc
      (bản 1.0 hook cứng lúc khởi động, tắt xong phải mở lại app)
- [x] Chống hook trùng (NSMutableSet) → chống đệ quy vô hạn làm crash
- [x] Hook đúng class con (class_addMethod) → không làm hỏng implementation của class cha
- [x] Nút nổi "ZK" + bảng cài đặt đầy đủ (4 công tắc + mã vùng + trạng thái hook + reset)
- [x] Window riêng có hitTest xuyên suốt → nút nổi không chặn thao tác TikTok
- [x] Nút kéo được, nhớ vị trí, tự mờ sau 2.5s
- [x] Config chuyển sang `Documents/zk_tiktokmod.plist` (bản 1.0 đọc JSON ở
      `/var/mobile/Library/Preferences` — đường dẫn này inject bằng TrollFools **không ghi được**)
- [x] Build: library.mk → ra .dylib thuần (bản 1.0 dùng tweak.mk + substrate)
- [x] CI build trên GitHub Actions (không cần Mac)
- [x] inject_ipa.py: tự khớp tên dylib với đường dẫn nhúng

### Chưa làm / đã biết
- [ ] **Chưa compile thật** — máy build hiện tại là Linux, không có iOS SDK/Theos
      (LLVM thiếu binary, sudo bị chặn). Cần build trên macOS hoặc GitHub Actions.
      Đây là lý do duy nhất chưa có file .dylib trong gói này.
- [ ] Chưa test trên máy thật: cần biết version TikTok cụ thể để đối chiếu tên hàm.
- [ ] Pattern hook theo tên (watermark / isLogin / canDownload / isAd) — nếu TikTok đổi tên
      thì bảng điều khiển sẽ hiện "Đang hook: 0 hàm".

### Nếu user báo lỗi, hỏi trước
1. Version TikTok đang dùng (Cài đặt > TikTok)
2. iOS bao nhiêu, cài bằng đường nào (TrollFools / Sideloadly / jailbreak)
3. "Đang hook: N hàm" hiện số mấy
4. Có crash không, crash lúc mở app hay lúc bấm nút

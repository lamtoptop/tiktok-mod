# Zaka TikTok Mod (iOS) — có menu chỉnh trong app

Mod TikTok cho iOS + **nút nổi "ZK" để bật/tắt từng tính năng ngay trên máy**,
không cần build lại, không cần cài thêm app settings.

---

## 1. Có gì trong menu

Bấm nút tròn **ZK** (nổi trên màn hình TikTok, kéo được, 2.5 giây không chạm thì mờ đi cho đỡ chướng mắt):

| Mục | Tác dụng |
|---|---|
| **Bỏ watermark** | Video tải về không còn logo + @username người đăng |
| **Tải video không cần đăng nhập** | Xem/tải video công khai, không bị chặn vì chưa login |
| **Chặn quảng cáo** | Ẩn video tài trợ, quảng cáo chèn giữa feed |
| **Giả khu vực** | Đổi mã vùng TikTok nhìn thấy (US / JP / VN / GB / DE hoặc gõ tay) |

Gạt công tắc là **có hiệu lực ngay** (ghi thẳng vào `Documents/zk_tiktokmod.plist`).
Riêng mục *Giả khu vực* cần mở lại TikTok vì app cache locale lúc khởi động.

Cuối bảng có dòng **"Đang hook: N hàm"** — nếu N = 0 thì mod chưa ăn (xem mục 5).
Nút **"Khôi phục mặc định"** bật lại tất cả nếu bạn lỡ tắt hết.

---

## 2. Build ra file .dylib

Mod này là một `dylib`. Bạn cần build 1 lần, sau đó inject vào TikTok.

### Cách A — không có Mac (khuyến nghị)

Repo này đã kèm sẵn workflow GitHub Actions (`.github/workflows/build.yml`).

1. Tạo repo **private** trên GitHub, đẩy toàn bộ thư mục này lên
2. Vào tab **Actions** → chọn `build-tiktokmod` → **Run workflow**
3. Đợi ~3 phút → mở lần chạy vừa xong → tải **Artifacts → ZakaTikTokMod-dylib**
4. Giải nén ra `ZakaTikTokMod.dylib`

Đây là cách duy nhất nếu bạn chỉ có iPhone: máy build của GitHub là macOS có sẵn iOS SDK.

### Muốn luôn file .ipa đã mod (cài được ngay, không phải tự bơm)

Workflow này làm luôn bước bơm dylib vào IPA, bạn chỉ cần đưa IPA vào repo:

1. Trong repo, tạo thư mục `ipa/` (đã có sẵn kèm file README)
2. Bỏ file **TikTok bản decrypted** vào đó, ví dụ `ipa/TikTok_dec.ipa`
   - IPA tải từ App Store **không dùng được** (FairPlay mã hoá → bơm vào là crash)
3. Chạy workflow như trên
4. Tải thêm artifact **`TikTok-mod-ipa`** → bên trong là `TikTok_dec_mod.ipa`

File đó đã có sẵn dylib + đã chèn lệnh nạp dylib vào binary. Việc còn lại chỉ là **ký**:
kéo vào TrollStore (nếu máy hỗ trợ), Sideloadly, hoặc Esign.

> Không có IPA? **Không cần.** Cứ dùng `ZakaTikTokMod.dylib` + TrollFools (Đường 1 bên dưới) —
> cách đó inject thẳng vào TikTok đang cài trên máy, không đụng file IPA nào.

Bơm tay trên máy của bạn (macOS, có python3):

```bash
./make_ipa.sh                      # tự tìm ipa trong ./ipa và dylib trong ./dist
./make_ipa.sh TikTok_dec.ipa ZakaTikTokMod.dylib
```

### Cách B — có Mac

```bash
brew install ldid xz
git clone --recursive https://github.com/theos/theos.git ~/theos
mkdir -p ~/theos/sdks
curl -L https://github.com/theos/sdks/archive/master.tar.gz | tar xz -C /tmp
mv /tmp/sdks-master/iPhoneOS*.sdk ~/theos/sdks/

export THEOS=~/theos
bash build.sh
# → dist/ZakaTikTokMod.dylib
```

### Cách C — nhờ người build hộ

Gửi nguyên thư mục này cho ai có Mac, họ chạy `bash build.sh` là ra file `.dylib`.
Đúng 1 file, không cần thêm gì.

---

## 3. Cài lên iPhone (3 đường)

### Đường 1 — TrollStore + TrollFools ✅ dễ nhất, không cần jailbreak

Yêu cầu: iOS **14.0 – 16.6.1**, hoặc **17.0** (máy cài được TrollStore).

1. Cài **TrollStore** (theo hướng dẫn của TrollStore cho đúng máy/phiên bản iOS của bạn)
2. Cài **TrollFools** (IPA)
3. Mở TrollFools → chọn **TikTok** → **Inject dylib** → chọn `ZakaTikTokMod.dylib`
4. Mở TikTok → thấy nút **ZK** là xong

Ưu điểm: không cần jailbreak, máy vẫn dùng bình thường, cài 1 lần dùng mãi.

### Đường 2 — Bơm vào IPA rồi ký (Sideloadly / Esign)

Yêu cầu: **IPA đã decrypt** (bản App Store bị FairPlay, bơm vào là crash ngay).

```bash
python3 inject_ipa.py TikTok_decrypted.ipa ZakaTikTokMod.dylib -o TikTok_mod.ipa
```

Rồi đưa `TikTok_mod.ipa` vào **Sideloadly** ký bằng Apple ID (free = 7 ngày phải ký lại,
hoặc dùng certificate trả phí = 1 năm), sau đó cài.

### Đường 3 — Jailbreak

Máy đã jailbreak (Dopamine 15–16.6.1 / palera1n / unc0ver): copy
`ZakaTikTokMod.dylib` vào `/usr/lib/` rồi `killall -9 TikTok`, hoặc đóng gói `.deb` và cài.

---

## 4. Sau khi cài

1. Mở TikTok → đợi ~2 giây → nút **ZK** hiện ra (góc phải, cách mép trên một chút)
2. Bấm **ZK** → bảng cài đặt mở ra
3. Bật/tắt theo nhu cầu → đóng bảng
4. Tải thử 1 video để xem watermark còn hay mất

Nút **ZK** kéo được: giữ và kéo sang chỗ khác nếu nó che nút của TikTok. Vị trí được nhớ cho lần sau.

---

## 5. Nếu không thấy nút / không ăn

| Hiện tượng | Nguyên nhân & cách xử lý |
|---|---|
| Không thấy nút ZK | Dylib chưa được inject đúng app. Kiểm tra TrollFools đã inject vào **TikTok** (`com.zhiliaoapp.musically`) chưa |
| Bảng mở nhưng "Đang hook: 0 hàm" | TikTok đổi tên hàm nội bộ ở bản này → hook trượt. Gửi mình biết version TikTok đang dùng |
| Bật "Bỏ watermark" mà video vẫn có logo | Video đó TikTok trả về bản đã đóng dấu sẵn ở server; thử video khác. Hoặc tắt/bật lại rồi mở lại app |
| TikTok văng khi mở | Tắt mục gây lỗi: mở lại app, vào bảng, tắt lần lượt từng mục để tìm ra cái gây crash, rồi báo mình |
| Bảng mở mà TikTok "đơ", bấm không ăn | Đóng bảng bằng nút **Đóng** (không phải vuốt xuống). Nếu vẫn đơ, tắt app mở lại |

Log để xem khi cần: mở Console của Mac/Xcode, lọc `ZK-TikTok`.

---

## 6. Giới hạn thật (nói trước cho khỏi mất công)

- Mod này hook theo **tên hàm**, không hard-code địa chỉ → sống qua các bản update nhỏ,
  nhưng nếu TikTok đổi tên nhiều thì phải cập nhật lại danh sách pattern.
- **Không có** tính năng tải video private, xem video bị chặn, hay tăng view/follow — mấy cái đó
  không làm được bằng hook client.
- "Giả khu vực" chỉ đổi phần **client đọc được**. TikTok vẫn có thể nhận ra vùng thật từ IP,
  SIM, tài khoản → đổi vùng xong vẫn nên dùng kèm VPN nếu cần nội dung vùng đó.
- Tài khoản dùng mod có rủi ro bị TikTok gắn cờ (không cao với mấy tính năng này, nhưng có).
  Acc quan trọng thì đừng thử.

---

## 7. Cấu trúc code

```
ZKTweak.m           # entry + hook engine (runtime swizzle, không cần substrate)
ZKModConfig.h/.m    # đọc/ghi Documents/zk_tiktokmod.plist
ZKSettingsPanel.h/.m# nút nổi ZK + bảng cài đặt
Makefile            # Theos, build ra .dylib
build.sh            # build 1 lệnh
inject_ipa.py       # bơm dylib vào IPA đã decrypt
make_ipa.sh         # chạy 1 lệnh: tìm IPA trong ./ipa + dylib -> ra IPA đã mod
ipa/                # chỗ bỏ file TikTok .ipa (bản decrypted) nếu muốn ra luôn IPA
.github/workflows/  # build tự động trên GitHub (không cần Mac)
```

Muốn thêm tính năng mới: viết thêm một hàm `ZKHook...` trong `ZKTweak.m`, thêm 1 dòng công tắc
trong `ZKSettingsPanel.m`, thêm key mặc định trong `ZKModConfig.m`. Không phải sửa gì khác.

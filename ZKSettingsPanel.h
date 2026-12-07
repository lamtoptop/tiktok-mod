// Zaka TikTok Mod — bảng điều khiển nổi (settings panel)
#import <UIKit/UIKit.h>

// Cài nút nổi "ZK" + bảng cài đặt lên app đang chạy.
// Gọi 1 lần trong %ctor; nếu scene chưa sẵn sàng thì tự thử lại.
void ZKInstallFloatingButton(void);

// Gỡ hẳn (không dùng trong bản này, để dành cho lệnh tắt khẩn cấp).
void ZKRemoveFloatingButton(void);

// Zaka TikTok Mod — cấu hình dùng chung giữa tweak và bảng điều khiển
#import <Foundation/Foundation.h>

NSString      *ZKConfigPath(void);          // <sandbox app>/Documents/zk_tiktokmod.plist
NSDictionary  *ZKConfigDict(void);          // tự nạp lại khi file bị sửa bên ngoài
BOOL           ZKOn(NSString *key);         // đọc 1 cờ, mặc định theo ZKDefaults
NSString      *ZKRegionCode(void);          // "US"/"JP"/... hoặc nil nếu tắt fakeRegion
void           ZKLoadConfig(void);
void           ZKReloadConfig(void);        // ép đọc lại từ đĩa
void           ZKSaveConfigKey(NSString *key, id value);
void           ZKResetConfig(void);

// Đếm số hàm đã hook, để bảng điều khiển hiển thị trạng thái sống
void           ZKSetHookCount(int n);
int            ZKGetHookCount(void);
void           ZKIncrementHookCount(void);

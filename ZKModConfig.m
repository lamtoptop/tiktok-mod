// Zaka TikTok Mod — đọc/ghi cấu hình
// File: <sandbox app>/Documents/zk_tiktokmod.plist
// Không có file = bật tất cả, region = US.
//
// Điểm quan trọng: TikTok cache nhiều thứ lúc khởi động, nên hook đọc config
// MỖI LẦN GỌI (có kiểm tra mtime, tối đa 1 lần/giây) → bật/tắt trong menu là
// có hiệu lực ngay với các hook đọc động, không phải mở lại app.

#import "ZKModConfig.h"

static NSMutableDictionary *gCfg       = nil;
static NSObject            *gSync      = nil;
static NSTimeInterval       gLoadedAt  = 0;     // mtime của file lúc nạp
static NSTimeInterval       gLastCheck = 0;     // lần kiểm tra mtime gần nhất
static int                  gHookCount = 0;

static inline NSObject *ZKSync(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gSync = [NSObject new]; });
    return gSync;
}

static NSDictionary *ZKDefaults(void) {
    return @{
        @"removeWatermark" : @YES,   // bỏ watermark khi tải video
        @"noLoginDownload" : @YES,   // tải video không cần đăng nhập
        @"blockAds"        : @YES,   // chặn quảng cáo / video tài trợ
        @"fakeRegion"      : @YES,   // giả khu vực
        @"region"          : @"US",
        @"showButton"      : @YES,   // hiện nút nổi ZK
        @"btnX"            : @(-1),  // toạ độ nút nổi (-1 = mặc định)
        @"btnY"            : @(-1),
    };
}

NSString *ZKConfigPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/zk_tiktokmod.plist"];
}

static NSTimeInterval ZKFileMTime(void) {
    NSDictionary *a = [[NSFileManager defaultManager] attributesOfItemAtPath:ZKConfigPath() error:NULL];
    if (!a) return 0;
    return [a[NSFileModificationDate] timeIntervalSinceReferenceDate];
}

void ZKReloadConfig(void) {
    NSMutableDictionary *cfg = [ZKDefaults() mutableCopy];
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:ZKConfigPath()];
    if ([saved isKindOfClass:[NSDictionary class]]) {
        // chỉ nhận key kiểu plist hợp lệ, tránh file rác làm hỏng cấu hình
        for (id k in saved) {
            if ([k isKindOfClass:[NSString class]]) cfg[k] = saved[k];
        }
    }
    @synchronized (ZKSync()) {
        gCfg      = cfg;
        gLoadedAt = ZKFileMTime();
        gLastCheck = [NSDate timeIntervalSinceReferenceDate];
    }
}

void ZKLoadConfig(void) {
    @synchronized (ZKSync()) {
        if (gCfg) return;
    }
    ZKReloadConfig();
}

NSDictionary *ZKConfigDict(void) {
    ZKLoadConfig();
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - gLastCheck >= 1.0) {          // throttle: tối đa 1 lần stat/giây
        gLastCheck = now;
        if (ZKFileMTime() != gLoadedAt) ZKReloadConfig();
    }
    @synchronized (ZKSync()) {
        return gCfg ?: @{};
    }
}

BOOL ZKOn(NSString *key) {
    if (!key) return NO;
    id v = ZKConfigDict()[key];
    if (!v) return NO;
    return [v boolValue];
}

NSString *ZKRegionCode(void) {
    if (!ZKOn(@"fakeRegion")) return nil;
    id v = ZKConfigDict()[@"region"];
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] == 2) {
        return [(NSString *)v uppercaseString];
    }
    return nil;
}

void ZKSaveConfigKey(NSString *key, id value) {
    if (!key) return;
    ZKLoadConfig();
    @synchronized (ZKSync()) {
        if (!gCfg) gCfg = [ZKDefaults() mutableCopy];
        if (value) gCfg[key] = value;
        else [gCfg removeObjectForKey:key];

        BOOL ok = [gCfg writeToFile:ZKConfigPath() atomically:YES];
        gLoadedAt = ZKFileMTime();
        NSLog(@"[ZK-TikTok] lưu %@ = %@ -> %d", key, value, ok);
    }
}

void ZKResetConfig(void) {
    @synchronized (ZKSync()) {
        gCfg = [ZKDefaults() mutableCopy];
        [gCfg writeToFile:ZKConfigPath() atomically:YES];
        gLoadedAt = ZKFileMTime();
    }
}

void ZKSetHookCount(int n)      { @synchronized (ZKSync()) { gHookCount = n; } }
int  ZKGetHookCount(void)       { @synchronized (ZKSync()) { return gHookCount; } }
void ZKIncrementHookCount(void) { @synchronized (ZKSync()) { gHookCount++; } }

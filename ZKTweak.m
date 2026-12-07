// Zaka TikTok Mod — Tweak source
//
// Tính năng (bật/tắt bằng nút nổi "ZK":
//   1) Bỏ watermark khi tải video
//   2) Tải video không cần đăng nhập
//   3) Chặn quảng cáo / video tài trợ
//   4) Giả mã vùng (US/JP/VN/...)
//
// THIẾT KẾ QUAN TRỌNG:
//   • Không dùng Logos/%hook → không cần link substrate/ellekit.
//     Dylib inject bằng TrollFools, Sideloadly hay dump vào IPA đều chạy được,
//     không phụ thuộc runtime của máy.
//   • Hook được cài MỘT LẦN, nhưng trong thân hook luôn kiểm tra lại cờ trong
//     config: tắt trong menu = gọi lại hàm gốc của TikTok. Nhờ vậy bật/tắt có
//     hiệu lực ngay, không phải khởi động lại app (trừ vài chỗ TikTok cache).
//   • Nếu lỡ hook trượt (TikTok đổi tên hàm), quét lại theo nhiều đợt vì app
//     load framework dần dần.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "ZKModConfig.h"
#import "ZKSettingsPanel.h"

#define ZKLOG(fmt, ...) NSLog((@"[ZK-TikTok] " fmt), ##__VA_ARGS__)
#define ZK_MAX_HOOKS 1500

typedef BOOL (*ZKBOOLIMP)(id, SEL);
typedef id   (*ZKOBJIMP)(id, SEL);
typedef id   (*ZKOBJ1IMP)(id, SEL, id);

#pragma mark - Sổ ghi hàm đã hook (chống hook trùng → chống đệ quy vô hạn)

static NSMutableSet *gHooked = nil;
static NSLock       *gHookedLock = nil;

static void ZKHookRegistryInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gHooked = [NSMutableSet new];
        gHookedLock = [NSLock new];
    });
}

// YES = lần đầu thấy (được phép hook)
static BOOL ZKClaim(Class cls, SEL sel, char kind) {
    ZKHookRegistryInit();
    NSString *k = [NSString stringWithFormat:@"%@|%@|%c",
                   NSStringFromClass(cls), NSStringFromSelector(sel), kind];
    [gHookedLock lock];
    BOOL fresh = ![gHooked containsObject:k];
    if (fresh) [gHooked addObject:k];
    [gHookedLock unlock];
    return fresh;
}

#pragma mark - Hook lõi

// Chuẩn bị: đưa method về đúng class này (không sửa implementation của class cha),
// trả về IMP gốc để hook gọi lại khi tính năng bị tắt.
static IMP ZKPrepare(Class cls, SEL sel) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    if (method_getNumberOfArguments(m) != 2) return NULL;

    IMP orig = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);

    // class_addMethod trả YES = class này chưa tự có method → tạo bản sao riêng.
    // Nếu trả NO = đã có sẵn, dùng luôn method của chính nó.
    if (class_addMethod(cls, sel, orig, types)) {
        m = class_getInstanceMethod(cls, sel);
        if (!m) return NULL;
    }
    return method_getImplementation(m);
}

static void ZKHookBOOL(Class cls, SEL sel, NSString *feature, BOOL forced) {
    if (!ZKClaim(cls, sel, 'B')) return;
    IMP orig = ZKPrepare(cls, sel);
    if (!orig) return;

    ZKBOOLIMP origFn = (ZKBOOLIMP)orig;
    IMP imp = imp_implementationWithBlock(^BOOL(id self_, SEL _cmd) {
        if (ZKOn(feature)) return forced;
        return origFn(self_, _cmd);
    });
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    method_setImplementation(m, imp);
    ZKIncrementHookCount();
}

static void ZKHookObjNil(Class cls, SEL sel, NSString *feature) {
    if (!ZKClaim(cls, sel, 'O')) return;
    IMP orig = ZKPrepare(cls, sel);
    if (!orig) return;

    ZKOBJIMP origFn = (ZKOBJIMP)orig;
    IMP imp = imp_implementationWithBlock(^id(id self_, SEL _cmd) {
        if (ZKOn(feature)) return (id)nil;
        return origFn(self_, _cmd);
    });
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    method_setImplementation(m, imp);
    ZKIncrementHookCount();
}

// Trả về chuỗi do block quyết định (dùng cho mã vùng); block trả nil = dùng gốc
static void ZKHookStringValue(Class cls, SEL sel, NSString *feature,
                              NSString *(^value)(void)) {
    if (!ZKClaim(cls, sel, 'S')) return;
    IMP orig = ZKPrepare(cls, sel);
    if (!orig) return;

    ZKOBJIMP origFn = (ZKOBJIMP)orig;
    IMP imp = imp_implementationWithBlock(^id(id self_, SEL _cmd) {
        if (ZKOn(feature)) {
            NSString *v = value ? value() : nil;
            if (v.length == 2) return v;
        }
        return origFn(self_, _cmd);
    });
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    method_setImplementation(m, imp);
    ZKIncrementHookCount();
}

#pragma mark - Quét class/selector theo tên (sống sót qua các bản TikTok)

static BOOL ZKIsLoginClass(NSString *clsLow) {
    static NSArray *keys = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = @[ @"account", @"passport", @"login", @"session", @"user" ];
    });
    for (NSString *k in keys) {
        if ([clsLow containsString:k]) return YES;
    }
    return NO;
}

static BOOL ZKIsDownloadSel(NSString *low) {
    return [low containsString:@"candownload"] ||
           [low containsString:@"allowdownload"] ||
           [low containsString:@"downloadenable"] ||
           [low containsString:@"isdownloadable"] ||
           [low containsString:@"downloadallowed"] ||
           [low containsString:@"acquiredownload"];
}

static BOOL ZKIsLoginSel(NSString *low) {
    return [low containsString:@"islogin"] ||
           [low containsString:@"isloggedin"] ||
           [low containsString:@"haslogin"] ||
           [low containsString:@"issignedin"] ||
           [low containsString:@"issignin"];
}

static BOOL ZKIsAdSel(NSString *low) {
    return [low isEqualToString:@"isad"] ||
           [low hasSuffix:@"isad"] ||
           [low containsString:@"isadvert"] ||
           [low containsString:@"shouldshowad"] ||
           [low containsString:@"issponsored"] ||
           [low containsString:@"isads"] ||
           [low containsString:@"shoulddisplayad"];
}

static void ZKScanOnce(void) {
    @autoreleasepool {
        int total = objc_getClassList(NULL, 0);
        if (total <= 0) return;

        Class *classes = (Class *)malloc(sizeof(Class) * (size_t)total);
        if (!classes) return;
        total = objc_getClassList(classes, total);

        for (int i = 0; i < total; i++) {
            if (ZKGetHookCount() >= ZK_MAX_HOOKS) break;
            Class cls = classes[i];
            if (!cls) continue;

            NSString *clsName = NSStringFromClass(cls);
            if (clsName.length == 0) continue;
            NSString *clsLow = [clsName lowercaseString];

            unsigned int mcount = 0;
            Method *methods = class_copyMethodList(cls, &mcount);
            if (!methods) continue;

            for (unsigned int j = 0; j < mcount; j++) {
                Method m = methods[j];
                if (method_getNumberOfArguments(m) != 2) continue;   // chỉ hàm 0 tham số

                char ret[32] = {0};
                method_getReturnType(m, ret, sizeof(ret));
                BOOL retObj  = (ret[0] == '@');
                BOOL retBool = (ret[0] == 'c' || ret[0] == 'B');

                SEL sel = method_getName(m);
                NSString *low = [NSStringFromSelector(sel) lowercaseString];

                // ---- 1) WATERMARK ----
                if ([low containsString:@"watermark"]) {
                    if (retObj) {
                        ZKHookObjNil(cls, sel, @"removeWatermark");
                        continue;
                    }
                    if (retBool) {
                        BOOL v = ([low containsString:@"disable"] ||
                                  [low containsString:@"hide"] ||
                                  [low containsString:@"remov"] ||
                                  [low containsString:@"hidden"]);
                        ZKHookBOOL(cls, sel, @"removeWatermark", v);
                        continue;
                    }
                }

                if (!retBool) continue;   // 2) và 3) chỉ đụng hàm trả BOOL

                // ---- 2) LOGIN / DOWNLOAD ----
                if (ZKIsLoginSel(low) && ZKIsLoginClass(clsLow)) {
                    ZKHookBOOL(cls, sel, @"noLoginDownload", YES);
                    continue;
                }
                if (ZKIsDownloadSel(low)) {
                    ZKHookBOOL(cls, sel, @"noLoginDownload", YES);
                    continue;
                }

                // ---- 3) ADS ----
                if (ZKIsAdSel(low)) {
                    ZKHookBOOL(cls, sel, @"blockAds", NO);
                    continue;
                }
            }
            free(methods);
        }
        free(classes);
        ZKLOG(@"quét xong — đang hook %d hàm", ZKGetHookCount());
    }
}

#pragma mark - 4) GIẢ MÃ VÙNG

// NSLocale là class cluster → hook cả NSLocale và class thật __NSCFLocale
static void ZKHookLocale(void) {
    NSArray *classNames = @[ @"NSLocale", @"__NSCFLocale" ];
    NSArray *sels = @[ @"countryCode", @"regionCode" ];

    for (NSString *cn in classNames) {
        Class cls = NSClassFromString(cn);
        if (!cls) continue;
        for (NSString *sn in sels) {
            SEL sel = NSSelectorFromString(sn);
            if (![cls instancesRespondToSelector:sel]) continue;
            ZKHookStringValue(cls, sel, @"fakeRegion", ^NSString *{
                return ZKRegionCode();
            });
        }
    }
}

// Một số chỗ TikTok đọc mã vùng từ NSUserDefaults thay vì NSLocale
static void ZKHookUserDefaults(void) {
    Class cls = [NSUserDefaults class];
    NSArray *sels = @[ @"objectForKey:", @"stringForKey:" ];
    NSArray *keys = @[ @"region", @"country", @"countrycode", @"regioncode",
                       @"locale_country", @"user_region" ];

    for (NSString *sn in sels) {
        SEL sel = NSSelectorFromString(sn);
        if (!ZKClaim(cls, sel, 'U')) continue;

        Method m = class_getInstanceMethod(cls, sel);
        if (!m || method_getNumberOfArguments(m) != 3) continue;

        IMP orig = method_getImplementation(m);
        ZKOBJ1IMP origFn = (ZKOBJ1IMP)orig;

        IMP imp = imp_implementationWithBlock(^id(id self_, SEL _cmd, id key) {
            NSString *r = ZKRegionCode();
            if (r && [key isKindOfClass:[NSString class]]) {
                NSString *k = [(NSString *)key lowercaseString];
                if ([keys containsObject:k]) return r;
            }
            return origFn(self_, _cmd, key);
        });
        method_setImplementation(m, imp);
        ZKIncrementHookCount();
    }
}

#pragma mark - Entry

__attribute__((constructor))
static void ZKEntry(void) {
    @autoreleasepool {
        ZKLoadConfig();
        ZKLOG(@"nạp xong — cấu hình: %@", ZKConfigDict());

        // Bảng điều khiển: chờ app lên hẳn rồi mới gắn UI
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter]
                addObserverForName:UIApplicationDidBecomeActiveNotification
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:^(NSNotification *note) {
                ZKInstallFloatingButton();
            }];
        });

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            ZKInstallFloatingButton();
        });

        // Quét nhiều đợt: TikTok load framework dần nên đợt đầu sẽ trượt vài class
        void (^scanAfter)(double) = ^(double sec) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(sec * NSEC_PER_SEC)),
                           dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                ZKScanOnce();
            });
        };
        scanAfter(1.0);
        scanAfter(4.0);
        scanAfter(10.0);
        scanAfter(25.0);

        // Hook vùng chạy sớm, ở main thread (NSUserDefaults/NSLocale rất nhạy)
        dispatch_async(dispatch_get_main_queue(), ^{
            ZKHookLocale();
            ZKHookUserDefaults();
        });
    }
}

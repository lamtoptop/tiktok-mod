// Zaka TikTok Mod — bảng điều khiển nổi
//
// Cách hoạt động:
//   • Một nút tròn "ZK" nổi trên màn hình TikTok, kéo được, không chặn thao tác
//     (window riêng có hitTest trong suốt: chạm ngoài nút = xuyên xuống TikTok).
//   • Bấm nút → mở bảng: bật/tắt 4 tính năng, chọn mã vùng, xem trạng thái hook.
//   • Mỗi lần gạt công tắc là ghi thẳng vào Documents/zk_tiktokmod.plist nên
//     có hiệu lực ngay. Vài chỗ TikTok cache lúc khởi động thì cần mở lại app.

#import "ZKSettingsPanel.h"
#import "ZKModConfig.h"
#import <objc/runtime.h>

#define ZK_PINK  [UIColor colorWithRed:0.95 green:0.20 blue:0.35 alpha:1.0]
#define ZK_BG    [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:1.0]
#define ZK_CARD  [UIColor colorWithRed:0.14 green:0.14 blue:0.17 alpha:1.0]
#define ZK_DIM   [UIColor colorWithWhite:0.60 alpha:1.0]

static UIWindow     *gPanelWindow = nil;
static UIButton     *gFloatButton = nil;
static NSTimer      *gRetryTimer  = nil;
static int           gRetryCount  = 0;

static void ZKSetPassThrough(BOOL pass);

#pragma mark - Window trong suốt: chỉ nhận chạm đúng ở nút nổi

@interface ZKOverlayWindow : UIWindow
@property (nonatomic, weak)   UIView *touchTarget;
@property (nonatomic, assign) BOOL    passThrough;
@end

@implementation ZKOverlayWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (!self.passThrough) {
        return [super hitTest:point withEvent:event];
    }
    UIView *t = self.touchTarget;
    if (t && t.window == self && !t.hidden && t.alpha > 0.05) {
        CGPoint p = [t convertPoint:point fromView:self];
        if ([t pointInside:p withEvent:event]) return t;
    }
    return nil;   // trả nil → sự kiện rơi xuống TikTok bên dưới
}

@end

static char kZKSwitchKey;

#pragma mark - Helpers UI

static UILabel *ZKLabel(NSString *text, CGFloat size, UIColor *color, BOOL bold) {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = text;
    l.font = bold ? [UIFont systemFontOfSize:size weight:UIFontWeightSemibold]
                  : [UIFont systemFontOfSize:size];
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    return l;
}

// Một dòng cài đặt: tiêu đề + mô tả + công tắc. Trả về chiều cao đã dùng.
static UIView *ZKMakeRow(NSString *title, NSString *sub, BOOL on,
                         CGFloat y, CGFloat width, UISwitch **outSwitch) {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(16, y, width - 32, 66)];
    card.backgroundColor = ZK_CARD;
    card.layer.cornerRadius = 14.0;

    UILabel *t = ZKLabel(title, 15.5, [UIColor whiteColor], YES);
    t.frame = CGRectMake(16, 13, card.bounds.size.width - 90, 20);
    [card addSubview:t];

    UILabel *s = ZKLabel(sub, 11.5, ZK_DIM, NO);
    s.frame = CGRectMake(16, 34, card.bounds.size.width - 90, 16);
    s.adjustsFontSizeToFitWidth = YES;
    s.minimumScaleFactor = 0.85;
    [card addSubview:s];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(card.bounds.size.width - 67, 18, 51, 31)];
    sw.onTintColor = ZK_PINK;
    sw.on = on;
    [card addSubview:sw];

    if (outSwitch) *outSwitch = sw;
    return card;
}

#pragma mark - Bảng cài đặt

@interface ZKPanelController : UIViewController <UIScrollViewDelegate>
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UISwitch *> *switches;
@property (nonatomic, strong) UITextField *regionField;
@property (nonatomic, strong) UILabel *statusLabel;
- (void)switchChanged:(UISwitch *)sw;
- (void)presetTapped:(UIButton *)b;
- (void)saveTapped;
- (void)resetTapped;
- (void)closeTapped;
@end

@implementation ZKPanelController

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) self.switches = [NSMutableDictionary dictionary];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Zaka Mod";
    self.view.backgroundColor = ZK_BG;

    self.navigationController.navigationBar.barStyle = UIBarStyleBlack;
    self.navigationController.navigationBar.tintColor = ZK_PINK;
    self.navigationController.navigationBar.titleTextAttributes =
        @{ NSForegroundColorAttributeName : [UIColor whiteColor] };

    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Đóng"
                                         style:UIBarButtonItemStyleDone
                                        target:self
                                        action:@selector(closeTapped)];

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, W, H)];
    sv.alwaysBounceVertical = YES;
    sv.delegate = self;
    [self.view addSubview:sv];
    self.scroll = sv;

    CGFloat y = 16;

    UILabel *hint = ZKLabel(@"Bật/tắt là áp dụng ngay. Vài mục TikTok cache lúc mở app — nếu chưa thấy đổi thì mở lại TikTok.",
                            12, ZK_DIM, NO);
    hint.frame = CGRectMake(20, y, W - 40, 34);
    hint.numberOfLines = 0;
    [sv addSubview:hint];
    y += 44;

    // ---- Công tắc ----
    // (dùng NSArray chứ không dùng struct: ARC không cho object nằm trong struct C)
    NSArray *keys = @[ @"removeWatermark", @"noLoginDownload", @"blockAds", @"fakeRegion" ];
    NSArray *titles = @[ @"Bỏ watermark",
                         @"Tải video không cần đăng nhập",
                         @"Chặn quảng cáo",
                         @"Giả khu vực" ];
    NSArray *subs = @[ @"Video tải về không còn logo + @username của người đăng",
                       @"Xem và tải công khai, không bị chặn vì chưa login",
                       @"Ẩn video tài trợ, quảng cáo chèn giữa feed",
                       @"Đổi mã vùng TikTok nhìn thấy (bên dưới). Cần mở lại app" ];

    NSDictionary *cfg = ZKConfigDict();
    for (NSUInteger i = 0; i < keys.count; i++) {
        NSString *key = keys[i];
        UISwitch *sw = nil;
        UIView *row = ZKMakeRow(titles[i], subs[i], [cfg[key] boolValue], y, W, &sw);
        [sv addSubview:row];
        sw.tag = 100 + (NSInteger)i;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        objc_setAssociatedObject(sw, &kZKSwitchKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        self.switches[key] = sw;
        y += 74;
    }

    // ---- Mã vùng ----
    UILabel *rl = ZKLabel(@"Mã vùng", 15.5, [UIColor whiteColor], YES);
    rl.frame = CGRectMake(20, y, W - 40, 20);
    [sv addSubview:rl];
    y += 28;

    UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(16, y, W - 32, 46)];
    tf.backgroundColor = ZK_CARD;
    tf.textColor = [UIColor whiteColor];
    tf.tintColor = ZK_PINK;
    tf.layer.cornerRadius = 12.0;
    tf.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.textAlignment = NSTextAlignmentCenter;
    tf.font = [UIFont monospacedSystemFontOfSize:17 weight:UIFontWeightBold];
    tf.returnKeyType = UIReturnKeyDone;
    tf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 46)];
    tf.leftViewMode = UITextFieldViewModeAlways;
    id cur = cfg[@"region"];
    tf.text = [cur isKindOfClass:[NSString class]] ? cur : @"US";
    [sv addSubview:tf];
    self.regionField = tf;
    y += 56;

    // nút chọn nhanh
    NSArray *presets = @[ @"US", @"JP", @"VN", @"GB", @"DE" ];
    CGFloat bx = 16, bw = (W - 32 - 4 * 8) / 5.0;
    for (NSString *code in presets) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(bx, y, bw, 36);
        b.backgroundColor = ZK_CARD;
        b.layer.cornerRadius = 10.0;
        [b setTitle:code forState:UIControlStateNormal];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightSemibold];
        b.tag = 1;
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:b];
        bx += bw + 8;
    }
    y += 50;

    // ---- Nút lưu ----
    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    save.frame = CGRectMake(16, y, W - 32, 50);
    save.backgroundColor = ZK_PINK;
    save.layer.cornerRadius = 14.0;
    [save setTitle:@"Lưu mã vùng & đóng" forState:UIControlStateNormal];
    [save setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:save];
    y += 60;

    UIButton *reset = [UIButton buttonWithType:UIButtonTypeSystem];
    reset.frame = CGRectMake(16, y, W - 32, 44);
    [reset setTitle:@"Khôi phục mặc định (bật tất cả)" forState:UIControlStateNormal];
    [reset setTitleColor:ZK_DIM forState:UIControlStateNormal];
    reset.titleLabel.font = [UIFont systemFontOfSize:13.5];
    [reset addTarget:self action:@selector(resetTapped) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:reset];
    y += 52;

    // ---- Trạng thái ----
    UILabel *st = ZKLabel([NSString stringWithFormat:@"Đang hook: %d hàm", ZKGetHookCount()],
                          12, ZK_DIM, NO);
    st.frame = CGRectMake(20, y, W - 40, 18);
    [sv addSubview:st];
    self.statusLabel = st;
    y += 24;

    UILabel *path = ZKLabel([NSString stringWithFormat:@"Cấu hình: Documents/zk_tiktokmod.plist"],
                            10.5, [UIColor colorWithWhite:0.42 alpha:1.0], NO);
    path.frame = CGRectMake(20, y, W - 40, 16);
    [sv addSubview:path];
    y += 40;

    sv.contentSize = CGSizeMake(W, y);

    // cập nhật số hook sau 1 nhịp (lúc quét còn đang chạy)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        self.statusLabel.text = [NSString stringWithFormat:@"Đang hook: %d hàm", ZKGetHookCount()];
    });
}

- (void)switchChanged:(UISwitch *)sw {
    NSString *key = objc_getAssociatedObject(sw, &kZKSwitchKey);
    if (![key isKindOfClass:[NSString class]]) return;
    ZKSaveConfigKey(key, @(sw.isOn));
}

- (void)presetTapped:(UIButton *)b {
    self.regionField.text = b.titleLabel.text;
    ZKSaveConfigKey(@"region", b.titleLabel.text);
}

- (void)saveTapped {
    [self.regionField resignFirstResponder];
    NSString *r = [[self.regionField.text stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
    if (r.length != 2) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Mã vùng phải 2 ký tự"
                                                                   message:@"Ví dụ: US, JP, VN"
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    ZKSaveConfigKey(@"region", r);
    [self closeTapped];
}

- (void)resetTapped {
    ZKResetConfig();
    for (NSString *k in self.switches) {
        self.switches[k].on = YES;
    }
    self.regionField.text = @"US";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Đã khôi phục"
                                                              message:@"Tất cả tính năng đã bật lại, mã vùng US."
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)closeTapped {
    [self.regionField resignFirstResponder];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // Trả lại xuyên chạm cho app, nếu không TikTok sẽ "đơ" toàn màn hình
    ZKSetPassThrough(YES);
}

@end

#pragma mark - Nút nổi

static UIWindowScene *ZKActiveScene(void) {
    if (@available(iOS 13.0, *)) {
        UIApplication *app = [UIApplication sharedApplication];
        for (UIScene *s in app.connectedScenes) {
            if (![s isKindOfClass:[UIWindowScene class]]) continue;
            if (s.activationState == UISceneActivationStateForegroundActive)
                return (UIWindowScene *)s;
        }
        for (UIScene *s in app.connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)s;
        }
        return nil;
    }
    return nil;
}

static void ZKSetPassThrough(BOOL pass) {
    if ([gPanelWindow isKindOfClass:[ZKOverlayWindow class]]) {
        ((ZKOverlayWindow *)gPanelWindow).passThrough = pass;
    }
}

static void ZKPresentPanel(void) {
    UIViewController *root = gPanelWindow.rootViewController;
    if (!root || root.presentedViewController) return;

    ZKSetPassThrough(NO);
    ZKPanelController *vc = [[ZKPanelController alloc] initWithNibName:nil bundle:nil];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [root presentViewController:nav animated:YES completion:nil];
}

@interface ZKFloatButton : UIButton
- (void)zkDrag:(UIPanGestureRecognizer *)g;
- (void)zkSavePosition;
- (void)zkFadeLater;
- (void)zkFadeOut;
- (void)zkTouchDown;
@end

@implementation ZKFloatButton

- (void)zkDrag:(UIPanGestureRecognizer *)g {
    UIView *sup = self.superview;
    if (!sup) return;
    CGPoint t = [g translationInView:sup];
    CGPoint c = self.center;
    c.x += t.x;
    c.y += t.y;
    CGFloat r = self.bounds.size.width / 2.0;
    c.x = MAX(r, MIN(sup.bounds.size.width - r, c.x));
    c.y = MAX(60 + r, MIN(sup.bounds.size.height - r - 40, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:sup];
    self.alpha = 1.0;

    if (g.state == UIGestureRecognizerStateEnded ||
        g.state == UIGestureRecognizerStateCancelled) {
        [self zkSavePosition];
        [self zkFadeLater];
    }
}

- (void)zkSavePosition {
    ZKSaveConfigKey(@"btnX", @(self.center.x));
    ZKSaveConfigKey(@"btnY", @(self.center.y));
}

- (void)zkFadeLater {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self performSelector:@selector(zkFadeOut) withObject:nil afterDelay:2.5];
}

- (void)zkFadeOut {
    [UIView animateWithDuration:0.35 animations:^{ self.alpha = 0.38; }];
}

- (void)zkTouchDown {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [UIView animateWithDuration:0.15 animations:^{ self.alpha = 1.0; }];
}

@end

#pragma mark - Đối tượng nhận sự kiện (giữ tham chiếu tĩnh, tránh bị ARC thả)

@interface ZKTapProxy : NSObject
+ (instancetype)shared;
- (void)tap;
@end

@implementation ZKTapProxy
+ (instancetype)shared {
    static ZKTapProxy *p = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ p = [ZKTapProxy new]; });
    return p;
}
- (void)tap { ZKPresentPanel(); }
@end

#pragma mark - Cài đặt / gỡ

static void ZKTryInstall(void);

static void ZKScheduleRetry(void) {
    if (gRetryTimer || gRetryCount >= 40) return;
    gRetryTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                  repeats:YES
                                                    block:^(NSTimer *t) {
        ZKTryInstall();
    }];
}

static void ZKTryInstall(void) {
    if (gPanelWindow) return;

    UIWindow *w = nil;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *scene = ZKActiveScene();
        if (!scene) {                       // app chưa có scene → thử lại
            gRetryCount++;
            if (gRetryCount >= 40 && gRetryTimer) {
                [gRetryTimer invalidate];
                gRetryTimer = nil;
                NSLog(@"[ZK-TikTok] không lấy được UIWindowScene, bỏ cài nút nổi");
                return;
            }
            ZKScheduleRetry();
            return;
        }
        w = [[ZKOverlayWindow alloc] initWithWindowScene:scene];
    }
    if (!w) w = [[ZKOverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];

    if (gRetryTimer) { [gRetryTimer invalidate]; gRetryTimer = nil; }

        ZKOverlayWindow *win = (ZKOverlayWindow *)w;
        win.frame = [UIScreen mainScreen].bounds;
        win.windowLevel = UIWindowLevelAlert + 20.0;
        win.backgroundColor = [UIColor clearColor];
        win.passThrough = YES;

        UIViewController *root = [[UIViewController alloc] initWithNibName:nil bundle:nil];
        root.view.backgroundColor = [UIColor clearColor];
        win.rootViewController = root;
        win.hidden = NO;
        gPanelWindow = win;

        ZKFloatButton *btn = [ZKFloatButton buttonWithType:UIButtonTypeCustom];
        btn.frame = CGRectMake(0, 0, 46, 46);
        [btn setTitle:@"ZK" forState:UIControlStateNormal];
        [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        btn.backgroundColor = ZK_PINK;
        btn.layer.cornerRadius = 23.0;
        btn.layer.shadowColor = [UIColor blackColor].CGColor;
        btn.layer.shadowOpacity = 0.45;
        btn.layer.shadowRadius = 7.0;
        btn.layer.shadowOffset = CGSizeMake(0, 3);

        // vị trí đã lưu
        CGFloat x = [ZKConfigDict()[@"btnX"] doubleValue];
        CGFloat y = [ZKConfigDict()[@"btnY"] doubleValue];
        CGSize sz = [UIScreen mainScreen].bounds.size;
        if (x <= 0 || y <= 0 || x > sz.width || y > sz.height) {
            btn.center = CGPointMake(sz.width - 40, sz.height * 0.30);
        } else {
            btn.center = CGPointMake(x, y);
        }

        [btn addTarget:btn action:@selector(zkTouchDown) forControlEvents:UIControlEventTouchDown];
        [btn addTarget:[ZKTapProxy shared] action:@selector(tap)
      forControlEvents:UIControlEventTouchUpInside];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:btn
                                                                              action:@selector(zkDrag:)];
        pan.cancelsTouchesInView = NO;   // để cú chạm vẫn tới được UIButton
        [btn addGestureRecognizer:pan];

        [root.view addSubview:btn];
        gFloatButton = btn;

        win.touchTarget = btn;

        // hiện diện → mờ dần cho đỡ chướng mắt, chạm là sáng lại
        [btn performSelector:@selector(zkFadeOut) withObject:nil afterDelay:3.0];

    NSLog(@"[ZK-TikTok] nút nổi đã cài (window %@)", NSStringFromClass([win class]));
}

void ZKInstallFloatingButton(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        ZKTryInstall();
    });
}

void ZKRemoveFloatingButton(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gRetryTimer) { [gRetryTimer invalidate]; gRetryTimer = nil; }
        [gFloatButton removeFromSuperview];
        gFloatButton = nil;
        gPanelWindow.hidden = YES;
        gPanelWindow = nil;
    });
}

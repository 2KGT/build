#import "AutoAC.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import <netinet/in.h>
// KyicUpdate.h do build_engine.py cung cấp bên ngoài (module kiểm tra cập nhật dùng chung giữa các tweak Kyic),
// không có trong gói mã nguồn này — biên dịch vẫn sạch khi thiếu, nút chỉ báo "chưa có module" (xem AutoACCheckForUpdate).
#if __has_include("KyicUpdate.h")
#import "KyicUpdate.h"
#endif

// Kiểm tra nhanh, đồng bộ: có đường ra mạng hay không (không phân biệt Wi-Fi/di động, chỉ cần "có thể kết nối").
// Không chắc chắn được (reachability tạo lỗi) thì coi như có mạng, để không chặn oan người dùng.
static BOOL AutoACHasInternet(void) {
    struct sockaddr_in zero; bzero(&zero, sizeof(zero));
    zero.sin_len = sizeof(zero); zero.sin_family = AF_INET;
    SCNetworkReachabilityRef r = SCNetworkReachabilityCreateWithAddress(kCFAllocatorDefault, (const struct sockaddr *)&zero);
    if (!r) return YES;
    SCNetworkReachabilityFlags flags = 0;
    BOOL got = SCNetworkReachabilityGetFlags(r, &flags);
    CFRelease(r);
    if (!got) return YES;
    BOOL reachable = (flags & kSCNetworkReachabilityFlagsReachable) != 0;
    BOOL needsConn = (flags & kSCNetworkReachabilityFlagsConnectionRequired) != 0;
    return reachable && !needsConn;
}


#pragma mark - Liquid Glass (iOS 26 / 27) có dự phòng cho iOS cũ

// Gọi qua runtime nên build vẫn chạy với mọi SDK; máy iOS < 26 tự dùng kính mờ thường.
static BOOL AutoACGlassAvailable(void) {
    if (gSafeLevel >= 1) return NO;
    static BOOL available = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        available = NSClassFromString(@"UIGlassEffect") != Nil;
    });
    return available;
}

// Tạo lớp nền kính bo góc. Trên iOS 26+: UIGlassEffect + cornerConfiguration (bo tối đa `radius`).
// style: clear = YES là kính "trong" (mỏng, ít viền); tint: màu pha vào chính lớp kính (effect.tintColor, nhẹ hơn lớp phủ đen); không có thì bỏ qua.
static UIVisualEffectView *AutoACMakeGlassEx(CGFloat radius, BOOL clear, UIColor *tint) {
    UIVisualEffectView *view = nil;
    if (AutoACGlassAvailable()) {
        id glass = ((id (*)(Class, SEL, NSInteger))objc_msgSend)(
            NSClassFromString(@"UIGlassEffect"), NSSelectorFromString(@"effectWithStyle:"), clear ? 1 : 0);
        if (tint != nil && [glass respondsToSelector:NSSelectorFromString(@"setTintColor:")]) {
            @try { [glass setValue:tint forKey:@"tintColor"]; } @catch (__unused NSException *e) {}
        }
        if ([glass isKindOfClass:UIVisualEffect.class]) {
            view = [[UIVisualEffectView alloc] initWithEffect:(UIVisualEffect *)glass];
            // Bo góc kiểu iOS 26 nếu có; không có thì bo bằng layer như kính mờ thường
            BOOL rounded = NO;
            Class config = NSClassFromString(@"UICornerConfiguration");
            SEL capsule = NSSelectorFromString(@"capsuleConfigurationWithMaximumRadius:");
            if (config && [config respondsToSelector:capsule]) {
                id value = ((id (*)(Class, SEL, CGFloat))objc_msgSend)(config, capsule, radius);
                @try { [view setValue:value forKey:@"cornerConfiguration"]; rounded = YES; } @catch (NSException *e) {}
            }
            if (!rounded) {
                view.layer.cornerRadius = radius;
                view.layer.cornerCurve = kCACornerCurveContinuous;
                view.clipsToBounds = YES;
            }
        }
    }
    if (!view) {
        view = [[UIVisualEffectView alloc]
            initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
        view.layer.cornerRadius = radius;
        view.layer.cornerCurve = kCACornerCurveContinuous;
        view.clipsToBounds = YES;
    }
    view.translatesAutoresizingMaskIntoConstraints = NO;
    return view;
}

UIVisualEffectView *AutoACMakeGlass(CGFloat radius) { return AutoACMakeGlassEx(radius, NO, nil); }
// Kính tự có bóng và viền sáng, nên bỏ bóng phụ để không lộ xuyên qua lớp kính trong suốt
 void AutoACStyleShadow(UIView *container, float opacity, CGFloat radius, CGSize offset) {
    container.layer.shadowColor = UIColor.blackColor.CGColor;
    container.layer.shadowOpacity = AutoACGlassAvailable() ? 0 : opacity;
    container.layer.shadowRadius = radius;
    container.layer.shadowOffset = offset;
}

// Nền kính dùng Auto Layout cho MỌI khung chữ nhật tự co giãn (hub, thông báo, viên thuốc thông báo của YouTube): 4 ràng buộc bám cạnh `host`
// nên kính theo khung của host cả lúc đang animate / xoay mà không cần chờ layoutSubviews. Mỗi host đúng MỘT kính (gắn bằng associated object),
// gọi lại nhiều lần chỉ kéo kính về dưới cùng và bật lại. Cấu hình hình dạng đặt một lần trong AutoACMakeGlassEx.
static const void *kAttachedGlassKey = &kAttachedGlassKey;
UIVisualEffectView *AutoACAttachGlassBackground(UIView *host, CGFloat radius, BOOL dark, UIColor *tint) {
    if (host == nil) return nil;
    UIVisualEffectView *glass = objc_getAssociatedObject(host, kAttachedGlassKey);
    if (glass == nil) {
        glass = AutoACMakeGlassEx(radius, NO, tint);
        glass.userInteractionEnabled = NO;
        AutoACLogDetail(@"kính", @"tạo kính Auto Layout cho %@ (bo %.0f)", NSStringFromClass(host.class), radius);
        objc_setAssociatedObject(host, kAttachedGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glass.superview != host) {
        [glass removeFromSuperview];
        [host insertSubview:glass atIndex:0];
        [NSLayoutConstraint activateConstraints:@[
            [glass.topAnchor constraintEqualToAnchor:host.topAnchor],
            [glass.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
            [glass.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
            [glass.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
        ]];
    } else if (host.subviews.firstObject != glass) {
        [host sendSubviewToBack:glass];
    }
    glass.hidden = NO;
    if (dark) glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    return glass;
}

#pragma mark - Hub kết quả (viên thuốc 1 dòng)

__weak UIView *gHub = nil;
// Màu nhấn cho chữ "Mặc định" của tốc độ (thông báo và bánh xe) và icon đi kèm: xanh đậm ở nền sáng, xanh trời sáng ở nền tối,
// để không chìm vào phản chiếu của kính lỏng như xanh hệ thống
 UIColor *AutoACSpeedAccent(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.49 green:0.76 blue:1.0 alpha:1]
            : [UIColor colorWithRed:0.04 green:0.31 blue:0.84 alpha:1];
    }];
}

// Đích chạm cho hub tải xuống: chạm vào thông báo «Đang tải…» mở thẳng trang (i) quản lý tải
@interface AutoACTapTarget : NSObject
@property (nonatomic, copy) void (^block)(void);
- (void)tap:(UITapGestureRecognizer *)g;
@end
@implementation AutoACTapTarget
- (void)tap:(UITapGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateEnded && self.block) self.block(); }
@end
static BOOL gMenuOpenInfo = NO;
void AutoACShowDownloadManager(void);

void AutoACShowHub(NSString *symbol, UIColor *tint, NSString *text,
                          NSString *suffix, NSTimeInterval duration) {
    if (![NSThread isMainThread]) {   // gọi từ luồng khác: chuyển về luồng chính (UIKit + Auto Layout chỉ an toàn ở đó)
        dispatch_async(dispatch_get_main_queue(), ^{ AutoACShowHub(symbol, tint, text, suffix, duration); });
        return;
    }
    UIWindow *window = AutoACKeyWindow();
    if (!window) return;
    AutoACLog(@"thông báo", @"hub: «%@»%@", text, suffix.length ? [@" · " stringByAppendingString:suffix] : @"");

    [gHub removeFromSuperview];

    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.userInteractionEnabled = NO;
    {   // hub của việc tải xuống: chạm để xem trạng thái / hàng đợi trong (i)
        BOOL downloadHub = gDownloading && ([symbol isEqualToString:@"arrow.down.circle.fill"] || [symbol isEqualToString:@"magnifyingglass"] ||
                                            [symbol isEqualToString:@"film.stack"] || [symbol isEqualToString:@"text.badge.plus"]);
        if (downloadHub) {
            container.userInteractionEnabled = YES;
            AutoACTapTarget *target = [AutoACTapTarget new];
            target.block = ^{ AutoACShowDownloadManager(); };
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:target action:@selector(tap:)];
            [container addGestureRecognizer:tap];
            objc_setAssociatedObject(container, "acTapTarget", target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    AutoACStyleShadow(container, 0.14, 8, CGSizeMake(0, 3));

    UIVisualEffectView *blur = AutoACAttachGlassBackground(container, 16, YES, nil);   // không tint: tint đen làm hiện một khối tối bo góc nằm TRONG viên kính (thấy như hai lớp)
    //   // nền kính tối + chữ trắng: không bị loá khi kính phản chiếu nền sáng   // thông báo ngả nhẹ màu theo loại (xanh lá, cam…)

    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.tintColor = tint;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    NSMutableAttributedString *attributed = [[NSMutableAttributedString alloc]
        initWithString:text
            attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold],
                         NSForegroundColorAttributeName: UIColor.whiteColor}];
    if (suffix.length > 0) {
        [attributed appendAttributedString:[[NSAttributedString alloc]
            initWithString:@"  ·  "
                attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular],
                             NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.82]}]];
        // "Mặc định" (về tốc độ gốc): màu xanh, đậm và cùng cỡ với chữ chính ("Tốc độ"); phần phụ khác giữ kiểu nhỏ, mờ
        BOOL emphasized = [suffix isEqualToString:AutoACT(@"Mặc định")];
        NSShadow *glow = [NSShadow new];   // bóng mờ rất nhẹ giữ chữ rõ trên nền video sáng
        glow.shadowColor = [UIColor colorWithWhite:0 alpha:0.30];
        glow.shadowOffset = CGSizeZero;
        glow.shadowBlurRadius = 2.5;
        if (emphasized) icon.tintColor = AutoACSpeedAccent();   // icon cùng màu với chữ
        [attributed appendAttributedString:[[NSAttributedString alloc]
            initWithString:suffix
                attributes:emphasized
                    ? @{NSFontAttributeName: [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold],
                        NSForegroundColorAttributeName: AutoACSpeedAccent(),
                        NSShadowAttributeName: glow}
                    : @{NSFontAttributeName: [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular],
                        NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.82]}]];
    }
    UILabel *label = [[UILabel alloc] init];
    label.attributedText = attributed;
    label.numberOfLines = 1;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 6;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [blur.contentView addSubview:row];

    [window addSubview:container];
    gHub = container;

    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:blur.contentView.topAnchor constant:9],
        [row.bottomAnchor constraintEqualToAnchor:blur.contentView.bottomAnchor constant:-9],
        [row.leadingAnchor constraintEqualToAnchor:blur.contentView.leadingAnchor constant:11],
        [row.trailingAnchor constraintEqualToAnchor:blur.contentView.trailingAnchor constant:-13],

        [container.topAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.topAnchor constant:4],
        [container.centerXAnchor constraintEqualToAnchor:window.centerXAnchor],
        [container.leadingAnchor constraintGreaterThanOrEqualToAnchor:window.leadingAnchor constant:16],
        [container.trailingAnchor constraintLessThanOrEqualToAnchor:window.trailingAnchor constant:-16],
    ]];
    [window layoutIfNeeded];

    container.alpha = 0;
    container.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.9, 0.9),
                                                  CGAffineTransformMakeTranslation(0, -10));
    [UIView animateWithDuration:0.35
                          delay:0
         usingSpringWithDamping:0.85
          initialSpringVelocity:0.6
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        container.alpha = 1;
        container.transform = CGAffineTransformIdentity;
    } completion:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.22
                         animations:^{
            container.alpha = 0;
            container.transform = CGAffineTransformMakeTranslation(0, -8);
        } completion:^(BOOL finished) {
            [container removeFromSuperview];
        }];
    });
}
// Hub báo kết quả dọn cache kèm dung lượng đã giải phóng
 void AutoACShowCacheHub(unsigned long long bytes) {
    NSString *tag = AutoACVersionTag();
    if (bytes > 0) {
        NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
        formatter.countStyle = NSByteCountFormatterCountStyleFile;
        formatter.allowsNonnumericFormatting = NO;
        NSString *text = [NSString stringWithFormat:AutoACT(@"Đã dọn %@"),
                          [formatter stringFromByteCount:(long long)bytes]];
        AutoACShowHub(@"sparkles", UIColor.systemYellowColor, text, tag, 2.2);
    } else {
        AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor,
                      AutoACT(@"Cache đã sạch"), tag, 2.2);
    }
}

BOOL gCleaning = NO;

// Dọn ở luồng nền, xong hiện hub trên luồng chính
// Trả NO nếu đang có lượt dọn khác (khi đó `done` không được gọi). `done` chạy trên luồng chính sau khi hiện thông báo
static BOOL AutoACRunCleanupThen(BOOL manual, void (^done)(unsigned long long freed)) {
    if (gCleaning) return NO;
    gCleaning = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        unsigned long long freed = AutoACClearCache(manual);
        dispatch_async(dispatch_get_main_queue(), ^{
            gCleaning = NO;
            AutoACShowCacheHub(freed);
            if (done) done(freed);
        });
    });
    return YES;
}
static void AutoACRunCleanup(BOOL manual) { AutoACRunCleanupThen(manual, nil); }

#pragma mark - Menu mini (kiểu popover chọn mô hình)

__weak UIView *gMenu = nil;

// ── Hiệu ứng nổi lên dùng chung (giống nút tốc độ): thẻ bung ra từ điểm chạm/biểu tượng vừa bấm ──
static CGPoint gPopAnchor;
static CFTimeInterval gPopAnchorStamp = 0;
static void AutoACSetPopAnchor(CGPoint windowPoint) { gPopAnchor = windowPoint; gPopAnchorStamp = CACurrentMediaTime(); }
void AutoACSetPopAnchorFromView(UIView *v) {
    UIWindow *w = v.window;
    if (!v || !w) return;
    AutoACSetPopAnchor([v convertPoint:CGPointMake(CGRectGetMidX(v.bounds), CGRectGetMidY(v.bounds)) toView:w]);
}
// Hướng chuyển cảnh giữa menu và bảng con: +1 đi tới (trượt sang trái, bảng mới trượt vào từ phải), -1 quay lại
int gNavDir = 0;
CFTimeInterval gNavStamp = 0, gDismissStamp = 0;
// Vị trí cuộn của menu chính lúc mở bảng con (Tuỳ chỉnh tab, Overlay, Sponsor block…): bấm quay lại thì menu đứng đúng chỗ cũ, không về đầu
static __weak UIScrollView *gMenuScrollView = nil;
static CGFloat gMenuSavedScrollY = 0;
BOOL gMenuRestoreScroll = NO;
static BOOL AutoACNavActive(void) { return NO; }   // một kiểu chuyển duy nhất: nổi lên, bật nhẹ (không còn trượt ngang)
// Lò xo êm kiểu iOS (như ứng dụng Cài đặt): không nảy, giảm tốc mượt, cho phép ngắt giữa chừng
 void AutoACSmooth(NSTimeInterval duration, CGFloat damping, void (^anim)(void), void (^done)(BOOL)) {
    [UIView animateWithDuration:duration delay:0 usingSpringWithDamping:damping initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:anim completion:done];
}

// Hiệu ứng chung của toàn hệ thống: nổi lên và bật nhẹ
static void AutoACBounce(void (^anim)(void), void (^done)(BOOL)) {
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0.55
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:anim completion:done];
}

void AutoACPopIn(UIView *card, UIView *backdrop) {
    CGPoint c = card.center;
    CGFloat w = CGRectGetWidth(backdrop.bounds);
    if (AutoACNavActive()) {   // đi tới / quay lại: trượt ngang như đẩy trang trong Cài đặt
        CGFloat dx = gNavDir > 0 ? w * 0.18 : -w * 0.12;
        backdrop.alpha = 0;
        card.alpha = 0;
        card.transform = CGAffineTransformMakeTranslation(dx, 0);
        AutoACSmooth(0.42, 1.0, ^{ backdrop.alpha = 1; card.alpha = 1; card.transform = CGAffineTransformIdentity; }, nil);
        return;
    }
    BOOL anchored = gPopAnchorStamp > 0 && CACurrentMediaTime() - gPopAnchorStamp < 2.0;
    CGPoint a = anchored ? gPopAnchor : CGPointMake(c.x, c.y + CGRectGetHeight(card.bounds) * 0.12);
    CGFloat scale = anchored ? 0.2 : 0.9;
    gPopAnchorStamp = 0;
    backdrop.alpha = 0;
    card.alpha = 0;
    card.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(scale, scale), CGAffineTransformMakeTranslation(a.x - c.x, a.y - c.y));
    AutoACBounce(^{ backdrop.alpha = 1; card.alpha = 1; card.transform = CGAffineTransformIdentity; }, nil);
}

void AutoACDismissMenu(void) {
    UIView *backdrop = gMenu;
    if (!backdrop) return;
    UIScrollView *menuScroll = gMenuScrollView;
    if (menuScroll != nil && menuScroll.window != nil && [menuScroll isDescendantOfView:backdrop]) {
        gMenuSavedScrollY = menuScroll.contentOffset.y;   // nhớ chỗ đang cuộn: nếu đây là bước vào bảng con thì quay lại sẽ khôi phục
    }
    gMenu = nil;
    gDismissStamp = CACurrentMediaTime();
    backdrop.userInteractionEnabled = NO;
    // Chạy ở vòng lặp kế để biết có bảng con nào mở ngay sau đó không (khi đó menu trượt sang trái nhường chỗ)
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL forward = AutoACNavActive() && gNavDir > 0;
        CGFloat w = CGRectGetWidth(backdrop.bounds);
        AutoACSmooth(forward ? 0.3 : 0.28, 1.0, ^{
            backdrop.alpha = 0;
            for (UIView *v in backdrop.subviews)
                v.transform = forward ? CGAffineTransformMakeTranslation(-w * 0.12, 0) : CGAffineTransformMakeScale(0.94, 0.94);
        }, ^(BOOL finished) { [backdrop removeFromSuperview]; });
    });
}
// Nền xám nhạt khi đang chạm vào hàng
 void AutoACAddHighlight(UIButton *button) {
    __weak UIButton *weakButton = button;
    UIColor *highlight = [UIColor.labelColor colorWithAlphaComponent:0.08];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        weakButton.backgroundColor = highlight;
        AutoACSmooth(0.22, 0.9, ^{ weakButton.transform = CGAffineTransformMakeScale(0.985, 0.985); }, nil);   // nhún nhẹ khi chạm, như hàng danh sách của iOS
    }] forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        weakButton.backgroundColor = UIColor.clearColor;
        AutoACSmooth(0.4, 0.62, ^{ weakButton.transform = CGAffineTransformIdentity; }, nil);   // bật về bằng lò xo
    }] forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                        UIControlEventTouchCancel | UIControlEventTouchDragExit];
}
// ── Ẩn tab Shorts: chỉ còn một cơ chế duy nhất là Tuỳ chỉnh tab (khoá ACG.Preference.Tabs.Hidden.Shorts) ──
// Công tắc cũ (kHideShortsTab) từng tự ẩn view và chia lại khung tab, chồng lên bố cục của Tuỳ chỉnh tab nên gây lệch/xung đột.
// Nay chỉ chuyển giá trị cũ (kể cả từ tệp sao lưu cũ) sang khoá mới rồi bỏ khoá cũ.
 void AutoACApplyShortsPreference(UIView *bar) {
    (void)bar;
    if (![kPrefs boolForKey:kHideShortsKey]) return;
    [kPrefs setBool:YES forKey:@"ACG.Preference.Tabs.Hidden.Shorts"];
    [kPrefs removeObjectForKey:kHideShortsKey];
}

void AutoACFindViews(UIView *root, NSString *className, NSMutableArray<UIView *> *out) {
    if ([NSStringFromClass(root.class) isEqualToString:className]) {
        [out addObject:root];
        return;
    }
    for (UIView *sub in root.subviews) AutoACFindViews(sub, className, out);
}
// Bề rộng khung tính theo cửa sổ thật lúc mở (tối đa kMenuMaxWidth, cách mép 16pt) và tự co dãn lại khi xoay màn hình
 void AutoACPinCardWidth(UIView *card, UIWindow *window) {
    NSLayoutConstraint *wc = [card.widthAnchor constraintEqualToConstant:MAX(240, MIN(kMenuMaxWidth, CGRectGetWidth(window.bounds) - 32))];
    wc.active = YES;
    __weak UIWindow *weakWindow = window;
    __weak NSLayoutConstraint *weakWc = wc;
    __block id token = nil;
    token = [[NSNotificationCenter defaultCenter] addObserverForName:UIDeviceOrientationDidChangeNotification object:nil
                                                              queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        UIWindow *w = weakWindow; NSLayoutConstraint *c = weakWc;
        if (!w || !c || !card.superview) { [[NSNotificationCenter defaultCenter] removeObserver:token]; return; }
        c.constant = MAX(240, MIN(kMenuMaxWidth, CGRectGetWidth(w.bounds) - 32));
    }];
}


// Dung lượng cache (Library/Caches + tmp) và phần sẽ giải phóng khi bấm "Xoá thủ công", đo trong MỘT lượt quét (trước đây 4 lượt).
// Kết quả được nhớ 20 giây để mở menu liên tục không quét lại.
static void AutoACCacheMeasure(unsigned long long *outTotal, unsigned long long *outRemovable) {
    static NSLock *lock; static dispatch_once_t once;
    static unsigned long long cachedTotal, cachedRemovable;
    dispatch_once(&once, ^{ lock = [NSLock new]; });
    [lock lock];
    if (gCacheMeasuredAt == 0 || CACurrentMediaTime() - gCacheMeasuredAt > 20) {
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        unsigned long long total = 0, removable = 0;
        for (NSString *d in @[caches ?: @"", NSTemporaryDirectory() ?: @""]) {
            NSMutableArray<NSURL *> *files = [NSMutableArray array];
            NSMutableArray<NSNumber *> *sizes = [NSMutableArray array];
            total += AutoACScanDir(d, kManualCleanAge, files, sizes);
            for (NSNumber *n in sizes) removable += n.unsignedLongLongValue;
        }
        cachedTotal = total; cachedRemovable = removable; gCacheMeasuredAt = CACurrentMediaTime();
    }
    if (outTotal) *outTotal = cachedTotal;
    if (outRemovable) *outRemovable = cachedRemovable;
    [lock unlock];
}
// Báo cáo nơi dung lượng đang nằm (chỉ đọc, không xoá gì): để biết 1,5 GB còn lại thật sự ở đâu
NSString *gStorageReport = nil;
NSArray<NSArray *> *gStorageBreakdown = nil;   // mỗi dòng: @[đường dẫn hiển thị, byte]
unsigned long long gStorageRemovable = 0, gStorageCacheTotal = 0;

// Liệt kê mục lớn; mục nào từ 100 MB trở lên thì liệt kê thêm một cấp con để thấy đúng thư mục gây nặng
static void AutoACCollectStorage(NSString *root, NSString *label, int depth, NSMutableArray<NSArray *> *rows) {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *name in [fm contentsOfDirectoryAtPath:root error:nil]) {
        NSString *full = [root stringByAppendingPathComponent:name];
        unsigned long long size = AutoACDirectorySize(full);
        if (size < 20ULL * 1024 * 1024) continue;
        NSString *shown = [label stringByAppendingPathComponent:name];
        [rows addObject:@[shown, @(size)]];
        if (depth < 2 && size >= 100ULL * 1024 * 1024) AutoACCollectStorage(full, shown, depth + 1, rows);
    }
}

static NSString *AutoACBuildStorageReport(void) {
    NSString *home = NSHomeDirectory();
    NSMutableArray<NSArray *> *rows = [NSMutableArray array];
    for (NSString *base in @[@"Documents", @"Library/Caches", @"Library/Application Support", @"Library/WebKit", @"Library/Saved Application State", @"tmp"]) {
        AutoACCollectStorage([home stringByAppendingPathComponent:base], base, 1, rows);
    }
    [rows sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[1] compare:a[1]]; }];
    NSMutableString *out = [NSMutableString stringWithFormat:@"%@  %@\n", AutoACFormatBytes(AutoACDirectorySize(home)), @"(tổng / total)"];
    NSUInteger n = 0;
    for (NSArray *r in rows) {
        if (n++ >= 14) break;
        [out appendFormat:@"%@  %@\n", AutoACFormatBytes([r[1] unsignedLongLongValue]), r[0]];
    }
    return out;
}

// Phân bổ theo thư mục gốc: bản cài ứng dụng, dữ liệu, cache, tệp tạm… (chỉ đọc)
static NSArray<NSArray *> *AutoACBuildStorageBreakdown(void) {
    NSString *home = NSHomeDirectory();
    NSMutableArray<NSArray *> *rows = [NSMutableArray array];
    unsigned long long known = 0;
    for (NSString *base in @[@"Documents", @"Library/Caches", @"Library/Application Support", @"Library/WebKit", @"Library/Saved Application State", @"tmp"]) {
        unsigned long long sz = AutoACDirectorySize([home stringByAppendingPathComponent:base]);
        known += sz;
        [rows addObject:@[base, @(sz)]];
    }
    unsigned long long total = AutoACDirectorySize(home);
    if (total > known) [rows addObject:@[@"other", @(total - known)]];
    [rows sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[1] compare:a[1]]; }];
    NSString *bundle = NSBundle.mainBundle.bundlePath;
    if (bundle.length) [rows insertObject:@[@"bundle", @(AutoACDirectorySize(bundle))] atIndex:0];   // bản cài ứng dụng: nằm ngoài thư mục dữ liệu
    return rows;
}
// Tính báo cáo ở luồng nền rồi gọi `done` trên luồng chính
 void AutoACRefreshStorageReportForce(BOOL force, void (^done)(void)) {
    static CFTimeInterval lastAt = 0;
    if (!force && gStorageReport && CACurrentMediaTime() - lastAt < 60) { if (done) done(); return; }
    lastAt = CACurrentMediaTime();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *r = AutoACBuildStorageReport();
        NSArray<NSArray *> *bd = AutoACBuildStorageBreakdown();
        unsigned long long total = 0, removable = 0;
        AutoACCacheMeasure(&total, &removable);
        dispatch_async(dispatch_get_main_queue(), ^{ gStorageReport = r; gStorageBreakdown = bd; gStorageCacheTotal = total; gStorageRemovable = removable; if (done) done(); });
    });
}

static void AutoACRefreshStorageReport(void (^done)(void)) { AutoACRefreshStorageReportForce(NO, done); }

NSString *AutoACFormatBytes(unsigned long long bytes) {
    NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
    formatter.countStyle = NSByteCountFormatterCountStyleFile;
    formatter.allowsNonnumericFormatting = NO;
    return [formatter stringFromByteCount:(long long)bytes];
}

// Viên thuốc nhỏ: chữ màu + nền cùng màu nhạt
static UIView *AutoACPill(NSString *text, UIColor *color, CGFloat fontSize, CGFloat hPad, CGFloat vPad) {
    UIView *pill = [[UIView alloc] init];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.backgroundColor = [color colorWithAlphaComponent:0.16];
    pill.layer.cornerRadius = fontSize / 2 + vPad + 2;
    pill.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = text;
    label.font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightSemibold];
    label.textColor = color;
    [pill addSubview:label];

    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:pill.topAnchor constant:vPad],
        [label.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor constant:-vPad],
        [label.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:hPad],
        [label.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-hPad],
    ]];
    return pill;
}

// Ô biểu tượng bo góc đặc màu (giống Cài đặt của iOS)
static UIView *AutoACIconTile(NSString *symbol, UIColor *color) {
    UIView *tile = [[UIView alloc] init];
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    tile.backgroundColor = color;
    tile.layer.cornerRadius = 8;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    tile.userInteractionEnabled = NO;

    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = UIColor.whiteColor;
    icon.contentMode = UIViewContentModeCenter;
    [tile addSubview:icon];

    [NSLayoutConstraint activateConstraints:@[
        [tile.widthAnchor constraintEqualToConstant:30],
        [tile.heightAnchor constraintEqualToConstant:30],
        [icon.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
    ]];
    return tile;
}

static UIView *AutoACSeparator(void) {
    UIView *wrap = [[UIView alloc] init];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *line = [[UIView alloc] init];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.backgroundColor = [UIColor.separatorColor colorWithAlphaComponent:0.6];
    [wrap addSubview:line];
    [NSLayoutConstraint activateConstraints:@[
        [wrap.heightAnchor constraintEqualToConstant:0.5],
        [line.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [line.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        [line.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:52],
        [line.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-10],
    ]];
    return wrap;
}

#pragma mark - Dữ liệu chức năng cho menu
@implementation AutoACItem
@end

static AutoACItem *ACSwitch(NSString *category, NSString *title, NSString *sub, NSString *symbol,
                            UIColor *color, NSString *key, NSString *desc, void (^onChange)(void)) {
    AutoACItem *i = [AutoACItem new];
    i.category = category; i.title = title; i.sub = sub; i.symbol = symbol;
    i.color = color; i.key = key; i.desc = desc; i.onChange = onChange;
    return i;
}

static AutoACItem *ACAction(NSString *title, NSString *sub, NSString *symbol, UIColor *color,
                            NSString *desc, void (^action)(void)) {
    AutoACItem *i = [AutoACItem new];
    i.category = kCatQuick; i.title = title; i.sub = sub; i.symbol = symbol;
    i.color = color; i.desc = desc; i.action = action;
    return i;
}

// Chuỗi đã dịch → chuỗi tiếng Việt gốc: mọi ngôn ngữ (Anh, và ngôn ngữ khác sau này) đều xếp chức năng theo THỨ TỰ TIẾNG VIỆT, không xếp a-z theo bản dịch
static NSString *AutoACViOriginal(NSString *s) {
    if (s.length == 0 || AutoACUseVietnamese()) return s;
    static NSDictionary<NSString *, NSString *> *reverse;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *r = [NSMutableDictionary dictionary];
        [AutoACEnglishTable() enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) { r[v] = k; }];
        [AutoACBundleStrings() enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) { r[v] = k; }];
        reverse = r;
    });
    return reverse[s] ?: s;
}
// Xếp A-Z theo tiếng Việt: Đ đứng ngay sau D; so từng chữ cái không dấu trước, dấu thanh chỉ phân định khi trùng
 NSComparisonResult AutoACCompareVI(NSString *a, NSString *b) {
    a = AutoACViOriginal(a); b = AutoACViOriginal(b);
    NSString *(^base)(NSString *) = ^NSString *(NSString *t) {
        NSString *l = [t lowercaseString];
        l = [l stringByReplacingOccurrencesOfString:@"đ" withString:@"d{"];   // '{' lớn hơn mọi chữ cái: Đ sau D
        return [l stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil];
    };
    NSComparisonResult r = [base(a) compare:base(b)];
    if (r != NSOrderedSame) return r;
    return [a compare:b options:NSCaseInsensitiveSearch range:NSMakeRange(0, a.length) locale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
}

static NSArray<AutoACItem *> *AutoACSortedItems(NSArray<AutoACItem *> *items) {
    return [items sortedArrayUsingComparator:^NSComparisonResult(AutoACItem *a, AutoACItem *b) {
        return AutoACCompareVI(a.sortKey ?: a.title, b.sortKey ?: b.title);
    }];
}

NSArray<NSString *> *AutoACAllPrefKeys(void) {
    NSMutableArray<NSString *> *collapsed = [NSMutableArray array];
    for (NSString *k in kPrefs.dictionaryRepresentation.allKeys) if ([k hasPrefix:@"kCollapsed."]) [collapsed addObject:k];
    return [collapsed arrayByAddingObjectsFromArray:@[kAutoClearCacheKey, kHideShortsKey, kYTXAdsKey, kYTXBackgroundKey, kLoopKey, kAutoplayOffKey, kAskQualityKey, kShareAfterKey,
             kAskDestKey, kHidePromosKey, kHidePaidPromoKey, kGlassTopKey, kGlassSheetKey, kGlassPlayerKey, kNoLaunchAnimKey, kOpenPausedKey, kStartRateKey, kDoubleTapKey,
             kShortsLikeKey, kShortsCommentKey, kShortsShareKey, kShortsSaveKey, kShortsRemixKey, kShortsSoundKey,
             kShortsPauseCardKey, kHideCommunityKey, kHideMixesKey, kHideGamesKey, kHideShopTagKey, kHideShortsShelfKey, kHideAIKey, kHideLiveKey, kHDRDimKey, kNotchSafeKey, kSponsorKey, kSponsorCatsKey, kSponsorAlertKey, kSponsorPOIKey,
             kPlayerButtonKey, kCommentToolsKey, kPostImageKey, kPlayerFloatKey, kShortsLoopKey, kShortsModeKey, kPlayFixKey, kNoAutoplayKey, kPlayerSpeedBtnKey, kPlayerPiPKey, kPlayerSleepBtnKey, kPlayerExternalKey, kPlayerQualityKey, kPlayerLoopKey, kPlayerPrevKey, kPlayerPlayPauseKey, kPlayerNextKey, kPlayerScreenLockKey, kPlayerMuteKey, kPlayerShareBtnKey, kPlayerCopyLinkBtnKey, kPlayerSubsBtnKey, kPlayerSponsorBtnKey, kPlayerPOIBtnKey, kLockBtnPosKey, kOverlayMergeKey, kOverlayTopKey, kOverlayPosKey, kOverlayBottomKey, kOverlaySlotKey, kOverlayLeftKey, kOverlayRightKey,
             kNoAgeVerifyKey, kNoPlayLimitKey, kSubsDeviceLangKey, kNoShortsPiPKey, kLocalQueueKey, kLocalQueueListKey, kPremiumLogoKey, kShowClockKey]];
}

void AutoACRestartHint(void) {
    AutoACShowHub(@"arrow.clockwise", UIColor.systemOrangeColor, AutoACT(@"Mở lại app để áp dụng"), @"", 2.2);
}

// Nút "Kiểm tra cập nhật" ở trang Thông tin — gọi module cập nhật dùng chung giữa các tweak Kyic (KyicUpdate.h,
// do build_engine.py cung cấp bên ngoài, không có trong gói mã nguồn này). Thiếu module thì báo rõ, không im lặng.
void AutoACCheckForUpdate(void) {
    if (!AutoACHasInternet()) {
        AutoACShowHub(@"wifi.slash", UIColor.systemOrangeColor, AutoACT(@"Không có kết nối mạng"), AutoACT(@"Kiểm tra Wi-Fi hoặc 4G/5G rồi thử lại"), 2.4);
        return;
    }
#if __has_include("KyicUpdate.h")
    KyicCheckUpdate();
#else
    AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Chưa có module kiểm tra cập nhật"), @"", 2.2);
#endif
}

NSArray<AutoACItem *> *AutoACBuildItems(void) {
    NSMutableArray<AutoACItem *> *items = [NSMutableArray array];
    void (^restart)(void) = ^{ AutoACRestartHint(); };

    // ── Tác vụ nhanh ──
    [items addObject:ACAction(AutoACT(@"Xoá thủ công"), AutoACT(@"Nhấn đúp để xoá nhanh"), @"trash.fill", UIColor.systemBlueColor,
        AutoACT(@"Chạm một lần: xem dung lượng chi tiết (ứng dụng, cache, dữ liệu) và nút dọn dẹp. Chạm đúp: xoá cache ngay. Chỉ xoá các tệp cache không còn dùng của YouTube, giữ nguyên dữ liệu đăng nhập, video đã tải và cài đặt. Xoá tự động chỉ xoá tệp cũ hơn 30 phút."),
        ^{   // chạm đúp trong 0,4 s: dọn ngay; chạm một lần: đợi hết quãng đó rồi mở bảng chi tiết
            static CFTimeInterval lastTap = 0;
            static NSInteger token = 0;
            CFTimeInterval now = CACurrentMediaTime();
            if (lastTap > 0 && now - lastTap < 0.4) {
                lastTap = 0; token++;
                AutoACDismissMenu();
                AutoACRunCleanup(YES);
                return;
            }
            lastTap = now;
            NSInteger mine = ++token;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (mine != token) return;
                lastTap = 0;
                AutoACDismissMenu();
                AutoACPresentStoragePanel();
            });
        })];
    [items addObject:ACAction(AutoACT(@"Đặt lại"), AutoACT(@"Khôi phục mặc định"), @"arrow.counterclockwise", UIColor.systemRedColor,
        AutoACT(@"Đưa toàn bộ tuỳ chọn của AutoAC về giá trị mặc định. Cần mở lại app để áp dụng."),
        ^{   // hai chạm: chạm đầu để xác nhận, chạm thứ hai (trong 4 giây) mới đặt lại
            static CFTimeInterval armedAt = 0;
            CFTimeInterval now = CACurrentMediaTime();
            if (armedAt > 0 && now - armedAt < 4.0) {
                armedAt = 0;
                for (NSString *k in AutoACAllPrefKeys()) [kPrefs removeObjectForKey:k];
                for (NSString *k in kPrefs.dictionaryRepresentation.allKeys) if ([k hasPrefix:@"ACG.Preference."]) [kPrefs removeObjectForKey:k];
                AutoACDismissMenu();
                AutoACRestartHint();
                return;
            }
            armedAt = now;
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
            AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor, AutoACT(@"Chạm lần nữa để đặt lại"), AutoACT(@"Trong 4 giây"), 3.0);
        })];
    [items addObject:ACAction(AutoACT(@"Sao lưu"), AutoACT(@"Xuất ra tệp"), @"square.and.arrow.up.fill", UIColor.systemBlueColor,
        AutoACT(@"Xuất toàn bộ cài đặt của AutoAC (kể cả thanh tab) ra một tệp .plist để lưu vào Tệp hoặc gửi đi. Dùng Khôi phục để nhập lại."),
        ^{ AutoACDismissMenu(); AutoACExportSettings(); })];
    [items addObject:ACAction(AutoACT(@"Khôi phục"), AutoACT(@"Nhập từ tệp"), @"square.and.arrow.down.fill", UIColor.systemGreenColor,
        AutoACT(@"Chọn tệp .plist đã sao lưu để khôi phục cài đặt của AutoAC. Chỉ nhận các tuỳ chọn của AutoAC. Cần mở lại app để áp dụng."),
        ^{ AutoACDismissMenu(); AutoACImportSettings(); })];
    [items addObject:ACAction(AutoACT(@"Sao chép"), AutoACT(@"Liên kết, tiêu đề, mô tả"), @"doc.on.doc.fill", UIColor.systemTealColor,
        AutoACT(@"Mở từ nút Tải xuống. Sao chép liên kết ngắn, liên kết tại thời điểm đang xem, tiêu đề, mô tả, hoặc phụ đề (thường, kèm thời gian, dịch sang tiếng Việt, có thể lưu thành tệp .txt)."),
        ^{ AutoACDismissMenu(); AutoACShowCopyMenu(); })];
    [items addObject:ACAction(AutoACT(@"Sao chép liên kết"), AutoACT(@"youtu.be"), @"link", UIColor.systemTealColor,
        AutoACT(@"Mở từ nút Tải xuống. Sao chép liên kết ngắn của video đang xem."),
        ^{ AutoACDismissMenu(); AutoACCopyLinkDirect(); })];
    [items addObject:ACAction(AutoACT(@"Sao chép phụ đề"), AutoACT(@"Vào bộ nhớ tạm"), @"captions.bubble.fill", UIColor.systemTealColor,
        AutoACT(@"Mở từ nút Tải xuống. Sao chép toàn bộ phụ đề của video đang xem; nếu có nhiều ngôn ngữ sẽ hỏi chọn."),
        ^{ AutoACDismissMenu(); AutoACCopySubtitlesDirect(); })];
    [items addObject:ACAction(AutoACT(@"Tải phụ đề"), @"TXT", @"text.badge.plus", UIColor.systemIndigoColor,
        AutoACT(@"Mở từ nút Tải xuống. Lưu phụ đề của video đang xem thành tệp .txt qua bảng chia sẻ (vào Tệp hoặc app khác)."),
        ^{ AutoACDismissMenu(); AutoACDownloadSubtitles(); })];
    [items addObject:ACAction(AutoACT(@"Tốc độ và tua"), AutoACT(@"Mở video, chạm đúp"), @"speedometer", UIColor.systemTealColor,
        AutoACT(@"Chọn tốc độ phát khi mở video (0.5x đến 3x) và số giây tua khi chạm đúp (5 đến 60 giây). Chọn Theo YouTube để dùng mặc định."),
        ^{ AutoACDismissMenu(); AutoACShowPlaybackSettings(); })];
    [items addObject:ACAction(AutoACT(@"Lưu ảnh"), AutoACT(@"Vào Ảnh"), @"photo.fill", UIColor.systemYellowColor,
        AutoACT(@"Mở từ nút Tải xuống. Lưu ảnh bìa độ phân giải cao nhất của video hoặc Short đang xem vào thư viện Ảnh."),
        ^{ AutoACDismissMenu(); AutoACSaveThumbnail(); })];
    [items addObject:ACAction(AutoACT(@"Tải âm thanh"), @"M4A", @"waveform", UIColor.systemPinkColor,
        AutoACT(@"Mở từ nút Tải xuống. Tải âm thanh chất lượng cao nhất (M4A) của video hoặc Short đang xem, rồi lưu vào Tệp hoặc app khác qua bảng chia sẻ."),
        ^{ AutoACDismissMenu(); AutoACStartDownload(YES); })];
    [items addObject:ACAction(AutoACT(@"Tải video"), @"MP4", @"arrow.down.circle.fill", UIColor.systemGreenColor,
        AutoACT(@"Mở từ nút Tải xuống. Tải video hoặc Short đang xem kèm âm thanh (MP4, H.264). Có thể chọn chất lượng và nơi lưu (Ảnh hoặc bảng chia sẻ) trước khi tải."),
        ^{ AutoACDismissMenu(); AutoACStartDownload(NO); })];

    // ── Bộ nhớ ──
    [items addObject:ACSwitch(AutoACT(@"Bộ nhớ"), AutoACT(@"Xoá tự động"), AutoACT(@"Khi thoát app"), @"arrow.triangle.2.circlepath",
        UIColor.systemGreenColor, kAutoClearCacheKey,
        AutoACT(@"Tự xoá cache và tệp tạm của YouTube cũ quá 30 phút mỗi khi thoát app. Không đụng tới video đã tải hay cài đặt."), nil)];

    // ── Giao diện ──

    // ── Phát lại ──
#if TWEAK_UPSTREAM_YOUTUBEX_GATED
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Phát trong nền"), AutoACT(@"Khi tắt màn hình"), @"headphones",
        UIColor.systemPurpleColor, kYTXBackgroundKey,
        AutoACT(@"Tiếp tục phát khi thoát app hoặc tắt màn hình (YouTube X). Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Quảng cáo"), AutoACT(@"Chặn quảng cáo"), AutoACT(@"Video, trang chủ, Shorts"), @"shield.lefthalf.filled",
        UIColor.systemRedColor, kYTXAdsKey,
        AutoACT(@"Chặn quảng cáo trong video, trang chủ và Shorts (YouTube X). Cần mở lại app."), restart)];
    items.lastObject.category = AutoACT(@"Quảng cáo");   // nằm trong BLOCK
#endif

    [items addObject:ACAction(AutoACT(@"Tuỳ chỉnh Player"), AutoACT(@"Nút trên trình phát"), @"slider.horizontal.3", UIColor.systemTealColor,
        AutoACT(@"Chọn và sắp xếp các nút AutoAC trên trình phát (tải xuống, tốc độ, PiP, hẹn giờ, phát ngoài): đặt ở hàng trên (dưới nút bánh răng) hoặc hàng dưới (cạnh nút toàn màn hình), kéo để đổi thứ tự hoặc chuyển hàng, hoặc tắt hẳn từng nút. Nhấn giữ biểu tượng Tốc độ để về tốc độ gốc. Nút tải chỉ áp dụng trong video; nút tải trong Shorts luôn bật."),
        ^{ AutoACDismissMenu(); AutoACPresentOverlayEditor(); })];
    items.lastObject.category = AutoACT(@"Trình phát");
    items.lastObject.inlineRow = YES;
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Tự sửa lỗi phát"), AutoACT(@"Tự thử lại khi video báo lỗi"), @"exclamationmark.arrow.triangle.2.circlepath",
        UIColor.systemRedColor, kPlayFixKey,
        AutoACT(@"Khi video báo \"Đã xảy ra lỗi, nhấn để thử lại\" hoặc đứng hình, AutoAC tự tải lại luồng phát và tua về đúng vị trí đang xem. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Tắt tự động phát"), AutoACT(@"Không tự phát khi mở video"), @"play.slash.fill",
        UIColor.systemIndigoColor, kNoAutoplayKey,
        AutoACT(@"Video ở trang chủ không tự phát xem trước, và khi chọn một video bất kỳ để xem thì video đó không phát ngay mà chờ bạn bấm phát. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Bỏ xác minh tuổi"), AutoACT(@"Bỏ qua màn hình xác minh độ tuổi"), @"person.badge.shield.checkmark.fill",
        UIColor.systemBlueColor, kNoAgeVerifyKey,
        AutoACT(@"Bỏ qua màn hình xác minh độ tuổi ở một số video. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Bỏ giới hạn phát"), AutoACT(@"Thu nhỏ video dành cho trẻ em"), @"rectangle.on.rectangle.angled",
        UIColor.systemGreenColor, kNoPlayLimitKey,
        AutoACT(@"Cho phép trình phát thu nhỏ (miniplayer) với video dành cho trẻ em. Áp dụng từ video tiếp theo."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Phụ đề ngôn ngữ"), AutoACT(@"Theo ngôn ngữ thiết bị"), @"captions.bubble.fill",
        UIColor.systemTealColor, kSubsDeviceLangKey,
        AutoACT(@"Khi bật, sau khi video bắt đầu phát sẽ tự chọn phụ đề có sẵn trùng ngôn ngữ thiết bị. Nếu video không có phụ đề đúng ngôn ngữ đó thì không tự động dịch. Áp dụng từ video tiếp theo."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Tắt tự short PIP"), AutoACT(@"Không tự PiP khi thoát app"), @"pip.remove",
        UIColor.systemOrangeColor, kNoShortsPiPKey,
        AutoACT(@"Không tự bật hình trong hình cho Short khi thoát hoặc ẩn app. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Danh sách chờ phát"), AutoACT(@"Phát tiếp theo, phát cuối cùng"), @"text.badge.plus",
        UIColor.systemPurpleColor, kLocalQueueKey,
        AutoACT(@"Dùng nút … ở góc dưới bên phải video: mục Phát tiếp theo / Phát cuối cùng trong danh sách chờ của YouTube sẽ chạy vào danh sách cục bộ, không cần Premium và không hiện yêu cầu nâng cấp. Có thêm mục Danh sách chờ để xem, chạm để phát ngay hoặc xoá hết. Khi video đang xem sắp hết, app tự mở video đầu danh sách (chỉ chạy khi app đang mở, không chạy khi phát nền)."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Trình phát"), AutoACT(@"Thời gian video"), AutoACT(@"Bật giờ thực và giờ kết thúc"), @"clock.fill",
        UIColor.systemIndigoColor, kShowClockKey,
        AutoACT(@"Hiện một viên thuốc hai hàng thay khung thời gian gốc: hàng trên giờ hiện tại (vàng) → giờ video kết thúc (xanh, tính theo tốc độ phát), hàng dưới đã xem / tổng thời lượng. Video phát trực tiếp chỉ hiện giờ hiện tại."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Premium logo"), AutoACT(@"Bật logo Premium"), @"crown.fill",
        UIColor.systemYellowColor, kPremiumLogoKey,
        AutoACT(@"Đổi logo YouTube ở thanh trên cùng thành logo Premium. Cần mở lại app."), restart)];
    [items addObject:ACAction(AutoACT(@"Tuỳ chỉnh tab"), AutoACT(@"Tab, thứ tự, Liquid Glass"), @"rectangle.bottomthird.inset.filled", UIColor.systemIndigoColor,
        AutoACT(@"Tuỳ chỉnh thanh tab dưới cùng: đổi thứ tự, ẩn hoặc hiện tab (kể cả Shorts), thêm tab (Nhạc, Trực tiếp, Trò chơi, Tin tức, Thể thao, Học tập, Thời trang, Playlist, Lịch sử, Thông báo, Xem sau, Bài đăng), đổi tên tab, chọn tab khi mở app, kiểu thanh tab Mặc định hoặc Glass, thu nhỏ khi cuộn và màu tab đang chọn. Cần mở lại app để áp dụng."),
        ^{ AutoACDismissMenu(); ACGPresentTabEditor(); })];
    items.lastObject.category = AutoACT(@"Chung");
    items.lastObject.inlineRow = YES;

    // ── Nút AutoAC trên trình phát và tài khoản ──
    [items addObject:ACSwitch(AutoACT(@"Tải xuống"), AutoACT(@"Nút tải xuống"), AutoACT(@"Thay nút Tải xuống gốc"), @"arrow.down.circle.fill",
        UIColor.systemPurpleColor, kPlayerButtonKey,
        AutoACT(@"Chạm nút Tải xuống gốc của YouTube (hàng nút dưới video) hoặc mục Tải xuống trong menu … ở góc dưới bên phải video sẽ mở bảng tải của AutoAC thay cho bảng của YouTube. Có thể bật cùng Nút icon tải khi cần."), ^{ AutoACRelayoutPlayerButton(); })];

    // ── SponsorBlock ──
    [items addObject:ACAction(@"SponsorBlock", AutoACT(@"Tự bỏ qua, báo, loại đoạn"), @"forward.end.alt.fill", UIColor.systemGreenColor,
        AutoACT(@"Cài đặt SponsorBlock (dữ liệu từ sponsor.ajay.app): bật tự bỏ qua, báo khi bỏ qua và chọn các loại đoạn sẽ tự bỏ qua: tài trợ, tự quảng bá, nhắc tương tác, mở đầu, kết, xem trước, phần không phải nhạc, đoạn thừa."),
        ^{ AutoACDismissMenu(); AutoACShowSponsorCategories(); })];
    items.lastObject.inlineRow = YES;

    NSArray *shortsRows = @[
        @[AutoACT(@"Ẩn nút Thích"), AutoACT(@"Cột nút bên phải"), @"hand.thumbsup.fill", kShortsLikeKey, AutoACT(@"Ẩn nút Thích trong Shorts.")],
        @[AutoACT(@"Ẩn bình luận"), AutoACT(@"Cột nút bên phải"), @"text.bubble.fill", kShortsCommentKey, AutoACT(@"Ẩn nút Bình luận trong Shorts.")],
        @[AutoACT(@"Ẩn chia sẻ"), AutoACT(@"Cột nút bên phải"), @"arrowshape.turn.up.right.fill", kShortsShareKey, AutoACT(@"Ẩn nút Chia sẻ trong Shorts.")],
        @[AutoACT(@"Ẩn nút lưu"), AutoACT(@"Cột nút bên phải"), @"bookmark.fill", kShortsSaveKey, AutoACT(@"Ẩn nút Lưu vào danh sách phát trong Shorts.")],
        @[AutoACT(@"Ẩn Remix"), AutoACT(@"Cột nút bên phải"), @"rectangle.on.rectangle.angled", kShortsRemixKey, AutoACT(@"Ẩn nút Remix trong Shorts.")],
        @[AutoACT(@"Ẩn âm thanh"), AutoACT(@"Đĩa nhạc góc dưới"), @"music.note", kShortsSoundKey, AutoACT(@"Ẩn nút âm thanh (đĩa nhạc) trong Shorts.")],
        @[AutoACT(@"Ẩn thẻ tạm dừng"), AutoACT(@"Khi chạm dừng video"), @"pause.rectangle.fill", kShortsPauseCardKey, AutoACT(@"Ẩn thẻ gợi ý hiện ra khi bạn chạm để dừng một Short.")]];
    for (NSArray *r in shortsRows) {
        [items addObject:ACSwitch(@"Shorts", r[0], r[1], r[2], UIColor.systemOrangeColor, r[3],
            [r[4] stringByAppendingString:AutoACT(@" Áp dụng khi cuộn tới Short mới hoặc mở lại app.")], restart)];
    }
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn bài đăng"), AutoACT(@"Bài đăng cộng đồng"), @"doc.richtext",
        UIColor.systemTealColor, kHideCommunityKey,
        AutoACT(@"Ẩn các bài đăng cộng đồng (bài viết của kênh) xuất hiện trong trang chủ. Có thể để lại khoảng trống nhỏ. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn chơi game"), AutoACT(@"Khỏi trang chủ"), @"gamecontroller.fill",
        UIColor.systemIndigoColor, kHideGamesKey,
        AutoACT(@"Ẩn mục Chơi game (Playables) xuất hiện giữa các video trong trang chủ. Có thể để lại khoảng trống nhỏ. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn gợi ý Mix"), AutoACT(@"Thẻ đề xuất trong bảng tin"), @"rectangle.stack.badge.minus",
        UIColor.systemPinkColor, kHideMixesKey,
        AutoACT(@"Ẩn thẻ gợi ý (nudge) và Mix trong bảng tin. Cần mở lại app."), restart)];

    [items addObject:ACSwitch(AutoACT(@"Quảng cáo"), @"NoYTPremium", AutoACT(@"Chặn popup và thẻ mời Premium"), @"xmark.shield.fill",
        UIColor.systemRedColor, kHidePromosKey,
        AutoACT(@"NoYTPremium: chặn các popup, thanh gợi ý và hộp thoại mời dùng thử hoặc mua YouTube Premium, đồng thời gỡ khỏi bảng tin các thẻ mời dùng thử hoặc mua YouTube Music Premium (không để lại khoảng trống). Khi bản build có NoYTPremium thì công tắc này bật tắt luôn cả phần đó (chặn khảo sát, mục dùng thử trong cài đặt). Cần mở lại app."),
        TWEAK_UPSTREAM_NOYTPREMIUM_GATED ? restart : nil)];
    [items addObject:ACSwitch(AutoACT(@"Quảng cáo"), AutoACT(@"Ẩn nhãn trả phí"), AutoACT(@"Có quảng cáo trả phí"), @"tag.slash.fill",
        UIColor.systemOrangeColor, kHidePaidPromoKey,
        AutoACT(@"Ẩn nhãn \"Có quảng cáo trả phí\" trên trình phát, đồng thời ẩn thẻ sản phẩm và giỏ hàng gắn trên Short. Chỉ ẩn nhãn và thẻ, không chặn nội dung của video."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn hiệu ứng mở"), AutoACT(@"Vào thẳng trang chủ"), @"bolt.fill",
        UIColor.systemOrangeColor, kNoLaunchAnimKey,
        AutoACT(@"Ẩn hiệu ứng logo YouTube lúc khởi động để vào app nhanh hơn."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn video Short"), AutoACT(@"Khỏi trang chủ"), @"play.square.stack.fill",
        UIColor.systemRedColor, kHideShortsShelfKey,
        AutoACT(@"Ẩn các hàng video Short xuất hiện giữa các video trong trang chủ. Không ảnh hưởng tab Shorts. Có thể để lại khoảng trống nhỏ. Cần mở lại app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn video AI"), AutoACT(@"Xoá video do AI tạo"), @"sparkles",
        UIColor.systemPurpleColor, kHideAIKey,
        AutoACT(@"Xoá các video có nhãn nội dung do AI tạo / đã chỉnh sửa bằng AI, và video của các kênh nằm trong danh sách kênh AI hoặc nghi ngờ AI (AiSList, tự cập nhật mỗi 4 giờ) khỏi toàn bộ danh sách trong app (trang chủ, tìm kiếm, đề xuất...). Không xoá ở trang đang xem."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Tránh tai thỏ"), AutoACT(@"Dynamic Island, tai thỏ"), @"iphone.gen3",
        UIColor.systemBlueColor, kNotchSafeKey,
        AutoACT(@"Khi xem toàn màn hình ngang, video rộng (từ khoảng 2:1) được thu hẹp vào vùng an toàn để tai thỏ hoặc Dynamic Island không che hình. Phóng to bằng hai ngón vẫn phủ kín màn hình. Chỉ áp dụng cho iPhone."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Giảm chói HDR"), AutoACT(@"Video HDR bớt sáng gắt"), @"sun.min.fill",
        UIColor.systemYellowColor, kHDRDimKey,
        AutoACT(@"Tắt dải động mở rộng (EDR) trên lớp hiển thị video để video HDR không sáng vượt mức bình thường của màn hình, đỡ chói mắt khi xem ban đêm. Màu video HDR có thể nhạt hơn một chút. Cần mở lại video hoặc app."), restart)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn tóm tắt AI"), AutoACT(@"Khung Tóm tắt dưới video"), @"text.badge.minus",
        UIColor.systemPurpleColor, @"kHideAISummaries",
        AutoACT(@"Ẩn khung Tóm tắt do AI tạo hiện dưới video trong trang chủ, tìm kiếm và đề xuất. Áp dụng khi tải danh sách mới."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Chung"), AutoACT(@"Ẩn Trực tiếp"), AutoACT(@"Xoá video đang phát trực tiếp"), @"dot.radiowaves.left.and.right",
        UIColor.systemRedColor, kHideLiveKey,
        AutoACT(@"Xoá video và Short đang phát trực tiếp (có nhãn TRỰC TIẾP / đang xem) khỏi trang chủ, tìm kiếm, đề xuất, Đăng ký và danh sách Shorts. Không xoá ở Lịch sử, Thư viện, danh sách phát, trang kênh và trang đang xem. Có thể để lại khoảng trống nhỏ."), nil)];

    // ── Tải xuống ──
    [items addObject:ACSwitch(AutoACT(@"Tải xuống"), AutoACT(@"Hỏi vị trí lưu"), AutoACT(@"Ảnh hoặc bảng chia sẻ"), @"folder.fill",
        UIColor.systemOrangeColor, kAskDestKey,
        AutoACT(@"Trước khi tải video, hỏi lưu vào Ảnh hay mở bảng chia sẻ. Tắt đi sẽ theo tuỳ chọn Mở bảng chia sẻ."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Tải xuống"), AutoACT(@"Hỏi chất lượng"), AutoACT(@"Chọn trước khi tải"), @"slider.horizontal.3",
        UIColor.systemBlueColor, kAskQualityKey,
        AutoACT(@"Hiện bảng chọn độ phân giải trước khi tải video. Tắt đi sẽ tải chất lượng cao nhất có thể."), nil)];
    [items addObject:ACSwitch(AutoACT(@"Tải xuống"), AutoACT(@"Mở bảng chia sẻ"), AutoACT(@"Lưu sau khi tải"), @"square.and.arrow.up",
        UIColor.systemGreenColor, kShareAfterKey,
        AutoACT(@"Tự mở bảng chia sẻ khi tải xong để lưu vào Tệp, Ảnh hoặc gửi cho app khác."), nil)];

    [items addObject:ACSwitch(AutoACT(@"Tải xuống"), AutoACT(@"Sao chép dịch"), AutoACT(@"Nhấn giữ bình luận"), @"doc.on.clipboard.fill",
        UIColor.systemTealColor, kCommentToolsKey,
        AutoACT(@"Sao chép dịch: nhấn giữ một bình luận hoặc tiêu đề video để sao chép, dịch (chạm: ngôn ngữ thiết bị, nhấn giữ: chọn ngôn ngữ) hoặc dịch rồi sao chép."), ^{ AutoACAttachCommentGestures(); })];
    [items addObject:ACSwitch(AutoACT(@"Tải xuống"), AutoACT(@"Lưu ảnh bài đăng"), AutoACT(@"Nút lưu khi xem ảnh"), @"photo.on.rectangle.angled",
        UIColor.systemYellowColor, kPostImageKey,
        AutoACT(@"Hiện nút lưu ở góc trên bên trái khi xem ảnh trong bài đăng cộng đồng, lưu bản gốc vào Ảnh. Cần mở lại app."), restart)];

    // Tác vụ tải xuống và sao chép nằm trong nhóm Tải xuống; các tác vụ trình phát cũ đã bỏ khỏi menu
    NSSet<NSString *> *downloadTitles = [NSSet setWithArray:@[AutoACT(@"Tải video"), AutoACT(@"Tải âm thanh"), AutoACT(@"Tải phụ đề"), AutoACT(@"Sao chép phụ đề"), AutoACT(@"Sao chép liên kết"), AutoACT(@"Lưu ảnh"), AutoACT(@"Sao chép")]];
    NSMutableIndexSet *dropIdx = [NSMutableIndexSet indexSet];
    [items enumerateObjectsUsingBlock:^(AutoACItem *i, NSUInteger idx, BOOL *stop) {
        if (!i.action) return;
        if ([i.title isEqualToString:AutoACT(@"Xoá thủ công")] || [i.title isEqualToString:AutoACT(@"Đặt lại")] ||
            [i.title isEqualToString:AutoACT(@"Sao lưu")] || [i.title isEqualToString:AutoACT(@"Khôi phục")]) { i.category = AutoACT(@"Bộ nhớ"); i.inlineRow = YES; }   // xếp xen kẽ theo A-Z cùng công tắc
        else if ([i.title isEqualToString:@"SponsorBlock"]) i.category = AutoACT(@"Quảng cáo");
        else if ([i.title isEqualToString:AutoACT(@"Tuỳ chỉnh tab")]) i.category = AutoACT(@"Chung");
        else if ([i.title isEqualToString:AutoACT(@"Tuỳ chỉnh Player")]) i.category = AutoACT(@"Trình phát");
        else if ([downloadTitles containsObject:i.title]) i.category = AutoACT(@"Tải xuống");
        else [dropIdx addIndex:idx];
    }];
    [items removeObjectsAtIndexes:dropIdx];
    return items;
}

static NSDictionary<NSString *, NSArray *> *AutoACCategoryStyle(void) {
    return @{
        AutoACT(@"Bộ nhớ"):   @[@"internaldrive.fill", UIColor.systemGreenColor],
        AutoACT(@"Chung"): @[@"gearshape.fill", UIColor.systemGrayColor],   // giống biểu tượng Cài đặt chung của iOS
        AutoACT(@"Trình phát"):  @[@"play.rectangle.fill", UIColor.systemTealColor],
        AutoACT(@"Quảng cáo"): @[@"shield.fill", UIColor.systemRedColor],
        @"Shorts":    @[@"play.square.stack.fill", UIColor.systemOrangeColor],
        @"SponsorBlock": @[@"forward.end.alt.fill", UIColor.systemGreenColor],
        AutoACT(@"Tài khoản"): @[@"person.crop.circle.fill", UIColor.systemBlueColor],
        kCatPlayer:   @[@"sparkles", UIColor.systemPurpleColor],
        AutoACT(@"Tải xuống"): @[@"arrow.down.circle.fill", UIColor.systemBlueColor],
        kCatQuick:    @[@"bolt.fill", UIColor.systemOrangeColor],
    };
}

#pragma mark - Thành phần dựng menu

static UIImage *AutoACGradientImage(CGSize size, UIColor *from, UIColor *to) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(space, (__bridge CFArrayRef)@[(id)from.CGColor, (id)to.CGColor], NULL);
        CGContextDrawLinearGradient(ctx.CGContext, g, CGPointZero, CGPointMake(size.width, size.height), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(space);
    }];
}

UILabel *AutoACLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.textColor = color;
    return l;
}

// Hàng công tắc: ô biểu tượng + tên + dòng phụ + công tắc
static UIView *AutoACSwitchRow(AutoACItem *item) {
    UIView *row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    AutoACAddHighlight(button);

    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.translatesAutoresizingMaskIntoConstraints = NO;
    toggle.onTintColor = UIColor.systemGreenColor;
    toggle.on = [kPrefs boolForKey:item.key];
    toggle.transform = CGAffineTransformMakeScale(kAutoACSwitchScale, kAutoACSwitchScale);

    __weak UISwitch *weakToggle = toggle;
    NSString *key = item.key;
    void (^onChange)(void) = item.onChange;
    void (^commit)(void) = ^{
        UISwitch *t = weakToggle;
        if (!t) return;
        [kPrefs setBool:t.isOn forKey:key];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        if (onChange) onChange();
    };
    __block id syncObserver = nil;
    syncObserver = [[NSNotificationCenter defaultCenter] addObserverForName:@"AutoACSwitchSync" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        UISwitch *t = weakToggle;
        if (!t) { [[NSNotificationCenter defaultCenter] removeObserver:syncObserver]; return; }
        BOOL now = [kPrefs boolForKey:key];
        if (t.isOn != now) [t setOn:now animated:YES];
    }];
    [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { commit(); }]
     forControlEvents:UIControlEventValueChanged];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        UISwitch *t = weakToggle;
        if (!t) return;
        [t setOn:!t.isOn animated:YES];
        commit();
    }] forControlEvents:UIControlEventTouchUpInside];

    UIView *tile = AutoACIconTile(item.symbol, item.color);
    UILabel *title = AutoACLabel(item.title, 15, UIFontWeightSemibold, UIColor.labelColor);
    UILabel *sub = AutoACLabel(item.sub, 11.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[title, sub]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 1;
    text.translatesAutoresizingMaskIntoConstraints = NO;
    text.userInteractionEnabled = NO;

    [row addSubview:button];
    [row addSubview:tile];
    [row addSubview:text];
    [row addSubview:toggle];
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:52],
        [button.topAnchor constraintEqualToAnchor:row.topAnchor],
        [button.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
        [button.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [button.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [tile.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:12],
        [tile.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [text.leadingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:12],
        [text.topAnchor constraintEqualToAnchor:row.topAnchor constant:8],
        [text.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-8],
        [text.trailingAnchor constraintLessThanOrEqualToAnchor:toggle.leadingAnchor constant:-6],
        [toggle.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-6],
        [toggle.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}


// Tên hiển thị của nhóm (khoá nhóm giữ nguyên để thứ tự A-Z, trạng thái thu gọn và bản sao lưu cũ không đổi)
static NSString *AutoACCategoryDisplayName(NSString *name) {
    if ([name isEqualToString:AutoACT(@"Trình phát")]) return AutoACT(@"Phát");
    if ([name isEqualToString:AutoACT(@"Quảng cáo")]) return AutoACT(@"Block");
    if ([name isEqualToString:AutoACT(@"Bộ nhớ")]) return AutoACT(@"Tuỳ chỉnh");   // khoá nhóm vẫn là "Bộ nhớ"; chỉ tên hiển thị đổi
    return name;
}

static UIView *AutoACSectionTitle(NSString *name, NSString *symbol, UIColor *color, BOOL withTopSpace) {
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.tintColor = color;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *label = [[UILabel alloc] init];
    label.attributedText = [[NSAttributedString alloc] initWithString:AutoACCategoryDisplayName(name).uppercaseString attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:14 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor,
        NSKernAttributeName: @0.6}];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    row.spacing = 9;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *wrap = [[UIView alloc] init];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:withTopSpace ? 16 : 6],
        [row.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-8],
        [row.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:6],
        [row.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-6],
        [wrap.heightAnchor constraintGreaterThanOrEqualToConstant:48],
    ]];
    return wrap;
}

// Thẻ nhóm bo góc, các hàng cách nhau bằng đường kẻ mảnh
static UIView *AutoACGroupCard(NSArray<UIView *> *rows) {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.06];
    card.layer.cornerRadius = 16;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;

    NSMutableArray<UIView *> *arranged = [NSMutableArray array];
    for (NSUInteger i = 0; i < rows.count; i++) {
        if (i > 0) [arranged addObject:AutoACSeparator()];
        [arranged addObject:rows[i]];
    }
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:arranged];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
    ]];
    return card;
}

// Thanh hành động ngang: ô biểu tượng + tên + dòng phụ + mũi tên (dùng cho Xoá thủ công, Đặt lại)
static UIView *AutoACActionBar(AutoACItem *item, NSMutableArray<UILabel *> *subLabels) {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.06];
    card.layer.cornerRadius = 16;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    AutoACAddHighlight(button);
    void (^action)(void) = item.action;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        [[UIImpactFeedbackGenerator new] impactOccurred];
        if (action) action();
    }] forControlEvents:UIControlEventTouchUpInside];

    UIView *tile = AutoACIconTile(item.symbol, item.color);
    UILabel *title = AutoACLabel(item.title, 15, UIFontWeightSemibold, UIColor.labelColor);
    UILabel *sub = AutoACLabel(item.sub, 11.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
    if ([item.title isEqualToString:AutoACT(@"Xoá thủ công")]) [subLabels addObject:sub];
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[title, sub]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 1;
    text.translatesAutoresizingMaskIntoConstraints = NO;
    text.userInteractionEnabled = NO;

    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:cfg]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.tintColor = UIColor.tertiaryLabelColor;
    chevron.userInteractionEnabled = NO;

    [card addSubview:button];
    [card addSubview:tile];
    [card addSubview:text];
    [card addSubview:chevron];
    [NSLayoutConstraint activateConstraints:@[
        [card.heightAnchor constraintGreaterThanOrEqualToConstant:52],
        [button.topAnchor constraintEqualToAnchor:card.topAnchor],
        [button.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [button.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [button.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [tile.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
        [tile.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [text.leadingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:12],
        [text.topAnchor constraintEqualToAnchor:card.topAnchor constant:8],
        [text.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-8],
        [text.trailingAnchor constraintLessThanOrEqualToAnchor:chevron.leadingAnchor constant:-8],
        [chevron.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [chevron.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
    ]];
    return card;
}

// Tiêu đề nhóm có nút thu gọn / mở rộng: chạm vào cả dòng để đổi, mũi tên xoay theo trạng thái
static UIView *AutoACCollapsibleTitle(NSString *name, NSString *symbol, UIColor *color, BOOL withTopSpace,
                                      BOOL collapsed, void (^onToggle)(BOOL nowCollapsed)) {
    UIView *wrap = AutoACSectionTitle(name, symbol, color, withTopSpace);
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightHeavy];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down" withConfiguration:cfg]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.tintColor = UIColor.secondaryLabelColor;
    chevron.contentMode = UIViewContentModeCenter;
    chevron.transform = collapsed ? CGAffineTransformMakeRotation(-M_PI_2) : CGAffineTransformIdentity;
    UIView *bubble = [[UIView alloc] init];
    bubble.translatesAutoresizingMaskIntoConstraints = NO;
    bubble.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.10];
    bubble.layer.cornerRadius = 17;
    bubble.userInteractionEnabled = NO;
    [bubble addSubview:chevron];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.accessibilityLabel = name;
    [wrap addSubview:bubble];
    [wrap addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [button.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        [button.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [button.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [bubble.widthAnchor constraintEqualToConstant:34],
        [bubble.heightAnchor constraintEqualToConstant:34],
        [bubble.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-6],
        [bubble.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor constant:withTopSpace ? 4 : -1],
        [chevron.centerXAnchor constraintEqualToAnchor:bubble.centerXAnchor],
        [chevron.centerYAnchor constraintEqualToAnchor:bubble.centerYAnchor],
    ]];
    __block BOOL state = collapsed;
    __weak UIImageView *weakChevron = chevron;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        state = !state;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        [UIView animateWithDuration:0.25 animations:^{
            weakChevron.transform = state ? CGAffineTransformMakeRotation(-M_PI_2) : CGAffineTransformIdentity;
        }];
        onToggle(state);
    }] forControlEvents:UIControlEventTouchUpInside];
    return wrap;
}

static BOOL AutoACGroupCollapsed(NSString *name) {
    id stored = [kPrefs objectForKey:[kCollapsedPrefix stringByAppendingString:name]];
    return stored ? [stored boolValue] : YES;   // mặc định: mọi nhóm gập sẵn
}

// Một nhóm: tiêu đề bấm được + phần nội dung thu gọn được (trạng thái nhớ lại cho lần mở sau)
static void AutoACAddSection(UIStackView *page, NSString *name, NSArray *style, BOOL topSpace,
                             NSArray<UIView *> *content, CGFloat spacingAfter) {
    UIStackView *box = [[UIStackView alloc] initWithArrangedSubviews:content];
    box.axis = UILayoutConstraintAxisVertical;
    box.spacing = 8;
    box.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL collapsed = AutoACGroupCollapsed(name);
    box.hidden = collapsed;
    NSString *key = [kCollapsedPrefix stringByAppendingString:name];
    UIView *header = AutoACCollapsibleTitle(name, style[0], style[1], topSpace, collapsed, ^(BOOL nowCollapsed) {
        [kPrefs setBool:nowCollapsed forKey:key];
        if (!nowCollapsed) box.alpha = 0;
        AutoACSmooth(0.42, 1.0, ^{
            box.hidden = nowCollapsed;
            box.alpha = nowCollapsed ? 0 : 1;
            [box.window layoutIfNeeded];
        }, ^(BOOL finished) { if (nowCollapsed) box.alpha = 1; });
    });
    [page addArrangedSubview:header];
    [page addArrangedSubview:box];
    if (spacingAfter > 0) [page setCustomSpacing:spacingAfter afterView:box];
}

// Trang danh sách chính: mọi nhóm đều thu gọn / mở rộng được (A–Z).
// Mục có nút bấm (Xoá thủ công, Đặt lại) hiện thành thanh ngang ở đầu nhóm của nó; nhóm "Trong trình phát" chỉ hiện ở trang chú thích.
static UIStackView *AutoACBuildListPage(NSArray<AutoACItem *> *items, NSMutableArray<UILabel *> *cacheLabels) {
    UIStackView *page = [[UIStackView alloc] init];
    page.axis = UILayoutConstraintAxisVertical;
    page.spacing = 0;
    page.translatesAutoresizingMaskIntoConstraints = NO;
    NSDictionary *styles = AutoACCategoryStyle();

    NSMutableDictionary<NSString *, NSMutableArray<AutoACItem *> *> *groups = [NSMutableDictionary dictionary];
    for (AutoACItem *i in items) {
        if ([i.category isEqualToString:kCatPlayer]) continue;
        if (!groups[i.category]) groups[i.category] = [NSMutableArray array];
        [groups[i.category] addObject:i];
    }
    // Thứ tự A-Z theo tên hiển thị: BLOCK, CHUNG, PHÁT, SHORTS, TẢI XUỐNG, TUỲ CHỈNH (khoá nhóm "Bộ nhớ") (nhóm lạ xếp sau, theo A-Z)
    NSArray<NSString *> *fixedOrder = @[AutoACT(@"Quảng cáo"), AutoACT(@"Chung"), AutoACT(@"Trình phát"), @"Shorts", AutoACT(@"Tải xuống"), AutoACT(@"Bộ nhớ")];
    NSArray<NSString *> *names = [groups.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSUInteger ia = [fixedOrder indexOfObject:a], ib = [fixedOrder indexOfObject:b];
        if (ia != ib) return ia < ib ? NSOrderedAscending : NSOrderedDescending;   // NSNotFound lớn nhất → xuống cuối
        return AutoACCompareVI(a, b);
    }];
    BOOL first = YES;
    for (NSString *name in names) {
        NSArray *style = styles[name] ?: @[@"circle.fill", UIColor.systemGrayColor];
        NSMutableArray<UIView *> *content = [NSMutableArray array];
        NSArray<AutoACItem *> *sorted = AutoACSortedItems(groups[name]);
        for (AutoACItem *i in sorted) if (i.action && !i.inlineRow) [content addObject:AutoACActionBar(i, cacheLabels)];
        NSMutableArray<UIView *> *rows = [NSMutableArray array];
        for (AutoACItem *i in sorted) {
            if (i.action && !i.inlineRow) continue;
            if (i.inlineRow) {   // đóng thẻ công tắc đang dựng, chèn hành động, rồi dựng thẻ mới
                if (rows.count) { [content addObject:AutoACGroupCard(rows)]; rows = [NSMutableArray array]; }
                [content addObject:AutoACActionBar(i, cacheLabels)];
                continue;
            }
            [rows addObject:AutoACSwitchRow(i)];
        }
        if (rows.count) [content addObject:AutoACGroupCard(rows)];
        AutoACAddSection(page, name, style, !first, content, 0);
        first = NO;
    }
    return page;
}


// Hook của YouTube X nằm cùng dylib với AutoAC: hàm nào đang trỏ vào dylib này thì hook đã gắn; không thì lớp/hàm không có trong bản YouTube đang chạy
static NSString *AutoACAdBlockReport(void) {
    NSMutableString *t = [NSMutableString string];
    id adsValue = [kPrefs objectForKey:kYTXAdsKey], bgValue = [kPrefs objectForKey:kYTXBackgroundKey];
    [t appendFormat:AutoACT(@"[Chặn quảng cáo] bản build có YouTube X: %@ · bọc công tắc: %@ · công tắc quảng cáo: %@ · phát nền: %@\n"),
        TWEAK_UPSTREAM_COUNT > 0 && [TWEAK_UPSTREAM_INFO containsString:@"YouTube X"] ? AutoACT(@"có") : AutoACT(@"không"),
        TWEAK_UPSTREAM_YOUTUBEX_GATED ? AutoACT(@"có") : AutoACT(@"không"),
        (adsValue ? [adsValue boolValue] : YES) ? AutoACT(@"bật") : AutoACT(@"tắt"), (bgValue ? [bgValue boolValue] : YES) ? AutoACT(@"bật") : AutoACT(@"tắt")];
    Dl_info mine = {0};
    dladdr((void *)&AutoACAdBlockReport, &mine);
    NSArray<NSArray *> *checks = @[
        @[@"YTLocalPlaybackController", @"createAdsPlaybackCoordinator", @NO],
        @[@"YTIPlayerResponse", @"playerAdsArray", @NO],
        @[@"YTAdShieldUtils", @"spamSignalsDictionary", @YES],
        @[@"YTReelDataSource", @"makeContentModelForEntry:", @NO],
        @[@"YTArraySectionViewModel", @"initWithEntries:", @NO],
        @[@"YTAdElementsCellExternallyManagedSlotAdapterImpl", @"isValidSlotType:", @NO],
        @[@"YTInnerTubeCollectionViewController", @"addSectionsFromArray:", @NO],
        @[@"YTIPlayabilityStatus", @"isPlayableInBackground", @NO],
        @[@"MLVideo", @"playableInBackground", @NO],
    ];
    NSUInteger hooked = 0;
    NSMutableString *lines = [NSMutableString string];
    for (NSArray *c in checks) {
        Class cls = NSClassFromString(c[0]);
        NSString *state;
        if (!cls) {
            state = AutoACT(@"YouTube này không có lớp");
        } else {
            Method m = class_getInstanceMethod([c[2] boolValue] ? object_getClass(cls) : cls, NSSelectorFromString(c[1]));
            if (!m) {
                state = AutoACT(@"không có hàm");
            } else {
                IMP imp = method_getImplementation(m);
#if __has_feature(ptrauth_calls)
                imp = ptrauth_strip(imp, ptrauth_key_function_pointer);
#endif
                Dl_info info = {0};
                BOOL inMine = dladdr((void *)imp, &info) && info.dli_fbase == mine.dli_fbase;
                state = inMine ? AutoACT(@"đã gắn") : AutoACT(@"chưa gắn");
                if (inMine) hooked++;
            }
        }
        [lines appendFormat:@"  %@ %@ → %@\n", c[0], c[1], state];
    }
    [t appendFormat:AutoACT(@"[Chặn quảng cáo] hook đã gắn %lu/%lu\n%@"), (unsigned long)hooked, (unsigned long)checks.count, lines];
    return t;
}

static NSString *AutoACExtraTabReport(void) {
    NSMutableString *t = [NSMutableString string];
    for (NSString *page in @[@"Short", @"thường"]) {
        NSDictionary *bucket = gACGExtraDump[page];
        if (bucket.count == 0) continue;
        [t appendFormat:AutoACT(@"[Tab thêm — lúc ở trang %@]\n"), AutoACT(page)];
        for (NSString *token in [bucket.allKeys sortedArrayUsingSelector:@selector(compare:)]) [t appendFormat:@"  %@: %@\n", token, bucket[token]];
    }
    return t;
}

// Báo cáo dock tab: trạng thái thu gọn / tự ẩn, hook cuộn, tab đang chọn. Cần khi dock không ẩn hoặc không thu gọn trên bản YouTube mới.
static void ACGDumpViewTree(UIView *v, int depth, int maxDepth, NSMutableString *out, int *budget) {
    for (UIView *sub in v.subviews) {
        if (*budget <= 0) return;
        (*budget)--;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        UIColor *bg = sub.backgroundColor;
        NSString *bgText = (bg && [bg getRed:&r green:&g blue:&b alpha:&a]) ? [NSString stringWithFormat:@"%.2f/%.2f/%.2f/%.2f", r, g, b, a] : (bg ? @"?" : @"-");
        NSString *effect = [sub isKindOfClass:UIVisualEffectView.class] ? [NSString stringWithFormat:@" effect=%@", NSStringFromClass([((UIVisualEffectView *)sub).effect class])] : @"";
        [out appendFormat:@"  %@%@ %.0f,%.0f %.0fx%.0f a%.2f bg=%@%@%@\n", [@"" stringByPaddingToLength:(NSUInteger)depth * 2 withString:@" " startingAtIndex:0], NSStringFromClass(sub.class),
            sub.frame.origin.x, sub.frame.origin.y, sub.frame.size.width, sub.frame.size.height, sub.alpha, bgText, effect, sub.hidden ? @" HIDDEN" : @""];
        if (depth < maxDepth && ![NSStringFromClass(sub.class) containsString:@"PivotBarItemView"]) ACGDumpViewTree(sub, depth + 1, maxDepth, out, budget);
    }
}

static NSString *AutoACDockReport(void) {
    NSMutableString *t = [NSMutableString string];
    UIView *bar = ACGMinimizeBar;
    UIView *sel = bar ? ACGSelectedPivotItem(bar) : nil;
    [t appendFormat:AutoACT(@"\n[Dock] Bật thu gọn %@ · cờ nội bộ %@ · thanh tab %@\n"), [kPrefs boolForKey:ACGMinimizeKey] ? AutoACT(@"bật") : AutoACT(@"tắt"), ACGMinimizeEnabled ? AutoACT(@"bật") : AutoACT(@"tắt"), bar ? NSStringFromClass(bar.class) : AutoACT(@"CHƯA TÌM THẤY")];
    if (bar) {
        CGRect f = bar.window ? [bar convertRect:bar.bounds toView:bar.window] : bar.frame;
        [t appendFormat:@"  khung %.0f,%.0f %.0fx%.0f · alpha %.2f · hidden %d · transform ty=%.0f\n", f.origin.x, f.origin.y, f.size.width, f.size.height, bar.alpha, bar.hidden, bar.transform.ty];
        [t appendFormat:AutoACT(@"  thu gọn %@ · tự ẩn %@ · tab chọn %@ · ô đang chọn %@\n"), ACGBarMinimized(bar) ? AutoACT(@"đang thu") : AutoACT(@"không"), ACGAutoHideIsHidden(bar) ? AutoACT(@"đang ẩn") : AutoACT(@"không"),
            ACGSelectedTabIdent.length ? ACGSelectedTabIdent : @"?", sel ? AutoACT(@"tìm thấy") : AutoACT(@"KHÔNG THẤY")];
        id owner = ACGNativeDockOwner(bar);
        [t appendFormat:AutoACT(@"  hàm hidePivotBar/showPivotBar của YouTube: %@\n"), owner ? NSStringFromClass([owner class]) : AutoACT(@"không có (dùng trượt transform)")];
    }
    [t appendFormat:AutoACT(@"  hook cuộn: setContentOffset %ld lần · _notifyDidScroll %ld lần (%@) · khung đủ cỡ %ld · nạp quãng cuộn %ld\n"), (long)gACGScrollSetCount, (long)gACGScrollNotifyCount, gACGNotifyHooked ? AutoACT(@"đã gắn") : AutoACT(@"không gắn được"), (long)gACGEligibleCount, (long)gACGFeedCount];
    [t appendFormat:AutoACT(@"  khung cuộn gần nhất: %@\n"), gACGLastScrollDesc ?: AutoACT(@"chưa kéo khung nào")];
    if (bar) {   // nền thanh tab: kiểu kính, app sáng/tối, đang ở Short không, và cây view quanh thanh (để tìm nền đen ở Short)
        BOOL shorts = ACGBarShowsShorts(bar);
        [t appendFormat:AutoACT(@"[Nền dock] kiểu kính %ld · app %@ · đang ở Short %@ · đã phủ trắng %@\n"), (long)ACGTabBarGlassMode(), ACGAppIsDark(bar) ? AutoACT(@"tối") : AutoACT(@"sáng"), shorts ? AutoACT(@"có") : AutoACT(@"không"), [objc_getAssociatedObject(bar, ACGBarWhitenedKey) boolValue] ? AutoACT(@"có") : AutoACT(@"không")];
        if (shorts || ACGTabBarGlassMode() == 2) {   // kính lỏng: luôn in cây view để tìm lớp đen đi theo viên kính
            int budget = 60;
            NSMutableString *tree = [NSMutableString string];
            [tree appendFormat:@"  cha %@ %.0fx%.0f bg=%@\n", bar.superview ? NSStringFromClass(bar.superview.class) : @"-", bar.superview.bounds.size.width, bar.superview.bounds.size.height, bar.superview.backgroundColor ? AutoACT(@"có") : @"-"];
            ACGDumpViewTree(bar.superview ?: bar, 0, 0, tree, &budget);
            [tree appendString:AutoACT(@"  — bên trong thanh —\n")];
            ACGDumpViewTree(bar, 0, 3, tree, &budget);
            [t appendString:tree];
            {   // từng ô tab: tên, khung, ẩn/hiện và các view con (để biết icon nào lệch cỡ / mất)
                NSMutableArray<UIView *> *pivotItems = [NSMutableArray array];
                ACGCollectPivotItems(bar, pivotItems);
                NSMutableArray<NSString *> *il = [NSMutableArray array];
                for (UIView *it in pivotItems) {
                    [il addObject:[NSString stringWithFormat:@"• %@ %@ hidden=%d alpha=%.2f", ACGPivotItemIdentifier(it) ?: @"-", NSStringFromCGRect(it.frame), it.hidden, it.alpha]];
                    AutoACDumpTree(it, bar, 1, 4, il);
                }
                if (il.count) [t appendFormat:@"[Ô tab chi tiết]\n%@\n", [il componentsJoinedByString:@"\n"]];
            }
        }
    }
    return t;
}

// Dòng đầu mỗi nhóm của báo cáo chẩn đoán
// Chẩn đoán: cây view (3 cấp) của thanh dưới trình phát và lớp điều khiển, để biết thanh tiến độ đỏ nằm ở view nào
NSString *gAutoACTitleDiag;   // cây view lúc không tìm thấy tên video gốc (chẩn đoán)
void AutoACDumpTree(UIView *root, UIView *rel, int depth, int maxDepth, NSMutableArray<NSString *> *lines) {
    if (lines.count > 70) return;
    for (UIView *sub in root.subviews) {
        CGRect r = [rel convertRect:sub.bounds fromView:sub];
        [lines addObject:[NSString stringWithFormat:@"%*s%@ {{%.0f,%.0f},{%.0f,%.0f}} a%.2f%@%@", depth * 2, "", NSStringFromClass(sub.class),
            r.origin.x, r.origin.y, r.size.width, r.size.height, sub.alpha, sub.hidden ? @" HIDDEN" : @"",
            sub.accessibilityIdentifier.length ? [@" #" stringByAppendingString:sub.accessibilityIdentifier] : @""]];
        if (depth + 1 < maxDepth) AutoACDumpTree(sub, rel, depth + 1, maxDepth, lines);
    }
}

static NSString *AutoACDiagBanner(NSString *number, NSString *title) {
    return [NSString stringWithFormat:@"\n══ %@ · %@ ══\n", number, title];
}

// Tự phát hiện bất thường và dự đoán từ chính số liệu đang có. Mỗi dòng: ✖ lỗi · ⚠ nghi ngờ · ℹ lưu ý / dự đoán
static NSString *AutoACDiagFindings(NSArray<NSString *> *events) {
    NSMutableArray<NSString *> *err = [NSMutableArray array], *warn = [NSMutableArray array], *info = [NSMutableArray array];
    NSString *yt = AutoACYouTubeVersion();
    UIView *bar = ACGMinimizeBar;

    // ── Môi trường / ổn định ──
    if ([gPreviousTrace containsString:@"CRASH"]) [err addObject:AutoACT(@"Lần chạy trước bị crash: xem [Nhật ký crash] ở nhóm 1")];
    if (gSafeLevel > 0) [warn addObject:[NSString stringWithFormat:AutoACT(@"Đang ở chế độ an toàn mức %ld: một số tính năng bị tắt để tránh crash"), (long)gSafeLevel]];
    if (yt.length && ![@[@"21.47.6", @"21.49.5"] containsObject:yt])
        [warn addObject:[NSString stringWithFormat:AutoACT(@"YouTube %@ chưa được kiểm thử (đã thử 21.47.6, 21.49.5): tên lớp / hàm có thể đã đổi"), yt]];
    NSProcessInfo *pi = NSProcessInfo.processInfo;
    if (pi.thermalState >= NSProcessInfoThermalStateSerious) [info addObject:AutoACT(@"Dự đoán: máy đang nóng, iOS sẽ giảm xung → giật hình, tải chậm")];
    if (pi.lowPowerModeEnabled) [info addObject:AutoACT(@"Dự đoán: Chế độ nguồn điện thấp đang bật → iOS giảm tốc độ làm mới và hoạt ảnh, dock / kính có thể kém mượt")];

    // ── Thanh tab, dock, kính ──
    if (!gACGTabHooked) [err addObject:AutoACT(@"Hook thanh tab chưa gắn: tab thêm / sắp xếp / đổi tên không hoạt động")];
    if (ACGTabBarGlassMode() == 2 && !ACGLiquidGlassAvailable()) [err addObject:AutoACT(@"Chọn kiểu Kính lỏng nhưng iOS / YouTube không có kính lỏng: thanh tab sẽ không vẽ đúng")];
    if (ACGTabBarGlassMode() == 2 && !gACGGlassHooked) [warn addObject:AutoACT(@"Kiểu Kính lỏng đang bật nhưng hook kính chưa gắn")];
    if (!bar) [warn addObject:AutoACT(@"Chưa tìm thấy thanh tab (có thể đang ở màn hình không có thanh, hoặc YouTube đổi tên lớp)")];
    else if (!ACGSelectedPivotItem(bar)) [warn addObject:AutoACT(@"Không thấy ô tab đang chọn: màu icon / viên kính có thể lệch")];
    if ([kPrefs boolForKey:ACGMinimizeKey] && !gACGNotifyHooked) [warn addObject:AutoACT(@"Hook cuộn _notifyDidScroll chưa gắn: dock tự ẩn khi cuộn có thể không chạy")];
    if ([kPrefs boolForKey:ACGMinimizeKey] && gACGScrollSetCount > 200 && gACGFeedCount == 0) [warn addObject:AutoACT(@"Có cuộn nhưng chưa nhận khung danh sách nào: dock tự ẩn khi cuộn sẽ không kích hoạt")];
    if (gACGScrollSetCount > 20000) [info addObject:[NSString stringWithFormat:AutoACT(@"Hook cuộn đã chạy %ld lần: bình thường với phiên dài, nhưng nếu máy giật khi cuộn hãy báo lại"), (long)gACGScrollSetCount]];

    // ── Lọc danh sách ──
    BOOL anyFilter = [kPrefs boolForKey:kHideShortsShelfKey] || [kPrefs boolForKey:kHideGamesKey] || [kPrefs boolForKey:kHideAIKey] || [kPrefs boolForKey:kHideLiveKey] || [kPrefs boolForKey:kHideCommunityKey] || [kPrefs boolForKey:kHideMixesKey];
    if (anyFilter && gFeedCellsSeen > 120 && gDropShelf + gDropPost + gDropMix + gDropGame + gDropBanner + gDropLive == 0)
        [warn addObject:AutoACT(@"Đã duyệt nhiều ô nhưng bộ lọc chưa bỏ mục nào: có thể YouTube đổi cấu trúc danh sách hoặc không có mục nào khớp")];
    if ([kPrefs boolForKey:kHideGamesKey] && gFeedCellsSeen > 120 && gDropGame == 0) [info addObject:AutoACT(@"Ẩn game bật nhưng chưa bỏ game nào: bình thường nếu Trang chủ chưa có hàng game")];

    // ── Chặn quảng cáo ──
    {
        NSString *adReport = AutoACAdBlockReport();
        NSUInteger missing = 0, notAttached = 0;
        for (NSString *line in [adReport componentsSeparatedByString:@"\n"]) {
            if ([line containsString:AutoACT(@"không có hàm")]) missing++;
            if ([line containsString:AutoACT(@"chưa gắn")]) notAttached++;
        }
        if (notAttached > 0) [err addObject:[NSString stringWithFormat:AutoACT(@"%lu hook quảng cáo gắn lỗi: quảng cáo có thể lọt qua"), (unsigned long)notAttached]];
        if (missing > 0) [info addObject:[NSString stringWithFormat:AutoACT(@"%lu hook quảng cáo không có hàm trong bản YouTube này: bình thường nếu quảng cáo vẫn bị chặn"), (unsigned long)missing]];
    }

    // ── Shorts ──
    if (AutoACShortsMode() == AutoACShortsModeStop && gAdvSeen > 3 && gAdvBlocked == 0)
        [warn addObject:AutoACT(@"Chế độ Không cuộn Short đang bật nhưng chưa chặn được lần tự cuộn nào: hook chặn có thể không khớp bản YouTube này")];

    // ── Trình phát ──
    if (gBottomBars.count > 0 && gLayoutsSeen.length && ![gLayoutsSeen containsString:@"3"])
        [warn addObject:AutoACT(@"Chưa gặp layout thanh dưới = 3: hàng nút Overlay dưới có thể đặt sai chỗ khi toàn màn hình (liên quan lỗi chồng lấn)")];
    if (gPlayPauseDiag.length) {
        NSRange r = [gPlayPauseDiag rangeOfString:@"đứng "];   // gPlayPauseDiag không qua AutoACT nên khoá cố định
        if (r.location != NSNotFound) {
            double stalled = [[gPlayPauseDiag substringFromIndex:NSMaxRange(r)] doubleValue];
            if (stalled > 5.0) [warn addObject:[NSString stringWithFormat:AutoACT(@"Video đứng hình %.1f giây: kiểm tra mạng, hoặc trạng thái 'đang tải' chưa được phát hiện"), stalled]];
        }
    }

    // ── Bộ nhớ ──
    if (gStorageReport.length) {
        double mb = [[gStorageReport stringByReplacingOccurrencesOfString:@"," withString:@"."] doubleValue];   // dòng đầu: "394,8 MB  (tổng / total)"
        BOOL autoClear = [kPrefs objectForKey:kAutoClearCacheKey] ? [kPrefs boolForKey:kAutoClearCacheKey] : YES;
        if (mb > 600) [warn addObject:[NSString stringWithFormat:AutoACT(@"Dung lượng app %.0f MB, lớn: vào Bộ nhớ để dọn cache"), mb]];
        if (mb > 400 && !autoClear) [info addObject:AutoACT(@"Dự đoán: tự dọn cache đang tắt, dung lượng sẽ còn tăng")];
    }

    // ── Nhật ký: vòng lặp ──
    // Dòng lặp: chỉ tính khi cùng nội dung xuất hiện từ 4 lần trong vòng 3 giây (dock ẩn/hiện cách nhau vài phút là bình thường)
    {
        NSMutableDictionary<NSString *, NSMutableArray<NSNumber *> *> *times = [NSMutableDictionary dictionary];
        for (NSString *e in events) {
            if (e.length < 10 || [e containsString:@"▶"]) continue;   // dòng thao tác (▶) không gộp nên không phải dấu hiệu vòng lặp
            NSArray<NSString *> *hms = [[e substringToIndex:8] componentsSeparatedByString:@":"];
            if (hms.count != 3) continue;
            double sec = hms[0].doubleValue * 3600 + hms[1].doubleValue * 60 + hms[2].doubleValue;
            NSString *body = [e substringFromIndex:9];
            if (!times[body]) times[body] = [NSMutableArray array];
            [times[body] addObject:@(sec)];
        }
        for (NSString *body in times) {
            NSArray<NSNumber *> *ts = times[body];
            for (NSUInteger i = 0; i + 3 < ts.count; i++) {
                if (ts[i + 3].doubleValue - ts[i].doubleValue <= 3.0) {
                    [warn addObject:[NSString stringWithFormat:AutoACT(@"Dòng lặp ≥4 lần trong 3 giây (nghi vòng lặp bố cục): %@"), body]];
                    break;
                }
            }
        }
    }

    NSMutableString *out = [NSMutableString string];
    for (NSString *s in err) [out appendFormat:@"✖ %@\n", s];
    for (NSString *s in warn) [out appendFormat:@"⚠ %@\n", s];
    for (NSString *s in info) [out appendFormat:@"ℹ %@\n", s];
    if (out.length == 0) [out appendString:AutoACT(@"Không phát hiện bất thường trong các số liệu đang có.\n")];
    [out appendString:AutoACT(@"(Chỉ phát hiện từ số liệu của trang này; lỗi hiển thị cần ảnh chụp kèm theo.)\n")];
    return out;
}

static NSString *AutoACDiagnosticsText(void) {
    UIDevice *d = UIDevice.currentDevice;
    NSArray<NSString *> *events;
    events = AutoACLogSnapshot(nil, 0);   // mọi nhóm, trộn theo thời gian
    NSMutableString *t = [NSMutableString string];
    [t appendFormat:@"AutoAC %@ - (YouTube %@)\n", kCurrentBuildID, AutoACYouTubeVersion().length ? AutoACYouTubeVersion() : @"?"];

    // 0 · Phát hiện và dự đoán (đọc trước)
    [t appendString:AutoACDiagBanner(@"0", AutoACT(@"PHÁT HIỆN & DỰ ĐOÁN"))];
    [t appendString:AutoACDiagFindings(events)];

    // 1 · Môi trường và lần chạy trước
    [t appendString:AutoACDiagBanner(@"1", AutoACT(@"MÔI TRƯỜNG"))];
    [t appendFormat:AutoACT(@"bản %@ · iOS %@ · %@\n"), kCurrentBuildID, d.systemVersion, d.model];
    [t appendString:@"mã: lọc-AI-theo-tab + ngân-sách-50ms · lấy-mẫu-ngăn-xếp · kính-1-dải/vòng · hub-không-tint\n"];
    [t appendFormat:AutoACT(@"an toàn mức %ld · kính lỏng %@\n"), (long)gSafeLevel, AutoACGlassAvailable() ? AutoACT(@"có") : AutoACT(@"không")];
    { UIWindow *w = AutoACKeyWindow(); if (w) [t appendFormat:AutoACT(@"cửa sổ %.0f×%.0f · vùng an toàn T%.0f D%.0f Tr%.0f Ph%.0f\n"), w.bounds.size.width, w.bounds.size.height, w.safeAreaInsets.top, w.safeAreaInsets.bottom, w.safeAreaInsets.left, w.safeAreaInsets.right]; }
    [t appendFormat:@"%@\n", gPrevRunNote ?: AutoACT(@"lần chạy trước: không rõ")];
    NSString *keptCrash = nil;   // crash của lần chạy cũ hơn, đã được lưu riêng
    if (![gPreviousTrace containsString:@"CRASH"]) {
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        keptCrash = [NSString stringWithContentsOfFile:[docs stringByAppendingPathComponent:@"AutoAC_lastcrash.log"] encoding:NSUTF8StringEncoding error:nil];
        if (keptCrash.length > 2600) keptCrash = [keptCrash substringToIndex:2600];
    }
    if (keptCrash.length > 0) {
        [t appendFormat:AutoACT(@"[Nhật ký crash gần nhất (lần chạy trước đó)]\n%@\n"), keptCrash];
        NSRange built = [keptCrash rangeOfString:@"start v"];
        if (built.location != NSNotFound) {
            NSString *rest = [keptCrash substringFromIndex:NSMaxRange(built)];
            NSString *ver = [[rest componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] firstObject];
            if (ver.length > 0 && ![ver isEqualToString:kCurrentBuildID]) {
                [t appendFormat:AutoACT(@"(crash cũ của bản %@; bản đang chạy là %@ và chưa ghi crash mới)\n"), ver, kCurrentBuildID];
            }
        }
    }
    if ([gPreviousTrace containsString:@"CRASH"]) {
        // lấy từ dòng "CRASH" cuối cùng trở đi: những dòng đầu của ngăn xếp mới cho biết hàm gây lỗi (không cắt từ đuôi)
        NSRange crashAt = [gPreviousTrace rangeOfString:@"CRASH" options:NSBackwardsSearch];
        NSString *lg = crashAt.location != NSNotFound ? [gPreviousTrace substringFromIndex:crashAt.location] : gPreviousTrace;
        if (lg.length > 2600) lg = [lg substringToIndex:2600];
        [t appendFormat:AutoACT(@"[Nhật ký crash]\n%@\n"), lg];
    }

    // 2 · Cấu hình AutoAC: mọi công tắc đã chỉnh (chưa chỉnh = mặc định)
    [t appendString:AutoACDiagBanner(@"2", AutoACT(@"CẤU HÌNH AUTOAC"))];
    {
        NSMutableArray<NSString *> *set = [NSMutableArray array];
        for (NSString *k in AutoACAllPrefKeys()) {
            if ([k hasPrefix:@"kCollapsed."]) continue;
            id v = [kPrefs objectForKey:k];
            if (v == nil) continue;
            NSString *text = [v isKindOfClass:NSNumber.class] ? ([v isKindOfClass:NSNumber.class] && strcmp([v objCType], "c") == 0 ? ([v boolValue] ? @"bật" : @"tắt") : [v stringValue]) : [v description];
            [set addObject:[NSString stringWithFormat:@"%@=%@", k, text]];
        }
        [set sortUsingSelector:@selector(compare:)];
        [t appendFormat:AutoACT(@"đã chỉnh %lu mục: %@\n"), (unsigned long)set.count, set.count ? [set componentsJoinedByString:@" · "] : @"-"];
        [t appendFormat:AutoACT(@"nút tải phủ %@ · nút icon tải %@ · tốc độ %@ · PiP %@\n"),
            [kPrefs boolForKey:kPlayerButtonKey] ? AutoACT(@"bật") : AutoACT(@"tắt"), [kPrefs boolForKey:kPlayerFloatKey] ? AutoACT(@"bật") : AutoACT(@"tắt"),
            [kPrefs boolForKey:kPlayerSpeedBtnKey] ? AutoACT(@"bật") : AutoACT(@"tắt"), [kPrefs boolForKey:kPlayerPiPKey] ? AutoACT(@"bật") : AutoACT(@"tắt")];
    }

    // 3 · Chặn quảng cáo và phát nền
    [t appendString:AutoACDiagBanner(@"3", AutoACT(@"CHẶN QUẢNG CÁO"))];
    [t appendString:AutoACAdBlockReport()];

    // 4 · Trang chủ / danh sách: lọc nội dung
    [t appendString:AutoACDiagBanner(@"4", AutoACT(@"LỌC DANH SÁCH"))];
    [t appendFormat:AutoACT(@"[Lọc danh sách] tab hiện tại %@ · %@\n"), gListTabIdent.length ? gListTabIdent : @"?",
        gListFilterAllowed ? AutoACT(@"đang lọc") : (gListTabIdent.length ? AutoACT(@"không lọc (chỉ lọc ở Trang chủ)") : AutoACT(@"không lọc (chưa đọc được tab)"))];
    [t appendFormat:AutoACT(@"[Lọc danh sách] bỏ hàng Short %ld · bài đăng %ld · Mix %ld · game %ld · thẻ Premium %ld · video trực tiếp %ld\n"), (long)gDropShelf, (long)gDropPost, (long)gDropMix, (long)gDropGame, (long)gDropBanner, (long)gDropLive];
    [t appendFormat:AutoACT(@"[Lọc danh sách] ô đã duyệt %ld · Ẩn video Short %@\n"), (long)gFeedCellsSeen, [kPrefs boolForKey:kHideShortsShelfKey] ? AutoACT(@"bật") : AutoACT(@"tắt")];
    if (gPremiumSeen.count) [t appendFormat:AutoACT(@"[Thẻ Premium/Music/Short đã thấy] %@\n"), [gPremiumSeen.array componentsJoinedByString:@" | "]];
    if (gFilterNotes.count) [t appendFormat:AutoACT(@"[Lọc danh sách] ghi chú: %@\n"), [gFilterNotes.array componentsJoinedByString:@" | "]];

    // 5 · Trình phát (video thường)
    [t appendString:AutoACDiagBanner(@"5", AutoACT(@"TRÌNH PHÁT"))];
    {
        NSArray<NSString *> *top = nil, *bottom = nil, *off = nil;
        AutoACOverlayLayout(&top, &bottom, &off);
        [t appendFormat:AutoACT(@"[Overlay] hàng trên: %@ · hàng dưới: %@ · tắt: %@ · bước %.0f\n"), AutoACOverlayNames(top), AutoACOverlayNames(bottom), AutoACOverlayNames(off), gAutoACToolStep];
        {   // Thanh tương tác / Menu tương tác: thực tế so với bảng demo
            NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
            id on = [ud objectForKey:@"AAB.Preference.BarsEnabled"];
            NSArray *seenFS = [ud arrayForKey:@"AAB.State.FullscreenSeen"], *seenAB = [ud arrayForKey:@"AAB.State.ActionBarSeen"];
            NSMutableArray *hiddenNames = [NSMutableArray array];
            for (NSString *n in @[@"Like", @"Dislike", @"Comments", @"Save", @"Share", @"Ask", @"LiveChat", @"Report", @"Remix", @"Thanks"])
                if ([ud boolForKey:[NSString stringWithFormat:@"AAB.Preference.Fullscreen.%@Hidden", n]]) [hiddenNames addObject:n];
            NSString *fsHidden = [hiddenNames componentsJoinedByString:@","];
            NSArray *drawn = AABFullscreenBarNames ? AABFullscreenBarNames() : nil;
            [t appendFormat:AutoACT(@"[Thanh tương tác] công tắc tổng %@ · nút thực tế (toàn màn hình): %@ · vừa vẽ: %@ · thứ tự đã lưu: %@ · ẩn: %@ · trong menu: %@\n"),
                (on ? [on boolValue] : YES) ? AutoACT(@"bật") : AutoACT(@"tắt"),
                [seenFS componentsJoinedByString:@","] ?: @"-", [drawn componentsJoinedByString:@","] ?: @"-",
                [[ud arrayForKey:@"AAB.Preference.Fullscreen.Order"] componentsJoinedByString:@","] ?: @"-",
                fsHidden.length ? fsHidden : @"-",
                [[ud arrayForKey:@"AAB.Preference.Fullscreen.InMenu"] componentsJoinedByString:@","] ?: @"-"];
            [t appendFormat:AutoACT(@"[Menu tương tác] nút thực tế (dưới video): %@ · thứ tự đã lưu: %@\n"),
                [seenAB componentsJoinedByString:@","] ?: @"-", [[ud arrayForKey:@"AAB.Preference.ActionBar.Order"] componentsJoinedByString:@","] ?: @"-"];
            if (AABWatchBarSummary && AABWatchBarSummary().length) [t appendFormat:@"[Menu tương tác] %@\n", AABWatchBarSummary()];
        }
    }
    [t appendFormat:AutoACT(@"tốc độ đã chọn %g\n"), [kPrefs doubleForKey:@"kAutoACLastPickedRate"]];
    if (gPlayerTopInfo.length) [t appendFormat:AutoACT(@"\n[Nút gốc hàng trên trình phát]\n%@\n"), gPlayerTopInfo];
    if (gPlayPauseDiag.length) [t appendFormat:AutoACT(@"\n[Nút Phát/Dừng]\n%@\n"), gPlayPauseDiag];
    if ([kPrefs boolForKey:kDiagKey] && gBottomBars.count > 0) {   // vùng vuốt ở chân trình phát: khung / biến đổi của peekableView và các view con (tìm nguyên nhân chồng lấn)
        NSMutableString *peekInfo = [NSMutableString string];
        for (UIView *bar in gBottomBars.allObjects) {
            if (!bar.window) continue;
            NSInteger layout = [bar respondsToSelector:NSSelectorFromString(@"layout")] ? ((NSInteger (*)(id, SEL))objc_msgSend)(bar, NSSelectorFromString(@"layout")) : -1;
            UIView *peek = AutoACGetter(bar, @"peekableView");
            [peekInfo appendFormat:@"bar %@ layout=%ld khung=%@ alpha=%.2f\n", NSStringFromClass(bar.class), (long)layout, NSStringFromCGRect(bar.frame), bar.alpha];
            if (![peek isKindOfClass:UIView.class]) { [peekInfo appendString:@"  (không có peekableView)\n"]; continue; }
            [peekInfo appendFormat:@"  peek %@ khung=%@ tx,ty=%.0f,%.0f alpha=%.2f clip=%d\n", NSStringFromClass(peek.class), NSStringFromCGRect(peek.frame), peek.transform.tx, peek.transform.ty, peek.alpha, peek.clipsToBounds];
            NSUInteger shown = 0;
            for (UIView *sub in peek.subviews) {
                if (shown++ >= 14) break;
                BOOL ours = [sub isKindOfClass:UIButton.class] && [sub.accessibilityLabel isEqualToString:@"AutoAC"];
                [peekInfo appendFormat:@"    %@%@ %@ a%.2f%@\n", ours ? @"[AutoAC] " : @"", NSStringFromClass(sub.class), NSStringFromCGRect(sub.frame), sub.alpha, sub.hidden ? @" HIDDEN" : @""];
            }
        }
        if (peekInfo.length) [t appendFormat:AutoACT(@"\n[Vùng vuốt chân trình phát]\n%@"), peekInfo];
    }
    if ([kPrefs boolForKey:kDiagKey] && gBottomBars.count > 0) {
        for (UIView *bar in gBottomBars.allObjects) {
            if (!bar.window) continue;
            NSMutableArray<NSString *> *lines = [NSMutableArray array];
            AutoACDumpTree(bar, bar, 0, 3, lines);
            UIView *top = bar.superview;   // lớp cha của thanh: có thể chứa thanh tiến độ cạnh thanh dưới
            NSMutableArray<NSString *> *plines = [NSMutableArray array];
            if (top) AutoACDumpTree(top, top, 0, 2, plines);
            [t appendFormat:@"\n[Cây thanh dưới %@ {{%.0f,%.0f},{%.0f,%.0f}}]\n%@\n[Cây lớp cha %@]\n%@\n", NSStringFromClass(bar.class),
                bar.frame.origin.x, bar.frame.origin.y, bar.frame.size.width, bar.frame.size.height, [lines componentsJoinedByString:@"\n"],
                top ? NSStringFromClass(top.class) : @"-", [plines componentsJoinedByString:@"\n"]];
            break;
        }
    }
    if ([kPrefs boolForKey:kDiagKey] && gAutoACTitleDiag.length) [t appendFormat:@"\n[Cây trình phát ngang — không tìm thấy tên video]\n%@\n", gAutoACTitleDiag];
    if ([kPrefs boolForKey:kDiagKey] && gLayoutsSeen.length) [t appendFormat:AutoACT(@"\n[Layout thanh dưới đã gặp] %@\n"), [gLayoutsSeen stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
    if ([kPrefs boolForKey:kDiagKey] && gFullscreenSnap.length) [t appendFormat:AutoACT(@"\n[Chân trình phát lúc toàn màn hình]\n%@"), gFullscreenSnap];

    // 6 · Shorts
    [t appendString:AutoACDiagBanner(@"6", AutoACT(@"SHORTS"))];
    [t appendFormat:@"[Chặn PiP Short] công tắc %@ · đang chặn %@ · chốt rời app %@ · bộ điều khiển %lu · chặn start %ld · ép cờ %ld · chặn hàm YouTube %ld\n[Chặn PiP Short] hàm YouTube đã gắn: %@\n",
        [kPrefs boolForKey:kNoShortsPiPKey] ? @"bật" : @"tắt", AutoACShortsPiPBlocked() ? @"có" : @"không", gPiPResignLatch ? @"có" : @"không",
        (unsigned long)AutoACPiPTrackedCount(), (long)gPiPBlockedStarts, (long)gPiPFlagForced, (long)gPiPYTBlocked, gPiPYTHooked ?: @"(chưa gắn)"];
    [t appendFormat:AutoACT(@"ẩn nút lưu Shorts %@ · chế độ nút lặp/cuộn %ld\n"), [kPrefs boolForKey:kShortsSaveKey] ? AutoACT(@"bật") : AutoACT(@"tắt"), (long)AutoACShortsMode()];
    [t appendFormat:@"[Shorts] advance seen %ld (blocked %ld) · last: %@ · noloop armed %ld\n",
        (long)gAdvSeen, (long)gAdvBlocked, gAdvLast ?: @"-", (long)gAdvTickArmed];
    if (gReelSeen.count) [t appendFormat:AutoACT(@"\n[Shorts] nút cột phải:\n%@\n"), [gReelSeen.array componentsJoinedByString:@"\n"]];
    if (gOverlaySeen.count) [t appendFormat:@"\n[%@]\n%@\n", AutoACT(@"Mã lớp phủ Shorts"), [gOverlaySeen.array componentsJoinedByString:@"\n"]];

    // 7 · Thanh tab, dock và kính lỏng
    [t appendString:AutoACDiagBanner(@"7", AutoACT(@"THANH TAB & DOCK"))];
    [t appendFormat:AutoACT(@"[Tab] hook %@ · đã nhận %ld tab, hiện %ld\n%@\n"), gACGTabHooked ? AutoACT(@"đã gắn") : AutoACT(@"chưa gắn"),
        (long)gACGTabSeen, (long)gACGTabShown, ACGDiagnosticsLine()];
    if (gACGIconColorDiag.length) [t appendFormat:AutoACT(@"[Màu icon tab] %@\n"), gACGIconColorDiag];
    [t appendString:AutoACExtraTabReport()];
    [t appendString:AutoACDockReport()];
    [t appendFormat:AutoACT(@"kính lỏng iOS 26: %@ · hook kính: %@\n"), ACGLiquidGlassAvailable() ? AutoACT(@"có") : AutoACT(@"không"), gACGGlassHooked ? AutoACT(@"đã gắn") : AutoACT(@"chưa gắn")];

    // 8 · Bộ nhớ
    [t appendString:AutoACDiagBanner(@"8", AutoACT(@"BỘ NHỚ & CACHE"))];
    [t appendFormat:AutoACT(@"[Dung lượng] mục lớn nhất:\n%@"), gStorageReport ?: AutoACT(@"đang tính…\n")];

    // 8b · Kính lỏng (tổng hợp từng vùng) và thao tác màn hình gần nhất
    [t appendString:AutoACDiagBanner(@"B", AutoACT(@"KÍNH LỎNG & THAO TÁC"))];
    [t appendFormat:AutoACT(@"kính lỏng iOS 26: %@ · công tắc kính: %@ · mức nhật ký: %@\n"), ACGLiquidGlassAvailable() ? @"có" : @"không",
        [kPrefs boolForKey:kGlassTopKey] ? @"bật" : @"tắt", AutoACLogLevel() >= 2 ? @"chi tiết" : @"tắt"];
    NSString *registry = AutoACGlassRegistryText();
    [t appendFormat:@"[Trạng thái kính theo vùng]\n%@", registry.length ? registry : AutoACT(@"  (chưa có vùng nào áp kính)\n")];
    NSArray<NSString *> *glassLines = AutoACLogSnapshot(@"kính", 40);
    [t appendFormat:@"[Kính — %lu dòng gần nhất]\n%@\n", (unsigned long)glassLines.count, glassLines.count ? [glassLines componentsJoinedByString:@"\n"] : AutoACT(@"(chưa có)")];
    NSArray<NSString *> *touchLines = AutoACLogSnapshot(@"thao tác", 50);
    [t appendFormat:@"[Thao tác trên màn hình — %lu dòng gần nhất]\n%@\n", (unsigned long)touchLines.count, touchLines.count ? [touchLines componentsJoinedByString:@"\n"] : AutoACT(@"(chưa có)")];

    // 9 · Nhật ký
    [t appendString:AutoACDiagBanner(@"9", AutoACT(@"NHẬT KÝ HOẠT ĐỘNG"))];
    [t appendFormat:AutoACT(@"[Nhật ký hoạt động — %lu dòng gần nhất]\n%@\n"), (unsigned long)events.count, events.count ? [events componentsJoinedByString:@"\n"] : AutoACT(@"(chưa có sự kiện nào)")];
    return t;
}

// Nhấn giữ trong khối tải: nút huỷ → hỏi rồi huỷ toàn bộ (lượt đang tải + hàng chờ + đợt danh sách phát);
// tên video đang tải / mỗi dòng trong hàng chờ → mở ngay video đó trong app YouTube.
static const char kAutoACDLRowVidKey = 0;

@implementation AutoACDLPress
+ (instancetype)shared { static AutoACDLPress *i; static dispatch_once_t o; dispatch_once(&o, ^{ i = [AutoACDLPress new]; }); return i; }

- (void)cancelAll:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (!gDownloading && gDLQueueIDs.count == 0) return;   // không có gì để huỷ
    // Không có hàng chờ/đợt playlist nào để mất → giữ cũng chỉ làm đúng việc tap đã làm (huỷ mục đang tải),
    // nên thực hiện luôn, không hỏi: hỏi xác nhận chỉ khi giữ thực sự KHÁC tap (tức khi có gì đó sẽ bị xoá thêm).
    if (gDLQueueIDs.count == 0) {
        gDLCancelled = YES; gDLPaused = NO;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
        return;
    }
    [[UIImpactFeedbackGenerator new] impactOccurred];
    UIViewController *top = AutoACTopViewController();
    NSUInteger queued = gDLQueueIDs.count;
    if (!top) { AutoACCancelAllDownloads(); return; }
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:AutoACT(@"Huỷ toàn bộ tải xuống?")
        message:[NSString stringWithFormat:AutoACT(@"Khác với nhấn thường (chỉ huỷ mục đang tải rồi tự chuyển sang mục kế tiếp), giữ sẽ huỷ LUÔN %lu mục trong hàng chờ, kể cả đợt tải cả danh sách phát, và không tự tiếp tục khi mở lại app."), (unsigned long)queued]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:AutoACT(@"Không") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:AutoACT(@"Huỷ toàn bộ") style:UIAlertActionStyleDestructive
        handler:^(UIAlertAction *a) { AutoACCancelAllDownloads(); }]];
    [top presentViewController:alert animated:YES completion:nil];
}

- (void)openCurrent:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *vid = AutoACCurrentDownloadVideoID();
    if (vid.length == 0) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Không rõ video đang tải"), @"", 2.0); return; }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    AutoACQueueOpen(vid);
}

- (void)openRow:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *vid = objc_getAssociatedObject(g.view, &kAutoACDLRowVidKey);
    if (vid.length == 0) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    AutoACQueueOpen(vid);
}
@end

static UIStackView *AutoACBuildInfoPage(NSArray<AutoACItem *> *items) {
    UIStackView *page = [[UIStackView alloc] init];
    page.axis = UILayoutConstraintAxisVertical;
    page.translatesAutoresizingMaskIntoConstraints = NO;
    page.layoutMarginsRelativeArrangement = YES;
    page.layoutMargins = UIEdgeInsetsMake(2, 16, 8, 14);

    NSMutableParagraphStyle *tight = [[NSMutableParagraphStyle alloc] init];
    tight.paragraphSpacing = 3;
    NSMutableParagraphStyle *headPara = [[NSMutableParagraphStyle alloc] init];
    headPara.paragraphSpacingBefore = 16;
    headPara.paragraphSpacing = 4;
    NSMutableParagraphStyle *headFirst = [headPara mutableCopy];   // tiêu đề đầu tiên: không cách trên
    headFirst.paragraphSpacingBefore = 8;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
    void (^add)(NSString *, UIFont *, UIColor *, NSParagraphStyle *) = ^(NSString *str, UIFont *font, UIColor *color, NSParagraphStyle *para) {
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:str attributes:@{
            NSFontAttributeName: font, NSForegroundColorAttributeName: color, NSParagraphStyleAttributeName: para}]];
    };
    add(AutoACT(@"TÁC GIẢ\n"), [UIFont systemFontOfSize:12 weight:UIFontWeightBold], UIColor.systemBlueColor, headFirst);
    add(@"GitHub\n", [UIFont systemFontOfSize:13.5], UIColor.labelColor, tight);
    add(AutoACT(@"Tùy chỉnh YouTube\n"), [UIFont systemFontOfSize:13.5], UIColor.labelColor, tight);

    add(AutoACT(@"MÃ NGUỒN THAM KHẢO\n"), [UIFont systemFontOfSize:12 weight:UIFontWeightBold], UIColor.systemBlueColor, headPara);
    NSString *src = AutoACT(@"• Ghi công: YouTube X, NoYTPremium, Sideloading, IAmYouTube của PoomSmart, dữ liệu SponsorBlock (sponsor.ajay.app)\n");
    NSString *up = TWEAK_UPSTREAM_INFO;
    if (TWEAK_UPSTREAM_COUNT > 0 && up.length > 0) src = [src stringByAppendingFormat:AutoACT(@"• Đã tích hợp: %@\n"), up];
    add(src, [UIFont systemFontOfSize:13.5], UIColor.labelColor, tight);

    // CHỨC NĂNG CHÍNH: tiêu đề bấm để thu gọn / mở rộng (mặc định thu gọn), nội dung ở nhãn riêng
    NSMutableAttributedString *featText = [[NSMutableAttributedString alloc] init];
    void (^addFeat)(NSString *, UIFont *, UIColor *, NSParagraphStyle *) = ^(NSString *str, UIFont *font, UIColor *color, NSParagraphStyle *para) {
        [featText appendAttributedString:[[NSAttributedString alloc] initWithString:str attributes:@{
            NSFontAttributeName: font, NSForegroundColorAttributeName: color, NSParagraphStyleAttributeName: para}]];
    };
    // Xếp A-Z theo tên nhóm
    NSArray<NSArray<NSString *> *> *mainFeatures = @[
        @[AutoACCategoryDisplayName(AutoACT(@"Quảng cáo")), AutoACT(@"chặn quảng cáo, ẩn popup Premium, SponsorBlock")],
        @[AutoACT(@"Chung"), AutoACT(@"thanh tab Glass, thêm và sắp xếp tab, ẩn hiệu ứng mở, bài đăng, Mix, Short ở trang chủ")],
        @[AutoACCategoryDisplayName(AutoACT(@"Trình phát")), AutoACT(@"tốc độ, PiP, tự thử lại khi lỗi, tắt tự động phát")],
        @[@"Shorts", AutoACT(@"ẩn nút Thích, bình luận, chia sẻ, lưu, Remix, âm thanh, thẻ tạm dừng")],
        @[AutoACT(@"Tải xuống"), AutoACT(@"video, âm thanh, ảnh bìa, ảnh bài đăng, sao chép và dịch bình luận")],
        @[AutoACCategoryDisplayName(AutoACT(@"Bộ nhớ")), AutoACT(@"tự dọn cache khi thoát app")],
    ];
    for (NSArray<NSString *> *f in mainFeatures) {
        addFeat([NSString stringWithFormat:@"%@  ", f[0]], [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold], UIColor.labelColor, tight);
        addFeat([f[1] stringByAppendingString:@"\n"], [UIFont systemFontOfSize:13.5], UIColor.secondaryLabelColor, tight);
    }

    UILabel *infoTitle = AutoACLabel(AutoACT(@"Thông tin"), 17, UIFontWeightBold, UIColor.labelColor);

    // ── Nút "Cập nhật" nhỏ, chỉ chữ, nền kính lỏng (viên thuốc), cùng hàng và đối diện tiêu đề "Thông tin" ──
    UIButton *updateBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [updateBtn setTitle:AutoACT(@"Cập nhật") forState:UIControlStateNormal];
    updateBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    updateBtn.tintColor = UIColor.labelColor;
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(4, 12, 4, 12);
        updateBtn.configuration = cfg;
    } else {
        updateBtn.contentEdgeInsets = UIEdgeInsetsMake(4, 12, 4, 12);
    }
    [updateBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { AutoACCheckForUpdate(); }]
        forControlEvents:UIControlEventTouchUpInside];

    UIView *updatePill = [UIView new];
    updatePill.translatesAutoresizingMaskIntoConstraints = NO;
    UIVisualEffectView *updateGlass = AutoACMakeGlass(11);
    [updatePill addSubview:updateGlass];
    [NSLayoutConstraint activateConstraints:@[
        [updateGlass.topAnchor constraintEqualToAnchor:updatePill.topAnchor],
        [updateGlass.bottomAnchor constraintEqualToAnchor:updatePill.bottomAnchor],
        [updateGlass.leadingAnchor constraintEqualToAnchor:updatePill.leadingAnchor],
        [updateGlass.trailingAnchor constraintEqualToAnchor:updatePill.trailingAnchor],
    ]];
    updateBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [updatePill addSubview:updateBtn];
    [NSLayoutConstraint activateConstraints:@[
        [updateBtn.topAnchor constraintEqualToAnchor:updatePill.topAnchor],
        [updateBtn.bottomAnchor constraintEqualToAnchor:updatePill.bottomAnchor],
        [updateBtn.leadingAnchor constraintEqualToAnchor:updatePill.leadingAnchor],
        [updateBtn.trailingAnchor constraintEqualToAnchor:updatePill.trailingAnchor],
    ]];
    [updatePill.heightAnchor constraintEqualToConstant:22].active = YES;
    [updatePill setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIView *infoTitleSpacer = [UIView new];
    [infoTitleSpacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];   // co giãn, đẩy nút sang hẳn phía đối diện
    UIStackView *infoTitleRow = [[UIStackView alloc] initWithArrangedSubviews:@[infoTitle, infoTitleSpacer, updatePill]];
    infoTitleRow.axis = UILayoutConstraintAxisHorizontal;
    infoTitleRow.alignment = UIStackViewAlignmentCenter;
    infoTitleRow.spacing = 8;
    [page addArrangedSubview:infoTitleRow];

    // ── Thanh trạng thái tải: chỉ hiện khi đang tải, tải xong tự biến mất ──
    UIButton *(^pill)(UIColor *, BOOL) = ^UIButton *(UIColor *tint, BOOL tappable) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        b.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        b.tintColor = tint;
        b.backgroundColor = [tint colorWithAlphaComponent:0.14];
        b.contentEdgeInsets = UIEdgeInsetsMake(5, 11, 5, 11);
        b.layer.cornerRadius = 14;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.userInteractionEnabled = tappable;
        [b.heightAnchor constraintEqualToConstant:30].active = YES;
        return b;
    };
    UIButton *dlLabel = pill(UIColor.labelColor, NO);
    UIButton *dlPercent = pill(UIColor.systemBlueColor, NO);
    UIButton *dlPause = pill(UIColor.systemBlueColor, YES);
    UIButton *dlCancel = pill(UIColor.systemRedColor, YES);
    UIView *spacer = [[UIView alloc] init];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *dlHead = [[UIStackView alloc] initWithArrangedSubviews:@[dlLabel, dlPercent, dlPause, dlCancel]];
    dlHead.axis = UILayoutConstraintAxisHorizontal;
    dlHead.distribution = UIStackViewDistributionFillEqually;
    dlHead.spacing = 4;
    dlHead.alignment = UIStackViewAlignmentCenter;
    UIProgressView *dlBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    dlBar.progressTintColor = UIColor.systemBlueColor;
    UIButton *dlName = pill(UIColor.secondaryLabelColor, NO);
    dlName.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    // Hàng đợi: thẻ tự co giãn theo số dòng (trước đây dùng nút cao cố định 30pt nên chữ tràn ra đè lên mục bên dưới)
    UIView *dlQueue = [[UIView alloc] init];
    dlQueue.backgroundColor = [UIColor.systemOrangeColor colorWithAlphaComponent:0.14];
    dlQueue.layer.cornerRadius = 14;
    dlQueue.layer.cornerCurve = kCACornerCurveContinuous;
    UIStackView *dlQueueRows = [[UIStackView alloc] init];
    dlQueueRows.axis = UILayoutConstraintAxisVertical;
    dlQueueRows.spacing = 3;
    dlQueueRows.translatesAutoresizingMaskIntoConstraints = NO;
    [dlQueue addSubview:dlQueueRows];
    [NSLayoutConstraint activateConstraints:@[
        [dlQueueRows.topAnchor constraintEqualToAnchor:dlQueue.topAnchor constant:8],
        [dlQueueRows.bottomAnchor constraintEqualToAnchor:dlQueue.bottomAnchor constant:-8],
        [dlQueueRows.leadingAnchor constraintEqualToAnchor:dlQueue.leadingAnchor constant:12],
        [dlQueueRows.trailingAnchor constraintEqualToAnchor:dlQueue.trailingAnchor constant:-12]]];
    __block NSString *dlQueueSignature = nil;
    UIStackView *dlBox = [[UIStackView alloc] initWithArrangedSubviews:@[dlHead, dlBar, dlName, dlQueue]];
    dlBox.axis = UILayoutConstraintAxisVertical;
    dlBox.spacing = 8;
    dlBox.layoutMarginsRelativeArrangement = YES;
    dlBox.layoutMargins = UIEdgeInsetsMake(6, 0, 2, 0);
    dlBox.hidden = !(gDownloading || gDLQueue.count > 0);
    // Nhãn mục + đường kẻ trên/dưới: khối tải không còn dính vào tiêu đề «Thông tin» và nội dung liền kề
    UILabel *dlTitle = AutoACLabel(AutoACT(@"TẢI XUỐNG · ĐANG CHẠY / HÀNG CHỜ"), 12, UIFontWeightBold, UIColor.systemBlueColor);
    [dlBox insertArrangedSubview:dlTitle atIndex:0];
    UIView *(^rule)(void) = ^UIView *{
        UIView *v = [[UIView alloc] init];
        v.backgroundColor = [UIColor.separatorColor colorWithAlphaComponent:0.9];
        [v.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
        return v;
    };
    UIView *ruleTop = rule(), *ruleBottom = rule();
    dlBox.layoutMargins = UIEdgeInsetsMake(10, 0, 10, 0);
    [dlBox insertArrangedSubview:ruleTop atIndex:0];
    [dlBox addArrangedSubview:ruleBottom];
    [page addArrangedSubview:dlBox];
    [page setCustomSpacing:6 afterView:infoTitle];
    [page setCustomSpacing:12 afterView:dlBox];
    UIImageSymbolConfiguration *dlCfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    void (^dlRefresh)(void) = ^{
        BOOL mux = [gDLLabel isEqualToString:AutoACT(@"Đang ghép tệp")];
        NSString *stateIcon = gDLPaused ? @"pause.circle.fill" : (mux ? @"film.stack.fill" : ([gDLLabel containsString:AutoACT(@"âm thanh")] ? @"waveform.circle.fill" : @"arrow.down.circle.fill"));
        [dlLabel setImage:[UIImage systemImageNamed:stateIcon withConfiguration:dlCfg] forState:UIControlStateNormal];
        [dlLabel setTitle:nil forState:UIControlStateNormal];
        [dlPercent setTitle:[NSString stringWithFormat:@"%d%%", (int)round(MIN(MAX(gDLFraction, 0), 1) * 100)] forState:UIControlStateNormal];
        dlBar.progress = (float)MIN(MAX(gDLFraction, 0), 1);
        [dlName setImage:[UIImage systemImageNamed:@"doc.fill" withConfiguration:dlCfg] forState:UIControlStateNormal];
        NSString *batchPrefix = gDLBatchTotal > 1 ? [NSString stringWithFormat:@"[%ld/%ld] ", (long)MIN(gDLBatchDone + gDLBatchFail + 1, gDLBatchTotal), (long)gDLBatchTotal] : @"";   // vị trí trong đợt tải danh sách phát
        [dlName setTitle:gDLName.length ? [NSString stringWithFormat:@" %@%@", batchPrefix, gDLName] : @" —" forState:UIControlStateNormal];
        [dlPause setImage:[UIImage systemImageNamed:gDLPaused ? @"play.fill" : @"pause.fill" withConfiguration:dlCfg] forState:UIControlStateNormal];
        [dlPause setTitle:nil forState:UIControlStateNormal];
        [dlCancel setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:dlCfg] forState:UIControlStateNormal];
        [dlCancel setTitle:nil forState:UIControlStateNormal];
        dlPause.accessibilityLabel = gDLPaused ? AutoACT(@"Tiếp tục") : AutoACT(@"Tạm dừng");
        dlCancel.accessibilityLabel = AutoACT(@"Huỷ tải");
        dlCancel.accessibilityHint = gDLQueueIDs.count > 0 ? AutoACT(@"Giữ để huỷ cả hàng chờ") : nil;
        dlQueue.hidden = gDLQueueIDs.count == 0;
        if (gDLQueueIDs.count) {
            NSArray<NSString *> *head = [gDLQueueIDs subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)4, gDLQueueIDs.count))];
            NSString *signature = [NSString stringWithFormat:@"%lu|%@", (unsigned long)gDLQueueIDs.count, [head componentsJoinedByString:@","]];
            if (![signature isEqualToString:dlQueueSignature]) {   // chỉ dựng lại khi nội dung đổi, không dựng mỗi nhịp 0,5 giây
                dlQueueSignature = signature;
                for (UIView *v in [dlQueueRows.arrangedSubviews copy]) { [dlQueueRows removeArrangedSubview:v]; [v removeFromSuperview]; }
                UILabel *title = AutoACLabel([NSString stringWithFormat:@"%@ (%lu)", AutoACT(@"Hàng đợi"), (unsigned long)gDLQueueIDs.count], 12.5, UIFontWeightSemibold, UIColor.systemOrangeColor);
                [dlQueueRows addArrangedSubview:title];
                NSUInteger n = 1;
                for (NSString *vid in head) {
                    NSString *name = gDLBatchTitles[vid];
                    UILabel *row = AutoACLabel([NSString stringWithFormat:@"%lu. %@", (unsigned long)n++, name.length ? name : vid], 12, UIFontWeightRegular, UIColor.secondaryLabelColor);
                    row.numberOfLines = 1;
                    row.lineBreakMode = NSLineBreakByTruncatingTail;
                    // Nhấn giữ dòng hàng chờ → mở video đó ngay trong app YouTube
                    row.userInteractionEnabled = YES;
                    objc_setAssociatedObject(row, &kAutoACDLRowVidKey, vid, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    UILongPressGestureRecognizer *rowPress = [[UILongPressGestureRecognizer alloc]
                        initWithTarget:[AutoACDLPress shared] action:@selector(openRow:)];
                    rowPress.minimumPressDuration = 0.4;
                    [row addGestureRecognizer:rowPress];
                    [dlQueueRows addArrangedSubview:row];
                }
                if (gDLQueueIDs.count > head.count) {
                    UILabel *more = AutoACLabel([NSString stringWithFormat:AutoACT(@"+%lu video nữa"), (unsigned long)(gDLQueueIDs.count - head.count)], 12, UIFontWeightSemibold, UIColor.tertiaryLabelColor);
                    [dlQueueRows addArrangedSubview:more];
                }
                [dlQueue.window layoutIfNeeded];   // chiều cao thẻ đổi: bố trí lại để không đè lên mục Tác giả bên dưới
            }
        } else dlQueueSignature = nil;
        dlPause.enabled = !mux; dlCancel.enabled = !mux;
        dlPause.alpha = dlCancel.alpha = mux ? 0.4 : 1;
    };
    dlRefresh();
    [dlPause addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        gDLPaused = !gDLPaused;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        dlRefresh();
    }] forControlEvents:UIControlEventTouchUpInside];
    [dlCancel addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        gDLCancelled = YES; gDLPaused = NO;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
    }] forControlEvents:UIControlEventTouchUpInside];
    // Nhấn giữ nút huỷ → hỏi rồi huỷ TOÀN BỘ (lượt đang tải + hàng chờ + đợt tải danh sách phát)
    UILongPressGestureRecognizer *dlCancelPress = [[UILongPressGestureRecognizer alloc]
        initWithTarget:[AutoACDLPress shared] action:@selector(cancelAll:)];
    dlCancelPress.minimumPressDuration = 0.5;
    [dlCancel addGestureRecognizer:dlCancelPress];
    // Nhấn giữ tên video/tệp đang tải → mở ngay video đó trong app YouTube
    UILongPressGestureRecognizer *dlNamePress = [[UILongPressGestureRecognizer alloc]
        initWithTarget:[AutoACDLPress shared] action:@selector(openCurrent:)];
    dlNamePress.minimumPressDuration = 0.4;
    [dlName addGestureRecognizer:dlNamePress];
    __weak UIStackView *weakBox = dlBox;
    [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) {
        UIStackView *box = weakBox;
        if (!box) { [t invalidate]; return; }
        if (!box.window) return;   // trang chưa/không còn hiện: bỏ qua nhịp này, không tự huỷ bộ đếm (trước đây huỷ ngay nên thanh tải và hàng đợi không bao giờ cập nhật)
        BOOL show = gDownloading || gDLQueue.count > 0;
        if (show) dlRefresh();
        if (box.hidden == show) {
            box.hidden = !show;
            [box.window layoutIfNeeded];
        }
    }];

    // Mỗi đoạn kết thúc bằng "\n": đoạn cuối để lại một dòng trống thừa dưới nhãn. Cắt bỏ để các mục sát nhau gọn gàng.
    for (NSMutableAttributedString *as in @[text, featText]) {
        while (as.length > 0 && [as.string hasSuffix:@"\n"]) [as deleteCharactersInRange:NSMakeRange(as.length - 1, 1)];
    }
    UILabel *body = [[UILabel alloc] init];
    body.numberOfLines = 0;
    body.attributedText = text;
    body.translatesAutoresizingMaskIntoConstraints = NO;
    [body setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [page addArrangedSubview:body];

    // ── CHỨC NĂNG CHÍNH: thu gọn / mở rộng, mặc định thu gọn ──
    UILabel *featBody = [[UILabel alloc] init];
    featBody.numberOfLines = 0;
    featBody.attributedText = featText;
    featBody.translatesAutoresizingMaskIntoConstraints = NO;
    featBody.hidden = YES;
    featBody.alpha = 0;
    [featBody setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    UIButton *featToggle = [UIButton buttonWithType:UIButtonTypeSystem];
    [featToggle setTitle:AutoACT(@"CHỨC NĂNG CHÍNH") forState:UIControlStateNormal];
    featToggle.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    featToggle.tintColor = UIColor.systemBlueColor;
    featToggle.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    [featToggle setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIButton *featHint = [UIButton buttonWithType:UIButtonTypeSystem];
    featHint.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    featHint.tintColor = UIColor.secondaryLabelColor;
    featHint.contentHorizontalAlignment = UIControlContentHorizontalAlignmentTrailing;
    UIView *featSpacer = [[UIView alloc] init];
    [featSpacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *featHead = [[UIStackView alloc] initWithArrangedSubviews:@[featToggle, featSpacer, featHint]];
    featHead.axis = UILayoutConstraintAxisHorizontal;
    featHead.alignment = UIStackViewAlignmentCenter;
    featHead.layoutMarginsRelativeArrangement = YES;
    featHead.layoutMargins = UIEdgeInsetsMake(6, 0, 0, 0);
    [page addArrangedSubview:featHead];
    [page addArrangedSubview:featBody];
    __block BOOL featOpen = NO;
    __weak UIButton *weakFT = featToggle, *weakFH = featHint;
    void (^featRefresh)(void) = ^{
        UIButton *ft = weakFT, *fh = weakFH;
        [fh setTitle:(featOpen ? AutoACT(@"Thu gọn") : AutoACT(@"Mở rộng")) forState:UIControlStateNormal];
        ft.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", AutoACT(@"CHỨC NĂNG CHÍNH"), featOpen ? AutoACT(@"Thu gọn") : AutoACT(@"Mở rộng")];
    };
    featRefresh();
    __weak UILabel *weakFB = featBody;
    UIAction *featAct = [UIAction actionWithHandler:^(__kindof UIAction *a) {
        featOpen = !featOpen;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        featRefresh();
        UILabel *fb = weakFB;
        UIWindow *w = fb.window;
        if (featOpen) fb.hidden = NO;
        [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            fb.alpha = featOpen ? 1 : 0;
            if (!featOpen) fb.hidden = YES;
            [w layoutIfNeeded];
        } completion:nil];
    }];
    [featToggle addAction:featAct forControlEvents:UIControlEventTouchUpInside];
    [featHint addAction:featAct forControlEvents:UIControlEventTouchUpInside];

    // ── Chế độ an toàn: trạng thái và nút thoát ──
    {
        UILabel *safeTitle = AutoACLabel(AutoACT(@"CHẾ ĐỘ AN TOÀN"), 12, UIFontWeightBold, UIColor.systemOrangeColor);
        BOOL on = gSafeLevel > 0;
        UIStackView *safeHead = [[UIStackView alloc] initWithArrangedSubviews:@[safeTitle]];
        safeHead.axis = UILayoutConstraintAxisHorizontal;
        safeHead.alignment = UIStackViewAlignmentCenter;
        safeHead.layoutMarginsRelativeArrangement = YES;
        safeHead.layoutMargins = UIEdgeInsetsMake(18, 0, 4, 0);
        if (on) {   // nút thoát dạng biểu tượng, đối diện tiêu đề: chạm một lần chỉ nhắc, chạm hai lần mới thoát
            UIView *spacer = [[UIView alloc] init];
            [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];
            [safeHead addArrangedSubview:spacer];
            UIButton *exitBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            UIImageSymbolConfiguration *exitCfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
            UIImage *exitImg = [UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right" withConfiguration:exitCfg] ?: [UIImage systemImageNamed:@"arrow.right.square" withConfiguration:exitCfg];
            [exitBtn setImage:exitImg forState:UIControlStateNormal];
            exitBtn.tintColor = UIColor.systemOrangeColor;
            exitBtn.accessibilityLabel = AutoACT(@"Thoát chế độ an toàn");
            [exitBtn.widthAnchor constraintEqualToConstant:36].active = YES;
            [exitBtn.heightAnchor constraintEqualToConstant:30].active = YES;
            __block BOOL exited = NO;
            [exitBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {   // chạm lần hai
                if (exited) return;
                exited = YES;
                [kPrefs setInteger:0 forKey:kSafeLevelKey];
                AutoACDismissMenu();
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã thoát chế độ an toàn"), AutoACT(@"Hãy đóng và mở lại YouTube"), 2.4);
            }] forControlEvents:UIControlEventTouchDownRepeat];
            [exitBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {   // chạm một lần: chỉ cảnh báo
                if (exited) return;
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
                AutoACShowHub(@"exclamationmark.shield.fill", UIColor.systemOrangeColor, AutoACT(@"Chạm hai lần để thoát chế độ an toàn"),
                              AutoACT(@"Các nhóm chức năng đã tắt sẽ bật lại, có thể crash lại"), 3.0);
            }] forControlEvents:UIControlEventTouchUpInside];
            [safeHead addArrangedSubview:exitBtn];
        }
        [page addArrangedSubview:safeHead];
        UILabel *safeBody = AutoACLabel(on
            ? [NSString stringWithFormat:AutoACT(@"Đang bật mức %ld: AutoAC đã tắt bớt một số nhóm chức năng vì app từng crash (mức 1: kính lỏng gốc; mức 2: thêm hook trình phát; mức 3: chỉ còn menu)."), (long)gSafeLevel]
            : AutoACT(@"Đang tắt. Chỉ tự bật khi app crash thật; app bị hệ thống tắt không tính."),
            12.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
        safeBody.numberOfLines = 0;
        [page addArrangedSubview:safeBody];
        [page setCustomSpacing:8 afterView:safeBody];
    }

    // ── Chẩn đoán toàn hệ thống: công tắc + nội dung ──
    UILabel *diagTitle = AutoACLabel(AutoACT(@"NHẬT KÝ CHẨN ĐOÁN"), 12, UIFontWeightBold, UIColor.systemOrangeColor);
    UISwitch *diagSwitch = [[UISwitch alloc] init];
    diagSwitch.transform = CGAffineTransformMakeScale(kAutoACSwitchScale, kAutoACSwitchScale);
    diagSwitch.on = [kPrefs boolForKey:kDiagKey];
    // Công tắc đã thu nhỏ bằng transform nên khung bố trí vẫn là cỡ gốc: bọc trong khung đúng cỡ nhìn thấy để không đè lên khung báo cáo
    CGSize swSize = [diagSwitch sizeThatFits:CGSizeZero];
    if (swSize.width < 1) swSize = CGSizeMake(51, 31);
    UIView *diagSwitchWrap = [[UIView alloc] init];
    diagSwitchWrap.translatesAutoresizingMaskIntoConstraints = NO;
    diagSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    [diagSwitchWrap addSubview:diagSwitch];
    [NSLayoutConstraint activateConstraints:@[
        [diagSwitchWrap.widthAnchor constraintEqualToConstant:ceil(swSize.width * kAutoACSwitchScale)],
        [diagSwitchWrap.heightAnchor constraintEqualToConstant:ceil(swSize.height * kAutoACSwitchScale)],
        [diagSwitch.centerXAnchor constraintEqualToAnchor:diagSwitchWrap.centerXAnchor],
        [diagSwitch.centerYAnchor constraintEqualToAnchor:diagSwitchWrap.centerYAnchor]]];
    UIStackView *diagRow = [[UIStackView alloc] initWithArrangedSubviews:@[diagTitle, diagSwitchWrap]];
    diagRow.axis = UILayoutConstraintAxisHorizontal;
    diagRow.alignment = UIStackViewAlignmentCenter;
    diagRow.layoutMarginsRelativeArrangement = YES;
    diagRow.layoutMargins = UIEdgeInsetsMake(14, 0, 10, 0);
    [diagTitle setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [page addArrangedSubview:diagRow];

    // Khung chẩn đoán vừa phải, có thanh cuộn riêng; nút sao chép nhỏ ở góc trên bên phải
    UIView *diagBox = [[UIView alloc] init];
    diagBox.translatesAutoresizingMaskIntoConstraints = NO;
    diagBox.backgroundColor = UIColor.secondarySystemFillColor;
    diagBox.layer.cornerRadius = 12;
    diagBox.layer.cornerCurve = kCACornerCurveContinuous;
    diagBox.layer.borderWidth = 0.5;
    diagBox.layer.borderColor = UIColor.separatorColor.CGColor;
    diagBox.clipsToBounds = YES;
    UITextView *diagBody = [[UITextView alloc] init];
    diagBody.editable = NO;
    diagBody.selectable = YES;
    diagBody.backgroundColor = UIColor.clearColor;
    diagBody.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightRegular];
    diagBody.textColor = UIColor.secondaryLabelColor;
    diagBody.textContainerInset = UIEdgeInsetsMake(34, 8, 10, 8);
    diagBody.showsVerticalScrollIndicator = YES;
    diagBody.indicatorStyle = UIScrollViewIndicatorStyleDefault;
    diagBody.text = AutoACDiagnosticsText();
    diagBody.translatesAutoresizingMaskIntoConstraints = NO;
    [diagBox addSubview:diagBody];
    UILabel *diagCap = AutoACLabel(AutoACT(@"Báo cáo hoạt động"), 11, UIFontWeightSemibold, UIColor.tertiaryLabelColor);
    diagCap.translatesAutoresizingMaskIntoConstraints = NO;
    [diagBox addSubview:diagCap];
    UIButton *copyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *copyCfg = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold];
    [copyBtn setImage:[UIImage systemImageNamed:@"doc.on.doc" withConfiguration:copyCfg] forState:UIControlStateNormal];
    copyBtn.tintColor = UIColor.secondaryLabelColor;
    copyBtn.backgroundColor = UIColor.tertiarySystemFillColor;
    copyBtn.layer.cornerRadius = 11;
    copyBtn.accessibilityLabel = AutoACT(@"Sao chép chẩn đoán");
    copyBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [diagBox addSubview:copyBtn];
    [NSLayoutConstraint activateConstraints:@[
        [diagBody.topAnchor constraintEqualToAnchor:diagBox.topAnchor],
        [diagBody.bottomAnchor constraintEqualToAnchor:diagBox.bottomAnchor],
        [diagBody.leadingAnchor constraintEqualToAnchor:diagBox.leadingAnchor],
        [diagBody.trailingAnchor constraintEqualToAnchor:diagBox.trailingAnchor],
        [copyBtn.topAnchor constraintEqualToAnchor:diagBox.topAnchor constant:6],
        [copyBtn.trailingAnchor constraintEqualToAnchor:diagBox.trailingAnchor constant:-6],
        [copyBtn.widthAnchor constraintEqualToConstant:22],
        [copyBtn.heightAnchor constraintEqualToConstant:22],
        [diagCap.leadingAnchor constraintEqualToAnchor:diagBox.leadingAnchor constant:12],
        [diagCap.centerYAnchor constraintEqualToAnchor:copyBtn.centerYAnchor],
        [diagBox.heightAnchor constraintEqualToConstant:230]]];
    diagBox.hidden = !diagSwitch.on;
    [page addArrangedSubview:diagBox];

    __weak UITextView *weakDiag = diagBody;
    __weak UIView *weakBox2 = diagBox;
    void (^refreshDiag)(void) = ^{   // cập nhật nội dung nhưng giữ nguyên vị trí cuộn đang đọc
        UITextView *d = weakDiag;
        if (!d) return;
        NSString *n = AutoACDiagnosticsText();
        if ([n isEqualToString:d.text]) return;
        CGPoint off = d.contentOffset;
        d.text = n;
        [d layoutIfNeeded];
        CGFloat maxY = MAX(0, d.contentSize.height - d.bounds.size.height + d.contentInset.bottom);
        d.contentOffset = CGPointMake(0, MIN(off.y, maxY));
    };
    __weak UIButton *weakCopy = copyBtn;
    [copyBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {
        UIPasteboard.generalPasteboard.string = AutoACDiagnosticsText();   // luôn lấy bản mới nhất, không phụ thuộc khung đang hiện gì
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        UIButton *b = weakCopy;
        UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold];
        [b setImage:[UIImage systemImageNamed:@"checkmark" withConfiguration:c] forState:UIControlStateNormal];
        b.tintColor = UIColor.systemGreenColor;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIButton *bb = weakCopy;
            [bb setImage:[UIImage systemImageNamed:@"doc.on.doc" withConfiguration:c] forState:UIControlStateNormal];
            bb.tintColor = UIColor.secondaryLabelColor;
        });
    }] forControlEvents:UIControlEventTouchUpInside];
    // Báo cáo dung lượng tính nền xong mới có; quét khá nặng nên chỉ khi bật Chẩn đoán (dùng lại kết quả trong 60 giây)
    if (diagSwitch.on) AutoACRefreshStorageReport(^{ refreshDiag(); });
    [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer *t) {   // nhật ký chạy trực tiếp khi trang đang mở
        UITextView *d = weakDiag;
        if (!d) { [t invalidate]; return; }
        UIView *box = weakBox2;
        if (!d.window || box.hidden || d.isDragging || d.isDecelerating || d.isTracking) return;
        refreshDiag();
    }];
    [diagSwitch addAction:[UIAction actionWithHandler:^(__kindof UIAction *act) {
        BOOL on = ((UISwitch *)act.sender).isOn;
        [kPrefs setBool:on forKey:kDiagKey];
        AutoACStallWatchSet(on);
        UIView *box = weakBox2;
        if (on) { refreshDiag(); AutoACRefreshStorageReport(^{ refreshDiag(); }); }
        [UIView animateWithDuration:0.2 animations:^{ box.hidden = !on; }];
    }] forControlEvents:UIControlEventValueChanged];
    (void)items;
    return page;
}

// Thanh đầu: biểu tượng gradient, tên + phiên bản, nút "i"
static UIView *AutoACHeaderBar(UIButton *infoButton) {
    UIView *bar = [[UIView alloc] init];
    bar.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *logo = [[UIImageView alloc] initWithImage:
        AutoACGradientImage(CGSizeMake(34, 34), UIColor.systemIndigoColor, UIColor.systemPinkColor)];
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    logo.layer.cornerRadius = 10;
    logo.layer.cornerCurve = kCACornerCurveContinuous;
    logo.clipsToBounds = YES;
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightBold];
    UIImageView *spark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles" withConfiguration:cfg]];
    spark.translatesAutoresizingMaskIntoConstraints = NO;
    spark.tintColor = UIColor.whiteColor;
    [logo addSubview:spark];

    UILabel *title = AutoACLabel(@"AutoAC", 18, UIFontWeightBold, UIColor.labelColor);
    // Số phiên bản nằm ngay dưới tên AutoAC (thay dòng "Tùy chỉnh YouTube", dòng đó chuyển sang trang Thông tin)
    NSString *tag = AutoACVersionLine();
    UIView *under = tag.length > 0
        ? AutoACPill(tag, UIColor.secondaryLabelColor, 11, 8, 3)
        : AutoACLabel(AutoACT(@"Tùy chỉnh YouTube"), 11.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
    UIStackView *names = [[UIStackView alloc] initWithArrangedSubviews:@[title, under]];
    names.axis = UILayoutConstraintAxisVertical;
    names.alignment = UIStackViewAlignmentLeading;
    names.spacing = 2;
    names.translatesAutoresizingMaskIntoConstraints = NO;

    infoButton.translatesAutoresizingMaskIntoConstraints = NO;
    infoButton.tintColor = UIColor.secondaryLabelColor;
    infoButton.accessibilityLabel = AutoACT(@"Chú thích các chức năng");

    [bar addSubview:logo];
    [bar addSubview:names];
    [bar addSubview:infoButton];
    NSMutableArray<NSLayoutConstraint *> *c = [NSMutableArray arrayWithArray:@[
        [bar.heightAnchor constraintEqualToConstant:58],
        [logo.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:14],
        [logo.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [logo.widthAnchor constraintEqualToConstant:34],
        [logo.heightAnchor constraintEqualToConstant:34],
        [spark.centerXAnchor constraintEqualToAnchor:logo.centerXAnchor],
        [spark.centerYAnchor constraintEqualToAnchor:logo.centerYAnchor],
        [names.leadingAnchor constraintEqualToAnchor:logo.trailingAnchor constant:10],
        [names.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [infoButton.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-6],
        [infoButton.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [infoButton.widthAnchor constraintEqualToConstant:42],
        [infoButton.heightAnchor constraintEqualToConstant:42],
    ]];
    [c addObject:[names.trailingAnchor constraintLessThanOrEqualToAnchor:infoButton.leadingAnchor constant:-4]];
    [NSLayoutConstraint activateConstraints:c];
    return bar;
}

static UIView *AutoACFindClass(UIView *root, NSString *name, int depth);
void AutoACShowDownloadManager(void) {
    if (gMenu) return;
    UIWindow *window = AutoACKeyWindow();
    if (!window) return;
    gMenuOpenInfo = YES;
    AutoACShowMenu(CGPointMake(CGRectGetMidX(window.bounds), window.safeAreaInsets.top + 60));
}
void AutoACShowMenu(CGPoint anchor) {
    UIWindow *window = AutoACKeyWindow();
    if (!window || gMenu) return;
    gLastMenuAnchor = anchor;

    CGFloat topConstant = MIN(MAX(anchor.y + 24, window.safeAreaInsets.top + 8), CGRectGetHeight(window.bounds) * 0.35);
    // Nút Xong: nếu thanh tab nổi của YouTube đang hiện thì phủ kín nó (cao hơn nó 6pt mỗi phía); không thì nằm sát đáy an toàn
    CGFloat doneH = 48, doneTopY = CGRectGetHeight(window.bounds) - window.safeAreaInsets.bottom - 4 - doneH;
    {
        UIView *dock = AutoACFindClass(window, @"YTFloatingPivotBarView", 12);
        if (dock && dock.window && !dock.hidden && dock.alpha > 0.5) {
            CGRect dr = [window convertRect:dock.bounds fromView:dock];
            if (CGRectGetWidth(dr) > 100 && CGRectGetMinY(dr) > CGRectGetHeight(window.bounds) * 0.5 && CGRectGetMaxY(dr) <= CGRectGetHeight(window.bounds) + 1) {
                doneH = CGRectGetHeight(dr) + 6;
                doneTopY = CGRectGetMinY(dr) - 3;
            }
        }
    }

    UIButton *backdrop = [UIButton buttonWithType:UIButtonTypeCustom];
    backdrop.frame = window.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.backgroundColor = UIColor.clearColor;
    [backdrop addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { AutoACDismissMenu(); }]
       forControlEvents:UIControlEventTouchUpInside];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    AutoACStyleShadow(card, 0.22, 20, CGSizeMake(0, 8));
    UIVisualEffectView *blur = AutoACMakeGlass(28);
    [card addSubview:blur];

    NSArray<AutoACItem *> *items = AutoACBuildItems();
    NSMutableArray<UILabel *> *cacheLabels = [NSMutableArray array];
    NSIndexSet *hideRows = [items indexesOfObjectsPassingTest:^BOOL(AutoACItem *it, NSUInteger idx, BOOL *stop) {
        return it.action && [it.category isEqualToString:AutoACT(@"Tải xuống")];   // đã có trong nút Tải xuống
    }];
    NSMutableArray<AutoACItem *> *listItems = [items mutableCopy];
    [listItems removeObjectsAtIndexes:hideRows];
    UIStackView *listPage = AutoACBuildListPage(listItems, cacheLabels);
    UIStackView *infoPage = AutoACBuildInfoPage(items);
    infoPage.hidden = YES;

    UIStackView *holder = [[UIStackView alloc] initWithArrangedSubviews:@[listPage, infoPage]];
    holder.axis = UILayoutConstraintAxisVertical;
    holder.translatesAutoresizingMaskIntoConstraints = NO;

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = YES;
    scroll.alwaysBounceVertical = NO;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [scroll addSubview:holder];

    UIButton *infoButton = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *infoConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular];
    [infoButton setImage:[UIImage systemImageNamed:@"info.circle" withConfiguration:infoConfig]
                forState:UIControlStateNormal];
    UIView *header = AutoACHeaderBar(infoButton);
    [blur.contentView addSubview:header];
    [blur.contentView addSubview:scroll];

    [backdrop addSubview:card];
    [window addSubview:backdrop];
    gMenu = backdrop;

    NSLayoutConstraint *fit = [scroll.heightAnchor constraintEqualToAnchor:holder.heightAnchor];
    fit.priority = UILayoutPriorityDefaultHigh - 1;   // thấp hơn độ chống nén của nhãn: nội dung dài thì cuộn, không bị nén lại
    AutoACPinCardWidth(card, window);
    [NSLayoutConstraint activateConstraints:@[
        // Căn giữa, hai bên cách đều mép an toàn; rộng tối đa kMenuMaxWidth; co theo chiều cao khi xoay ngang
        [card.centerXAnchor constraintEqualToAnchor:backdrop.centerXAnchor],
        [card.widthAnchor constraintLessThanOrEqualToConstant:kMenuMaxWidth],
        [card.leadingAnchor constraintGreaterThanOrEqualToAnchor:backdrop.safeAreaLayoutGuide.leadingAnchor constant:16],
        [card.topAnchor constraintEqualToAnchor:backdrop.topAnchor constant:topConstant],
        [card.bottomAnchor constraintLessThanOrEqualToAnchor:backdrop.topAnchor constant:doneTopY - 10],   // thấp hơn trước: bảng cao thêm, nút Xong chồng kín thanh tab
        [blur.topAnchor constraintEqualToAnchor:card.topAnchor],
        [blur.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [blur.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [blur.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],

        [header.topAnchor constraintEqualToAnchor:blur.contentView.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:blur.contentView.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:blur.contentView.trailingAnchor],

        [scroll.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:blur.contentView.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:blur.contentView.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:blur.contentView.bottomAnchor constant:-8],
        fit,

        [holder.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [holder.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-4],
        [holder.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:10],
        [holder.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-10],
        [holder.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-20],
    ]];

    // Nút "Xong" nằm ngay dưới khung menu
    UIVisualEffectView *doneGlass = AutoACMakeGlass(doneH * 0.5);
    doneGlass.translatesAutoresizingMaskIntoConstraints = NO;
    [backdrop addSubview:doneGlass];
    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    done.translatesAutoresizingMaskIntoConstraints = NO;
    [done setTitle:AutoACT(@"Xong") forState:UIControlStateNormal];
    done.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    done.tintColor = UIColor.whiteColor;
    doneGlass.contentView.backgroundColor = UIColor.systemBlueColor;
    doneGlass.contentView.layer.cornerRadius = doneH * 0.5;
    doneGlass.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    doneGlass.contentView.clipsToBounds = YES;
    [done addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { AutoACDismissMenu(); }]
   forControlEvents:UIControlEventTouchUpInside];
    [doneGlass.contentView addSubview:done];
    [NSLayoutConstraint activateConstraints:@[
        [doneGlass.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:10],
        [doneGlass.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [doneGlass.widthAnchor constraintEqualToAnchor:card.widthAnchor],
        [doneGlass.heightAnchor constraintEqualToConstant:doneH],
        [done.topAnchor constraintEqualToAnchor:doneGlass.contentView.topAnchor],
        [done.bottomAnchor constraintEqualToAnchor:doneGlass.contentView.bottomAnchor],
        [done.leadingAnchor constraintEqualToAnchor:doneGlass.contentView.leadingAnchor],
        [done.trailingAnchor constraintEqualToAnchor:doneGlass.contentView.trailingAnchor],
    ]];

    // Nút "i": chuyển giữa danh sách và trang chú thích
    __block BOOL infoOn = NO;
    __block CGFloat listScrollY = 0;   // chỗ đang cuộn của danh sách trước khi vào trang chú thích (i)
    __weak UIButton *weakInfo = infoButton;
    __weak UIScrollView *weakScroll = scroll;
    __weak UIWindow *weakWindow = window;
    [infoButton addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        infoOn = !infoOn;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        UIButton *b = weakInfo;
        b.tintColor = infoOn ? UIColor.systemBlueColor : UIColor.secondaryLabelColor;
        [b setImage:[UIImage systemImageNamed:(infoOn ? @"info.circle.fill" : @"info.circle") withConfiguration:infoConfig]
           forState:UIControlStateNormal];
        if (infoOn) { listScrollY = weakScroll.contentOffset.y; weakScroll.contentOffset = CGPointZero; }
        holder.alpha = 0;
        holder.transform = CGAffineTransformMakeScale(0.96, 0.96);   // nổi lên bật nhẹ
        listPage.hidden = infoOn;
        infoPage.hidden = !infoOn;
        [weakWindow layoutIfNeeded];
        if (!infoOn) {   // trở ra danh sách: đứng lại đúng chỗ cũ, không nhảy lên đầu menu
            UIScrollView *sv = weakScroll;
            CGFloat maxY = MAX(0.0, sv.contentSize.height - CGRectGetHeight(sv.bounds));
            sv.contentOffset = CGPointMake(0.0, MIN(MAX(listScrollY, 0.0), maxY));
        }
        AutoACBounce(^{ holder.alpha = 1; holder.transform = CGAffineTransformIdentity; }, nil);
    }] forControlEvents:UIControlEventTouchUpInside];

    [window layoutIfNeeded];
    gMenuScrollView = scroll;
    if (gMenuOpenInfo) {   // mở từ hub tải: vào thẳng trang (i)
        gMenuOpenInfo = NO;
        dispatch_async(dispatch_get_main_queue(), ^{ [infoButton sendActionsForControlEvents:UIControlEventTouchUpInside]; });
    }
    if (gMenuRestoreScroll) {   // quay lại từ bảng con: đứng yên ở vị trí cũ thay vì về đầu menu
        gMenuRestoreScroll = NO;
        CGFloat maxY = MAX(0.0, scroll.contentSize.height - CGRectGetHeight(scroll.bounds));
        scroll.contentOffset = CGPointMake(0.0, MIN(MAX(gMenuSavedScrollY, 0.0), maxY));
    } else {
        gMenuSavedScrollY = 0;
    }

    // Ô "Xoá thủ công": dòng phụ cố định, nhắc thao tác chạm đúp
    cacheLabels.firstObject.text = AutoACT(@"Nhấn đúp để xoá nhanh");

    // Mở ra như popover; khi quay lại từ bảng con thì trượt vào từ trái
    CGRect frame = card.frame;
    CGPoint pivot = CGPointMake(CGRectGetMidX(frame), CGRectGetMinY(frame));
    CGPoint center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    const CGFloat startScale = 0.86;
    BOOL fromBack = AutoACNavActive() && gNavDir < 0;
    backdrop.alpha = 0;
    if (fromBack) {
        CGFloat dx = -CGRectGetWidth(window.bounds) * 0.12;
        for (UIView *v in backdrop.subviews) v.transform = CGAffineTransformMakeTranslation(dx, 0);
    } else {
        card.transform = CGAffineTransformMake(startScale, 0, 0, startScale,
                                               (pivot.x - center.x) * (1 - startScale),
                                               (pivot.y - center.y) * (1 - startScale));
    }
    AutoACBounce(^{
        backdrop.alpha = 1;
        for (UIView *v in backdrop.subviews) v.transform = CGAffineTransformIdentity;
    }, nil);

    [[UIImpactFeedbackGenerator new] impactOccurred];
}

#pragma mark - Nhận diện nhấn giữ logo

static BOOL AutoACViewIsLogo(UIView *v) {
    NSString *cls = NSStringFromClass(v.class);
    if ([cls rangeOfString:@"Logo" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    NSString *label = v.accessibilityLabel;
    return [label isEqualToString:@"YouTube"] || [label isEqualToString:@"YouTube Premium"];
}
// Điểm chạm có nằm trên logo không?
// 1) Lần theo chuỗi view tại điểm chạm, tìm view tên "Logo" hoặc nhãn "YouTube".
// 2) Không nhận ra thì coi vùng góc trên-trái (ngay dưới tai thỏ) là logo.
 BOOL AutoACPointIsOnLogo(UIWindow *window, CGPoint point) {
    // Loại nhanh các điểm chạm ngoài vùng góc trên-trái, tránh hitTest ở mọi lần chạm
    CGFloat topLimit = MAX(window.safeAreaInsets.top, 20) + 90;
    if (point.y > topLimit || point.x > CGRectGetWidth(window.bounds) * 0.6) return NO;
    UIView *hit = [window hitTest:point withEvent:nil];
    for (UIView *v = hit; v && v != window; v = v.superview) {
        if (AutoACViewIsLogo(v)) return YES;
    }
    for (UIView *v = hit; v && v != window; v = v.superview) {   // trong trang xem / trình phát (kể cả toàn màn hình) góc trên-trái là tiêu đề, không phải logo
        NSString *c = NSStringFromClass(v.class);
        if ([c containsString:@"Watch"] || [c containsString:@"Player"] || [c containsString:@"Fullscreen"]) return NO;
    }
    CGFloat top = MAX(window.safeAreaInsets.top, 20);
    return point.y >= top - 8 &&
           point.y <= top + 64 &&
           point.x <= CGRectGetWidth(window.bounds) * 0.5;
}

#pragma mark - Cơ chế 1: cử chỉ nhấn giữ trên cửa sổ

static const char kAutoACLogoHintViewKey = 0;   // bong bóng gợi ý → view logo đang gắn gợi ý trợ năng (VoiceOver), để gỡ khi bong bóng biến mất

@implementation AutoACGestureHandler

- (void)dismissHint:(UITapGestureRecognizer *)gesture {
    UIView *b = gesture.view;
    UIView *logo = objc_getAssociatedObject(b, &kAutoACLogoHintViewKey);
    if (logo) logo.accessibilityHint = nil;   // bong bóng tắt sớm (người dùng chạm tắt): gỡ luôn gợi ý trợ năng, không chờ hết 7 giây
    [UIView animateWithDuration:0.2 animations:^{ b.alpha = 0; } completion:^(BOOL f) { [b removeFromSuperview]; }];
}

+ (instancetype)shared {
    static AutoACGestureHandler *instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[AutoACGestureHandler alloc] init]; });
    return instance;
}

// Chỉ "nhận" cử chỉ khi nhấn giữ đúng vùng logo.
// Nhấn giữ chỗ khác thì cử chỉ tự thất bại, không phá các tính năng nhấn giữ của YouTube.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    UIWindow *window = (UIWindow *)gestureRecognizer.view;
    if (![window isKindOfClass:UIWindow.class]) return NO;
    return AutoACPointIsOnLogo(window, [gestureRecognizer locationInView:window]);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    UIWindow *window = (UIWindow *)gesture.view;
    if (![window isKindOfClass:UIWindow.class]) return;
    AutoACShowMenu([gesture locationInView:window]);
}

@end

void AutoACAttachToWindow(UIWindow *window) {
    if (!window || objc_getAssociatedObject(window, &kAutoACAttachedKey)) return;

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
        initWithTarget:[AutoACGestureHandler shared]
                action:@selector(handleLongPress:)];
    lp.delegate = [AutoACGestureHandler shared];
    lp.minimumPressDuration = 0.45;
    lp.allowableMovement = 12;
    lp.cancelsTouchesInView = YES;   // nhấn giữ xong thì nút logo không bị kích hoạt khi nhả tay
    lp.delaysTouchesBegan = NO;
    lp.delaysTouchesEnded = NO;
    [window addGestureRecognizer:lp];

    objc_setAssociatedObject(window, &kAutoACAttachedKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - Cơ chế 2 (dự phòng): đếm giờ ngay trong sendEvent

__weak UIWindow *gPressWindow = nil;
CGPoint gPressStart;
NSUInteger gPressToken = 0;

void AutoACCancelPress(void) {
    gPressToken++;
    gPressWindow = nil;
}

#pragma mark - Gợi ý mở menu (chỉ hiện lần đầu)
static BOOL AutoACLogoHintDue(void) {
    if ([kPrefs integerForKey:kLogoHintCountKey] >= 2) return NO;
    return ![[kPrefs stringForKey:kLogoHintBuildKey] isEqualToString:TWEAK_BUILD_VERSION];
}
static UIView *AutoACFindLogoView(UIView *v, int depth) {
    if (!v || depth > 8 || v.hidden || v.alpha < 0.1) return nil;
    if (AutoACViewIsLogo(v) && v.window && CGRectGetWidth(v.bounds) > 20 && CGRectGetHeight(v.bounds) > 10) return v;
    for (UIView *sub in v.subviews) { UIView *hit = AutoACFindLogoView(sub, depth + 1); if (hit) return hit; }
    return nil;
}
static void AutoACShowLogoHint(UIWindow *window, int attempt) {
    if (!AutoACLogoHintDue() || !window.window) return;
    CGFloat top = MAX(window.safeAreaInsets.top, 20);
    UIView *logo = AutoACFindLogoView(window, 0);
    CGRect lr = logo ? [logo convertRect:logo.bounds toView:window] : CGRectZero;
    BOOL usable = logo && CGRectGetMinY(lr) < top + 80 && CGRectGetMaxX(lr) < CGRectGetWidth(window.bounds) * 0.7;
    if (!usable) {   // chưa vào trang chủ hoặc chưa thấy logo: thử lại vài lần; hết lượt thì chỉ vào góc trên trái (không bỏ qua im lặng)
        if (attempt < 8) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ AutoACShowLogoHint(window, attempt + 1); });
            return;
        }
        lr = CGRectMake(16, top + 6, 90, 28);
    }
    [kPrefs setInteger:[kPrefs integerForKey:kLogoHintCountKey] + 1 forKey:kLogoHintCountKey];
    [kPrefs setObject:TWEAK_BUILD_VERSION forKey:kLogoHintBuildKey];
    [kPrefs setBool:YES forKey:kLogoHintShownKey];
    UIView *bubble = [[UIView alloc] init];
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
    blur.layer.cornerRadius = 14; blur.layer.cornerCurve = kCACornerCurveContinuous; blur.clipsToBounds = YES;
    UILabel *text = [[UILabel alloc] init];
    text.text = [@"💬 " stringByAppendingString:AutoACT(@"Nhấn giữ logo để mở menu AutoAC")];
    text.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    text.textColor = UIColor.whiteColor; text.numberOfLines = 2; text.textAlignment = NSTextAlignmentLeft;
    CGFloat maxW = MIN(CGRectGetWidth(window.bounds) - 32, 250);
    CGSize ts = [text sizeThatFits:CGSizeMake(maxW - 28, CGFLOAT_MAX)];
    CGFloat bw = ceil(ts.width) + 28, bh = ceil(ts.height) + 22, tail = 8;
    CGFloat bx = MAX(12, MIN(CGRectGetMinX(lr), CGRectGetWidth(window.bounds) - bw - 12));
    CGFloat by = CGRectGetMaxY(lr) + 6;
    bubble.frame = CGRectMake(bx, by, bw, bh + tail);
    blur.frame = CGRectMake(0, tail, bw, bh);
    text.frame = CGRectMake(14, tail + 11, ceil(ts.width), ceil(ts.height));
    CGFloat tx = MAX(18, MIN(CGRectGetMidX(lr) - bx, bw - 18));   // đuôi bong bóng chỉ vào logo
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(tx - 8, tail + 0.5)]; [path addLineToPoint:CGPointMake(tx, 0)]; [path addLineToPoint:CGPointMake(tx + 8, tail + 0.5)]; [path closePath];
    CAShapeLayer *arrow = [CAShapeLayer layer];
    arrow.path = path.CGPath; arrow.fillColor = [UIColor colorWithWhite:0.16 alpha:0.92].CGColor;
    [bubble.layer addSublayer:arrow];
    [bubble addSubview:blur]; [bubble addSubview:text];
    bubble.alpha = 0; bubble.layer.shadowColor = UIColor.blackColor.CGColor; bubble.layer.shadowOpacity = 0.25; bubble.layer.shadowRadius = 8; bubble.layer.shadowOffset = CGSizeMake(0, 3);
    bubble.accessibilityLabel = text.text;
    // Gợi ý trợ năng (VoiceOver) trên đúng logo — chỉ gắn khi tìm thấy logo thật (không phải vùng góc dự phòng),
    // và chỉ trong lúc bong bóng còn hiện: hết 7 giây hoặc chạm tắt sớm thì gỡ ngay, không đọc mãi cho người dùng cũ.
    if (logo && usable) {
        logo.accessibilityHint = AutoACT(@"Nhấn giữ để mở cài đặt Tweak AutoAC");
        objc_setAssociatedObject(bubble, &kAutoACLogoHintViewKey, logo, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [window addSubview:bubble];
    __weak UIView *weakBubble = bubble;
    __weak UIView *weakLogo = (logo && usable) ? logo : nil;
    void (^dismiss)(void) = ^{
        UIView *lg = weakLogo; if (lg) lg.accessibilityHint = nil;
        UIView *b = weakBubble; if (!b || !b.superview) return;
        [UIView animateWithDuration:0.25 animations:^{ b.alpha = 0; } completion:^(BOOL f) { [b removeFromSuperview]; }];
    };
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] init];
    [tap addTarget:[AutoACGestureHandler shared] action:@selector(dismissHint:)];
    [bubble addGestureRecognizer:tap];
    [UIView animateWithDuration:0.3 animations:^{ bubble.alpha = 1; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7 * NSEC_PER_SEC)), dispatch_get_main_queue(), dismiss);
}
void AutoACScheduleLogoHint(UIWindow *window) {
    if (!AutoACLogoHintDue()) return;
    static BOOL scheduled;
    if (scheduled) return;
    scheduled = YES;
    __weak UIWindow *weakWindow = window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIWindow *w = weakWindow;
        if (!w) for (UIWindow *cand in UIApplication.sharedApplication.windows) if (cand.isKeyWindow) { w = cand; break; }
        if (w) AutoACShowLogoHint(w, 0);
    });
}


#pragma mark - Kính lỏng cho thanh trên, bảng chọn và trình phát
// các phần giao diện gốc của YouTube. Chỉ chạy khi máy có UIGlassEffect (iOS 26+); mỗi phần có công tắc riêng và tự gỡ khi tắt.

static const void *kAGlassAssoc = &kAGlassAssoc;
static const void *kAGlassLeftAssoc = &kAGlassLeftAssoc;
static const void *kAGlassBgAssoc = &kAGlassBgAssoc;
// Một công tắc "Kính lỏng" (kGlassTopKey) điều khiển thanh trên, bảng chọn, trình phát và các nút overlay
 BOOL AutoACGlassOn(__unused NSString *key) { return ACGLiquidGlassAvailable() && [kPrefs boolForKey:kGlassTopKey]; }
// clear = YES: kính "trong" (UIGlassEffect style 1, mỏng và ít viền hơn) cho các nút nhỏ trên video
 UIVisualEffectView *AutoACMakeGlassViewStyle(BOOL clear) {
    UIVisualEffect *effect = ACGMakeGlassEffect(NO);
    if (clear) {
        Class cls = NSClassFromString(@"UIGlassEffect");
        SEL sel = NSSelectorFromString(@"effectWithStyle:");
        if ([cls respondsToSelector:sel]) {
            id e = ((id (*)(Class, SEL, NSInteger))objc_msgSend)(cls, sel, 1);
            if ([e isKindOfClass:UIVisualEffect.class]) effect = e;
        }
    }
    UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:effect];
    glass.userInteractionEnabled = NO;
    glass.layer.cornerCurve = kCACornerCurveCircular;   // "continuous" ở bán kính tối đa KHÔNG ra hình tròn thật mà hơi vuông méo
    return glass;
}
static UIVisualEffectView *AutoACMakeGlassView(void) { return AutoACMakeGlassViewStyle(NO); }

// Đặt khung và hình dạng viên thuốc / hình tròn cho kính. iOS 26: cornerConfiguration dạng capsule (kính tự vẽ viền theo hình đó, không bị cắt);
// không có thì bo bằng layer kiểu tròn. Không dùng bo "continuous" và không cắt kính khi đã có cornerConfiguration.
static const void *kAGlassShapeSizeAssoc = &kAGlassShapeSizeAssoc;
static const void *kShapeHidSelfKey = &kShapeHidSelfKey;   // kính do CHÍNH AutoACShapeGlass ẩn lúc khung 0 (chỉ khi đó mới được bật lại)
void AutoACShapeGlass(UIVisualEffectView *glass, CGRect frame) {
    // Khung không hợp lệ (NaN / vô cực / âm / quá lớn) lúc đang thu phóng hoặc xoay: bỏ qua thay vì đưa vào kính (nghi ngờ gây crash lúc bố cục)
    if (!isfinite(frame.origin.x) || !isfinite(frame.origin.y) || !isfinite(frame.size.width) || !isfinite(frame.size.height) ||
        frame.size.width < 0 || frame.size.height < 0 || frame.size.width > 6000 || frame.size.height > 6000) return;
    if (frame.size.width < 1.0 || frame.size.height < 1.0) {
        if (!glass.hidden) {
            glass.hidden = YES;
            objc_setAssociatedObject(glass, kShapeHidSelfKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            AutoACLogDetail(@"kính", @"khung 0 → ẩn kính tạm (cha %@)", NSStringFromClass(glass.superview.class));
        }
        return;
    }   // kích thước 0: không đặt hình dạng (bo góc bán kính 0 trên kính iOS 26 nghi gây crash)
    // Chỉ bật lại nếu chính hàm này đã ẩn. Nơi gọi (dải kính overlay ẩn theo alpha thanh điều khiển…) tự quản hidden của nó:
    // trước đây hàm luôn bật lại nên mỗi lần layout kính bị bật rồi nơi gọi ẩn lại (hàng trăm lần mỗi vài giây, thấy trong nhật ký)
    if (glass.hidden && [objc_getAssociatedObject(glass, kShapeHidSelfKey) boolValue]) {
        glass.hidden = NO;
        objc_setAssociatedObject(glass, kShapeHidSelfKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        AutoACLogDetail(@"kính", @"khung hợp lệ %@ → hiện lại kính (cha %@)", NSStringFromCGRect(frame), NSStringFromClass(glass.superview.class));
    }
    if (!CGRectEqualToRect(glass.frame, frame)) glass.frame = frame;
    CGFloat r = MIN(CGRectGetWidth(frame), CGRectGetHeight(frame)) * 0.5;
    glass.layer.cornerCurve = kCACornerCurveCircular;
    // Hình viên thuốc đặt MỘT LẦN (bán kính tối đa lớn, kính tự bo theo chiều cao): trước đây gán lại cornerConfiguration mỗi lần đổi kích thước
    // (liên tục lúc thu phóng / xoay) nên dễ crash trong pha bố cục
    static const void *kCapsuleDoneKey = &kCapsuleDoneKey;
    if (!objc_getAssociatedObject(glass, kCapsuleDoneKey)) {
        BOOL native = NO;
        Class config = NSClassFromString(@"UICornerConfiguration");
        SEL capsule = NSSelectorFromString(@"capsuleConfigurationWithMaximumRadius:");
        if (config && [config respondsToSelector:capsule]) {
            id value = ((id (*)(Class, SEL, CGFloat))objc_msgSend)(config, capsule, 1000.0);
            @try { [glass setValue:value forKey:@"cornerConfiguration"]; native = YES; } @catch (__unused NSException *e) {}
        }
        glass.clipsToBounds = !native;
        objc_setAssociatedObject(glass, kCapsuleDoneKey, @(native ? 1 : 2), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if ([objc_getAssociatedObject(glass, kCapsuleDoneKey) integerValue] == 2) glass.layer.cornerRadius = r; else glass.layer.cornerRadius = 0.0;
    // Lớp phủ đen nhẹ (contentView) KHÔNG theo cornerConfiguration nên trước đây hiện thành hình vuông tối dưới vòng kính: bo riêng cho nó
    glass.contentView.layer.cornerCurve = kCACornerCurveCircular;
    glass.contentView.layer.cornerRadius = r;
    glass.contentView.layer.masksToBounds = YES;
}

// Vùng nhìn thấy của `host` (toạ độ của host): giao của màn hình với mọi tổ tiên có cắt (clipsToBounds).
// Viên kính nằm ngoài vùng này sẽ bị cắt mất góc/cạnh trông như bo cong lỗi.
static CGRect AutoACVisibleBounds(UIView *host) {
    UIWindow *w = host.window;
    CGRect visible = w ? [host convertRect:w.bounds fromView:w] : host.bounds;
    for (UIView *v = host; v != nil; v = v.superview) {
        if (v.clipsToBounds || v.layer.masksToBounds) visible = CGRectIntersection(visible, [host convertRect:v.bounds fromView:v]);
    }
    return visible;
}

// Khung kính quanh `core` (toạ độ host): nới đều ra padX/padY, nới thêm cho đủ chiều cao tối thiểu, nhưng đối xứng và không vượt vùng nhìn thấy
static CGRect AutoACGlassFrameAround(UIView *host, CGRect core, CGFloat padX, CGFloat padY, CGFloat minSide) {
    CGRect vis = AutoACVisibleBounds(host);
    CGFloat availX = MAX(0.0, MIN(CGRectGetMinX(core) - CGRectGetMinX(vis), CGRectGetMaxX(vis) - CGRectGetMaxX(core)));
    CGFloat availY = MAX(0.0, MIN(CGRectGetMinY(core) - CGRectGetMinY(vis), CGRectGetMaxY(vis) - CGRectGetMaxY(core)));
    CGFloat ex = MIN(padX, availX), ey = MIN(padY, availY);
    CGFloat h = CGRectGetHeight(core) + 2.0 * ey;
    if (h < minSide) ey = MIN(availY, ey + (minSide - h) * 0.5);
    CGRect r = CGRectInset(core, -ex, -ey);
    if (CGRectGetWidth(r) < CGRectGetHeight(r)) {   // viên thuốc không được hẹp hơn cao
        CGFloat need = (CGRectGetHeight(r) - CGRectGetWidth(r)) * 0.5;
        r = CGRectInset(r, -MIN(need, MAX(0.0, availX - ex)), 0.0);
    }
    return r;
}

static UIView *AutoACFindClass(UIView *root, NSString *name, int depth) {
    if ([NSStringFromClass(root.class) isEqualToString:name]) return root;
    if (depth <= 0) return nil;
    for (UIView *sub in root.subviews) {
        UIView *found = AutoACFindClass(sub, name, depth - 1);
        if (found) return found;
    }
    return nil;
}

// ── Trình phát: nền mờ YTFrostedGlassView của các nút nổi → kính lỏng ──
static BOOL AutoACInPlayerControls(UIView *view) {
    int depth = 0;
    for (UIView *current = view.superview; current != nil && depth < 14; current = current.superview, depth++) {
        NSString *name = NSStringFromClass(current.class);
        // Gặp ô danh sách (video đề xuất, feed…) mà chưa thấy tên thuộc trình phát/thông báo: đây là nội dung danh sách, không phải nút trên video.
        // Trước đây đi tiếp lên tận YTWatchNextView ("Watch") nên nhãn thời lượng của video đề xuất lúc có lúc không khớp (đúng ngưỡng độ sâu 14) → kính nhấp nháy
        if ([current isKindOfClass:UICollectionViewCell.class] || [current isKindOfClass:UITableViewCell.class] || [name containsString:@"CollectionViewCell"]) return NO;
        if ([name containsString:@"Overlay"] || [name containsString:@"Player"] || [name containsString:@"Fullscreen"] ||
            [name containsString:@"Watch"] || [name containsString:@"Toast"] || [name containsString:@"Snack"] ||
            [name containsString:@"Zoom"] || [name containsString:@"Tooltip"] || [name containsString:@"HUD"] ||
            [name containsString:@"Banner"]) return YES;   // thêm: thông báo thu phóng («Kích thước ban đầu»), toast, tooltip
    }
    return NO;
}

// Tên vùng của một nền mờ: tổ tiên đầu tiên có tên thuộc trình phát / thông báo, không có thì lớp cha trực tiếp
static NSString *AutoACGlassZone(UIView *v) {
    int depth = 0;
    for (UIView *c = v.superview; c != nil && depth < 8; c = c.superview, depth++) {
        NSString *n = NSStringFromClass(c.class);
        if ([c isKindOfClass:UICollectionViewCell.class] || [n containsString:@"CollectionViewCell"]) break;
        for (NSString *k in @[@"Fullscreen", @"Toast", @"Zoom", @"Snack", @"Tooltip", @"Timestamp", @"Overlay", @"Player", @"Watch"])
            if ([n containsString:k]) return [NSString stringWithFormat:@"trình phát · %@", n];
    }
    return [NSString stringWithFormat:@"nền mờ · %@", NSStringFromClass(v.superview.class)];
}
static const void *kGlassStateKey = &kGlassStateKey;
// Ghi nhật ký + sổ kính chỉ khi trạng thái của view này ĐỔI (hàm gọi mỗi lần layout nên phải rẻ)
static void AutoACNoteViewGlass(UIView *frosted, NSInteger state) {
    if (AutoACLogLevel() <= 0) return;   // nhật ký tắt: không làm gì (không đặt cả trạng thái, để bật lại là ghi đúng)
    if ([objc_getAssociatedObject(frosted, kGlassStateKey) integerValue] == state) return;
    objc_setAssociatedObject(frosted, kGlassStateKey, @(state), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSArray<NSString *> *names = @[@"", @"đã áp kính", @"không áp: công tắc kính tắt", @"không áp: ngoài vùng trình phát"];
    AutoACGlassNote(AutoACGlassZone(frosted), names[state], [NSString stringWithFormat:@"%@ khung %@ alpha %.2f", NSStringFromClass(frosted.class), NSStringFromCGRect(frosted.frame), frosted.alpha]);
    static NSMutableDictionary<NSString *, NSNumber *> *chainCount;
    NSString *zoneKey = AutoACGlassZone(frosted);
    if (!chainCount) chainCount = [NSMutableDictionary dictionary];
    NSInteger shown = chainCount[zoneKey].integerValue;
    if (state == 3 && AutoACLogLevel() >= 2 && shown < 2) {   // mỗi vùng chỉ ghi chuỗi cha 2 lần (ô feed dùng lại rất nhiều)
        chainCount[zoneKey] = @(shown + 1);
        NSMutableArray<NSString *> *chain = [NSMutableArray array];
        int d = 0;
        for (UIView *c = frosted.superview; c != nil && d < 8; c = c.superview, d++) [chain addObject:NSStringFromClass(c.class)];
        AutoACLogDetail(@"kính", @"  chuỗi cha: %@", [chain componentsJoinedByString:@" ‹ "]);
    }
}

// Viên "Đoạn hay nhất" (gợi ý xem đoạn nổi bật) ở chế độ toàn màn hình: YouTube tạo ra khung kính này dù
// video không có đoạn nổi bật (khi đó chỉ còn cái khung rỗng, không icon không chữ). Bọc thêm kính lỏng
// của AutoAC lên đúng lúc rỗng đó làm lộ ra một ô kính trống lơ lửng trên trình phát (trông như lỗi hiển thị).
// Bỏ qua kính của AutoAC ở đây, để YouTube tự lo khung này — giống cách chip tên phân cảnh tự co khi hết phân cảnh.
static BOOL AutoACInsideFullscreenActionsTeaser(UIView *view) {
    int depth = 0;
    for (UIView *c = view.superview; c != nil && depth < 10; c = c.superview, depth++) {
        if ([NSStringFromClass(c.class) isEqualToString:@"YTFullscreenActionsView"]) return YES;
    }
    return NO;
}

static void AutoACApplyPlayerGlass(UIView *frosted) {
    UIVisualEffectView *glass = objc_getAssociatedObject(frosted, kAGlassAssoc);
    NSMutableArray<UIView *> *layers = [NSMutableArray array];
    for (NSString *key in @[@"_blurEffectView", @"_overlayView"]) {
        id v = nil;
        @try { v = [frosted valueForKey:key]; } @catch (__unused NSException *e) {}
        if ([v isKindOfClass:UIView.class]) [layers addObject:v];
    }
    if (!(AutoACGlassOn(kGlassPlayerKey) && AutoACInPlayerControls(frosted) && !AutoACInsideFullscreenActionsTeaser(frosted))) {
        if (glass) {
            [glass removeFromSuperview];
            objc_setAssociatedObject(frosted, kAGlassAssoc, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            for (UIView *v in layers) v.alpha = 1.0;
            id savedBg = objc_getAssociatedObject(frosted, kAGlassBgAssoc);
            if (savedBg != nil) {
                frosted.backgroundColor = [savedBg isKindOfClass:UIColor.class] ? savedBg : nil;
                objc_setAssociatedObject(frosted, kAGlassBgAssoc, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        AutoACNoteViewGlass(frosted, AutoACGlassOn(kGlassPlayerKey) ? 3 : 2);
        return;
    }
    if (!glass) {
        glass = AutoACMakeGlassView();
        objc_setAssociatedObject(frosted, kAGlassAssoc, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;   // trình phát luôn nền tối: kính theo giao diện sáng sẽ thành mảng trắng che icon
    for (UIView *v in layers) v.alpha = 0.0;
    if (glass.superview != frosted) [frosted insertSubview:glass atIndex:0];
    AutoACShapeGlass(glass, frosted.bounds);
    if (objc_getAssociatedObject(frosted, kAGlassBgAssoc) == nil) {
        objc_setAssociatedObject(frosted, kAGlassBgAssoc, frosted.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    frosted.backgroundColor = UIColor.clearColor;
    AutoACNoteViewGlass(frosted, 1);
}

// ── Thanh trên: viên kính sau cụm nút bên phải (tìm kiếm, thông báo…) và vòng tròn sau nút nhỏ bên trái (quay lại) ──
static void AutoACPlaceGlassBehind(UIVisualEffectView *glass, UIView *view, CGRect frame, __unused CGFloat radius) {
    UIView *host = view.superview;
    if (!host) return;
    if (glass.superview != host) {
        [glass removeFromSuperview];
        [host insertSubview:glass belowSubview:view];
    } else {
        NSUInteger gi = [host.subviews indexOfObjectIdenticalTo:glass], vi = [host.subviews indexOfObjectIdenticalTo:view];
        if (gi == NSNotFound || vi == NSNotFound || gi + 1 != vi) [host insertSubview:glass belowSubview:view];
    }
    AutoACShapeGlass(glass, frame);
}

static void AutoACCollectControlsUnion(UIView *view, UIView *space, CGRect *rect, NSInteger *count) {
    for (UIView *sub in view.subviews) {
        if (sub.hidden || sub.alpha <= 0.01 || CGRectIsEmpty(sub.bounds)) continue;
        if ([sub isKindOfClass:UIControl.class]) {
            CGRect r = [space convertRect:sub.bounds fromView:sub];
            *rect = *count == 0 ? r : CGRectUnion(*rect, r);
            (*count)++;
            continue;
        }
        AutoACCollectControlsUnion(sub, space, rect, count);
    }
}

static void AutoACUpdateRightGlass(UIView *container) {
    UIVisualEffectView *glass = objc_getAssociatedObject(container, kAGlassAssoc);
    CGRect rect = CGRectZero;
    NSInteger count = 0;
    BOOL on = AutoACGlassOn(kGlassTopKey) && !gACGShortsTabActive && container.window && container.superview && !CGRectIsEmpty(container.bounds);   // Short: kính nền có thể che nút "…" gốc nên không dựng
    if (on) AutoACCollectControlsUnion(container, container, &rect, &count);
    if (!on || count == 0) {
        if (glass) { [glass removeFromSuperview]; objc_setAssociatedObject(container, kAGlassAssoc, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        AutoACGlassNote(@"thanh trên · cụm nút phải", on ? @"không áp: chưa thấy nút" : @"không áp: tắt / Short / chưa vào cửa sổ", nil);
        return;
    }
    if (!glass) {
        glass = AutoACMakeGlassView();
        objc_setAssociatedObject(container, kAGlassAssoc, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *host = container.superview;
    CGRect core = [container convertRect:rect toView:host];   // hộp ôm các nút, toạ độ của host
    CGRect frame = AutoACGlassFrameAround(host, core, 8.0, 4.0, 40.0);   // nới đều, không vượt vùng nhìn thấy nên không bị cắt ở mép trên / phải
    AutoACPlaceGlassBehind(glass, container, frame, MIN(CGRectGetWidth(frame), CGRectGetHeight(frame)) * 0.5);
    AutoACGlassNote(@"thanh trên · cụm nút phải", @"đã áp kính", [NSString stringWithFormat:@"%ld nút", (long)count]);
}

static BOOL AutoACHeaderButtonHasContent(UIButton *b) {
    if (b.hidden || b.alpha <= 0.01) return NO;
    if (b.currentImage || b.currentTitle.length || b.currentBackgroundImage) return YES;
    for (UIView *sub in b.subviews) {
        if (sub.hidden || sub.alpha <= 0.01 || CGRectIsEmpty(sub.bounds)) continue;
        if ([sub isKindOfClass:UIImageView.class] && ((UIImageView *)sub).image) return YES;
    }
    return NO;
}

static void AutoACCollectHeaderButtons(UIView *view, NSMutableArray<UIButton *> *out) {
    for (UIView *sub in view.subviews) {
        if (sub.hidden || sub.alpha <= 0.01 || CGRectIsEmpty(sub.bounds)) continue;
        if ([sub isKindOfClass:UIButton.class] && CGRectGetWidth(sub.bounds) <= 64.0 && CGRectGetHeight(sub.bounds) <= 64.0 &&
            AutoACHeaderButtonHasContent((UIButton *)sub)) { [out addObject:(UIButton *)sub]; continue; }
        AutoACCollectHeaderButtons(sub, out);
    }
}

static void AutoACUpdateHeaderGlass(UIView *header) {
    UIVisualEffectView *glass = objc_getAssociatedObject(header, kAGlassLeftAssoc);
    BOOL on = AutoACGlassOn(kGlassTopKey) && header.window && !CGRectIsEmpty(header.bounds);
    UIButton *best = nil;
    if (on) {
        NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
        AutoACCollectHeaderButtons(header, buttons);
        CGFloat width = CGRectGetWidth(header.bounds), bestX = CGFLOAT_MAX;
        for (UIButton *b in buttons) {
            CGRect f = [header convertRect:b.bounds fromView:b];
            if (CGRectGetMidX(f) >= width * 0.5 || CGRectGetMinX(f) > width * 0.28) continue;
            if (CGRectGetMinX(f) < bestX) { bestX = CGRectGetMinX(f); best = b; }
        }
    }
    if (!best) {
        if (glass) { [glass removeFromSuperview]; objc_setAssociatedObject(header, kAGlassLeftAssoc, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        AutoACGlassNote(@"thanh trên · nút trái", on ? @"không áp: không thấy nút bên trái" : @"không áp: tắt / chưa vào cửa sổ", nil);
        return;
    }
    if (!glass) {
        glass = AutoACMakeGlassView();
        objc_setAssociatedObject(header, kAGlassLeftAssoc, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *host = best.superview;
    if (!host) return;
    CGRect f = [host convertRect:best.bounds fromView:best];
    CGFloat side = MAX(CGRectGetWidth(f), CGRectGetHeight(f));
    CGRect core = CGRectMake(CGRectGetMidX(f) - side * 0.5, CGRectGetMidY(f) - side * 0.5, side, side);
    CGRect frame = AutoACGlassFrameAround(host, core, MAX(0.0, (40.0 - side) * 0.5), MAX(0.0, (40.0 - side) * 0.5), 40.0);   // vòng tròn tối thiểu 40, thu nhỏ đều nếu sát mép
    if (glass.superview != host) { [glass removeFromSuperview]; [host insertSubview:glass belowSubview:best]; }
    AutoACShapeGlass(glass, frame);
    AutoACGlassNote(@"thanh trên · nút trái", @"đã áp kính", nil);
}

// ── Bảng chọn, hộp thoại: nền kính lỏng thay nền đặc ──
static BOOL AutoACColorSolid(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    return c != nil && [c getRed:&r green:&g blue:&b alpha:&a] && a > 0.3;
}

static void AutoACClearELMBackground(UIView *view, UIView *sheet, int depth) {
    if (depth > 4) return;
    for (UIView *sub in view.subviews) {
        if (![NSStringFromClass(sub.class) isEqualToString:@"_ASDisplayView"]) continue;
        if (AutoACColorSolid(sub.backgroundColor) && CGRectGetWidth(sub.bounds) >= CGRectGetWidth(sheet.bounds) * 0.9 &&
            CGRectGetHeight(sub.bounds) >= 40.0) {
            id node = nil;
            @try { node = [sub valueForKey:@"asyncdisplaykit_node"]; } @catch (__unused NSException *e) {}
            if ([node respondsToSelector:@selector(setBackgroundColor:)])
                ((void (*)(id, SEL, id))objc_msgSend)(node, @selector(setBackgroundColor:), UIColor.clearColor);
            else sub.backgroundColor = UIColor.clearColor;
        }
        AutoACClearELMBackground(sub, sheet, depth + 1);
    }
}

static void AutoACClearSheetBackgrounds(UIView *view, UIView *sheet, UIView *glass, int depth) {
    if (depth > 10) return;
    static NSSet<NSString *> *containers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        containers = [NSSet setWithArray:@[@"YTDraggableView", @"YTDialogContainerScrollView", @"GOODialogView", @"YTContextualWrapView",
                                           @"YTActionSheetHeaderView", @"UIScrollView", @"GOODialogContentView", @"YTMinimumWidthDialogView"]];
    });
    for (UIView *sub in view.subviews) {
        if (sub == glass) continue;
        NSString *name = NSStringFromClass(sub.class);
        if ([name hasSuffix:@"ELMView"]) { AutoACClearELMBackground(sub, sheet, 0); continue; }
        if ([name hasPrefix:@"_AS"] || [name hasPrefix:@"AS"]) continue;
        if ([containers containsObject:name] && AutoACColorSolid(sub.backgroundColor)) sub.backgroundColor = UIColor.clearColor;
        AutoACClearSheetBackgrounds(sub, sheet, glass, depth + 1);
    }
}

static void AutoACApplyPanelGlass(UIView *sheet, CGFloat fallbackRadius, BOOL allCorners) {
    UIVisualEffectView *glass = objc_getAssociatedObject(sheet, kAGlassAssoc);
    if (!glass) {
        glass = AutoACMakeGlassView();
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(sheet, kAGlassAssoc, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glass.superview != sheet) [sheet insertSubview:glass atIndex:0];
    else if (sheet.subviews.firstObject != glass) [sheet sendSubviewToBack:glass];
    glass.frame = sheet.bounds;
    AutoACGlassNote(@"bảng chọn / hộp thoại", @"đã áp kính", NSStringFromClass(sheet.class));
    CGFloat radius = sheet.layer.cornerRadius > 0.0 ? sheet.layer.cornerRadius : fallbackRadius;
    glass.layer.cornerRadius = radius;
    glass.layer.maskedCorners = allCorners ? (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner)
        : (sheet.layer.cornerRadius > 0.0 ? sheet.layer.maskedCorners : (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner));
    sheet.backgroundColor = UIColor.clearColor;
    AutoACClearSheetBackgrounds(sheet, sheet, glass, 0);
}

static void AutoACClearShadows(UIView *view, UIView *stop) {
    for (UIView *c = view; c != nil && c != stop; c = c.superview) if (c.layer.shadowOpacity > 0.0) c.layer.shadowOpacity = 0.0;
}

static void AutoACApplySheetGlass(UIViewController *controller) {
    if (!AutoACGlassOn(kGlassSheetKey) || !controller.isViewLoaded) return;
    UIView *sheet = AutoACFindClass(controller.view, @"YTDraggableView", 8);
    if (!sheet) {
        sheet = AutoACFindClass(controller.view, @"YTContextualWrapView", 8);
        if (sheet) AutoACClearShadows(sheet, controller.view.window);
    }
    if (!sheet || CGRectIsEmpty(sheet.bounds)) return;
    AutoACApplyPanelGlass(sheet, 24.0, NO);
}

static void AutoACApplyModalGlass(UIView *modal) {
    if (!AutoACGlassOn(kGlassSheetKey) || !modal.window) return;
    UIView *dialog = nil;
    @try { dialog = [modal valueForKey:@"_dialogView"]; } @catch (__unused NSException *e) {}
    if (![dialog isKindOfClass:UIView.class] || CGRectIsEmpty(dialog.bounds)) return;
    AutoACClearShadows(dialog, modal.superview);
    dialog.layer.shadowOpacity = 0.0;
    AutoACApplyPanelGlass(dialog, 28.0, YES);
    if (dialog.layer.cornerRadius < 12.0) { dialog.layer.cornerRadius = 28.0; dialog.layer.cornerCurve = kCACornerCurveContinuous; }
    dialog.clipsToBounds = YES;
}

static void AutoACApplySheetGlassLater(UIViewController *controller) {
    __weak UIViewController *weak = controller;
    for (NSNumber *delay in @[@0.05, @0.15, @0.3, @0.6, @1.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *c = weak;
            if (c && c.view.window) AutoACApplySheetGlass(c);
        });
    }
}

// ── Thông báo thu phóng của YouTube («Kích thước ban đầu» / «Phóng to để lấp đầy»): lúc có kính lúc không ──
// Viên thuốc này có khi là YTFrostedGlassView (hook ở trên lo), có khi chỉ là UIView nền tối + YTLabel nên không qua hook đó.
// Ở đây nhận diện theo chính CHỮ của nhãn, tìm khung bao quanh nhãn rồi gắn kính Auto Layout (bám cạnh khung nên không lệch lúc animate).
static BOOL AutoACIsZoomToastText(NSString *t) {
    if (t.length == 0 || t.length > 40) return NO;
    for (NSString *k in @[@"Kích thước", @"Original size", @"Zoom to fill", @"Phóng to để lấp đầy"]) if ([t containsString:k]) return YES;
    return NO;
}

static const void *kToastGlassKey = &kToastGlassKey;
static const void *kToastTickKey = &kToastTickKey;
static const void *kToastBoxKey = &kToastBoxKey;

// Hộp tối của thông báo: nhãn chính nó hoặc view bao sát nhãn (≤ nhãn + 24pt) có nền tô màu. Kính phải khớp ĐÚNG hộp này và nền tối phải được xoá,
// nếu không sẽ thành hai lớp chồng nhau (kính bo tròn to bên ngoài, hộp tối nhỏ lọt bên trong).
static BOOL AutoACHasFill(UIView *v) {
    CGFloat a = 0;
    if (v.backgroundColor && [v.backgroundColor getRed:NULL green:NULL blue:NULL alpha:&a] && a > 0.04) return YES;
    if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.04) return YES;
    return NO;
}
static void AutoACClearFill(UIView *v) {
    if (!v) return;
    if (v.backgroundColor) v.backgroundColor = UIColor.clearColor;
    if (v.layer.backgroundColor) v.layer.backgroundColor = NULL;
}
static UIView *AutoACToastBox(UIView *label) {
    UIView *tight = nil;
    int depth = 0;
    for (UIView *v = label; v != nil && depth < 4; v = v.superview, depth++) {
        if (v != label && (CGRectGetWidth(v.bounds) > CGRectGetWidth(label.bounds) + 24.0 || CGRectGetHeight(v.bounds) > CGRectGetHeight(label.bounds) + 24.0)) break;
        if (AutoACHasFill(v)) return v;   // có nền tô màu: đây là hộp tối
        tight = v;
    }
    return tight ?: label;
}

static void AutoACToastSync(UIView *label) {
    UIVisualEffectView *glass = objc_getAssociatedObject(label, kToastGlassKey);
    NSPointerArray *boxRef = objc_getAssociatedObject(label, kToastBoxKey);
    UIView *box = boxRef.count ? (__bridge UIView *)[boxRef pointerAtIndex:0] : nil;
    if (box) AutoACClearFill(box);   // YouTube đặt lại nền tối mỗi lần hiện/animate: xoá lại
    if (!glass) return;
    BOOL visible = label.window != nil && !label.hidden && label.alpha > 0.01 && !CGRectIsEmpty(label.bounds);
    glass.alpha = visible ? label.alpha : 0.0;
    glass.hidden = !visible;
}

static void AutoACZoomToastCheck(UIView *label) {
    if (!AutoACGlassOn(kGlassPlayerKey) || label.window == nil) return;   // (kính vẫn áp bình thường dù nhật ký tắt; chỉ phần ghi bị bỏ)
    NSString *text = nil;
    if ([label isKindOfClass:UILabel.class]) text = ((UILabel *)label).text;
    else if ([label respondsToSelector:@selector(text)]) { @try { text = [label valueForKey:@"text"]; } @catch (__unused NSException *e) {} }
    if (!AutoACIsZoomToastText(text)) return;
    UIView *box = AutoACToastBox(label);
    // Có YTFrostedGlassView bao quanh (hook nền mờ trình phát đã làm kính): chỉ xoá hộp tối bên trong để không còn hai lớp
    BOOL frostedAround = NO;
    int depth = 0;
    for (UIView *v = label; v != nil && depth < 5 && !frostedAround; v = v.superview, depth++)
        for (UIView *sub in v.subviews) if ([NSStringFromClass(sub.class) isEqualToString:@"YTFrostedGlassView"]) { frostedAround = YES; break; }
    NSPointerArray *boxRef = [NSPointerArray weakObjectsPointerArray];   // tham chiếu yếu: hộp có thể chính là nhãn, giữ mạnh sẽ thành vòng giữ
    [boxRef addPointer:(__bridge void *)box];
    objc_setAssociatedObject(label, kToastBoxKey, boxRef, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AutoACClearFill(box);
    if (frostedAround) {
        AutoACGlassNote(@"thông báo zoom", @"kính của nền mờ trình phát; đã xoá hộp tối bên trong", NSStringFromClass(box.class));
    } else if (box != label) {
        // Hộp là view bao: kính Auto Layout bám đúng khung hộp, bo theo hộp
        UIVisualEffectView *g = AutoACAttachGlassBackground(box, MAX(box.layer.cornerRadius, 8.0), YES, nil);
        g.alpha = 1.0;
        AutoACGlassNote(@"thông báo zoom", @"đã áp kính khớp hộp tối", [NSString stringWithFormat:@"%@ %@ bo %.0f", NSStringFromClass(box.class), NSStringFromCGRect(box.frame), box.layer.cornerRadius]);
    } else {
        // Hộp chính là nhãn (nền tô ngay trên nhãn): kính làm anh em ngay dưới nhãn, bám sát cạnh nhãn
        UIView *host = label.superview;
        if (!host) return;
        UIVisualEffectView *glass = objc_getAssociatedObject(label, kToastGlassKey);
        if (!glass) {
            glass = AutoACMakeGlassEx(MAX(label.layer.cornerRadius, 8.0), NO, nil);
            glass.userInteractionEnabled = NO;
            glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            objc_setAssociatedObject(label, kToastGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (glass.superview != host) {
            [glass removeFromSuperview];
            [host insertSubview:glass belowSubview:label];
            [NSLayoutConstraint activateConstraints:@[
                [glass.leadingAnchor constraintEqualToAnchor:label.leadingAnchor],
                [glass.trailingAnchor constraintEqualToAnchor:label.trailingAnchor],
                [glass.topAnchor constraintEqualToAnchor:label.topAnchor],
                [glass.bottomAnchor constraintEqualToAnchor:label.bottomAnchor],
            ]];
        }
        AutoACToastSync(label);
        AutoACGlassNote(@"thông báo zoom", @"đã áp kính khớp nhãn", [NSString stringWithFormat:@"nhãn %@ %@ bo %.0f", NSStringFromClass(label.class), NSStringFromCGRect(label.frame), label.layer.cornerRadius]);
    }
    // Alpha / nền của thông báo đổi bằng animation không qua hook: đồng bộ lại mỗi 50ms tới khi tắt hẳn (tối đa ~6 giây)
    NSInteger tick = [objc_getAssociatedObject(label, kToastTickKey) integerValue];
    objc_setAssociatedObject(label, kToastTickKey, @(tick + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weak = label;
    NSInteger myTick = tick + 1;
    for (NSInteger i = 1; i <= 120; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *l = weak;
            if (!l || [objc_getAssociatedObject(l, kToastTickKey) integerValue] != myTick) return;   // có lượt mới hơn thì lượt này thôi
            AutoACToastSync(l);
        });
    }
    if (AutoACLogLevel() >= 2) {
        NSMutableArray<NSString *> *chain = [NSMutableArray array];
        int d = 0;
        for (UIView *c = label; c != nil && d < 8; c = c.superview, d++)
            [chain addObject:[NSString stringWithFormat:@"%@%@ %.0fx%.0f", NSStringFromClass(c.class), AutoACHasFill(c) ? @"(nền)" : @"", CGRectGetWidth(c.bounds), CGRectGetHeight(c.bounds)]];
        AutoACLogDetail(@"kính", @"  thông báo zoom, chuỗi: %@", [chain componentsJoinedByString:@" ‹ "]);
    }
}

void AutoACInstallGlassChromeHooks(void) {
    if (!ACGLiquidGlassAvailable()) return;
    // Trình phát
    for (NSString *name in @[@"layoutSubviews", @"didMoveToWindow"]) {
        AutoACHook(@"YTFrostedGlassView", name, NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIView *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                if (selector == @selector(didMoveToWindow) && self_.window) [self_ setNeedsLayout];
                AutoACApplyPlayerGlass(self_);
            };
        });
    }
    // Thông báo thu phóng (nhãn YTLabel): chỉ hook lúc đổi chữ / vào cửa sổ, kiểm tra rẻ (độ dài chữ) trước khi làm gì
    AutoACHook(@"YTLabel", @"didMoveToWindow", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_) {
            if (original) ((void (*)(id, SEL))original)(self_, selector);
            AutoACZoomToastCheck(self_);
        };
    });
    for (NSString *name in @[@"setText:", @"setAttributedText:"]) {
        AutoACHook(@"YTLabel", name, NO, "v", ^id(IMP original, SEL selector) {
            return ^void(UIView *self_, id value) {
                if (original) ((void (*)(id, SEL, id))original)(self_, selector, value);
                AutoACZoomToastCheck(self_);
            };
        });
    }
    // Thanh trên
    for (NSString *name in @[@"layoutSubviews", @"didMoveToWindow", @"didMoveToSuperview"]) {
        AutoACHook(@"YTRightNavigationButtons", name, NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIView *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                AutoACUpdateRightGlass(self_);
            };
        });
    }
    for (NSString *name in @[@"layoutSubviews", @"didMoveToWindow"]) {
        AutoACHook(@"YTHeaderView", name, NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIView *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                AutoACUpdateHeaderGlass(self_);
            };
        });
    }
    // Bảng chọn (view controller)
    for (NSString *cls in @[@"YTBottomSheetController", @"YTContextualSheetViewController"]) {
        AutoACHook(cls, @"viewWillLayoutSubviews", NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIViewController *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                if (!AutoACGlassOn(kGlassSheetKey)) return;
                __weak UIViewController *weak = self_;
                dispatch_async(dispatch_get_main_queue(), ^{ if (weak) AutoACApplySheetGlass(weak); });
            };
        });
        AutoACHook(cls, @"viewWillAppear:", NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIViewController *self_, BOOL animated) {
                if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, animated);
                if (!AutoACGlassOn(kGlassSheetKey)) return;
                [self_.view layoutIfNeeded];
                AutoACApplySheetGlass(self_);
            };
        });
        AutoACHook(cls, @"viewDidAppear:", NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIViewController *self_, BOOL animated) {
                if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, animated);
                AutoACApplySheetGlass(self_);
                AutoACApplySheetGlassLater(self_);
            };
        });
    }
    AutoACHook(@"YTContextualSheetPresentationController", @"presentationTransitionWillBegin", NO, NULL, ^id(IMP original, SEL selector) {
        return ^void(UIPresentationController *self_) {
            if (original) ((void (*)(id, SEL))original)(self_, selector);
            UIViewController *presented = self_.presentedViewController;
            [presented.view layoutIfNeeded];
            AutoACApplySheetGlass(presented);
        };
    });
    AutoACHook(@"YTContextualSheetPresentationController", @"containerViewDidLayoutSubviews", NO, NULL, ^id(IMP original, SEL selector) {
        return ^void(UIPresentationController *self_) {
            if (original) ((void (*)(id, SEL))original)(self_, selector);
            AutoACApplySheetGlass(self_.presentedViewController);
        };
    });
    // Hộp thoại
    for (NSArray<NSString *> *entry in @[@[@"GOOAlertView", @"layoutSubviews"], @[@"GOOAlertView", @"revealDialog"],
                                         @[@"YTAlertView", @"layoutSubviews"],
                                         @[@"YTReportFormModalAlertView", @"layoutSubviews"], @[@"YTReportFormModalAlertView", @"revealDialog"],
                                         @[@"GOOModalView", @"show"], @[@"GOOModalView", @"reposition"]]) {
        AutoACHook(entry[0], entry[1], NO, NULL, ^id(IMP original, SEL selector) {
            return ^void(UIView *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                AutoACApplyModalGlass(self_);
            };
        });
    }
}

// ── Nhật ký thao tác trên màn hình: chạm, giữ, vuốt, thu phóng (nhóm "thao tác") ──
// Ghi tên lớp view bị chạm, mã nhận diện (accessibilityIdentifier) và 2 view cha có tên riêng. Mức chi tiết thêm nhãn chữ (cắt 18 ký tự).
// Không ghi nội dung gõ vào ô nhập. Chỉ xử lý pha bắt đầu / kết thúc nên rất rẻ.
static NSMapTable<UITouch *, NSDictionary *> *gTouchStart;
static NSString *AutoACViewBrief(UIView *v) {
    if (!v) return @"?";
    static NSSet<NSString *> *generic;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ generic = [NSSet setWithArray:@[@"UIView", @"_ASDisplayView", @"UIViewControllerWrapperView", @"UIDropShadowView", @"UITransitionView", @"UIWindow", @"_UIVisualEffectContentView"]]; });
    NSMutableString *out = [NSMutableString stringWithString:NSStringFromClass(v.class)];
    NSString *ident = v.accessibilityIdentifier;
    if (ident.length) [out appendFormat:@" #%@", ident.length > 40 ? [ident substringToIndex:40] : ident];
    if (AutoACLogLevel() >= 2 && v.accessibilityLabel.length) {
        NSString *l = v.accessibilityLabel;
        [out appendFormat:@" «%@»", l.length > 18 ? [[l substringToIndex:18] stringByAppendingString:@"…"] : l];
    }
    int shown = 0, depth = 0;
    for (UIView *c = v.superview; c != nil && shown < 2 && depth < 10; c = c.superview, depth++) {
        NSString *n = NSStringFromClass(c.class);
        if ([generic containsObject:n]) continue;
        [out appendFormat:@" ‹ %@", n];
        shown++;
    }
    return out;
}

static void AutoACTouchLog(UIWindow *window, UIEvent *event) {
    if (event.type != UIEventTypeTouches || AutoACLogLevel() <= 0) return;
    NSSet<UITouch *> *touches = event.allTouches;
    for (UITouch *t in touches) {
        if (t.phase == UITouchPhaseBegan) {
            if (!gTouchStart) gTouchStart = [NSMapTable weakToStrongObjectsMapTable];
            [gTouchStart setObject:@{@"p": [NSValue valueWithCGPoint:[t locationInView:window]], @"t": @(CACurrentMediaTime()),
                                     @"v": AutoACViewBrief(t.view), @"f": @(touches.count)} forKey:t];
        } else if (t.phase == UITouchPhaseEnded || t.phase == UITouchPhaseCancelled) {
            NSDictionary *info = [gTouchStart objectForKey:t];
            if (!info) continue;
            [gTouchStart removeObjectForKey:t];
            if (t.phase == UITouchPhaseCancelled) continue;
            CGPoint p0 = [info[@"p"] CGPointValue], p1 = [t locationInView:window];
            CGFloat dx = p1.x - p0.x, dy = p1.y - p0.y, dist = hypot(dx, dy);
            double dur = CACurrentMediaTime() - [info[@"t"] doubleValue];
            NSString *orient = CGRectGetWidth(window.bounds) > CGRectGetHeight(window.bounds) ? @"ngang" : @"dọc";
            NSString *fingers = [info[@"f"] integerValue] >= 2 ? [NSString stringWithFormat:@" · %ld ngón", (long)[info[@"f"] integerValue]] : @"";
            if (dist < 10.0 && dur < 0.5)
                AutoACLog(@"thao tác", @"chạm (%.0f,%.0f) %@ · %@%@", p0.x, p0.y, info[@"v"], orient, fingers);
            else if (dist < 10.0)
                AutoACLog(@"thao tác", @"giữ %.1fs (%.0f,%.0f) %@ · %@%@", dur, p0.x, p0.y, info[@"v"], orient, fingers);
            else {
                NSString *dir = fabs(dx) > fabs(dy) ? (dx > 0 ? @"phải" : @"trái") : (dy > 0 ? @"xuống" : @"lên");
                AutoACLog(@"thao tác", @"vuốt %@ %.0fpt %.2fs từ (%.0f,%.0f) %@ · %@%@", dir, dist, dur, p0.x, p0.y, info[@"v"], orient, fingers);
            }
        }
    }
}

void AutoACInstallTouchLogHook(void) {
    AutoACHook(@"UIWindow", @"sendEvent:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIWindow *self_, UIEvent *event) {
            @try { AutoACTouchLog(self_, event); } @catch (__unused NSException *e) {}
            if (original) ((void (*)(id, SEL, id))original)(self_, selector, event);
        };
    });
}

void AutoACInstallContentHooks(void) {
    AutoACInstallTouchLogHook();
    if ([kPrefs boolForKey:kDiagKey]) AutoACStallWatchSet(YES);
    AutoACInstallShortsShelfHooks();
    AutoACHook(@"_ASDisplayView", @"didMoveToWindow", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_) {
            if (original) ((void (*)(id, SEL))original)(self_, selector);
            AutoACApplyContentRules(self_);
        };
    });
    AutoACHook(@"_ASDisplayView", @"setAccessibilityLabel:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_, NSString *label) {
            if (original) ((void (*)(id, SEL, id))original)(self_, selector, label);
            AutoACAttachDownloadOverlay(self_);   // nút Tải xuống nhận nhãn sau khi đã xuất hiện
        };
    });
    AutoACHook(@"_ASDisplayView", @"setAccessibilityIdentifier:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_, NSString *identifier) {
            if (original) ((void (*)(id, SEL, id))original)(self_, selector, identifier);
            AutoACApplyContentRules(self_);
        };
    });
    for (NSString *cls in @[@"YTReelPausedStateCarouselView", @"YTReelPlayerPausedStateView"]) {
        AutoACHook(cls, @"layoutSubviews", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(UIView *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                AutoACSetOwnedHidden(self_, [kPrefs boolForKey:kShortsPauseCardKey]);
            };
        });
    }
}

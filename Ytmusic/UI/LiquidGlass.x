// Liquid Glass (iOS 26+) for YouTube Music. GPL-3.0.
// Approach taken from AutoAC: switch on the app's own Liquid Glass UI, and draw fallbacks only where needed.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
FOUNDATION_EXPORT void YTMULog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2); // Core/YTMULog.m

// Sizes in points, measured from the reference screenshot (@3x).
static const CGFloat kSide     = 21;  // margin from screen edges
static const CGFloat kMaxW     = 430; // limit in landscape
static const CGFloat kMiniH    = 56;  // mini player height
static const CGFloat kMiniGap  = 8;   // mini player to bottom of its container
@interface YTQTMButton : UIButton
@end

static const CGFloat kArt      = 40;  // round artwork diameter

// Glass look: raise alpha for darker glass, lower it for clearer glass.
static const CGFloat kTintWhite = 0.14;
static const CGFloat kTintAlpha = 0.60;

static BOOL glassOn(void) {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
    return [d[@"YTMUltimateIsEnabled"] boolValue] && [d[@"liquidGlass"] boolValue] && NSClassFromString(@"UIGlassEffect") != nil;
}

static char kPane, kSelected, kDock, kAppSel, kDump;

// Keeps one glass pane behind the host's own content.
static void addGlass(UIView *host, CGRect frame) {
    UIVisualEffectView *pane = objc_getAssociatedObject(host, &kPane);
    if (!pane) {
        Class cls = NSClassFromString(@"UIGlassEffect");
        SEL sel = NSSelectorFromString(@"effectWithStyle:");
        if (![cls respondsToSelector:sel]) return;
        UIVisualEffect *(*make)(id, SEL, NSInteger) = (void *)[cls methodForSelector:sel];
        UIVisualEffect *glass = make(cls, sel, 1); // 1 = clear
        @try { [glass setValue:[UIColor colorWithWhite:kTintWhite alpha:kTintAlpha] forKey:@"tintColor"]; } @catch (NSException *e) {}
        pane = [[UIVisualEffectView alloc] initWithEffect:glass];
        pane.userInteractionEnabled = NO;
        pane.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        pane.clipsToBounds = YES;
        pane.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(host, &kPane, pane, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (host.subviews.firstObject != pane) [host insertSubview:pane atIndex:0];
    pane.frame = frame;
    pane.layer.cornerRadius = frame.size.height / 2;
}

static void clearBackgrounds(UIView *view, int depth) {
    if (depth < 0 || [view isKindOfClass:[UIVisualEffectView class]]) return;
    view.backgroundColor = [UIColor clearColor];
    for (UIView *sub in view.subviews) clearBackgrounds(sub, depth - 1);
}

static void findViews(UIView *root, Class cls, NSMutableArray *out) {
    for (UIView *s in root.subviews) {
        if ([s isKindOfClass:cls]) [out addObject:s];
        else findViews(s, cls, out);
    }
}

static UIButton *itemButton(UIView *item) {
    UIButton *b = nil;
    @try { b = [item valueForKey:@"navigationButton"]; } @catch (NSException *e) {}
    return [b isKindOfClass:[UIButton class]] ? b : nil;
}

static NSString *itemTitle(UIView *item) {
    UIButton *b = itemButton(item);
    for (NSString *t in @[b.currentTitle ?: @"", b.currentAttributedTitle.string ?: @"", b.accessibilityLabel ?: @"", item.accessibilityLabel ?: @""]) {
        if (t.length) return t;
    }
    return @"";
}

// The "Upgrade" (Premium) tab, matched by its name because its identifier varies.
static BOOL isUpgradeTab(UIView *item) {
    NSString *t = itemTitle(item).lowercaseString.precomposedStringWithCanonicalMapping;
    for (NSString *k in @[@"nâng cấp", @"upgrade", @"premium"]) {
        if ([t containsString:k.precomposedStringWithCanonicalMapping]) return YES;
    }
    return NO;
}

#pragma mark - Tab bar
// A system UITabBar over the app's own bar, after Retrine (github.com/oneulddu/Retrine, GPL-3.0):
// UIKit draws the floating glass and the lens that slides between tabs; taps are passed to the app's buttons.

@interface YTPivotBarViewController : UIViewController
- (void)selectItemWithPivotIdentifier:(id)identifier;
@end

static id safeValue(id object, NSString *key) {
    @try { return [object valueForKey:key]; } @catch (NSException *e) { return nil; }
}

// The tab's identifier: from the item itself, else from the bar's list in the same order.
static NSString *pivotIdentifierAt(UIView *bar, UIView *item, NSInteger index) {
    id own = safeValue(safeValue(item, @"renderer"), @"pivotIdentifier");
    if ([own isKindOfClass:[NSString class]] && [own length]) return own;
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (id wrapper in safeValue(safeValue(bar, @"renderer"), @"itemsArray")) {
        id identifier = safeValue(safeValue(wrapper, @"pivotBarItemRenderer"), @"pivotIdentifier");
        if ([identifier isKindOfClass:[NSString class]] && [identifier length] && ![identifier isEqualToString:@"SPunlimited"]) [all addObject:identifier];
    }
    return index < (NSInteger)all.count ? all[index] : nil;
}

@interface YTMUGlassDock : UITabBar <UITabBarDelegate>
@property (nonatomic, strong) NSArray<UIView *> *sources;
@end

static UIImage *dockIcon(UIImage *image) {
    if (!image) return nil;
    CGFloat side = 24, k = side / MAX(image.size.width, image.size.height);
    CGSize size = CGSizeMake(image.size.width * k, image.size.height * k);
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [image drawInRect:(CGRect){CGPointZero, size}];
    }];
    return [out imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@implementation YTMUGlassDock
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    if (item.tag < 0 || item.tag >= (NSInteger)self.sources.count) return;
    UIView *source = self.sources[item.tag];
    [itemButton(source) sendActionsForControlEvents:UIControlEventTouchUpInside];
    // The button alone does not change page in YouTube Music: ask the controller too.
    NSString *identifier = pivotIdentifierAt(self.superview, source, item.tag);
    if (!identifier) return;
    for (UIResponder *r = self.superview; r; r = r.nextResponder) {
        if ([r respondsToSelector:@selector(selectItemWithPivotIdentifier:)] && [r isKindOfClass:[UIViewController class]]) {
            [(YTPivotBarViewController *)r selectItemWithPivotIdentifier:identifier];
            break;
        }
    }
}
@end

static BOOL isSelectedItem(UIView *item) {
    UIButton *btn = itemButton(item);
    return [objc_getAssociatedObject(item, &kSelected) boolValue] || btn.selected ||
        (btn.accessibilityTraits & UIAccessibilityTraitSelected) || (item.accessibilityTraits & UIAccessibilityTraitSelected);
}

static void updateDock(UIView *v, NSArray<UIView *> *sources) {
    YTMUGlassDock *dock = objc_getAssociatedObject(v, &kDock);
    if (!dock) {
        dock = [[YTMUGlassDock alloc] initWithFrame:v.bounds];
        dock.delegate = dock;
        dock.tintColor = [UIColor labelColor];
        objc_setAssociatedObject(v, &kDock, dock, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    dock.sources = sources;
    dock.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

    NSMutableArray<UITabBarItem *> *items = [NSMutableArray array];
    BOOL changed = dock.items.count != sources.count;
    NSInteger selected = -1;
    for (NSUInteger i = 0; i < sources.count; i++) {
        UIButton *btn = itemButton(sources[i]);
        NSString *title = itemTitle(sources[i]);
        if (!changed && (![dock.items[i].title isEqualToString:title] || (!dock.items[i].image && [btn imageForState:UIControlStateNormal]))) changed = YES;
        if (isSelectedItem(sources[i])) selected = i;
    }
    if (changed) {
        NSUInteger kept = dock.selectedItem ? [dock.items indexOfObject:dock.selectedItem] : NSNotFound;
        for (NSUInteger i = 0; i < sources.count; i++) {
            UIButton *btn = itemButton(sources[i]);
            UIImage *normal = [btn imageForState:UIControlStateNormal] ?: btn.currentImage;
            UIImage *filled = [btn imageForState:UIControlStateSelected] ?: normal;
            UIImage *icon = dockIcon(normal), *picked = dockIcon(filled);
            if ([pivotIdentifierAt(v, sources[i], i) isEqualToString:@"FEytmu_downloads"]) {
                // Ảnh của tab này do tweak thêm, app không phải lúc nào cũng nạp được.
                icon = [UIImage systemImageNamed:@"arrow.down.square"];
                picked = [UIImage systemImageNamed:@"arrow.down.square.fill"];
            }
            UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:itemTitle(sources[i]) image:icon selectedImage:picked];
            item.tag = i;
            [items addObject:item];
        }
        dock.items = items;
        if (kept < items.count) dock.selectedItem = items[kept];
    }
    // Follow the app only when its selection changes, so a stale value can't pull the dock back to Home.
    NSNumber *before = objc_getAssociatedObject(dock, &kAppSel);
    BOOL moved = !before || before.integerValue != selected;
    if (selected >= 0 && selected < (NSInteger)dock.items.count && (moved || !dock.selectedItem)) dock.selectedItem = dock.items[selected];
    objc_setAssociatedObject(dock, &kAppSel, @(selected), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    for (UIView *s in v.subviews) {
        if (s == dock) continue;
        s.alpha = 0;
        s.userInteractionEnabled = NO;
    }
    if (dock.superview != v) [v addSubview:dock];
    [v bringSubviewToFront:dock];
    CGFloat h = MAX([dock sizeThatFits:v.bounds.size].height, 49);
    dock.frame = CGRectMake(0, v.bounds.size.height - h, v.bounds.size.width, h);
}

%hook YTPivotBarView
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;

    NSDictionary *prefs = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
    if (![prefs[@"YTMUltimateIsEnabled"] boolValue]) return;

    NSMutableArray<UIView *> *all = [NSMutableArray array];
    findViews(v, NSClassFromString(@"YTPivotBarItemView"), all);
    NSMutableArray<UIView *> *tabs = [NSMutableArray array];
    for (UIView *item in all) if (!isUpgradeTab(item)) [tabs addObject:item];
    // Never empty the bar: a match on every tab means the name check is wrong.
    if (!tabs.count) tabs = all;
    for (UIView *item in all) if (![tabs containsObject:item]) item.hidden = YES;

    // Ghi lại tên các tab cho trang "Sắp xếp tab".
    NSMutableArray<NSDictionary *> *known = [NSMutableArray array];
    for (NSUInteger i = 0; i < tabs.count; i++) {
        NSString *identifier = pivotIdentifierAt(v, tabs[i], i), *name = itemTitle(tabs[i]);
        if (identifier && name.length) [known addObject:@{@"id": identifier, @"title": name}];
    }
    if (known.count == tabs.count && ![known isEqualToArray:[[NSUserDefaults standardUserDefaults] arrayForKey:@"YTMUKnownTabs"]]) {
        [[NSUserDefaults standardUserDefaults] setObject:known forKey:@"YTMUKnownTabs"];
    }

    if (!glassOn() || v.bounds.size.width <= 0 || !tabs.count) return;
    [tabs filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *i, NSDictionary *b) { return !i.hidden; }]];
    [tabs sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat x1 = [a convertRect:a.bounds toView:v].origin.x;
        CGFloat x2 = [b convertRect:b.bounds toView:v].origin.x;
        return x1 < x2 ? NSOrderedAscending : (x1 > x2 ? NSOrderedDescending : NSOrderedSame);
    }];
    if (!tabs.count) return;
    v.backgroundColor = [UIColor clearColor];
    v.clipsToBounds = NO;
    updateDock(v, tabs);
}
%end

%hook YTPivotBarItemView
- (void)setSelected:(BOOL)selected {
    %orig;
    objc_setAssociatedObject(self, &kSelected, @(selected), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIView *p = ((UIView *)self).superview; p; p = p.superview) {
        if ([p isKindOfClass:NSClassFromString(@"YTPivotBarView")]) { [p setNeedsLayout]; break; }
    }
}
%end

// Keep the dock's selection in step when the app changes tab by itself.

%hook YTPivotBarViewController
- (void)selectItemWithPivotIdentifier:(id)identifier {
    %orig;
    UIView *root = self.view;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableArray *bars = [NSMutableArray array];
        findViews(root, NSClassFromString(@"YTPivotBarView"), bars);
        [root setNeedsLayout];
        for (UIView *bar in bars) [bar setNeedsLayout];
    });
}
%end

#pragma mark - Toasts

%hook MDCSnackbarMessageView
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    if (!glassOn()) return;
    clearBackgrounds(v, 1);
    addGlass(v, v.bounds);
    UIVisualEffectView *pane = objc_getAssociatedObject(v, &kPane);
    pane.layer.cornerRadius = 18;
}
%end

#pragma mark - Mini player

// Class name not verified against a current IPA; the hook does nothing if it is absent.
@interface YTMMiniPlayerViewController : UIViewController
@end

static void styleMini(UIView *view, CGSize size, int depth) {
    for (UIView *s in view.subviews) {
        if ([s isKindOfClass:[UIVisualEffectView class]]) continue;
        CGSize b = s.bounds.size;
        if (b.height > 1 && b.height <= 4 && b.width > size.width / 2) {
            // Progress line, kept inside the capsule's curve
            s.frame = CGRectMake(18, view.bounds.size.height - 3, view.bounds.size.width - 36, 2);
        } else if (depth > 0) {
            styleMini(s, size, depth - 1);
        }
    }
}

// The artwork is drawn by the player (watch view), not by the mini player, so it is fitted from there.
@interface YTMWatchView : UIView
@property (readonly, nonatomic) BOOL isExpanded;
@end

static __weak UIView *gMini;
static __weak YTMWatchView *gWatch;
static NSHashTable<UIView *> *gArt;

static NSHashTable<UIView *> *gHidden;

// Khung chứa ảnh/video của mini player là khung cha của YTPlayerView (40x40 với bài hát, 69x69 lệch trái với video).
static __weak UIView *gBox;

static UIView *findClass(UIView *root, NSString *name) {
    if ([NSStringFromClass(root.class) isEqualToString:name]) return root;
    for (UIView *s in root.subviews) {
        UIView *hit = findClass(s, name);
        if (hit) return hit;
    }
    return nil;
}

// Ảnh nhỏ trên các thẻ vuốt đổi bài nằm ngay sau khung tròn: ẩn đi, đồng thời đọc xem ảnh có phải tỉ lệ video.
static void hideCellPictures(UIView *root, BOOL inCell, BOOL *wide) {
    for (UIView *s in root.subviews) {
        NSString *name = NSStringFromClass(s.class);
        if (inCell && [name isEqualToString:@"YTImageView"]) {
            CGRect r = [s convertRect:s.bounds toView:nil];
            if (r.origin.x > 0 && r.origin.x < 120 && r.size.width > r.size.height * 1.3) *wide = YES;
            s.alpha = 0;
            [gHidden addObject:s];
            continue;
        }
        hideCellPictures(s, inCell || [name isEqualToString:@"YTMPlaylistPanelVideoCell"], wide);
    }
}

static BOOL fitPlayerBox(UIView *watch, CGRect mini) {
    UIView *box = findClass(watch, @"YTPlayerView").superview;
    if (!box) return NO;
    CGRect r = [box convertRect:box.bounds toView:nil];
    if (r.size.width <= 0 || r.size.width > 120 || fabs(CGRectGetMidY(r) - CGRectGetMidY(mini)) > 30) return NO;
    if (!gHidden) gHidden = [NSHashTable weakObjectsHashTable];
    BOOL wide = NO;
    hideCellPictures(watch, NO, &wide);
    CGFloat zoom = wide ? 16.0 / 9.0 : 1; // video 16:9: phóng cho đầy vòng tròn
    CGFloat scale = kArt / r.size.width * zoom;
    CGFloat d = box.bounds.size.width / zoom;
    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(CGRectGetMidX(box.bounds) - d / 2, CGRectGetMidY(box.bounds) - d / 2, d, d)].CGPath;
    box.layer.mask = mask;
    CGPoint t = [box.superview convertPoint:CGPointMake(mini.origin.x + 8 + kArt / 2, CGRectGetMidY(mini)) fromView:nil];
    box.transform = CGAffineTransformMake(scale, 0, 0, scale, t.x - box.center.x, t.y - box.center.y);
    gBox = box;
    return YES;
}

static void restoreArtwork(void) {
    gBox.layer.mask = nil;
    gBox.transform = CGAffineTransformIdentity;
    gBox = nil;
    for (UIView *a in gArt.allObjects) {
        a.layer.mask = nil;
        a.transform = CGAffineTransformIdentity;
    }
    for (UIView *a in gHidden.allObjects) a.alpha = 1;
    [gArt removeAllObjects];
    [gHidden removeAllObjects];
}

// Small thumbnail-like views at the left of the mini player. The first goes into the capsule,
// any other (the next song's picture behind it) is collected in `extra`.
static void findArtwork(UIView *root, CGRect mini, NSMutableArray<UIView *> *out, NSMutableArray<UIView *> *extra, int depth) {
    for (UIView *s in root.subviews) {
        if (s.hidden || s.alpha < 0.01 || [s isKindOfClass:[UIVisualEffectView class]] || [s isKindOfClass:[UILabel class]] || [s isKindOfClass:[UIControl class]]) continue;
        CGRect r = [s convertRect:s.bounds toView:nil];
        BOOL small = r.size.height >= 30 && r.size.height <= 72 && r.size.width >= 20 && r.size.width <= 130;
        CGFloat x = CGRectGetMinX(r) - mini.origin.x;
        BOOL inRow = CGRectGetMidY(r) > CGRectGetMinY(mini) - 6 && CGRectGetMidY(r) < CGRectGetMaxY(mini) + 12;
        if (small && inRow && x >= -30 && x <= 70 && CGAffineTransformIsIdentity(s.transform)) {
            if (x <= 14 && r.size.width >= r.size.height - 2) [out addObject:s];
            else [extra addObject:s];
        } else if (depth > 0) {
            findArtwork(s, mini, out, extra, depth - 1);
        }
    }
}

// The black rectangle behind the capsule and the full width hairline under it.
static void clearBand(UIView *root, CGRect mini, int depth) {
    for (UIView *s in root.subviews) {
        if ([s isKindOfClass:[UIVisualEffectView class]] || [s isKindOfClass:[UITabBar class]]) continue;
        CGRect r = [s convertRect:s.bounds toView:nil];
        BOOL wide = r.size.width >= mini.size.width - 2;
        BOOL near = CGRectGetMidY(r) > CGRectGetMinY(mini) - 20 && CGRectGetMidY(r) < CGRectGetMaxY(mini) + 20;
        if (wide && near && r.size.height <= 2 && r.size.height > 0 && !s.subviews.count) s.alpha = 0;
        else if (wide && near && r.size.height >= 40 && r.size.height <= 110) s.backgroundColor = [UIColor clearColor];
        if (depth > 0) clearBand(s, mini, depth - 1);
    }
}

static void dumpTree(UIView *view, CGFloat minY, int depth, NSMutableString *out);

static void applyArtwork(void) {
    YTMWatchView *watch = gWatch;
    UIView *mini = gMini;
    restoreArtwork();
    if (!glassOn() || !watch.window || !mini.window) return;
    if ([watch respondsToSelector:@selector(isExpanded)] && watch.isExpanded) return;

    CGRect m = [mini convertRect:mini.bounds toView:nil];
    CGPoint want = CGPointMake(m.origin.x + 8 + kArt / 2, CGRectGetMidY(m));
    NSMutableArray<UIView *> *found = [NSMutableArray array];
    NSMutableArray<UIView *> *extra = [NSMutableArray array];
    if (fitPlayerBox(watch, m)) {
        clearBand(watch, m, 6);
        return;
    }
    findArtwork(watch, m, found, extra, 8);
    clearBand(watch, m, 6);
    if (!gArt) gArt = [NSHashTable weakObjectsHashTable];
    if (!gHidden) gHidden = [NSHashTable weakObjectsHashTable];
    // Khi phát video, khung bên trái không vuông (vd 57x67) nên rơi vào extra: lấy khung trái nhất làm ảnh.
    if (!found.count) {
        UIView *left = nil;
        CGFloat best = CGFLOAT_MAX;
        for (UIView *a in extra) {
            CGRect r = [a convertRect:a.bounds toView:nil];
            CGFloat x = r.origin.x - m.origin.x;
            if (x <= 14 && r.size.width >= r.size.height * 0.7 && x < best) { left = a; best = x; }
        }
        if (left) { [found addObject:left]; [extra removeObject:left]; }
    }
    if (found.count) {
        for (UIView *a in extra) {
            a.alpha = 0;
            [gHidden addObject:a];
        }
    }
    for (UIView *a in found) {
        CGFloat w = a.bounds.size.width, h = a.bounds.size.height;
        CGFloat side = MIN(w, h);
        CGFloat shown = [a convertRect:a.bounds toView:nil].size.height * side / h;
        if (h <= 0 || shown <= 0) continue;
        // A circle at the left end also cuts off the second (next song) picture.
        CAShapeLayer *mask = [CAShapeLayer layer];
        mask.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(a.bounds.origin.x, a.bounds.origin.y + (h - side) / 2, side, side)].CGPath;
        a.layer.mask = mask;
        CGFloat k = kArt / shown;
        CGPoint t = [a.superview convertPoint:want fromView:nil];
        a.transform = CGAffineTransformMake(k, 0, 0, k, t.x - (a.center.x + k * (side - w) / 2), t.y - a.center.y);
        [gArt addObject:a];
    }
}

// Gỡ rồi áp lại trong một transaction để ảnh gốc không kịp hiện ra ngoài khung.
static void fitArtwork(void) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:^{ applyArtwork(); }];
    [CATransaction commit];
}

// Debug aid: hold the mini player for 1.5s to copy the view tree around it to the clipboard.
static void dumpTree(UIView *view, CGFloat minY, int depth, NSMutableString *out) {
    CGRect r = [view convertRect:view.bounds toView:nil];
    if (CGRectGetMaxY(r) > minY && depth < 24) {
        CGFloat white = 0, alpha = 0;
        [view.backgroundColor getWhite:&white alpha:&alpha];
        [out appendFormat:@"%*s%@ (%.0f %.0f %.0f %.0f) bg %.1f/%.1f a %.1f%@\n", depth, "", NSStringFromClass(view.class),
            r.origin.x, r.origin.y, r.size.width, r.size.height, white, alpha, view.alpha, view.hidden ? @" hidden" : @""];
    }
    for (UIView *s in view.subviews) dumpTree(s, minY, depth + 1, out);
}

@interface YTMUDumper : NSObject
+ (void)dump:(UILongPressGestureRecognizer *)g;
@end

@implementation YTMUDumper
+ (void)dump:(UILongPressGestureRecognizer *)g {
    UIWindow *window = g.view.window;
    if (g.state != UIGestureRecognizerStateBegan || !window) return;
    NSMutableString *out = [NSMutableString string];
    dumpTree(window, window.bounds.size.height - 220, 0, out);
    [UIPasteboard generalPasteboard].string = out;
    YTMULog(@"Cấu trúc mini player:\n%@", out);
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Ytmusic" message:@"Đã sao chép cấu trúc màn hình. Dán gửi lại để sửa thanh phát." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}
@end

// Gom các nút góc trên bên phải trong thanh tiêu đề.
static void collectTopButtons(UIView *root, UIView *bar, CGRect *all, NSInteger *count) {
    for (UIView *s in root.subviews) {
        if (s.hidden || s.alpha < 0.05 || s.tag == 0x59544D47) continue;
        CGSize z = s.bounds.size;
        BOOL small = z.width >= 24 && z.width <= 56 && z.height >= 24 && z.height <= 56;
        if (small && ([s isKindOfClass:UIControl.class] || [s isKindOfClass:UIImageView.class])) {
            CGRect r = [s convertRect:s.bounds toView:bar];
            if (r.origin.x > bar.bounds.size.width / 2) {
                *all = *count ? CGRectUnion(*all, r) : r;
                (*count)++;
                continue;
            }
        }
        collectTopButtons(s, bar, all, count);
    }
}

static void glassTopBar(UIView *button) {
    UIView *bar = button, *branch = button;
    while (bar.superview && bar.bounds.size.width < button.window.bounds.size.width - 20) {
        branch = bar;
        bar = bar.superview;
    }
    if (bar.bounds.size.height > 140 || bar == button) return;
    CGRect all = CGRectZero;
    NSInteger count = 0;
    collectTopButtons(bar, bar, &all, &count);
    if (!count) return;
    UIView *glass = [bar viewWithTag:0x59544D47];
    if (!glass) {
        Class glassClass = NSClassFromString(@"UIGlassEffect");
        UIVisualEffect *effect = glassClass ? [glassClass new] : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
        glass = [[UIVisualEffectView alloc] initWithEffect:effect];
        glass.tag = 0x59544D47;
        glass.userInteractionEnabled = NO;
        glass.clipsToBounds = YES;
    }
    // Đặt dưới nhánh thấp nhất có nút, nếu không ảnh đại diện bị kính che mờ.
    NSUInteger lowest = NSNotFound;
    for (NSUInteger i = 0; i < bar.subviews.count && lowest == NSNotFound; i++) {
        UIView *child = bar.subviews[i];
        if (child == glass) continue;
        CGRect found = CGRectZero;
        NSInteger n = 0;
        collectTopButtons(child, bar, &found, &n);
        CGRect own = child.frame;
        BOOL isButton = own.size.width <= 56 && own.size.height <= 56 && own.origin.x > bar.bounds.size.width / 2;
        if (n || isButton) lowest = i;
    }
    if (lowest == NSNotFound) lowest = [bar.subviews indexOfObject:branch];
    if (glass.superview != bar || [bar.subviews indexOfObject:glass] > lowest) {
        [glass removeFromSuperview];
        [bar insertSubview:glass atIndex:MIN(lowest, bar.subviews.count)];
    }
    CGRect frame = CGRectMake(all.origin.x - 8, CGRectGetMidY(all) - 22, all.size.width + 16, 44);
    if (!CGRectEqualToRect(glass.frame, frame)) glass.frame = frame;
    glass.layer.cornerRadius = 22;
}

%hook YTQTMButton
- (void)layoutSubviews {
    %orig;
    UIView *button = (UIView *)self;
    if (!glassOn() || !button.window || button.bounds.size.width > 56) return;
    CGRect r = [button convertRect:button.bounds toView:nil];
    if (r.origin.y > 130 || r.origin.x < button.window.bounds.size.width / 2) return;
    glassTopBar(button);
    // Ảnh đại diện thường xuất hiện sau nút chuông.
    __weak UIView *weak = button;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (weak.window) glassTopBar(weak); });
}
%end

%hook YTMWatchView
- (void)layoutSubviews {
    if (gWatch == (id)self) restoreArtwork();
    %orig;
    gWatch = (YTMWatchView *)self;
    if (gWatch.isExpanded) restoreArtwork();
    else {
        fitArtwork(); // ngay lập tức, tránh nháy một khung hình
        dispatch_async(dispatch_get_main_queue(), ^{ fitArtwork(); });
    }
}
- (void)updateColorsBeforeLayoutChangeTo:(long long)layout {
    restoreArtwork();
    %orig;
}
- (void)updateColorsAfterLayoutChangeTo:(long long)layout {
    %orig;
    fitArtwork();
    dispatch_async(dispatch_get_main_queue(), ^{ fitArtwork(); });
}
%end

%hook YTMMiniPlayerViewController
- (void)viewDidLayoutSubviews {
    %orig;
    if (!glassOn()) return;
    UIView *v = self.view;
    UIView *host = v.superview;
    if (!host || host.bounds.size.width <= 2 * kSide) return;

    CGFloat w = MIN(host.bounds.size.width - 2 * kSide, kMaxW);
    CGFloat y = host.bounds.size.height <= 100 ? host.bounds.size.height - kMiniH - kMiniGap : v.frame.origin.y;
    CGRect want = CGRectMake((host.bounds.size.width - w) / 2, y, w, kMiniH);
    if (!CGRectEqualToRect(v.frame, want)) {
        v.frame = want;
        [v layoutIfNeeded];
    }

    clearBackgrounds(v, 1);
    UIView *parent = host;
    for (int i = 0; parent && i < 2 && parent.bounds.size.height <= 100; i++, parent = parent.superview) {
        parent.backgroundColor = [UIColor clearColor];
        parent.clipsToBounds = NO;
        for (UIView *s in parent.subviews) {
            if (s != v && s.bounds.size.height <= 1) s.hidden = YES; // separator line
        }
    }
    addGlass(v, v.bounds);
    styleMini(v, v.bounds.size, 5);
    gMini = v;
    if (!objc_getAssociatedObject(v, &kDump)) {
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:[YTMUDumper class] action:@selector(dump:)];
        hold.minimumPressDuration = 1.5;
        [v addGestureRecognizer:hold];
        objc_setAssociatedObject(v, &kDump, hold, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Pressing play makes the app lay the player out again without telling the mini player: re-apply regularly.
    static NSTimer *timer;
    if (!timer) timer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
        if (gMini.window && UIApplication.sharedApplication.applicationState == UIApplicationStateActive) [gMini setNeedsLayout];
    }];
    dispatch_async(dispatch_get_main_queue(), ^{ fitArtwork(); });
}
%end

#pragma mark - The app's own Liquid Glass (from AutoAC)

%group NativeGlass

%hook YTColdConfig
- (BOOL)mainAppCoreClientIos27EnableLiquidGlass { return YES; }
// Native floating bar off: its size can't be matched to the reference.
- (BOOL)mainAppCoreClientIosEnablePositionedFloatyBars { return NO; }
%end

%hook YTColdConfigMainAppCoreClientImpl
- (BOOL)ios27EnableLiquidGlass { return YES; }
- (BOOL)iosEnablePositionedFloatyBars { return NO; }
%end

%hook M3CLiquidGlass
+ (BOOL)isLiquidGlassAvailable { return YES; }
+ (BOOL)computeIsLiquidGlassAvailable { return YES; }
%end

// Ignore the "use the old design" key of the app.
%hook NSBundle
- (NSDictionary *)infoDictionary {
    NSDictionary *info = %orig;
    if (self != NSBundle.mainBundle || !info[@"UIDesignRequiresCompatibility"]) return info;
    NSMutableDictionary *copy = [info mutableCopy];
    [copy removeObjectForKey:@"UIDesignRequiresCompatibility"];
    return copy;
}
- (id)objectForInfoDictionaryKey:(NSString *)key {
    if (self == NSBundle.mainBundle && [key isEqualToString:@"UIDesignRequiresCompatibility"]) return nil;
    return %orig;
}
%end

%end // NativeGlass

%ctor {
    %init;
    if (glassOn()) {
        NSMutableDictionary *info = (__bridge NSMutableDictionary *)CFBundleGetInfoDictionary(CFBundleGetMainBundle());
        if ([info respondsToSelector:@selector(removeObjectForKey:)]) {
            @try { [info removeObjectForKey:@"UIDesignRequiresCompatibility"]; } @catch (NSException *e) {}
        }
        %init(NativeGlass);
    }
}

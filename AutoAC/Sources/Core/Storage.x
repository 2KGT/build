#import "AutoAC.h"


#pragma mark - Dọn cache
// Tổng dung lượng thật trên đĩa của một thư mục (byte)
 unsigned long long AutoACDirectorySize(NSString *path) {
    if (path.length == 0) return 0;
    NSArray *keys = @[NSURLIsRegularFileKey, NSURLTotalFileAllocatedSizeKey, NSURLFileAllocatedSizeKey];
    NSDirectoryEnumerator *enumerator =
        [NSFileManager.defaultManager enumeratorAtURL:[NSURL fileURLWithPath:path]
                           includingPropertiesForKeys:keys
                                              options:0
                                         errorHandler:^BOOL(NSURL *url, NSError *error) { return YES; }];
    unsigned long long total = 0;
    for (;;) {
        @autoreleasepool {   // mỗi tệp một pool: bộ nhớ không phình khi thư mục có rất nhiều tệp
            NSURL *url = [enumerator nextObject];
            if (!url) break;
            NSNumber *isFile = nil;
            [url getResourceValue:&isFile forKey:NSURLIsRegularFileKey error:nil];
            if (!isFile.boolValue) continue;

            NSNumber *size = nil;
            [url getResourceValue:&size forKey:NSURLTotalFileAllocatedSizeKey error:nil];
            if (!size) [url getResourceValue:&size forKey:NSURLFileAllocatedSizeKey error:nil];
            total += size.unsignedLongLongValue;
        }
    }
    return total;
}

// Chỉ xoá tệp cache cũ (tự động: quá 30 phút; bấm tay: quá 90 giây), bỏ qua mọi thứ liên quan đăng nhập và cơ sở dữ liệu đang dùng.
// Xoá sạch cả Caches/tmp khi app đang chạy từng làm YouTube thoát và mất đăng nhập.
// Thư mục tải xuống đang dùng (đang tải, đang ghép, đang mở bảng chia sẻ): tuyệt đối không dọn
NSString *gHeldDir = nil;

static BOOL AutoACIsProtectedCachePath(NSString *path) {
    NSString *p = path.lowercaseString;
    // Chỉ giữ tệp đăng nhập và cơ sở dữ liệu đang mở. Không giữ "webkit"/"session": đó là phần lớn dung lượng cache thật
    for (NSString *word in @[@"sso", @"auth", @"token", @"cookie", @"account", @"identity", @"keychain", @"credential",
                             @"firebase", @"installations", @"gtm", @".sqlite", @".db", @"-wal", @"-shm", @".plist"]) {
        if ([p containsString:word]) return YES;
    }
    return NO;
}

// Tệp do chức năng tải xuống tạo ra (tmp/AutoAC-<UUID>/...) mà không còn được dùng
static BOOL AutoACIsStaleDownloadPath(NSString *path) {
    if ([path rangeOfString:@"/AutoAC-"].location == NSNotFound) return NO;
    if (gHeldDir.length > 0 && [path hasPrefix:gHeldDir]) return NO;
    return YES;
}

volatile CFTimeInterval gCacheMeasuredAt = 0;   // thời điểm đo cache gần nhất (0 = phải đo lại, đặt về 0 sau khi dọn)
// Một lượt quét duy nhất cho cả đo dung lượng lẫn danh sách tệp cũ có thể xoá (đo và xoá dùng chung nên hai con số luôn khớp).
// Lấy sẵn các thuộc tính trong lúc duyệt, và gói từng tệp trong autoreleasepool để bộ nhớ không phình khi thư mục có hàng chục nghìn tệp.
// Đường dẫn kiểm tra "được bảo vệ" tính từ thư mục gốc đang quét, không tính phần đường dẫn của container ứng dụng.
 unsigned long long AutoACScanDir(NSString *dir, NSTimeInterval minAge, NSMutableArray<NSURL *> *removable, NSMutableArray<NSNumber *> *sizes) {
    if (dir.length == 0) return 0;
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:-minAge];
    NSArray *keys = @[NSURLIsRegularFileKey, NSURLContentModificationDateKey, NSURLTotalFileAllocatedSizeKey, NSURLFileAllocatedSizeKey];
    NSDirectoryEnumerator *e = [NSFileManager.defaultManager enumeratorAtURL:[NSURL fileURLWithPath:dir]
                        includingPropertiesForKeys:keys options:0 errorHandler:^BOOL(NSURL *u, NSError *err) { return YES; }];
    NSUInteger rootLen = dir.length;
    unsigned long long total = 0;
    for (;;) {
        @autoreleasepool {
            NSURL *url = [e nextObject];
            if (!url) break;
            NSString *path = url.path;
            if (gHeldDir.length > 0 && [path hasPrefix:gHeldDir]) { [e skipDescendants]; continue; }
            NSDictionary *v = [url resourceValuesForKeys:keys error:nil];
            if (![v[NSURLIsRegularFileKey] boolValue]) continue;
            unsigned long long size = [(v[NSURLTotalFileAllocatedSizeKey] ?: v[NSURLFileAllocatedSizeKey]) unsignedLongLongValue];
            total += size;
            if (!removable) continue;
            BOOL take = NO;
            if (AutoACIsStaleDownloadPath(path)) take = YES;   // tệp tải xuống bỏ lại: dọn ngay, không chờ quá hạn
            else {
                NSDate *date = v[NSURLContentModificationDateKey];
                if (date && [date compare:limit] == NSOrderedAscending) {
                    NSString *rel = path.length > rootLen ? [path substringFromIndex:rootLen] : path;
                    take = !AutoACIsProtectedCachePath(rel);
                }
            }
            if (take) { [removable addObject:url]; [sizes addObject:@(size)]; }
        }
    }
    return total;
}

// Xoá các tệp cũ trong `dir`, trả về số byte đã giải phóng
static unsigned long long AutoACRemoveContents(NSString *dir, NSTimeInterval minAge) {
    NSMutableArray<NSURL *> *files = [NSMutableArray array];
    NSMutableArray<NSNumber *> *sizes = [NSMutableArray array];
    AutoACScanDir(dir, minAge, files, sizes);
    unsigned long long freed = 0;
    for (NSUInteger i = 0; i < files.count; i++) {
        @autoreleasepool {
            if ([NSFileManager.defaultManager removeItemAtURL:files[i] error:nil]) freed += sizes[i].unsignedLongLongValue;
        }
    }
    return freed;
}

// Xoá thư mục rỗng sót lại sau khi dọn (từ trong ra ngoài), không đụng thư mục gốc
static void AutoACPruneEmptyDirs(NSString *root) {
    if (root.length == 0) return;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableArray<NSURL *> *dirs = [NSMutableArray array];
    NSDirectoryEnumerator *e = [fm enumeratorAtURL:[NSURL fileURLWithPath:root] includingPropertiesForKeys:@[NSURLIsDirectoryKey]
                                           options:0 errorHandler:^BOOL(NSURL *u, NSError *err) { return YES; }];
    for (;;) {
        @autoreleasepool {
            NSURL *url = [e nextObject];
            if (!url) break;
            if (gHeldDir.length > 0 && [url.path hasPrefix:gHeldDir]) { [e skipDescendants]; continue; }
            NSNumber *isDir = nil;
            [url getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
            if (isDir.boolValue) [dirs addObject:url];
        }
    }
    for (NSURL *d in [dirs reverseObjectEnumerator]) {
        @autoreleasepool {
            if ([fm contentsOfDirectoryAtPath:d.path error:nil].count == 0) [fm removeItemAtURL:d error:nil];
        }
    }
}

unsigned long long AutoACClearCache(BOOL manual) {
    if (!manual && AutoACDownloadBusy()) return 0;   // tự động dọn chờ tải và lưu xong
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    unsigned long long freed = 0;
    for (NSString *d in @[caches ?: @"", NSTemporaryDirectory() ?: @""]) {
        freed += AutoACRemoveContents(d, manual ? kManualCleanAge : kAutoCleanAge);
        AutoACPruneEmptyDirs(d);
    }
    // Bộ nhớ đệm mạng của hệ thống (Cache.db, fsCachedData): xoá bằng API chính thức để không hỏng cơ sở dữ liệu đang mở
    // Chỉ khi bấm tay: dọn tự động chạy ngay sau khi mở app, xoá cache mạng lúc đó làm ảnh bìa và dữ liệu trang chủ
    // phải tải lại nên trang chủ bị trắng một lúc
    if (manual) {
        NSURLCache *shared = NSURLCache.sharedURLCache;
        NSUInteger before = shared.currentDiskUsage;
        [shared removeAllCachedResponses];
        NSUInteger after = shared.currentDiskUsage;
        if (before > after) freed += (before - after);
    }
    gCacheMeasuredAt = 0;
    return freed;
}

#pragma mark - Sao lưu và khôi phục cài đặt

// Chỉ nhận khoá của AutoAC khi khôi phục, để tệp lạ không ghi được cài đặt tuỳ ý
static BOOL AutoACBackupKeyAllowed(NSString *k) {
    return [k hasPrefix:@"ACG.Preference."] || [k hasPrefix:@"kCollapsed."] || [AutoACAllPrefKeys() containsObject:k];
}

void AutoACExportSettings(void) {
    NSDictionary *all = kPrefs.dictionaryRepresentation;
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    for (NSString *k in all.allKeys) if (AutoACBackupKeyAllowed(k)) settings[k] = all[k];
    NSDictionary *root = @{@"AutoACBackup": @1, @"build": kCurrentBuildID ?: @"", @"settings": settings};
    NSError *err = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:root format:NSPropertyListXMLFormat_v1_0 options:0 error:&err];
    // Thư mục và tên tệp không chứa "AutoAC-" để bộ dọn cache không coi là tệp tải xuống bỏ lại
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"AutoACBackup"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"yyyyMMdd_HHmm";
    NSString *path = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"AutoAC_settings_%@.plist", [f stringFromDate:NSDate.date]]];
    if (!data || ![data writeToFile:path atomically:YES]) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor, AutoACT(@"Không tạo được tệp sao lưu"), @"", 2.6);
        return;
    }
    UIViewController *top = AutoACTopViewController();
    if (!top) return;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    share.completionWithItemsHandler = ^(UIActivityType type, BOOL completed, NSArray *items, NSError *e) {
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    };
    share.popoverPresentationController.sourceView = top.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMaxY(top.view.bounds) - 1, 1, 1);
    [top presentViewController:share animated:YES completion:nil];
}
@implementation AutoACSettingsImporter
+ (instancetype)shared { static AutoACSettingsImporter *i; static dispatch_once_t o; dispatch_once(&o, ^{ i = [AutoACSettingsImporter new]; }); return i; }
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (scoped) [url stopAccessingSecurityScopedResource];
    id root = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:nil] : nil;
    NSDictionary *settings = [root isKindOfClass:NSDictionary.class] && root[@"AutoACBackup"] ? root[@"settings"] : nil;
    if (![settings isKindOfClass:NSDictionary.class]) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor, AutoACT(@"Tệp sao lưu không hợp lệ"), @"", 2.8);
        return;
    }
    NSUInteger applied = 0;
    for (NSString *k in settings) {
        id v = settings[k];
        if (![k isKindOfClass:NSString.class] || !AutoACBackupKeyAllowed(k)) continue;
        if (!([v isKindOfClass:NSNumber.class] || [v isKindOfClass:NSString.class] || [v isKindOfClass:NSArray.class] || [v isKindOfClass:NSDictionary.class])) continue;
        [kPrefs setObject:v forKey:k];
        applied++;
    }
    AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã khôi phục cài đặt"),
                  [NSString stringWithFormat:@"%lu · %@", (unsigned long)applied, AutoACT(@"Mở lại app để áp dụng")], 3.0);
}
@end

void AutoACImportSettings(void) {
    UIViewController *top = AutoACTopViewController();
    if (!top) return;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
    picker.delegate = AutoACSettingsImporter.shared;
    [top presentViewController:picker animated:YES completion:nil];
}


#pragma mark - Dung lượng
@implementation AutoACChartBar
- (instancetype)initWithFrame:(CGRect)f { if ((self = [super initWithFrame:f])) { self.opaque = NO; self.backgroundColor = UIColor.clearColor; } return self; }
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_grown && CGRectGetWidth(self.bounds) > 1 && self.window && !UIAccessibilityIsReduceMotionEnabled()) {   // thanh lớn dần từ trái, kiểu lò xo của Apple (chạy trên GPU, không vẽ lại)
        _grown = YES;
        CALayer *mask = [CALayer layer];
        mask.anchorPoint = CGPointMake(0, 0.5);
        mask.bounds = self.bounds;
        mask.position = CGPointMake(0, CGRectGetMidY(self.bounds));
        mask.backgroundColor = UIColor.whiteColor.CGColor;
        self.layer.mask = mask;
        CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"transform.scale.x"];
        a.fromValue = @0.0; a.toValue = @1.0;
        a.mass = 1; a.stiffness = 120; a.damping = 17; a.initialVelocity = 0;
        a.duration = a.settlingDuration > 0.9 ? 0.9 : a.settlingDuration;
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{ self.layer.mask = nil; }];
        [mask addAnimation:a forKey:@"grow"];
        [CATransaction commit];
    }
}
- (void)setValues:(NSArray<NSNumber *> *)v { _values = [v copy]; [self setNeedsDisplay]; }
- (void)setColors:(NSArray<UIColor *> *)c { _colors = [c copy]; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)rect {
    CGRect b = self.bounds;
    CGFloat r = CGRectGetHeight(b) / 2;
    UIBezierPath *track = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:r];
    [[UIColor.labelColor colorWithAlphaComponent:0.10] setFill];
    [track fill];
    double sum = 0;
    for (NSNumber *n in _values) sum += n.doubleValue;
    double denom = _total > 0 ? _total : sum;
    if (denom <= 0) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    [track addClip];
    CGFloat x = 0, gap = _values.count > 1 ? 1.5 : 0;
    for (NSUInteger i = 0; i < _values.count; i++) {
        CGFloat w = (CGFloat)(_values[i].doubleValue / denom) * CGRectGetWidth(b);
        if (w <= 0.5) continue;
        [(i < _colors.count ? _colors[i] : UIColor.systemGrayColor) setFill];
        UIRectFill(CGRectMake(x, 0, MAX(w - gap, 1.0), CGRectGetHeight(b)));
        x += w;
    }
    CGContextRestoreGState(ctx);
}
@end
@implementation AutoACDonutView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _thickness = 16;
        _centerTop = [[UILabel alloc] init];
        _centerTop.textAlignment = NSTextAlignmentCenter;
        _centerTop.adjustsFontSizeToFitWidth = YES;
        _centerTop.minimumScaleFactor = 0.6;
        _centerTop.textColor = UIColor.labelColor;
        _centerTop.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightBold];
        _centerBottom = [[UILabel alloc] init];
        _centerBottom.textAlignment = NSTextAlignmentCenter;
        _centerBottom.textColor = UIColor.secondaryLabelColor;
        _centerBottom.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
        [self addSubview:_centerTop]; [self addSubview:_centerBottom];
    }
    return self;
}
- (void)setValues:(NSArray<NSNumber *> *)v { _values = [v copy]; _builtSig = nil; [self setNeedsLayout]; }
- (void)setColors:(NSArray<UIColor *> *)c { _colors = [c copy]; _builtSig = nil; [self setNeedsLayout]; }
- (void)traitCollectionDidChange:(UITraitCollection *)t { [super traitCollectionDidChange:t]; _builtSig = nil; [self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGFloat side = MIN(CGRectGetWidth(b), CGRectGetHeight(b));
    if (side < 20) return;
    CGFloat inner = side - 2 * _thickness - 6;
    _centerTop.frame = CGRectMake(CGRectGetMidX(b) - inner / 2, CGRectGetMidY(b) - 11, inner, 20);
    _centerBottom.frame = CGRectMake(CGRectGetMidX(b) - inner / 2, CGRectGetMidY(b) + 8, inner, 13);
    NSString *sig = [NSString stringWithFormat:@"%@|%@|%.0f", NSStringFromCGRect(b), _values, _total];
    CGPoint c = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CGFloat r = (side - _thickness) / 2;
    if (![sig isEqualToString:_builtSig]) {
    _builtSig = sig;
    for (CALayer *l in [self.layer.sublayers copy]) if ([l.name isEqualToString:@"seg"]) [l removeFromSuperlayer];
    double sum = 0; for (NSNumber *n in _values) sum += n.doubleValue;
    double denom = _total > 0 ? _total : sum;
    UITraitCollection *tc = self.traitCollection;
    CAShapeLayer *track = [CAShapeLayer layer];
    track.name = @"seg";
    track.path = [UIBezierPath bezierPathWithArcCenter:c radius:r startAngle:0 endAngle:2 * M_PI clockwise:YES].CGPath;
    track.fillColor = UIColor.clearColor.CGColor;
    track.strokeColor = [[UIColor.labelColor colorWithAlphaComponent:0.09] resolvedColorWithTraitCollection:tc].CGColor;
    track.lineWidth = _thickness;
    [self.layer insertSublayer:track atIndex:0];
    CAShapeLayer *tick = [CAShapeLayer layer];   // vòng nét đứt phía trong như thang đo
    tick.name = @"seg";
    tick.path = [UIBezierPath bezierPathWithArcCenter:c radius:MAX(4, r - _thickness / 2 - 7) startAngle:0 endAngle:2 * M_PI clockwise:YES].CGPath;
    tick.fillColor = UIColor.clearColor.CGColor;
    tick.strokeColor = [[UIColor.labelColor colorWithAlphaComponent:0.22] resolvedColorWithTraitCollection:tc].CGColor;
    tick.lineWidth = 1.2;
    tick.lineDashPattern = @[@1.5, @4.5];
    [self.layer insertSublayer:tick atIndex:1];
    if (denom > 0) {
        CGFloat start = -M_PI_2, gap = _values.count > 1 ? 0.04 : 0;
        for (NSUInteger i = 0; i < _values.count; i++) {
            double f = _values[i].doubleValue / denom;
            if (f <= 0.002) continue;
            CGFloat end = start + (CGFloat)f * 2 * M_PI;
            CGFloat a0 = start + (f * 2 * M_PI > gap * 2 ? gap / 2 : 0), a1 = end - (f * 2 * M_PI > gap * 2 ? gap / 2 : 0);
            CAShapeLayer *seg = [CAShapeLayer layer];
            seg.name = @"seg";
            seg.path = [UIBezierPath bezierPathWithArcCenter:c radius:r startAngle:a0 endAngle:MAX(a1, a0 + 0.001) clockwise:YES].CGPath;
            seg.fillColor = UIColor.clearColor.CGColor;
            seg.strokeColor = [(i < _colors.count ? _colors[i] : UIColor.systemGrayColor) resolvedColorWithTraitCollection:tc].CGColor;
            seg.lineWidth = _thickness;
            seg.lineCap = kCALineCapButt;
            seg.shadowColor = seg.strokeColor;   // ánh sáng neon quanh mỗi đoạn
            seg.shadowOpacity = 0.55; seg.shadowRadius = 5; seg.shadowOffset = CGSizeZero;
            [self.layer insertSublayer:seg atIndex:(unsigned)(i + 1)];
            start = end;
        }
    }
    }
    if (!_grown && self.window && !UIAccessibilityIsReduceMotionEnabled()) {
        _grown = YES;
        CAShapeLayer *mask = [CAShapeLayer layer];
        mask.path = [UIBezierPath bezierPathWithArcCenter:c radius:r startAngle:-M_PI_2 endAngle:-M_PI_2 + 2 * M_PI clockwise:YES].CGPath;
        mask.fillColor = UIColor.clearColor.CGColor;
        mask.strokeColor = UIColor.whiteColor.CGColor;
        mask.lineWidth = _thickness + 4;
        mask.frame = self.bounds;
        self.layer.mask = mask;
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        a.fromValue = @0; a.toValue = @1; a.duration = 0.85;
        a.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.8 :0.2 :1.0];
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{ self.layer.mask = nil; }];
        [mask addAnimation:a forKey:@"sweep"];
        [CATransaction commit];
    }
}
@end

static AutoACDonutView *AutoACMakeDonut(NSArray<NSNumber *> *values, NSArray<UIColor *> *colors, double total, CGFloat size, CGFloat thickness, NSString *top, NSString *bottom) {
    AutoACDonutView *d = [[AutoACDonutView alloc] init];
    d.translatesAutoresizingMaskIntoConstraints = NO;
    d.thickness = thickness;
    d.total = total;
    d.values = values; d.colors = colors;
    d.centerTop.text = top; d.centerBottom.text = bottom;
    [d.widthAnchor constraintEqualToConstant:size].active = YES;
    [d.heightAnchor constraintEqualToConstant:size].active = YES;
    return d;
}

static UIView *AutoACChartMakeBar(NSArray<NSNumber *> *values, NSArray<UIColor *> *colors, double total, CGFloat height) {
    AutoACChartBar *bar = [[AutoACChartBar alloc] init];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.values = values; bar.colors = colors; bar.total = total;
    [bar.heightAnchor constraintEqualToConstant:height].active = YES;
    return bar;
}

// Thẻ biểu đồ: tiêu đề nhỏ + các hàng, nền mờ bo góc
// Nhãn tiêu đề kiểu bảng điều khiển: chữ đơn cách đều, dãn chữ, dấu ▍ màu nhấn phía trước
static UILabel *AutoACEyebrow(NSString *text) {
    UILabel *l = [[UILabel alloc] init];
    NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
    [as appendAttributedString:[[NSAttributedString alloc] initWithString:text ?: @"" attributes:@{NSFontAttributeName: [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightSemibold], NSForegroundColorAttributeName: UIColor.secondaryLabelColor, NSKernAttributeName: @1.6}]];
    l.attributedText = as;
    return l;
}
static BOOL gChartEntrance = NO;
static NSInteger gChartEntranceIdx = 0;
static UIView *AutoACChartCard(NSString *title, NSArray<UIView *> *rows) {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.05];
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.12].CGColor;
    card.layer.cornerRadius = 18;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    if (title.length) {
        [stack addArrangedSubview:AutoACEyebrow(title.uppercaseString)];
    }
    for (UIView *r in rows) [stack addArrangedSubview:r];
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
    ]];
    if (gChartEntrance && !UIAccessibilityIsReduceMotionEnabled()) {   // các thẻ trồi lên lần lượt (so le 55 ms), chỉ lúc mở khung
        NSInteger idx = gChartEntranceIdx++;
        card.alpha = 0;
        card.transform = CGAffineTransformMakeTranslation(0, 16);
        __weak UIView *wc = card;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.08 + 0.055 * MIN(idx, 8)) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *c = wc; if (!c) return;
            AutoACSmooth(0.5, 0.86, ^{ c.alpha = 1; c.transform = CGAffineTransformIdentity; }, nil);
        });
    }
    return card;
}

// Tên ngắn, màu và ghi chú của từng thư mục gốc trong biểu đồ phân bổ
static void AutoACStorageStyle(NSString *tag, NSString **name, NSString **note, UIColor **color) {
    if ([tag isEqualToString:@"Documents"]) { *name = AutoACT(@"File đã tải"); *note = nil; *color = UIColor.systemBlueColor; }
    else if ([tag isEqualToString:@"Library/Caches"]) { *name = AutoACT(@"Bộ nhớ đệm"); *note = nil; *color = UIColor.systemOrangeColor; }
    else if ([tag isEqualToString:@"Library/Application Support"]) { *name = AutoACT(@"Dữ liệu app"); *note = nil; *color = UIColor.systemPurpleColor; }
    else if ([tag isEqualToString:@"Library/WebKit"]) { *name = AutoACT(@"Dữ liệu web"); *note = AutoACT(@"đăng nhập, trang"); *color = UIColor.systemTealColor; }
    else if ([tag isEqualToString:@"Library/Saved Application State"]) { *name = AutoACT(@"Trạng thái app"); *note = nil; *color = UIColor.systemPinkColor; }
    else if ([tag isEqualToString:@"tmp"]) { *name = AutoACT(@"Tệp tạm thời"); *note = nil; *color = UIColor.systemYellowColor; }
    else { *name = AutoACT(@"Dữ liệu khác"); *note = nil; *color = UIColor.systemGrayColor; }
}

// ── Dọn dẹp có chọn lọc: mỗi mục trong chú thích có mức rủi ro và hậu quả riêng ──
static NSMutableSet<NSString *> *gCleanSel;   // các thư mục đang được tích để dọn

// Mức rủi ro: 0 = có thể dọn, 1 = quan trọng, 2 = rủi ro cao, 3 = nên giữ (không dọn được ở đây)
static void AutoACCleanMeta(NSString *tag, NSInteger *level, NSString **riskText, NSString **effect, UIColor **color) {
    if ([tag isEqualToString:@"Library/Caches"]) { *level = 0; *riskText = AutoACT(@"Có thể tải lại"); *effect = AutoACT(@"ảnh, dữ liệu xem trước sẽ tải lại khi cần"); *color = UIColor.systemGreenColor; }
    else if ([tag isEqualToString:@"tmp"]) { *level = 0; *riskText = AutoACT(@"Có thể dọn"); *effect = AutoACT(@"tệp trung gian, không ảnh hưởng"); *color = UIColor.systemGreenColor; }
    else if ([tag isEqualToString:@"Library/Saved Application State"]) { *level = 0; *riskText = AutoACT(@"Có thể dọn"); *effect = AutoACT(@"app mở lại ở màn hình đầu"); *color = UIColor.systemGreenColor; }
    else if ([tag isEqualToString:@"Library/Application Support"]) { *level = 1; *riskText = AutoACT(@"Quan trọng"); *effect = AutoACT(@"mất ảnh offline và dữ liệu phụ, app tải lại chậm hơn"); *color = UIColor.systemOrangeColor; }
    else if ([tag isEqualToString:@"Library/WebKit"]) { *level = 2; *riskText = AutoACT(@"Rủi ro cao"); *effect = AutoACT(@"đăng xuất YouTube, mất cookie và dữ liệu web"); *color = UIColor.systemRedColor; }
    else if ([tag isEqualToString:@"Documents"]) { *level = 2; *riskText = AutoACT(@"Rủi ro cao"); *effect = AutoACT(@"mất vĩnh viễn video và tệp đã tải"); *color = UIColor.systemRedColor; }
    else { *level = 3; *riskText = AutoACT(@"Nên giữ lại"); *effect = AutoACT(@"cài đặt của app và hệ thống, không dọn ở đây"); *color = UIColor.systemGrayColor; }
}

static unsigned long long AutoACSelectedBytes(void) {
    unsigned long long sum = 0;
    for (NSArray *r in gStorageBreakdown) if ([gCleanSel containsObject:r[0]]) sum += [r[1] unsignedLongLongValue];
    return sum;
}

static unsigned long long AutoACRemoveAllIn(NSString *dir) {
    NSFileManager *fm = NSFileManager.defaultManager;
    unsigned long long freed = 0;
    for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        NSString *full = [dir stringByAppendingPathComponent:name];
        unsigned long long sz = AutoACDirectorySize(full);
        if ([fm removeItemAtPath:full error:nil]) freed += sz;
    }
    return freed;
}

static unsigned long long AutoACCleanTags(NSSet<NSString *> *tags) {
    unsigned long long freed = 0;
    NSString *home = NSHomeDirectory();
    for (NSString *tag in tags) {
        if ([tag isEqualToString:@"Library/Caches"]) {
            NSString *caches = [home stringByAppendingPathComponent:tag];
            freed += AutoACRemoveContents(caches, kManualCleanAge);
            AutoACPruneEmptyDirs(caches);
            NSURLCache *shared = NSURLCache.sharedURLCache;
            NSUInteger before = shared.currentDiskUsage;
            [shared removeAllCachedResponses];
            if (before > shared.currentDiskUsage) freed += before - shared.currentDiskUsage;
        } else if ([tag isEqualToString:@"tmp"]) {
            NSString *tmp = NSTemporaryDirectory();
            freed += AutoACRemoveContents(tmp, kManualCleanAge);
            AutoACPruneEmptyDirs(tmp);
        } else if ([tag isEqualToString:@"Documents"] || [tag isEqualToString:@"Library/Application Support"] ||
                   [tag isEqualToString:@"Library/WebKit"] || [tag isEqualToString:@"Library/Saved Application State"]) {
            freed += AutoACRemoveAllIn([home stringByAppendingPathComponent:tag]);
        }
    }
    gCacheMeasuredAt = 0;
    return freed;
}

// Dọn các mục đã tích. Có mục quan trọng / rủi ro cao thì hỏi xác nhận trước. `done` luôn được gọi (kể cả khi huỷ)
static void AutoACCleanSelected(void (^done)(void)) {
    NSSet<NSString *> *tags = [gCleanSel copy];
    if (tags.count == 0) {
        AutoACShowHub(@"info.circle.fill", UIColor.systemOrangeColor, AutoACT(@"Chưa chọn mục nào"), AutoACT(@"Tích chọn mục cần dọn"), 2.0);
        if (done) done();
        return;
    }
    NSMutableString *warn = [NSMutableString string];
    BOOL needRestart = NO;
    for (NSString *tag in tags) {
        NSInteger lv; NSString *rt, *ef; UIColor *c;
        AutoACCleanMeta(tag, &lv, &rt, &ef, &c);
        if (lv < 1) continue;
        NSString *n, *note; UIColor *dc;
        AutoACStorageStyle(tag, &n, &note, &dc);
        [warn appendFormat:@"• %@ (%@): %@\n", n, rt, ef];
        if (![tag isEqualToString:@"Documents"]) needRestart = YES;
    }
    void (^run)(void) = ^{
        if (gCleaning) { if (done) done(); return; }
        gCleaning = YES;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            unsigned long long freed = AutoACCleanTags(tags);
            dispatch_async(dispatch_get_main_queue(), ^{
                gCleaning = NO;
                for (NSString *tag in tags) {   // mục nguy hiểm tự bỏ tích sau khi dọn
                    NSInteger lv; NSString *rt, *ef; UIColor *c;
                    AutoACCleanMeta(tag, &lv, &rt, &ef, &c);
                    if (lv >= 1) [gCleanSel removeObject:tag];
                }
                AutoACShowCacheHub(freed);
                if (needRestart) AutoACRestartHint();
                if (done) done();
            });
        });
    };
    if (warn.length == 0) { run(); return; }
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:AutoACT(@"Dọn dữ liệu quan trọng?")
        message:[AutoACT(@"Các mục sau sẽ bị xoá và không khôi phục được:\n") stringByAppendingString:warn] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:AutoACT(@"Huỷ") style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) { if (done) done(); }]];
    [alert addAction:[UIAlertAction actionWithTitle:AutoACT(@"Vẫn dọn") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) { run(); }]];
    UIViewController *top = AutoACTopViewController();
    if (top) [top presentViewController:alert animated:YES completion:nil]; else if (done) done();
}

// Một dòng của bảng: ô tích · tên + nhãn rủi ro · dung lượng, thanh tỉ lệ màu, hậu quả. Chạm cả dòng để tích / bỏ tích
static UIView *AutoACCleanRow(NSString *tag, NSString *name, NSString *sizeText, NSString *pctText, UIColor *color, double fraction, void (^toggled)(void)) {
    NSInteger level; NSString *riskText, *effect; UIColor *riskColor;
    AutoACCleanMeta(tag, &level, &riskText, &effect, &riskColor);
    BOOL selectable = level < 3;
    UIImageView *check = [[UIImageView alloc] init];
    check.translatesAutoresizingMaskIntoConstraints = NO;
    check.contentMode = UIViewContentModeScaleAspectFit;
    [check.widthAnchor constraintEqualToConstant:24].active = YES;
    [check.heightAnchor constraintEqualToConstant:24].active = YES;
    void (^paint)(void) = ^{
        BOOL on = [gCleanSel containsObject:tag];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular];
        check.image = [UIImage systemImageNamed:!selectable ? @"lock.fill" : (on ? @"checkmark.circle.fill" : @"circle") withConfiguration:cfg];
        check.tintColor = !selectable ? UIColor.tertiaryLabelColor : (on ? color : UIColor.tertiaryLabelColor);
    };
    paint();
    UILabel *n = AutoACLabel(name, 13.5, UIFontWeightSemibold, UIColor.labelColor);
    n.lineBreakMode = NSLineBreakByTruncatingTail;
    n.adjustsFontSizeToFitWidth = YES; n.minimumScaleFactor = 0.8;
    [n.widthAnchor constraintEqualToConstant:96].active = YES;   // cột tên cố định
    // nhãn rủi ro dạng chip, cột cố định để các dòng thẳng hàng
    NSString *chipLabel = level == 1 || level == 2 ? riskText : (level == 3 ? AutoACT(@"Nên giữ") : ([tag isEqualToString:@"Library/Caches"] ? AutoACT(@"Tải lại") : AutoACT(@"Dọn được")));
    UILabel *chipText = [[UILabel alloc] init];
    chipText.translatesAutoresizingMaskIntoConstraints = NO;
    chipText.text = chipLabel.uppercaseString;
    chipText.textAlignment = NSTextAlignmentCenter;
    chipText.font = [UIFont monospacedSystemFontOfSize:8.5 weight:UIFontWeightBold];
    chipText.adjustsFontSizeToFitWidth = YES; chipText.minimumScaleFactor = 0.8;
    chipText.textColor = riskColor;
    UIView *chip = [[UIView alloc] init];
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    chip.backgroundColor = [riskColor colorWithAlphaComponent:0.16];
    chip.layer.cornerRadius = 5;
    chip.layer.borderWidth = 0.5;
    chip.layer.borderColor = [riskColor colorWithAlphaComponent:0.5].CGColor;
    [chip addSubview:chipText];
    [NSLayoutConstraint activateConstraints:@[
        [chip.widthAnchor constraintEqualToConstant:72],
        [chipText.topAnchor constraintEqualToAnchor:chip.topAnchor constant:2], [chipText.bottomAnchor constraintEqualToAnchor:chip.bottomAnchor constant:-2],
        [chipText.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:3], [chipText.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-3]]];
    UILabel *pct = AutoACLabel(pctText, 10.5, UIFontWeightMedium, UIColor.secondaryLabelColor);   // % ngay cạnh chip
    pct.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightMedium];
    pct.textAlignment = NSTextAlignmentRight;
    [pct.widthAnchor constraintEqualToConstant:30].active = YES;
    UILabel *sz = AutoACLabel(sizeText, 13, UIFontWeightBold, UIColor.labelColor);   // dung lượng dồn về mép phải
    sz.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold];
    sz.textAlignment = NSTextAlignmentRight;
    sz.adjustsFontSizeToFitWidth = YES; sz.minimumScaleFactor = 0.75;
    [sz setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[n, chip, pct, sz]];
    top.axis = UILayoutConstraintAxisHorizontal; top.alignment = UIStackViewAlignmentCenter; top.spacing = 6;
    UIView *bar = AutoACChartMakeBar(@[@(MAX(0.012, MIN(1.0, fraction)))], @[color], 1.0, 4);
    UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[top, bar]];
    if (level == 1 || level == 2) {   // chỉ mục quan trọng / rủi ro cao mới hiện thêm dòng hậu quả, để bảng gọn
        UILabel *fx = AutoACLabel(effect, 10, UIFontWeightRegular, UIColor.secondaryLabelColor);
        fx.numberOfLines = 0;
        [col addArrangedSubview:fx];
    }
    col.axis = UILayoutConstraintAxisVertical; col.spacing = 4;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[check, col]];
    row.axis = UILayoutConstraintAxisHorizontal; row.alignment = UIStackViewAlignmentTop; row.spacing = 10;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.userInteractionEnabled = NO;
    UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
    hit.translatesAutoresizingMaskIntoConstraints = NO;
    [hit addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:hit.topAnchor constant:4], [row.bottomAnchor constraintEqualToAnchor:hit.bottomAnchor constant:-4],
        [row.leadingAnchor constraintEqualToAnchor:hit.leadingAnchor constant:4], [row.trailingAnchor constraintEqualToAnchor:hit.trailingAnchor constant:-4]]];
    hit.layer.cornerRadius = 12;
    AutoACAddHighlight(hit);
    [hit addAction:[UIAction actionWithHandler:^(UIAction *a) {
        if (!selectable) { [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning]; return; }
        if ([gCleanSel containsObject:tag]) [gCleanSel removeObject:tag]; else [gCleanSel addObject:tag];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        paint();
        if (toggled) toggled();
    }] forControlEvents:UIControlEventTouchUpInside];
    return hit;
}

// Ô số liệu nhỏ: nhãn mono, số lớn, ghi chú
static UIView *AutoACStatTile(NSString *label, NSString *value, NSString *sub, UIColor *accent, UILabel **valueOut, UILabel **subOut) {
    UIView *tile = [[UIView alloc] init];
    tile.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.05];
    tile.layer.cornerRadius = 16;
    tile.layer.borderWidth = 0.5;
    tile.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.12].CGColor;
    UILabel *l = AutoACEyebrow(label);
    UILabel *v = AutoACLabel(value, 17, UIFontWeightBold, accent);
    v.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightBold];
    v.adjustsFontSizeToFitWidth = YES; v.minimumScaleFactor = 0.6;
    UILabel *sb = AutoACLabel(sub, 10.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
    sb.adjustsFontSizeToFitWidth = YES; sb.minimumScaleFactor = 0.7;
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[l, v, sb]];
    st.axis = UILayoutConstraintAxisVertical; st.spacing = 3;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [tile addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:tile.topAnchor constant:11], [st.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor constant:-11],
        [st.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor constant:11], [st.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:-9]]];
    if (valueOut) *valueOut = v;
    if (subOut) *subOut = sb;
    return tile;
}
// Khung xem dung lượng và dọn dẹp: mở từ "Xoá thủ công". Nút Dọn dẹp ngay luôn nổi ở đáy khung, dọn xong khung không đóng mà cập nhật số liệu.
// Nút viên thuốc có nền màu: iOS 15+ dùng UIButtonConfiguration; iOS 14 (mục tiêu tối thiểu) dùng thuộc tính cũ, tránh văng vì thiếu lớp
static void AutoACStyleCapsuleButton(UIButton *button, NSString *title, UIColor *background, BOOL busy) {
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.baseBackgroundColor = background;
        cfg.baseForegroundColor = UIColor.whiteColor;
        cfg.imagePadding = 8;
        cfg.title = title;
        cfg.showsActivityIndicator = busy;
        button.configuration = cfg;
    } else {
        [button setTitle:title forState:UIControlStateNormal];
        [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        button.backgroundColor = background;
        button.layer.cornerRadius = 25;
        button.clipsToBounds = YES;
    }
}

 void AutoACPresentStoragePanel(void) {
    UIWindow *window = AutoACKeyWindow();
    if (!window || gMenu) return;
    gChartEntrance = YES; gChartEntranceIdx = 0;
    gCleanSel = [NSMutableSet setWithArray:@[@"Library/Caches", @"tmp", @"Library/Saved Application State"]];   // mặc định chọn các mục an toàn
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ gChartEntrance = NO; });
    UIView *holder = [[UIView alloc] init];
    holder.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    scroll.contentInset = UIEdgeInsetsMake(0, 0, 8, 0);
    scroll.verticalScrollIndicatorInsets = UIEdgeInsetsMake(0, 0, 8, 0);
    [holder addSubview:scroll];
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 7;
    stack.layoutMarginsRelativeArrangement = YES;
    stack.layoutMargins = UIEdgeInsetsMake(2, 14, 8, 14);
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    // Nút nổi ở đáy
    UIView *floatGlass = [[UIView alloc] init];   // hai nút nhỏ cạnh nhau: Dọn dẹp (xanh) + Đóng (đỏ)
    floatGlass.translatesAutoresizingMaskIntoConstraints = NO;
    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    AutoACStyleCapsuleButton(closeButton, AutoACT(@"Đóng menu"), UIColor.systemRedColor, NO);
    [closeButton addAction:[UIAction actionWithHandler:^(UIAction *a) { AutoACDismissMenu(); }] forControlEvents:UIControlEventTouchUpInside];
    UIButton *cleanButton = [UIButton buttonWithType:UIButtonTypeSystem];
    cleanButton.translatesAutoresizingMaskIntoConstraints = NO;
    [floatGlass addSubview:cleanButton];
    [floatGlass addSubview:closeButton];

    NSLayoutConstraint *wish = [holder.heightAnchor constraintEqualToConstant:2000];   // muốn cao hết cỡ: khung dừng ở mép an toàn phía dưới, phần còn lại cuộn trong khung (không lơ lửng giữa màn hình)
    wish.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        wish,
        [scroll.topAnchor constraintEqualToAnchor:holder.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:holder.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        [cleanButton.topAnchor constraintEqualToAnchor:floatGlass.topAnchor],
        [cleanButton.bottomAnchor constraintEqualToAnchor:floatGlass.bottomAnchor],
        [cleanButton.leadingAnchor constraintEqualToAnchor:floatGlass.leadingAnchor],
        [closeButton.topAnchor constraintEqualToAnchor:floatGlass.topAnchor],
        [closeButton.bottomAnchor constraintEqualToAnchor:floatGlass.bottomAnchor],
        [closeButton.trailingAnchor constraintEqualToAnchor:floatGlass.trailingAnchor],
        [closeButton.leadingAnchor constraintEqualToAnchor:cleanButton.trailingAnchor constant:10],
        [closeButton.widthAnchor constraintEqualToAnchor:cleanButton.widthAnchor],
    ]];

    __block BOOL busy = NO;
    void (^updateButton)(void) = ^{
        NSString *title; UIColor *bg = UIColor.systemBlueColor;
        if (busy) {
            title = AutoACT(@"Đang dọn…");
        } else {
            BOOL nothing = gCleanSel.count == 0;
            unsigned long long selBytes = AutoACSelectedBytes();
            title = (selBytes > 0) ? [NSString stringWithFormat:AutoACT(@"Dọn dẹp · %@"), AutoACFormatBytes(selBytes)] : AutoACT(@"Dọn dẹp");
            if (nothing) bg = [UIColor.systemBlueColor colorWithAlphaComponent:0.55];
        }
        AutoACStyleCapsuleButton(cleanButton, title, bg, busy);
        cleanButton.enabled = !busy;
    };
    void (^fill)(void) = nil;
    fill = ^{
        for (UIView *v in [stack.arrangedSubviews copy]) { [stack removeArrangedSubview:v]; [v removeFromSuperview]; }
        updateButton();
        NSString *report = gStorageReport;
        if (!report || !gStorageBreakdown) {
            [stack addArrangedSubview:AutoACLabel(AutoACT(@"Đang tính…"), 14, UIFontWeightMedium, UIColor.secondaryLabelColor)];
            return;
        }
        NSMutableArray<NSString *> *lines = [[report componentsSeparatedByString:@"\n"] mutableCopy];
        NSString *first = lines.firstObject ?: @"";
        if (lines.count) [lines removeObjectAtIndex:0];
        NSRange tr = [first rangeOfString:@"  "];
        NSString *total = tr.location == NSNotFound ? first : [first substringToIndex:tr.location];

        // Tổng + thanh xếp chồng theo thư mục gốc
        double dataTotal = 0, maxRow = 0;
        unsigned long long bundleSize = 0;
        NSMutableArray<NSArray *> *dataRows = [NSMutableArray array];
        for (NSArray *r in gStorageBreakdown) {
            if ([r[0] isEqualToString:@"bundle"]) { bundleSize = [r[1] unsignedLongLongValue]; continue; }
            [dataRows addObject:r];
            dataTotal += [r[1] doubleValue];
            maxRow = MAX(maxRow, [r[1] doubleValue]);
        }
        NSMutableArray<NSNumber *> *segV = [NSMutableArray array];
        NSMutableArray<UIColor *> *segC = [NSMutableArray array];
        for (NSArray *r in dataRows) {
            NSString *n, *note; UIColor *c;
            AutoACStorageStyle(r[0], &n, &note, &c);
            [segV addObject:r[1]]; [segC addObject:c];
        }
        UILabel *totalCaption = AutoACLabel(AutoACT(@"dữ liệu YouTube trên máy"), 11, UIFontWeightRegular, UIColor.secondaryLabelColor);
        totalCaption.numberOfLines = 0;
        // Hero: tổng dung lượng lớn bên trái, vòng phân bổ phát sáng bên phải (giữa vòng là số sẽ dọn)
        NSString *totNum = total, *totUnit = @"";
        NSRange sp = [total rangeOfString:@" "];
        if (sp.location != NSNotFound) { totNum = [total substringToIndex:sp.location]; totUnit = [total substringFromIndex:sp.location]; }
        UILabel *bigTotal = [[UILabel alloc] init];
        NSMutableAttributedString *bt = [[NSMutableAttributedString alloc] initWithString:totNum attributes:@{NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:36 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.labelColor}];
        [bt appendAttributedString:[[NSAttributedString alloc] initWithString:totUnit attributes:@{NSFontAttributeName: [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightMedium], NSForegroundColorAttributeName: [UIColor colorWithRed:0.20 green:0.78 blue:0.95 alpha:1]}]];
        bigTotal.attributedText = bt;
        bigTotal.adjustsFontSizeToFitWidth = YES; bigTotal.minimumScaleFactor = 0.6;
        UIStackView *heroText = [[UIStackView alloc] initWithArrangedSubviews:@[AutoACEyebrow(AutoACT(@"Dữ liệu trên máy").uppercaseString), bigTotal, totalCaption]];
        heroText.axis = UILayoutConstraintAxisVertical; heroText.spacing = 6;
        AutoACDonutView *donut = AutoACMakeDonut(segV, segC, dataTotal, 100, 9, AutoACFormatBytes(AutoACSelectedBytes()), AutoACT(@"sẽ dọn"));
        [donut setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *hero = [[UIStackView alloc] initWithArrangedSubviews:@[heroText, donut]];
        hero.axis = UILayoutConstraintAxisHorizontal; hero.alignment = UIStackViewAlignmentCenter; hero.spacing = 12;
        [stack addArrangedSubview:AutoACChartCard(nil, @[hero])];

        // Ba ô số liệu
        unsigned long long safeBytes = 0, biggest = 0; NSString *biggestName = @"-"; double biggestPct = 0;
        for (NSArray *r in dataRows) {
            NSInteger lv; NSString *rt, *ef; UIColor *cc;
            AutoACCleanMeta(r[0], &lv, &rt, &ef, &cc);
            unsigned long long sz = [r[1] unsignedLongLongValue];
            if (lv == 0) safeBytes += sz;
            if (sz > biggest) { biggest = sz; NSString *nn, *nt; UIColor *dc; AutoACStorageStyle(r[0], &nn, &nt, &dc); biggestName = nn; biggestPct = dataTotal > 0 ? sz / dataTotal * 100.0 : 0; }
        }
        __block UILabel *selVal = nil, *selSub = nil;
        UIView *t1 = AutoACStatTile(AutoACT(@"Sẽ dọn"), AutoACFormatBytes(AutoACSelectedBytes()), [NSString stringWithFormat:AutoACT(@"đã chọn %lu mục"), (unsigned long)gCleanSel.count], UIColor.systemBlueColor, &selVal, &selSub);
        UIView *t2 = AutoACStatTile(AutoACT(@"An toàn"), AutoACFormatBytes(safeBytes), AutoACT(@"dọn không mất gì"), UIColor.systemGreenColor, nil, nil);
        UIView *t3 = bundleSize > 0 ? AutoACStatTile(AutoACT(@"Bản cài app"), AutoACFormatBytes(bundleSize), AutoACT(@"không tính vào tổng"), UIColor.systemPurpleColor, nil, nil)
            : AutoACStatTile(AutoACT(@"Số mục"), [NSString stringWithFormat:@"%lu", (unsigned long)dataRows.count], AutoACT(@"thư mục dữ liệu"), UIColor.systemPurpleColor, nil, nil);
        UIStackView *tiles = [[UIStackView alloc] initWithArrangedSubviews:@[t1, t2, t3]];
        tiles.axis = UILayoutConstraintAxisHorizontal; tiles.distribution = UIStackViewDistributionFillEqually; tiles.spacing = 8;
        [stack addArrangedSubview:tiles];

        // Bảng danh mục có ô tích
        void (^refreshSel)(void) = ^{
            NSString *bytes = AutoACFormatBytes(AutoACSelectedBytes());
            selVal.text = bytes;
            selSub.text = [NSString stringWithFormat:AutoACT(@"đã chọn %lu mục"), (unsigned long)gCleanSel.count];
            donut.centerTop.text = bytes;
            updateButton();
        };
        NSMutableArray<UIView *> *rowsUI = [NSMutableArray array];
        for (NSArray *r in dataRows) {
            if ([r[1] unsignedLongLongValue] < 1024 && ![r[0] isEqualToString:@"other"]) continue;   // mục trống thì ẩn cho gọn
            NSString *n, *note; UIColor *c;
            AutoACStorageStyle(r[0], &n, &note, &c);
            double v = [r[1] doubleValue];
            [rowsUI addObject:AutoACCleanRow(r[0], n, AutoACFormatBytes([r[1] unsignedLongLongValue]), [NSString stringWithFormat:@"%.0f%%", dataTotal > 0 ? v / dataTotal * 100.0 : 0], c, maxRow > 0 ? v / maxRow : 0, refreshSel)];
        }
        UIView *listCard = AutoACChartCard(AutoACT(@"Danh mục dọn dẹp"), rowsUI);


        // Mục lớn nhất
        NSMutableArray<UIView *> *top = [NSMutableArray array];
        double maxTop = 0;
        NSMutableArray<NSArray *> *topRows = [NSMutableArray array];
        for (NSString *line in lines) {
            NSRange r = [line rangeOfString:@"  "];
            if (r.location == NSNotFound) continue;
            NSString *sizeText = [line substringToIndex:r.location], *path = [line substringFromIndex:r.location + 2];
            double bytes = 0;   // đọc lại cỡ từ chuỗi đã định dạng không chính xác: dùng số + đơn vị
            NSScanner *sc = [NSScanner scannerWithString:[sizeText stringByReplacingOccurrencesOfString:@"," withString:@"."]];
            double num = 0; [sc scanDouble:&num];
            NSString *unit = [sizeText.lowercaseString containsString:@"gb"] ? @"gb" : ([sizeText.lowercaseString containsString:@"kb"] ? @"kb" : @"mb");
            bytes = num * ([unit isEqualToString:@"gb"] ? 1024.0 : ([unit isEqualToString:@"kb"] ? 1.0 / 1024.0 : 1.0));
            maxTop = MAX(maxTop, bytes);
            [topRows addObject:@[sizeText, path, @(bytes)]];
        }
        NSUInteger shown = 0;
        for (NSArray *r in topRows) {   // tối đa 4 dòng, mỗi dòng một hàng: đường dẫn rút gọn · dung lượng
            if (shown++ >= 4) break;
            NSString *path = r[1];
            path = [path stringByReplacingOccurrencesOfString:@"Library/Application Support/" withString:@"AppSupport/"];
            path = [path stringByReplacingOccurrencesOfString:@"Library/" withString:@""];
            UILabel *pl = AutoACLabel(path, 11, UIFontWeightRegular, UIColor.secondaryLabelColor);
            pl.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightRegular];
            pl.lineBreakMode = NSLineBreakByTruncatingMiddle;
            [pl setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
            UILabel *vl = AutoACLabel(r[0], 11, UIFontWeightBold, UIColor.labelColor);
            vl.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightBold];
            [vl setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [vl setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[pl, vl]];
            line.axis = UILayoutConstraintAxisHorizontal; line.spacing = 8;
            [top addObject:line];
        }
        if (top.count == 0) [top addObject:AutoACLabel(AutoACT(@"Không có mục nào từ 20 MB trở lên."), 11, UIFontWeightRegular, UIColor.secondaryLabelColor)];
        [stack addArrangedSubview:AutoACChartCard(AutoACT(@"Mục lớn nhất (từ 20 MB)"), top)];
        [stack addArrangedSubview:listCard];
    };
    __weak void (^weakFill)(void) = fill;   // nút không giữ khối fill (tránh vòng giữ); khung giữ nó qua nút "Tính lại"
    [cleanButton addAction:[UIAction actionWithHandler:^(UIAction *a) {
        if (busy) return;
        [[UIImpactFeedbackGenerator new] impactOccurred];
        busy = YES;
        updateButton();
        AutoACCleanSelected(^{
            busy = NO;
            gStorageRemovable = 0;
            if (weakFill) weakFill();   // số mới hiện ngay, rồi đo lại thật
            AutoACRefreshStorageReportForce(YES, ^{ if (weakFill) weakFill(); });
        });
    }] forControlEvents:UIControlEventTouchUpInside];
    fill();
    AutoACShowPanel(AutoACT(@"Xoá thủ công"), AutoACT(@"Dung lượng chi tiết và dọn dẹp"), holder, window.safeAreaInsets.top + 12,
                    AutoACT(@"Tính lại"), ^{
        gStorageReport = nil; gStorageBreakdown = nil;
        fill();
        AutoACRefreshStorageReportForce(YES, fill);
    });
    // Hai nút nằm riêng dưới khung, đứng độc lập như nút Xong của menu chính
    UIView *bd = gMenu;
    UIView *panelCard = bd.subviews.firstObject;
    if (bd && panelCard) {
        [bd addSubview:floatGlass];
        [NSLayoutConstraint activateConstraints:@[
            [floatGlass.leadingAnchor constraintEqualToAnchor:panelCard.leadingAnchor],
            [floatGlass.trailingAnchor constraintEqualToAnchor:panelCard.trailingAnchor],
            [floatGlass.bottomAnchor constraintEqualToAnchor:bd.safeAreaLayoutGuide.bottomAnchor constant:-12],
            [floatGlass.heightAnchor constraintEqualToConstant:50],
            [panelCard.bottomAnchor constraintLessThanOrEqualToAnchor:floatGlass.topAnchor constant:-10],
        ]];
        [bd layoutIfNeeded];
    }
    AutoACRefreshStorageReportForce(NO, fill);
}

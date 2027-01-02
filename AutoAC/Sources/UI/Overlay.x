#import "AutoAC.h"


#pragma mark - Tuỳ chỉnh Overlay

// Icon chất lượng tự vẽ: khung bo góc có chữ HD (template, nhận màu của nút). Các icon khác dùng SF Symbols như cũ
static UIImage *AutoACQualityIcon(void) {
    static UIImage *image;
    if (image) return image;
    CGSize size = CGSizeMake(20, 20);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGRect box = CGRectInset(CGRectMake(0, 0, size.width, size.height), 0.9, 0.9);
        UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:box];   // viền tròn (trước là vuông bo góc)
        path.lineWidth = 1.7;
        [UIColor.blackColor setStroke];
        [path stroke];
        NSDictionary *attributes = @{NSFontAttributeName: [UIFont systemFontOfSize:8.0 weight:UIFontWeightHeavy],
                                     NSForegroundColorAttributeName: UIColor.blackColor,
                                     NSKernAttributeName: @0.2};
        CGSize text = [@"HD" sizeWithAttributes:attributes];
        [@"HD" drawInRect:CGRectMake((size.width - text.width) / 2.0, (size.height - text.height) / 2.0, text.width, text.height)
           withAttributes:attributes];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

// Icon PiP: khung bo góc cùng cỡ và nét với icon HD, thêm ô nhỏ đặc ở góc dưới bên phải
// Nút ⏮️ ⏯️ ⏭️: biểu tượng nhỏ nằm trong vòng tròn viền, cùng nét với icon HD / PiP
static UIImage *AutoACRingedIcon(NSString *symbol) {
    static NSMutableDictionary<NSString *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *hit = cache[symbol];
    if (hit) return hit;
    CGSize size = CGSizeMake(20, 20);
    UIImage *glyph = [[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:8.5 weight:UIImageSymbolWeightBold]]
                       imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGRect box = CGRectInset(CGRectMake(0, 0, size.width, size.height), 0.9, 0.9);
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:box];
        ring.lineWidth = 1.7;
        [UIColor.blackColor setStroke];
        [ring stroke];
        if (glyph) {
            CGFloat nudge = [symbol isEqualToString:@"play.fill"] ? 0.6 : 0.0;
            [glyph drawInRect:CGRectMake((size.width - glyph.size.width) / 2.0 + nudge, (size.height - glyph.size.height) / 2.0, glyph.size.width, glyph.size.height)];
        }
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    cache[symbol] = image;
    return image;
}

static UIImage *AutoACPiPIcon(void) {
    static UIImage *image;
    if (image) return image;
    CGSize size = CGSizeMake(20, 20);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGRect box = CGRectInset(CGRectMake(0, 0, size.width, size.height), 0.9, 0.9);
        UIBezierPath *frame = [UIBezierPath bezierPathWithOvalInRect:box];   // viền tròn
        frame.lineWidth = 1.7;
        [UIColor.blackColor setStroke];
        [frame stroke];
        CGRect mini = CGRectMake(CGRectGetMaxX(box) - 4.2 - 6.4, CGRectGetMaxY(box) - 4.2 - 6.4, 6.4, 6.4);
        UIBezierPath *miniBox = [UIBezierPath bezierPathWithRoundedRect:mini cornerRadius:1.2];   // ô nhỏ là hình vuông rỗng (không phải chấm đặc)
        miniBox.lineWidth = 1.3;
        [UIColor.blackColor setStroke];
        [miniBox stroke];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

// Icon Hẹn giờ ngủ giống hệt YouTube: vầng trăng lưỡi liềm ở nửa trái/dưới của vòng tròn, nửa trên phải là ba nét đứt nối tiếp vòng.
// Vẽ trong khung 24×24, vòng ngoài sát mép khung (nét 2pt) nên bị co về cỡ chung cũng không lệch tâm.
static UIImage *AutoACSleepIcon(void) {
    static UIImage *image;
    if (image) return image;
    CGSize size = CGSizeMake(24, 24);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGPoint O = CGPointMake(12, 12), K = CGPointMake(16.4, 7.6);   // tâm vòng ngoài và tâm vòng khoét
        CGFloat R = 11.0, r = 9.4;
        CGFloat dx = K.x - O.x, dy = K.y - O.y, d = hypot(dx, dy);
        CGFloat a = (R * R - r * r + d * d) / (2 * d), h = sqrt(MAX(R * R - a * a, 0));
        CGPoint P = CGPointMake(O.x + a * dx / d, O.y + a * dy / d);
        CGPoint I1 = CGPointMake(P.x + h * dy / d, P.y - h * dx / d);   // giao điểm phía trên
        CGPoint I2 = CGPointMake(P.x - h * dy / d, P.y + h * dx / d);   // giao điểm phía phải-dưới
        CGFloat o1 = atan2(I1.y - O.y, I1.x - O.x), o2 = atan2(I2.y - O.y, I2.x - O.x);
        CGFloat k1 = atan2(I1.y - K.y, I1.x - K.x), k2 = atan2(I2.y - K.y, I2.x - K.x);
        [UIColor.blackColor setStroke];
        // vầng trăng: cung ngoài đi ngược chiều kim đồng hồ qua bên trái và đáy, rồi cung lõm quay về
        UIBezierPath *moon = [UIBezierPath bezierPath];
        [moon addArcWithCenter:O radius:R startAngle:o1 endAngle:o2 clockwise:NO];
        [moon addArcWithCenter:K radius:r startAngle:k2 endAngle:k1 clockwise:YES];
        [moon closePath];
        moon.lineWidth = 2.0;
        moon.lineCapStyle = kCGLineCapRound;
        moon.lineJoinStyle = kCGLineJoinRound;
        [moon stroke];
        // ba nét đứt trên phần vòng bị khoét (từ giao điểm trên sang giao điểm dưới theo chiều kim đồng hồ)
        CGFloat span = o2 - o1;
        if (span < 0) span += 2 * M_PI;
        CGFloat margin = 20.0 * M_PI / 180.0, dash = 13.0 * M_PI / 180.0;
        CGFloat gap = (span - 2 * margin - 3 * dash) / 2.0;
        for (int i = 0; i < 3; i++) {
            CGFloat from = o1 + margin + i * (dash + gap);
            UIBezierPath *piece = [UIBezierPath bezierPathWithArcCenter:O radius:R startAngle:from endAngle:from + dash clockwise:YES];
            piece.lineWidth = 2.0;
            piece.lineCapStyle = kCGLineCapRound;
            [piece stroke];
        }
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

// Icon Tốc độ phát giống hệt YouTube: vòng tròn nét đứt (8 nét) và tam giác phát bo góc ở giữa. Khung 24×24, vòng sát mép khung.
static UIImage *AutoACSpeedIcon(void) {
    static UIImage *image;
    if (image) return image;
    CGSize size = CGSizeMake(24, 24);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGPoint C = CGPointMake(12, 12);
        CGFloat R = 11.0;
        [UIColor.blackColor setStroke];
        [UIColor.blackColor setFill];
        CGFloat half = (3.4 / 2.0) / R;   // nửa độ dài nét (rad), chưa tính đầu tròn
        for (int i = 0; i < 8; i++) {
            CGFloat mid = (22.5 + 45.0 * i) * M_PI / 180.0;
            UIBezierPath *piece = [UIBezierPath bezierPathWithArcCenter:C radius:R startAngle:mid - half endAngle:mid + half clockwise:YES];
            piece.lineWidth = 2.0;
            piece.lineCapStyle = kCGLineCapRound;
            [piece stroke];
        }
        UIBezierPath *play = [UIBezierPath bezierPath];
        [play moveToPoint:CGPointMake(9.5, 7.6)];
        [play addLineToPoint:CGPointMake(9.5, 16.4)];
        [play addLineToPoint:CGPointMake(16.9, 12.0)];
        [play closePath];
        play.lineWidth = 1.8;
        play.lineJoinStyle = kCGLineJoinRound;
        [play fill];
        [play stroke];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

// Cắt khung ảnh sát phần có nét vẽ (đo trên bản vẽ độ phân giải cao): SF Symbols có lề trống quanh nét, nên cùng "cỡ" nhưng nhìn nhỏ hơn
// icon tự vẽ kín khung như Hẹn giờ. Cắt sát nét rồi mới co về cỡ chung thì mọi icon cao rộng như nhau.
static UIImage *AutoACInkTrimmed(UIImage *image) {
    if (!image) return nil;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 4.0;
    format.opaque = NO;
    UIGraphicsImageRenderer *probe = [[UIGraphicsImageRenderer alloc] initWithSize:image.size format:format];
    UIImage *flat = [probe imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0, 0, image.size.width, image.size.height)];
    }];
    CGImageRef cg = flat.CGImage;
    size_t w = cg ? CGImageGetWidth(cg) : 0, h = cg ? CGImageGetHeight(cg) : 0;
    if (w < 4 || h < 4 || w > 2400 || h > 2400) return image;
    CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, w, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!ctx) return image;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    const uint8_t *data = (const uint8_t *)CGBitmapContextGetData(ctx);
    size_t minX = w, minY = h, maxX = 0, maxY = 0;
    if (data) {
        for (size_t y = 0; y < h; y++) {
            for (size_t x = 0; x < w; x++) {
                if (data[y * w + x] <= 24) continue;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
            }
        }
    }
    CGContextRelease(ctx);
    if (maxX < minX || maxY < minY) return image;
    CGRect ink = CGRectMake(minX / 4.0, minY / 4.0, (maxX - minX + 1) / 4.0, (maxY - minY + 1) / 4.0);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:ink.size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(-ink.origin.x, -ink.origin.y, image.size.width, image.size.height)];
    }];
}

// Vòng tròn khung của các icon "Tải xuống", "Phát ngoài": đúng cỡ và nét với vòng của icon Hẹn giờ / Tốc độ (khung 24×24, vòng sát mép, nét 2pt)
static void AutoACStrokeFrameRing(void) {
    UIBezierPath *ring = [UIBezierPath bezierPathWithArcCenter:CGPointMake(12, 12) radius:11.0 startAngle:0 endAngle:2 * M_PI clockwise:YES];
    ring.lineWidth = 2.0;
    [ring stroke];
}

// Icon Tải xuống: vòng tròn và mũi tên xuống ở giữa (khung tròn thay vì vuông, cùng cỡ icon Hẹn giờ)
static UIImage *AutoACDownloadIcon(void) {
    static UIImage *image;
    if (image) return image;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
    image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.blackColor setStroke];
        AutoACStrokeFrameRing();
        UIBezierPath *arrow = [UIBezierPath bezierPath];
        [arrow moveToPoint:CGPointMake(12.0, 6.6)];
        [arrow addLineToPoint:CGPointMake(12.0, 16.6)];
        [arrow moveToPoint:CGPointMake(7.9, 12.6)];
        [arrow addLineToPoint:CGPointMake(12.0, 16.7)];
        [arrow addLineToPoint:CGPointMake(16.1, 12.6)];
        arrow.lineWidth = 2.0;
        arrow.lineCapStyle = kCGLineCapRound;
        arrow.lineJoinStyle = kCGLineJoinRound;
        [arrow stroke];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

// Icon chế độ Short (Lặp / Tự cuộn / Không cuộn): cùng khung tròn 24×24, nét 2 và cỡ như icon Tải xuống nên hai nút đứng cạnh nhau bằng nhau
static UIImage *AutoACShortsModeIcon(NSInteger mode) {
    static UIImage *cache[3];
    NSInteger m = MAX(0, MIN(2, mode));
    if (cache[m]) return cache[m];
    NSString *name = m == 0 ? @"repeat.1" : (m == 1 ? @"arrow.up.arrow.down" : @"stop.fill");
    UIImage *glyph = [[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:m == 2 ? 9.0 : 10.5 weight:UIImageSymbolWeightBold]]
                       imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
    cache[m] = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.blackColor setStroke];
        AutoACStrokeFrameRing();
        if (glyph) [glyph drawInRect:CGRectMake((24 - glyph.size.width) / 2.0, (24 - glyph.size.height) / 2.0, glyph.size.width, glyph.size.height)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return cache[m];
}

// Icon Phát ngoài / Mở trong app: vòng tròn và mũi tên chéo lên phải ở giữa
static UIImage *AutoACExternalIcon(void) {
    static UIImage *image;
    if (image) return image;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
    image = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.blackColor setStroke];
        AutoACStrokeFrameRing();
        UIBezierPath *arrow = [UIBezierPath bezierPath];
        [arrow moveToPoint:CGPointMake(8.4, 15.6)];
        [arrow addLineToPoint:CGPointMake(15.6, 8.4)];
        [arrow moveToPoint:CGPointMake(9.4, 8.4)];
        [arrow addLineToPoint:CGPointMake(15.6, 8.4)];
        [arrow addLineToPoint:CGPointMake(15.6, 14.6)];
        arrow.lineWidth = 2.0;
        arrow.lineCapStyle = kCGLineCapRound;
        arrow.lineJoinStyle = kCGLineJoinRound;
        [arrow stroke];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

// Icon Lặp video: hai mũi tên nối thành vòng tròn (khung tròn), cắt sát nét để cùng cỡ icon Hẹn giờ; bản đang bật có số 1 ở giữa
static UIImage *AutoACLoopIcon(BOOL single) {
    static UIImage *plain, *one;
    UIImage *cached = single ? one : plain;
    if (cached) return cached;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium];
    UIImage *base = [UIImage systemImageNamed:@"arrow.triangle.2.circlepath" withConfiguration:config] ?:
                    [UIImage systemImageNamed:@"arrow.2.circlepath" withConfiguration:config] ?:
                    [UIImage systemImageNamed:@"repeat" withConfiguration:config];
    if (base == nil) return nil;
    base = [base imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    CGSize size = base.size;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *drawn = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [base drawInRect:CGRectMake(0, 0, size.width, size.height)];
        if (single) {
            NSDictionary *attributes = @{NSFontAttributeName: [UIFont systemFontOfSize:size.height * 0.36 weight:UIFontWeightHeavy],
                                         NSForegroundColorAttributeName: UIColor.blackColor};
            CGSize text = [@"1" sizeWithAttributes:attributes];
            [@"1" drawInRect:CGRectMake((size.width - text.width) / 2.0, (size.height - text.height) / 2.0, text.width, text.height)
              withAttributes:attributes];
        }
    }];
    UIImage *image = [AutoACInkTrimmed(drawn) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (single) one = image; else plain = image;
    return image;
}

// Mọi icon Overlay (SF Symbols lẫn icon tự vẽ) được đặt vào cùng một khung vuông và co/giãn nhẹ về cùng cỡ hiển thị 22pt,
// nên cùng chiều cao, cùng độ lớn và căn giữa như nhau (trước đây HD/PiP 22×16 bị dẹp so với icon vuông/tròn).
// Tải xuống, Phát ngoài, Lặp video dùng khung tròn tự vẽ / đã cắt sát nét nên bằng đúng cỡ icon Hẹn giờ.
static UIImage *AutoACNormalizedIconT(UIImage *image, CGFloat target) {
    if (!image) return nil;
    const CGFloat canvas = 30.0;   // 30 = cỡ nút nổi: icon luôn nằm chính giữa vòng tròn kính
    CGFloat maxDim = MAX(image.size.width, image.size.height);
    if (maxDim < 1) return image;
    CGFloat scale = MIN(MAX(target / maxDim, 0.8), 1.3);
    CGSize drawn = CGSizeMake(image.size.width * scale, image.size.height * scale);
    UIImage *source = [image imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(canvas, canvas)];
    UIImage *result = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [source drawInRect:CGRectMake((canvas - drawn.width) / 2.0, (canvas - drawn.height) / 2.0, drawn.width, drawn.height)];
    }];
    return [result imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage *AutoACNormalizedIcon(UIImage *image) { return AutoACNormalizedIconT(image, 26.0); }   // vòng tròn ngoài icon overlay sát mép kính (26/30), lớn hơn glyph bánh răng gốc (22)

static UIImage *AutoACSymbolImage(NSString *symbol, UIImageSymbolConfiguration *cfg) {
    static NSMutableDictionary<NSString *, UIImage *> *cache;
    static dispatch_once_t cacheOnce;
    dispatch_once(&cacheOnce, ^{
        cache = [NSMutableDictionary dictionary];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { [cache removeAllObjects]; }];
    });
    NSString *key = [NSString stringWithFormat:@"%@|%@", symbol, cfg ?: @""];
    UIImage *hit = cache[key];
    if (hit) return hit;
    UIImage *raw = nil;
    if ([symbol isEqualToString:@"acg.quality"]) raw = AutoACQualityIcon();
    else if ([symbol isEqualToString:@"acg.pip"]) raw = AutoACPiPIcon();
    else if ([symbol isEqualToString:@"acg.prev"]) raw = AutoACRingedIcon(@"backward.fill");
    else if ([symbol isEqualToString:@"acg.play"]) raw = AutoACRingedIcon(@"play.fill");
    else if ([symbol isEqualToString:@"acg.pause"]) raw = AutoACRingedIcon(@"pause.fill");
    else if ([symbol isEqualToString:@"acg.next"]) raw = AutoACRingedIcon(@"forward.fill");
    else if ([symbol isEqualToString:@"acg.lock"]) raw = AutoACRingedIcon(@"lock.fill");   // khoá có vòng tròn bọc như các nút khác
    else if ([symbol isEqualToString:@"acg.mute"]) raw = AutoACRingedIcon(@"speaker.slash.fill");   // đang im lặng: loa gạch chéo trong vòng tròn
    else if ([symbol isEqualToString:@"acg.unmute"]) raw = AutoACRingedIcon(@"speaker.wave.2.fill");   // đang có tiếng: loa phát sóng, bấm để im lặng
    else if ([symbol isEqualToString:@"acg.unlock"]) raw = AutoACRingedIcon(@"lock.open.fill");   // mở khoá: cùng vòng tròn, cùng cỡ với icon khoá
    else if ([symbol isEqualToString:@"acg.fullscreen"]) raw = AutoACRingedIcon(@"arrow.up.left.and.arrow.down.right");   // mở rộng toàn màn hình: vòng tròn trắng + mũi tên mở ra
    else if ([symbol isEqualToString:@"acg.fullscreen.exit"]) raw = AutoACRingedIcon(@"arrow.down.right.and.arrow.up.left");   // thu nhỏ: vòng tròn trắng + mũi tên thu vào
    else if ([symbol isEqualToString:@"acg.sleep"]) raw = AutoACSleepIcon();
    else if ([symbol isEqualToString:@"acg.speed"]) raw = AutoACSpeedIcon();
    else if ([symbol isEqualToString:@"acg.download"]) raw = AutoACDownloadIcon();
    else if ([symbol isEqualToString:@"acg.external"]) raw = AutoACExternalIcon();
    else if ([symbol isEqualToString:@"acg.mode.loop"]) raw = AutoACShortsModeIcon(0);
    else if ([symbol isEqualToString:@"acg.mode.scroll"]) raw = AutoACShortsModeIcon(1);
    else if ([symbol isEqualToString:@"acg.mode.stop"]) raw = AutoACShortsModeIcon(2);
    else if ([symbol isEqualToString:@"acg.loop"]) raw = AutoACLoopIcon(NO);
    else if ([symbol isEqualToString:@"acg.loop.1"]) raw = AutoACLoopIcon(YES);
    else {
        raw = [UIImage systemImageNamed:symbol withConfiguration:cfg];
        if (!raw && [symbol hasSuffix:@".fill"]) raw = [UIImage systemImageNamed:[symbol substringToIndex:symbol.length - 5] withConfiguration:cfg];
        if (!raw) raw = [UIImage systemImageNamed:@"circle" withConfiguration:cfg];   // biểu tượng chưa có trên bản iOS này (vd. tshirt, graduationcap): vẽ vòng tròn thay vì để ô trống
    }
    UIImage *result = AutoACNormalizedIcon(raw);
    if (result) cache[key] = result;
    return result;
}

// Các nút công cụ AutoAC trên trình phát. "key" là khoá bật/tắt sẵn có của từng nút (giữ nguyên để bản sao lưu cũ vẫn dùng được)
static NSArray<NSDictionary *> *AutoACOverlayCatalog(void) {
    return @[
        @{@"id": @"download", @"title": AutoACT(@"Tải xuống"), @"symbol": @"acg.download", @"key": kPlayerFloatKey},
        @{@"id": @"speed", @"title": AutoACT(@"Tốc độ"), @"symbol": @"acg.speed", @"key": kPlayerSpeedBtnKey},
        @{@"id": @"pip", @"title": @"PiP", @"symbol": @"acg.pip", @"key": kPlayerPiPKey},
        @{@"id": @"sleep", @"title": AutoACT(@"Hẹn giờ"), @"symbol": @"acg.sleep", @"key": kPlayerSleepBtnKey},
        @{@"id": @"external", @"title": AutoACT(@"Phát ngoài"), @"symbol": @"acg.external", @"key": kPlayerExternalKey},
        @{@"id": @"quality", @"title": AutoACT(@"Chất lượng"), @"symbol": @"acg.quality", @"key": kPlayerQualityKey},
        @{@"id": @"loop", @"title": AutoACT(@"Lặp video"), @"symbol": @"acg.loop", @"key": kPlayerLoopKey},
        @{@"id": @"prev", @"title": AutoACT(@"Bài trước"), @"symbol": @"acg.prev", @"key": kPlayerPrevKey},
        @{@"id": @"playpause", @"title": AutoACT(@"Phát / Dừng"), @"symbol": @"acg.play", @"key": kPlayerPlayPauseKey},
        @{@"id": @"next", @"title": AutoACT(@"Bài sau"), @"symbol": @"acg.next", @"key": kPlayerNextKey},
        @{@"id": @"screenlock", @"title": AutoACT(@"Khoá màn hình"), @"symbol": @"acg.lock", @"key": kPlayerScreenLockKey},
        @{@"id": @"mute", @"title": AutoACT(@"Im lặng"), @"symbol": @"acg.unmute", @"key": kPlayerMuteKey},
        @{@"id": @"share", @"title": AutoACT(@"Chia sẻ"), @"symbol": @"square.and.arrow.up", @"key": kPlayerShareBtnKey},
        @{@"id": @"copylink", @"title": AutoACT(@"Liên kết"), @"symbol": @"link", @"key": kPlayerCopyLinkBtnKey},
        @{@"id": @"subs", @"title": AutoACT(@"Phụ đề"), @"symbol": @"captions.bubble.fill", @"key": kPlayerSubsBtnKey},
        @{@"id": @"sponsor", @"title": @"Adblock", @"symbol": @"shield.lefthalf.filled", @"key": kPlayerSponsorBtnKey},
        @{@"id": @"poi", @"title": AutoACT(@"Đoạn hay nhất"), @"symbol": @"star.fill", @"key": kPlayerPOIBtnKey},
    ];
}

static NSDictionary *AutoACOverlayEntry(NSString *ident) {
    for (NSDictionary *c in AutoACOverlayCatalog()) if ([c[@"id"] isEqualToString:ident]) return c;
    return nil;
}

// Chia các nút vào hàng trên, hàng dưới, cột trái, cột phải và tắt. Nút đang bật mà chưa được xếp vào hàng trên theo A-Z.
// Nút ở cột trái/phải là độc quyền (không thể cùng lúc ở hàng trên/dưới).
// Giữ tối đa `cap` nút cuối danh sách (gần nút toàn màn hình), nhưng luôn giữ nút Phát / Dừng nếu có: thiếu chỗ cũng không mất nút tạm dừng
static NSArray<NSDictionary *> *AutoACKeepTools(NSArray<NSDictionary *> *tools, NSUInteger cap) {
    if (tools.count <= cap) return tools;
    NSArray<NSDictionary *> *tail = [tools subarrayWithRange:NSMakeRange(tools.count - cap, cap)];
    NSDictionary *pp = nil;
    for (NSDictionary *t in tools) if ([t[@"id"] isEqualToString:@"playpause"]) { pp = t; break; }
    if (!pp || [tail containsObject:pp]) return tail;
    NSMutableArray *out = [NSMutableArray array];
    NSArray *rest = [tools subarrayWithRange:NSMakeRange(tools.count - cap + 1, cap - 1)];
    for (NSDictionary *t in tools) if (t == pp || [rest containsObject:t]) [out addObject:t];
    return out;
}
static void AutoACOverlayLayoutFull(NSArray<NSString *> **topOut, NSArray<NSString *> **bottomOut, NSArray<NSString *> **offOut,
                                     NSArray<NSString *> **leftOut, NSArray<NSString *> **rightOut);
void AutoACOverlayLayout(NSArray<NSString *> **topOut, NSArray<NSString *> **bottomOut, NSArray<NSString *> **offOut) {
    AutoACOverlayLayoutFull(topOut, bottomOut, offOut, NULL, NULL);
}
static void AutoACOverlayLayoutFull(NSArray<NSString *> **topOut, NSArray<NSString *> **bottomOut, NSArray<NSString *> **offOut,
                                     NSArray<NSString *> **leftOut, NSArray<NSString *> **rightOut) {
    NSArray<NSDictionary *> *catalog = AutoACOverlayCatalog();
    NSMutableSet<NSString *> *enabled = [NSMutableSet set];
    for (NSDictionary *c in catalog) if ([kPrefs boolForKey:c[@"key"]]) [enabled addObject:c[@"id"]];
    NSMutableSet<NSString *> *placed = [NSMutableSet set];
    // Cột trái / phải ưu tiên trước (độc quyền): nút ở đây không vào hàng ngang
    NSMutableArray<NSString *> *left = [NSMutableArray array], *right = [NSMutableArray array];
    for (NSArray *pair in @[@[kOverlayLeftKey, left], @[kOverlayRightKey, right]]) {
        NSMutableArray<NSString *> *col = pair[1];
        NSArray *stored = [kPrefs arrayForKey:pair[0]] ?: @[];
        for (id ident in stored) {
            if (![ident isKindOfClass:NSString.class] || ![enabled containsObject:ident] || [col containsObject:ident]) continue;
            [col addObject:ident];
            [placed addObject:ident];
        }
    }
    NSMutableArray<NSString *> *top = [NSMutableArray array], *bottom = [NSMutableArray array];
    for (NSArray *pair in @[@[kOverlayTopKey, top], @[kOverlayBottomKey, bottom]]) {
        NSMutableArray<NSString *> *row = pair[1];
        NSArray *stored = [kPrefs arrayForKey:pair[0]] ?: @[];
        for (id ident in stored) {
            if (![ident isKindOfClass:NSString.class] || ![enabled containsObject:ident] || [placed containsObject:ident] || [row containsObject:ident]) continue;
            [row addObject:ident];   // một nút có thể nằm ở cả hai hàng ngang ("Tất cả")
            [placed addObject:ident];
        }
    }
    NSMutableArray<NSDictionary *> *rest = [NSMutableArray array], *off = [NSMutableArray array];
    for (NSDictionary *c in catalog) {
        if ([placed containsObject:c[@"id"]]) continue;
        [([enabled containsObject:c[@"id"]] ? rest : off) addObject:c];
    }
    NSComparator byTitle = ^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return AutoACCompareVI(a[@"title"], b[@"title"]); };
    [rest sortUsingComparator:byTitle];
    [off sortUsingComparator:byTitle];
    for (NSDictionary *c in rest) [top addObject:c[@"id"]];
    NSMutableArray<NSString *> *offIDs = [NSMutableArray array];
    for (NSDictionary *c in off) [offIDs addObject:c[@"id"]];
    if (topOut) *topOut = top;
    if (bottomOut) *bottomOut = bottom;
    if (offOut) *offOut = offIDs;
    if (leftOut) *leftOut = left;
    if (rightOut) *rightOut = right;
}

CGFloat gAutoACToolStep = 0;   // bước (tâm-tâm) đo gần nhất từ cột icon gốc của hàng trên; hàng dưới dùng lại cho cùng khoảng cách

NSString *AutoACOverlayNames(NSArray<NSString *> *ids) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *ident in ids) [names addObject:AutoACOverlayEntry(ident)[@"title"] ?: ident];
    return names.count ? [names componentsJoinedByString:@", "] : @"—";
}

static void AutoACOverlaySaveFull(NSArray<NSString *> *top, NSArray<NSString *> *bottom, NSArray<NSString *> *off,
                                   NSArray<NSString *> *left, NSArray<NSString *> *right) {
    for (NSString *ident in off) {
        NSDictionary *c = AutoACOverlayEntry(ident);
        if (c) [kPrefs setBool:NO forKey:c[@"key"]];
    }
    // Nút ở hàng ngang hoặc cột dọc đều bật; nút ở "tắt" mới tắt
    NSMutableArray<NSString *> *active = [NSMutableArray arrayWithArray:top];
    for (NSString *s in bottom) if (![active containsObject:s]) [active addObject:s];
    for (NSString *s in left ?: @[]) if (![active containsObject:s]) [active addObject:s];
    for (NSString *s in right ?: @[]) if (![active containsObject:s]) [active addObject:s];
    for (NSString *ident in active) {
        NSDictionary *c = AutoACOverlayEntry(ident);
        if (c) [kPrefs setBool:YES forKey:c[@"key"]];
    }
    [kPrefs setObject:top forKey:kOverlayTopKey];
    [kPrefs setObject:bottom forKey:kOverlayBottomKey];
    if (left) [kPrefs setObject:left forKey:kOverlayLeftKey];
    if (right) [kPrefs setObject:right forKey:kOverlayRightKey];
    AutoACRelayoutPlayerTools();
}
// Bản 2.1.64 có hai công tắc hàng trên/hàng dưới: chuyển một lần sang cách xếp mới (ai chỉ bật hàng dưới thì các nút ở hàng dưới)
 void AutoACOverlayMigrateLegacy(void) {
    BOOL hadLegacy = [kPrefs objectForKey:@"kPlayerTopRow"] != nil || [kPrefs objectForKey:@"kPlayerBottomRow"] != nil;
    if (!hadLegacy) return;
    BOOL topExplicitOff = [kPrefs objectForKey:@"kPlayerTopRow"] != nil && ![kPrefs boolForKey:@"kPlayerTopRow"];
    if (topExplicitOff && [kPrefs boolForKey:@"kPlayerBottomRow"] && [kPrefs objectForKey:kOverlayBottomKey] == nil) {
        NSMutableArray<NSString *> *ids = [NSMutableArray array];
        for (NSDictionary *c in AutoACOverlayCatalog()) if ([kPrefs boolForKey:c[@"key"]]) [ids addObject:c[@"id"]];
        [kPrefs setObject:@[] forKey:kOverlayTopKey];
        [kPrefs setObject:ids forKey:kOverlayBottomKey];
    }
    [kPrefs removeObjectForKey:@"kPlayerTopRow"];
    [kPrefs removeObjectForKey:@"kPlayerBottomRow"];
}
static CGFloat gOverlayK = 0.4;
// Số ô TỐI ĐA của mỗi hàng đo từ ảnh toàn màn hình thật (hàng trên 15 icon, hàng dưới 12 icon): bảng demo luôn có đúng chừng đó ô,
// khoảng cách demo được chia tỉ lệ cho vừa (trình phát thật toàn màn hình khớp 1–1; dọc vẫn ẩn bớt khi hết chỗ)
static const NSInteger kOverlayBoardTop = 15, kOverlayBoardBottom = 12;   // hàng dưới 12 ô (không tính nút toàn màn hình): = 15 ô hàng trên − khung giờ (~2,7 ô) − 1
static BOOL AutoACOverlayOn(void) { return [kPrefs boolForKey:kOverlayAutoACKey]; }
static CGFloat AutoACOverlayNat(void) { return 20.0; }          // đường kính nút tròn
static CGFloat AutoACOverlayGap(void) { return 10.0; } // khoảng cách giữa hai nút: nút 22 + 13 = bước 35 ≈ 1,6 lần cỡ nút, đúng tỉ lệ nút 30 / bước 48 trên trình phát thật
static CGFloat AutoACOverlayStripH(void) { return AutoACOverlayNat() + 4.0; }   // = cỡ nút + 2×2pt đệm: đúng tỉ lệ viên kính thật (D + 4)
static CGFloat AutoACOverlayPad(void) { return (AutoACOverlayStripH() - AutoACOverlayNat()) / 2.0; }   // đệm đều giữa icon và mép kính
static CGFloat AutoACOverlayRM(void) { return 14.0; }           // lề trái / phải của trình phát
static CGFloat AutoACOverlayOffStripHeightFor(NSInteger slots) {
    NSInteger rows = MAX(1, (slots + kOverlayOffPerRow - 1) / kOverlayOffPerRow);
    return kOverlayOffStripHeight + (CGFloat)(rows - 1) * kOverlayOffRowPitch;
}   // dải "đang tắt": nút 38 pt + nhãn dưới nút (đồng bộ cỡ icon với bảng Tuỳ chỉnh tab)
// Hàng dưới chừa chỗ cho nút toàn màn hình gốc (bên phải, cùng hàng) như trên trình phát thật
// Mép phải để chip tính vị trí (chip cuối cách mép 12): hàng trên thẳng cột với ⚙️; hàng dưới dừng trước nút toàn màn hình
static CGFloat AutoACOverlayEdge(NSInteger strip, CGFloat boardWidth) {
    CGFloat right = boardWidth - AutoACOverlayRM() - AutoACOverlayPad();   // nút cuối cách mép kính đúng đệm, thẳng cột với icon gốc
    if (strip == 1) right -= AutoACOverlayNat() + AutoACOverlayGap();
    return right + 12.0;
}

// Bước ô của demo: lấy theo hàng trên (15 ô trải từ lề trái đến cột CC); hàng dưới dùng CÙNG bước nên icon hai hàng bằng nhau và khớp tỉ lệ trình phát thật
static CGFloat AutoACOverlayDemoStep(CGFloat boardWidth) {
    CGFloat right = AutoACOverlayEdge(0, boardWidth) - 12 - AutoACOverlayNat();
    CGFloat byTop = (right - (AutoACOverlayRM() + AutoACOverlayPad())) / (CGFloat)(kOverlayBoardTop - 1);   // 15 ô hàng trên trong lề
    CGFloat byBottom = (right - (AutoACOverlayRM() + AutoACOverlayPad() + 4.0)) / ((CGFloat)kOverlayBoardBottom + 2.7 + 0.3);   // 12 ô hàng dưới + khung giờ (2,7 ô) + 1 ô cột CC phía sau, vừa kín
    return MAX(MIN(byTop, byBottom), 8.0);
}
// Khung giờ thật rộng ≈ 2,7 ô (đo từ ảnh toàn màn hình: ~400px trên bước ~147px)
static CGFloat AutoACOverlayDemoClockW(CGFloat boardWidth) { return round(2.7 * AutoACOverlayDemoStep(boardWidth)); }

// Màu riêng cho từng khung: hàng trên xanh lá, hàng dưới tím, đang ẩn xanh lá, cột trái cam, cột phải xanh lá
static UIColor *AutoACOverlayStripColor(NSInteger strip) {
    if (strip == 0) return UIColor.systemGreenColor;
    if (strip == 1) return UIColor.systemPurpleColor;
    if (strip == 3) return UIColor.systemOrangeColor;
    if (strip == 4) return UIColor.systemGreenColor;
    return UIColor.systemGreenColor;   // strip 2 (ĐANG ẨN): xanh lá
}

static NSString *AutoACOverlayKey(NSInteger strip, NSString *ident) {
    return [NSString stringWithFormat:@"%ld|%@", (long)strip, ident];
}

// ── Vị trí tự do trong hàng trên / hàng dưới ──
// kOverlaySlotKey = { "dải|mã nút": số ô }: hàng trên / dưới đếm từ ô sát bánh răng (hoặc cụm icon gốc) sang trái, cột dọc đếm từ trên xuống.
// Cùng một số ô cho cả bảng lẫn trình phát thật (dọc, ngang, toàn màn hình) nên vị trí và khoảng cách luôn khớp; kOverlayPosKey (tỉ lệ 0…1) chỉ còn để chuyển dữ liệu cũ.
static NSDictionary<NSString *, NSNumber *> *AutoACOverlayPositions(void) {
    id value = [kPrefs objectForKey:kOverlaySlotKey];
    if ([value isKindOfClass:NSDictionary.class] && ![kPrefs boolForKey:@"kOverlayBoardV5"]) {   // một lần: số ô tối đa đổi (hàng trên → 15, hàng dưới → 12); nút bám mép trái giữ nguyên khoảng cách tới mép trái
        NSMutableDictionary<NSString *, NSNumber *> *mig = [(NSDictionary *)value mutableCopy];
        for (NSNumber *sNum in @[@0, @1]) {
            NSInteger strip = sNum.integerValue, oldB = [kPrefs integerForKey:strip == 0 ? @"kOverlayBoardSlotsTop" : @"kOverlayBoardSlotsBottom"], newB = strip == 0 ? kOverlayBoardTop : kOverlayBoardBottom;
            if (oldB < 2) oldB = strip == 0 ? 11 : 7;
            NSString *prefix = [NSString stringWithFormat:@"%ld|", (long)strip];
            NSMutableArray<NSNumber *> *ks = [NSMutableArray array];
            for (NSString *key in mig.allKeys) if ([key hasPrefix:prefix] && [mig[key] isKindOfClass:NSNumber.class]) [ks addObject:mig[key]];
            [ks sortUsingSelector:@selector(compare:)];
            NSMutableSet<NSNumber *> *run = [NSMutableSet set];
            NSInteger prev = -999;
            for (NSNumber *v in ks) { if (run.count == 0 || v.integerValue == prev + 1) { [run addObject:v]; prev = v.integerValue; } else break; }
            if (newB == oldB) continue;
            for (NSString *key in mig.allKeys) {
                if (![key hasPrefix:prefix] || ![mig[key] isKindOfClass:NSNumber.class]) continue;
                NSInteger k = mig[key].integerValue;
                if (k >= (oldB + 1) / 2 && ![run containsObject:mig[key]]) mig[key] = @(MAX(k + newB - oldB, 0));
            }
        }
        [kPrefs setObject:mig forKey:kOverlaySlotKey];
        [kPrefs setInteger:kOverlayBoardTop forKey:@"kOverlayBoardSlotsTop"];
        [kPrefs setInteger:kOverlayBoardBottom forKey:@"kOverlayBoardSlotsBottom"];
        [kPrefs setBool:YES forKey:@"kOverlayBoardV5"];
        return mig;
    }
    if ([value isKindOfClass:NSDictionary.class]) return value;
    // Bản cũ lưu tỉ lệ 0…1 theo bề rộng bảng nên mỗi khung (bảng, dọc, toàn màn hình) cho ra một vị trí khác nhau: chuyển một lần sang số ô, giữ nguyên thứ tự
    id oldValue = [kPrefs objectForKey:kOverlayPosKey];
    if (![oldValue isKindOfClass:NSDictionary.class]) return @{};
    NSDictionary *oldDict = oldValue;
    NSMutableDictionary<NSString *, NSNumber *> *out = [NSMutableDictionary dictionary];
    for (NSNumber *sNum in @[@0, @1, @3, @4]) {
        NSString *prefix = [NSString stringWithFormat:@"%ld|", (long)sNum.integerValue];
        BOOL row = sNum.integerValue < 2;
        NSMutableArray<NSArray *> *items = [NSMutableArray array];
        for (NSString *key in oldDict.allKeys) {
            id f = oldDict[key];
            if ([key isKindOfClass:NSString.class] && [key hasPrefix:prefix] && [f isKindOfClass:NSNumber.class]) [items addObject:@[key, f]];
        }
        [items sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
            NSComparisonResult r = [a[1] compare:b[1]];
            if (r == NSOrderedSame) r = [a[0] compare:b[0]];
            return row ? (NSComparisonResult)(-r) : r;   // hàng ngang: nút phải nhất là ô 0
        }];
        for (NSUInteger i = 0; i < items.count; i++) out[items[i][0]] = @((NSInteger)i);
    }
    [kPrefs setObject:out forKey:kOverlaySlotKey];
    return out;
}

static NSNumber *AutoACOverlayFrac(NSInteger strip, NSString *ident) {
    id value = AutoACOverlayPositions()[AutoACOverlayKey(strip, ident)];
    return [value isKindOfClass:NSNumber.class] ? value : nil;
}

// Ô trống gần ô mong muốn nhất (ưu tiên bên phải khi cách đều)
static NSInteger AutoACOverlayNearestFreeSlot(NSIndexSet *used, NSInteger want, NSInteger slots) {
    want = MIN(MAX(want, 0), MAX(slots - 1, 0));
    for (NSInteger d = 0; d < slots; d++) {
        NSInteger right = want + d, left = want - d;
        if (right < slots && ![used containsIndex:(NSUInteger)right]) return right;
        if (left >= 0 && ![used containsIndex:(NSUInteger)left]) return left;
    }
    return want;
}

// desired[i] = ô mong muốn của nút i (-1 = chưa có vị trí: xếp sát phải theo thứ tự danh sách). Trả về mỗi nút một ô riêng.
static NSArray<NSNumber *> *AutoACOverlayResolveSlots(NSArray<NSNumber *> *desired, NSInteger slots) {
    NSInteger n = (NSInteger)desired.count;
    NSMutableArray<NSNumber *> *out = [NSMutableArray arrayWithCapacity:(NSUInteger)n];
    for (NSInteger i = 0; i < n; i++) [out addObject:@(-1)];
    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (NSInteger i = 0; i < n; i++) if (desired[(NSUInteger)i].integerValue >= 0) [order addObject:@(i)];
    [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        NSInteger x = desired[a.unsignedIntegerValue].integerValue, y = desired[b.unsignedIntegerValue].integerValue;
        if (x < y) return NSOrderedAscending;
        if (x > y) return NSOrderedDescending;
        return [a compare:b];
    }];
    for (NSNumber *iNum in order) {
        NSInteger got = AutoACOverlayNearestFreeSlot(used, desired[iNum.unsignedIntegerValue].integerValue, slots);
        out[iNum.unsignedIntegerValue] = @(got);
        [used addIndex:(NSUInteger)got];
    }
    NSInteger cursor = MAX(slots - 1, 0);
    for (NSInteger i = n - 1; i >= 0; i--) {
        if (out[(NSUInteger)i].integerValue >= 0) continue;
        while (cursor > 0 && [used containsIndex:(NSUInteger)cursor]) cursor--;
        out[(NSUInteger)i] = @(cursor);
        [used addIndex:(NSUInteger)cursor];
        cursor = MAX(cursor - 1, 0);
    }
    return out;
}

// Tâm các nút trên lưới đều theo BƯỚC GỐC (khoảng cách tâm–tâm giữa CC và ⚙️): nút nào cũng nằm đúng một ô, hai nút kề nhau luôn cách đúng một bước.
// anchorMax = YES: ô cuối nằm ở maxC (hàng ngang, sát bánh răng / cụm icon gốc); NO: ô đầu nằm ở minC (cột dọc, từ trên xuống).
static NSArray<NSNumber *> *AutoACOverlayGridCenters(NSArray<NSNumber *> *offs, CGFloat minC, CGFloat maxC, CGFloat step, CGFloat minStep, BOOL anchorMax) {
    NSInteger n = (NSInteger)offs.count;
    if (!isfinite(minC) || !isfinite(maxC) || !isfinite(step) || step < 1.0) step = MAX(minStep, 1.0), minC = isfinite(minC) ? minC : 0, maxC = isfinite(maxC) ? maxC : minC;   // số đo hỏng → không chia cho 0
    CGFloat span = MAX(maxC - minC, 0.0);
    if (n > 1 && (CGFloat)(n - 1) * step > span) step = MAX(span / (CGFloat)(n - 1), minStep);   // thiếu chỗ: chỉ thu khoảng cách vừa đủ
    NSInteger M = MAX((NSInteger)floor(span / step + 0.001) + 1, n);
    CGFloat nativeStep = step;   // bước gốc: hàng ngang giữ ĐÚNG bước này cho mọi ô dưới ⚙️/CC/cast/công tắc, phần dư dồn hết vào khoảng cách của ô ngoài cùng
    if (M > 1 && !anchorMax) step = span / (CGFloat)(M - 1);   // (cột dọc) giãn bước rất nhẹ để ô đầu / ô cuối rơi đúng hai mép vùng (trục cột trái, mép khung giờ), không còn hụt một icon như bản trước
    NSMutableArray<NSNumber *> *desired = [NSMutableArray arrayWithCapacity:(NSUInteger)n];
    for (NSNumber *o in offs) {   // o = số ô tính từ ô gốc (hàng ngang: từ phải; cột dọc: từ trên); âm = chưa có ô
        NSInteger k = o.integerValue;
        if (k < 0) { [desired addObject:@(-1)]; continue; }
        NSInteger want = anchorMax ? (M - 1 - k) : k;
        [desired addObject:@(MIN(MAX(want, 0), M - 1))];
    }
    NSArray<NSNumber *> *slots = AutoACOverlayResolveSlots(desired, M);
    NSMutableArray<NSNumber *> *c = [NSMutableArray arrayWithCapacity:(NSUInteger)n];
    for (NSNumber *k in slots) {
        if (anchorMax && M > 1 && k.integerValue == 0 && span - (CGFloat)(M - 1) * nativeStep > 0.5) { [c addObject:@(minC)]; continue; }   // ô ngoài cùng đúng trục ⌄ / mép khung giờ
        [c addObject:@(anchorMax ? maxC - (CGFloat)(M - 1 - k.integerValue) * (anchorMax ? nativeStep : step) : minC + (CGFloat)k.integerValue * step)];
    }
    return c;
}

// Các nút của một hàng / cột sắp theo ô (hàng: trái → phải, cột: trên → dưới) kèm số ô; nil nếu chưa có vị trí nào (dùng cách xếp cũ)
static NSArray<NSDictionary *> *AutoACToolsByFrac(NSArray<NSDictionary *> *tools, NSInteger strip, NSArray<NSNumber *> **fracsOut) {
    BOOL any = NO;
    NSMutableArray<NSArray *> *pairs = [NSMutableArray array];
    for (NSUInteger i = 0; i < tools.count; i++) {
        NSNumber *f = AutoACOverlayFrac(strip, tools[i][@"id"]);
        if (f) any = YES;
        [pairs addObject:@[tools[i], f ?: @(-1), @(i)]];
    }
    if (!any) return nil;
    BOOL row = strip < 2;   // hàng ngang xếp trái → phải = số ô giảm dần; cột dọc xếp trên → dưới = số ô tăng dần; nút chưa có ô xuống cuối
    [pairs sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        double x = [a[1] doubleValue], y = [b[1] doubleValue];
        if (!row) { if (x < 0) x = 1e9; if (y < 0) y = 1e9; }
        if (x == y) return [a[2] compare:b[2]];
        BOOL before = row ? (x > y) : (x < y);
        return before ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSMutableArray<NSDictionary *> *sorted = [NSMutableArray array];
    NSMutableArray<NSNumber *> *offs = [NSMutableArray array];
    for (NSArray *p in pairs) { [sorted addObject:p[0]]; [offs addObject:p[1]]; }
    if (fracsOut) *fracsOut = offs;
    return sorted;
}

// Bề rộng nút và khoảng cách giữa các nút trong một dải: luôn chừa chỗ cho ít nhất 6 nút mỗi hàng
static void AutoACOverlayMetrics(NSInteger strip, NSInteger slots, CGFloat boardWidth, CGFloat *chipWidth, CGFloat *gap) {
    CGFloat inner = boardWidth - 24, g = 4;
    if (strip < 2) {   // hàng nút trên trình phát: cỡ nút và bước đúng như thật, chỉ ép sát khi quá nhiều nút
        CGFloat w = AutoACOverlayNat();
        CGFloat realGap = AutoACOverlayGap();
        NSInteger count = MAX(slots, 1);
        if ((CGFloat)count * w + (CGFloat)(count - 1) * realGap > inner && count > 1) {
            realGap = MAX((inner - (CGFloat)count * w) / (CGFloat)(count - 1), 2.0);
            if ((CGFloat)count * w + (CGFloat)(count - 1) * realGap > inner) w = MAX(floor((inner - (CGFloat)(count - 1) * realGap) / (CGFloat)count), 10.0);
        }
        if (chipWidth) *chipWidth = w;
        if (gap) *gap = realGap;
        return;
    }
    (void)g;
    (void)slots;
    NSInteger n = kOverlayOffPerRow;   // đúng 6 nút mỗi hàng; nút dàn đều, sát mép trái và mép phải của dải; nhiều hơn thì xuống dòng
    CGFloat w = MIN(MAX(floor(inner / n), 30), 64);
    CGFloat spread = n > 1 ? (inner - n * w) / (n - 1) : 0;
    if (chipWidth) *chipWidth = w;
    if (gap) *gap = MAX(spread, 0);
}

@implementation AutoACOverlayChip

- (instancetype)initWithEntry:(NSDictionary *)entry strip:(NSInteger)strip {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 58, 16)])) {
        _ident = [entry[@"id"] copy];
        _disc = [[UIView alloc] initWithFrame:CGRectMake(7, 0, 44, 44)];
        _disc.layer.cornerRadius = 22;
        _disc.userInteractionEnabled = NO;
        [self addSubview:_disc];
        _symbolName = [entry[@"symbol"] copy];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium];
        UIImageView *icon = [[UIImageView alloc] initWithImage:AutoACSymbolImage(_symbolName, cfg)];
        icon.tintColor = UIColor.labelColor;
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.frame = _disc.bounds;
        [_disc addSubview:icon];
        _iconView = icon;
        _caption = [[UILabel alloc] initWithFrame:CGRectMake(0, 48, 58, 14)];
        _caption.text = entry[@"title"];
        _caption.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
        _caption.textColor = UIColor.labelColor;
        _caption.textAlignment = NSTextAlignmentCenter;
        _caption.adjustsFontSizeToFitWidth = YES;
        _caption.minimumScaleFactor = 0.7;
        [self addSubview:_caption];
        [self applyStrip:strip];
    }
    return self;
}

- (void)applyStrip:(NSInteger)strip {
    _strip = strip;
    _tint = AutoACOverlayStripColor(strip);
    _caption.hidden = !_tabMode && strip < 2;   // hai hàng trên trình phát chỉ hiện icon (đúng như thật); dải "đang tắt" hiện cả tên nút
    [self refreshLook];
    [self setNeedsLayout];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {   // nút nhỏ nên nới vùng chạm
    if (_tabMode || _strip == 2) return [super pointInside:point withEvent:event];
    return CGRectContainsPoint(CGRectInset(self.bounds, -4.0, -4.0), point);
}

- (void)useTabMode {
    _tabMode = YES;
    _shownDiameter = 0;
    _caption.hidden = NO;
    [self setNeedsLayout];
}

- (void)refreshLook {
    BOOL dim = _strip == 2;   // dải "đang tắt/đang ẩn": mờ hơn
    if (_picked) {
        _disc.backgroundColor = [_tint colorWithAlphaComponent:0.28];
        _disc.layer.borderWidth = 2.0;
        _disc.layer.borderColor = [_tint colorWithAlphaComponent:0.9].CGColor;
        _iconView.tintColor = _tint;
    } else {
        _disc.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:dim ? 0.09 : 0.14];
        _disc.layer.borderWidth = 0.75;
        _disc.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.25].CGColor;
        _iconView.tintColor = [UIColor.labelColor colorWithAlphaComponent:dim ? 0.5 : 0.75];
    }
    _iconView.alpha = 1.0;
    _caption.alpha = _picked ? 1.0 : (dim ? 0.65 : 0.80);
    // tabMode: icon weight đậm hơn khi đang chọn
    if (_tabMode && _shownDiameter > 0.5) {
        CGFloat pt = 19.0 * _shownDiameter / 44.0;
        UIImageSymbolWeight wt = _picked ? UIImageSymbolWeightSemibold : UIImageSymbolWeightRegular;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pt weight:wt];
        _iconView.image = AutoACSymbolImage(_symbolName, cfg);
    }
}

- (void)setPicked:(BOOL)picked {
    _picked = picked;
    [self refreshLook];
}

// Nút co theo bề rộng được cấp: đĩa tròn tối đa 44pt, chữ nhỏ dần để vẫn đủ 6 nút mỗi hàng
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat d = (_tabMode || _strip == 2) ? MIN(30.0, MAX(24.0, width - 4.0)) : MIN(AutoACOverlayNat(), MAX(10.0, width));   // strip 2 (off) đồng bộ cỡ icon với bảng tab; hàng trên/dưới giữ 22pt
    if (fabs(d - _shownDiameter) > 0.5) {
        _shownDiameter = d;
        _disc.bounds = CGRectMake(0, 0, d, d);
        _disc.layer.cornerRadius = d / 2;
        _iconView.frame = _disc.bounds;
        CGFloat pt = (_tabMode || _strip == 2) ? 19.0 * d / 44.0 : d * 0.46;
        UIImageSymbolWeight wt = (_tabMode || _strip == 2) ? (_picked ? UIImageSymbolWeightSemibold : UIImageSymbolWeightRegular) : UIImageSymbolWeightMedium;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pt weight:wt];
        _iconView.image = AutoACSymbolImage(_symbolName, cfg);
    }
    BOOL overlayOff = _strip == 2 && !_tabMode;   // dải ĐANG ẨN của Overlay: mọi nhãn cùng MỘT cỡ chữ, xuống dòng thay vì tự thu nhỏ (trước: tên dài bị thu nhỏ và cắt "…")
    _caption.font = [UIFont systemFontOfSize:(overlayOff ? 10.5 : (width >= 52 ? 11 : 10)) weight:UIFontWeightSemibold];
    _caption.adjustsFontSizeToFitWidth = !overlayOff;
    _caption.numberOfLines = overlayOff ? 2 : 1;
    _caption.lineBreakMode = overlayOff ? NSLineBreakByWordWrapping : NSLineBreakByTruncatingTail;
    BOOL tabLabelsOff = _tabMode && _strip == 0 && ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden");   // đồng bộ với công tắc "Hiện nhãn tab" và thanh dock thật
    BOOL captioned = _strip == 2 || (_tabMode && !tabLabelsOff);
    _caption.hidden = !captioned;
    if (captioned) {   // nút ở trên, tên bên dưới
        _disc.center = CGPointMake(CGRectGetMidX(self.bounds), d / 2);
        CGFloat capH = overlayOff ? MIN(27.0, ceil([_caption sizeThatFits:CGSizeMake(width + 4, 60)].height)) : 13.0;   // nhãn một dòng sát icon, hai dòng mới cao 27
        _caption.frame = CGRectMake(-2, d + (overlayOff ? 3 : 2), width + 4, MAX(capH, 12.0));
        _caption.baselineAdjustment = UIBaselineAdjustmentAlignBaselines;
    } else {
        _disc.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    }
}

@end
// Nhãn tiêu đề kiểu bảng điều khiển (cùng phong cách bảng Xoá thủ công): dấu ▍ màu nhấn + chữ đơn cách đều, dãn chữ
 NSAttributedString *AutoACBoardEyebrowText(NSString *text, UIColor *accent) {
    (void)accent;   // không còn dấu ▍ trước tiêu đề: chỉ biểu tượng + chữ
    NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
    [as appendAttributedString:[[NSAttributedString alloc] initWithString:text ?: @"" attributes:@{NSFontAttributeName: [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightSemibold], NSForegroundColorAttributeName: UIColor.secondaryLabelColor, NSKernAttributeName: @1.6}]];
    return as;
}

NSAttributedString *AutoACBoardEyebrowWithSymbol(NSString *symbol, NSString *text, UIColor *accent) {
    NSTextAttachment *att = [[NSTextAttachment alloc] init];
    UIImage *img = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]];
    att.image = [img imageWithTintColor:accent renderingMode:UIImageRenderingModeAlwaysOriginal];
    att.bounds = CGRectMake(0, -3, 16, 16);
    NSMutableAttributedString *as = [[NSMutableAttributedString alloc] initWithAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
    [as appendAttributedString:[[NSAttributedString alloc] initWithString:@" "]];
    [as appendAttributedString:AutoACBoardEyebrowText(text, accent)];
    return as;
}

@implementation AutoACOverlayBoard

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _chips = [NSMutableDictionary dictionary];
        [self reloadLists];
        NSMutableArray<UIView *> *strips = [NSMutableArray array];
        NSMutableArray<UILabel *> *hints = [NSMutableArray array];
        NSMutableArray<NSArray *> *parts = [NSMutableArray array];
        // Khung trình phát giả: hàng trên và hàng dưới nằm trong khung này, đúng chỗ chúng hiện trên trình phát thật
        _mock = [[UIView alloc] init];
        _mock.userInteractionEnabled = NO;
        _mock.layer.cornerRadius = 20;
        _mock.layer.cornerCurve = kCACornerCurveContinuous;
        _mock.layer.masksToBounds = YES;
        _mock.layer.borderWidth = 0.75;
        _mock.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.24].CGColor;
        _mockGradient = [CAGradientLayer layer];
        // khung hình video giả: trời xanh → tím → chân trời cam, có lớp tối nhẹ ở mép trên và mép dưới như trình phát thật
        _mockGradient.colors = @[(id)[UIColor colorWithRed:0.08 green:0.10 blue:0.20 alpha:1].CGColor, (id)[UIColor colorWithRed:0.24 green:0.44 blue:0.78 alpha:1].CGColor,
                                 (id)[UIColor colorWithRed:0.55 green:0.40 blue:0.72 alpha:1].CGColor, (id)[UIColor colorWithRed:0.96 green:0.60 blue:0.42 alpha:1].CGColor,
                                 (id)[UIColor colorWithRed:0.12 green:0.08 blue:0.18 alpha:1].CGColor];
        _mockGradient.locations = @[@0.0, @0.20, @0.52, @0.80, @1.0];
        [_mock.layer addSublayer:_mockGradient];
        [self addSubview:_mock];
        // Các nút gốc của YouTube vẽ mờ làm mốc, đúng chỗ như trên trình phát: hàng trên [⌄ … tự động phát, chiếu, CC, bánh răng], giữa [⏮️ ⏯️ ⏭️], hàng dưới [thời gian … toàn màn hình]
        NSMutableDictionary<NSString *, UIImageView *> *ghosts = [NSMutableDictionary dictionary];
        _mockToolsCapsule = [[UIView alloc] init];
        _mockToolsCapsule.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
        _mockToolsCapsule.layer.borderWidth = 0.75;
        _mockToolsCapsule.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
        [_mock addSubview:_mockToolsCapsule];
        _mockBottomCapsule = [[UIView alloc] init];
        _mockBottomCapsule.backgroundColor = [UIColor colorWithRed:0.45 green:0.30 blue:0.75 alpha:0.28];
        _mockBottomCapsule.layer.borderWidth = 0.75;
        _mockBottomCapsule.layer.borderColor = [UIColor colorWithRed:0.75 green:0.6 blue:1.0 alpha:0.35].CGColor;
        [_mock addSubview:_mockBottomCapsule];
        NSDictionary *ghostSymbols = @{@"prev": @"gobackward.10", @"playpause": @"play.fill", @"next": @"goforward.10"};
        for (NSString *ident in @[@"prev", @"playpause", @"next"]) {
            CGFloat pt = 9;
            UIImageView *g = [[UIImageView alloc] initWithImage:AutoACSymbolImage(ghostSymbols[ident], [UIImageSymbolConfiguration configurationWithPointSize:pt weight:UIImageSymbolWeightMedium])];
            g.tintColor = UIColor.whiteColor;
            g.contentMode = UIViewContentModeCenter;
            g.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
            g.layer.borderWidth = 0.75;
            g.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.34].CGColor;
            [_mock addSubview:g];
            ghosts[ident] = g;
        }
        _mockGhosts = ghosts;
        NSMutableArray<UIImageView *> *extras = [NSMutableArray array];
        // 0 ⌄, 1 tự động phát, 2 chiếu màn hình, 3 phụ đề CC, 4 bánh răng, 5 toàn màn hình
        for (NSString *name in @[@"chevron.down", @"figure.run", @"airplayvideo", @"captions.bubble.fill", @"gearshape.fill", @"arrow.up.left.and.arrow.down.right"]) {
            UIImageView *e = [[UIImageView alloc] initWithImage:AutoACNormalizedIconT([UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium]], 22.0)];   // cùng cỡ chuẩn 22pt với mọi icon overlay
            e.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
            e.contentMode = UIViewContentModeScaleAspectFit;
            e.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
            e.layer.borderWidth = 0.75;
            e.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.30].CGColor;
            [_mock addSubview:e];
            [extras addObject:e];
        }
        {   // công tắc tự động phát: viên dài, núm tròn bên trái chứa icon tạm dừng (như ảnh thật)
            UIImageView *tog = extras[1];
            tog.image = nil;
            tog.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
            tog.clipsToBounds = YES;
            UIView *knob = [[UIView alloc] init];
            knob.tag = 7701;
            knob.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.38];
            knob.userInteractionEnabled = NO;
            UIImageView *pi = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pause.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:8 weight:UIImageSymbolWeightBold]]];
            pi.tintColor = UIColor.whiteColor;
            pi.contentMode = UIViewContentModeCenter;
            pi.tag = 7702;
            [knob addSubview:pi];
            [tog addSubview:knob];
        }
        _mockExtras = extras;
        _mockCaption = [[UILabel alloc] init];   // ô thời gian "0:12 / 3:45" của trình phát
        _mockCaption.text = @"0:12 / 3:45";
        _mockCaption.font = [UIFont monospacedDigitSystemFontOfSize:8.5 weight:UIFontWeightMedium];
        _mockCaption.textColor = [UIColor colorWithWhite:1.0 alpha:0.96];
        _mockCaption.textAlignment = NSTextAlignmentCenter;
        _mockCaption.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
        _mockCaption.layer.borderWidth = 0.75;
        _mockCaption.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.30].CGColor;
        [_mock addSubview:_mockCaption];
        _mockTrack = [[UIView alloc] init];
        _mockTrack.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.25];
        _mockTrack.layer.cornerRadius = 1.5;
        [_mock addSubview:_mockTrack];
        _mockFill = [[UIView alloc] init];
        _mockFill.backgroundColor = UIColor.systemRedColor;
        _mockFill.layer.cornerRadius = 1.5;
        [_mockTrack addSubview:_mockFill];
        // 5 dải: 0 hàng trên (xanh), 1 hàng dưới (tím), 2 đang ẩn (xanh lá), 3 cột trái (cam), 4 cột phải (xanh lá)
        NSArray<NSString *> *symbols = @[@"rectangle.topthird.inset.filled", @"rectangle.bottomthird.inset.filled", @"eye.slash", @"rectangle.leadingthird.inset.filled", @"rectangle.trailingthird.inset.filled"];
        NSArray<NSString *> *names = @[AutoACT(@"HÀNG TRÊN"), AutoACT(@"HÀNG DƯỚI"), AutoACT(@"ĐANG ẨN"), AutoACT(@"CỘT TRÁI"), AutoACT(@"CỘT PHẢI")];
        NSArray<NSString *> *captions = @[AutoACT(@"Dưới nút bánh răng"), AutoACT(@"Cạnh nút toàn màn hình"), AutoACT(@"Không hiện"), AutoACT(@"Cạnh trái trình phát"), AutoACT(@"Cạnh phải trình phát")];
        NSArray<NSNumber *> *stripNums = @[@0, @1, @2, @3, @4];
        for (NSNumber *sNum in stripNums) {
            NSInteger s = sNum.integerValue;
            UIColor *tint = AutoACOverlayStripColor(s);
            UIView *strip = [[UIView alloc] init];
            strip.backgroundColor = [tint colorWithAlphaComponent:0.12];
            strip.layer.cornerRadius = (s >= 3) ? 10 : 20;
            strip.layer.cornerCurve = kCACornerCurveContinuous;
            strip.layer.borderWidth = 0.75;
            strip.layer.borderColor = [tint colorWithAlphaComponent:0.34].CGColor;
            [self addSubview:strip];
            [strips addObject:strip];
            UILabel *hint = [[UILabel alloc] init];
            hint.text = (s >= 3) ? AutoACT(@"↑") : AutoACT(@"Kéo nút vào đây");
            hint.font = [UIFont systemFontOfSize:(s < 2 ? 11.5 : (s >= 3 ? 14 : 13)) weight:UIFontWeightMedium];
            hint.textColor = s < 2 ? [UIColor colorWithWhite:1.0 alpha:0.78] : (s >= 3 ? tint : (s == 2 ? UIColor.systemRedColor : UIColor.secondaryLabelColor));
            hint.textAlignment = NSTextAlignmentCenter;
            [strip addSubview:hint];
            [hints addObject:hint];
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
            UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbols[(NSUInteger)s] withConfiguration:cfg]];
            icon.tintColor = tint;
            icon.contentMode = UIViewContentModeCenter;
            UILabel *title = [[UILabel alloc] init];
            title.text = names[(NSUInteger)s];
            title.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
            title.textColor = (s == 2) ? UIColor.systemRedColor : tint;   // đồng bộ màu tiêu đề; dải 2 (ĐANG ẨN) dùng đỏ
            icon.tintColor = (s == 2) ? UIColor.systemRedColor : tint;   // icon cũng đỏ theo
            strip.backgroundColor = [(s == 2 ? UIColor.systemRedColor : tint) colorWithAlphaComponent:0.12];
            strip.layer.borderColor = [(s == 2 ? UIColor.systemRedColor : tint) colorWithAlphaComponent:0.34].CGColor;
            if (s == 2) {   // ĐANG ẨN: thẻ mờ nhẹ như bảng Xoá thủ công, chỉ dấu ▍ và biểu tượng giữ màu đỏ
                strip.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.05];
                strip.layer.borderWidth = 0.5;
                strip.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.12].CGColor;
                strip.layer.cornerRadius = 18;
                hint.textColor = UIColor.tertiaryLabelColor;
                title.attributedText = AutoACBoardEyebrowText(names[(NSUInteger)s], UIColor.systemRedColor);
            }
            UILabel *caption = [[UILabel alloc] init];
            caption.text = captions[(NSUInteger)s];
            caption.font = [UIFont systemFontOfSize:11];
            caption.textColor = UIColor.tertiaryLabelColor;
            caption.textAlignment = NSTextAlignmentRight;
            caption.adjustsFontSizeToFitWidth = YES;
            caption.minimumScaleFactor = 0.8;
            [self addSubview:icon];
            [self addSubview:title];
            [self addSubview:caption];
            [parts addObject:@[icon, title, caption]];
            if (s < 2) {   // hai hàng nằm trên nền trình phát tối: chữ sáng, bỏ chú thích
                title.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
                hint.textColor = [UIColor colorWithWhite:1.0 alpha:0.5];
                caption.hidden = YES;
                [strip.layer setCornerRadius:16];
            } else if (s >= 3) {   // cột dọc: nằm bên cạnh mock player, chú thích ẩn
                title.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
                caption.hidden = YES;
            }
        }
        _strips = strips;
        _hints = hints;
        _headerParts = parts;

        _detailHeader = [[UILabel alloc] init];
        _detailHeader.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        _detailHeader.textColor = UIColor.labelColor;
        _detailHeader.tintColor = UIColor.labelColor;
        {   // biểu tượng ⓘ trước tiêu đề "CHI TIẾT"
            NSTextAttachment *iAtt = [[NSTextAttachment alloc] init];
            UIImageSymbolConfiguration *iCfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIFontWeightSemibold];
            iAtt.image = [UIImage systemImageNamed:@"info.circle" withConfiguration:iCfg];
            iAtt.bounds = CGRectMake(0, -3, 16, 16);
            (void)iAtt;
            _detailHeader.attributedText = AutoACBoardEyebrowWithSymbol(@"info.circle", [AutoACT(@"  CHI TIẾT") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet], [UIColor colorWithRed:0.20 green:0.78 blue:0.95 alpha:1]);
        }
        [self addSubview:_detailHeader];
        _detailHeaderCaption = [[UILabel alloc] init];
        _detailHeaderCaption.text = AutoACT(@"Nút đang chọn");
        _detailHeaderCaption.font = [UIFont systemFontOfSize:11];
        _detailHeaderCaption.textColor = UIColor.tertiaryLabelColor;
        _detailHeaderCaption.textAlignment = NSTextAlignmentRight;
        [self addSubview:_detailHeaderCaption];
        _detail = [[UIView alloc] init];
        _detail.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.05];
        _detail.layer.cornerRadius = 18;
        _detail.layer.cornerCurve = kCACornerCurveContinuous;
        _detail.layer.borderWidth = 0.5;
        _detail.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.12].CGColor;
        [self addSubview:_detail];
        _detailDisc = [[UIView alloc] initWithFrame:CGRectMake(14, 15, 36, 36)];
        _detailDisc.layer.cornerRadius = 12;   // ô vuông bo góc kiểu thẻ, thay cho hình tròn
        _detailDisc.layer.cornerCurve = kCACornerCurveContinuous;
        _detailDisc.backgroundColor = [UIColor.systemPurpleColor colorWithAlphaComponent:0.16];
        [_detail addSubview:_detailDisc];
        _detailIcon = [[UIImageView alloc] initWithFrame:_detailDisc.bounds];
        _detailIcon.tintColor = UIColor.systemPurpleColor;
        _detailIcon.contentMode = UIViewContentModeCenter;
        [_detailDisc addSubview:_detailIcon];
        _detailTitle = [[UILabel alloc] init];
        _detailTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _detailTitle.textColor = UIColor.labelColor;
        [_detail addSubview:_detailTitle];
        _detailStatus = [[UILabel alloc] init];
        _detailStatus.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
        _detailStatus.textColor = UIColor.systemGreenColor;
        [_detail addSubview:_detailStatus];
        _detailCaption = [[UILabel alloc] init];
        _detailCaption.text = @"";
        _detailCaption.hidden = YES;
        _detailCaption.font = [UIFont systemFontOfSize:11.5];
        _detailCaption.textColor = UIColor.secondaryLabelColor;
        [_detail addSubview:_detailCaption];

        // nút Tắt tròn ở góc trên phải thẻ Chi tiết
        __weak AutoACOverlayBoard *weakSelf = self;
        _detailOffBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        _detailOffBtn.layer.cornerRadius = 12;
        _detailOffBtn.layer.cornerCurve = kCACornerCurveContinuous;
        _detailOffBtn.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.08];
        UIImageSymbolConfiguration *offCfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
        [_detailOffBtn setImage:[UIImage systemImageNamed:@"power" withConfiguration:offCfg] forState:UIControlStateNormal];
        _detailOffBtn.tintColor = UIColor.secondaryLabelColor;
        [_detailOffBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { [weakSelf applyPosition:4]; }] forControlEvents:UIControlEventTouchUpInside];
        [_detail addSubview:_detailOffBtn];

        // bốn nút thuốc theo thứ tự hiển thị: Trái(pos=2) - Trên(pos=0) - Dưới(pos=1) - Phải(pos=3)
        NSArray<NSString *> *posTitles = @[AutoACT(@"Trái"), AutoACT(@"Trên"), AutoACT(@"Dưới"), AutoACT(@"Phải")];
        NSArray<UIColor *> *posTints = @[AutoACOverlayStripColor(3), AutoACOverlayStripColor(0), AutoACOverlayStripColor(1), AutoACOverlayStripColor(4)];
        NSArray<NSNumber *> *posIndices = @[@2, @0, @1, @3];   // vị trí logic tương ứng mỗi nút
        NSMutableArray<UIView *> *posButtons = [NSMutableArray array];
        for (NSUInteger i = 0; i < posTitles.count; i++) {
            NSUInteger posIdx = [posIndices[i] unsignedIntegerValue];
            UIView *pb = ACGChoicePill(posTitles[i], posTints[i], ^{ [weakSelf applyPosition:posIdx]; });
            [_detail addSubview:pb];
            [posButtons addObject:pb];
        }
        _posButtons = posButtons;

        _footer = [[UILabel alloc] init];
        _footer.numberOfLines = 0;
        _footer.font = [UIFont systemFontOfSize:12.5];
        _footer.textColor = UIColor.secondaryLabelColor;
        _footer.text = AutoACT(@"Nhấn giữ một nút rồi kéo đến bất kỳ vị trí nào trong hàng Trên / Dưới (được để trống giữa các nút) hoặc sang dải khác. Chạm để chọn, rồi đặt vị trí: Trên (hàng dưới bánh răng), Dưới (hàng cạnh toàn màn hình), Trái/Phải (cột dọc bên trình phát – tối đa 5 nút), Tắt (ẩn).");
        [self addSubview:_footer];

        [self selectDefault];
        [self rebuildAnimated:NO];
    }
    return self;
}

- (void)reloadLists {
    NSArray<NSString *> *top = nil, *bottom = nil, *off = nil, *left = nil, *right = nil;
    AutoACOverlayLayoutFull(&top, &bottom, &off, &left, &right);
    self.lists = [NSMutableArray arrayWithObjects:[top mutableCopy], [bottom mutableCopy], [off mutableCopy], [left mutableCopy], [right mutableCopy], nil];
    self.fracs = [AutoACOverlayPositions() mutableCopy];
}

- (void)selectDefault {
    if (self.selectedIdent && AutoACOverlayEntry(self.selectedIdent)) return;
    for (NSMutableArray<NSString *> *list in self.lists) if (list.count) { self.selectedIdent = list.firstObject; return; }
    self.selectedIdent = [AutoACOverlayCatalog().firstObject[@"id"] copy];
}

// Nút đang chọn nằm ở đâu: 0 Trên, 1 Dưới, 2 Trái, 3 Phải, 4 Tắt
- (NSUInteger)positionOf:(NSString *)ident {
    BOOL inTop = [self.lists[0] containsObject:ident];
    BOOL inBottom = [self.lists[1] containsObject:ident];
    BOOL inLeft = self.lists.count > 3 && [self.lists[3] containsObject:ident];
    BOOL inRight = self.lists.count > 4 && [self.lists[4] containsObject:ident];
    if (inLeft) return 2;
    if (inRight) return 3;
    if (inTop) return 0;
    if (inBottom) return 1;
    return 4;   // Tắt
}

- (void)normalize {
    for (NSDictionary *c in AutoACOverlayCatalog()) {
        NSString *ident = c[@"id"];
        BOOL inLeft = self.lists.count > 3 && [self.lists[3] containsObject:ident];
        BOOL inRight = self.lists.count > 4 && [self.lists[4] containsObject:ident];
        // Nút ở cột dọc: xóa khỏi hàng ngang (độc quyền)
        if (inLeft || inRight) {
            [self.lists[0] removeObject:ident];
            [self.lists[1] removeObject:ident];
            [self.lists[2] removeObject:ident];
            continue;
        }
        BOOL placed = [self.lists[0] containsObject:ident] || [self.lists[1] containsObject:ident];
        if (placed) [self.lists[2] removeObject:ident];
        else if (![self.lists[2] containsObject:ident]) [self.lists[2] addObject:ident];
    }
}

- (void)persist {
    [self normalize];
    CGFloat boardW = CGRectGetWidth(self.bounds);
    if (boardW > 0) {   // chốt vị trí tự do của mọi nút trong hàng trên / dưới (nút chưa có vị trí lấy đúng chỗ đang hiện)
        NSMutableDictionary<NSString *, NSNumber *> *pos = [NSMutableDictionary dictionary];
        for (NSNumber *sNum in @[@0, @1, @3, @4]) {
            NSInteger s = sNum.integerValue;
            if (s >= (NSInteger)self.lists.count) continue;
            NSMutableArray<NSString *> *idents = self.lists[(NSUInteger)s];
            NSInteger M = [self freeSlotCountForStrip:s width:boardW];
            NSArray<NSNumber *> *slots = [self resolvedSlotsForIdents:idents strip:s slots:M];
            NSMutableArray<NSArray *> *pairs = [NSMutableArray array];
            for (NSUInteger i = 0; i < idents.count; i++) [pairs addObject:@[idents[i], slots[i]]];
            [pairs sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[1] compare:b[1]]; }];
            NSMutableArray<NSString *> *sorted = [NSMutableArray array];
            for (NSArray *p in pairs) {
                [sorted addObject:p[0]];
                NSInteger sl = [p[1] integerValue];
                pos[AutoACOverlayKey(s, p[0])] = @(s < 2 ? MAX(M - 1 - sl, 0) : sl);   // hàng ngang: số ô tính từ phải (sát bánh răng / cụm gốc = 0), cột dọc: từ trên
            }
            [idents setArray:sorted];
        }
        self.fracs = pos;
        [kPrefs setObject:[pos copy] forKey:kOverlaySlotKey];
    }
    NSArray<NSString *> *left = self.lists.count > 3 ? [self.lists[3] copy] : @[];
    NSArray<NSString *> *right = self.lists.count > 4 ? [self.lists[4] copy] : @[];
    AutoACOverlaySaveFull([self.lists[0] copy], [self.lists[1] copy], [self.lists[2] copy], left, right);
}

- (void)resetToDefault {
    for (NSDictionary *c in AutoACOverlayCatalog()) [kPrefs removeObjectForKey:c[@"key"]];   // về giá trị mặc định đã đăng ký: tất cả bật
    [kPrefs removeObjectForKey:kOverlayTopKey];
    [kPrefs removeObjectForKey:kOverlayBottomKey];
    [kPrefs removeObjectForKey:kOverlayLeftKey];
    [kPrefs removeObjectForKey:kOverlayRightKey];
    [kPrefs removeObjectForKey:kOverlayPosKey];
    [kPrefs removeObjectForKey:kOverlaySlotKey];
    [self reloadLists];
    [self selectDefault];
    [self rebuildAnimated:YES];
    AutoACRelayoutPlayerTools();
}

#pragma mark Bố cục

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), y = 4;
    // Khung trình phát giống ảnh thật: hàng gốc trên cùng [⌄ … tự động phát, chiếu, CC, ⚙️], dải hàng trên, hàng giữa [⏮️ ⏯️ ⏭️],
    // hàng dưới [thời gian … dải hàng dưới, toàn màn hình] cùng một hàng, thanh tua
    gOverlayK = MIN(MAX(width / 820.0, 0.34), 0.46);
    const CGFloat k = gOverlayK;
    const CGFloat nat = AutoACOverlayNat(), gap = AutoACOverlayGap(), rm = AutoACOverlayRM(), stripH = AutoACOverlayStripH();
    // tiêu đề khung: "Giao diện phát" (dùng bộ phận tiêu đề của hàng trên)
    {
        NSArray *parts = self.headerParts[0];
        UIImageView *hi = parts[0]; UILabel *ht = parts[1];
        hi.image = [UIImage systemImageNamed:@"play.rectangle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]];
        hi.tintColor = UIColor.systemPurpleColor;
        ht.attributedText = AutoACBoardEyebrowText(AutoACT(@"GIAO DIỆN PHÁT DEMO"), UIColor.systemPurpleColor);
        hi.frame = CGRectMake(0, y + 4, 20, 20);
        ht.frame = CGRectMake(26, y, MAX(width - 26, 120), 28);
        hi.hidden = NO; ht.hidden = NO;
        UILabel *demoCap = parts[2];
        demoCap.text = AutoACT(@"Kéo để sắp xếp");
        demoCap.frame = CGRectMake(width - 170, y, 170, 28);
        demoCap.hidden = NO;
        y += 30;
    }
    CGFloat mockHeight = MAX(ceil(width * 0.58), 248.0);   // khung trình phát thu nhỏ: nút 20, bước 30 (thật 30 / 48), cột dọc đủ 4 nút   // cao hơn tỉ lệ thật để mỗi cột dọc chứa đủ 4 nút           // gần tỉ lệ 2:1 như ảnh mẫu, đủ lớn để các nút không chồng nhau
    self.mock.frame = CGRectMake(0, y, width, mockHeight);
    self.mockGradient.frame = self.mock.bounds;
    self.mock.layer.cornerRadius = 26;
    CGFloat H = mockHeight;
    // bố cục theo đúng thứ tự của trình phát thật: hàng gốc (quay lại … cài đặt) → hàng Overlay trên → hai cột dọc → thanh tiến độ → hàng điều khiển dưới
    CGFloat topC = 12.0 + nat / 2, toolsC = 12.0 + nat + 6.0 + kOverlayDemoExtraGap + stripH / 2, botC = H - 21.0 - stripH / 2;   // hàng Overlay trên nằm riêng dưới hàng gốc; hàng dưới nằm TRÊN thanh tiến độ (đúng vị trí gốc của YouTube)
    CGFloat midC = (toolsC + stripH / 2 + kOverlayGapDemo + (H - 21.0 - stripH - kOverlayGapDemo)) / 2.0;   // giữa vùng hai cột
    for (UIView *part in self.headerParts[1]) part.hidden = YES;   // hàng dưới không có tiêu đề riêng
    self.mockToolsCapsule.hidden = YES;
    self.mockBottomCapsule.hidden = YES;
    CGFloat right = width - rm;
    UIImageView *chev = self.mockExtras[0], *auto_ = self.mockExtras[1], *cast = self.mockExtras[2], *cc = self.mockExtras[3], *gear = self.mockExtras[4], *full = self.mockExtras[5];
    CGFloat glyph = 19.0;
    (void)glyph;
    CGFloat dStep = AutoACOverlayDemoStep(width), dSz = [self rowChipSizeForStrip:0 width:width];   // icon gốc cùng cỡ và cùng bước với các nút Overlay → hai hàng, ⚙️ ↔ toàn màn hình thẳng cột
    CGFloat gearC = right - AutoACOverlayPad() - nat / 2.0;
    chev.frame = CGRectMake(rm + AutoACOverlayPad() + (nat - dSz) / 2.0, topC - dSz / 2, dSz, dSz);
    gear.frame = CGRectMake(gearC - dSz / 2, topC - dSz / 2, dSz, dSz);
    cc.frame = CGRectMake(gearC - dStep - dSz / 2, topC - dSz / 2, dSz, dSz);
    cast.frame = CGRectMake(gearC - 2 * dStep - dSz / 2, topC - dSz / 2, dSz, dSz);
    CGFloat togW = round(dSz * 1.3), togH = round(dSz * 0.8);   // công tắc thật ≈ 1,3 × 0,8 cỡ nút
    auto_.frame = CGRectMake(CGRectGetMinX(cast.frame) - (dStep - dSz) - togW, topC - togH / 2, togW, togH);
    {   // núm tròn bên trái công tắc, cách mép 2pt như núm thật
        UIView *knob = [auto_ viewWithTag:7701];
        CGFloat kd = togH - 4.0;
        knob.frame = CGRectMake(2.0, 2.0, kd, kd);
        knob.layer.cornerRadius = kd / 2;
        [knob viewWithTag:7702].frame = knob.bounds;
    }
    full.frame = CGRectMake(gearC - dSz / 2, botC - dSz / 2, dSz, dSz);
    for (UIImageView *g in @[chev, full, auto_, cast, cc, gear]) g.layer.cornerRadius = CGRectGetHeight(g.frame) / 2;
    CGFloat cx = width / 2, big = 34.0, spread = MAX(width * 0.17, 54.0);   // ⏪ ▶ ⏩ giữa khung
    CGFloat midGlyph = 17.0;
    for (NSString *ident in @[@"prev", @"playpause", @"next"]) {
        UIImageView *g = self.mockGhosts[ident];
        CGFloat dx = [ident isEqualToString:@"prev"] ? -spread : ([ident isEqualToString:@"next"] ? spread : 0);
        CGFloat d = [ident isEqualToString:@"playpause"] ? big + 4 : big;
        g.frame = CGRectMake(cx + dx - d / 2, midC - d / 2, d, d);
        g.layer.cornerRadius = d / 2;
        g.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:midGlyph weight:UIImageSymbolWeightMedium];
    }
    // ô thời gian nằm bên trái hàng dưới (trong viên kính tím); toàn màn hình ở mép phải cùng hàng
    CGFloat timeH = stripH;   // khung giờ cao bằng các khung khác (D + 4)
    self.mockCaption.frame = CGRectMake(rm, botC - timeH / 2, AutoACOverlayDemoClockW(width), timeH);
    self.mockCaption.font = [UIFont monospacedDigitSystemFontOfSize:9 weight:UIFontWeightSemibold];
    self.mockCaption.adjustsFontSizeToFitWidth = YES;
    self.mockCaption.minimumScaleFactor = 0.6;
    self.mockCaption.layer.cornerRadius = timeH / 2;
    self.mockCaption.layer.masksToBounds = YES;
    CGFloat trackH = 3.0;
    self.mockTrack.frame = CGRectMake(rm, H - 10.0 - trackH, width - 2 * rm, trackH);   // thanh tiến độ nằm DƯỚI CÙNG, hàng thời gian / điều khiển nằm phía trên nó như YouTube gốc
    self.mockFill.frame = CGRectMake(0, 0, CGRectGetWidth(self.mockTrack.bounds) * 0.35, trackH);
    self.mockCaption.hidden = NO;
    // khung kính bọc cụm icon gốc [tự động phát, chiếu, CC, ⚙️] như trên trình phát thật
    CGRect nativeUnion = CGRectUnion(CGRectUnion(auto_.frame, cast.frame), CGRectUnion(cc.frame, gear.frame));
    self.mockToolsCapsule.frame = CGRectInset(nativeUnion, -AutoACOverlayPad(), -AutoACOverlayPad());
    self.mockToolsCapsule.layer.cornerRadius = CGRectGetHeight(self.mockToolsCapsule.frame) / 2;
    self.mockToolsCapsule.hidden = NO;
    [self layoutStripFrames];
    y += mockHeight + 12;
    // ẩn header dải dọc (không có nhãn riêng bên ngoài mock)
    for (NSUInteger i = 3; i < self.headerParts.count; i++) {
        for (UIView *v in self.headerParts[i]) v.hidden = YES;
    }
    // dải "đang tắt" ở dưới khung trình phát
    {
        NSArray *parts = self.headerParts[2];
        ((UIView *)parts[0]).frame = CGRectMake(0, y + 4, 20, 20);
        ((UIView *)parts[1]).frame = CGRectMake(26, y, 110, 28);
        ((UIView *)parts[2]).frame = CGRectMake(width - 170, y, 170, 28);
        UIView *strip = self.strips[2];
        NSInteger offCount = (NSInteger)self.lists[2].count + ((self.dragChip && self.holeStrip == 2 && self.dragChip.strip != 2) ? 1 : 0);
        CGFloat offH = AutoACOverlayOffStripHeightFor(offCount);
        strip.frame = CGRectMake(0, y + 30, width, offH);
        self.hints[2].frame = strip.bounds;
        y += 30 + offH + 12;
    }
    self.detailHeader.frame = CGRectMake(0, y, 200, 22);
    self.detailHeaderCaption.frame = CGRectMake(width - 170, y, 170, 22);
    y += 26;
    self.detail.frame = CGRectMake(0, y, width, 106);
    self.detailDisc.frame = CGRectMake(14, 12, 36, 36);
    self.detailOffBtn.frame = CGRectMake(width - 14 - 36, 12, 36, 36);
    self.detailTitle.frame = CGRectMake(62, 13, MAX(width - 62 - 14 - 36 - 10, 40), 20);   // 1 dòng tên icon
    self.detailStatus.frame = CGRectMake(62, 34, MAX(width - 62 - 14 - 36 - 10, 40), 16);  // trạng thái hiện/ẩn
    ACGLayoutPillRow(self.posButtons, width, 62);
    y += 106;
    CGFloat boardBottom = y + 2;   // chú thích chung nằm cuối trang, không còn chiếm chỗ trong bảng
    self.footer.hidden = YES;
    self.footer.frame = CGRectZero;
    [self layoutChipsAnimated:NO];
    {   // dải ĐANG ẨN thêm hàng thì bảng cao thêm đúng bấy nhiêu
        NSInteger offCount = (NSInteger)self.lists[2].count + ((self.dragChip && self.holeStrip == 2 && self.dragChip.strip != 2) ? 1 : 0);
        (void)offCount;
        CGFloat target = boardBottom;
        if (self.heightConstraint && fabs(self.heightConstraint.constant - target) > 0.5) {
            self.heightConstraint.constant = target;
            self.holderWish.constant = target + 8 + 64 + self.holderExtra;
            dispatch_async(dispatch_get_main_queue(), ^{ [self.superview setNeedsLayout]; });
        }
    }
}

// Hai hàng trên trình phát tựa vào mép phải (đúng như trên trình phát thật: nút cuối nằm cạnh bánh răng / toàn màn hình); dải "đang tắt" tựa trái
- (CGFloat)chipX:(NSInteger)strip slot:(NSInteger)slot slots:(NSInteger)slots width:(CGFloat)cw gap:(CGFloat)gap board:(CGFloat)boardWidth {
    if (strip < 2) return AutoACOverlayEdge(strip, boardWidth) - 12 - (CGFloat)(slots - slot) * cw - (CGFloat)(slots - slot - 1) * gap;
    return 12 + (CGFloat)slot * (cw + gap);
}

- (void)refreshMock {
    for (NSString *ident in @[@"prev", @"playpause", @"next"]) {
        BOOL moved = [self.lists[0] containsObject:ident] || [self.lists[1] containsObject:ident]
            || (self.lists.count > 3 && [self.lists[3] containsObject:ident])
            || (self.lists.count > 4 && [self.lists[4] containsObject:ident]);
        self.mockGhosts[ident].alpha = moved ? 0.0 : 0.7;   // đã đặt vào khung overlay thì ẩn hẳn; chưa đặt nút nào thì cả ⏮️ ▶️ ⏭️ hiện ở giữa
    }
}

#pragma mark Vị trí tự do (hàng trên / dưới)

// Số ô trong một hàng: ô cuối nằm sát mép phải (cùng chỗ nút cuối cũ), mỗi ô rộng bằng một nút + khoảng cách
- (NSInteger)freeSlotCountForStrip:(NSInteger)s width:(CGFloat)width {
    if (s >= 3) return 5;   // cột dọc: đúng 5 ô, tối đa 5 nút
    return s == 0 ? kOverlayBoardTop : kOverlayBoardBottom;   // số ô cố định = sức chứa thật ở toàn màn hình (đo từ ảnh); demo chia lại khoảng cách cho vừa bảng
}

// Cỡ nút trong hàng trên / dưới của demo: nút thu nhỏ khi 15 / 12 ô không đủ chỗ ở cỡ chuẩn (luôn chừa khe ≥ 2pt giữa hai nút kề nhau)
- (CGFloat)rowChipSizeForStrip:(NSInteger)s width:(CGFloat)width {
    CGFloat nat = AutoACOverlayNat(), best = nat;
    if (s > 1) return nat;
    for (NSInteger r = 0; r < 2; r++) {   // CÙNG MỘT cỡ cho cả hàng trên và hàng dưới (lấy theo hàng chật hơn) để các icon đồng bộ
        NSInteger M = [self freeSlotCountForStrip:r width:width];
        if (M < 2) continue;
        CGFloat step = ([self freeSlotX:M - 1 strip:r slots:M width:width] - [self freeSlotX:0 strip:r slots:M width:width]) / (CGFloat)(M - 1);
        best = MIN(best, floor(step - 2.0));
    }
    return MAX(best, 10.0);
}

- (CGFloat)freeSlotX:(NSInteger)k strip:(NSInteger)s slots:(NSInteger)M width:(CGFloat)width {
    CGFloat right = AutoACOverlayEdge(s, width) - 12 - AutoACOverlayNat();
    if (s == 0 && M > 1) {   // hàng trên: ô cuối thẳng cột ⚙️, cùng bước với hàng dưới
        return right - (CGFloat)(M - 1 - k) * AutoACOverlayDemoStep(width);
    }
    if (s == 1 && M > 1) {   // hàng dưới: dàn đều từ sát khung giờ đến ô cuối nằm trong kính (thẳng cột với CC), đúng như hàng trên — ô cuối không còn tràn sang nút toàn màn hình
        CGFloat rightTop = AutoACOverlayEdge(0, width) - 12 - AutoACOverlayNat();   // cột ⚙️ (hàng trên); `right` của hàng dưới lệch 30pt nên không dùng
        return rightTop - (CGFloat)(M - k) * AutoACOverlayDemoStep(width);   // cùng bước với hàng trên; ô cuối thẳng cột CC (một bước trước ⚙️), nút toàn màn hình thẳng cột ⚙️
    }
    return right - (CGFloat)(M - 1 - k) * (AutoACOverlayNat() + AutoACOverlayGap());
}

// Cột dọc: 4 ô dàn đều từ mép trên đến mép dưới khung cột
- (CGFloat)freeSlotY:(NSInteger)k strip:(NSInteger)s {
    CGRect f = self.strips[(NSUInteger)s].frame;
    CGFloat pad = AutoACOverlayPad();   // icon đầu / cuối cách mép kính cột đúng đệm (như cột thật)
    return CGRectGetMinY(f) + pad + (CGRectGetHeight(f) - 2.0 * pad - AutoACOverlayNat()) * (CGFloat)k / 4.0;
}

- (CGFloat)freeColumnX:(NSInteger)s {
    CGRect f = self.strips[(NSUInteger)s].frame;
    return CGRectGetMinX(f) + (CGRectGetWidth(f) - AutoACOverlayNat()) / 2;
}

- (NSArray<NSNumber *> *)resolvedSlotsForIdents:(NSArray<NSString *> *)idents strip:(NSInteger)s slots:(NSInteger)M {
    NSMutableArray<NSNumber *> *desired = [NSMutableArray arrayWithCapacity:idents.count];
    for (NSString *ident in idents) {
        NSNumber *f = self.fracs[AutoACOverlayKey(s, ident)];
        [desired addObject:f ? @(MIN(MAX(s < 2 ? (M - 1 - f.integerValue) : f.integerValue, 0), M - 1)) : @(-1)];
    }
    return AutoACOverlayResolveSlots(desired, M);
}

// Ô đích khi kéo: ô gần tâm nút đang kéo nhất; ô đã có nút khác thì dời sang ô trống gần nhất
- (NSInteger)freeSlotAtPoint:(CGPoint)p strip:(NSInteger)strip {
    CGFloat width = CGRectGetWidth(self.bounds);
    NSInteger M = [self freeSlotCountForStrip:strip width:width];
    NSString *dragKey = AutoACOverlayKey(self.dragChip.strip, self.dragChip.ident);
    NSMutableArray<NSString *> *others = [NSMutableArray array];
    for (NSString *ident in self.lists[(NSUInteger)strip]) if (![AutoACOverlayKey(strip, ident) isEqualToString:dragKey]) [others addObject:ident];
    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    for (NSNumber *n in [self resolvedSlotsForIdents:others strip:strip slots:M]) [used addIndex:(NSUInteger)MAX(n.integerValue, 0)];
    NSInteger want;
    if (strip >= 3) {   // cột dọc: ô theo trục Y
        CGFloat cy = self.dragChip ? self.dragChip.center.y : p.y;
        CGFloat spread = MAX((CGRectGetHeight(self.strips[(NSUInteger)strip].frame) - 2.0 * AutoACOverlayPad() - AutoACOverlayNat()) / 4.0, 1.0);
        want = (NSInteger)llround((cy - AutoACOverlayNat() / 2 - [self freeSlotY:0 strip:strip]) / spread);
    } else {
        CGFloat cx = self.dragChip ? self.dragChip.center.x : p.x;
        CGFloat step = AutoACOverlayNat() + AutoACOverlayGap();
        if ((strip == 0 || strip == 1) && M > 1) step = ([self freeSlotX:M - 1 strip:strip slots:M width:width] - [self freeSlotX:0 strip:strip slots:M width:width]) / (CGFloat)(M - 1);
        want = (NSInteger)llround((cx - AutoACOverlayNat() / 2 - [self freeSlotX:0 strip:strip slots:M width:width]) / step);
    }
    (void)used;
    return MIN(MAX(want, 0), M - 1);   // ô đang trỏ tới: nếu đã có nút thì các nút kề tự dịch nhường chỗ (xem displacedSlots)
}

// Kiểu màn hình chính iPhone: thả vào ô đã có nút thì dãy nút liền kề trượt sang phía ô trống gần nhất để nhường chỗ
- (NSArray<NSNumber *> *)displacedSlots:(NSArray<NSNumber *> *)slots hole:(NSInteger)hole count:(NSInteger)M {
    NSMutableSet<NSNumber *> *occupied = [NSMutableSet set];
    for (NSNumber *n in slots) [occupied addObject:n];
    if (![occupied containsObject:@(hole)]) return slots;
    NSInteger free_ = -1, dir = 0;
    for (NSInteger dist = 1; dist < M && free_ < 0; dist++) {
        if (hole + dist < M && ![occupied containsObject:@(hole + dist)]) { free_ = hole + dist; dir = 1; }
        else if (hole - dist >= 0 && ![occupied containsObject:@(hole - dist)]) { free_ = hole - dist; dir = -1; }
    }
    if (free_ < 0) return slots;
    NSMutableArray<NSNumber *> *out = [NSMutableArray arrayWithCapacity:slots.count];
    for (NSNumber *n in slots) {
        NSInteger v = n.integerValue;
        if (dir == 1 && v >= hole && v < free_) v += 1;
        else if (dir == -1 && v <= hole && v > free_) v -= 1;
        [out addObject:@(v)];
    }
    return out;
}

- (void)updateSlotMarkerWidth:(CGFloat)width animated:(BOOL)animated {
    if (self.strips.count == 0) return;
    if (!self.slotMarker) {
        UIView *m = [[UIView alloc] init];
        m.userInteractionEnabled = NO;
        m.hidden = YES;
        m.layer.cornerRadius = AutoACOverlayNat() / 2;
        m.layer.borderWidth = 1;
        m.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
        m.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
        [self insertSubview:m aboveSubview:self.strips.lastObject];
        self.slotMarker = m;
    }
    BOOL show = self.dragChip != nil && self.holeStrip >= 0 && self.holeStrip != 2 && (NSInteger)self.strips.count > self.holeStrip;
    if (!show || width <= 0) { self.slotMarker.hidden = YES; return; }
    NSInteger s = self.holeStrip, M = [self freeSlotCountForStrip:s width:width];
    NSInteger k = MIN(MAX(self.holeIndex, 0), M - 1);
    CGFloat nat = AutoACOverlayNat();
    CGFloat msz = s < 2 ? [self rowChipSizeForStrip:s width:width] : nat;
    CGRect f = s < 2 ? CGRectMake([self freeSlotX:k strip:s slots:M width:width] + (nat - msz) / 2.0,
                                  CGRectGetMinY(self.strips[(NSUInteger)s].frame) + (AutoACOverlayStripH() - msz) / 2, msz, msz)
                     : CGRectMake([self freeColumnX:s], [self freeSlotY:k strip:s], nat, nat);
    BOOL wasHidden = self.slotMarker.hidden;
    self.slotMarker.hidden = NO;
    if (animated && !wasHidden) [UIView animateWithDuration:0.12 animations:^{ self.slotMarker.frame = f; }];
    else self.slotMarker.frame = f;
}

- (void)placeChip:(AutoACOverlayChip *)chip frame:(CGRect)frame animated:(BOOL)animated {
    if (chip.tag == 0) { chip.frame = frame; chip.tag = 1; return; }   // nút mới: vào đúng chỗ, không bay từ góc
    if (CGRectEqualToRect(chip.frame, frame)) return;
    if (!animated) { chip.frame = frame; return; }
    [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ chip.frame = frame; } completion:nil];
}

// Các khung dải nằm trong và cạnh khung trình phát giả
- (void)layoutStripFrames {
    if (self.mock == nil || CGRectGetHeight(self.mock.frame) < 1) return;
    CGFloat width = CGRectGetWidth(self.bounds), my = CGRectGetMinY(self.mock.frame), H = CGRectGetHeight(self.mock.frame);
    CGFloat nat = AutoACOverlayNat(), rm = AutoACOverlayRM(), stripH = AutoACOverlayStripH();
    CGFloat toolsC = 12.0 + nat + 6.0 + kOverlayDemoExtraGap + stripH / 2, botC = H - 21.0 - stripH / 2;   // khớp với layoutSubviews
    // hai khung ngang cùng lề trái / phải của mock
    self.strips[0].frame = CGRectMake(rm, my + toolsC - stripH / 2, width - 2 * rm, stripH);   // hàng trên: dải riêng dưới hàng gốc
    CGFloat botLeft = rm + AutoACOverlayDemoClockW(width) + kOverlayGapDemo;
    CGFloat dStep = AutoACOverlayDemoStep(width), dSz = [self rowChipSizeForStrip:0 width:width];
    CGFloat botRight = (width - rm - AutoACOverlayPad() - nat / 2.0) - dStep + dSz / 2.0 + AutoACOverlayPad();   // mép phải = mép phải icon CC + đệm: thẳng cột với CC, chừa nút toàn màn hình
    self.strips[1].frame = CGRectMake(botLeft, my + botC - stripH / 2, MAX(botRight - botLeft, stripH), stripH);   // kính hàng dưới nằm sau khung giờ, chừa khe kính
    for (NSUInteger i = 0; i < 2; i++) { self.strips[i].layer.cornerRadius = stripH / 2; self.hints[i].frame = self.strips[i].bounds; }
    self.strips[0].backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];   // kính mờ trên nền khung hình
    self.strips[0].layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.34].CGColor;
    self.strips[1].backgroundColor = [UIColor colorWithRed:0.45 green:0.30 blue:0.75 alpha:0.38];
    // hai cột dọc: trái và phải, căn từ mép trên dải công cụ → mép dưới dải bottom (đồng bộ với 2 thanh ngang)
    if (self.strips.count > 4) {
        CGFloat colW = stripH;   // đồng bộ độ dày với thanh ngang (28pt), tạo góc vuông khi nối nhau
        CGFloat colTop = my + toolsC + stripH / 2 + kOverlayGapDemo;   // mép dưới dải công cụ + khe kính
        CGFloat colBot = my + H - 21.0 - stripH - kOverlayGapDemo;     // dừng trên hàng dưới đúng một khe kính
        CGFloat colH = MAX(colBot - colTop, 0);
        // Thẳng hàng với 2 thanh ngang: cột trái bắt đầu từ rm, cột phải kết thúc tại width - rm
        self.strips[3].frame = CGRectMake(rm, colTop, colW, colH);
        self.strips[4].frame = CGRectMake(width - rm - colW, colTop, colW, colH);
        for (NSUInteger i = 3; i <= 4; i++) {
            self.strips[i].layer.cornerRadius = colW / 2;
            self.hints[i].frame = self.strips[i].bounds;
        }
    }
}

- (void)layoutChipsAnimated:(BOOL)animated {
    [self layoutStripFrames];
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) return;
    NSString *dragKey = self.dragChip ? AutoACOverlayKey(self.dragChip.strip, self.dragChip.ident) : nil;
    NSInteger stripCount = (NSInteger)MIN(self.strips.count, self.lists.count);
    for (NSInteger s = 0; s < stripCount; s++) {
        UIView *strip = self.strips[(NSUInteger)s];
        NSMutableArray<AutoACOverlayChip *> *items = [NSMutableArray array];
        for (NSString *ident in self.lists[(NSUInteger)s]) {
            NSString *key = AutoACOverlayKey(s, ident);
            if ([key isEqualToString:dragKey]) continue;
            AutoACOverlayChip *chip = self.chips[key];
            if (chip) [items addObject:chip];
        }
        BOOL hasHole = self.dragChip != nil && self.holeStrip == s;
        NSInteger slots = (NSInteger)items.count + (hasHole ? 1 : 0);
        self.hints[(NSUInteger)s].hidden = slots > 0;
        if (s != 2) {   // hàng trên / dưới / hai cột dọc: mỗi nút một ô, đặt tự do ở bất kỳ vị trí nào
            CGFloat nat = AutoACOverlayNat();
            NSInteger M = [self freeSlotCountForStrip:s width:width];
            NSMutableArray<NSString *> *idents = [NSMutableArray array];
            for (AutoACOverlayChip *c in items) [idents addObject:c.ident];
            NSArray<NSNumber *> *res = [self resolvedSlotsForIdents:idents strip:s slots:M];
            if (hasHole) res = [self displacedSlots:res hole:self.holeIndex count:M];   // các nút nhường chỗ cho ô đang thả
            if (s < 2) {   // chặn mọi ô ngoài lưới (âm / vượt) hoặc trùng ô: không để nút trồi ra ngoài khung kính
                NSMutableIndexSet *taken = [NSMutableIndexSet indexSet];
                NSMutableArray<NSNumber *> *safe = [NSMutableArray arrayWithCapacity:res.count];
                for (NSNumber *n in res) {
                    NSInteger v = AutoACOverlayNearestFreeSlot(taken, MIN(MAX(n.integerValue, 0), M - 1), M);
                    [taken addIndex:(NSUInteger)v];
                    [safe addObject:@(v)];
                }
                res = safe;
            }
            CGFloat rowY = CGRectGetMinY(strip.frame) + (AutoACOverlayStripH() - nat) / 2;
            for (NSUInteger i = 0; i < items.count; i++) {
                CGFloat csz = s < 2 ? [self rowChipSizeForStrip:s width:width] : nat;
                CGRect frame = s < 2 ? CGRectMake([self freeSlotX:res[i].integerValue strip:s slots:M width:width] + (nat - csz) / 2.0, rowY + (nat - csz) / 2.0, csz, csz)
                                     : CGRectMake([self freeColumnX:s], [self freeSlotY:res[i].integerValue strip:s], nat, nat);
                if (items[i].alpha < 0.9) items[i].alpha = 1.0;
                if (items[i] != self.dragChip) items[i].transform = CGAffineTransformIdentity;
                [self placeChip:items[i] frame:frame animated:animated];
            }
            continue;
        }
        if (s >= 3) {
            // Cột dọc: xếp chip theo chiều dọc, căn giữa theo chiều ngang trong strip
            CGFloat nat = AutoACOverlayNat(), gap = AutoACOverlayGap();
            CGFloat colH = CGRectGetHeight(strip.frame);
            CGFloat colW = CGRectGetWidth(strip.frame);
            // Giới hạn số nút theo diện tích thật
            NSInteger maxSlots = MAX(1, (NSInteger)floor((colH + gap) / (nat + gap)));
            NSInteger visibleSlots = MIN(slots, maxSlots);
            CGFloat totalH = (CGFloat)visibleSlots * nat + (CGFloat)MAX(visibleSlots - 1, 0) * gap;
            CGFloat startY = CGRectGetMinY(strip.frame) + (colH - totalH) / 2;
            CGFloat chipX = CGRectGetMinX(strip.frame) + (colW - nat) / 2;
            NSInteger slot = 0;
            for (NSInteger i = 0; i <= (NSInteger)items.count; i++) {
                if (hasHole && i == (NSInteger)self.holeIndex) slot++;
                if (i == (NSInteger)items.count) break;
                AutoACOverlayChip *chip = items[(NSUInteger)i];
                if (slot >= maxSlots) {
                    // Vượt giới hạn: ẩn chip (giống top/bottom khi strip hết chỗ)
                    if (!animated) chip.alpha = 0.0;
                    else [UIView animateWithDuration:0.18 animations:^{ chip.alpha = 0.0; }];
                    slot++; continue;
                }
                if (chip.alpha < 0.9) {
                    if (!animated) chip.alpha = 1.0;
                    else [UIView animateWithDuration:0.18 animations:^{ chip.alpha = 1.0; }];
                }
                CGFloat chipY = startY + (CGFloat)slot * (nat + gap);
                CGRect frame = CGRectMake(chipX, chipY, nat, nat);
                slot++;
                [self placeChip:chip frame:frame animated:animated];
            }
        } else {
            // Dải ngang (hàng trên, hàng dưới, đang tắt)
            CGFloat chipWidth = 58, gap2 = 10;
            AutoACOverlayMetrics(s, slots, s < 2 ? AutoACOverlayEdge(s, width) - 8 : width, &chipWidth, &gap2);
            CGFloat chipH = s == 2 ? kOverlayOffChipHeight : AutoACOverlayNat();
            CGFloat top = CGRectGetMinY(strip.frame) + ((s == 2 ? kOverlayOffStripHeight : AutoACOverlayStripH()) - chipH) / 2;
            NSInteger slot = 0;
            for (NSInteger i = 0; i <= (NSInteger)items.count; i++) {
                if (hasHole && i == self.holeIndex) slot++;
                if (i == (NSInteger)items.count) break;
                NSInteger col = s == 2 ? slot % kOverlayOffPerRow : slot, row = s == 2 ? slot / kOverlayOffPerRow : 0;
                CGRect frame = CGRectMake([self chipX:s slot:col slots:slots width:chipWidth gap:gap2 board:width], top + (CGFloat)row * kOverlayOffRowPitch, chipWidth, chipH);
                slot++;
                [self placeChip:items[(NSUInteger)i] frame:frame animated:animated];
            }
        }
    }
    [self updateSlotMarkerWidth:width animated:animated];
}

- (void)refreshPicked {
    for (AutoACOverlayChip *chip in self.chips.allValues) chip.picked = [chip.ident isEqualToString:self.selectedIdent];
}

- (void)refreshDetail {
    NSDictionary *entry = AutoACOverlayEntry(self.selectedIdent);
    self.detailTitle.text = entry[@"title"] ?: @"";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium];
    self.detailIcon.image = entry ? AutoACSymbolImage(entry[@"symbol"], cfg) : nil;
    NSUInteger position = entry ? [self positionOf:self.selectedIdent] : 4;
    BOOL isOff = (position == 4);
    // Mapping vị trí logic → chỉ số nút hiển thị: Trái(2)→0, Trên(0)→1, Dưới(1)→2, Phải(3)→3
    NSArray<NSNumber *> *posToBtn = @[@1, @2, @0, @3];
    NSUInteger btnIdx = (position < posToBtn.count) ? [posToBtn[position] unsignedIntegerValue] : NSUIntegerMax;
    for (NSUInteger i = 0; i < self.posButtons.count; i++) ACGChoicePillSetActive(self.posButtons[i], entry != nil && i == btnIdx);
    // Nút Tắt tròn ở góc: nền đỏ khi đang ẩn
    self.detailOffBtn.backgroundColor = (entry != nil && isOff)
        ? [UIColor.systemRedColor colorWithAlphaComponent:0.22]
        : [UIColor.labelColor colorWithAlphaComponent:0.08];
    self.detailOffBtn.tintColor = (entry != nil && isOff) ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
    // Dòng trạng thái: "Đang hiện" (xanh lá) hoặc "Đang ẩn" (đỏ)
    if (!entry) {
        self.detailStatus.text = @"";
    } else if (isOff) {
        self.detailStatus.text = AutoACT(@"Đang ẩn");
        self.detailStatus.textColor = UIColor.systemRedColor;
    } else {
        self.detailStatus.text = AutoACT(@"Đang hiện");
        self.detailStatus.textColor = UIColor.systemGreenColor;
    }
}

// Dựng lại các nút theo dữ liệu hiện tại (giữ nút đã có để chúng trượt sang chỗ mới)
- (void)rebuildAnimated:(BOOL)animated {
    [self normalize];
    NSMutableSet<NSString *> *wanted = [NSMutableSet set];
    NSInteger listCount = (NSInteger)MIN(self.strips.count, self.lists.count);
    for (NSInteger s = 0; s < listCount; s++) {
        for (NSString *ident in self.lists[(NSUInteger)s]) {
            NSString *key = AutoACOverlayKey(s, ident);
            [wanted addObject:key];
            if (self.chips[key]) continue;
            NSDictionary *entry = AutoACOverlayEntry(ident);
            if (!entry) continue;
            AutoACOverlayChip *chip = [[AutoACOverlayChip alloc] initWithEntry:entry strip:s];
            chip.overrideUserInterfaceStyle = (s < 2 || s >= 3) ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;   // hàng trên/dưới và cột dọc nằm trên nền tối
            UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handlePress:)];
            press.minimumPressDuration = 0.2;
            [chip addGestureRecognizer:press];
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
            [chip addGestureRecognizer:tap];
            [self addSubview:chip];
            self.chips[key] = chip;
            if (animated) { chip.alpha = 0; [UIView animateWithDuration:0.2 animations:^{ chip.alpha = 1; }]; }
        }
    }
    for (NSString *key in self.chips.allKeys) {
        AutoACOverlayChip *chip = self.chips[key];
        if ([wanted containsObject:key] || chip == self.dragChip) continue;
        [self.chips removeObjectForKey:key];
        [UIView animateWithDuration:animated ? 0.18 : 0 animations:^{ chip.alpha = 0; } completion:^(BOOL finished) { [chip removeFromSuperview]; }];
    }
    [self layoutChipsAnimated:animated];
    [self refreshPicked];
    [self refreshDetail];
    [self refreshMock];
}

#pragma mark Thao tác

- (void)select:(NSString *)ident {
    if (!ident || [ident isEqualToString:self.selectedIdent]) return;
    self.selectedIdent = ident;
    [self refreshPicked];
    [self refreshDetail];
}

- (void)handleTap:(UITapGestureRecognizer *)g {
    AutoACOverlayChip *chip = (AutoACOverlayChip *)g.view;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self select:chip.ident];
}

// Đặt vị trí cho nút đang chọn: 0 Trên, 1 Dưới, 2 Trái, 3 Phải, 4 Tất cả (cả hai hàng), 5 Tắt
- (void)applyPosition:(NSUInteger)index {
    NSString *ident = self.selectedIdent;
    if (!ident) return;
    NSMutableArray<NSString *> *top = self.lists[0], *bottom = self.lists[1];
    NSMutableArray<NSString *> *left = self.lists.count > 3 ? self.lists[3] : nil;
    NSMutableArray<NSString *> *right = self.lists.count > 4 ? self.lists[4] : nil;
    if ((index == 2 && left && left.count >= 5 && ![left containsObject:ident]) || (index == 3 && right && right.count >= 5 && ![right containsObject:ident])) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];   // cột dọc tối đa 5 nút
        return;
    }
    // Xóa khỏi tất cả trước
    [top removeObject:ident];
    [bottom removeObject:ident];
    [left removeObject:ident];
    [right removeObject:ident];
    // Thêm vào đúng vị trí
    if (index == 0) { [top addObject:ident]; }                         // Trên
    else if (index == 1) { [bottom addObject:ident]; }                 // Dưới
    else if (index == 2 && left) { [left addObject:ident]; }           // Trái
    else if (index == 3 && right) { [right addObject:ident]; }         // Phải
    // index == 4 → Tắt: không thêm vào đâu
    [self persist];
    [self rebuildAnimated:YES];
}

// Tìm strip gần nhất dùng khoảng cách 2D từ điểm đến hình chữ nhật strip (tránh cột trái luôn thắng cột phải vì chung Y-range)
- (NSInteger)stripAtPoint:(CGPoint)p {
    NSInteger best = 0;
    CGFloat bestDistance = CGFLOAT_MAX;
    NSInteger count = (NSInteger)MIN(self.strips.count, self.lists.count);
    for (NSInteger s = 0; s < count; s++) {
        CGRect frame = self.strips[(NSUInteger)s].frame;
        CGFloat dx = MAX(0, MAX(CGRectGetMinX(frame) - p.x, p.x - CGRectGetMaxX(frame)));
        CGFloat dy = MAX(0, MAX(CGRectGetMinY(frame) - p.y, p.y - CGRectGetMaxY(frame)));
        CGFloat distance = sqrt(dx * dx + dy * dy);
        if (distance < bestDistance) { bestDistance = distance; best = s; }
    }
    return best;
}

// Vị trí chèn theo toạ độ điểm kéo. Hàng ngang (s<3) dùng trục X; cột dọc (s≥3) dùng trục Y.
- (NSInteger)slotAtPoint:(CGPoint)p inStrip:(NSInteger)strip {
    if (strip != 2) return [self freeSlotAtPoint:p strip:strip];   // hàng trên / dưới / cột dọc: ô tự do
    NSString *dragKey = AutoACOverlayKey(self.dragChip.strip, self.dragChip.ident);
    NSInteger count = 0;
    for (NSString *ident in self.lists[(NSUInteger)strip]) if (![AutoACOverlayKey(strip, ident) isEqualToString:dragKey]) count++;
    if (strip >= 3) {
        // Cột dọc: đếm bao nhiêu chip có tâm ở phía trên điểm kéo
        CGFloat nat = AutoACOverlayNat(), gap = AutoACOverlayGap();
        UIView *sv = self.strips[(NSUInteger)strip];
        CGFloat colH = CGRectGetHeight(sv.frame);
        NSInteger maxSlots = MAX(1, (NSInteger)floor((colH + gap) / (nat + gap)));
        NSInteger vis = MIN(count + 1, maxSlots);
        CGFloat totalH = (CGFloat)vis * nat + (CGFloat)MAX(vis - 1, 0) * gap;
        CGFloat startY = CGRectGetMinY(sv.frame) + (colH - totalH) / 2;
        NSInteger index = 0;
        for (NSInteger i = 0; i < count; i++) if (startY + (CGFloat)i * (nat + gap) + nat / 2 < p.y) index++;
        return index;
    }
    if (strip == 2) {   // dải ĐANG ẨN nhiều hàng: chọn hàng theo trục Y, cột theo trục X
        CGFloat bw = CGRectGetWidth(self.bounds), cw = 58, g2 = 10;
        AutoACOverlayMetrics(2, count, bw, &cw, &g2);
        UIView *sv = self.strips[2];
        NSInteger rows = MAX(1, (count + kOverlayOffPerRow) / kOverlayOffPerRow);
        NSInteger row = (NSInteger)floor((p.y - CGRectGetMinY(sv.frame) - (kOverlayOffStripHeight - kOverlayOffChipHeight) / 2) / kOverlayOffRowPitch);
        row = MIN(MAX(row, 0), rows - 1);
        NSInteger col = 0;
        for (NSInteger c = 0; c < kOverlayOffPerRow; c++) if ([self chipX:2 slot:c slots:count width:cw gap:g2 board:bw] + cw / 2 < p.x) col++;
        return MIN(row * kOverlayOffPerRow + col, count);
    }
    // Hàng ngang: vị trí chèn theo trục X (không có chỗ trống để tránh nút nhảy qua lại)
    CGFloat chipWidth = 58, gap = 10, boardWidth = CGRectGetWidth(self.bounds);
    AutoACOverlayMetrics(strip, count, strip < 2 ? AutoACOverlayEdge(strip, boardWidth) - 8 : boardWidth, &chipWidth, &gap);
    NSInteger index = 0;
    for (NSInteger i = 0; i < count; i++) if ([self chipX:strip slot:i slots:count width:chipWidth gap:gap board:boardWidth] + chipWidth / 2 < p.x) index++;
    return index;
}

- (void)highlightStrip:(NSInteger)target {
    [UIView animateWithDuration:0.15 animations:^{
        NSInteger count = (NSInteger)self.strips.count;
        for (NSInteger s = 0; s < count; s++) {
            UIColor *tint = AutoACOverlayStripColor(s);
            BOOL on = s == target;
            self.strips[(NSUInteger)s].backgroundColor = [tint colorWithAlphaComponent:on ? 0.22 : 0.12];
            self.strips[(NSUInteger)s].layer.borderColor = [tint colorWithAlphaComponent:on ? 0.75 : 0.34].CGColor;
        }
    }];
}

- (void)handlePress:(UILongPressGestureRecognizer *)g {
    AutoACOverlayChip *chip = (AutoACOverlayChip *)g.view;
    CGPoint p = [g locationInView:self];
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            if (self.dragChip) return;
            [[UIImpactFeedbackGenerator new] impactOccurred];
            [self select:chip.ident];
            self.dragChip = chip;
            self.grab = CGPointMake(p.x - chip.center.x, p.y - chip.center.y);
            self.holeStrip = chip.strip;
            NSUInteger at = [self.lists[(NSUInteger)chip.strip] indexOfObject:chip.ident];
            self.holeIndex = at == NSNotFound ? 0 : (NSInteger)at;
            if (chip.strip != 2 && at != NSNotFound && CGRectGetWidth(self.bounds) > 0) {   // hàng trên / dưới: holeIndex là ô hiện tại của nút
                NSInteger M0 = [self freeSlotCountForStrip:chip.strip width:CGRectGetWidth(self.bounds)];
                NSArray<NSNumber *> *cur = [self resolvedSlotsForIdents:self.lists[(NSUInteger)chip.strip] strip:chip.strip slots:M0];
                if (at < cur.count) self.holeIndex = cur[at].integerValue;
            }
            self.scroll.scrollEnabled = NO;
            [self bringSubviewToFront:chip];
            chip.layer.shadowColor = UIColor.blackColor.CGColor;
            chip.layer.shadowOpacity = 0.35;
            chip.layer.shadowRadius = 8;
            chip.layer.shadowOffset = CGSizeMake(0, 4);
            [UIView animateWithDuration:0.18 animations:^{ chip.transform = CGAffineTransformMakeScale(1.14, 1.14); }];
            [self highlightStrip:self.holeStrip];
            [self layoutChipsAnimated:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            if (chip != self.dragChip) return;
            chip.center = CGPointMake(p.x - self.grab.x, p.y - self.grab.y);
            NSInteger strip = [self stripAtPoint:p];
            NSInteger slot = [self slotAtPoint:p inStrip:strip];
            if (strip != self.holeStrip || slot != self.holeIndex) {
                self.holeStrip = strip;
                self.holeIndex = slot;
                [self highlightStrip:strip];
                [self layoutChipsAnimated:YES];
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
            [self finishDrag:YES];
            break;
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            [self finishDrag:NO];
            break;
        default:
            break;
    }
}

- (void)finishDrag:(BOOL)commit {
    AutoACOverlayChip *chip = self.dragChip;
    if (!chip) return;
    NSInteger from = chip.strip;
    NSString *ident = chip.ident;
    NSString *oldKey = AutoACOverlayKey(from, ident);
    self.scroll.scrollEnabled = YES;
    [self highlightStrip:-1];
    CGPoint center = chip.center;
    chip.transform = CGAffineTransformIdentity;
    chip.center = center;
    chip.layer.shadowOpacity = 0;
    self.dragChip = nil;
    if (commit && self.holeStrip >= 3 && self.holeStrip != from && (NSInteger)self.lists.count > self.holeStrip && self.lists[(NSUInteger)self.holeStrip].count >= 5) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];   // cột dọc đã đủ 4 nút: nút quay về chỗ cũ
        commit = NO;
    }
    if (commit) {
        NSInteger to = self.holeStrip, index = self.holeIndex;
        [self.lists[(NSUInteger)from] removeObject:ident];
        if (to == 2) {
            // Đang tắt: xóa khỏi tất cả
            [self.lists[0] removeObject:ident]; [self.lists[1] removeObject:ident];
            if (self.lists.count > 3) [self.lists[3] removeObject:ident];
            if (self.lists.count > 4) [self.lists[4] removeObject:ident];
        } else if (to >= 3) {
            // Cột dọc: xóa khỏi hàng ngang
            [self.lists[0] removeObject:ident]; [self.lists[1] removeObject:ident];
            [self.lists[(NSUInteger)to] removeObject:ident];
        } else {
            // Hàng ngang: xóa khỏi cột dọc
            if (self.lists.count > 3) [self.lists[3] removeObject:ident];
            if (self.lists.count > 4) [self.lists[4] removeObject:ident];
            [self.lists[(NSUInteger)to] removeObject:ident];
        }
        NSMutableArray<NSString *> *dest = self.lists[(NSUInteger)to];
        for (NSInteger rs = 0; rs <= 4; rs++) [self.fracs removeObjectForKey:AutoACOverlayKey(rs, ident)];
        if (to != 2) {   // hàng trên / dưới: đứng đúng ô đã thả, thứ tự danh sách sẽ được sắp lại theo ô khi lưu
            NSInteger M = [self freeSlotCountForStrip:to width:CGRectGetWidth(self.bounds)];
            NSInteger sl = MIN(MAX(index, 0), M - 1);
            NSArray<NSNumber *> *before = [self resolvedSlotsForIdents:dest strip:to slots:M];
            NSArray<NSNumber *> *moved = [self displacedSlots:before hole:sl count:M];   // lưu luôn vị trí mới của các nút đã nhường chỗ
            for (NSUInteger mi = 0; mi < dest.count && mi < moved.count; mi++) self.fracs[AutoACOverlayKey(to, dest[mi])] = @(to < 2 ? (M - 1 - moved[mi].integerValue) : moved[mi].integerValue);
            self.fracs[AutoACOverlayKey(to, ident)] = @(to < 2 ? (M - 1 - sl) : sl);
            [dest addObject:ident];
        } else {
            [dest insertObject:ident atIndex:MIN((NSUInteger)MAX(index, 0), dest.count)];
        }
        // gắn lại khoá: nút vừa thả giữ nguyên view để trượt vào chỗ mới
        [self.chips removeObjectForKey:oldKey];
        NSString *newKey = AutoACOverlayKey(to, ident);
        AutoACOverlayChip *twin = self.chips[newKey];
        if (twin && twin != chip) { [self.chips removeObjectForKey:newKey]; [twin removeFromSuperview]; }
        [chip applyStrip:to];
        chip.overrideUserInterfaceStyle = (to < 2 || to >= 3) ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;
        self.chips[newKey] = chip;
        [self persist];
        [[UIImpactFeedbackGenerator new] impactOccurred];
    }
    [self rebuildAnimated:YES];
}

@end

// ── Bảng sắp xếp thanh thao tác dưới video (kéo-thả: đổi thứ tự, ẩn, nút vào menu ⋯) ──
static UIView *gAutoACBarEditor, *gAutoACFSEditor;

// Một mục của bảng Tuỳ chỉnh Overlay: đầu mục (biểu tượng, tên, nút Đặt lại) + bảng kéo-thả bên dưới, nối tiếp phía dưới `above`.
// Trả về view cuối của mục (để mục sau / đáy vùng cuộn bám vào).
static UIView *AutoACAddOverlaySection(UIScrollView *scroll, UIView *above, CGFloat width, NSString *title, NSString *sub,
                                       NSString *symbol, UIColor *color, NSString *className, UIView *__strong *store) {
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *tile = [[UIView alloc] init];
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    tile.backgroundColor = [color colorWithAlphaComponent:0.16];
    tile.layer.cornerRadius = 8;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *icon = [[UIImageView alloc] initWithImage:AutoACSymbolImage(symbol, [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold])];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = color;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [tile addSubview:icon];
    UILabel *t = [[UILabel alloc] init];
    t.translatesAutoresizingMaskIntoConstraints = NO;
    t.text = title;
    t.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    t.textColor = color;
    UILabel *st = [[UILabel alloc] init];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    st.text = sub;
    st.adjustsFontSizeToFitWidth = YES;
    st.minimumScaleFactor = 0.8;
    st.textAlignment = NSTextAlignmentRight;
    st.font = [UIFont systemFontOfSize:12];
    st.textColor = UIColor.secondaryLabelColor;
    [st setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [t setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [header addSubview:tile]; [header addSubview:t]; [header addSubview:st];
    [scroll addSubview:header];

    Class cls = NSClassFromString(className);
    UIView *editor = cls ? [[cls alloc] initWithFrame:CGRectZero] : nil;
    UIView *body = editor;
    if (!editor) {
        UILabel *miss = [[UILabel alloc] init];
        miss.text = AutoACT(@"Chưa có mô-đun thanh thao tác");
        miss.font = [UIFont systemFontOfSize:13];
        miss.textColor = UIColor.secondaryLabelColor;
        miss.numberOfLines = 0;
        body = miss;
    }
    body.translatesAutoresizingMaskIntoConstraints = NO;
    header.tag = 7731; body.tag = 7731;   // để công tắc tổng làm mờ / khoá cả hai phần
    [scroll addSubview:body];
    if (store) *store = editor;
    CGFloat (^measure)(void) = ^CGFloat{
        if (!editor) return 40;
        return ((CGFloat (*)(id, SEL, CGFloat))objc_msgSend)(editor, NSSelectorFromString(@"heightForWidth:"), width);
    };
    NSLayoutConstraint *bodyH = [body.heightAnchor constraintEqualToConstant:measure()];
    if (editor) {
        __weak UIView *weakEditor = editor;
        [editor setValue:[^{
            bodyH.constant = measure();
            [weakEditor.superview setNeedsLayout];
        } copy] forKey:@"heightHandler"];
    }
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:above.bottomAnchor constant:14],
        [header.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:34],
        [tile.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:4],
        [tile.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [tile.widthAnchor constraintEqualToConstant:26],
        [tile.heightAnchor constraintEqualToConstant:26],
        [icon.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
        [st.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-4],
        [st.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [t.leadingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:10],
        [st.leadingAnchor constraintGreaterThanOrEqualToAnchor:t.trailingAnchor constant:8],
        [t.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [body.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:6],
        [body.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [body.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [body.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        bodyH,
    ]];
    return body;
}

static AutoACOverlayBoard *gAutoACOverlayBoard;   // giữ bảng khi khung đang mở

void AutoACPresentOverlayEditor(void) {
    UIWindow *window = AutoACKeyWindow();
    if (!window || gMenu) return;
    AutoACOverlayBoard *board = [[AutoACOverlayBoard alloc] initWithFrame:CGRectMake(0, 0, 320, kOverlayBoardHeight)];
    gAutoACOverlayBoard = board;
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.delaysContentTouches = NO;
    scroll.alwaysBounceVertical = NO;
    board.scroll = scroll;
    board.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:board];
    UIView *holder = [[UIView alloc] init];
    holder.translatesAutoresizingMaskIntoConstraints = NO;
    [holder addSubview:scroll];
    // công tắc tổng "Overlay AutoAC" ở đầu trang: tắt = trình phát dùng nút mặc định của YouTube
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.14];
    header.layer.cornerRadius = 18;
    header.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *headTitle = [[UILabel alloc] init];
    headTitle.translatesAutoresizingMaskIntoConstraints = NO;
    headTitle.text = AutoACT(@"Tuỳ chỉnh Overlay");
    headTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    UILabel *headSub = [[UILabel alloc] init];
    headSub.translatesAutoresizingMaskIntoConstraints = NO;
    headSub.text = AutoACT(@"Tắt = dùng nút gốc YouTube");
    headSub.adjustsFontSizeToFitWidth = YES;
    headSub.minimumScaleFactor = 0.8;
    headSub.font = [UIFont systemFontOfSize:12];
    headSub.textColor = UIColor.secondaryLabelColor;
    UISwitch *headSwitch = [[UISwitch alloc] init];
    headSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    headSwitch.on = AutoACOverlayOn();
    headSwitch.onTintColor = UIColor.systemTealColor;
    board.alpha = headSwitch.on ? 1.0 : 0.4;   // chỉ làm mờ bảng, không làm mờ công tắc (công tắc cuộn cùng trang)
    board.userInteractionEnabled = headSwitch.on;
    __weak AutoACOverlayBoard *weakScroll = board;
    __weak UISwitch *weakSwitch = headSwitch;
    [headSwitch addAction:[UIAction actionWithHandler:^(UIAction *action) {
        BOOL on = weakSwitch.isOn;
        [kPrefs setBool:on forKey:kOverlayAutoACKey];
        [UIView animateWithDuration:0.2 animations:^{ weakScroll.alpha = on ? 1.0 : 0.4; }];
        weakScroll.userInteractionEnabled = on;
        [[UIImpactFeedbackGenerator new] impactOccurred];
    }] forControlEvents:UIControlEventValueChanged];
    UIView *headTile = [[UIView alloc] init];   // biểu tượng của chức năng, nền xanh ngọc bo tròn
    headTile.translatesAutoresizingMaskIntoConstraints = NO;
    headTile.backgroundColor = [UIColor.systemTealColor colorWithAlphaComponent:0.16];
    headTile.layer.cornerRadius = 9;
    headTile.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *headIcon = [[UIImageView alloc] initWithImage:AutoACSymbolImage(@"slider.horizontal.below.rectangle", [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold])];
    headIcon.translatesAutoresizingMaskIntoConstraints = NO;
    headIcon.tintColor = [UIColor.systemTealColor colorWithAlphaComponent:0.85];
    headIcon.contentMode = UIViewContentModeScaleAspectFit;
    [headTile addSubview:headIcon];
    [header addSubview:headTile];
    [header addSubview:headTitle]; [header addSubview:headSub]; [header addSubview:headSwitch];
    [scroll addSubview:header];   // công tắc nằm trong vùng cuộn: cả trang cuộn cùng nhau
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:56],
        [headSwitch.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-14],
        [headSwitch.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [headTile.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:14],
        [headTile.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [headTile.widthAnchor constraintEqualToConstant:30],
        [headTile.heightAnchor constraintEqualToConstant:30],
        [headIcon.centerXAnchor constraintEqualToAnchor:headTile.centerXAnchor],
        [headIcon.centerYAnchor constraintEqualToAnchor:headTile.centerYAnchor],
        [headTitle.leadingAnchor constraintEqualToAnchor:headTile.trailingAnchor constant:10],
        [headTitle.trailingAnchor constraintEqualToAnchor:headSwitch.leadingAnchor constant:-8],
        [headTitle.bottomAnchor constraintEqualToAnchor:header.centerYAnchor constant:1],
        [headSub.leadingAnchor constraintEqualToAnchor:headTitle.leadingAnchor],
        [headSub.trailingAnchor constraintEqualToAnchor:headTitle.trailingAnchor],
        [headSub.topAnchor constraintEqualToAnchor:header.centerYAnchor constant:2],
    ]];
    // công tắc tổng của Thanh tương tác + Menu tương tác, ngay dưới "Tuỳ chỉnh Overlay"
    UIView *barsRow = [[UIView alloc] init];
    barsRow.translatesAutoresizingMaskIntoConstraints = NO;
    barsRow.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.14];
    barsRow.layer.cornerRadius = 18;
    barsRow.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *barsTitle = [[UILabel alloc] init];
    barsTitle.translatesAutoresizingMaskIntoConstraints = NO;
    barsTitle.text = AutoACT(@"Thanh tương tác");
    barsTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    barsTitle.textColor = UIColor.systemIndigoColor;
    UILabel *barsSub = [[UILabel alloc] init];
    barsSub.translatesAutoresizingMaskIntoConstraints = NO;
    barsSub.text = AutoACT(@"Bật/tắt cả thanh toàn màn hình và menu dưới video");
    barsSub.adjustsFontSizeToFitWidth = YES;
    barsSub.minimumScaleFactor = 0.75;
    barsSub.font = [UIFont systemFontOfSize:12];
    barsSub.textColor = UIColor.secondaryLabelColor;
    UISwitch *barsSwitch = [[UISwitch alloc] init];
    barsSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    {
        id v = [kPrefs objectForKey:@"AAB.Preference.BarsEnabled"];
        barsSwitch.on = v ? [v boolValue] : YES;
    }
    barsSwitch.onTintColor = UIColor.systemIndigoColor;
    UIView *barsTile = [[UIView alloc] init];
    barsTile.translatesAutoresizingMaskIntoConstraints = NO;
    barsTile.backgroundColor = [UIColor.systemIndigoColor colorWithAlphaComponent:0.16];
    barsTile.layer.cornerRadius = 9;
    barsTile.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *barsIcon = [[UIImageView alloc] initWithImage:AutoACSymbolImage(@"rectangle.bottomthird.inset.filled", [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold])];
    barsIcon.translatesAutoresizingMaskIntoConstraints = NO;
    barsIcon.tintColor = UIColor.systemIndigoColor;
    barsIcon.contentMode = UIViewContentModeScaleAspectFit;
    [barsTile addSubview:barsIcon];
    [barsRow addSubview:barsTile]; [barsRow addSubview:barsTitle]; [barsRow addSubview:barsSub]; [barsRow addSubview:barsSwitch];
    [scroll addSubview:barsRow];
    [NSLayoutConstraint activateConstraints:@[
        [barsRow.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:8],
        [barsRow.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor],
        [barsRow.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor],
        [barsRow.heightAnchor constraintEqualToConstant:56],
        [barsSwitch.trailingAnchor constraintEqualToAnchor:barsRow.trailingAnchor constant:-14],
        [barsSwitch.centerYAnchor constraintEqualToAnchor:barsRow.centerYAnchor],
        [barsTile.leadingAnchor constraintEqualToAnchor:barsRow.leadingAnchor constant:14],
        [barsTile.centerYAnchor constraintEqualToAnchor:barsRow.centerYAnchor],
        [barsTile.widthAnchor constraintEqualToConstant:30],
        [barsTile.heightAnchor constraintEqualToConstant:30],
        [barsIcon.centerXAnchor constraintEqualToAnchor:barsTile.centerXAnchor],
        [barsIcon.centerYAnchor constraintEqualToAnchor:barsTile.centerYAnchor],
        [barsTitle.leadingAnchor constraintEqualToAnchor:barsTile.trailingAnchor constant:10],
        [barsTitle.trailingAnchor constraintEqualToAnchor:barsSwitch.leadingAnchor constant:-8],
        [barsTitle.bottomAnchor constraintEqualToAnchor:barsRow.centerYAnchor constant:1],
        [barsSub.leadingAnchor constraintEqualToAnchor:barsTitle.leadingAnchor],
        [barsSub.trailingAnchor constraintEqualToAnchor:barsTitle.trailingAnchor],
        [barsSub.topAnchor constraintEqualToAnchor:barsRow.centerYAnchor constant:2],
    ]];
    NSLayoutConstraint *boardHeightC = [board.heightAnchor constraintEqualToConstant:kOverlayBoardHeight];
    NSLayoutConstraint *wish = [holder.heightAnchor constraintEqualToConstant:kOverlayBoardHeight + 8 + 64];
    wish.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        wish,
        [scroll.topAnchor constraintEqualToAnchor:holder.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:holder.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor constant:-16],
        [board.topAnchor constraintEqualToAnchor:barsRow.bottomAnchor constant:8],
        [board.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [board.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [board.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        boardHeightC,
    ]];
    board.heightConstraint = boardHeightC;
    board.holderWish = wish;
    // hai thanh dưới video nằm ngay dưới bảng: thanh thao tác, rồi thanh toàn màn hình
    CGFloat sectionWidth = MIN(CGRectGetWidth(window.bounds), 560) - 32;
    UIView *fsBody = AutoACAddOverlaySection(scroll, board, sectionWidth, AutoACT(@"Thanh tương tác"),
        AutoACT(@"Dưới thanh tiến trình"), @"rectangle.bottomthird.inset.filled", UIColor.systemIndigoColor,
        @"AABFullscreenLayoutView", &gAutoACFSEditor);
    UIView *barBody = AutoACAddOverlaySection(scroll, fsBody, sectionWidth, AutoACT(@"Menu tương tác"),
        AutoACT(@"Dưới video"), @"rectangle.3.group", UIColor.systemOrangeColor,
        @"AABActionBarLayoutView", &gAutoACBarEditor);
    {   // công tắc tổng: tắt = YouTube giữ nguyên thanh gốc, hai phần bên dưới mờ đi và không chỉnh được
        __weak UIScrollView *weakPage = scroll;
        void (^applyBars)(BOOL, BOOL) = ^(BOOL on, BOOL animated) {
            void (^apply)(void) = ^{
                for (UIView *v in weakPage.subviews) if (v.tag == 7731) { v.alpha = on ? 1.0 : 0.35; v.userInteractionEnabled = on; }
            };
            if (animated) [UIView animateWithDuration:0.2 animations:apply]; else apply();
        };
        applyBars(barsSwitch.isOn, NO);
        __weak UISwitch *weakBars = barsSwitch;
        [barsSwitch addAction:[UIAction actionWithHandler:^(UIAction *action) {
            BOOL on = weakBars.isOn;
            [kPrefs setBool:on forKey:@"AAB.Preference.BarsEnabled"];
            [NSNotificationCenter.defaultCenter postNotificationName:@"AutoACBarPrefsChanged" object:nil];
            applyBars(on, YES);
            [[UIImpactFeedbackGenerator new] impactOccurred];
        }] forControlEvents:UIControlEventValueChanged];
    }
    // một chú thích chung ở cuối trang (tiêu đề có màu)
    UILabel *note = [[UILabel alloc] init];
    note.translatesAutoresizingMaskIntoConstraints = NO;
    note.numberOfLines = 0;
    {
        NSMutableAttributedString *as = [[NSMutableAttributedString alloc] initWithString:AutoACT(@"Cách dùng") attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.systemBlueColor}];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:AutoACT(@"Nhấn giữ một nút rồi kéo để sắp xếp hoặc chuyển khung; kéo vào Đang ẩn để ẩn. Nút sau ⋯ nằm trong menu.")] attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12], NSForegroundColorAttributeName: UIColor.secondaryLabelColor}]];
        note.attributedText = as;
    }
    [scroll addSubview:note];
    [NSLayoutConstraint activateConstraints:@[
        [note.topAnchor constraintEqualToAnchor:barBody.bottomAnchor constant:12],
        [note.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:4],
        [note.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-4],
        [note.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
    ]];
    board.holderExtra = 160;
    AutoACShowPanel(AutoACT(@"Tuỳ chỉnh Player"), AutoACT(@"Nút trình phát, Thanh tương tác, Menu tương tác"), holder, window.safeAreaInsets.top + 12,
                    AutoACT(@"Khôi phục Overlay mặc định"), ^{
        static CFTimeInterval armedAt = 0;
        CFTimeInterval now = CACurrentMediaTime();
        if (armedAt > 0 && now - armedAt < 4.0) {
            armedAt = 0;
            [gAutoACOverlayBoard resetToDefault];
            for (UIView *ed in @[gAutoACFSEditor ?: (UIView *)[NSNull null], gAutoACBarEditor ?: (UIView *)[NSNull null]]) {
                if ([ed respondsToSelector:NSSelectorFromString(@"resetOrder")]) ((void (*)(id, SEL))objc_msgSend)(ed, NSSelectorFromString(@"resetOrder"));
            }
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            AutoACShowHub(@"arrow.counterclockwise", UIColor.systemGreenColor, AutoACT(@"Đã khôi phục Overlay mặc định"), nil, 2.0);
            return;
        }
        armedAt = now;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
        AutoACShowHub(@"arrow.counterclockwise", UIColor.systemOrangeColor, AutoACT(@"Chạm lần nữa để khôi phục Overlay"), AutoACT(@"Trong 4 giây"), 3.0);
    });
}


#pragma mark - Nút AutoAC trên trình phát


// Mở bảng chức năng; `onlyTitles` != nil thì chỉ liệt kê các mục có tên trong danh sách (dùng cho Shorts)
static NSArray<NSString *> *gLastMenuTitles = nil;
void AutoACReopenDownloadMenu(void);
static void AutoACShowPlayerMenuFiltered(NSArray<NSString *> *onlyTitles) {
    gLastMenuTitles = [onlyTitles copy];
    NSMutableArray<AutoACItem *> *list = [NSMutableArray array];
    for (AutoACItem *i in AutoACBuildItems()) {
        if (![i.category isEqualToString:AutoACT(@"Tải xuống")] || !i.action) continue;
        if (onlyTitles && ![onlyTitles containsObject:i.title]) continue;
        [list addObject:i];
    }
    [list sortUsingComparator:^NSComparisonResult(AutoACItem *a, AutoACItem *b) { return AutoACCompareVI(a.title, b.title); }];
    if (list.count == 0) return;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (AutoACItem *i in list) [names addObject:i.title];
    AutoACPresentSheet(AutoACT(@"Menu"), nil, names, ^(NSInteger idx) {
        void (^action)(void) = list[idx].action;
        // chờ bảng chọn đóng hẳn rồi mới chạy, vì nhiều chức năng lại mở bảng chọn khác
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ if (action) action(); });
    });
}

void AutoACReopenDownloadMenu(void) { AutoACShowPlayerMenuFiltered(gLastMenuTitles); }

// Điểm vào duy nhất cho mọi nút tải (nút phủ lên nút gốc, nút nổi trong video, nút nổi trong Shorts):
// xác định đúng video rồi mở cùng một bảng tải.
//   inShorts = YES: lấy mã Short đang phát từ lớp Shorts chứa nút.
//   inShorts = NO : lấy video của trình phát đang hoạt động, nếu không có mới thử dò từ nút.
static NSString *AutoACShortsVideoID(UIView *from);
static double AutoACShortsPlayerTime(UIView *host);
static NSString *gShortsLastID = nil;
// Mở bảng tải cho một mã video đã biết (từ nút tải, hoặc từ mục "Tải xuống" trong menu … của video)
 void AutoACOpenDownloadMenuForID(NSString *vid, BOOL inShorts) {
    if (vid.length == 0) return;
    if (inShorts) gShortsLastID = [vid copy];
    gVideoIDOverride = [vid copy];
    NSArray<NSString *> *menuTitles = @[AutoACT(@"Tải video"), AutoACT(@"Tải âm thanh"), AutoACT(@"Tải phụ đề"), AutoACT(@"Sao chép"), AutoACT(@"Lưu ảnh")];
    AutoACShowPlayerMenuFiltered(menuTitles);
    NSString *keep = [vid copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([gVideoIDOverride isEqualToString:keep]) gVideoIDOverride = nil;
    });
}
static void AutoACOpenDownloadMenu(UIView *from, BOOL inShorts) {
    AutoACSetPopAnchorFromView(from);
    gVideoIDOverride = nil;   // bỏ mã cũ để không tải nhầm video trước đó
    NSString *vid = nil;
    if (inShorts) {
        vid = from ? AutoACShortsVideoID(from) : nil;
        if (vid.length == 0) vid = AutoACCurrentVideoID();
        if (vid.length == 0) vid = gShortsLastID;
    } else {
        vid = AutoACCurrentVideoID();
        if (vid.length == 0 && from) vid = AutoACShortsVideoID(from);
    }
    if (vid.length == 0) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Chưa nhận diện được video"),
                      AutoACT(@"Chờ video phát vài giây rồi thử lại"), 2.4);
        return;
    }
    AutoACOpenDownloadMenuForID(vid, inShorts);
}

// Tạo nút tròn nổi; đặt bằng frame (không dùng Auto Layout) để không phải bố cục lại trong layoutSubviews
static CGFloat gAutoACToolSize = 30;
CGFloat AutoACToolSize(void) { return gAutoACToolSize; }
// Cỡ vòng kính / icon Overlay tự đổi theo chế độ: dọc ≈ cỡ icon gốc nhỏ (26–30), ngang toàn màn hình lớn hơn (30–38), theo cỡ cửa sổ
static void AutoACUpdateToolSize(UIView *v) {
    CGSize ws = v.window ? v.window.bounds.size : CGSizeZero;
    if (ws.width < 100 || ws.height < 100) return;
    // Tự co theo cạnh ngắn của màn hình (mọi iPhone / iPad): ngang ≈ 6,9%, dọc ≈ 6,1% cạnh ngắn, kẹp 22…32pt
    CGFloat shortSide = MIN(ws.width, ws.height);
    CGFloat d = MIN(MAX(round(shortSide * (ws.width > ws.height ? 0.069 : 0.061)), 22.0), 32.0);
    gAutoACToolSize = d;
}
static UIButton *AutoACMakeFloatingButton(NSString *symbol, CGFloat glyph, void (^tap)(void)) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.accessibilityLabel = @"AutoAC";
    button.tintColor = UIColor.whiteColor;
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.55f;
    button.layer.shadowRadius = 2.5f;
    button.layer.shadowOffset = CGSizeZero;
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:glyph weight:UIImageSymbolWeightRegular];
    [button setImage:AutoACSymbolImage(symbol, cfg) forState:UIControlStateNormal];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { tap(); }]
     forControlEvents:UIControlEventTouchUpInside];
    // Phản hồi chạm kiểu kính tương tác của iOS 26: nút phồng nổi lên khi nhấn, bật về khi thả. Dùng sublayerTransform (không đổi frame của nút nên không phá bố cục)
    __weak UIButton *weakButton = button;
    void (^press)(BOOL) = ^(BOOL down) {
        UIButton *b = weakButton;
        if (b == nil) return;
        ACGBarSpring(down ? 0.22 : 0.38, down ? 0.8 : 0.62, 0.0, ^{
            b.layer.sublayerTransform = down ? CATransform3DMakeScale(1.14, 1.14, 1.0) : CATransform3DIdentity;   // nổi lên rồi bật về như kính tương tác iOS 26 (dọc và ngang như nhau)
        }, nil);
        // Màu nền sáng lên khi nhấn — phát sáng trên nền kính hoặc nền đặc
        UIVisualEffectView *ev = nil;
        for (UIView *s in b.subviews) if ([s isKindOfClass:[UIVisualEffectView class]]) { ev = (UIVisualEffectView *)s; break; }
        if (ev) ev.contentView.backgroundColor = down ? [UIColor colorWithWhite:1.0 alpha:0.28] : [UIColor colorWithWhite:0.0 alpha:0.30];
        else if (down) {   // nút nằm trong viên kính chung (không có nền riêng): phát sáng hình TRÒN, không phải ô vuông
            b.layer.cornerRadius = MIN(CGRectGetWidth(b.bounds), CGRectGetHeight(b.bounds)) / 2.0;
            b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.28];
        } else if (b.layer.borderWidth > 0.1) b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];   // chế độ không kính: nền viền cũ
        else b.backgroundColor = UIColor.clearColor;
    };
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { press(YES); }] forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { press(NO); }]
     forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    return button;
}
static NSHashTable<UIView *> *gDLOverlays = nil;

static BOOL AutoACViewInActionBar(UIView *view) {
    NSInteger depth = 0;
    for (UIView *v = view.superview; v && depth < 18; v = v.superview, depth++) {
        NSString *ident = v.accessibilityIdentifier.lowercaseString;
        NSString *cls = NSStringFromClass(v.class);
        if ([ident containsString:@"action_bar"] || [ident containsString:@"actionbar"] || [ident containsString:@"video_action"] ||
            [cls containsString:@"ActionBar"] || [cls containsString:@"ActionRow"] || [cls containsString:@"Engagement"]) return YES;
    }
    // YouTube đổi giao diện (triển khai từ máy chủ): tên lớp thanh nút có thể khác. Dự phòng: nút Tải xuống nằm trong trang xem video
    NSInteger hops = 0;
    for (UIResponder *r = view.nextResponder; r && hops < 40; r = r.nextResponder, hops++) {
        if ([r isKindOfClass:UIViewController.class] && [NSStringFromClass(r.class) containsString:@"WatchNext"]) return YES;
    }
    return NO;
}

void AutoACAttachDownloadOverlay(UIView *view) {
    if (view.accessibilityIdentifier.length == 0 && view.accessibilityLabel.length == 0) return;   // phần lớn view không có nhãn: bỏ qua sớm, đỡ tốn CPU
    NSString *ident = view.accessibilityIdentifier.lowercaseString ?: @"";
    NSString *label = view.accessibilityLabel.lowercaseString ?: @"";
    BOOL byIdent = [ident containsString:@"offline"] || [ident containsString:@"download"];
    BOOL byLabel = [label isEqualToString:AutoACT(@"tải xuống")] || [label isEqualToString:@"tải xuống"] || [label isEqualToString:@"download"];   // nhãn theo ngôn ngữ YouTube, không theo ngôn ngữ AutoAC
    if (!(byIdent || byLabel)) return;
    if ([ident containsString:@"autoac"]) return;
    UIButton *overlay = objc_getAssociatedObject(view, &kAutoACDLOverlayKey);
    if (overlay) {
        // Nút phủ chỉ theo công tắc "Nút tải xuống"; công tắc "Nút icon tải" (nút nổi trong video) không ảnh hưởng gì ở đây
        overlay.hidden = ![kPrefs boolForKey:kPlayerButtonKey];
        if (overlay.superview != view) [view addSubview:overlay];
        if (view.subviews.lastObject != overlay) [view bringSubviewToFront:overlay];
        return;
    }
    if (![kPrefs boolForKey:kPlayerButtonKey] || !AutoACViewInActionBar(view)) return;
    AutoACTrace("attach download overlay");
    overlay = [UIButton buttonWithType:UIButtonTypeCustom];
    overlay.accessibilityIdentifier = @"AutoACDownloadOverlay";
    overlay.accessibilityLabel = AutoACT(@"Tải xuống");
    overlay.backgroundColor = UIColor.clearColor;
    // Ghim bốn cạnh vào nút gốc bằng ràng buộc: trước đây đặt theo frame lúc gắn, mà lúc đó nút gốc có thể chưa có kích thước
    // (khung 0×0) nên nút phủ không bao giờ nhận chạm cho tới khi bị gắn lại (phải tắt/bật công tắc)
    overlay.translatesAutoresizingMaskIntoConstraints = NO;
    __weak UIView *weakView = view;
    [overlay addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        AutoACOpenDownloadMenu(weakView, NO);
    }] forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:overlay];
    [NSLayoutConstraint activateConstraints:@[
        [overlay.topAnchor constraintEqualToAnchor:view.topAnchor],
        [overlay.bottomAnchor constraintEqualToAnchor:view.bottomAnchor],
        [overlay.leadingAnchor constraintEqualToAnchor:view.leadingAnchor],
        [overlay.trailingAnchor constraintEqualToAnchor:view.trailingAnchor]]];
    objc_setAssociatedObject(view, &kAutoACDLOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gDLOverlays) gDLOverlays = [NSHashTable weakObjectsHashTable];
    [gDLOverlays addObject:overlay];
}

// Quét lại các nút Tải xuống gốc đang có trên màn hình và gắn nút phủ nếu còn thiếu (hook lúc nút xuất hiện có thể đến quá sớm:
// nhãn chưa đặt, hoặc nút chưa nằm trong thanh nút). Gọi khi đổi công tắc và theo nhịp khi trình phát hiện.
static void AutoACScanForDownloadViews(UIView *view, int depth) {
    if (depth > 40) return;
    if ([view.accessibilityIdentifier isEqualToString:@"AutoACDownloadOverlay"]) return;
    AutoACAttachDownloadOverlay(view);
    for (UIView *sub in view.subviews) AutoACScanForDownloadViews(sub, depth + 1);
}
static CFTimeInterval gDLRescanAt = 0;
static void AutoACRescanDownloadOverlays(BOOL force) {
    if (![kPrefs boolForKey:kPlayerButtonKey]) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && now - gDLRescanAt < 4.0) return;
    gDLRescanAt = now;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) AutoACScanForDownloadViews(w, 0);
    }
}

static UIButton *gShortsButton = nil;

id AutoACObj(id receiver, NSArray<NSString *> *names) {
    for (NSString *name in names) {
        SEL selector = NSSelectorFromString(name);
        if ([receiver respondsToSelector:selector]) {
            id value = ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
            if (value) return value;
        }
    }
    return nil;
}

static id AutoACShortsResponse(id object, NSHashTable *seen, NSUInteger depth) {
    if (!object || depth > 7 || [seen containsObject:object]) return nil;
    [seen addObject:object];
    id response = AutoACObj(object, @[@"contentPlayerResponse", @"playerResponse"]);
    if (response) return response;
    for (NSString *name in @[@"_youtubeiOSPlayerViewController", @"parentResponder", @"parentViewController",
                             @"eventsDelegate", @"playbackController", @"activeVideoPlayerOverlay"]) {
        id found = AutoACShortsResponse(AutoACObj(object, @[name]), seen, depth + 1);
        if (found) return found;
    }
    if ([object isKindOfClass:UIResponder.class]) {
        return AutoACShortsResponse(((UIResponder *)object).nextResponder, seen, depth + 1);
    }
    return nil;
}

static NSString *AutoACShortsVideoID(UIView *from) {
    NSInteger depthCount = 0;
    for (UIResponder *r = from; r && depthCount < 18; r = r.nextResponder, depthCount++) {
        id v = AutoACObj(r, @[@"activeReelPlaybackVideoID"]);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) return v;
    }
    depthCount = 0;
    for (UIResponder *r = from; r && depthCount < 18; r = r.nextResponder, depthCount++) {
        id model = AutoACObj(r, @[@"contentModel"]);
        id v = model ? AutoACObj(model, @[@"videoId", @"videoID"]) : nil;
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) return v;
    }
    id response = AutoACShortsResponse(from, [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality], 0);
    id data = AutoACObj(response, @[@"playerData"]);
    id details = AutoACObj(response, @[@"videoDetails"]) ?: AutoACObj(data, @[@"videoDetails"]) ?: data;
    id vid = AutoACObj(details, @[@"videoId", @"videoID"]) ?: AutoACObj(response, @[@"videoId", @"videoID"]);
    if ([vid isKindOfClass:NSString.class] && [(NSString *)vid length] > 0) return vid;
    // dự phòng: các đối tượng trên chuỗi responder có sẵn mã video
    NSInteger hops = 0;
    for (UIResponder *r = from; r && hops < 14; r = r.nextResponder, hops++) {
        id v = AutoACObj(r, @[@"currentVideoID", @"videoId", @"videoID"]);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] == 11) return v;
    }
    return nil;
}

static BOOL AutoACHostIsOnScreen(UIView *host, UIWindow *w) {
    if (!host || host.window != w || host.hidden || host.alpha < 0.05) return NO;
    CGRect r = [host convertRect:host.bounds toView:w];
    return CGRectGetWidth(r) > 200 && CGRectGetHeight(r) > 300 &&
           CGRectContainsPoint(r, CGPointMake(CGRectGetMidX(w.bounds), CGRectGetMidY(w.bounds)));
}

static void AutoACShortsTapped(void) {
    AutoACOpenDownloadMenu(gShortsButton.superview ?: (UIView *)gShortsButton, YES);
}
// Vị trí cột nút bên phải của Shorts (cập nhật khi quét): giữa cột theo trục ngang và mép trên của nút trên cùng
static CGFloat gColCenterX = 0, gColTopY = 0;
// Đáy nút "…" (menu thêm) ở góc trên bên phải của Shorts; 0 nếu chưa tìm thấy
static CGFloat gMoreBottomY = 0;

static void AutoACFindMoreButton(UIView *view, UIWindow *w, int depth, CGFloat *bestX, CGFloat *bottom) {
    if (depth > 12) return;
    for (UIView *sub in view.subviews) {
        if (sub.hidden || sub.alpha < 0.05) continue;
        NSString *label = (sub.accessibilityLabel ?: @"").lowercaseString;
        NSString *ident = (sub.accessibilityIdentifier ?: @"").lowercaseString;
        if (label.length || ident.length) {
            CGRect r = [sub convertRect:sub.bounds toView:w];
            BOOL topRight = CGRectGetMidX(r) > CGRectGetWidth(w.bounds) * 0.8 && CGRectGetMaxY(r) < CGRectGetHeight(w.bounds) * 0.25 &&
                            CGRectGetWidth(r) >= 20 && CGRectGetWidth(r) <= 80 && CGRectGetHeight(r) >= 20 && CGRectGetHeight(r) <= 80;
            if (topRight) {
                for (NSString *k in @[@"more", AutoACT(@"thêm"), @"menu", AutoACT(@"tùy chọn"), @"option", @"overflow"]) {
                    if ([label containsString:k] || [ident containsString:k]) {
                        if (CGRectGetMidX(r) > *bestX) { *bestX = CGRectGetMidX(r); *bottom = CGRectGetMaxY(r); }
                        break;
                    }
                }
            }
        }
        AutoACFindMoreButton(sub, w, depth + 1, bestX, bottom);
    }
}
static CFTimeInterval gColStamp = 0;

static void AutoACScanShortsColumn(UIView *view, UIWindow *w, int depth, NSMutableArray<NSNumber *> *xs, CGFloat *top) {
    if (depth > 10) return;
    BOOL hide = [kPrefs boolForKey:kShortsSaveKey];
    static NSSet<NSString *> *geometry;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        geometry = [NSSet setWithArray:@[@"id.reel_like_button", @"id.reel_comment_button", @"id.reel_share_button", @"id.reel_remix_button"]];
    });
    for (UIView *sub in view.subviews) {
        NSString *label = (sub.accessibilityLabel ?: @"").lowercaseString;
        NSString *ident = (sub.accessibilityIdentifier ?: @"").lowercaseString;
        BOOL match = NO;
        if (label.length || ident.length) {
            CGRect r = [sub convertRect:sub.bounds toView:w];
            BOOL inColumn = CGRectGetMidX(r) > CGRectGetWidth(w.bounds) * 0.72 && CGRectGetWidth(r) >= 24 && CGRectGetWidth(r) <= 120 &&
                            CGRectGetHeight(r) >= 24 && CGRectGetHeight(r) <= 140;
            if (inColumn) {
                if (!gReelSeen) gReelSeen = [NSMutableOrderedSet orderedSet];
                if (gReelSeen.count < 24) [gReelSeen addObject:[NSString stringWithFormat:@"%@ · %@", ident.length ? ident : @"-", label.length ? label : @"-"]];
                if ([geometry containsObject:ident] && !sub.hidden && sub.alpha > 0.05) {
                    [xs addObject:@(CGRectGetMidX(r))];
                    *top = MIN(*top, CGRectGetMinY(r));
                }
                BOOL isMore = NO;   // nút "…" (thêm / tuỳ chọn) của YouTube không bao giờ bị ẩn, dù nhãn có chứa từ khoá
                for (NSString *k in @[@"more", @"menu", @"overflow", @"option", AutoACT(@"thêm"), AutoACT(@"tùy chọn"), @"khác"]) {
                    if ([label containsString:k] || [ident containsString:k]) { isMore = YES; break; }
                }
                if (!isMore) for (NSString *k in @[AutoACT(@"lưu"), @"save", AutoACT(@"danh sách phát"), @"playlist", @"bookmark"]) {
                    if ([label containsString:k] || [ident containsString:k]) { match = YES; break; }
                }
            }
        }
        if (match) { AutoACSetOwnedHidden(sub, hide); continue; }
        AutoACScanShortsColumn(sub, w, depth + 1, xs, top);
    }
}

static NSHashTable<UIView *> *gShortsHosts = nil;
static NSTimer *gShortsTimer = nil;
static UIButton *gShortsPiPButton = nil;    // nút PiP thủ công của Shorts, xếp dưới nút lặp / tự cuộn / dừng
static UIButton *gShortsLoopButton = nil;   // nút công tắc Lặp Short, xếp dưới nút tải xuống
static void AutoACEnsureShortsButton(UIView *host);

// Độ lệch của lớp so với giữa màn hình (nhỏ hơn = đang là Short hiện tại)
static CGFloat AutoACHostOffset(UIView *host, UIWindow *w) {
    CGRect r = [host convertRect:host.bounds toView:w];
    return fabs(CGRectGetMidY(r) - CGRectGetMidY(w.bounds)) + fabs(CGRectGetMidX(r) - CGRectGetMidX(w.bounds));
}

// ── Nút công tắc trong trình phát Short, đặt ngay dưới nút tải xuống ──
// Lặp Short: chạm = Short phát hết lặp lại và ở lại (không tự cuộn), chạm lại = bình thường (không lặp, tự sang Short kế).
// (Làm sạch / xem toàn màn Short đã có sẵn trong YouTube nên AutoAC không làm lại.)
static void AutoACStyleToggle(UIButton *b, NSString *symbol, BOOL on) {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular];
    [b setImage:AutoACSymbolImage(symbol, cfg) forState:UIControlStateNormal];
    b.tintColor = on ? UIColor.systemGreenColor : UIColor.whiteColor;
    b.backgroundColor = UIColor.clearColor;   // không còn nền / viền xanh khi bật: chỉ đổi icon và màu icon
    b.layer.cornerRadius = kFloatSize * 0.5;
    b.layer.borderWidth = 0.0;
    b.layer.borderColor = [UIColor.systemGreenColor colorWithAlphaComponent:0.9].CGColor;
    b.accessibilityValue = on ? @"on" : @"off";
}

static void AutoACRefreshShortsToggles(void) {
    NSInteger mode = AutoACShortsMode();
    if (!gShortsLoopButton) return;
    NSString *symbol = mode == AutoACShortsModeLoop ? @"acg.mode.loop" : (mode == AutoACShortsModeScroll ? @"acg.mode.scroll" : @"acg.mode.stop");
    AutoACStyleToggle(gShortsLoopButton, symbol, mode != AutoACShortsModeScroll);
    gShortsLoopButton.tintColor = mode == AutoACShortsModeLoop ? UIColor.systemGreenColor : (mode == AutoACShortsModeStop ? UIColor.systemOrangeColor : UIColor.whiteColor);
    gShortsLoopButton.accessibilityValue = mode == AutoACShortsModeLoop ? AutoACT(@"Lặp Short") : (mode == AutoACShortsModeScroll ? AutoACT(@"Tự cuộn Short") : AutoACT(@"Không cuộn Short"));
}

// Mỗi lần chạm đổi một bước theo vòng: Lặp Short → Tự cuộn Short → Không cuộn Short → Lặp Short…
// PiP thủ công cho Short: chỉ vào PiP khi người dùng bấm nút này. Khớp với "Tắt tự Short PiP": cờ PiP tự động vẫn bị giữ NO, còn PiP này
// dùng bộ phát riêng của AutoAC (gAutoACOwnPiPStarting) nên bộ chặn không chặn.
static void AutoACShortsPiPTapped(void) {
    UIView *host = gShortsPiPButton.superview;
    NSString *vid = host ? AutoACShortsVideoID(host) : nil;
    if (vid.length == 0) vid = gShortsLastID;
    AutoACAction(@"chạm nút PiP Short: mã %@", vid.length ? vid : @"(không nhận diện được)");
    if (vid.length == 0) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Chưa nhận diện được video"), AutoACT(@"Chờ video phát vài giây rồi thử lại"), 2.4);
        return;
    }
    gShortsLastID = [vid copy];
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [[AutoACPiP shared] toggleForShortsID:vid time:AutoACShortsPlayerTime(host) host:host];
}
static void AutoACShortsLoopTapped(void) {
    NSInteger mode = (AutoACShortsMode() + 1) % 3;
    AutoACAction(@"chạm nút chế độ Short: → %ld (0 lặp · 1 tự cuộn · 2 không cuộn)", (long)mode);
    [kPrefs setInteger:mode forKey:kShortsModeKey];
    [kPrefs setBool:(mode == AutoACShortsModeLoop) forKey:kShortsLoopKey];   // giữ đồng bộ với phần mã cũ chỉ đọc cờ lặp
    AutoACRefreshShortsToggles();
    [[UIImpactFeedbackGenerator new] impactOccurred];
    if (mode == AutoACShortsModeLoop) AutoACShowHub(@"repeat.1", UIColor.systemGreenColor, AutoACT(@"Lặp Short"), AutoACT(@"Bật"), 1.2);
    else if (mode == AutoACShortsModeScroll) AutoACShowHub(@"arrow.up.and.down.circle.fill", UIColor.systemTealColor, AutoACT(@"Tự cuộn Short"), AutoACT(@"Bật"), 1.2);
    else AutoACShowHub(@"stop.circle.fill", UIColor.systemOrangeColor, AutoACT(@"Không cuộn Short"), AutoACT(@"Bật"), 1.2);
}

// Nhịp kiểm tra nhẹ: layoutSubviews không phải lúc nào cũng chạy sau khi cuộn sang Short mới,
// nên nút có thể còn dính ở lớp Short cũ hoặc mất khi lớp đó bị tái sử dụng
static void AutoACShortsButtonTick(void) {
    if (CACurrentMediaTime() - gShortsOnScreenAt > 8.0) { [gShortsTimer invalidate]; gShortsTimer = nil; return; }
    UIView *best = nil; CGFloat bestOff = CGFLOAT_MAX;
    for (UIView *h in gShortsHosts.allObjects) {
        UIWindow *w = h.window;
        if (!w || !AutoACHostIsOnScreen(h, w)) {
            continue;
        }
        CGFloat off = AutoACHostOffset(h, w);
        if (off < bestOff) { best = h; bestOff = off; }
    }
    if (best) AutoACEnsureShortsButton(best);
}

static void AutoACEnsureShortsButton(UIView *host) {
    if (!host) return;
    if (!gShortsHosts) gShortsHosts = [NSHashTable weakObjectsHashTable];
    [gShortsHosts addObject:host];
    if (!gShortsTimer) {
        gShortsTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;   // app ở nền: không cần bố trí nút
            AutoACShortsButtonTick();
        }];
        gShortsTimer.tolerance = 0.3;   // cho iOS gộp nhịp với các bộ đếm khác: ít đánh thức CPU hơn
    }
    UIWindow *w = host.window;   // nút tải trong Shorts luôn bật
    if (w && AutoACHostIsOnScreen(host, w)) {
        NSDate *last = objc_getAssociatedObject(host, &kAutoACSaveScanKey);
        if (!last || -last.timeIntervalSinceNow > 3.0) {   // quét nhẹ, tối đa mỗi 3 giây
            objc_setAssociatedObject(host, &kAutoACSaveScanKey, [NSDate date], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSMutableArray<NSNumber *> *xs = [NSMutableArray array];
            CGFloat top = CGFLOAT_MAX;
            AutoACScanShortsColumn(host, w, 0, xs, &top);
            { CGFloat bx = 0, bb = 0; AutoACFindMoreButton(w, w, 0, &bx, &bb); if (bb > 0) gMoreBottomY = bb; }
            if (xs.count >= 1) {
                CGFloat sum = 0;
                for (NSNumber *x in xs) sum += x.doubleValue;
                gColCenterX = sum / xs.count;
                gColTopY = top;
                gColStamp = CACurrentMediaTime();
            }
        }
    }
    if (!w || !AutoACHostIsOnScreen(host, w)) return;
    gShortsOnScreenAt = CACurrentMediaTime();
    if (!gShortsButton) AutoACTrace("create shorts button");
    if (!gShortsButton) gShortsButton = AutoACMakeFloatingButton(@"acg.download", 17, ^{ AutoACShortsTapped(); });
    if (!gShortsLoopButton) gShortsLoopButton = AutoACMakeFloatingButton(@"acg.mode.scroll", 17, ^{ AutoACShortsLoopTapped(); });
    if (!gShortsPiPButton) gShortsPiPButton = AutoACMakeFloatingButton(@"acg.pip", 17, ^{ AutoACShortsPiPTapped(); });
    BOOL showPiP = [kPrefs boolForKey:kPlayerPiPKey];   // cùng công tắc với nút PiP của trình phát
    UIView *current = gShortsButton.superview;
    if (current != host) {
        // Lớp cũ vẫn còn trên màn hình nhưng lớp mới gần giữa hơn (đang chuyển Short): chuyển nút sang lớp mới
        if (current && current.window == w && AutoACHostIsOnScreen(current, w) &&
            AutoACHostOffset(current, w) <= AutoACHostOffset(host, w) + 1.0) return;
        [host addSubview:gShortsButton];
    }
    if (gShortsLoopButton.superview != host) [host addSubview:gShortsLoopButton];
    if (showPiP && gShortsPiPButton.superview != host) [host addSubview:gShortsPiPButton];
    gShortsPiPButton.hidden = !showPiP;
    UIEdgeInsets safe = w.safeAreaInsets;
    // Chưa quét được cột nút: đặt ở mép phải, khoảng giữa màn hình (vùng cột nút), tránh dải chip và tiêu đề phía trên
    // Cùng cột với cột nút, dịch phải một chút; nằm dưới nút "…" khoảng 1,1 cm (≈ 70 điểm)
    CGFloat centerX = gColStamp > 0 ? gColCenterX : CGRectGetWidth(w.bounds) - safe.right - 52 + kFloatSize / 2;
    CGFloat moreBottom = gMoreBottomY > 0 ? gMoreBottomY : safe.top + 44;
    CGFloat y = moreBottom + 70;   // 96 trừ khoảng 26 điểm (≈ 0,4 cm) dịch lên
    NSUInteger stackCount = showPiP ? 3 : 2;   // tải xuống, lặp Short, PiP (nếu bật) (nút Làm sạch đã bỏ, còn cử chỉ chụm)
    if (gColStamp > 0) y = MIN(y, gColTopY - 4 - (kFloatSize * stackCount + 6.0 * (stackCount - 1)));   // ba nút xếp dọc (tải xuống, lặp, làm sạch), không đè lên nút tim
    if (gMoreBottomY > 0) y = MAX(y, gMoreBottomY + 8.0);   // không bao giờ đè lên nút "…" gốc
    CGFloat maxX = CGRectGetWidth(w.bounds) - safe.right - 4 - kFloatSize;
    CGPoint target = CGPointMake(MIN(centerX - kFloatSize / 2, maxX), y);   // tâm nút trùng đúng tâm cột icon gốc của YouTube (thẳng hàng dọc)
    CGPoint p = [host convertPoint:target fromView:w];
    NSArray<UIButton *> *stack = showPiP ? @[gShortsButton, gShortsLoopButton, gShortsPiPButton] : @[gShortsButton, gShortsLoopButton];   // từ trên xuống: tải xuống, lặp Short, làm sạch
    for (NSUInteger i = 0; i < stack.count; i++) {
        UIButton *b = stack[i];
        CGRect frame = CGRectMake(round(p.x), round(p.y + i * (kFloatSize + 6.0)), kFloatSize, kFloatSize);
        if (!CGRectEqualToRect(b.frame, frame)) b.frame = frame;
        // Icon gốc của YouTube nhìn khoảng 22 điểm; vòng của nút AutoAC là 26 điểm nên thu nhẹ để ngang cỡ (vùng chạm vẫn 32)
        if (CGAffineTransformIsIdentity(b.imageView.transform)) b.imageView.transform = CGAffineTransformMakeScale(0.88, 0.88);
        b.hidden = NO;
        if (host.subviews.lastObject != b) [host bringSubviewToFront:b];
    }
    AutoACRefreshShortsToggles();
}

void AutoACRelayoutPlayerButton(void) {
    BOOL on = [kPrefs boolForKey:kPlayerButtonKey];
    for (UIView *v in gDLOverlays.allObjects) v.hidden = !on;
    if (on) AutoACRescanDownloadOverlays(YES);   // bật lại: gắn ngay cho các nút gốc đang hiện mà chưa có nút phủ
}

// Các lớp điều khiển trình phát đang sống: đổi công tắc icon tải thì bố trí lại ngay, không cần mở lại app
static NSHashTable<UIView *> *gControlsOverlays = nil;
NSHashTable<UIView *> *gBottomBars = nil;   // thanh điều khiển phía dưới (hàng Overlay dưới)
void AutoACRelayoutPlayerTools(void) {
    for (UIView *v in gControlsOverlays.allObjects) [v setNeedsLayout];
    for (UIView *v in gBottomBars.allObjects) [v setNeedsLayout];
}
static const void *kAutoACTransportBaseKey = &kAutoACTransportBaseKey;
// Trạng thái "đang phát" dự đoán ngay sau khi chạm nút Phát / Dừng: nút gốc của YouTube chỉ đổi nhãn sau khi trình phát xử lý xong (trễ),
// nên biểu tượng đổi theo dự đoán trong ~0,6 giây đầu, sau đó luôn lấy trạng thái thật.
CFTimeInterval gLastTimeTickAt = 0;   // lần cuối trình phát báo thời gian phát đổi (dừng báo = đang tải / hết mạng)
static int gPlayPauseGuess = -1;
static CFTimeInterval gPlayPauseGuessUntil = 0;

static UIView *AutoACOverlayIvarView(id owner, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(owner), name);
    if (!iv) return nil;
    id v = object_getIvar(owner, iv);
    return [v isKindOfClass:UIView.class] ? v : nil;
}

// ident: prev / playpause / next. outGlass: lớp kính gốc đi kèm (nếu có) để ẩn cùng
static UIView *AutoACNativeTransport(UIView *overlay, NSString *ident, NSMutableArray<UIView *> *glassOut) {
    UIView *nativeView = nil;
    if ([ident isEqualToString:@"prev"]) {
        nativeView = AutoACOverlayIvarView(overlay, "_previousButtonView") ?: AutoACGetter(overlay, @"previousButton");
        UIView *g = AutoACOverlayIvarView(overlay, "_previousButtonViewFrostedGlassView"); if (g) [glassOut addObject:g];
    } else if ([ident isEqualToString:@"next"]) {
        nativeView = AutoACOverlayIvarView(overlay, "_nextButtonView") ?: AutoACGetter(overlay, @"nextButton");
        UIView *g = AutoACOverlayIvarView(overlay, "_nextButtonViewFrostedGlassView"); if (g) [glassOut addObject:g];
    } else {
        nativeView = AutoACGetter(overlay, @"playPauseButton") ?: AutoACOverlayIvarView(overlay, "_playPauseButton");
        for (NSString *n in @[@"_playPauseButtonFrostedGlassView", @"_playPauseButtonViewFrostedGlassView", @"_playPauseFrostedGlassView"]) {
            UIView *g = AutoACOverlayIvarView(overlay, n.UTF8String); if (g) [glassOut addObject:g];
        }
    }
    return [nativeView isKindOfClass:UIView.class] ? nativeView : nil;
}

// YouTube bật lại nút ⏮️ ⏭️ mỗi khi trạng thái phát / tạm dừng đổi, nên chặn ngay ở setHidden: của lớp view đó (chỉ với view đã bị AutoAC ẩn, mọi view khác đi đường cũ)
static void AutoACGuardHiddenClass(UIView *v) {
    static NSMutableSet<NSString *> *done;
    if (!done) done = [NSMutableSet set];
    NSString *name = NSStringFromClass(v.class);
    if ([done containsObject:name]) return;
    [done addObject:name];
    AutoACHook(name, @"setHidden:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_, BOOL hidden) {
            if (!hidden && objc_getAssociatedObject(self_, kAutoACTransportBaseKey) != nil) hidden = YES;
            if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, hidden);
        };
    });
}

static void AutoACSetNativeHidden(UIView *v, BOOL hidden) {
    if (!v) return;
    NSNumber *base = objc_getAssociatedObject(v, kAutoACTransportBaseKey);
    if (hidden) {
        if (!base) objc_setAssociatedObject(v, kAutoACTransportBaseKey, @(v.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        AutoACGuardHiddenClass(v);
        if (!v.hidden) v.hidden = YES;
        if (v.alpha > 0.01) v.alpha = 0.0;   // YouTube cũng chạy hiệu ứng mờ dần: ép luôn độ mờ
    } else if (base) {
        objc_setAssociatedObject(v, kAutoACTransportBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // gỡ cờ trước, rồi mới trả trạng thái
        v.hidden = base.boolValue;
        v.alpha = 1.0;
    }
}

// Ẩn nút gốc nào đã được xếp xuống Overlay, hiện lại nút nào không còn xếp. Chạy ở layoutSubviews và nhịp 10 lần/giây vì YouTube tự bật lại nút.
static void AutoACApplyNativeTransport(UIView *overlay) {
    BOOL roomy = CGRectGetWidth(overlay.bounds) >= 200;
    for (NSDictionary *c in AutoACOverlayCatalog()) {
        NSString *ident = c[@"id"];
        if (!([ident isEqualToString:@"prev"] || [ident isEqualToString:@"playpause"] || [ident isEqualToString:@"next"])) continue;
        BOOL moved = roomy && [kPrefs boolForKey:c[@"key"]];
        NSMutableArray<UIView *> *glass = [NSMutableArray array];
        UIView *native = AutoACNativeTransport(overlay, ident, glass);
        AutoACSetNativeHidden(native, moved);
        for (UIView *g in glass) AutoACSetNativeHidden(g, moved);
    }
}

static UIControl *AutoACFirstControl(UIView *v, int depth) {
    if ([v isKindOfClass:UIControl.class]) return (UIControl *)v;
    if (depth <= 0) return nil;
    for (UIView *sub in v.subviews) { UIControl *c = AutoACFirstControl(sub, depth - 1); if (c) return c; }
    return nil;
}

static UIView *AutoACTransportOverlay(void) {
    for (UIView *o in gControlsOverlays.allObjects) if (o.window) return o;
    return nil;
}

// Chuyển lệnh chạm sang nút gốc (đang ẩn vẫn nhận được lệnh)
static void AutoACTransportTap(NSString *ident) {
    UIView *overlay = AutoACTransportOverlay();
    UIControl *c = overlay ? AutoACFirstControl(AutoACNativeTransport(overlay, ident, [NSMutableArray array]), 2) : nil;
    if (!c) { AutoACEvent(AutoACT(@"nút %@ gốc: không tìm thấy"), ident); return; }
    if (!c.enabled) return;   // không có bài trước / sau
    [c sendActionsForControlEvents:UIControlEventTouchUpInside];
}

// Đang phát hay không, đọc từ nhãn trợ năng của nút phát gốc ("Pause"/"Tạm dừng" = đang phát)
static BOOL AutoACTransportPlaying(void) {
    UIView *overlay = AutoACTransportOverlay();
    UIControl *c = overlay ? AutoACFirstControl(AutoACNativeTransport(overlay, @"playpause", [NSMutableArray array]), 2) : nil;
    NSString *label = (c.accessibilityLabel ?: @"").lowercaseString;
    if ([label containsString:@"pause"] || [label containsString:@"tạm dừng"] || [label containsString:@"pausar"]) return YES;
    return NO;
}

// ── Chọn tốc độ kiểu bánh xe số (nhỏ gọn) ──
// ── PiP thủ công cho Shorts: đọc giờ phát và tạm dừng đúng Short từ chuỗi responder của lớp Short ──
static NSArray<id> *AutoACShortsPlayerCandidates(UIView *host) {
    NSMutableArray *out = [NSMutableArray array];
    NSInteger depth = 0;
    for (UIResponder *r = host; r && depth < 18; r = r.nextResponder, depth++) {
        [out addObject:r];
        for (NSString *name in @[@"player", @"playerViewController", @"activePlayerViewController", @"singleVideoController"]) {
            id p = AutoACObj(r, @[name]);
            if (p && p != r && ![out containsObject:p]) [out addObject:p];
        }
    }
    return out;
}
static double AutoACShortsPlayerTime(UIView *host) {
    for (id c in AutoACShortsPlayerCandidates(host)) {
        double t = AutoACPlayerDouble(c, @[@"currentVideoMediaTime", @"currentVideoTime"]);
        if (t > 0.05) return t;
    }
    return 0;
}
static BOOL AutoACPauseShortFrom(UIView *host) {
    for (id c in AutoACShortsPlayerCandidates(host)) {
        for (NSString *name in @[@"pauseVideo", @"pausePlayback", @"pause"]) {
            SEL sel = NSSelectorFromString(name);
            Method m = class_getInstanceMethod([c class], sel);
            if (m && method_getNumberOfArguments(m) == 2) { ((void (*)(id, SEL))objc_msgSend)(c, sel); return YES; }
        }
    }
    return NO;
}
BOOL gAutoACOwnPiPStarting = NO;   // PiP do người dùng bấm nút AutoACPiP: không bị bộ chặn PiP Short chặn
@implementation AutoACPiP
+ (instancetype)shared { static AutoACPiP *i; static dispatch_once_t o; dispatch_once(&o, ^{ i = [AutoACPiP new]; }); return i; }
// Pre-fetch URL stream khi video bắt đầu phát (background, QOS_CLASS_UTILITY) để bấm PiP là dùng ngay
- (void)prepareForVideo:(NSString *)videoID {
    if (!videoID.length || [videoID isEqualToString:self.preparedVideoID]) return;
    self.preparedURL = nil;
    self.preparedVideoID = videoID;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSDictionary *json = AutoACFetchPlayer(videoID, AutoACFetchVisitor());
        NSDictionary *streaming = [json[@"streamingData"] isKindOfClass:NSDictionary.class] ? json[@"streamingData"] : nil;
        NSURL *url = nil;
        NSInteger bestHeight = -1;
        for (NSDictionary *f in streaming[@"formats"]) {
            NSString *u = f[@"url"];
            if (![u isKindOfClass:NSString.class] || ![[f[@"mimeType"] description] containsString:@"video/mp4"]) continue;
            if ([f[@"height"] integerValue] > bestHeight) { bestHeight = [f[@"height"] integerValue]; url = [NSURL URLWithString:u]; }
        }
        if (!url && [streaming[@"hlsManifestUrl"] isKindOfClass:NSString.class]) url = [NSURL URLWithString:streaming[@"hlsManifestUrl"]];
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([videoID isEqualToString:self.preparedVideoID] && url) {
                self.preparedURL = url;
                [self prewarmWithURL:url videoID:videoID];   // dựng sẵn bộ phát PiP: bấm nút là vào ngay
            }
        });
    });
}
- (void)callOnYouTube:(NSArray<NSString *> *)names {
    if (self.forcedVideoID.length > 0) {   // PiP của Short: tạm dừng đúng Short đó; không bao giờ "phát lại" nhầm video thường qua gPlayerVC
        if ([names containsObject:@"pause"] && !AutoACPauseShortFrom(self.shortsHost)) AutoACLog(@"overlay", @"PiP Short: không tìm thấy hàm tạm dừng của Short (có thể nghe tiếng chồng)");
        return;
    }
    for (NSString *name in names) {
        SEL sel = NSSelectorFromString(name);
        if ([gPlayerVC respondsToSelector:sel]) { ((void (*)(id, SEL))objc_msgSend)(gPlayerVC, sel); return; }
    }
}
- (void)cleanup {
    [self.player pause];
    [self.host removeFromSuperview];
    self.host = nil; self.layer = nil; self.player = nil; self.controller = nil; self.busy = NO; self.warmURL = nil;
    self.lastTime = 0;
}
- (double)currentSeconds {
    double s = CMTimeGetSeconds(self.player.currentTime);
    return (isfinite(s) && s > 0) ? s : 0;
}
// YouTube vừa phát một video (video mới hoặc tiếp tục phát): đóng PiP để không phát hai video cùng lúc
- (void)stopForYouTube {
    if (!self.controller && !self.busy) return;
    if (self.warmURL && !self.busy && !self.controller.isPictureInPictureActive) return;   // chỉ là bộ phát dựng sẵn, chưa phát gì: giữ lại
    if (CACurrentMediaTime() - self.startedAt < 2.0) return;   // vừa mở PiP: bỏ qua nhịp cuối của chính trình phát đang bị tạm dừng
    if (self.controller.isPictureInPictureActive) [self.controller stopPictureInPicture];
    [self cleanup];
}
- (void)toggle {
    if (!self.controller.isPictureInPictureActive) { self.forcedVideoID = nil; self.shortsHost = nil; }   // PiP của video thường
    [self toggleInternal];
}
- (void)toggleForShortsID:(NSString *)videoID time:(double)time host:(UIView *)host {
    if (!self.controller.isPictureInPictureActive) { self.forcedVideoID = videoID; self.forcedTime = time; self.shortsHost = host; }
    [self toggleInternal];
}
- (void)toggleInternal {
    if (self.controller.isPictureInPictureActive) { [self.controller stopPictureInPicture]; return; }
    if (self.busy) return;
    if (![AVPictureInPictureController isPictureInPictureSupported]) {
        AutoACShowHub(@"pip.exit", UIColor.systemOrangeColor, AutoACT(@"Thiết bị không hỗ trợ PiP"), @"", 2.2);
        return;
    }
    NSString *videoID = self.forcedVideoID.length > 0 ? self.forcedVideoID : AutoACCurrentVideoID();
    if (videoID.length == 0) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2); return; }
    self.busy = YES;
    self.startedAt = CACurrentMediaTime();
    double time = self.forcedVideoID.length > 0 ? self.forcedTime : AutoACPlayerDouble(gPlayerVC, @[@"currentVideoMediaTime", @"currentVideoTime"]);
    // Nếu đã pre-fetch URL cho video này → dùng ngay, không cần chờ fetch lại (loại bỏ delay 1–3 giây)
    NSURL *cached = [videoID isEqualToString:self.preparedVideoID] ? self.preparedURL : nil;
    if (cached) {
        [self callOnYouTube:@[@"pause", @"suspendPlayback"]];
        [self launchPiPWithURL:cached time:time];
        return;
    }
    // Fallback: fetch URL (slow path khi pre-fetch chưa xong hoặc video đổi)
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *json = AutoACFetchPlayer(videoID, AutoACFetchVisitor());
        NSDictionary *streaming = [json[@"streamingData"] isKindOfClass:NSDictionary.class] ? json[@"streamingData"] : nil;
        NSURL *url = nil;
        NSInteger bestHeight = -1;
        for (NSDictionary *f in streaming[@"formats"]) {   // luồng đã gộp tiếng + hình
            NSString *u = f[@"url"];
            if (![u isKindOfClass:NSString.class] || ![[f[@"mimeType"] description] containsString:@"video/mp4"]) continue;
            if ([f[@"height"] integerValue] > bestHeight) { bestHeight = [f[@"height"] integerValue]; url = [NSURL URLWithString:u]; }
        }
        if (!url && [streaming[@"hlsManifestUrl"] isKindOfClass:NSString.class]) url = [NSURL URLWithString:streaming[@"hlsManifestUrl"]];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!url) {
                self.busy = NO;
                AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Video này không mở được PiP"), @"", 2.6);
                return;
            }
            [self callOnYouTube:@[@"pause", @"suspendPlayback"]];
            [self launchPiPWithURL:url time:time];
        });
    });
}
- (void)launchPiPWithURL:(NSURL *)url time:(double)time {
    // Dùng lại bộ phát đã dựng sẵn (prewarm) nếu đúng URL: controller đã "possible" nên bấm là vào PiP ngay
    if (!(self.player && self.controller && [self.warmURL isEqual:url])) {
        [self cleanup];
        [self buildPlayerWithURL:url];
    }
    self.warmURL = nil;
    [self seekThenStart:time];
}
- (void)buildPlayerWithURL:(NSURL *)url {
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    item.preferredForwardBufferDuration = 3.0;       // chỉ cần đệm ít để vào PiP sớm
    self.player = [AVPlayer playerWithPlayerItem:item];
    self.player.automaticallyWaitsToMinimizeStalling = NO;
    self.player.allowsExternalPlayback = YES;
    self.host = [[UIView alloc] initWithFrame:CGRectMake(-1000, -1000, 400, 300)];
    self.layer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.layer.frame = self.host.bounds;
    [self.host.layer addSublayer:self.layer];
    [AutoACKeyWindow() addSubview:self.host];
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    self.controller = [[AVPictureInPictureController alloc] initWithPlayerLayer:self.layer];
    self.controller.delegate = self;
    if (@available(iOS 14.2, *)) { if ([self.controller respondsToSelector:@selector(setCanStartPictureInPictureAutomaticallyFromInline:)]) self.controller.canStartPictureInPictureAutomaticallyFromInline = NO; }   // bộ phát dựng sẵn không được tự vào PiP khi thoát app
}
// Dựng sẵn bộ phát ngay khi biết URL (đang tạm dừng, chưa tiếng) để lúc bấm nút không phải chờ tải/khởi tạo
- (void)prewarmWithURL:(NSURL *)url videoID:(NSString *)videoID {
    if (self.controller.isPictureInPictureActive || self.busy) return;
    if (![videoID isEqualToString:AutoACCurrentVideoID()]) return;
    [self cleanup];
    [self buildPlayerWithURL:url];
    self.warmURL = url;
    [self.player pause];
}
- (void)seekThenStart:(double)time {
    __weak AutoACPiP *weakSelf = self;
    void (^go)(void) = ^{ [weakSelf tryStart:120]; };   // 120 × 0,1 s: thử liên tục nhưng không chờ trễ nửa giây như trước
    if (time > 0) {
        CMTime tol = CMTimeMakeWithSeconds(1.0, 600);   // dung sai 1 giây: tua theo khung chính, nhanh hơn nhiều so với tua chính xác từng khung
        [self.player seekToTime:CMTimeMakeWithSeconds(time, 600) toleranceBefore:tol toleranceAfter:tol completionHandler:^(BOOL finished) {
            dispatch_async(dispatch_get_main_queue(), go);
        }];
    } else {
        go();
    }
}
- (void)tryStart:(NSInteger)attempts {
    if (!self.controller) return;
    if (self.controller.isPictureInPicturePossible) {
        [self.player play];
        gAutoACOwnPiPStarting = YES;
        [self.controller startPictureInPicture];
        gAutoACOwnPiPStarting = NO;
        return;
    }
    if (attempts <= 0) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không bật được PiP"), @"", 2.6);
        [self cleanup];
        [self callOnYouTube:@[@"play", @"resumePlayback"]];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self tryStart:attempts - 1]; });
}
- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)c { self.busy = NO; }
- (void)pictureInPictureController:(AVPictureInPictureController *)c failedToStartPictureInPictureWithError:(NSError *)error {
    AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không bật được PiP"), error.localizedDescription ?: @"", 2.8);
    [self cleanup];
    [self callOnYouTube:@[@"play", @"resumePlayback"]];
}
- (void)pictureInPictureControllerWillStopPictureInPicture:(AVPictureInPictureController *)c {
    double s = [self currentSeconds];
    if (s > 0) self.lastTime = s;
}
- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)c {
    BOOL wasOurs = self.controller != nil;   // đã bị stopForYouTube dọn trước đó thì không bật lại trình phát
    double at = [self currentSeconds];
    if (at <= 0) at = self.lastTime;
    [self cleanup];
    if (!wasOurs) return;
    if (self.forcedVideoID.length > 0) { self.forcedVideoID = nil; self.shortsHost = nil; return; }   // PiP của Short: không tua / phát lại trình phát video thường
    // Trình phát YouTube đã tạm dừng từ lúc mở PiP nên đang đứng ở thời điểm cũ: đưa nó tới chỗ PiP vừa phát rồi mới phát tiếp
    if (at > 0) AutoACSeekSeconds(gPlayerVC, at);
    [self callOnYouTube:@[@"play", @"resumePlayback"]];
    if (at > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            double now = AutoACPlayerDouble(gPlayerVC, @[@"currentVideoMediaTime", @"currentVideoTime"]);
            if (fabs(now - at) > 2.5) AutoACSeekSeconds(gPlayerVC, at);   // YouTube nạp lại chậm hơn lần tua đầu
        });
    }
}
@end
static __weak UIView *gSpeedBackdrop;
static __weak UIView *gSpeedCard;
static __weak UIView *gSpeedButton;

// Thu gọn bảng tốc độ về icon tốc độ rồi gỡ đi
static void AutoACCollapseSpeedPicker(void) {
    UIView *backdrop = gSpeedBackdrop, *card = gSpeedCard, *button = gSpeedButton;
    if (!backdrop) return;
    gSpeedBackdrop = nil;
    backdrop.userInteractionEnabled = NO;
    CGPoint target = card.center;
    if (button.window) target = [button.superview convertPoint:CGPointMake(CGRectGetMidX(button.frame), CGRectGetMidY(button.frame)) toView:backdrop];
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:1.0 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        card.center = target;
        card.transform = CGAffineTransformMakeScale(0.16, 0.16);
        card.alpha = 0;
    } completion:^(BOOL f) { [backdrop removeFromSuperview]; }];
}
@implementation AutoACSpeedSource
- (NSInteger)rowFor:(UIScrollView *)sv {
    NSInteger row = (NSInteger)llround(sv.contentOffset.y / kSpeedRow);
    return MAX(0, MIN(row, (NSInteger)self.labels.count - 1));
}
- (void)refresh:(UIScrollView *)sv {
    CGFloat pos = sv.contentOffset.y / kSpeedRow;
    for (NSUInteger i = 0; i < self.labels.count; i++) {
        CGFloat d = fabs((CGFloat)i - pos);
        UILabel *l = self.labels[i];
        l.alpha = MAX(0.38, 1 - 0.32 * d);
        CGFloat sc = 1 - 0.05 * MIN(d, 2);
        l.transform = CGAffineTransformMakeScale(sc, sc);
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)sv {
    [self refresh:sv];
    if (!sv.isTracking && !sv.isDragging && !sv.isDecelerating) return;
    NSInteger row = [self rowFor:sv];
    if (row == self.lastRow) return;
    self.lastRow = row;
    self.changed = YES;
    if (self.onChange) self.onChange(row);
    BOOL accent = [self.accentRows containsIndex:(NSUInteger)row];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:accent ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight] impactOccurred];
}
- (void)scrollViewWillBeginDragging:(UIScrollView *)sv { self.token++; }
- (void)scrollViewWillEndDragging:(UIScrollView *)sv withVelocity:(CGPoint)v targetContentOffset:(inout CGPoint *)target {
    NSInteger row = (NSInteger)llround(target->y / kSpeedRow);
    row = MAX(0, MIN(row, (NSInteger)self.labels.count - 1));
    target->y = row * kSpeedRow;
}
- (void)releasedAfter:(NSTimeInterval)delay {   // thả tay: chờ một nhịp rồi tự thu gọn về icon
    NSUInteger t = ++self.token;
    __weak AutoACSpeedSource *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf && weakSelf.token == t) AutoACCollapseSpeedPicker();
    });
}
- (void)settle:(UIScrollView *)sv {   // chỉ áp dụng khi người dùng thật sự đổi hàng, thả tay ở đúng hàng ban đầu thì giữ nguyên
    if (!self.changed) return;
    self.changed = NO;
    if (self.onSettle) self.onSettle([self rowFor:sv]);
}
- (void)labelTapped:(UITapGestureRecognizer *)tap {   // chạm một hàng: cuộn tới hàng đó rồi áp dụng như khi dừng cuộn
    UIScrollView *sv = self.scroll;
    NSInteger row = tap.view.tag;
    if (!sv || !self.onSettle || row < 0 || row >= (NSInteger)self.labels.count) return;
    self.token++;
    self.lastRow = row;
    self.changed = YES;
    [sv setContentOffset:CGPointMake(0, row * kSpeedRow) animated:YES];
    __weak AutoACSpeedSource *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.28 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        AutoACSpeedSource *strong = weakSelf;
        if (strong && strong.scroll) { [strong settle:strong.scroll]; [strong releasedAfter:0.7]; }
    });
}
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(BOOL)decelerate { if (!decelerate) { [self settle:sv]; [self releasedAfter:0.7]; } }
- (void)scrollViewDidEndDecelerating:(UIScrollView *)sv { [self settle:sv]; [self releasedAfter:0.7]; }
@end

@implementation AutoACSpeedReset
+ (instancetype)shared { static AutoACSpeedReset *i; static dispatch_once_t o; dispatch_once(&o, ^{ i = [AutoACSpeedReset new]; }); return i; }
- (void)handle:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    AutoACApplyRate(gPlayerVC, 1.0, 0);
    [kPrefs setDouble:1.0 forKey:@"kAutoACLastPickedRate"];
    [[UIImpactFeedbackGenerator new] impactOccurred];
    AutoACShowHub(@"speedometer", UIColor.systemBlueColor, AutoACT(@"Tốc độ"), AutoACT(@"Mặc định"), 1.4);
}
@end

static AutoACSpeedSource *gSpeedSource;
static NSIndexSet *gWheelRedRows = nil;   // hàng chữ đỏ đậm của lần mở bánh xe kế tiếp (hẹn giờ: hàng End); AutoACShowWheel đọc rồi xoá
// Bánh xe số nhỏ gọn dùng chung (tốc độ, hẹn giờ ngủ): mở ra từ icon của nút, tự thu gọn khi thả tay
 void AutoACShowWheel(UIView *button, NSArray<NSString *> *texts, NSIndexSet *accentRows, NSInteger startRow,
                            void (^onChange)(NSInteger), void (^onSettle)(NSInteger)) {
    NSIndexSet *redRows = gWheelRedRows;
    gWheelRedRows = nil;
    UIWindow *window = button.window ?: AutoACKeyWindow();
    if (!window || texts.count == 0) return;
    if (gSpeedBackdrop) { AutoACCollapseSpeedPicker(); return; }
    gSpeedSource = [AutoACSpeedSource new];
    gSpeedSource.accentRows = accentRows;
    gSpeedSource.onChange = onChange;
    gSpeedSource.onSettle = onSettle;

    UIButton *backdrop = [UIButton buttonWithType:UIButtonTypeCustom];
    backdrop.frame = window.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.backgroundColor = UIColor.clearColor;
    [backdrop addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { AutoACCollapseSpeedPicker(); }]
       forControlEvents:UIControlEventTouchUpInside];

    CGPoint anchor = button ? [button.superview convertPoint:CGPointMake(CGRectGetMidX(button.frame), CGRectGetMidY(button.frame)) toView:window]
                            : CGPointMake(CGRectGetMaxX(window.bounds) - 60, 120);
    const CGFloat w = 84, h = 92;
    UIEdgeInsets safe = window.safeAreaInsets;
    // nổi sang bên trái icon, ngang tầm icon (không đặt phía dưới vì dễ sát mép màn hình)
    CGFloat x = anchor.x - 15 - 10 - w;
    if (x < 8 + safe.left) x = anchor.x + 15 + 10;
    CGFloat y = MIN(MAX(anchor.y - h / 2, safe.top + 8), CGRectGetHeight(window.bounds) - safe.bottom - h - 8);
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(x, y, w, h)];
    AutoACStyleShadow(card, 0.16, 10, CGSizeMake(0, 4));
    UIVisualEffectView *blur = AutoACMakeGlass(20);   // kính lỏng, bo cong hơn một chút
    blur.frame = card.bounds;
    [card addSubview:blur];

    CGFloat inset = (h - kSpeedRow) / 2;
    UIView *mark = [[UIView alloc] initWithFrame:CGRectMake(5, inset, w - 10, kSpeedRow)];
    mark.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.20];
    mark.layer.cornerRadius = kSpeedRow / 2;   // ô chọn bo tròn như viên thuốc
    mark.layer.borderWidth = 0.75;
    mark.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.32].CGColor;
    [blur.contentView addSubview:mark];

    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    scroll.showsVerticalScrollIndicator = NO;
    scroll.decelerationRate = UIScrollViewDecelerationRateFast;
    UIView *holder = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];   // mặt nạ phải đặt trên khung cố định, không đặt trên scroll (bounds của scroll dịch theo nội dung)
    scroll.contentSize = CGSizeMake(w, texts.count * kSpeedRow + 2 * inset);
    scroll.delegate = gSpeedSource;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    for (NSUInteger i = 0; i < texts.count; i++) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, inset + i * kSpeedRow, w, kSpeedRow)];
        l.textAlignment = NSTextAlignmentCenter;
        l.adjustsFontSizeToFitWidth = YES;
        l.minimumScaleFactor = 0.7;
        l.text = texts[i];
        if ([redRows containsIndex:i]) {   // hàng End của hẹn giờ: chữ đỏ đậm
            l.textColor = [UIColor colorWithRed:0.86 green:0.05 blue:0.09 alpha:1.0];
            l.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightHeavy];
        } else if ([accentRows containsIndex:i]) {   // hàng mặc định / tắt: cùng màu nhấn với thông báo tốc độ
            l.textColor = AutoACSpeedAccent();
            l.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        } else {
            l.textColor = UIColor.labelColor;
            l.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightSemibold];
        }
        if (onSettle) {   // bánh xe kiểu "chọn rồi áp dụng": cho chạm thẳng vào hàng
            l.userInteractionEnabled = YES;
            l.tag = (NSInteger)i;
            [l addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:gSpeedSource action:@selector(labelTapped:)]];
        }
        [scroll addSubview:l];
        [labels addObject:l];
    }
    gSpeedSource.labels = labels;
    gSpeedSource.scroll = scroll;
    [holder addSubview:scroll];
    [blur.contentView addSubview:holder];
    NSInteger row = MAX(0, MIN(startRow, (NSInteger)texts.count - 1));
    gSpeedSource.lastRow = row;
    scroll.contentOffset = CGPointMake(0, row * kSpeedRow);
    [gSpeedSource refresh:scroll];
    // mờ dần hai đầu cho mềm
    CAGradientLayer *fade = [CAGradientLayer layer];
    fade.frame = holder.bounds;
    fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    fade.locations = @[@0, @0.24, @0.76, @1];
    holder.layer.mask = fade;

    [backdrop addSubview:card];
    [window addSubview:backdrop];
    gSpeedBackdrop = backdrop; gSpeedCard = card; gSpeedButton = button;
    // mở ra từ icon
    card.center = anchor;
    card.transform = CGAffineTransformMakeScale(0.16, 0.16);
    card.alpha = 0;
    CGPoint finalCenter = CGPointMake(x + w / 2, y + h / 2);
    [UIView animateWithDuration:0.46 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0.55
                        options:UIViewAnimationOptionCurveEaseOut animations:^{
        card.center = finalCenter;
        card.transform = CGAffineTransformIdentity;
        card.alpha = 1;
    } completion:nil];
    // nếu không chạm vào bảng thì cũng tự thu gọn sau một lúc
    [gSpeedSource releasedAfter:2.5];
}

static void AutoACShowSpeedPicker(UIView *button) {
    NSArray<NSNumber *> *rates = @[@0.1, @0.25, @0.5, @0.75, @1.0, @1.25, @1.5, @2.0, @3.0];   // như YouTube gốc, thêm các mức chậm
    static NSNumberFormatter *fmt;
    if (!fmt) { fmt = [NSNumberFormatter new]; fmt.minimumFractionDigits = 1; fmt.maximumFractionDigits = 2; fmt.locale = NSLocale.currentLocale; }
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    NSMutableIndexSet *accent = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < rates.count; i++) {
        if (fabs(rates[i].doubleValue - 1.0) < 0.001) { [texts addObject:@"Default"]; [accent addIndex:i]; }
        else [texts addObject:[fmt stringFromNumber:rates[i]]];
    }
    double current = AutoACPlayerDouble(gPlayerVC, @[@"currentPlaybackRate", @"playbackRate", @"currentRate"]);
    double saved = [kPrefs doubleForKey:@"kAutoACLastPickedRate"];
    if (saved > 0) current = saved;   // ưu tiên mức đã chọn lần trước
    if (current <= 0) current = 1;
    NSInteger row = 0; double best = 1e9;
    for (NSUInteger i = 0; i < rates.count; i++) { double d = fabs(rates[i].doubleValue - current); if (d < best) { best = d; row = (NSInteger)i; } }
    AutoACShowWheel(button, texts, accent, row, ^(NSInteger r) {
        double picked = rates[r].doubleValue;
        AutoACApplyRate(gPlayerVC, picked, 0);
        [kPrefs setDouble:picked forKey:@"kAutoACLastPickedRate"];
    }, nil);
}

// Hẹn giờ ngủ: cùng bánh xe với tốc độ. Thứ tự End, Tắt, 5 min…; thời gian ghi "số + min" (min: tiếng Anh và tiếng Việt đều hiểu).
// Đặt hẹn giờ khi cuộn dừng hẳn, không đặt lại ở từng hàng đi ngang qua
static void AutoACShowSleepWheel(UIView *button) {
    NSArray<NSNumber *> *minutes = @[@(-1), @0, @5, @10, @15, @20, @30, @45, @60, @90, @120];   // -1 = End (hết video) ở trên cùng, 0 = tắt
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (NSNumber *m in minutes) {
        NSInteger v = m.integerValue;
        [texts addObject:v == 0 ? AutoACT(@"Tắt") : (v < 0 ? AutoACT(@"End") : [NSString stringWithFormat:@"%@ min", m])];
    }
    NSInteger start = 1;   // mặc định đứng ở Tắt
    if (gSleepAtEnd) start = 0;
    else if (gSleepEnd) {   // đang hẹn giờ: đặt bánh xe ở mức gần thời gian còn lại nhất
        double left = MAX(0, gSleepEnd.timeIntervalSinceNow) / 60.0, best = 1e9;
        for (NSInteger i = 2; i < (NSInteger)minutes.count; i++) { double d = fabs(minutes[(NSUInteger)i].doubleValue - left); if (d < best) { best = d; start = i; } }
    }
    NSMutableIndexSet *accent = [NSMutableIndexSet indexSetWithIndex:0];   // End và Tắt rung mạnh hơn; Tắt chữ xanh, End chữ đỏ đậm
    [accent addIndex:1];
    gWheelRedRows = [NSIndexSet indexSetWithIndex:0];
    AutoACShowWheel(button, texts, accent, start, nil, ^(NSInteger r) {
        NSInteger m = minutes[(NSUInteger)r].integerValue;
        if (m == 0 && !AutoACSleepActive()) return;   // chưa hẹn giờ mà chọn Tắt: không có gì để tắt
        AutoACSetSleepTimer(m);
    });
}

static NSString *gQualityPickedLabel = nil, *gQualityPickedVideo = nil;

static NSInteger AutoACQualityResolution(NSString *label) {
    NSScanner *scanner = [NSScanner scannerWithString:label ?: @""];
    NSInteger value = 0;
    return [scanner scanInteger:&value] ? value : 0;
}

static BOOL AutoACApplyQualityLabel(id video, NSString *label) {
    Class constraintClass = NSClassFromString(@"MLQuickMenuVideoQualitySettingFormatConstraint");
    SEL initializer = NSSelectorFromString(@"initWithVideoQualitySetting:formatSelectionReason:qualityLabel:");
    SEL setter = NSSelectorFromString(@"setVideoFormatConstraint:");
    if (!video || label.length == 0 || !constraintClass || ![video respondsToSelector:setter]) return NO;
    id allocated = [constraintClass alloc];
    if (![allocated respondsToSelector:initializer]) return NO;
    id constraint = ((id (*)(id, SEL, NSInteger, NSInteger, id))objc_msgSend)(allocated, initializer, 3, 2, label);
    if (!constraint) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(video, setter, constraint);
    return YES;
}

// Tên hiển thị theo độ phân giải, từ thấp đến cao:
// 144p LOWEST · 240p LOW · 360p SDL · 480p SDH · 720p HDL · 1080p HDH · 1440p 2K/QHD · 2160p 4K/UHD · 4320p 8K/FUHD
static NSString *AutoACQualityBaseName(NSInteger res) {
    if (res <= 144) return @"LOWEST";
    if (res <= 240) return @"LOW";
    if (res <= 360) return @"SDL";
    if (res <= 480) return @"SDH";
    if (res <= 720) return @"HDL";
    if (res <= 1080) return @"HDH";
    if (res <= 1440) return @"2K/QHD";
    if (res <= 2160) return @"4K/UHD";
    return @"8K/FUHD";
}

static NSArray<NSString *> *AutoACQualityNames(NSArray<NSString *> *labels) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSCountedSet *counts = [NSCountedSet set];
    for (NSString *label in labels) {
        NSInteger res = AutoACQualityResolution(label);
        NSString *base = res <= 0 ? label : AutoACQualityBaseName(res);
        NSInteger fps = 0;
        NSRange p = [label rangeOfString:@"p"];
        if (res > 0 && p.location != NSNotFound) [[NSScanner scannerWithString:[label substringFromIndex:NSMaxRange(p)]] scanInteger:&fps];
        NSMutableString *name = [base mutableCopy];
        if (fps > 30) [name appendFormat:@" %ld", (long)fps];
        if ([label rangeOfString:@"HDR" options:NSCaseInsensitiveSearch].location != NSNotFound) [name appendString:@" HDR"];
        if ([label rangeOfString:@"Premium" options:NSCaseInsensitiveSearch].location != NSNotFound) [name appendString:@" ★"];
        [names addObject:name];
        [counts addObject:name];
    }
    for (NSUInteger i = 0; i < names.count; i++) {   // độ phân giải lạ cùng rơi vào một tên (vd. 540p và 480p đều là SDH): thêm số để phân biệt
        if ([counts countForObject:names[i]] > 1) {
            NSInteger res = AutoACQualityResolution(labels[i]);
            if (res > 0) names[i] = [NSString stringWithFormat:@"%@ %ldp", names[i], (long)res];
        }
    }
    return names;
}

// Auto = bỏ ràng buộc định dạng để YouTube tự chọn chất lượng
static BOOL AutoACClearQualityConstraint(id video) {
    SEL setter = NSSelectorFromString(@"setVideoFormatConstraint:");
    if (!video || ![video respondsToSelector:setter]) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(video, setter, nil);
    return YES;
}

static void AutoACShowQualityPicker(UIView *button) {
    id video = AutoACObj(gPlayerVC, @[@"activeVideo"]);
    id formats = AutoACObj(video, @[@"selectableVideoFormats"]);
    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    if ([formats isKindOfClass:NSArray.class]) {
        for (id format in formats) {
            id label = AutoACObj(format, @[@"qualityLabel"]);
            if ([label isKindOfClass:NSString.class] && [(NSString *)label length] > 0 && ![labels containsObject:label]) [labels addObject:label];
        }
    }
    if (labels.count == 0) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Chưa có danh sách chất lượng"),
                      AutoACT(@"Hãy thử lại khi video đã phát"), 2.4);
        return;
    }
    [labels sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {   // cao ở trên, thấp ở dưới (4320p … 144p)
        NSInteger ra = AutoACQualityResolution(a), rb = AutoACQualityResolution(b);
        if (ra != rb) return ra > rb ? NSOrderedAscending : NSOrderedDescending;
        return [b compare:a options:NSNumericSearch];
    }];
    // Hàng đầu tiên là Auto (chuỗi rỗng); mặc định đứng ở Auto, hoặc ở mức đã chọn cho video này
    NSMutableArray<NSString *> *rows = [NSMutableArray arrayWithObject:@""];
    [rows addObjectsFromArray:labels];
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithObject:@"AUTO"];
    [names addObjectsFromArray:AutoACQualityNames(labels)];
    NSInteger start = 0;
    NSString *videoID = AutoACCurrentVideoID();
    if (gQualityPickedLabel.length > 0 && videoID && [gQualityPickedVideo isEqualToString:videoID]) {
        NSUInteger found = [rows indexOfObject:gQualityPickedLabel];
        if (found != NSNotFound) start = (NSInteger)found;
    }
    NSIndexSet *accent = [NSIndexSet indexSetWithIndex:(NSUInteger)start];   // hàng đang chọn luôn chữ xanh
    AutoACShowWheel(button, names, accent, start, nil, ^(NSInteger r) {   // chỉ áp dụng khi cuộn dừng hẳn
        if (r < 0 || r >= (NSInteger)rows.count) return;
        NSString *label = rows[(NSUInteger)r];
        id current = AutoACObj(gPlayerVC, @[@"activeVideo"]);
        BOOL applied = label.length == 0 ? AutoACClearQualityConstraint(current) : AutoACApplyQualityLabel(current, label);
        if (applied) {
            gQualityPickedLabel = label.length > 0 ? [label copy] : nil;
            gQualityPickedVideo = label.length > 0 ? [AutoACCurrentVideoID() copy] : nil;
            AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, names[(NSUInteger)r], AutoACT(@"Chất lượng"), 1.6);
        } else {
            AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không đổi được chất lượng"), @"", 2.2);
        }
    });
}

// ── Lặp video: lặp lại video đang xem. Chỉ áp dụng cho video hiện tại, chuyển sang video khác thì tự tắt ──
NSString *gLoopVideoID = nil;

static BOOL AutoACLoopActive(void) {
    NSString *current = AutoACCurrentVideoID();
    return gLoopVideoID.length > 0 && current.length > 0 && [gLoopVideoID isEqualToString:current];
}

static void AutoACToggleLoop(void) {
    NSString *current = AutoACCurrentVideoID();
    if (current.length == 0) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Chưa xác định được video"), @"", 2.2);
        return;
    }
    BOOL wasOn = AutoACLoopActive();
    gLoopVideoID = wasOn ? nil : [current copy];
    objc_setAssociatedObject(gPlayerVC, &kAutoACLoopArmedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AutoACRefreshSleepButton();   // cũng làm mới biểu tượng nút lặp
    AutoACShowHub(wasOn ? @"repeat" : @"repeat.1", wasOn ? UIColor.systemGrayColor : UIColor.systemGreenColor,
                  wasOn ? AutoACT(@"Đã tắt lặp video") : AutoACT(@"Đã bật lặp video"), @"", 1.6);
}

// ── Im lặng: tắt / bật tiếng video đang xem. Ưu tiên bộ điều khiển video của YouTube (setMuted:), không có thì chỉnh âm lượng hệ thống ──
static BOOL gMuteFlag = NO;                // trạng thái do nút này đặt (dùng khi không đọc được trạng thái thật)
static NSString *gMuteVideoID = nil;       // video đã bị im lặng: sang video khác thì cờ tự hết hiệu lực
static float gMuteSavedVolume = -1;        // âm lượng hệ thống trước khi im lặng (chỉ dùng cho đường dự phòng)

static id AutoACMuteTarget(void) {
    SEL set = NSSelectorFromString(@"setMuted:");
    id candidates[2] = {AutoACObj(gPlayerVC, @[@"activeVideo"]), gPlayerVC};
    for (int i = 0; i < 2; i++) if (candidates[i] && [candidates[i] respondsToSelector:set]) return candidates[i];
    return nil;
}

static void AutoACSetSystemVolume(float volume) {
    Class cls = NSClassFromString(@"MPVolumeView");
    UIWindow *window = AutoACKeyWindow();
    if (!cls || !window) return;
    UIView *vv = [[cls alloc] initWithFrame:CGRectMake(-3000, -3000, 10, 10)];
    [window addSubview:vv];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        for (UIView *sub in vv.subviews) {
            if (![sub isKindOfClass:UISlider.class]) continue;
            UISlider *slider = (UISlider *)sub;
            slider.value = volume;
            [slider sendActionsForControlEvents:UIControlEventValueChanged];
            break;
        }
        [vv removeFromSuperview];
    });
}

static BOOL AutoACMuteActive(void) {
    id target = AutoACMuteTarget();
    if (target) {
        for (NSString *name in @[@"isMuted", @"muted"]) {
            SEL getter = NSSelectorFromString(name);
            if ([target respondsToSelector:getter]) return ((BOOL (*)(id, SEL))objc_msgSend)(target, getter);
        }
    }
    NSString *current = AutoACCurrentVideoID();
    if (gMuteFlag && gMuteVideoID.length > 0 && current.length > 0 && ![gMuteVideoID isEqualToString:current]) gMuteFlag = NO;   // video khác: không còn im lặng
    return gMuteFlag;
}

static void AutoACToggleMute(void) {
    BOOL turnOn = !AutoACMuteActive();
    id target = AutoACMuteTarget();
    if (target) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(target, NSSelectorFromString(@"setMuted:"), turnOn);
    } else {
        float volume = AVAudioSession.sharedInstance.outputVolume;
        if (turnOn) { gMuteSavedVolume = volume; AutoACSetSystemVolume(0.0f); }
        else AutoACSetSystemVolume(gMuteSavedVolume >= 0.05f ? gMuteSavedVolume : 0.5f);
    }
    gMuteFlag = turnOn;
    gMuteVideoID = turnOn ? [AutoACCurrentVideoID() copy] : nil;
    AutoACEvent(@"Im lặng: %@ (%@)", turnOn ? AutoACT(@"VÀO") : AutoACT(@"RA"), target ? NSStringFromClass([target class]) : AutoACT(@"âm lượng hệ thống"));
    AutoACRefreshSleepButton();   // cũng làm mới biểu tượng nút im lặng
    AutoACShowHub(turnOn ? @"speaker.slash.fill" : @"speaker.wave.2.fill", turnOn ? UIColor.systemOrangeColor : UIColor.systemGreenColor,
                  turnOn ? AutoACT(@"Đã tắt tiếng") : AutoACT(@"Đã bật tiếng"), @"", 1.4);
}
// Gọi mỗi lần thời gian phát đổi: khi video còn ~1 giây thì hẹn giờ tua về đầu (trước khi YouTube kịp tự chuyển video)
 void AutoACLoopTick(id player) {
    if (gLoopVideoID.length == 0) return;
    NSString *current = AutoACCurrentVideoID();
    if (current.length == 0) return;
    if (![current isEqualToString:gLoopVideoID]) {   // đã sang video khác: tắt lặp
        gLoopVideoID = nil;
        AutoACRefreshSleepButton();
        return;
    }
    double duration = AutoACPlayerDouble(player, @[@"currentVideoTotalMediaTime", @"currentVideoTotalTime", @"currentVideoDuration", @"totalMediaTime"]);
    if (duration <= 3) return;
    double time = AutoACPlayerDouble(player, @[@"currentVideoMediaTime", @"currentVideoTime"]);
    if (time < duration * 0.5) {
        objc_setAssociatedObject(player, &kAutoACLoopArmedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    double rate = MAX(AutoACPlayerDouble(player, @[@"currentPlaybackRate", @"playbackRate", @"currentRate"]), 0.25);
    double remaining = duration - time;
    if (remaining > 1.4 * MAX(rate, 1.0)) return;
    if ([objc_getAssociatedObject(player, &kAutoACLoopArmedKey) boolValue]) return;
    objc_setAssociatedObject(player, &kAutoACLoopArmedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak id weakPlayer = player;
    NSString *videoID = [gLoopVideoID copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(remaining / rate - 0.15, 0.0) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id p = weakPlayer;
        if (!p || ![gLoopVideoID isEqualToString:videoID] || !AutoACLoopActive()) return;
        double now = AutoACPlayerDouble(p, @[@"currentVideoMediaTime", @"currentVideoTime"]);
        if (now > 0 && now < duration * 0.5) return;   // người xem đã tua lại
        AutoACSeekSeconds(p, 0);
        if ([p respondsToSelector:@selector(play)]) ((void (*)(id, SEL))objc_msgSend)(p, @selector(play));
    });
}

// ── Kính lỏng bọc TỔNG CẢ HÀNG: mỗi hàng nút (nút gốc hàng trên, hàng Overlay trên, hàng Overlay dưới, mỗi cột dọc) nằm trên MỘT viên kính dạng thuốc ──
static NSMutableDictionary<NSString *, UIVisualEffectView *> *gRowGlass;
static NSMutableSet<NSString *> *gRowGlassSeen;
static void AutoACRowGlassBegin(void) { gRowGlassSeen = [NSMutableSet set]; }
static NSMutableDictionary<NSString *, NSNumber *> *gRowGlassLastSeen;
static void AutoACRowGlassEnd(NSString *scope) {
    NSString *prefix = [scope stringByAppendingString:@"|"];
    if (!gRowGlassLastSeen) gRowGlassLastSeen = [NSMutableDictionary dictionary];
    CFTimeInterval now = CACurrentMediaTime();
    for (NSString *key in gRowGlass.allKeys) {
        if (![key hasPrefix:prefix]) continue;
        UIVisualEffectView *g = gRowGlass[key];
        BOOL seen = [gRowGlassSeen containsObject:key];
        if (seen) gRowGlassLastSeen[key] = @(now);
        // vắng mặt dưới 0,5 giây (một nhịp bố cục hụt, nút ẩn/hiện chớp nhoáng): giữ nguyên viên kính, không gỡ rồi dựng lại gây nhấp nháy
        BOOL grace = !seen && g.superview && now - gRowGlassLastSeen[key].doubleValue < 0.5;
        if (grace) continue;
        if (!seen || !g.superview) { [g removeFromSuperview]; [gRowGlass removeObjectForKey:key]; [gRowGlassLastSeen removeObjectForKey:key]; }
    }
}
static const void *kAutoACNativeMarkKey = &kAutoACNativeMarkKey;     // trên view kính của AutoAC
static void AutoACRowGlassPut(NSString *scope, NSString *name, UIView *host, NSArray<NSValue *> *rects, CGFloat alpha, UIView *below, BOOL vertical) {
    if (!AutoACGlassOn(kGlassTopKey) || rects.count == 0 || !host) return;
    if (!gRowGlass) gRowGlass = [NSMutableDictionary dictionary];
    CGRect u = CGRectNull;
    for (NSValue *v in rects) u = CGRectUnion(u, v.CGRectValue);
    CGFloat dx = 2.0, dy = 2.0;   // viên kính ôm sát hơn
    // đệm đồng tâm với đầu viên thuốc: icon luôn cách mép kính đều nhau ở cả 4 góc (đệm 2pt mọi phía)
    u = CGRectInset(u, -dx, -dy);
    if (CGRectIsNull(u) || CGRectIsInfinite(u) || !isfinite(u.origin.x) || !isfinite(u.origin.y) || !isfinite(u.size.width) || !isfinite(u.size.height)) return;
    u = CGRectMake(round(u.origin.x), round(u.origin.y), round(u.size.width), round(u.size.height));
    NSString *key = [NSString stringWithFormat:@"%@|%@|%p", scope, name, host];
    [gRowGlassSeen addObject:key];
    UIVisualEffectView *g = gRowGlass[key];
    if (!g) {
        // Dựng một viên kính iOS 26 tốn ~30–50ms; mở video dựng cả chục viên một lượt gây khựng 300–400ms (đo bằng bộ đo khựng).
        // Mỗi vòng lặp sự kiện chỉ dựng 1 viên, các viên còn lại dời sang vòng sau (kích bố cục lại để dựng tiếp). Lúc đó thanh điều khiển còn ẩn nên không thấy trễ.
        static BOOL budgetUsed, retryQueued;
        if (budgetUsed) {
            if (!retryQueued) {
                retryQueued = YES;
                __weak UIView *weakHost = host;
                dispatch_async(dispatch_get_main_queue(), ^{
                    retryQueued = NO;
                    int d = 0;
                    for (UIView *v = weakHost; v != nil && d < 8; v = v.superview, d++) [v setNeedsLayout];
                });
            }
            return;
        }
        budgetUsed = YES;
        dispatch_async(dispatch_get_main_queue(), ^{ budgetUsed = NO; });
        g = AutoACMakeGlassViewStyle(YES);
        AutoACLogDetail(@"kính", @"tạo dải kính overlay %@/%@ (%@)", scope, name, NSStringFromCGRect(u));
        g.userInteractionEnabled = NO;
        g.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;   // icon luôn trắng trên video nên kính luôn tối
        g.contentView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.30];
        objc_setAssociatedObject(g, kAutoACNativeMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // đánh dấu kính của AutoAC: bộ quét không nhầm là kính YouTube (nhầm thì kính giữ độ mờ cũ → ẩn chậm)
        gRowGlass[key] = g;
    }
    if (g.superview != host) { [g removeFromSuperview]; [host addSubview:g]; }
    if (below && below.superview == host) {
        NSUInteger gi = [host.subviews indexOfObject:g], bi = [host.subviews indexOfObject:below];
        if (gi != NSNotFound && gi > bi) [host insertSubview:g belowSubview:below];
    } else if (host.subviews.firstObject != g) {
        [host sendSubviewToBack:g];
    }
    AutoACShapeGlass(g, u);
    if (fabs(g.alpha - alpha) > 0.01) g.alpha = alpha;
    g.hidden = alpha < 0.01;
}
// Kính bọc một dãy nút của AutoAC (cùng một view cha); alpha lấy theo nút rõ nhất
static const void *kAutoACFSShiftKey = &kAutoACFSShiftKey;
static void AutoACRowGlassForButtons(NSString *scope, NSString *name, NSArray<UIButton *> *buttons, BOOL vertical) {
    UIView *host = nil, *below = nil;
    NSMutableArray<NSValue *> *rects = [NSMutableArray array];
    CGFloat alpha = 0;
    for (UIButton *b in buttons) {
        if (b.hidden || !b.superview) continue;
        if (!host) host = b.superview;
        if (b.superview != host) continue;
        [rects addObject:[NSValue valueWithCGRect:b.frame]];
        alpha = MAX(alpha, b.alpha);
        if (!below || [host.subviews indexOfObject:b] < [host.subviews indexOfObject:below]) below = b;
    }
    if (host) AutoACRowGlassPut(scope, name, host, rects, alpha, below, vertical);   // cột một nút cũng có viên kính chung: cùng kích cỡ với các khung khác
}

// Nền kính lỏng tròn sau icon của nút overlay (hàng trên và hàng dưới), theo công tắc "Kính lỏng"
static const void *kAutoACToolGlassKey = &kAutoACToolGlassKey;

static void AutoACApplyToolGlass(UIButton *b) {
    { CGFloat sc = (26.0 / 32.0) * AutoACToolSize() / 30.0; b.imageView.transform = CGAffineTransformMakeScale(sc, sc); }
    UIVisualEffectView *glass = objc_getAssociatedObject(b, kAutoACToolGlassKey);
    if (!AutoACGlassOn(kGlassTopKey)) {
        if (glass) {
            [glass removeFromSuperview];
            objc_setAssociatedObject(b, kAutoACToolGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            b.imageView.layer.shadowOpacity = 0.0f;
            b.layer.shadowOpacity = 0.55f;
        }
        // Không kính: mọi nút overlay (cả ⏮️ ⏯️ ⏭️) cùng một khung tròn có viền, đồng bộ với bảng Tuỳ chỉnh Overlay
        CGFloat side = MIN(CGRectGetWidth(b.bounds), CGRectGetHeight(b.bounds));
        b.layer.cornerRadius = side / 2;
        b.layer.borderWidth = 0.75;
        b.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.34].CGColor;
        b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
        return;
    }
    b.layer.borderWidth = 0.0;
    b.backgroundColor = UIColor.clearColor;
    if (!glass) {
        glass = AutoACMakeGlassViewStyle(YES);   // kính "trong": viền mỏng hơn kính thường, giống nút toàn màn hình của YouTube
        objc_setAssociatedObject(b, kAutoACToolGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;   // icon nút luôn trắng trên video nên kính luôn tối, không theo giao diện sáng/tối của app
    // Chỉ phủ đen rất nhẹ; độ rõ của icon nhờ bóng nhỏ riêng bên dưới
    glass.contentView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.30];
    b.imageView.alpha = 1.0;
    b.imageView.layer.shadowColor = UIColor.blackColor.CGColor;   // bóng nhẹ riêng cho icon (trước 0,6/1,6 làm viền trông dày)
    b.imageView.layer.shadowOpacity = 0.55f;
    b.imageView.layer.shadowRadius = 1.2f;
    b.imageView.layer.shadowOffset = CGSizeZero;
    if (glass.superview != b) [b insertSubview:glass atIndex:0];
    CGFloat side = MIN(CGRectGetWidth(b.bounds), CGRectGetHeight(b.bounds));   // kính phủ kín nút (nút = kPlayerToolSize = cỡ kính của bánh răng); luôn hình tròn thật
    AutoACShapeGlass(glass, CGRectMake(round((CGRectGetWidth(b.bounds) - side) * 0.5), round((CGRectGetHeight(b.bounds) - side) * 0.5), side, side));
    b.layer.shadowOpacity = 0.0f;   // đã có nền kính nên bỏ bóng của icon
}

// Nút nằm trong một hàng có kính bọc chung: bỏ kính riêng của nút, chỉ giữ bóng nhẹ cho icon
static void AutoACApplyRowToolStyle(UIButton *b) {
    { CGFloat sc = (26.0 / 32.0) * AutoACToolSize() / 30.0; b.imageView.transform = CGAffineTransformMakeScale(sc, sc); }
    if (!AutoACGlassOn(kGlassTopKey)) { AutoACApplyToolGlass(b); return; }
    UIVisualEffectView *glass = objc_getAssociatedObject(b, kAutoACToolGlassKey);
    if (glass) { [glass removeFromSuperview]; objc_setAssociatedObject(b, kAutoACToolGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    b.layer.borderWidth = 0.0;
    b.backgroundColor = UIColor.clearColor;
    b.imageView.alpha = 1.0;
    b.imageView.layer.shadowColor = UIColor.blackColor.CGColor;
    b.imageView.layer.shadowOpacity = 0.55f;
    b.imageView.layer.shadowRadius = 1.2f;
    b.imageView.layer.shadowOffset = CGSizeZero;
    b.layer.shadowOpacity = 0.0f;
}

// Tạo một nút công cụ từ mô tả của AutoACPlayerTools (dùng chung cho hàng trên và hàng dưới)
static UIButton *AutoACMakeToolButton(NSDictionary *tool) {
    NSString *title = tool[@"title"];
    void (^tap)(UIView *) = tool[@"tap"];
    __block __weak UIButton *weakButton = nil;
    UIButton *b = AutoACMakeFloatingButton(tool[@"symbol"], 17, ^{ AutoACAction(@"chạm nút Overlay: %@", title); tap(weakButton); });
    weakButton = b;
    b.accessibilityLabel = title;
    b.imageView.transform = CGAffineTransformMakeScale(kPlayerIconScale, kPlayerIconScale);   // ảnh chuẩn hoá 30pt thu về đúng cỡ icon chung của mọi nút Overlay
    if ([title isEqualToString:AutoACT(@"Tốc độ")]) {   // nhấn giữ biểu tượng: về tốc độ gốc
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[AutoACSpeedReset shared]
                                                                                         action:@selector(handle:)];
        lp.minimumPressDuration = 0.5;
        [b addGestureRecognizer:lp];
    }
    return b;
}


// ── Khoá màn hình: chặn mọi chạm lên trình phát (như mục "Khoá màn hình" của YouTube), chỉ còn nút mở khoá ở mép phải ──
// Trong lúc khoá cũng giữ màn hình luôn sáng, mở khoá thì trả lại giá trị cũ của idleTimerDisabled.
static const void *kAutoACBottomToolsKey = &kAutoACBottomToolsKey;
static void AutoACRefreshScreenLockButton(void);
static __weak AutoACLockShield *gLockShield = nil;
static __weak UIView *gLockTapSender = nil;   // nút Khoá màn hình trên Overlay vừa được bấm: nút mở khoá sẽ đứng đúng chỗ này
static BOOL AutoACScreenLockActive(void) { return gLockShield != nil && gLockShield.superview != nil; }
@implementation AutoACLockShield
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        // Nút mở khoá dựng bằng đúng hàm của các nút Overlay: cùng kích thước (kPlayerToolSize), cùng icon chuẩn hoá có vòng tròn, cùng kính
        __weak AutoACLockShield *weakSelf = self;
        _unlockButton = AutoACMakeFloatingButton(@"acg.unlock", 17, ^{ [weakSelf unlock]; });
        _unlockButton.imageView.transform = CGAffineTransformMakeScale(kPlayerIconScale, kPlayerIconScale);
        _unlockButton.accessibilityLabel = AutoACT(@"Mở khoá màn hình");
        _unlockButton.frame = CGRectMake(0, 0, kPlayerToolSize, kPlayerToolSize);
        AutoACApplyToolGlass(_unlockButton);
        _unlockButton.alpha = 0;
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragUnlock:)];   // kéo nút Mở khoá đi bất cứ đâu, giống các icon Overlay khác
        pan.maximumNumberOfTouches = 1;
        [_unlockButton addGestureRecognizer:pan];
        [self addSubview:_unlockButton];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(reveal)];
        [self addGestureRecognizer:tap];
    }
    return self;
}
// Chốt vị trí nút Khoá màn hình trên Overlay (tâm, theo toạ độ của tấm chắn). Gọi sau khi tấm chắn đã nằm trong cửa sổ.
- (void)captureAnchorFrom:(UIView *)v {
    if (!v.window || !self.window) return;
    CGPoint c = [v convertPoint:CGPointMake(CGRectGetMidX(v.bounds), CGRectGetMidY(v.bounds)) toView:self];
    if (!isfinite(c.x) || !isfinite(c.y)) return;
    self.anchorView = v;
    self.anchorCenter = c;
    self.anchorBoundsSize = self.bounds.size;
    self.hasAnchor = YES;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.draggingUnlock) return;   // đang kéo: không giành lại vị trí
    const CGFloat D = kPlayerToolSize;
    CGSize size = self.bounds.size;
    CGPoint c;
    NSDictionary *saved = [kPrefs dictionaryForKey:kLockBtnPosKey];
    double fx = [saved[@"x"] doubleValue], fy = [saved[@"y"] doubleValue];
    if (saved && isfinite(fx) && isfinite(fy) && size.width > 1 && size.height > 1) {
        c = CGPointMake(fx * size.width, fy * size.height);   // vị trí người dùng đã kéo (theo tỉ lệ nên xoay màn hình vẫn đúng chỗ)
    } else if (self.hasAnchor) {
        // Đứng yên ở chỗ nút khoá đã đứng. Chỉ tính lại khi khung đổi (xoay màn hình / đổi cỡ trình phát)
        if (!CGSizeEqualToSize(size, self.anchorBoundsSize)) {
            CGSize old = self.anchorBoundsSize;
            UIView *v = self.anchorView;
            if (v.window) [self captureAnchorFrom:v];
            if (!CGSizeEqualToSize(self.anchorBoundsSize, size) && old.width > 1 && old.height > 1) {   // không đọc lại được: co giãn theo tỉ lệ khung
                self.anchorCenter = CGPointMake(self.anchorCenter.x * size.width / old.width, self.anchorCenter.y * size.height / old.height);
                self.anchorBoundsSize = size;
            }
        }
        c = self.anchorCenter;
    } else {
        UIEdgeInsets ins = self.safeAreaInsets;   // không biết nút khoá nằm đâu: mép phải, giữa chiều cao như cũ
        c = CGPointMake(size.width - ins.right - D / 2.0 - 24, size.height / 2.0);
    }
    c.x = MIN(MAX(c.x, D / 2.0), MAX(size.width - D / 2.0, D / 2.0));   // không để nút văng ra ngoài khung
    c.y = MIN(MAX(c.y, D / 2.0), MAX(size.height - D / 2.0, D / 2.0));
    self.unlockButton.frame = CGRectMake(round(c.x - D / 2.0), round(c.y - D / 2.0), D, D);
    AutoACApplyToolGlass(self.unlockButton);
}
// Kéo nút Mở khoá tự do trong khung trình phát; thả ra thì nhớ vị trí (theo tỉ lệ khung) cho những lần khoá sau
- (void)dragUnlock:(UIPanGestureRecognizer *)g {
    const CGFloat D = kPlayerToolSize;
    CGSize size = self.bounds.size;
    UIEdgeInsets ins = self.safeAreaInsets;
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            self.draggingUnlock = YES;
            self.fadeToken++;   // huỷ lượt mờ dần đang chờ: nút ở yên trong lúc kéo
            self.unlockButton.alpha = 1;
            self.dragStartCenter = self.unlockButton.center;
            [[UIImpactFeedbackGenerator new] impactOccurred];
            [UIView animateWithDuration:0.15 animations:^{ self.unlockButton.transform = CGAffineTransformMakeScale(1.12, 1.12); }];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            CGPoint t = [g translationInView:self];
            CGFloat minX = ins.left + D / 2.0 + 4.0, maxX = size.width - ins.right - D / 2.0 - 4.0;
            CGFloat minY = ins.top + D / 2.0 + 4.0, maxY = size.height - ins.bottom - D / 2.0 - 4.0;
            CGPoint c = CGPointMake(self.dragStartCenter.x + t.x, self.dragStartCenter.y + t.y);
            c.x = MIN(MAX(c.x, minX), MAX(maxX, minX));
            c.y = MIN(MAX(c.y, minY), MAX(maxY, minY));
            self.unlockButton.center = c;
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            self.draggingUnlock = NO;
            CGPoint c = self.unlockButton.center;
            if (size.width > 1 && size.height > 1 && isfinite(c.x) && isfinite(c.y))
                [kPrefs setObject:@{@"x": @(c.x / size.width), @"y": @(c.y / size.height)} forKey:kLockBtnPosKey];
            [UIView animateWithDuration:0.15 animations:^{ self.unlockButton.transform = CGAffineTransformIdentity; }];
            [self setNeedsLayout];
            [self reveal];   // nút hiện thêm ~2,5 giây rồi mờ dần như thường
            break;
        }
        default: break;
    }
}
// chạm bất kỳ đâu: hiện nút mở khoá ~2,5 giây rồi mờ dần
- (void)reveal {
    NSInteger token = ++self.fadeToken;
    [UIView animateWithDuration:0.18 animations:^{ self.unlockButton.alpha = 1; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (token != self.fadeToken) return;
        [UIView animateWithDuration:0.3 animations:^{ self.unlockButton.alpha = 0; }];
    });
}
// chỉ nút mở khoá (khi đang hiện) nhận chạm riêng; còn lại tấm chắn nuốt hết để không chạm xuống YouTube
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.unlockButton.alpha > 0.3 && CGRectContainsPoint(CGRectInset(self.unlockButton.frame, -10, -10), point)) return self.unlockButton;
    return [super hitTest:point withEvent:event] ?: self;
}
- (void)hideControls {
    if (!self.hiddenSaved) self.hiddenSaved = [NSMapTable weakToStrongObjectsMapTable];
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    [all addObjectsFromArray:gControlsOverlays.allObjects];
    [all addObjectsFromArray:gBottomBars.allObjects];
    for (UIView *bar in gBottomBars.allObjects) {   // nút Overlay hàng dưới nằm trong host (peekableView khi toàn màn hình) chứ không phải con của bar: ẩn riêng, kẻo icon khoá vẫn hiện đè lên nút Mở khoá
        NSDictionary<NSString *, UIButton *> *tb = objc_getAssociatedObject(bar, kAutoACBottomToolsKey);
        [all addObjectsFromArray:tb.allValues];
    }
    for (UIView *v in all) {
        if (v == self || [self isDescendantOfView:v]) continue;   // không ẩn chính chỗ chứa tấm chắn
        if (![self.hiddenSaved objectForKey:v]) [self.hiddenSaved setObject:@(v.hidden) forKey:v];
        if (!v.hidden) v.hidden = YES;
    }
}
- (void)restoreControls {
    for (UIView *v in self.hiddenSaved.keyEnumerator.allObjects) v.hidden = [[self.hiddenSaved objectForKey:v] boolValue];
    [self.hiddenSaved removeAllObjects];
}
- (void)unlock {
    [self.watch invalidate]; self.watch = nil;
    [self restoreControls];
    [UIApplication sharedApplication].idleTimerDisabled = self.previousIdle;
    [self removeFromSuperview];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    AutoACRefreshScreenLockButton();
}
- (void)watchTick {
    if (!self.superview.window) { [self unlock]; return; }   // trình phát đã đóng: tự mở khoá để không kẹt màn hình
    if (self.superview.subviews.lastObject != self) [self.superview bringSubviewToFront:self];   // luôn nằm trên cùng
    [self hideControls];   // YouTube có thể hiện lại thanh điều khiển: ẩn lại
}
@end

static void AutoACScreenLockSet(BOOL on) {
    if (!on) { [gLockShield unlock]; return; }
    if (AutoACScreenLockActive()) return;
    UIView *host = nil;
    id vc = gPlayerVC;
    if ([vc respondsToSelector:@selector(view)]) host = ((UIViewController *)vc).view;
    if (!host.window) host = AutoACKeyWindow();   // không tìm được view trình phát: dùng cả cửa sổ
    if (!host) return;
    AutoACLockShield *shield = [[AutoACLockShield alloc] initWithFrame:host.bounds];
    shield.previousIdle = [UIApplication sharedApplication].idleTimerDisabled;
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    [host addSubview:shield];
    [host bringSubviewToFront:shield];
    gLockShield = shield;
    [shield layoutIfNeeded];
    if (gLockTapSender.window) [shield captureAnchorFrom:gLockTapSender];   // chốt chỗ nút khoá đang đứng TRƯỚC khi Overlay bị ẩn
    gLockTapSender = nil;
    [shield setNeedsLayout];
    [shield layoutIfNeeded];
    [shield hideControls];
    shield.watch = [NSTimer scheduledTimerWithTimeInterval:0.25 target:shield selector:@selector(watchTick) userInfo:nil repeats:YES];
    [shield reveal];
    [[UIImpactFeedbackGenerator new] impactOccurred];
    AutoACRefreshScreenLockButton();
}

// Dựng danh sách nút công cụ (biểu tượng + hành động) từ danh sách mã nút đã sắp trong Tuỳ chỉnh Overlay. Dùng chung cho hàng trên, hàng dưới và hai cột dọc.
static NSArray<NSDictionary *> *AutoACPlayerToolsForIDs(NSArray<NSString *> *ids) {
    if (!AutoACOverlayOn()) return @[];   // công tắc "Overlay AutoAC" tắt: trình phát giữ nguyên nút mặc định của YouTube
    NSMutableArray<NSDictionary *> *tools = [NSMutableArray array];
    for (NSString *ident in ids) {
        NSDictionary *entry = AutoACOverlayEntry(ident);
        if (!entry) continue;
        NSString *symbol = entry[@"symbol"];
        void (^tap)(UIView *) = nil;
        if ([ident isEqualToString:@"download"]) tap = ^(UIView *sender) { AutoACOpenDownloadMenu(sender, NO); };
        else if ([ident isEqualToString:@"speed"]) tap = ^(UIView *sender) { AutoACShowSpeedPicker(sender); };
        else if ([ident isEqualToString:@"pip"]) tap = ^(UIView *sender) { [[AutoACPiP shared] toggle]; };
        else if ([ident isEqualToString:@"sleep"]) {
            symbol = @"acg.sleep";   // cùng biểu tượng "Hẹn giờ ngủ" của YouTube; đang hẹn thì đổi màu ở nút
            tap = ^(UIView *sender) { AutoACShowSleepWheel(sender); };
        }
        else if ([ident isEqualToString:@"external"]) tap = ^(UIView *sender) { AutoACShowExternalMenu(sender); };
        else if ([ident isEqualToString:@"quality"]) tap = ^(UIView *sender) { AutoACShowQualityPicker(sender); };
        else if ([ident isEqualToString:@"loop"]) {
            symbol = AutoACLoopActive() ? @"acg.loop.1" : @"acg.loop";
            tap = ^(UIView *sender) { AutoACToggleLoop(); };
        }
        else if ([ident isEqualToString:@"prev"]) tap = ^(UIView *sender) { AutoACTransportTap(@"prev"); };
        else if ([ident isEqualToString:@"next"]) tap = ^(UIView *sender) { AutoACTransportTap(@"next"); };
        else if ([ident isEqualToString:@"playpause"]) {
            symbol = AutoACTransportPlaying() ? @"acg.pause" : @"acg.play";
            tap = ^(UIView *sender) {
                BOOL wasPlaying = AutoACTransportPlaying();
                AutoACTransportTap(@"playpause");
                gPlayPauseGuess = wasPlaying ? 0 : 1;   // đổi biểu tượng ngay, không chờ YouTube
                gPlayPauseGuessUntil = CACurrentMediaTime() + 0.6;
                AutoACRefreshSleepButton();
                for (NSNumber *delay in @[@0.15, @0.45, @0.9]) {   // đồng bộ lại với nhãn thật của nút gốc
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        AutoACRefreshSleepButton();
                    });
                }
            };
        }
        else if ([ident isEqualToString:@"screenlock"]) {
            symbol = @"acg.lock";
            tap = ^(UIView *sender) { gLockTapSender = sender; AutoACScreenLockSet(!AutoACScreenLockActive()); };
        }
        else if ([ident isEqualToString:@"mute"]) {
            symbol = AutoACMuteActive() ? @"acg.mute" : @"acg.unmute";
            tap = ^(UIView *sender) { AutoACToggleMute(); };
        }
        else if ([ident isEqualToString:@"copylink"]) {
            tap = ^(UIView *sender) {
                NSString *vid = AutoACCurrentVideoID();
                if (vid.length == 0) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2); return; }
                AutoACCopyText([@"https://youtu.be/" stringByAppendingString:vid], AutoACT(@"Đã sao chép liên kết"));
            };
        }
        else if ([ident isEqualToString:@"share"]) {
            tap = ^(UIView *sender) {
                NSString *vid = AutoACCurrentVideoID();
                if (vid.length == 0) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2); return; }
                UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL URLWithString:[@"https://youtu.be/" stringByAppendingString:vid]]] applicationActivities:nil];
                UIViewController *top = AutoACTopViewController();
                share.popoverPresentationController.sourceView = sender ?: top.view;
                [top presentViewController:share animated:YES completion:nil];
            };
        }
        else if ([ident isEqualToString:@"subs"]) {
            tap = ^(UIView *sender) {
                if (AutoACCurrentVideoID().length == 0) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2); return; }
                AutoACCopySubtitles(NO, nil);
            };
        }
        else if ([ident isEqualToString:@"sponsor"]) {
            tap = ^(UIView *sender) {
                BOOL on = ![kPrefs boolForKey:kSponsorKey];
                [kPrefs setBool:on forKey:kSponsorKey];
                AutoACShowHub(@"shield.lefthalf.filled", on ? UIColor.systemGreenColor : UIColor.systemGrayColor,
                              on ? AutoACT(@"Đã bật tự bỏ qua Adblock") : AutoACT(@"Đã tắt tự bỏ qua Adblock"), @"", 1.8);
            };
        }
        else if ([ident isEqualToString:@"poi"]) {
            tap = ^(UIView *sender) {
                if (!gPlayerVC) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2); return; }
                switch (AutoACJumpToHighlight(gPlayerVC)) {
                    case 1: AutoACShowHub(@"star.fill", UIColor.systemYellowColor, AutoACT(@"Đã nhảy tới đoạn hay nhất"), @"", 1.8); break;
                    case 2: AutoACShowHub(@"arrow.uturn.backward", UIColor.systemBlueColor, AutoACT(@"Đã quay lại vị trí cũ"), @"", 1.8); break;
                    default: AutoACShowHub(@"star.slash", UIColor.systemGrayColor, AutoACT(@"Video này chưa có đoạn hay nhất"), @"", 2.0); break;
                }
            };
        }
        if (!tap) continue;
        [tools addObject:@{@"id": ident, @"title": entry[@"title"], @"symbol": symbol, @"tap": tap}];
    }
    return tools;
}

// Các nút công cụ của một hàng (hàng dưới hay hàng trên), trái → phải
static NSArray<NSDictionary *> *AutoACPlayerToolsForRow(BOOL bottomRow) {
    NSArray<NSString *> *top = nil, *bottom = nil;
    AutoACOverlayLayout(&top, &bottom, NULL);
    return AutoACPlayerToolsForIDs(bottomRow ? bottom : top);
}

// Các nút công cụ của cột dọc trái hoặc phải, trên → dưới
static NSArray<NSDictionary *> *AutoACPlayerToolsForColumn(BOOL rightColumn) {
    NSArray<NSString *> *left = nil, *right = nil;
    AutoACOverlayLayoutFull(NULL, NULL, NULL, &left, &right);
    return AutoACPlayerToolsForIDs(rightColumn ? right : left);
}
static const void *kAutoACBottomLinkKey = &kAutoACBottomLinkKey;
static const void *kAutoACBottomSigKey = &kAutoACBottomSigKey;
static const void *kAutoACLeftColKey = &kAutoACLeftColKey;    // NSDictionary<NSString*, UIButton*> trên overlay: nút cột trái
static const void *kAutoACRightColKey = &kAutoACRightColKey;  // NSDictionary<NSString*, UIButton*> trên overlay: nút cột phải
static const void *kAutoACLeftColSigKey = &kAutoACLeftColSigKey;
static const void *kAutoACRightColSigKey = &kAutoACRightColSigKey;

static UIView *AutoACFindGear(UIView *root, int depth) {
    if (depth > 5) return nil;
    for (UIView *sub in root.subviews) {
        if (sub.hidden || CGRectGetWidth(sub.bounds) > 90 || CGRectGetWidth(sub.bounds) < 16) {
            UIView *deep = AutoACFindGear(sub, depth + 1);
            if (deep) return deep;
            continue;
        }
        NSString *label = (sub.accessibilityLabel ?: @"").lowercaseString;
        NSString *ident = (sub.accessibilityIdentifier ?: @"").lowercaseString;
        if ([label isEqualToString:AutoACT(@"cài đặt")] || [label isEqualToString:@"settings"] ||
            [label containsString:AutoACT(@"cài đặt")] || [ident containsString:@"settings"] || [ident containsString:@"overflow"]) {
            if (![sub.accessibilityLabel isEqualToString:@"AutoAC"]) return sub;
        }
        UIView *deep = AutoACFindGear(sub, depth + 1);
        if (deep) return deep;
    }
    return nil;
}

// ── Kính lỏng tròn cho các nút GỐC của YouTube ở hàng trên trình phát (chiếu màn hình, CC, cài đặt, tự động phát, thu gọn) ──
// Kính đặt trong cùng view cha, ngay phía sau nút (không đụng vào nút), cùng kiểu với các nút AutoAC. Theo công tắc "Kính lỏng".
static const void *kAutoACNativeGlassKey = &kAutoACNativeGlassKey;   // trên nút gốc: kính phía sau nó
static const void *kAutoACNativeListKey = &kAutoACNativeListKey;     // trên overlay: các nút gốc đang có kính
static const void *kAutoACNativeDirtyKey = &kAutoACNativeDirtyKey;   // trên overlay: cần quét lại

static BOOL AutoACClassHas(UIView *v, NSArray<NSString *> *words) {
    static NSMutableDictionary<id<NSCopying>, NSString *> *names;   // chỉ gọi trên luồng chính
    if (!names) names = [NSMutableDictionary dictionary];
    NSString *name = names[(id<NSCopying>)v.class];
    if (!name) names[(id<NSCopying>)v.class] = name = NSStringFromClass(v.class).lowercaseString;
    for (NSString *w in words) if ([name containsString:w]) return YES;
    return NO;
}

static BOOL AutoACIsSwitchLike(UIView *v) {
    return [v isKindOfClass:UISwitch.class] || AutoACClassHas(v, @[@"switch", @"autonav", @"autoplay", @"toggle"]);
}

static BOOL AutoACNativeTopControl(UIView *v) {
    return [v isKindOfClass:UIControl.class] || AutoACClassHas(v, @[@"button", @"switch", @"autonav", @"autoplay", @"toggle"]);
}

// Nút đã nằm trong / trên một lớp kính khác (YouTube tự làm kính): không thêm kính chồng lên
static BOOL AutoACAlreadyOnGlass(UIView *v, UIView *overlay) {
    for (UIView *p = v.superview; p && p != overlay; p = p.superview) if ([p isKindOfClass:UIVisualEffectView.class]) return YES;
    for (UIView *sib in v.superview.subviews) {
        if (sib != v && [sib isKindOfClass:UIVisualEffectView.class] && !objc_getAssociatedObject(sib, kAutoACNativeMarkKey) &&
            CGRectContainsPoint(sib.frame, v.center) && CGRectGetWidth(sib.frame) < 100) return YES;
    }
    return NO;
}

static void AutoACDropNativeGlass(UIView *btn, NSHashTable<UIView *> *tracked) {
    UIVisualEffectView *g = objc_getAssociatedObject(btn, kAutoACNativeGlassKey);
    [g removeFromSuperview];
    objc_setAssociatedObject(btn, kAutoACNativeGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [tracked removeObject:btn];
}

static void AutoACRowGlassBegin(void);
static void AutoACRowGlassEnd(NSString *scope);
static void AutoACDropAllNativeGlass(UIView *overlay) {
    NSHashTable<UIView *> *tracked = objc_getAssociatedObject(overlay, kAutoACNativeListKey);
    for (UIView *b in tracked.allObjects) AutoACDropNativeGlass(b, tracked);
    AutoACRowGlassBegin();
    AutoACRowGlassEnd([NSString stringWithFormat:@"o%p", overlay]);
}

// Quét các nút gốc cùng hàng với bánh răng (kể cả nút tự động phát nếu có) và ghi lại thông tin cho trang chẩn đoán
static void AutoACScanNativeGlass(UIView *overlay, UIView *gear) {
    NSHashTable<UIView *> *tracked = objc_getAssociatedObject(overlay, kAutoACNativeListKey);
    if (!tracked) { tracked = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(overlay, kAutoACNativeListKey, tracked, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSMutableArray<UIView *> *found = [NSMutableArray array];
    NSMutableArray<NSString *> *info = [NSMutableArray array];
    BOOL on = AutoACGlassOn(kGlassTopKey) && gear != nil;
    if (gear) {
        NSDictionary<NSString *, UIButton *> *tools = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
        NSSet<UIView *> *ours = [NSSet setWithArray:tools.allValues ?: @[]];
        CGFloat rowY = CGRectGetMidY([overlay convertRect:gear.bounds fromView:gear]);
        NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:overlay];
        NSUInteger visited = 0;
        while (queue.count && visited++ < 400) {
            UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
            for (UIView *sub in v.subviews) {
                if ([ours containsObject:sub] || objc_getAssociatedObject(sub, kAutoACNativeMarkKey) || [sub isKindOfClass:UIVisualEffectView.class]) continue;
                CGRect r = [overlay convertRect:sub.bounds fromView:sub];
                CGFloat cw = CGRectGetWidth(r), ch = CGRectGetHeight(r);
                // chẩn đoán: mọi view tên có "autoplay"/"autonav" (kể cả đang ẩn) để biết nút tự động phát có trong cây view không
                if (AutoACClassHas(sub, @[@"autoplay", @"autonav"]) && info.count < 8)
                    [info addObject:[NSString stringWithFormat:@"%@ ẩn=%d alpha=%.2f khung=%.0f,%.0f %.0f×%.0f", NSStringFromClass(sub.class), sub.hidden, sub.alpha,
                                     CGRectGetMinX(r), CGRectGetMinY(r), cw, ch]];
                if (sub.hidden) continue;
                BOOL row = fabs(CGRectGetMidY(r) - rowY) < 22 || (AutoACIsSwitchLike(sub) && fabs(CGRectGetMidY(r) - rowY) < 70);   // công tắc tự động phát lệch hàng vẫn được bọc kính
                if (AutoACNativeTopControl(sub) && cw >= 20 && cw <= 84 && ch >= 20 && ch <= 64 && row) {
                    if (info.count < 8) [info addObject:[NSString stringWithFormat:@"%@ alpha=%.2f khung=%.0f,%.0f %.0f×%.0f%@", NSStringFromClass(sub.class), sub.alpha,
                                                         CGRectGetMinX(r), CGRectGetMinY(r), cw, ch, AutoACAlreadyOnGlass(sub, overlay) ? AutoACT(@" (đã có kính)") : @""]];
                    if (!AutoACAlreadyOnGlass(sub, overlay)) [found addObject:sub];
                    continue;
                }
                [queue addObject:sub];
            }
        }
    }
    if (info.count) gPlayerTopInfo = [info componentsJoinedByString:@"\n"];
    for (UIView *b in tracked.allObjects) if (!on || ![found containsObject:b]) AutoACDropNativeGlass(b, tracked);
    if (on) for (UIView *b in found) [tracked addObject:b];
}

// Kính bọc cả hàng: hàng nút gốc của YouTube (cast, CC, cài đặt…), hàng Overlay trên, hai cột Overlay (rẻ: gọi mỗi nhịp)
static const void *kAutoACChevGlassKey = &kAutoACChevGlassKey;
static BOOL AutoACChevronAllowed(UIView *overlay) {
    CGSize ws = overlay.window ? overlay.window.bounds.size : CGSizeZero;
    return ws.width > 0 && ws.width < ws.height;
}
static CGFloat AutoACLeftAxis(UIView *overlay);   // trục trái chung: tâm cột trái = mép trái khung giờ + đệm + nửa nút
static void AutoACAlignChevron(UIView *overlay, UIView *gear) {
    if (kAutoACRestoreNativeChrome) {   // nguyên bản: nút (v) đứng đúng chỗ YouTube đặt, gỡ transform AutoAC từng dịch
        for (UIView *sv in overlay.subviews) {
            if (![NSStringFromClass(sv.class) containsString:@"QTMButton"] || CGAffineTransformIsIdentity(sv.transform) || sv.layer.animationKeys.count > 0) continue;
            if (CGRectGetMidY(sv.frame) < 80 && CGRectGetWidth(sv.bounds) < 60) sv.transform = CGAffineTransformIdentity;
        }
        return;
    }
    if (!gear || !gear.window || gear.window != overlay.window || !AutoACChevronAllowed(overlay)) return;
    CGFloat ow = CGRectGetWidth(overlay.bounds);
    CGRect g = [overlay convertRect:gear.bounds fromView:gear];
    if (CGRectIsEmpty(g) || ow < 200) return;
    for (UIView *sv in overlay.subviews) {
        if (sv == gear || sv.hidden || ![NSStringFromClass(sv.class) containsString:@"QTMButton"]) continue;
        if (!(sv.center.y < 80 && sv.center.x < ow * 0.3 && CGRectGetWidth(sv.bounds) < 60)) continue;
        CGAffineTransform t = sv.transform;
        BOOL pure = fabs(t.a - 1.0) < 0.001 && fabs(t.d - 1.0) < 0.001 && fabs(t.b) < 0.001 && fabs(t.c) < 0.001;
        if (!pure || sv.layer.animationKeys.count > 0) continue;
        CALayer *pl = sv.layer.presentationLayer ?: sv.layer, *ol = overlay.layer.presentationLayer ?: overlay.layer;
        if (pl.opacity < 0.98f || ol.opacity < 0.98f || sv.alpha < 0.98) continue;   // (v) đang mờ dần / hiện lại: đừng đụng vào, tránh nhảy lung tung lúc tự ẩn
        CGFloat dy = CGRectGetMidY(g) - sv.center.y;
        CGFloat dx = AutoACLeftAxis(overlay) - sv.center.x;   // (v) thẳng trục với cột trái, mép trái hàng trên và khung giờ
        if (fabs(dy) > 24.0) dy = 0;
        if (fabs(dx) > 40.0) dx = 0;
        dx = round(dx * 2.0) / 2.0; dy = round(dy * 2.0) / 2.0;
        if (fabs(dx - t.tx) > 1.0 || fabs(dy - t.ty) > 1.0) sv.transform = CGAffineTransformMakeTranslation(dx, dy);
    }
}
static CGFloat AutoACChainOpacity(UIView *from, UIView *stop);
static void AutoACLayoutNativeGlass(UIView *overlay) {
    NSString *scope = [NSString stringWithFormat:@"o%p", overlay];
    AutoACRowGlassBegin();
    NSHashTable<UIView *> *tracked = objc_getAssociatedObject(overlay, kAutoACNativeListKey);
    NSMutableDictionary<NSValue *, NSMutableArray<UIView *> *> *groups = [NSMutableDictionary dictionary];   // view cha → các nút gốc trong đó
    for (UIView *b in tracked.allObjects) {
        UIView *host = b.superview;
        if (!host || !b.window) { AutoACDropNativeGlass(b, tracked); continue; }
        UIVisualEffectView *old = objc_getAssociatedObject(b, kAutoACNativeGlassKey);   // kính tròn riêng của phiên bản cũ
        if (old) { [old removeFromSuperview]; objc_setAssociatedObject(b, kAutoACNativeGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        NSValue *k = [NSValue valueWithNonretainedObject:host];
        if (!groups[k]) groups[k] = [NSMutableArray array];
        [groups[k] addObject:b];
    }
    // Mỗi icon gốc (tự động phát, cast, CC, ⚙️…) một viên kính riêng. Nút đang ẩn / trong suốt KHÔNG bị bỏ qua mà vẫn đặt kính với độ mờ 0:
    // kính tắt ngay cùng nhịp với icon (trước đây nút trong suốt bị bỏ qua → kính chờ hết 0,5 s "vắng mặt" mới gỡ nên ẩn chậm hơn icon)
    for (NSValue *k in groups) {
        UIView *host = k.nonretainedObjectValue;
        for (UIView *b in groups[k]) {
            if (host == overlay && groups[k].count == 1) continue;   // nút ⌄ đứng riêng: không bọc kính
            if (b.layer.mask) continue;   // nút (v) gốc đã bị ẩn bằng mặt nạ (AutoAC vẽ nút (v) mới): không bọc kính
            CGFloat w = kPlayerToolSize;
            if (AutoACIsSwitchLike(b)) w = MIN(MAX(CGRectGetWidth(b.bounds) + 6.0, 44.0), 76.0);   // công tắc tự động phát: rộng hơn nút tròn
            CGPoint c = b.center;
            CGRect r = CGRectMake(c.x - w * 0.5, c.y - kPlayerToolSize / 2.0, w, kPlayerToolSize);
            CGFloat alpha = AutoACChainOpacity(b, host);
            AutoACRowGlassPut(scope, [NSString stringWithFormat:@"native%p", b], host, @[[NSValue valueWithCGRect:r]], alpha, b, NO);
        }
    }
    NSDictionary<NSString *, UIButton *> *tools = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
    // Hàng Overlay trên: mỗi icon một viên kính riêng; độ mờ lấy đúng của từng nút (đã đồng bộ với ⚙️ ngay trước khi vẽ kính)
    for (UIButton *tb in tools.allValues) {
        if (tb.hidden || !tb.superview) continue;
        AutoACRowGlassPut(scope, [NSString stringWithFormat:@"tool%p", tb], tb.superview, @[[NSValue valueWithCGRect:tb.frame]], tb.alpha, tb, NO);
    }
    AutoACRowGlassForButtons(scope, @"left", [objc_getAssociatedObject(overlay, kAutoACLeftColKey) allValues], YES);
    AutoACRowGlassForButtons(scope, @"right", [objc_getAssociatedObject(overlay, kAutoACRightColKey) allValues], YES);
    AutoACAlignChevron(overlay, objc_getAssociatedObject(overlay, &kAutoACGearKey));
    {   // nút thu gọn (⌄) góc trái: nút gốc bị ẩn hẳn (mặt nạ rỗng, YouTube không đụng tới) và AutoAC vẽ nút MỚI đúng góc đối xứng với ⚙️;
        // bấm nút mới thì gọi hành động của nút gốc. Nút mới nằm cạnh (không đè lên) nút gốc nên không còn bị YouTube dịch / làm mờ lung tung.
        static const void *kChevOwnKey = &kChevOwnKey;
        UIView *gearV = objc_getAssociatedObject(overlay, &kAutoACGearKey);
        CGFloat ow = CGRectGetWidth(overlay.bounds);
        UIControl *nativeChev = nil;
        for (UIView *sv in overlay.subviews) {
            if (![NSStringFromClass(sv.class) containsString:@"QTMButton"] || ![sv isKindOfClass:UIControl.class]) continue;
            if (CGRectGetMidY(sv.frame) < 80 && CGRectGetMidX(sv.frame) < ow * 0.3 && CGRectGetWidth(sv.bounds) < 60) { nativeChev = (UIControl *)sv; break; }
        }
        UIButton *own = objc_getAssociatedObject(overlay, kChevOwnKey);
        BOOL want = nativeChev && gearV && gearV.window == overlay.window && AutoACChevronAllowed(overlay) && !kAutoACRestoreNativeChromeChevronOff;
        if (nativeChev && !want) nativeChev.layer.mask = nil;
        if (!want) {
            if (own) { [own removeFromSuperview]; objc_setAssociatedObject(overlay, kChevOwnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        } else {
            if (!nativeChev.layer.mask) nativeChev.layer.mask = [CALayer layer];   // mặt nạ không nội dung: nút gốc không vẽ gì nhưng vẫn tồn tại để gọi hành động
            if (!own) {
                own = [UIButton buttonWithType:UIButtonTypeCustom];
                own.accessibilityLabel = @"AutoAC";
                own.tintColor = UIColor.whiteColor;
                objc_setAssociatedObject(own, kAutoACNativeMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // không để bộ quét nút gốc bọc kính lần nữa
                __weak UIView *weakOverlay = overlay;
                [own addAction:[UIAction actionWithHandler:^(UIAction *act) {
                    UIView *ov = weakOverlay;
                    CGFloat w = CGRectGetWidth(ov.bounds);
                    for (UIView *sv in ov.subviews) {
                        if (![NSStringFromClass(sv.class) containsString:@"QTMButton"] || ![sv isKindOfClass:UIControl.class]) continue;
                        if (CGRectGetMidY(sv.frame) < 80 && CGRectGetMidX(sv.frame) < w * 0.3 && CGRectGetWidth(sv.bounds) < 60) {
                            [(UIControl *)sv sendActionsForControlEvents:UIControlEventTouchUpInside];
                            break;
                        }
                    }
                }] forControlEvents:UIControlEventTouchUpInside];
                UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold];
                [own setImage:[[UIImage systemImageNamed:@"chevron.down" withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
                own.layer.shadowColor = UIColor.blackColor.CGColor; own.layer.shadowOpacity = 0.45f; own.layer.shadowRadius = 2; own.layer.shadowOffset = CGSizeZero;
                objc_setAssociatedObject(overlay, kChevOwnKey, own, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (own.superview != overlay) [overlay addSubview:own];
            // đúng góc: đối xứng với ⚙️ qua trục dọc giữa trình phát, cùng tâm dọc với ⚙️
            CGRect g = [overlay convertRect:gearV.bounds fromView:gearV];
            CGFloat D = kPlayerToolSize;
            CGRect fr = CGRectMake(round(ow - CGRectGetMidX(g) - D / 2.0 - kAutoACChevronNudgeX), round(CGRectGetMidY(g) - D / 2.0), D, D);
            if (!CGRectEqualToRect(own.frame, fr)) own.frame = fr;
            CGFloat a = AutoACChainOpacity(gearV, overlay);   // cùng độ mờ với ⚙️ (cùng nhịp với mọi nút khác)
            if (fabs(own.alpha - a) > 0.01) own.alpha = a;
            own.userInteractionEnabled = a > 0.05;
            if (overlay.subviews.lastObject != own) [overlay bringSubviewToFront:own];
            if (AutoACGlassOn(kGlassTopKey)) AutoACRowGlassPut(scope, @"chev", overlay, @[[NSValue valueWithCGRect:fr]], a, own, NO);
        }
    }
    AutoACRowGlassEnd(scope);
}

// ── Tên video trên trình phát: bọc kính lỏng, giới hạn chiều dài đến sát cụm nút gốc; dài quá thì chữ chạy qua lại ──
static const void *kAutoACTitlePillKey = &kAutoACTitlePillKey;
static const void *kAutoACTitleNativeKey = &kAutoACTitleNativeKey;
@implementation AutoACTitlePill
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;   // chạm xuyên qua: tên gốc của YouTube (gần như trong suốt) vẫn nhận chạm; nhấn giữ do bộ nhận cử chỉ toàn cửa sổ xử lý
        _glass = AutoACMakeGlassViewStyle(YES);
        _glass.userInteractionEnabled = NO;
        _glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _glass.contentView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.30];
        [self addSubview:_glass];
        _clip = [[UIView alloc] init];
        _clip.clipsToBounds = YES;
        _clip.userInteractionEnabled = NO;
        [self addSubview:_clip];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = UIColor.whiteColor;
        _titleLabel.lineBreakMode = NSLineBreakByClipping;
        [_clip addSubview:_titleLabel];
        _subLabel = [[UILabel alloc] init];
        _subLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.72];
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_subLabel];
    }
    return self;
}
@end

// Tìm khung kính tên video chứa điểm chạm (nhấn giữ vào khung → công cụ tiêu đề dùng chữ của chính khung)
NSString *AutoACTitlePillTextAt(UIView *root, CGPoint pt) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    for (NSUInteger visited = 0; queue.count && visited < 600; visited++) {
        UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
        if ([v isKindOfClass:AutoACTitlePill.class] && !v.hidden && v.alpha > 0.05 && v.window) {
            CGRect r = [v convertRect:v.bounds toView:root];
            if (CGRectContainsPoint(r, pt)) return ((AutoACTitlePill *)v).titleLabel.text;
            continue;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return nil;
}
static NSString *AutoACViewPlainText(UIView *v, CGFloat *fontSize) {
    NSString *text = nil;
    UIFont *font = nil;
    if ([v isKindOfClass:UILabel.class]) { text = ((UILabel *)v).text; font = ((UILabel *)v).font; }
    else {
        id node = AutoACNodeValue(v, @"node");
        NSAttributedString *as = node ? AutoACNodeValue(node, @"attributedText") : nil;
        if ([as isKindOfClass:NSAttributedString.class] && as.length) {
            text = as.string;
            font = [as attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
        }
    }
    if (fontSize) *fontSize = font ? font.pointSize : 0;
    return text;
}

// Đặt độ mờ cho view (hoặc node ASDK, kể cả node không có view riêng)
static void AutoACSetNativeAlpha(id obj, CGFloat a) {
    if (!obj) return;
    if ([obj isKindOfClass:UIView.class]) { ((UIView *)obj).alpha = a; return; }
    @try { [obj setValue:@(a) forKey:@"alpha"]; } @catch (__unused NSException *e) {}
}

// Quét node ASDK (kể cả node chỉ có layer): thu mọi node có chữ kèm khung trong toạ độ của overlay
static void AutoACNodeTitleScan(id node, UIView *overlay, int depth, NSMutableArray<NSDictionary *> *out) {
    if (!node || depth > 10 || out.count > 80) return;
    id as = AutoACNodeValue(node, @"attributedText");
    if ([as isKindOfClass:NSAttributedString.class] && [(NSAttributedString *)as length] >= 3) {
        UIFont *font = [(NSAttributedString *)as attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
        id layer = AutoACNodeValue(node, @"layer");
        if ([layer isKindOfClass:CALayer.class] && font) {
            CGRect r = [overlay.layer convertRect:((CALayer *)layer).bounds fromLayer:(CALayer *)layer];
            [out addObject:@{@"obj": node, @"text": [(NSAttributedString *)as string], @"fs": @(font.pointSize), @"rect": [NSValue valueWithCGRect:r]}];
        }
    }
    id subs = AutoACNodeValue(node, @"subnodes");
    if ([subs isKindOfClass:NSArray.class]) for (id c in (NSArray *)subs) AutoACNodeTitleScan(c, overlay, depth + 1, out);
}

static NSString *gAutoACTitleScanInfo;   // chẩn đoán: các chữ tìm thấy ở vùng trên trình phát ngang

// Tìm tên video (chữ cỡ lớn nhất ở góc trên bên trái) và dòng tên kênh ngay dưới nó: view chữ thường hoặc node ASDK
static NSDictionary *AutoACFindNativeTitle(UIView *overlay, NSDictionary **subOut) {
    CGFloat W = CGRectGetWidth(overlay.bounds), H = CGRectGetHeight(overlay.bounds);
    NSMutableArray<NSDictionary *> *all = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:overlay.superview ?: overlay];
    NSUInteger visited = 0;
    NSDictionary *headingFallback = nil;
    while (queue.count && visited++ < 900) {
        UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
        for (UIView *sub in v.subviews) {
            if (sub.hidden || [sub isKindOfClass:AutoACTitlePill.class] || [sub isKindOfClass:UIVisualEffectView.class] || [sub isKindOfClass:UIButton.class]) continue;
            NSString *cn = NSStringFromClass(sub.class);
            if ([cn containsString:@"PlayerBar"] || [cn containsString:@"FullscreenActions"] || [cn containsString:@"Engagement"] || [cn containsString:@"DoubleTap"] || [cn containsString:@"FreeZoom"] || [cn isEqualToString:@"YTLabel"]) continue;   // YTLabel / FreeZoom = thông báo thu phóng («Kích thước ban đầu»), không phải tên video
            if (!headingFallback && [sub.accessibilityIdentifier containsString:@"video_heading"]) {   // tên video vẽ bằng node không có chữ: lấy từ nhãn trợ năng
                NSString *al = sub.accessibilityLabel;
                if (al.length < 3) for (UIView *c in sub.subviews) { if (c.accessibilityLabel.length >= 3) { al = c.accessibilityLabel; break; } }
                if (al.length >= 3) headingFallback = @{@"obj": sub, @"text": al, @"fs": @16, @"rect": [NSValue valueWithCGRect:[overlay convertRect:sub.bounds fromView:sub]]};
            }
            CGFloat fs = 0;
            NSString *t = AutoACViewPlainText(sub, &fs);
            if (t.length && ([t localizedCaseInsensitiveContainsString:@"Kích thước"] || [t localizedCaseInsensitiveContainsString:@"Original size"] || [t localizedCaseInsensitiveContainsString:@"Zoom to fill"] || [t localizedCaseInsensitiveContainsString:@"Phóng to để lấp đầy"])) continue;
            if (t.length >= 3 && fs >= 10) [all addObject:@{@"obj": sub, @"text": t, @"fs": @(fs), @"rect": [NSValue valueWithCGRect:[overlay convertRect:sub.bounds fromView:sub]]}];
            id node = [sub isKindOfClass:UILabel.class] ? nil : AutoACNodeValue(sub, @"node");
            if (node) AutoACNodeTitleScan(node, overlay, 0, all);
            [queue addObject:sub];
        }
    }
    if (all.count == 0 && headingFallback) [all addObject:headingFallback];
    NSMutableArray<NSDictionary *> *cands = [NSMutableArray array];
    NSMutableArray<NSString *> *info = [NSMutableArray array];
    for (NSDictionary *d in all) {
        CGRect r = [d[@"rect"] CGRectValue];
        NSString *tx = d[@"text"];
        if ([tx localizedCaseInsensitiveContainsString:@"Kích thước"] || [tx localizedCaseInsensitiveContainsString:@"Original size"]) continue;
        BOOL ok = CGRectGetHeight(r) >= 12 && CGRectGetHeight(r) <= 64 && CGRectGetWidth(r) > 60 && [d[@"fs"] doubleValue] >= 10
            && CGRectGetMinY(r) >= 0 && CGRectGetMinY(r) < H * 0.30 && CGRectGetMinX(r) < W * 0.5;
        if (ok) [cands addObject:d];
        if (info.count < 14 && CGRectGetMinY(r) < H * 0.5) [info addObject:[NSString stringWithFormat:@"%@%@ fs=%.0f {{%.0f,%.0f},{%.0f,%.0f}} «%@»", ok ? @"✓ " : @"", NSStringFromClass([d[@"obj"] class]), [d[@"fs"] doubleValue], r.origin.x, r.origin.y, r.size.width, r.size.height, [d[@"text"] length] > 40 ? [[d[@"text"] substringToIndex:40] stringByAppendingString:@"…"] : d[@"text"]]];
    }
    gAutoACTitleScanInfo = [info componentsJoinedByString:@"\n"];
    NSDictionary *best = nil; CGFloat bestSize = 0;
    for (NSDictionary *d in cands) if ([d[@"fs"] doubleValue] >= bestSize) { bestSize = [d[@"fs"] doubleValue]; best = d; }
    if (!best) return nil;
    CGRect tr = [best[@"rect"] CGRectValue];
    NSDictionary *sub = nil;
    for (NSDictionary *c in cands) {
        if (c == best) continue;
        CGRect r = [c[@"rect"] CGRectValue];
        if ([c[@"fs"] doubleValue] < bestSize && CGRectGetMinY(r) > CGRectGetMaxY(tr) - 8 && CGRectGetMinY(r) < CGRectGetMaxY(tr) + 40 && fabs(CGRectGetMinX(r) - CGRectGetMinX(tr)) < 24) sub = c;
    }
    if (subOut) *subOut = sub;
    return best;
}

static void AutoACRemoveTitlePill(UIView *overlay) {
    AutoACTitlePill *pill = objc_getAssociatedObject(overlay, kAutoACTitlePillKey);
    [pill removeFromSuperview];
    objc_setAssociatedObject(overlay, kAutoACTitlePillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSPointerArray *prevNative = objc_getAssociatedObject(overlay, kAutoACTitleNativeKey);   // tham chiếu YẾU: tên gốc có thể đã bị YouTube giải phóng (trước đây giữ con trỏ trần → treo / crash)
    for (NSUInteger i = 0; i < prevNative.count; i++) { id o = (__bridge id)[prevNative pointerAtIndex:i]; if (o) AutoACSetNativeAlpha(o, 1.0); }   // trả lại tên gốc
    objc_setAssociatedObject(overlay, kAutoACTitleNativeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void AutoACSyncTitlePill(UIView *overlay) {
    CGSize ws = overlay.window.bounds.size;
    BOOL landscape = ws.width > ws.height;   // cửa sổ ngang = toàn màn hình thật (lớp điều khiển của trình phát dọc cũng rộng hơn cao)
    if (!AutoACGlassOn(kGlassTopKey) || !landscape || CGRectGetWidth(overlay.bounds) < 300) { AutoACRemoveTitlePill(overlay); return; }
    NSDictionary *subD = nil;
    NSDictionary *foundD = AutoACFindNativeTitle(overlay, &subD);
    {   // nhật ký khi trạng thái đổi (+ cây view để chẩn đoán khi không tìm thấy)
        static BOOL lastFound = NO, announced = NO;
        BOOL nowFound = foundD != nil;
        if (nowFound != lastFound || !announced) {
            announced = YES; lastFound = nowFound;
            AutoACEvent(@"tiêu đề kính (ngang): %@ %@", nowFound ? @"tìm thấy" : @"KHÔNG tìm thấy", nowFound ? [NSString stringWithFormat:@"%@ «%@»", NSStringFromClass([foundD[@"obj"] class]), foundD[@"text"]] : @"");
            if (!nowFound) {
                NSMutableArray<NSString *> *lines = [NSMutableArray array];
                AutoACDumpTree(overlay.superview ?: overlay, overlay, 0, 3, lines);
                gAutoACTitleDiag = [[lines componentsJoinedByString:@"\n"] stringByAppendingFormat:@"\n[Chữ ở nửa trên]\n%@", gAutoACTitleScanInfo ?: @""];
            }
        }
    }
    if (!foundD) { AutoACRemoveTitlePill(overlay); return; }
    id found = foundD[@"obj"], sub = subD[@"obj"];
    NSString *tt = foundD[@"text"], *st = subD[@"text"];
    UIFont *tf = [UIFont systemFontOfSize:MAX([foundD[@"fs"] doubleValue], 13) weight:UIFontWeightSemibold];
    UIFont *sf = subD ? [UIFont systemFontOfSize:MAX([subD[@"fs"] doubleValue], 11) weight:UIFontWeightMedium] : nil;
    NSPointerArray *prev = objc_getAssociatedObject(overlay, kAutoACTitleNativeKey);
    for (NSUInteger i = 0; i < prev.count; i++) { id o = (__bridge id)[prev pointerAtIndex:i]; if (o && o != found && o != sub) AutoACSetNativeAlpha(o, 1.0); }
    NSPointerArray *cur = [NSPointerArray weakObjectsPointerArray];
    [cur addPointer:(__bridge void *)found];
    if (sub) [cur addPointer:(__bridge void *)sub];
    objc_setAssociatedObject(overlay, kAutoACTitleNativeKey, cur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect tr = [foundD[@"rect"] CGRectValue];
    CGRect sr = subD ? [subD[@"rect"] CGRectValue] : CGRectZero;
    // độ mờ thật của lớp chứa tên (chỉ khi tên là view nằm trong lớp điều khiển); còn lại viên kính mờ theo chính lớp điều khiển
    CGFloat alpha = 1;
    if ([found isKindOfClass:UIView.class] && [(UIView *)found isDescendantOfView:overlay]) for (UIView *v = ((UIView *)found).superview; v && v != overlay; v = v.superview) {
        if (v.hidden) { alpha = 0; break; }
        CALayer *l = v.layer.presentationLayer ?: v.layer;
        alpha *= l.opacity;
    }
    // mép phải tối đa: sát cụm nút gốc bên phải
    CGFloat maxRight = CGRectGetWidth(overlay.bounds) * 0.62;
    NSHashTable<UIView *> *nat = objc_getAssociatedObject(overlay, kAutoACNativeListKey);
    CGFloat leftMost = CGFLOAT_MAX, rowMidSum = 0; NSUInteger rowMidN = 0;
    for (UIView *nb in nat.allObjects) {
        if (nb.hidden || !nb.window) continue;
        CGRect r = [overlay convertRect:nb.bounds fromView:nb];
        if (CGRectGetMidY(r) < CGRectGetMaxY(tr) + 8) { leftMost = MIN(leftMost, CGRectGetMinX(r)); rowMidSum += CGRectGetMidY(r); rowMidN++; }
    }
    NSDictionary<NSString *, UIButton *> *toolsRow = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
    for (UIButton *tb in toolsRow.allValues) if (!tb.hidden && CGRectGetMidY(tb.frame) < CGRectGetMaxY(tr) + 8) leftMost = MIN(leftMost, CGRectGetMinX(tb.frame));
    if (leftMost < CGFLOAT_MAX) maxRight = leftMost - 10.0;   // sát cụm nút gốc (tự co giãn theo nội dung, tối đa tới nút đầu tiên)
    CGFloat padX = 12.0, padY = 6.0;
    CGFloat left = MAX(CGRectGetMinX(tr) - padX, overlay.safeAreaInsets.left + 2.0);
    CGFloat availText = MAX(maxRight - left - 2 * padX, 60.0);
    AutoACTitlePill *pill = objc_getAssociatedObject(overlay, kAutoACTitlePillKey);
    if (!pill) {
        pill = [[AutoACTitlePill alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(overlay, kAutoACTitlePillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (pill.superview != overlay) [overlay addSubview:pill];
    else if (overlay.subviews.lastObject != pill) [overlay bringSubviewToFront:pill];
    pill.titleLabel.font = tf;
    pill.titleLabel.text = tt;
    CGFloat textW = ceil([tt sizeWithAttributes:@{NSFontAttributeName: tf}].width) + 2;
    CGFloat shownW = MIN(textW, availText);
    CGFloat titleH = ceil(tf.lineHeight);
    CGFloat subW = 0, subH = 0;
    if (st.length && sf) {
        pill.subLabel.font = sf; pill.subLabel.text = st;
        subW = MIN(ceil([st sizeWithAttributes:@{NSFontAttributeName: sf}].width) + 2, availText);
        subH = ceil(sf.lineHeight);
    }
    pill.subLabel.hidden = subH == 0;
    CGFloat innerW = MAX(shownW, subW);
    CGFloat contentH = titleH + (subH > 0 ? 2 + subH : 0);
    CGFloat top = CGRectGetMinY(tr) + (CGRectGetHeight(tr) - titleH) / 2 - padY;
    if (!CGRectIsEmpty(sr) && subH == 0) top = CGRectGetMinY(tr) - padY;
    CGFloat pillH = round(contentH + 2 * padY);
    if (rowMidN > 0) top = rowMidSum / rowMidN - pillH / 2.0;   // thẳng hàng với cụm nút gốc bên phải (Cài đặt…): cùng đường giữa
    CGRect frame = CGRectMake(left, round(top), round(innerW + 2 * padX), pillH);
    if (!CGRectEqualToRect(pill.frame, frame)) pill.frame = frame;
    AutoACShapeGlass(pill.glass, pill.bounds);
    pill.clip.frame = CGRectMake(padX, padY, shownW, titleH);
    pill.titleLabel.frame = CGRectMake(0, 0, textW, titleH);
    pill.subLabel.frame = CGRectMake(padX, padY + titleH + 2, MAX(innerW, 1), subH);
    pill.alpha = alpha;
    AutoACSetNativeAlpha(found, 0.02);   // gần như trong suốt nhưng vẫn nhận chạm (nhấn giữ tiêu đề vẫn dùng được); hiện lại khi tắt kính / rời toàn màn hình
    if (sub) AutoACSetNativeAlpha(sub, 0.02);
    // chữ chạy qua lại khi tên dài hơn khung
    CGFloat overflow = textW - shownW;
    NSString *sig = [NSString stringWithFormat:@"%@|%.0f|%.0f", tt, textW, shownW];
    if (overflow > 2.0) {
        if (![sig isEqualToString:pill.marqueeSig] || ![pill.titleLabel.layer animationForKey:@"marquee"]) {
            [pill.titleLabel.layer removeAnimationForKey:@"marquee"];
            CGFloat travel = overflow / 28.0, total = 2.0 * travel + 3.0;
            CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
            a.values = @[@0, @0, @(-overflow), @(-overflow), @0];
            a.keyTimes = @[@0, @(1.5 / total), @((1.5 + travel) / total), @((3.0 + travel) / total), @1];
            a.duration = total;
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            [pill.titleLabel.layer addAnimation:a forKey:@"marquee"];
        }
    } else {
        [pill.titleLabel.layer removeAnimationForKey:@"marquee"];
    }
    pill.marqueeSig = sig;
}
static void AutoACEnsurePlayerFloat(UIView *overlay);
static void AutoACEnsureVerticalColumn(UIView *overlay, BOOL rightColumn);
@implementation AutoACFloatSync
- (void)tick:(CADisplayLink *)link {
    UIView *overlay = self.overlay;
    if (!overlay || !overlay.window) {
        [link invalidate];
        if (overlay) {
            AutoACDropAllNativeGlass(overlay);
            objc_setAssociatedObject(overlay, &kAutoACFloatLinkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;   // app ở nền: không cần bố trí lại
    self.n++;
    AutoACUpdateToolSize(overlay);
    {   // lớp điều khiển đang ẩn hẳn (tự mờ đi khi xem): không có gì để đồng bộ, tiết kiệm CPU suốt lúc xem video
        BOOL invisible = NO;
        for (UIView *v = overlay; v != nil; v = v.superview) {   // đọc độ mờ ĐANG HIỂN THỊ (presentation), không phải giá trị đích: YouTube đặt alpha=0 ngay rồi mới chạy hiệu ứng mờ → trước đây nhịp bị bỏ qua và kính gốc ở lại tới cuối hiệu ứng
            CALayer *pl = v.layer.presentationLayer ?: v.layer;
            if (v.hidden || pl.opacity < 0.01f) { invisible = YES; break; }
        }
        if (invisible) {
            if (!self.wasInvisible) { self.wasInvisible = YES; AutoACLayoutNativeGlass(overlay); }   // một lần cuối để kính tắt cùng icon
            return;
        }
        self.wasInvisible = NO;
    }
    AutoACApplyNativeTransport(overlay);
    // tự chữa: đổi cỡ trình phát (thu nhỏ ↔ thường) có thể để các icon gốc còn đang trượt lúc bố cục chạy; kiểm tra lại ~2 lần/giây, chỉ bố trí lại khi vị trí thật sự đổi
    if (self.n % 5 == 0) {
        id dirty = objc_getAssociatedObject(overlay, kAutoACNativeDirtyKey);
        AutoACEnsurePlayerFloat(overlay);
        objc_setAssociatedObject(overlay, kAutoACNativeDirtyKey, dirty, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // chỉ bố cục thật của YouTube mới đòi quét lại
        AutoACEnsureVerticalColumn(overlay, NO);    // khung giờ hiện / đổi chỗ sau lượt bố cục: căn lại cột
        AutoACEnsureVerticalColumn(overlay, YES);
    }
    NSMutableDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
    UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
    BOOL gearNew = NO;
    if ((!gear.window || gear.window != overlay.window) && (buttons.count || self.n % 5 == 1)) {
        gear = AutoACFindGear(overlay, 0);
        objc_setAssociatedObject(overlay, &kAutoACGearKey, gear, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gearNew = gear != nil;
    }
    // kính cho nút gốc: quét lại khi bố cục đổi / mỗi ~1,5 giây (việc vẽ kính làm SAU khi đã đồng bộ độ mờ nút bên dưới, để kính và icon ẩn/hiện cùng một nhịp)
    if (gear.window == overlay.window && gear) {
        if (gearNew || [objc_getAssociatedObject(overlay, kAutoACNativeDirtyKey) boolValue] || self.n % 15 == 0) {
            objc_setAssociatedObject(overlay, kAutoACNativeDirtyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            AutoACScanNativeGlass(overlay, gear);
        }
    } else {
        AutoACDropAllNativeGlass(overlay);
    }
    AutoACSyncTitlePill(overlay);
    if (!gear) return;   // (không còn thoát sớm khi hàng trên trống: cột trái/phải vẫn phải ẩn/hiện theo điều khiển)
    // độ mờ thực đang hiển thị của nút bánh răng (kể cả lúc YouTube đang chạy hiệu ứng ẩn) → các nút của AutoAC mờ cùng nhịp
    CGFloat alpha = 1;
    BOOL fading = NO;
    for (UIView *v = gear; v && v != overlay; v = v.superview) {
        if (v.hidden) { alpha = 0; break; }
        CALayer *l = v.layer.presentationLayer ?: v.layer;
        alpha *= l.opacity;
        if ([v.layer animationForKey:@"opacity"]) fading = YES;
    }
    for (UIView *v = overlay; v && !fading; v = v.superview) if ([v.layer animationForKey:@"opacity"]) fading = YES;   // YouTube mờ cả lớp điều khiển: cũng lấy mẫu 60 fps
    {   // đang mờ dần/hiện lại: lấy mẫu theo nhịp màn hình (60) để kính và nút không trễ nhịp so với YouTube → hết nhấp nháy; xong thì về 10 cho nhẹ
        NSInteger want = (fading || (alpha > 0.01 && alpha < 0.99)) ? 60 : 10;
        if (link.preferredFramesPerSecond != want) link.preferredFramesPerSecond = want;
    }
    for (UIButton *b in buttons.allValues) {
        if (b.hidden) continue;
        if (fabs(b.alpha - alpha) > 0.01) b.alpha = alpha;
        b.userInteractionEnabled = alpha > 0.05;
    }
    // Cột trái/phải cũng mờ/hiện theo bánh răng (giống hàng trên/dưới)
    for (int _ci = 0; _ci < 2; _ci++) {
        const void *colKey = (_ci == 0) ? kAutoACLeftColKey : kAutoACRightColKey;
        NSDictionary<NSString *, UIButton *> *cols = objc_getAssociatedObject(overlay, colKey);
        for (UIButton *cb in cols.allValues) {
            if (cb.hidden) continue;
            if (fabs(cb.alpha - alpha) > 0.01) cb.alpha = alpha;
            cb.userInteractionEnabled = alpha > 0.05;
        }
    }
    if (gear.window == overlay.window) AutoACLayoutNativeGlass(overlay);   // kính vẽ sau cùng: dùng độ mờ vừa đồng bộ
}
@end

// Tâm ngang (phải → trái) của các icon gốc cùng hàng với bánh răng (bánh răng, CC, cast…): các nút của AutoAC xếp thẳng cột với chúng
static NSArray<NSNumber *> *AutoACNativeColumns(UIView *overlay, UIView *gear, NSSet<UIView *> *ours) {
    NSMutableArray<NSNumber *> *columns = [NSMutableArray array];
    if (!gear) return columns;
    CGRect gr = [overlay convertRect:gear.bounds fromView:gear];
    CGFloat midY = CGRectGetMidY(gr), gearX = CGRectGetMidX(gr);
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:overlay];
    NSUInteger visited = 0;
    while (queue.count && visited++ < 400) {
        UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
        for (UIView *sub in v.subviews) {
            if ([ours containsObject:sub] || sub.hidden) continue;
            CGRect r = [overlay convertRect:sub.bounds fromView:sub];
            CGFloat cw = CGRectGetWidth(r), ch = CGRectGetHeight(r);
            if (cw >= 16 && cw <= 64 && ch >= 16 && ch <= 64 && fabs(CGRectGetMidY(r) - midY) < 10 &&
                CGRectGetMidX(r) <= gearX + 2) {
                BOOL dup = NO;
                for (NSNumber *c in columns) if (fabs(c.doubleValue - CGRectGetMidX(r)) < 8) { dup = YES; break; }
                if (!dup) [columns addObject:@(CGRectGetMidX(r))];
            } else if (cw > 64 || ch > 64 || cw < 16) {
                [queue addObject:sub];
            }
        }
    }
    [columns sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }];
    // Chỉ giữ cụm icon liền nhau ở sát bánh răng: nút thu gọn (chevron) ở góc trái cùng hàng không thuộc cụm,
    // nếu giữ lại thì nút AutoAC thứ 4 trở đi bị xếp vào tận mép trái
    if (columns.count > 2) {
        CGFloat step = columns[0].doubleValue - columns[1].doubleValue;
        if (step < 30 || step > 90) step = 46;
        NSUInteger keep = 1;
        while (keep < columns.count && columns[keep - 1].doubleValue - columns[keep].doubleValue <= step * 1.6) keep++;
        if (keep < columns.count) [columns removeObjectsInRange:NSMakeRange(keep, columns.count - keep)];
    }
    return columns;
}

// Khoảng cách tâm-tâm giữa hai cột icon gốc liền nhau (mặc định 46): hàng trên và hàng dưới đều xếp nút theo bước này
static CGFloat AutoACColumnsStep(NSArray<NSNumber *> *columns) {
    // Hàng trên và hàng dưới dùng ĐÚNG khoảng cách gốc giữa cast / CC / ⚙️ (đo tâm-tâm); chưa đo được thì cỡ nút + 8. Hai cột dọc dùng bước gọn riêng (cỡ nút + 8).
    if (columns.count > 1) {
        CGFloat d = fabs(columns[0].doubleValue - columns[1].doubleValue);
        if (d >= kPlayerToolSize + 6.0 && d <= 140.0) return d;
    }
    return kPlayerToolSize + 8.0;
}

// Tâm bánh răng (toạ độ cửa sổ) và bước cột của hàng trên: hàng dưới bám cùng lưới cột để các nút thẳng cột với hàng trên
static BOOL AutoACTopGrid(UIWindow *window, CGFloat *gearXOut, CGFloat *stepOut);

// Bước của hàng trên đo từ một lớp điều khiển đang hiển thị (cả khi hàng trên không có nút); 0 nếu chưa đo được
static CGFloat AutoACMeasureTopStep(UIWindow *window) {
    for (UIView *overlay in gControlsOverlays.allObjects) {
        if (!overlay.window || (window && overlay.window != window) || CGRectGetWidth(overlay.bounds) < 200) continue;
        UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
        if (!gear || gear.window != overlay.window) gear = AutoACFindGear(overlay, 0);
        if (!gear) continue;
        NSDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
        NSArray<NSNumber *> *columns = AutoACNativeColumns(overlay, gear, [NSSet setWithArray:buttons.allValues ?: @[]]);
        if (columns.count > 1) return AutoACColumnsStep(columns);
    }
    return 0;
}

static BOOL AutoACTopGrid(UIWindow *window, CGFloat *gearXOut, CGFloat *stepOut) {
    for (UIView *overlay in gControlsOverlays.allObjects) {
        if (!overlay.window || (window && overlay.window != window) || CGRectGetWidth(overlay.bounds) < 200) continue;
        UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
        if (!gear || gear.window != overlay.window) gear = AutoACFindGear(overlay, 0);
        if (!gear) continue;
        NSDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
        NSArray<NSNumber *> *columns = AutoACNativeColumns(overlay, gear, [NSSet setWithArray:buttons.allValues ?: @[]]);
        CGFloat step = MAX(AutoACColumnsStep(columns), kPlayerToolSize + 6.0);
        CGRect g = [overlay convertRect:gear.bounds fromView:gear];
        CGPoint inWindow = [overlay convertPoint:CGPointMake(CGRectGetMidX(g), 0) toView:overlay.window];
        if (gearXOut) *gearXOut = inWindow.x;
        if (stepOut) *stepOut = step;
        return YES;
    }
    return NO;
}

// Tâm ngang (toạ độ cửa sổ) của icon CC gốc = cột thứ hai tính từ bánh răng; hàng dưới lấy làm mốc cho icon ngoài cùng bên phải
static BOOL AutoACTopCCX(UIWindow *window, CGFloat *xOut) {
    for (UIView *overlay in gControlsOverlays.allObjects) {
        if (!overlay.window || (window && overlay.window != window) || CGRectGetWidth(overlay.bounds) < 200) continue;
        UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
        if (!gear || gear.window != overlay.window) gear = AutoACFindGear(overlay, 0);
        if (!gear) continue;
        NSDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
        NSArray<NSNumber *> *columns = AutoACNativeColumns(overlay, gear, [NSSet setWithArray:buttons.allValues ?: @[]]);
        if (columns.count < 2) continue;
        if (xOut) *xOut = [overlay convertPoint:CGPointMake(columns[1].doubleValue, 0) toView:overlay.window].x;
        return YES;
    }
    return NO;
}

// Tâm ngang chung của mép trái: nút thu gọn (⌄), nút đầu hàng trên và cột trái cùng nằm trên một trục
static CGFloat AutoACLeftAxisBase(UIView *overlay) {   // dự phòng khi chưa có khung giờ: đối xứng với ⚙️ qua mép phải
    CGFloat w = CGRectGetWidth(overlay.bounds);
    UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
    if (gear && gear.window == overlay.window) {
        CGRect g = [overlay convertRect:gear.bounds fromView:gear];
        if (!CGRectIsEmpty(g) && w > 200) return w - CGRectGetMidX(g);
    }
    return MAX(overlay.safeAreaInsets.left, 10.0) + 6.0 + kPlayerToolSize / 2.0;
}
static CGFloat AutoACLeftColumnX(UIView *overlay, CGFloat size);
static CGFloat AutoACLeftAxis(UIView *overlay) {
    return AutoACLeftColumnX(overlay, kPlayerToolSize) + kPlayerToolSize / 2.0;
}

// Cụm ô liền nhau đầu tiên (tính từ ô sát ⚙️ / toàn màn hình): các nút đặt sát nhau ở bảng demo phải LUÔN sát nhau trên trình phát thật,
// không bị tách ra ghim vào mép trái (nếu không giữa hàng sẽ trống như ảnh toàn màn hình)
static NSSet<NSNumber *> *AutoACFirstSlotRun(NSArray<NSNumber *> *slots) {
    NSMutableSet<NSNumber *> *uniq = [NSMutableSet set];
    for (NSNumber *n in slots) if (n.integerValue >= 0) [uniq addObject:n];
    NSArray<NSNumber *> *sorted = [uniq.allObjects sortedArrayUsingSelector:@selector(compare:)];
    NSMutableSet<NSNumber *> *run = [NSMutableSet set];
    NSInteger prev = -999;
    for (NSNumber *v in sorted) {
        if (run.count == 0 || v.integerValue == prev + 1) { [run addObject:v]; prev = v.integerValue; } else break;
    }
    return run;
}
// Hàng trên: nút ở nửa trái của bảng bám mép trái, nửa phải bám mép phải, nên màn hình ngang vẫn trải hết chiều dài
static NSArray<NSNumber *> *AutoACSpreadOffsets(NSArray<NSNumber *> *offs, CGFloat span, CGFloat step, CGFloat minStep) {
    NSInteger n = (NSInteger)offs.count;
    NSInteger board = kOverlayBoardTop;
    if (n > 1 && (CGFloat)(n - 1) * step > span) step = MAX(span / (CGFloat)(n - 1), minStep);
    NSInteger M = MAX((NSInteger)floor(MAX(span, 0.0) / step + 0.001) + 1, n);
    NSMutableArray<NSNumber *> *out = [NSMutableArray arrayWithCapacity:(NSUInteger)n];
    NSSet<NSNumber *> *runTop = AutoACFirstSlotRun(offs);
    for (NSNumber *o in offs) {
        NSInteger k = o.integerValue;
        if (k >= (board + 1) / 2 && ![runTop containsObject:o]) k = MAX(M - 1 - MAX(board - 1 - k, 0), 0);
        [out addObject:@(k)];
    }
    return out;
}

static void AutoACEnsurePlayerFloat(UIView *overlay) {
    objc_setAssociatedObject(overlay, kAutoACNativeDirtyKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // bố cục vừa chạy: quét lại nút gốc ở nhịp kế
    AutoACUpdateToolSize(overlay);
    if (!objc_getAssociatedObject(overlay, &kAutoACFloatLinkKey)) {
        AutoACFloatSync *sync = [AutoACFloatSync new];
        sync.overlay = overlay;
        CADisplayLink *link = [CADisplayLink displayLinkWithTarget:sync selector:@selector(tick:)];
        link.preferredFramesPerSecond = 10;
        [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        objc_setAssociatedObject(overlay, &kAutoACFloatLinkKey, sync, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSMutableDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
    CGFloat w = CGRectGetWidth(overlay.bounds);
    NSArray<NSDictionary *> *tools = AutoACPlayerToolsForRow(NO);   // hàng trên không có nút nào: ẩn hết
    if (w < 200 || tools.count == 0) {
        for (UIButton *b in buttons.allValues) b.hidden = YES;
        return;
    }
    if (!buttons) {
        buttons = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(overlay, &kAutoACToolsKey, buttons, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
    if (!gear || gear.window != overlay.window) {
        gear = AutoACFindGear(overlay, 0);
        objc_setAssociatedObject(overlay, &kAutoACGearKey, gear, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    AutoACAlignChevron(overlay, gear);
    CGFloat x, y;
    BOOL merge = gear != nil && NO;   // khôi phục hàng trên riêng: nằm ngay dưới bánh răng, thẳng cột với cụm icon gốc
    CGFloat nativeLeft = 0, clusterObstacle = 0;
    if (gear) {
        CGRect g = [overlay convertRect:gear.bounds fromView:gear];
        x = CGRectGetMidX(g) - kPlayerToolSize / 2;   // nút cuối nằm ngay dưới bánh răng, các nút còn lại xếp ngang về bên trái
        y = CGRectGetMidY(g) + kPlayerToolSize / 2.0 + (AutoACGlassOn(kGlassTopKey) ? kAutoACColGapOffset : 2.0) + kAutoACTopRowExtraGap;   // đo từ tâm bánh răng: khe kính giữa hàng gốc và hàng Overlay trên đúng 6pt
        if (merge) {   // gộp: nằm cùng hàng với cast / CC / ⚙️, nối tiếp về bên trái CỤM nút gốc liền nhau (không vượt qua nút thu gọn ở góc trái)
            nativeLeft = CGRectGetMinX(g);
            NSMutableArray<NSValue *> *rs = [NSMutableArray array];
            NSHashTable<UIView *> *nat = objc_getAssociatedObject(overlay, kAutoACNativeListKey);
            for (UIView *nb in nat.allObjects) {
                if (nb.hidden || !nb.window || nb == gear) continue;
                CGRect r = [overlay convertRect:nb.bounds fromView:nb];
                if (fabs(CGRectGetMidY(r) - CGRectGetMidY(g)) < 24 && CGRectGetMidX(r) < CGRectGetMidX(g) - 4) [rs addObject:[NSValue valueWithCGRect:r]];
            }
            [rs sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) {
                CGFloat xa = CGRectGetMidX(a.CGRectValue), xb = CGRectGetMidX(b.CGRectValue);
                return xa > xb ? NSOrderedAscending : (xa < xb ? NSOrderedDescending : NSOrderedSame);
            }];
            for (NSValue *rv in rs) {
                CGRect r = rv.CGRectValue;
                if (nativeLeft - CGRectGetMaxX(r) <= 26.0) nativeLeft = MIN(nativeLeft, CGRectGetMinX(r));
                else clusterObstacle = MAX(clusterObstacle, CGRectGetMaxX(r));   // nút rời ở bên trái (thu gọn…): hàng Overlay dừng trước nó
            }
            for (UIView *sv in overlay.subviews) {   // nút thu gọn (chevron) ở góc trái không nằm trong danh sách nút gốc: hàng Overlay cũng phải dừng trước nó
                if (sv.hidden || sv == gear || ![NSStringFromClass(sv.class) containsString:@"QTMButton"]) continue;
                CGRect r = sv.frame;
                if (CGRectGetMidY(r) < 80 && CGRectGetMidX(r) < w * 0.3) clusterObstacle = MAX(clusterObstacle, CGRectGetMaxX(r));
            }
            y = CGRectGetMidY(g) - kPlayerToolSize / 2;
        }
    } else {
        x = w - overlay.safeAreaInsets.right - 50;
        y = 54;
    }
    // không có gì thay đổi (cỡ khung, vị trí bánh răng, danh sách nút) thì khỏi bố trí lại: hàm này chạy rất thường xuyên
    CGRect gRect = gear ? [overlay convertRect:gear.bounds fromView:gear] : CGRectZero;
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%.0f|%.0f,%.0f,%.0f,%.0f|", w, CGRectGetMinX(gRect), CGRectGetMinY(gRect), CGRectGetWidth(gRect), CGRectGetHeight(gRect)];
    [sig appendString:AutoACGlassOn(kGlassTopKey) ? @"G|" : @"-|"];
    [sig appendFormat:@"M%d,%.0f,%.0f|T%.0f|", merge, nativeLeft, clusterObstacle, kPlayerToolSize];
    BOOL allPresent = YES;
    NSSet<NSString *> *topWanted = objc_getAssociatedObject(overlay, kAutoACTopWantedKey);
    for (NSDictionary *tool in tools) {
        [sig appendString:tool[@"title"]];
        UIButton *existing = buttons[tool[@"title"]];
        BOOL shouldShow = !topWanted || [topWanted containsObject:tool[@"title"]];   // nút dư vì thiếu chỗ ẩn chủ ý: không tính là thiếu
        if (!existing || existing.superview != overlay || (existing.hidden && shouldShow)) allPresent = NO;
    }
    // vị trí các icon gốc cùng hàng bánh răng cũng nằm trong chữ ký: lúc bố cục chạy mà chúng còn đang trượt (đổi cỡ trình phát) thì lần kiểm tra sau sẽ thấy khác và bố trí lại
    NSArray<NSNumber *> *columns = AutoACNativeColumns(overlay, gear, [NSSet setWithArray:buttons.allValues]);
    CGFloat toolSize = kPlayerToolSize;   // mọi nút Overlay cùng một cỡ vòng kính
    CGFloat step = MAX(AutoACColumnsStep(columns), toolSize + 6.0);   // không bao giờ gần hơn cỡ nút + 6: hai nút không chồng nhau
    // Dàn đều theo chiều ngang (mọi vị trí): nhóm icon căn giữa vùng khả dụng thay vì chỉ neo cạnh bánh răng bên phải
    CGFloat gearMidX_ = gear ? CGRectGetMidX(gRect) : (w - overlay.safeAreaInsets.right - toolSize);
    if (merge) gearMidX_ = nativeLeft - 8.0 - toolSize / 2;   // ô cuối nằm sát cụm nút gốc
    if (!merge) gearMidX_ = MIN(gearMidX_, w - toolSize / 2.0 - 2.0);   // mép phải hàng trên thẳng trục với ⚙️, không vượt rộng hơn
    CGFloat anchor = gearMidX_;   // dùng tạm để tính bước tối thiểu
    CGFloat leftBound = MAX(AutoACLeftAxis(overlay), clusterObstacle > 0 ? clusterObstacle + 8.0 + toolSize / 2 : 0.0);
    // Không bao giờ thu bước dưới bước gốc: số nút tối đa = số ô đúng bước gốc nằm vừa giữa mép trái và cột ⚙️; nút dư ẩn (toàn màn hình rộng hơn nên hiện đủ)
    NSInteger rowCap = MAX(1, (NSInteger)floor(MAX(gearMidX_ - leftBound, 0.0) / step + 0.001) + 1);
    anchor = gearMidX_;   // hàng tựa phải: icon ngoài cùng luôn thẳng cột với ⚙️ (cùng quy tắc hàng dưới thẳng cột CC)
    [sig appendFormat:@"S%.0f|A%.0f|L%.0f|N%ld|", step, anchor, leftBound, (long)rowCap];
    NSArray<NSNumber *> *freeFracs = nil;
    NSArray<NSDictionary *> *freeTools = AutoACToolsByFrac(tools, 0, &freeFracs);   // nil = chưa chỉnh vị trí tự do: giữ cách xếp cũ
    if (freeTools) for (NSNumber *f in freeFracs) [sig appendFormat:@"F%.3f|", f.doubleValue];
    for (NSNumber *c in columns) [sig appendFormat:@"%.0f,", c.doubleValue];
    static const char kAutoACFloatSigKey = 0;
    if (allPresent && [sig isEqualToString:objc_getAssociatedObject(overlay, &kAutoACFloatSigKey) ?: @""]) return;
    objc_setAssociatedObject(overlay, &kAutoACFloatSigKey, [sig copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSUInteger index = 0, total = tools.count;
    // các nút xếp thẳng cột với icon gốc cùng hàng bánh răng (bánh răng, CC, cast…)
    gAutoACToolStep = AutoACColumnsStep(columns);
    NSMutableSet<NSString *> *wanted = [NSMutableSet set];
    NSArray<NSDictionary *> *drawTools = freeTools ?: tools;
    if ((NSInteger)drawTools.count > rowCap) {   // giữ các nút gần cột ⚙️, ẩn nút xa nhất
        NSRange keep = NSMakeRange(drawTools.count - (NSUInteger)rowCap, (NSUInteger)rowCap);
        if (freeTools && freeFracs.count == freeTools.count) freeFracs = [freeFracs subarrayWithRange:keep];
        drawTools = [drawTools subarrayWithRange:keep];
    }
    total = drawTools.count;
    // Chế độ dọc: mép trái lưới lùi vào đúng bội số của bước gốc để lưới không bị giãn (48 → 49,4) làm lệch cột với icon gốc
    CGFloat gridMin = leftBound;
    // mép trái lưới LUÔN đúng trục ⌄ / cột trái (trước đây lùi vào bội số của bước: lệch ~7pt ở chế độ dọc, ~28pt ở ngang); bước tự giãn tối đa vài pt, các ô gần icon gốc vẫn dính về cột gốc ở bước sau
    NSArray<NSNumber *> *freeCenters = (freeTools && !merge) ? AutoACOverlayGridCenters(AutoACSpreadOffsets(freeFracs, gearMidX_ - leftBound, step, toolSize + 2.0), gridMin, gearMidX_, step, toolSize + 2.0, YES) : nil;   // lưới đúng bước gốc, ô cuối ngay dưới ⚙️
    for (NSDictionary *tool in drawTools) {
        NSString *title = tool[@"title"];
        [wanted addObject:title];
        UIButton *b = buttons[title];
        if (!b) {
            AutoACTrace("create player tool button");
            b = AutoACMakeToolButton(tool);
            buttons[title] = b;
        }
        if (b.superview != overlay) [overlay addSubview:b];
        const CGFloat size = kPlayerToolSize;
        NSUInteger k = total - 1 - index;   // 0 = ngay dưới bánh răng
        // lưới đều theo bước, tựa vào cột bánh răng; chỉ bám đúng icon gốc khi nó nằm gần ô lưới (loại icon lạc / đang trượt)
        CGFloat cx = anchor - (CGFloat)k * step;
        if (freeCenters) {
            if (index < freeCenters.count) cx = freeCenters[index].doubleValue;   // vị trí tự do do người dùng đặt (kiểm tra chỉ số: đổi cỡ khung lúc thu phóng làm số ô đổi)
            if (!merge) {   // dính vào tâm icon gốc gần nhất (≤ 40% bước): hàng Overlay thẳng cột với autoplay/cast/CC/⚙️, không trôi lệch trái dần theo bước làm tròn
                CGFloat bestD = step * 0.4, snapTo = cx;
                for (NSUInteger ci = 0; ci < MIN(columns.count, (NSUInteger)3); ci++) { CGFloat d = fabs(columns[ci].doubleValue - cx); if (d < bestD) { bestD = d; snapTo = columns[ci].doubleValue; } }   // CHỈ bám ⚙️ / CC / cast làm cột chuẩn; công tắc tự phát rộng hơn nên không là cột (trước đây kéo icon dưới nó lệch → khoảng cách rộng khi có tự phát)
                cx = snapTo;
            }
        }
        else if (!merge && k < MIN(columns.count, (NSUInteger)3) && fabs(columns[k].doubleValue - cx) < 3.0) cx = columns[k].doubleValue;   // chỉ bám icon gốc khi nó nằm đúng ô lưới; không bám icon lệch (công tắc tự phát…) kẻo lệch cột với hàng dưới
        CGRect frame = CGRectMake(round(cx - size / 2), round(y), size, size);
        if (!isfinite(frame.origin.x) || !isfinite(frame.origin.y)) continue;
        if (!CGRectEqualToRect(b.frame, frame)) b.frame = frame;
        AutoACApplyRowToolStyle(b);
        b.hidden = NO;
        index++;
    }
    for (NSString *title in buttons) buttons[title].hidden = ![wanted containsObject:title];
    objc_setAssociatedObject(overlay, kAutoACTopWantedKey, [wanted copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AutoACRefreshSleepButton();
    for (UIButton *b in buttons.allValues) if (!b.hidden && overlay.subviews.lastObject != b) [overlay bringSubviewToFront:b];
}

// Cột nút dọc bên trái hoặc phải trình phát (tương tự AutoACEnsurePlayerFloat nhưng xếp dọc)
static UIView *AutoACFullscreenControl(UIView *bar);
static BOOL AutoACControlShown(UIView *v);
// Cột trái: mép ngoài viên kính (nút - 2pt) thẳng mép trái khung giờ; chưa có khung giờ thì dịch phải 1/2 icon so với trục cũ
static CGFloat AutoACClockLeft(UIView *overlay);
static CGFloat AutoACLeftColumnX(UIView *overlay, CGFloat size) {
    static const void *kClockLeftKey = &kClockLeftKey;
    CGFloat w = CGRectGetWidth(overlay.bounds);
    CGFloat fallback = AutoACLeftAxisBase(overlay);
    CGFloat left = AutoACClockLeft(overlay);
    if (left >= 0 && fabs(left + 2.0 - fallback) <= size) {
        objc_setAssociatedObject(overlay, kClockLeftKey, @[@(w), @(left)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return left + 2.0;
    }
    NSArray<NSNumber *> *last = objc_getAssociatedObject(overlay, kClockLeftKey);
    if (last && fabs(last[0].doubleValue - w) < 1.0) return last[1].doubleValue + 2.0;   // khung giờ đang ẩn: giữ vị trí cũ, không nhảy
    return fallback;
}
static CGFloat AutoACChainOpacity(UIView *from, UIView *stop);
static const void *kAutoACColBotKey = &kAutoACColBotKey;
static void AutoACEnsureVerticalColumn(UIView *overlay, BOOL rightColumn) {
    AutoACUpdateToolSize(overlay);
    const void *toolsKey = rightColumn ? kAutoACRightColKey : kAutoACLeftColKey;
    const void *sigKey = rightColumn ? kAutoACRightColSigKey : kAutoACLeftColSigKey;
    NSMutableDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(overlay, toolsKey);
    CGFloat w = CGRectGetWidth(overlay.bounds), H = CGRectGetHeight(overlay.bounds);
    NSArray<NSDictionary *> *tools = AutoACPlayerToolsForColumn(rightColumn);
    if (w < 200 || tools.count == 0) {
        for (UIButton *b in buttons.allValues) b.hidden = YES;
        return;
    }
    if (!buttons) {
        buttons = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(overlay, toolsKey, buttons, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    const CGFloat iconSize = kPlayerToolSize;
    const CGFloat kGapMin = 5.0;   // khoảng cách tối thiểu giữa hai nút kề nhau
    // Vùng đặt cột: bắt đầu dưới hàng AutoAC trên cùng (và thanh gốc), kết thúc trên hàng dưới (thời gian, toàn màn hình, nút Overlay hàng dưới)
    UIView *gear = objc_getAssociatedObject(overlay, &kAutoACGearKey);
    CGRect gRect = CGRectZero;
    CGFloat safeR0 = MAX(overlay.safeAreaInsets.right, 10.0);
    CGFloat gearMidX = w - safeR0 - 22.0 - iconSize / 2.0;   // fallback khi không tìm thấy bánh răng
    CGFloat topY = 44.0 + iconSize + 8.0;
    if (gear) {
        gRect = [overlay convertRect:gear.bounds fromView:gear];
        if (CGRectGetMaxY(gRect) > 10) {
            topY = CGRectGetMidY(gRect) + iconSize / 2.0 + kAutoACColGapOffset;   // dưới thanh gốc, chừa khe hở
            gearMidX = CGRectGetMidX(gRect);
        }
    }
    NSDictionary<NSString *, UIButton *> *rowButtons = objc_getAssociatedObject(overlay, &kAutoACToolsKey);
    for (UIButton *rb in rowButtons.allValues) {   // hàng Overlay trên cùng cột x với bánh răng: cột phải KHÔNG được đè lên nút cuối của hàng đó
        if (rb.hidden || rb.superview != overlay) continue;
        topY = MAX(topY, CGRectGetMaxY(rb.frame) + kAutoACColGapOffset);
    }
    if (!rightColumn && AutoACChevronAllowed(overlay)) {   // nút thu gọn (⌄) chỉ có ở chế độ dọc: cột trái bắt đầu dưới nút đó, không chồng lên
        for (UIView *sv in overlay.subviews) {
            if (sv.hidden || sv == gear || ![NSStringFromClass(sv.class) containsString:@"QTMButton"]) continue;
            CGRect r = sv.frame;
            if (CGRectGetMidY(r) < 80 && CGRectGetMidX(r) < w * 0.3) topY = MAX(topY, CGRectGetMaxY(r) + kAutoACColGapOffset);
        }
    }
    CGFloat botY = H - 24.0;
    BOOL botMeasured = NO;
    for (UIView *bar in gBottomBars.allObjects) {   // hàng dưới: nút toàn màn hình cùng hàng với thời gian và nút Overlay dưới
        if (!bar.window || bar.window != overlay.window) continue;
        UIView *fs = AutoACFullscreenControl(bar);
        if (!AutoACControlShown(fs)) continue;
        CGRect fr = [overlay convertRect:fs.bounds fromView:fs];
        if (!CGRectIntersectsRect(fr, overlay.bounds)) continue;
        botY = MIN(botY, CGRectGetMidY(fr) - iconSize / 2.0 - kAutoACColGapOffset);   // đo từ tâm nút toàn màn hình (khung gốc của nó lớn hơn vòng kính)
        botMeasured = YES;
    }
    {   // nút toàn màn hình đang ẩn thoáng qua (đổi layout thanh dưới 1 ↔ 2): dùng lại số đo gần nhất cùng cỡ cửa sổ thay vì rơi về H-24 làm cột nhảy lên xuống
        NSArray<NSNumber *> *last = objc_getAssociatedObject(overlay, kAutoACColBotKey);
        if (botMeasured) objc_setAssociatedObject(overlay, kAutoACColBotKey, @[@(w), @(H), @(botY)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        else if (last && fabs(last[0].doubleValue - w) < 1.0 && fabs(last[1].doubleValue - H) < 1.0) botY = last[2].doubleValue;
    }
    if (botY - topY < iconSize) { for (UIButton *b in buttons.allValues) b.hidden = YES; return; }
    CGFloat avail = botY - topY;
    BOOL landscapeWin = overlay.window && CGRectGetWidth(overlay.window.bounds) > CGRectGetHeight(overlay.window.bounds);
    NSInteger colCap = landscapeWin ? 5 : 3;   // tối đa 5 nút mỗi cột trong bảng; chế độ dọc chỉ hiện 3 nút, toàn màn hình ngang hiện đủ
    CGFloat nstepCol = iconSize + 8.0;   // cột dọc giữ bước gọn (hàng ngang mới theo bước gốc)
    nstepCol = MAX(nstepCol, iconSize + 6.0);
    CGFloat colGap = MAX(nstepCol - iconSize, kGapMin);   // khoảng cách giữa hai nút = cùng bước với hàng trên / dưới
    // Số nút xếp vừa MỘT cột trong vùng trống; nút dư xếp thành cột thứ hai nằm vào phía trong (không bao giờ đè lên hàng trên / hàng dưới)
    NSInteger perCol = MAX(1, MIN(colCap, (NSInteger)floor((avail + colGap) / (iconSize + colGap))));
    NSInteger colStrip = rightColumn ? 4 : 3;
    NSArray<NSNumber *> *freeOffs = nil;
    NSArray<NSDictionary *> *freeTools = AutoACToolsByFrac(tools, colStrip, &freeOffs);   // nil = chưa chỉnh vị trí tự do: cách xếp cũ
    NSArray<NSDictionary *> *ordered = freeTools ?: tools;
    NSInteger total = MIN(MIN((NSInteger)ordered.count, colCap), perCol);   // chỉ hiện số nút vừa đúng một cột ở bước gốc; nút dư ẩn thay vì xếp cột thứ hai hay ép sát
    BOOL oneColumn = YES;
    CGFloat nstep = iconSize + 8.0;
    nstep = MAX(nstep, iconSize + 6.0);   // cùng khoảng cách gốc giữa CC và ⚙️
    // Vị trí X: cột phải thẳng hàng với tâm X của bánh răng ⚙️; cột trái thẳng trục với nút ⌄
    CGFloat colX = rightColumn ? (MIN(gearMidX, w - iconSize / 2.0 - 2.0) - iconSize / 2.0)
                               : AutoACLeftColumnX(overlay, iconSize);
    // Chữ ký: nếu không thay đổi thì bỏ qua
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%.0f|%.0f|%ld|%ld|%.0f|%.0f|%.0f|%.0f|T%.0f|", w, H, (long)total, (long)perCol, topY, botY, colX, nstep, iconSize];
    for (NSDictionary *tool in ordered) [sig appendString:tool[@"title"]];
    if (freeOffs && oneColumn) for (NSNumber *f in freeOffs) [sig appendFormat:@"F%ld|", (long)f.integerValue];
    NSString *prevSig = objc_getAssociatedObject(overlay, sigKey);
    BOOL allPresent = YES;
    for (NSInteger i = 0; i < total; i++) {
        NSString *title = ordered[(NSUInteger)i][@"title"];
        if (!buttons[title] || buttons[title].superview != overlay || buttons[title].hidden) { allPresent = NO; break; }
    }
    if (allPresent && [sig isEqualToString:prevSig ?: @""]) return;
    if (allPresent && prevSig) {   // các nút đã có sẵn: khi điều khiển đang mờ dần / bánh răng đang chạy hiệu ứng thì khung gốc còn dao động, giữ nguyên cột, bố trí lại sau khi yên
        BOOL moving = gBottomFading || (gear && gear.layer.animationKeys.count > 0) || AutoACChainOpacity(overlay, overlay.window) < 0.99;
        if (moving) return;
    }
    objc_setAssociatedObject(overlay, sigKey, [sig copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableSet<NSString *> *wanted = [NSMutableSet set];
    NSArray<NSNumber *> *freeCenters = nil;
    CGFloat startY = topY, gap = colGap;
    if (oneColumn) {
        if (freeOffs) {
            freeCenters = AutoACOverlayGridCenters([freeOffs subarrayWithRange:NSMakeRange(0, (NSUInteger)total)], topY + iconSize / 2.0, botY - iconSize / 2.0, nstep, iconSize + 2.0, NO);
            if (freeCenters.count) {   // căn cả cụm nút vào GIỮA vùng trống: cách đều hàng trên và hàng dưới (không dính sát mép trên)
                CGFloat lo = CGFLOAT_MAX, hi = -CGFLOAT_MAX;
                for (NSNumber *c in freeCenters) { lo = MIN(lo, c.doubleValue); hi = MAX(hi, c.doubleValue); }
                CGFloat shift = (topY + botY) / 2.0 - (lo + hi) / 2.0;
                NSMutableArray<NSNumber *> *moved = [NSMutableArray array];
                for (NSNumber *c in freeCenters) [moved addObject:@(c.doubleValue + shift)];
                freeCenters = moved;
            }
        }
        else {   // xếp đều, căn giữa vùng trống
            CGFloat totalH = (CGFloat)total * iconSize + (CGFloat)MAX(total - 1, 0) * gap;
            startY = topY + (avail - totalH) / 2;
        }
    }
    for (NSInteger i = 0; i < total; i++) {
        NSDictionary *tool = ordered[(NSUInteger)i];
        NSString *title = tool[@"title"];
        [wanted addObject:title];
        UIButton *b = buttons[title];
        if (!b) { b = AutoACMakeToolButton(tool); buttons[title] = b; }
        if (b.superview != overlay) [overlay addSubview:b];
        CGFloat bx = colX, by;
        if (oneColumn) {
            by = (freeCenters && (NSUInteger)i < freeCenters.count) ? freeCenters[(NSUInteger)i].doubleValue - iconSize / 2.0 : startY + (CGFloat)i * (iconSize + gap);
        } else {   // quá nhiều nút cho một cột: từng cột đầy rồi sang cột kế bên phía trong
            NSInteger ci = i / perCol, ri = i % perCol;
            bx = rightColumn ? colX - (CGFloat)ci * (iconSize + colGap) : colX + (CGFloat)ci * (iconSize + colGap);
            by = topY + (CGFloat)ri * (iconSize + colGap);
        }
        CGRect frame = CGRectMake(round(bx), round(by), iconSize, iconSize);
        if (!CGRectEqualToRect(b.frame, frame)) b.frame = frame;
        AutoACApplyRowToolStyle(b);   // mọi cột (kể cả một nút) dùng viên kính chung cùng bề rộng D+4 như các khung khác; nút không tự vẽ kính riêng nên không chồng kính
        b.hidden = NO;
    }
    for (NSString *title in buttons) buttons[title].hidden = ![wanted containsObject:title];
    for (UIButton *b in buttons.allValues) if (!b.hidden && overlay.subviews.lastObject != b) [overlay bringSubviewToFront:b];
}

// Nút hẹn giờ: biểu tượng đặc và màu nhạt khi đang hẹn giờ, rỗng và trắng khi không
// Vòng xoay tải gốc của YouTube đang hiện trên lớp điều khiển (nếu có)
static BOOL AutoACNativeSpinnerShowing(UIView *root, int depth) {
    if (!root || depth > 6 || root.hidden || root.alpha < 0.1) return NO;
    if ([root isKindOfClass:UIActivityIndicatorView.class]) return [(UIActivityIndicatorView *)root isAnimating];
    const char *cn = class_getName(object_getClass(root));
    if (cn && root.window && (strcasestr(cn, "Spinner") || strcasestr(cn, "Loading") || strcasestr(cn, "Buffering") || strcasestr(cn, "Throbber"))
        && !strcasestr(cn, "AutoAC")) return YES;
    for (UIView *sub in root.subviews) if (AutoACNativeSpinnerShowing(sub, depth + 1)) return YES;
    return NO;
}
// Cờ BOOL "đang tải" mà nút Phát/Dừng gốc (hoặc view con của nó) có thể có
static BOOL AutoACProbeLoadingFlag(UIView *v, int depth) {
    if (!v || depth > 2) return NO;
    for (NSString *n in @[@"isLoading", @"loading", @"isBuffering", @"buffering", @"showsSpinner", @"isSpinning", @"spinning", @"showSpinner", @"isShowingSpinner"]) {
        SEL sel = NSSelectorFromString(n);
        if (![v respondsToSelector:sel]) continue;
        NSMethodSignature *sig = [v methodSignatureForSelector:sel];
        if (sig.numberOfArguments == 2 && strcmp(sig.methodReturnType, "B") == 0 && ((BOOL (*)(id, SEL))objc_msgSend)(v, sel)) return YES;
    }
    for (UIView *sub in v.subviews) if (AutoACProbeLoadingFlag(sub, depth + 1)) return YES;
    return NO;
}
// Video đang chờ dữ liệu: vòng xoay / cờ tải gốc, hoặc thời gian phát không nhích > 1,5 giây khi đáng ra đang phát
static BOOL AutoACPlayerLoading(BOOL playing) {
    static BOOL prevPlaying;
    static CFTimeInterval playingSince, spinnerAt;
    static BOOL spinner, flag;
    static NSString *nativeInfo;
    CFTimeInterval now = CACurrentMediaTime();
    UIView *overlay = AutoACTransportOverlay();
    UIControl *nativeBtn = overlay ? AutoACFirstControl(AutoACNativeTransport(overlay, @"playpause", [NSMutableArray array]), 2) : nil;
    NSString *label = (nativeBtn.accessibilityLabel ?: @"").lowercaseString;
    BOOL labelPause = [label containsString:@"pause"] || [label containsString:@"tạm dừng"];
    BOOL labelKnown = label.length > 0;
    // Nhãn của nút gốc chính là tín hiệu tải: "Video đang tải…" / "Video loading…" (xác nhận từ chẩn đoán trên máy)
    BOOL labelLoading = [label containsString:@"đang tải"] || [label containsString:@"loading"] || [label containsString:@"buffering"] || [label containsString:@"cargando"];
    // Nhãn không đọc được (nút gốc đang quay vòng xoay / không có nhãn) coi như đang phát
    BOOL wantsPlay = playing || labelPause || !labelKnown || labelLoading;
    if (wantsPlay && !prevPlaying) playingSince = now;
    prevPlaying = wantsPlay;
    if (now - spinnerAt > 0.3) {
        spinnerAt = now;
        UIView *root = overlay;
        for (int i = 0; i < 3 && root.superview; i++) root = root.superview;
        spinner = root ? AutoACNativeSpinnerShowing(root, 0) : NO;
        flag = nativeBtn ? AutoACProbeLoadingFlag(nativeBtn, 0) : NO;
        nativeInfo = nativeBtn ? [NSString stringWithFormat:@"%@ nhãn=\"%@\"", NSStringFromClass(nativeBtn.class), nativeBtn.accessibilityLabel ?: @""] : @"không tìm thấy nút gốc";
    }
    // Thời gian phát thật sự nhích hay không (YouTube vẫn báo nhịp khi đứng hình nên không dùng nhịp báo làm căn cứ)
    static double lastMedia = -1;
    static CFTimeInterval mediaMovedAt;
    static __weak id lastPlayer;
    id player = gPlayerVC;
    double media = -1;
    BOOL playerBuffering = NO;
    if (player) {
        for (NSString *n in @[@"currentVideoMediaTime", @"currentVideoTime", @"currentTime"]) {
            SEL sel = NSSelectorFromString(n);
            if ([player respondsToSelector:sel]) { media = ((double (*)(id, SEL))objc_msgSend)(player, sel); break; }
        }
        for (NSString *n in @[@"isBuffering", @"buffering", @"isRebuffering", @"isStalled", @"isLoading"]) {
            SEL sel = NSSelectorFromString(n);
            if ([player respondsToSelector:sel]) {
                NSMethodSignature *sig = [player methodSignatureForSelector:sel];
                if (sig.numberOfArguments == 2 && strcmp(sig.methodReturnType, "B") == 0 && ((BOOL (*)(id, SEL))objc_msgSend)(player, sel)) { playerBuffering = YES; break; }
            }
        }
    }
    if (player != lastPlayer || fabs(media - lastMedia) > 0.04 || !wantsPlay) {
        lastPlayer = player; lastMedia = media; mediaMovedAt = now;
    }
    if (gPlayPauseGuess >= 0 && now < gPlayPauseGuessUntil) return NO;   // vừa bấm: để biểu tượng đổi ngay
    BOOL stalled = wantsPlay && ((media >= 0 && now - MAX(mediaMovedAt, playingSince) > 1.5) ||
                                 (media < 0 && now - MAX(gLastTimeTickAt, playingSince) > 1.6));
    BOOL loading = labelLoading || spinner || flag || playerBuffering || stalled;
    static BOOL prevLoading;
    if (loading != prevLoading) { prevLoading = loading; AutoACTrace(loading ? "play button: loading on" : "play button: loading off"); }
    if ([kPrefs boolForKey:kDiagKey]) {
        gPlayPauseDiag = [NSString stringWithFormat:@"%@ · thời gian %.1f · đứng %.1fs · vòng xoay gốc %d · cờ nút %d · cờ player %d · tải %d",
                          nativeInfo ?: @"-", media, now - mediaMovedAt, spinner, flag, playerBuffering, loading];
    }
    return loading;
}
static void AutoACSetPlayPauseLoading(UIButton *b, BOOL loading) {
    UIActivityIndicatorView *sp = objc_getAssociatedObject(b, &kAutoACLoadingSpinnerKey);
    static BOOL lastLoading = NO;
    if (loading != lastLoading) {   // chỉ ghi khi vòng xoay đứng ≥ 1,5 giây (trước đây mỗi lần nháy đều ghi, nhật ký 200 dòng toàn dòng này)
        static CFAbsoluteTime loadStart = 0; static BOOL loggedStart = NO;
        lastLoading = loading;
        if (loading) { loadStart = CFAbsoluteTimeGetCurrent(); loggedStart = NO; }
        else if (CFAbsoluteTimeGetCurrent() - loadStart >= 1.5) AutoACAction(@"video hết chờ (tắt vòng xoay)");
        (void)loggedStart;
    }
    if (loading) {
        if (!sp) {
            sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
            sp.color = UIColor.whiteColor;
            sp.userInteractionEnabled = NO;
            sp.hidesWhenStopped = YES;
            objc_setAssociatedObject(b, &kAutoACLoadingSpinnerKey, sp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (sp.superview != b) [b addSubview:sp];
        sp.center = CGPointMake(CGRectGetMidX(b.bounds), CGRectGetMidY(b.bounds));
        sp.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        [sp startAnimating];
    } else if (sp) {
        [sp stopAnimating];
        [sp removeFromSuperview];
    }
}
void AutoACRefreshSleepButton(void) {
    NSString *title = AutoACT(@"Hẹn giờ");
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular];
    NSMutableArray<UIButton *> *sleepButtons = [NSMutableArray array];
    for (UIView *overlay in gControlsOverlays.allObjects) {
        UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, &kAutoACToolsKey))[title];
        if (b) [sleepButtons addObject:b];
        { const void *colKeys[] = {kAutoACLeftColKey, kAutoACRightColKey};
          for (int _ci = 0; _ci < 2; _ci++) {
            UIButton *bc = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, colKeys[_ci]))[title];
            if (bc) [sleepButtons addObject:bc];
          }
        }
    }
    for (UIView *bar in gBottomBars.allObjects) {
        UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(bar, kAutoACBottomToolsKey))[title];
        if (b) [sleepButtons addObject:b];
    }
    for (UIButton *b in sleepButtons) {
        [b setImage:AutoACSymbolImage(@"acg.sleep", cfg) forState:UIControlStateNormal];
        b.tintColor = AutoACSleepActive() ? [UIColor colorWithRed:0.62 green:0.66 blue:1.0 alpha:1] : UIColor.whiteColor;
    }
    // nút lặp video: biểu tượng "repeat.1" và màu xanh khi đang lặp
    NSString *loopTitle = AutoACT(@"Lặp video");
    BOOL loopOn = AutoACLoopActive();
    NSMutableArray<UIButton *> *loopButtons = [NSMutableArray array];
    for (UIView *overlay in gControlsOverlays.allObjects) {
        UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, &kAutoACToolsKey))[loopTitle];
        if (b) [loopButtons addObject:b];
        { const void *colKeys[] = {kAutoACLeftColKey, kAutoACRightColKey};
          for (int _ci = 0; _ci < 2; _ci++) {
            UIButton *bc = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, colKeys[_ci]))[loopTitle];
            if (bc) [loopButtons addObject:bc];
          }
        }
    }
    for (UIView *bar in gBottomBars.allObjects) {
        UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(bar, kAutoACBottomToolsKey))[loopTitle];
        if (b) [loopButtons addObject:b];
    }
    {   // nút Phát / Tạm dừng: đổi biểu tượng theo trạng thái nút gốc
        NSString *ppTitle = AutoACT(@"Phát / Dừng");
        BOOL ppPlaying = (gPlayPauseGuess >= 0 && CACurrentMediaTime() < gPlayPauseGuessUntil) ? (gPlayPauseGuess == 1) : AutoACTransportPlaying();
        BOOL ppLoading = AutoACPlayerLoading(ppPlaying);
        NSString *ppSymbol = ppLoading ? @"acg.loading" : (ppPlaying ? @"acg.pause" : @"acg.play");
        NSMutableArray<UIButton *> *pp = [NSMutableArray array];
        for (UIView *overlay in gControlsOverlays.allObjects) {
            UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, &kAutoACToolsKey))[ppTitle];
            if (b) [pp addObject:b];
            { const void *colKeys[] = {kAutoACLeftColKey, kAutoACRightColKey};
              for (int _ci = 0; _ci < 2; _ci++) {
                UIButton *bc = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, colKeys[_ci]))[ppTitle];
                if (bc) [pp addObject:bc];
              }
            }
        }
        for (UIView *bar in gBottomBars.allObjects) {
            UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(bar, kAutoACBottomToolsKey))[ppTitle];
            if (b) [pp addObject:b];
        }
        for (UIButton *b in pp) {
            if ([objc_getAssociatedObject(b, &kAutoACPlaySymbolKey) isEqual:ppSymbol]) continue;
            objc_setAssociatedObject(b, &kAutoACPlaySymbolKey, ppSymbol, OBJC_ASSOCIATION_COPY_NONATOMIC);
            if (ppLoading) {
                [b setImage:nil forState:UIControlStateNormal];
                AutoACSetPlayPauseLoading(b, YES);
            } else {
                AutoACSetPlayPauseLoading(b, NO);
                [b setImage:AutoACSymbolImage(ppSymbol, [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightRegular]) forState:UIControlStateNormal];
            }
        }
        if (pp.count > 0) {   // video đứng hình thì không còn nhịp thời gian: cần đồng hồ riêng để phát hiện và cập nhật
            static NSTimer *stallTimer;
            if (!stallTimer) {
                stallTimer = [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
                    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
                    UIView *ov = AutoACTransportOverlay();   // lớp điều khiển đang ẩn thì không cần quét: tiết kiệm CPU khi xem video
                    if (!ov || ov.hidden || ov.alpha < 0.05) return;
                    AutoACRefreshSleepButton();
                }];
                stallTimer.tolerance = 0.2;
            }
        }
    }
    for (UIButton *b in loopButtons) {
        [b setImage:AutoACSymbolImage(loopOn ? @"acg.loop.1" : @"acg.loop", cfg) forState:UIControlStateNormal];
        b.tintColor = loopOn ? [UIColor colorWithRed:0.45 green:0.92 blue:0.55 alpha:1] : UIColor.whiteColor;
    }
    {   // nút im lặng: loa gạch chéo màu cam khi đang tắt tiếng
        NSString *muteTitle = AutoACT(@"Im lặng");
        BOOL muted = AutoACMuteActive();
        NSMutableArray<UIButton *> *muteButtons = [NSMutableArray array];
        for (UIView *overlay in gControlsOverlays.allObjects) {
            UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, &kAutoACToolsKey))[muteTitle];
            if (b) [muteButtons addObject:b];
            { const void *colKeys[] = {kAutoACLeftColKey, kAutoACRightColKey};
              for (int _ci = 0; _ci < 2; _ci++) {
                UIButton *bc = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, colKeys[_ci]))[muteTitle];
                if (bc) [muteButtons addObject:bc];
              }
            }
        }
        for (UIView *bar in gBottomBars.allObjects) {
            UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(bar, kAutoACBottomToolsKey))[muteTitle];
            if (b) [muteButtons addObject:b];
        }
        for (UIButton *b in muteButtons) {
            [b setImage:AutoACSymbolImage(muted ? @"acg.mute" : @"acg.unmute", cfg) forState:UIControlStateNormal];
            b.tintColor = muted ? [UIColor colorWithRed:1.0 green:0.62 blue:0.30 alpha:1] : UIColor.whiteColor;
        }
    }
}

// Cập nhật biểu tượng nút Khoá màn hình trên tất cả overlay / cột / thanh dưới
static void AutoACRefreshScreenLockButton(void) {
    // Nút trên overlay luôn là ổ khoá ĐÓNG màu trắng (hành động = khoá). Khi đang khoá, overlay bị ẩn và chỉ còn nút MỞ KHOÁ của tấm chắn,
    // nên không bao giờ có hai biểu tượng khoá (đóng / mở, trắng / xanh) chồng lên nhau như trước.
    NSString *title = AutoACT(@"Khoá màn hình");
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular];
    NSMutableArray<UIButton *> *btns = [NSMutableArray array];
    for (UIView *overlay in gControlsOverlays.allObjects) {
        UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, &kAutoACToolsKey))[title];
        if (b) [btns addObject:b];
        { const void *colKeys[] = {kAutoACLeftColKey, kAutoACRightColKey};
          for (int _ci = 0; _ci < 2; _ci++) {
            UIButton *bc = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(overlay, colKeys[_ci]))[title];
            if (bc) [btns addObject:bc];
          }
        }
    }
    for (UIView *bar in gBottomBars.allObjects) {
        UIButton *b = ((NSDictionary<NSString *, UIButton *> *)objc_getAssociatedObject(bar, kAutoACBottomToolsKey))[title];
        if (b) [btns addObject:b];
    }
    for (UIButton *b in btns) {
        [b setImage:AutoACSymbolImage(@"acg.lock", cfg) forState:UIControlStateNormal];   // cùng ảnh chuẩn hoá như mọi icon Overlay (trước dùng ảnh SF thô nên lệch cỡ)
        b.tintColor = UIColor.whiteColor;
    }
}
// ── Overlay hàng dưới: cùng bộ nút, đặt bên trái nút toàn màn hình của thanh điều khiển phía dưới (theo cách YTVideoOverlay) ──
// Gọi objc_msgSend sai kiểu trả về (struct / số thay vì đối tượng) làm sập app khi YouTube đổi chữ ký hàm: luôn kiểm tra trước
 char AutoACReturnKind(id obj, SEL sel) {
    if (!obj || !sel) return 0;
    Method m = class_getInstanceMethod(object_getClass(obj), sel);
    if (!m) return 0;
    char t[16] = {0};
    method_getReturnType(m, t, sizeof(t));
    for (int i = 0; t[i]; i++) if (!strchr("rnNoORV", t[i])) return t[i];   // bỏ qualifier (const, in, out…)
    return 0;
}
id AutoACGetter(id obj, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    return ([obj respondsToSelector:sel] && AutoACReturnKind(obj, sel) == '@') ? ((id (*)(id, SEL))objc_msgSend)(obj, sel) : nil;
}

static BOOL AutoACControlShown(UIView *v) {
    return [v isKindOfClass:UIView.class] && v.window && !v.hidden && CGRectGetWidth(v.bounds) > 1;   // không xét alpha: độ mờ được đồng bộ riêng để hai hàng mờ cùng nhịp
}

// Tích độ mờ thật (presentation) từ `from` lên đến TRƯỚC `stop`; view ẩn → 0
static CGFloat AutoACChainOpacity(UIView *from, UIView *stop) {
    CGFloat a = 1;
    for (UIView *v = from; v && v != stop; v = v.superview) {
        if (v.hidden) return 0;
        CALayer *l = v.layer.presentationLayer ?: v.layer;
        a *= l.opacity;
    }
    return a;
}
static const void *kAutoACFSNameKey = &kAutoACFSNameKey;      // tên getter đã tìm ra nút (enter / exit / enterExit)
static UIView *AutoACFullscreenControl(UIView *bar) {
    for (NSString *name in @[@"enterFullscreenButton", @"exitFullscreenButton", @"enterExitFullscreenButton"]) {
        UIView *v = AutoACGetter(bar, name);
        if (AutoACControlShown(v)) {
            objc_setAssociatedObject(v, kAutoACFSNameKey, name, OBJC_ASSOCIATION_COPY_NONATOMIC);
            return v;
        }
    }
    return nil;
}

static void AutoACEnsureBottomRow(UIView *bar, BOOL alphaOnly);

// ── Nút toàn màn hình gốc: vẽ lại hoàn toàn ──
// Kính (của YouTube hoặc của AutoAC) nằm dưới cùng, đúng đường kính kPlayerToolSize. Icon do AutoAC tự vẽ (vòng tròn trắng + mũi tên mở/thu bên trong,
// y như các nút Overlay khác) nằm TRÊN CÙNG của nút nên không còn bị lớp kính che; icon gốc của YouTube được ẩn đi.
static const void *kAutoACFSIconKey = &kAutoACFSIconKey;      // UIImageView icon vòng tròn + thu/mở (trên cùng)
static const void *kAutoACFSBackKey = &kAutoACFSBackKey;      // nền kính do AutoAC vẽ (khi YouTube không có)
static UIView *AutoACFullscreenNativeCircle(UIView *fs) {
    NSMutableArray<UIView *> *cands = [NSMutableArray arrayWithArray:fs.subviews];
    for (UIView *sib in fs.superview.subviews) if (sib != fs) [cands addObject:sib];
    UIView *ownIcon = objc_getAssociatedObject(fs, kAutoACFSIconKey), *ownBack = objc_getAssociatedObject(fs, kAutoACFSBackKey);
    CGPoint fsCenter = fs.center;
    for (UIView *v in cands) {
        if (v == ownIcon || v == ownBack || v.hidden) continue;
        NSString *cn = NSStringFromClass(v.class);
        if (![cn containsString:@"Glass"] && ![cn containsString:@"Frosted"] && ![cn containsString:@"Effect"]) continue;
        CGFloat side = MAX(v.bounds.size.width, v.bounds.size.height);
        if (side < 20.0 || side > 72.0) continue;
        if (v.superview != fs && hypot(v.center.x - fsCenter.x, v.center.y - fsCenter.y) > 8.0) continue;
        return v;
    }
    return nil;
}
// Khôi phục alpha các UIImageView / UILabel bị ẩn trước đó (undo AutoACHideNativeGlyphs từ build cũ)
static void AutoACRestoreNativeGlyphs(UIView *root, UIView *skipA, UIView *skipB, UIView *skipC, int depth) {
    if (depth > 4) return;
    for (UIView *sub in root.subviews) {
        if (sub == skipA || sub == skipB || sub == skipC) continue;
        if ([sub isKindOfClass:UIVisualEffectView.class] || AutoACClassHas(sub, @[@"glass", @"frosted"])) continue;
        if ([sub isKindOfClass:UIImageView.class] || [sub isKindOfClass:UILabel.class]) {
            if (sub.alpha < 0.5f) sub.alpha = 1.0;
            continue;
        }
        AutoACRestoreNativeGlyphs(sub, skipA, skipB, skipC, depth + 1);
    }
}
static void AutoACEnsureFullscreenCircle(UIView *fs) {
    const CGFloat D = kPlayerToolSize;
    UIView *native = AutoACFullscreenNativeCircle(fs);
    // ── 1. Kính lỏng bật: thu vòng kính nút toàn màn hình về cỡ viên kính Overlay (D + 4) và thẳng cột ⚙️; kính tắt: nguyên bản YouTube ──
    BOOL glassFS = AutoACGlassOn(kGlassTopKey);
    if (!glassFS) {
        if (!CGAffineTransformIsIdentity(fs.transform) && fs.layer.animationKeys.count == 0) fs.transform = CGAffineTransformIdentity;
        if (native && native != fs && ![native isDescendantOfView:fs] && !CGAffineTransformIsIdentity(native.transform)) native.transform = CGAffineTransformIdentity;
    } else {
        CGFloat shiftX = [objc_getAssociatedObject(fs, kAutoACFSShiftKey) doubleValue];
        CGFloat side = native ? MAX(native.bounds.size.width, native.bounds.size.height) : MAX(CGRectGetWidth(fs.bounds), CGRectGetHeight(fs.bounds));
        CGFloat scale = side > 8 ? MIN(MAX((D + 4.0) / side, 0.5), 1.8) : 1.0;
        CGAffineTransform want = CGAffineTransformMake(scale, 0, 0, scale, shiftX, 0);
        if (!CGAffineTransformEqualToTransform(fs.transform, want)) fs.transform = want;
        if (native && native != fs && ![native isDescendantOfView:fs] && !CGAffineTransformEqualToTransform(native.transform, want)) native.transform = want;
    }
    // ── 2. Ẩn icon tuỳ chỉnh của AutoAC (nếu còn từ lần build cũ) ──
    UIImageView *oldIcon = objc_getAssociatedObject(fs, kAutoACFSIconKey);
    if (oldIcon && !oldIcon.hidden) oldIcon.hidden = YES;
    UIView *oldBack = objc_getAssociatedObject(fs, kAutoACFSBackKey);
    if (oldBack && !oldBack.hidden) oldBack.hidden = YES;
    // ── 3. Khôi phục icon gốc của YouTube ──
    if ([fs isKindOfClass:UIButton.class]) {
        UIImageView *iv = ((UIButton *)fs).imageView;
        if (iv && iv != oldIcon && iv.alpha < 0.5f) iv.alpha = 1.0;
        UILabel *tl = ((UIButton *)fs).titleLabel;
        if (tl && tl.alpha < 0.5f) tl.alpha = 1.0;
    }
    AutoACRestoreNativeGlyphs(fs, oldIcon, oldBack, native, 0);
    for (CALayer *layer in fs.layer.sublayers) {
        if (![layer.delegate isKindOfClass:UIView.class] && layer.hidden) layer.hidden = NO;
    }
    {   // ── 3b. Kính bật: vòng tròn trắng bọc icon, cùng cỡ nét với vòng của nút Overlay; kính tắt: gỡ vòng ──
        static const void *kRingKey = &kRingKey;
        UIView *ring = objc_getAssociatedObject(fs, kRingKey);
        if (!glassFS) {
            if (ring) { [ring removeFromSuperview]; objc_setAssociatedObject(fs, kRingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        } else {
            if (!ring) {
                ring = [[UIView alloc] init];
                ring.userInteractionEnabled = NO;
                ring.backgroundColor = UIColor.clearColor;
                ring.layer.borderColor = UIColor.whiteColor.CGColor;
                ring.layer.shadowColor = UIColor.blackColor.CGColor;
                ring.layer.shadowOpacity = 0.4f;
                ring.layer.shadowRadius = 1.0f;
                ring.layer.shadowOffset = CGSizeZero;
                objc_setAssociatedObject(fs, kRingKey, ring, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            CGFloat sc = hypot(fs.transform.a, fs.transform.b);
            if (sc < 0.1) sc = 1.0;
            CGFloat dia = round((D * kAutoACFSRingRatio + 2.0) / sc * 2.0) / 2.0, bw = 1.8 * D / 30.0 / sc;
            CGRect want = CGRectMake(CGRectGetMidX(fs.bounds) - dia / 2.0, CGRectGetMidY(fs.bounds) - dia / 2.0, dia, dia);
            if (ring.superview != fs) [fs addSubview:ring];
            if (!CGRectEqualToRect(ring.frame, want)) ring.frame = want;
            if (fabs(ring.layer.cornerRadius - dia / 2.0) > 0.01) ring.layer.cornerRadius = dia / 2.0;
            if (fabs(ring.layer.borderWidth - bw) > 0.01) ring.layer.borderWidth = bw;
            if (fs.subviews.lastObject != ring) [fs bringSubviewToFront:ring];
        }
    }
    // ── 4. Chẩn đoán ──
    static const void *kLoggedKey = &kLoggedKey;
    if (!objc_getAssociatedObject(fs, kLoggedKey)) {
        objc_setAssociatedObject(fs, kLoggedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGFloat cw = CGRectGetWidth(fs.bounds), ch = CGRectGetHeight(fs.bounds);
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (UIView *sub in fs.subviews) [names addObject:NSStringFromClass(sub.class)];
        AutoACEvent(AutoACT(@"toàn màn hình (gốc): %@ %.0fx%.0f · con: %@"), NSStringFromClass(fs.class), cw, ch, [names componentsJoinedByString:@","]);
    }
}

// Chẩn đoán chồng lấn: ảnh chụp cây view ở chân trình phát NGAY lúc đang toàn màn hình (trang Info mở lúc đó đã thoát toàn màn hình nên không thấy). Chỉ chạy khi bật Chẩn đoán, tối đa 1 lần / 1,2 s và 6 lần mỗi lần vào toàn màn hình.
static BOOL gSnapMotion = NO;                       // lần chụp do vùng vuốt (peekableView) đổi khung: bắt đúng lúc đang vuốt
static NSMutableArray<NSString *> *gMotionSnaps;    // 3 ảnh chụp lúc chuyển động gần nhất
static void AutoACSnapFullscreen(UIView *bar, UIView *peek, NSInteger layout) {
    BOOL motion = gSnapMotion; gSnapMotion = NO;
    static CFTimeInterval lastAt; static NSInteger lastLayout = -1; static NSMutableDictionary<NSNumber *, NSNumber *> *takenBy;
    static NSMutableDictionary<NSNumber *, NSNumber *> *seen;   // các giá trị layout đã gặp (bản YouTube mới có thể đổi số của chế độ toàn màn hình)
    if (!seen) seen = [NSMutableDictionary dictionary];
    seen[@(layout)] = @(seen[@(layout)].integerValue + 1);
    gLayoutsSeen = [seen description];
    if (layout == 1 || layout == 0) { lastLayout = layout; return; }   // 1 = thu nhỏ trong trang: chỉ chụp khi layout khác (toàn màn hình hoặc kiểu khác)
    if (!takenBy) takenBy = [NSMutableDictionary dictionary];
    if (lastLayout == 1 || lastLayout == 0 || lastLayout == -1) [takenBy removeAllObjects];   // vào lại toàn màn hình: chụp lại từ đầu, mỗi layout tối đa 4 lần
    lastLayout = layout;
    CFTimeInterval now = CACurrentMediaTime();
    NSUInteger taken = takenBy[@(layout)].unsignedIntegerValue;
    if (bar.window == nil || (motion ? now - lastAt < 0.4 : (taken >= 4 || now - lastAt < 1.0))) return;
    lastAt = now; if (!motion) takenBy[@(layout)] = @(++taken);
    UIWindow *w = bar.window;
    CGRect zone = CGRectMake(0, CGRectGetHeight(w.bounds) * 0.55, CGRectGetWidth(w.bounds), CGRectGetHeight(w.bounds) * 0.45);
    NSMutableString *out = [NSMutableString string];
    __block BOOL reel = NO;
    __block NSUInteger lines = 0, budget = 600;
    __block void (^walk)(UIView *, NSUInteger) = nil;
    __weak __block void (^weakWalk)(UIView *, NSUInteger) = nil;
    walk = ^(UIView *v, NSUInteger depth) {
        if (budget == 0 || lines >= 34 || depth > 14) return;
        budget--;
        if (v.hidden || v.alpha < 0.01) return;
        if (!reel && [NSStringFromClass(v.class) isEqualToString:@"YTReelWatchRootView"]) reel = YES;
        CGRect r = [v convertRect:v.bounds toView:w];
        BOOL big = CGRectGetWidth(r) > 30 && CGRectGetHeight(r) > 12;
        NSString *cn = NSStringFromClass(v.class);
        BOOL related = [cn containsString:@"Peek"] || [cn containsString:@"Related"] || [cn containsString:@"Suggest"] || [cn containsString:@"Carousel"] || [cn containsString:@"Overlay"];
        if (big && (CGRectIntersectsRect(r, zone) || related) && depth >= 2) {
            BOOL inPeek = [peek isKindOfClass:UIView.class] && [v isDescendantOfView:peek];
            BOOL ours = [v isKindOfClass:UIButton.class] && [v.accessibilityLabel isEqualToString:@"AutoAC"];
            [out appendFormat:@"%*s%@%@ %@ a%.2f%@%@\n", (int)MIN(depth, 12), "", ours ? @"[AutoAC] " : @"", NSStringFromClass(v.class), NSStringFromCGRect(r), v.alpha, inPeek ? @" ·peek" : @"", v.clipsToBounds ? @" ·clip" : @""];
            lines++;
        }
        for (UIView *sub in v.subviews) weakWalk(sub, depth + 1);
    };
    weakWalk = walk;
    walk(w, 0);
    walk = nil;
    [out insertString:[NSString stringWithFormat:@"layout %ld · lần %lu · %@ · cửa sổ %@ · peek %@ ty=%.0f\n", (long)layout, (unsigned long)taken, reel ? @"Shorts" : @"video thường", NSStringFromCGSize(w.bounds.size),
        [peek isKindOfClass:UIView.class] ? NSStringFromCGRect([peek convertRect:peek.bounds toView:w]) : @"-", [peek isKindOfClass:UIView.class] ? peek.transform.ty : 0.0] atIndex:0];
    // giữ ảnh mới nhất của TỪNG loại (layout + Shorts/video thường) để lần chụp sau không đè mất lần chụp lúc đang lỗi
    if (!gSnapByLayout) gSnapByLayout = [NSMutableDictionary dictionary];
    if (motion) {
        if (!gMotionSnaps) gMotionSnaps = [NSMutableArray array];
        [gMotionSnaps addObject:[@"[lúc chuyển động] " stringByAppendingString:out]];
        while (gMotionSnaps.count > 3) [gMotionSnaps removeObjectAtIndex:0];
    } else gSnapByLayout[@(layout * 2 + (reel ? 1 : 0))] = [out copy];
    NSMutableString *all = [NSMutableString string];
    for (NSNumber *k in [gSnapByLayout.allKeys sortedArrayUsingSelector:@selector(compare:)]) [all appendFormat:@"%@\n", gSnapByLayout[k]];
    for (NSString *m in gMotionSnaps) [all appendFormat:@"%@\n", m];
    gFullscreenSnap = [all copy];
}
static CGFloat AutoACClockLeft(UIView *overlay) {
    for (UIView *bar in gBottomBars.allObjects) {
        if (!bar.window || bar.window != overlay.window) continue;
        UIView *pk = AutoACGetter(bar, @"peekableView");
        UIView *cp = [pk isKindOfClass:UIView.class] ? [pk viewWithTag:kAutoACClockTag] : nil;
        if (cp && !cp.hidden && cp.window && CGRectGetWidth(cp.bounds) > 4) return CGRectGetMinX([overlay convertRect:cp.bounds fromView:cp]);
    }
    return -1;
}

static const void *kAutoACClockHidTsKey = &kAutoACClockHidTsKey;   // đánh dấu: AutoAC đã ẩn khung giờ gốc của YouTube
// Tìm khung giờ gốc "đã xem / tổng": theo tên lớp (WatchTimestamp…), không có thì theo nhãn chữ dạng "4:41 / 1:53:35".
// Duyệt rộng hơn bản cũ (120 view quá ít: các view AutoAC thêm vào trình phát làm khung giờ gốc nằm ngoài giới hạn nên khung giờ không bao giờ hiện)
static UIView *AutoACFindTimestampView(UIView *root, NSUInteger budget) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    UIView *textHit = nil;
    NSUInteger head = 0, visited = 0;
    while (head < queue.count && visited++ < budget) {
        UIView *v = queue[head++];
        for (UIView *sub in v.subviews) {
            if (sub.tag >= kAutoACClockTag && sub.tag <= kAutoACClockTag + 2) continue;   // viên thuốc giờ của chính AutoAC
            const char *cn = class_getName(object_getClass(sub));
            if (cn && !strcasestr(cn, "AutoAC") && (strcasestr(cn, "WatchTimestamp") || strcasestr(cn, "TimestampView"))) return sub;
            if (!textHit && [sub isKindOfClass:UILabel.class]) {
                NSString *t = ((UILabel *)sub).text;
                if (t.length >= 5 && t.length <= 24 && [t containsString:@" / "] && [t containsString:@":"]) textHit = sub;
            }
            if ([sub isKindOfClass:UIButton.class] && [sub.accessibilityLabel isEqualToString:@"AutoAC"]) continue;   // nút của AutoAC: không có gì để tìm bên trong
            [queue addObject:sub];
        }
    }
    return textHit;
}
// Viên thuốc thời gian duy nhất: "đã xem / tổng · giờ thực → giờ kết thúc". Thay khung WatchTimestampView gốc, cao bằng nút Overlay
static void AutoACUpdateClock(UIView *bar) {
    UIView *peek = AutoACGetter(bar, @"peekableView");
    if (![peek isKindOfClass:UIView.class] || !peek.window) return;
    static const void *kTsCacheKey = &kTsCacheKey;   // nhớ khung giờ gốc (tham chiếu yếu) để mỗi giây không phải duyệt lại cây view
    NSHashTable<UIView *> *cache = objc_getAssociatedObject(bar, kTsCacheKey);
    UIView *ts = cache.anyObject;
    if (ts && !(ts.window == peek.window && ([ts isDescendantOfView:peek] || [ts isDescendantOfView:bar]))) ts = nil;
    static const void *kTsMissKey = &kTsMissKey;   // lần tìm hụt gần nhất: không duyệt lại cây view mỗi lần bố cục
    if (!ts && CACurrentMediaTime() - [objc_getAssociatedObject(bar, kTsMissKey) doubleValue] > 0.7) {
        ts = AutoACFindTimestampView(peek, 1500);
        if (!ts) ts = AutoACFindTimestampView(bar, 800);
        if (ts) {
            if (!cache) { cache = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(bar, kTsCacheKey, cache, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            [cache removeAllObjects]; [cache addObject:ts];
        } else {
            objc_setAssociatedObject(bar, kTsMissKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            static BOOL loggedMiss = NO;
            if (!loggedMiss) { loggedMiss = YES; AutoACEvent(AutoACT(@"giờ: không tìm thấy khung thời gian gốc trong trình phát (%@)"), NSStringFromCGRect(peek.bounds)); }
        }
    }
    UIView *parent = ts.superview;
    UIView *pill = [parent viewWithTag:kAutoACClockTag];
    UILabel *lab = (UILabel *)[pill viewWithTag:kAutoACClockTag + 1];
    BOOL weHid = ts && objc_getAssociatedObject(ts, kAutoACClockHidTsKey) != nil;
    void (^restore)(void) = ^{ if (weHid) { ts.hidden = NO; objc_setAssociatedObject(ts, kAutoACClockHidTsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } };
    if (!ts || !parent || ![kPrefs boolForKey:kShowClockKey] || (ts.hidden && !weHid) || CGRectGetHeight(ts.frame) < 4 || CGRectGetHeight(bar.bounds) < 8) { pill.hidden = YES; restore(); return; }
    if (!pill) {
        pill = [[UIView alloc] init];
        pill.tag = kAutoACClockTag;
        pill.userInteractionEnabled = NO;
        lab = [[UILabel alloc] init];
        lab.tag = kAutoACClockTag + 1;
        lab.textAlignment = NSTextAlignmentCenter;
        lab.numberOfLines = 2;
        [pill addSubview:lab];
        [parent addSubview:pill];
    }
    // nền: kính lỏng mặc định của chức năng Kính lỏng (giống nút Overlay); tắt Kính lỏng thì nền đen mờ có viền
    BOOL glassOn = AutoACGlassOn(kGlassTopKey);
    UIVisualEffectView *glass = (UIVisualEffectView *)[pill viewWithTag:kAutoACClockTag + 2];
    if (glassOn && !glass) {   // khung giờ có viên kính riêng, cao D+4 như các khung khác
        glass = AutoACMakeGlassViewStyle(YES);
        glass.tag = kAutoACClockTag + 2;
        glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        glass.contentView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.30];
        [pill insertSubview:glass atIndex:0];
    } else if (!glassOn && glass) { [glass removeFromSuperview]; glass = nil; }
    glass.contentView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.52];   // nền tối hơn các nút khác để chữ giờ nổi rõ trên mọi video
    lab.layer.shadowColor = UIColor.blackColor.CGColor; lab.layer.shadowOpacity = 0.55f; lab.layer.shadowRadius = 1.5; lab.layer.shadowOffset = CGSizeMake(0, 0.5);
    pill.backgroundColor = glassOn ? UIColor.clearColor : [UIColor colorWithWhite:0 alpha:0.55];
    pill.layer.borderWidth = glassOn ? 0 : 0.5;
    pill.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
    static NSDateFormatter *fmt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ fmt = [[NSDateFormatter alloc] init]; fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; fmt.dateFormat = @"h:mm"; });   // 12 giờ, không giây, không hiện buổi (đã bỏ A/P)
    NSString *(^shortTime)(NSDate *) = ^NSString *(NSDate *d) {   // "10:00": chỉ giờ:phút
        fmt.timeZone = NSTimeZone.localTimeZone;   // formatter dùng lại nhiều lần: theo kịp khi người dùng đổi múi giờ
        return [fmt stringFromDate:d];
    };
    id player = gPlayerVC;
    double dur = AutoACPlayerDouble(player, @[@"currentVideoTotalMediaTime", @"currentVideoTotalTime", @"currentVideoDuration", @"totalMediaTime"]);
    double cur = AutoACPlayerDouble(player, @[@"currentVideoMediaTime", @"currentVideoTime"]);
    double rate = AutoACPlayerDouble(player, @[@"currentPlaybackRate", @"playbackRate", @"currentRate"]);
    if (rate < 0.1 || rate > 8) rate = 1;
    BOOL known = dur > 1 && dur < 172800 && cur >= 0 && cur <= dur + 1;
    NSDate *now = [NSDate date];
    NSString *nowText = shortTime(now);
    NSString *endText = nil;
    if (known) {
        NSDate *endDate = [now dateByAddingTimeInterval:MAX(0, dur - cur) / rate];
        endText = shortTime(endDate);
        NSCalendar *cal = NSCalendar.currentCalendar;   // kết thúc sang ngày khác (video dài quá 24h hoặc qua nửa đêm): thêm +1 ngày hoặc tương ứng
        NSInteger days = [cal components:NSCalendarUnitDay fromDate:[cal startOfDayForDate:now] toDate:[cal startOfDayForDate:endDate] options:0].day;
        if (days > 0) endText = [endText stringByAppendingFormat:@" +%ld", (long)days];
    }
    NSString *(^clock)(double) = ^NSString *(double t) {
        long v = (long)MAX(0, t);
        return dur >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", v / 3600, (v / 60) % 60, v % 60] : [NSString stringWithFormat:@"%ld:%02ld", v / 60, v % 60];
    };
    // chiều cao cố định bằng các nút Overlay dưới (chưa có nút thì 28); hai hàng chia đều chiều cao đó
    CGFloat h = kPlayerToolSize + 4.0;   // đúng chiều cao viên kính bọc hàng nút Overlay dưới (nút + 2×2pt đệm)
    CGFloat fs = known ? MIN(13.5, MAX(9, (h - 5) / 2.1)) : 14.0;   // chữ to hơn một cỡ
    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:fs weight:UIFontWeightBold];   // mọi số cùng một cỡ chữ
    NSAttributedString *(^piece)(NSString *, UIColor *) = ^NSAttributedString *(NSString *t, UIColor *c) {
        return [[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: c}];
    };
    UIColor *white = UIColor.whiteColor, *dim = [UIColor colorWithWhite:1 alpha:0.78];
    UIColor *yellow = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {   // cam: sáng/đậm theo nền kính
            return tc.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:1.0 green:0.80 blue:0.26 alpha:1]
                                                                    : [UIColor colorWithRed:0.93 green:0.40 blue:0.0 alpha:1];
        }], *green = [UIColor colorWithRed:1.0 green:0.42 blue:0.42 alpha:1];   // giờ thực xanh dương, giờ kết thúc đỏ
    NSAttributedString *(^build)(BOOL) = ^NSAttributedString *(BOOL withClock) {
        NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
        if (known) {
            if (withClock) {   // hàng trên: giờ thực → giờ kết thúc; hàng dưới: đã xem / tổng
                NSAttributedString *(^heavy)(NSString *, UIColor *) = ^NSAttributedString *(NSString *t, UIColor *c) {   // giờ thực / giờ kết thúc chữ đậm nhất
                    return [[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:fs weight:UIFontWeightHeavy], NSForegroundColorAttributeName: c}];
                };
                [as appendAttributedString:heavy(nowText, yellow)];
                [as appendAttributedString:piece(@" • ", dim)];
                [as appendAttributedString:heavy(endText, green)];
                [as appendAttributedString:piece(@"\n", white)];
            }
            [as appendAttributedString:piece(clock(cur), white)];
            [as appendAttributedString:piece(@" / ", dim)];
            [as appendAttributedString:piece(clock(dur), [UIColor colorWithWhite:1 alpha:0.95])];
        } else [as appendAttributedString:piece(nowText, yellow)];
        return as;
    };
    CGRect tf = ts.frame;
    CGFloat x = known ? CGRectGetMinX(tf) : CGRectGetMaxX(tf) + 8;
    CGFloat limit = CGRectGetWidth(parent.bounds) * 0.62;   // không lấn sang cụm nút bên phải; gặp nút chương cùng hàng thì dừng trước nó
    {   // chừa chỗ cho các nút Overlay dưới (mỗi nút một ô tối thiểu) + nút toàn màn hình: nhiều nút thì khung giờ tự rút gọn thay vì chen nhau
        NSUInteger nb = AutoACPlayerToolsForRow(YES).count;
        if (nb > 0) limit = MIN(limit, CGRectGetWidth(parent.bounds) - ((CGFloat)nb * (kPlayerToolSize + 8.0) + kPlayerToolSize + 22.0));   // chừa khe giữa khung giờ và viên kính hàng nút
    }
    for (UIView *sib in parent.subviews) {
        if (sib == pill || sib == ts || sib.hidden || sib.alpha < 0.01 || CGRectGetHeight(sib.frame) < 4 || CGRectGetWidth(sib.frame) < 50) continue;   // chỉ tên chương (rộng) mới chặn; nút mũi tên nhỏ sát giờ thì bỏ qua
        CGRect r = sib.frame;
        if (fabs(CGRectGetMidY(r) - CGRectGetMidY(tf)) > CGRectGetHeight(tf) * 0.7) continue;
        if (CGRectGetMinX(r) > CGRectGetMinX(tf) + 20 && CGRectGetMinX(r) - 6 < limit) limit = CGRectGetMinX(r) - 6;
    }
    NSAttributedString *text = build(YES);
    lab.attributedText = text;
    CGFloat w = ceil([lab sizeThatFits:CGSizeMake(400, h)].width) + 16;
    if (known && x + w > limit) {   // không đủ chỗ: rút gọn còn "đã xem / tổng"
        text = build(NO);
        lab.attributedText = text;
        w = ceil([lab sizeThatFits:CGSizeMake(400, h)].width) + 16;
    }
    CGRect f = CGRectMake(x, known ? CGRectGetMaxY(tf) - h : CGRectGetMidY(tf) - h / 2, w, h);
    {   // cùng đường tâm ngang với hàng nút Overlay dưới và nút toàn màn hình
        UIView *fsv = AutoACFullscreenControl(bar);
        if (fsv && fsv.window && !fsv.hidden && CGRectGetHeight(fsv.bounds) > 4) {
            CGRect fr = [parent convertRect:fsv.bounds fromView:fsv];
            if (fabs(CGRectGetMidY(fr) - CGRectGetMidY(f)) < 30) f.origin.y = round(CGRectGetMidY(fr) - h / 2.0);
        }
    }   // hai hàng: đáy viên thuốc thẳng đáy khung giờ gốc
    {   // cùng tâm dọc với nút toàn màn hình: viên kính chung của hàng dưới có độ cao đều từ khung giờ đến nút cuối
        UIView *fsv = AutoACFullscreenControl(bar);
        if (AutoACControlShown(fsv)) {
            CGRect fr = [parent convertRect:fsv.bounds fromView:fsv];
            if (!CGRectIsEmpty(fr) && fabs(CGRectGetMidY(fr) - CGRectGetMidY(f)) < 30.0) f.origin.y = round(CGRectGetMidY(fr) - h / 2.0);
        }
    }
    if (known) {
        if (!ts.hidden) { ts.hidden = YES; objc_setAssociatedObject(ts, kAutoACClockHidTsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }   // viên thuốc này thay khung giờ gốc
    } else restore();
    pill.hidden = NO;
    CGFloat radius = h / 2;
    pill.layer.cornerRadius = radius;
    pill.clipsToBounds = !glassOn;
    if (!CGRectEqualToRect(pill.frame, f)) pill.frame = f;
    lab.frame = pill.bounds;
    if (glass) AutoACShapeGlass(glass, pill.bounds);
    if (fabs(pill.alpha - ts.alpha) > 0.01) pill.alpha = ts.alpha;   // cùng nhịp ẩn/hiện với thanh điều khiển
}

@implementation AutoACBottomSync
- (void)tick:(CADisplayLink *)link {
    @autoreleasepool {
        UIView *bar = self.bar;
        if (!bar || !bar.window) {
            [link invalidate];
            if (bar) objc_setAssociatedObject(bar, kAutoACBottomLinkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;   // app ở nền: không cần bố trí lại
        AutoACEnsureBottomRow(bar, YES);   // chỉ đồng bộ độ mờ với nút toàn màn hình để hai hàng ẩn/hiện cùng nhịp
        {   NSInteger want = gBottomFading ? 60 : 10;
            if (link.preferredFramesPerSecond != want) link.preferredFramesPerSecond = want; }
        if (gBottomFading) return;   // đang mờ dần: chỉ đồng bộ độ mờ, việc định kỳ để sau
        // ~mỗi 2 giây bố trí lại cưỡng bức: cụm icon gốc cạnh nút toàn màn hình có thể đổi vị trí sau khi đổi cỡ trình phát mà chữ ký không thấy
        if ([kPrefs boolForKey:kDiagKey] && [bar respondsToSelector:NSSelectorFromString(@"layout")] &&
            ((NSInteger (*)(id, SEL))objc_msgSend)(bar, NSSelectorFromString(@"layout")) == 3) {   // đang toàn màn hình: vùng vuốt đổi khung = đang vuốt, chụp lại cây view
            UIView *pk = AutoACGetter(bar, @"peekableView");
            if ([pk isKindOfClass:UIView.class] && pk.window) {
                CGRect cur = [pk convertRect:pk.bounds toView:pk.window];
                // chữ ký: khung vùng vuốt + số view con hiển thị của YTWatchView (thẻ / bảng trượt lên lúc vuốt làm số này đổi)
                NSMutableString *sig = [NSStringFromCGRect(cur) mutableCopy];
                BOOL rotating = NO;
                for (UIView *v = bar; v; v = v.superview) {
                    if ([NSStringFromClass(v.class) isEqualToString:@"YTWatchView"]) {
                        CGSize ws = pk.window.bounds.size;
                        rotating = (CGRectGetWidth(v.bounds) > CGRectGetHeight(v.bounds)) != (ws.width > ws.height);   // khung YouTube và cửa sổ lệch hướng = đang xoay
                        NSUInteger vis = 0; for (UIView *c in v.subviews) if (!c.hidden && c.alpha > 0.01) vis++;
                        [sig appendFormat:@"|%lu/%lu", (unsigned long)vis, (unsigned long)v.subviews.count];
                        break;
                    }
                }
                if (![sig isEqualToString:self.lastSig]) {
                    BOOL first = self.lastSig == nil;
                    self.lastSig = sig;
                    if (!first && !rotating && CGRectGetWidth(cur) >= CGRectGetHeight(cur)) { gSnapMotion = YES; AutoACSnapFullscreen(bar, pk, 3); }   // bỏ qua lúc đang xoay màn hình (vùng vuốt bị xoay dọc)
                }
            }
        }
        self.n++;
        if (self.n % 10 == 0) AutoACUpdateClock(bar);   // mỗi ~1 giây
        if (self.n % 20 == 0) {
            objc_setAssociatedObject(bar, kAutoACBottomSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            AutoACEnsureBottomRow(bar, NO);
        }
    }
}
@end

// Ẩn vòng kính gốc bằng mặt nạ rỗng: YouTube có đặt lại alpha thì vẫn không hiện lại, nên không nhấp nháy
static void AutoACHideNativeCircle(UIView *fs, BOOL hide) {
    static const void *kMaskedKey = &kMaskedKey;
    UIView *old = objc_getAssociatedObject(fs, kMaskedKey);
    UIView *nat = hide ? AutoACFullscreenNativeCircle(fs) : nil;
    if (nat == fs) nat = nil;
    if (old && old != nat) old.maskView = nil;
    if (nat && !nat.maskView) nat.maskView = [[UIView alloc] initWithFrame:CGRectZero];
    objc_setAssociatedObject(fs, kMaskedKey, nat, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Một viên kính bọc hàng nút dưới và nút toàn màn hình. Kính phải nằm DƯỚI cả hai, kể cả khi nút toàn màn hình
// không cùng view cha với hàng nút (toàn màn hình: nút của AutoAC nằm trong peekableView).
static void AutoACBottomGlass(UIView *bar, UIView *host, UIView *fs, NSArray<UIButton *> *buttons, CGFloat left) {
    NSMutableArray<UIButton *> *shown = [NSMutableArray array];
    CGFloat alpha = 0;
    for (UIButton *b in buttons) if (!b.hidden && b.superview == host) { [shown addObject:b]; alpha = MAX(alpha, b.alpha); }
    if (!shown.count || !AutoACGlassOn(kGlassTopKey)) return;

    UIView *common = host;
    while (common && ![fs isDescendantOfView:common]) common = common.superview;
    if (!common) return;
    alpha *= AutoACChainOpacity(host, common);   // nút nằm trong host, kính nằm trong common: kính phải tự mang phần độ mờ của các view giữa host và common

    static const void *kLastFSKey = &kLastFSKey;   // khung hợp lệ gần nhất: lúc đang chạy hiệu ứng thì dùng lại, tránh viên kính co giãn liên tục
    CGRect fr = [common convertRect:fs.bounds fromView:fs];
    if (!CGRectIsEmpty(fr) && fr.origin.x > 0) objc_setAssociatedObject(bar, kLastFSKey, [NSValue valueWithCGRect:fr], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else fr = [objc_getAssociatedObject(bar, kLastFSKey) CGRectValue];
    if (CGRectIsEmpty(fr)) return;

    NSMutableArray<NSValue *> *rects = [NSMutableArray array];
    // khung giờ và nút toàn màn hình có kính riêng: viên kính hàng dưới chỉ bọc các nút Overlay dưới
    for (UIButton *b in shown) [rects addObject:[NSValue valueWithCGRect:[common convertRect:b.frame fromView:host]]];

    UIView *below = nil;   // view con thấp nhất của common đang chứa hàng nút
    NSMutableArray<UIView *> *targets = [NSMutableArray arrayWithArray:shown];
    for (UIView *t in targets) {
        UIView *v = t;
        while (v.superview && v.superview != common) v = v.superview;
        if (v.superview != common) continue;
        if (!below || [common.subviews indexOfObject:v] < [common.subviews indexOfObject:below]) below = v;
    }
    AutoACRowGlassPut([NSString stringWithFormat:@"b%p", bar], @"bottom", common, rects, alpha, below, NO);
}

// Kính tròn riêng cho nút toàn màn hình (giống nút ⌄): cùng cỡ D+4, không phụ thuộc hàng nút dưới
static void AutoACFullscreenGlass(UIView *bar, UIView *fs, CGFloat alpha) {
    // Nút toàn màn hình giữ vòng kính GỐC của YouTube (khôi phục, không che mặt nạ, không dựng kính thứ hai) → hết chồng lớp, hết nhấp nháy
    AutoACHideNativeCircle(fs, NO);
}

static void AutoACEnsureBottomRow(UIView *bar, BOOL alphaOnly) {
    AutoACUpdateToolSize(bar);
    NSMutableDictionary<NSString *, UIButton *> *buttons = objc_getAssociatedObject(bar, kAutoACBottomToolsKey);
    NSArray<NSDictionary *> *tools = AutoACPlayerToolsForRow(YES);
    UIView *fs = AutoACFullscreenControl(bar);
    NSInteger layout = 0;
    SEL layoutSel = NSSelectorFromString(@"layout");
    if ([bar respondsToSelector:layoutSel]) layout = ((NSInteger (*)(id, SEL))objc_msgSend)(bar, layoutSel);
    UIView *peek = AutoACGetter(bar, @"peekableView");
    UIView *host = (layout == 3 && [peek isKindOfClass:UIView.class]) ? peek : bar;   // toàn màn hình: các nút nằm trong peekableView
    if (!alphaOnly) {
        static NSInteger lastBottomLayout = -99;
        if (layout != lastBottomLayout) { AutoACAction(@"thanh dưới trình phát: layout %ld → %ld", (long)(lastBottomLayout == -99 ? -1 : lastBottomLayout), (long)layout); lastBottomLayout = layout; }
    }
    if (!alphaOnly && [kPrefs boolForKey:kDiagKey]) AutoACSnapFullscreen(bar, peek, layout);
    static const void *kLastFSSeenKey = &kLastFSSeenKey, *kLastGoodKey = &kLastGoodKey, *kForceFullKey = &kForceFullKey;
    CFTimeInterval nowT = CACurrentMediaTime();
    if (fs) objc_setAssociatedObject(bar, kLastFSSeenKey, @(nowT), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (alphaOnly && fs && tools.count) {   // nhịp nhẹ không bao giờ hiện lại nút đã ẩn: có nút thiếu/ẩn thì chuyển sang bố trí đầy đủ (tối đa 4 lần/giây)
        BOOL missing = NO;
        for (NSDictionary *tool in tools) {
            UIButton *e = buttons[tool[@"title"]];
            if (!e || e.hidden || e.superview != host) { missing = YES; break; }
        }
        if (missing && nowT - [objc_getAssociatedObject(bar, kForceFullKey) doubleValue] > 0.25) {
            objc_setAssociatedObject(bar, kForceFullKey, @(nowT), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            alphaOnly = NO;
        }
    }
    if (fs) AutoACEnsureFullscreenCircle(fs);   // luôn đồng bộ cỡ và vòng tròn của nút toàn màn hình, kể cả khi hàng dưới không có nút Overlay
    if (!objc_getAssociatedObject(bar, kAutoACBottomLinkKey)) {
        AutoACBottomSync *sync = [AutoACBottomSync new];
        sync.bar = bar;
        CADisplayLink *link = [CADisplayLink displayLinkWithTarget:sync selector:@selector(tick:)];
        link.preferredFramesPerSecond = 10;
        [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        objc_setAssociatedObject(bar, kAutoACBottomLinkKey, sync, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!alphaOnly) AutoACUpdateClock(bar);
    if (!fs) {
        // YouTube đổi nút toàn màn hình qua lại / ẩn thoáng qua: giữ nguyên hàng dưới (không ẩn rồi chờ 2 giây mới hiện lại → nháy)
        if (nowT - [objc_getAssociatedObject(bar, kLastFSSeenKey) doubleValue] < 0.8) return;
        for (UIButton *b in buttons.allValues) b.hidden = YES;
        AutoACRowGlassBegin();
        AutoACRowGlassEnd([NSString stringWithFormat:@"b%p", bar]);
        return;
    }
    // độ mờ thực đang hiển thị của nút toàn màn hình (kể cả lúc YouTube chạy hiệu ứng ẩn).
    // Ở chế độ ngang nút toàn màn hình nằm trong thanh, còn các nút AutoAC nằm trong peekableView (con của thanh): view cha chung là thanh.
    // Các nút đã tự chịu độ mờ của host → chỉ bù phần chênh, không nhân độ mờ của thanh hai lần (nguyên nhân nháy khi điều khiển ẩn/hiện)
    UIView *commonAnc = host;
    while (commonAnc && ![fs isDescendantOfView:commonAnc]) commonAnc = commonAnc.superview;
    if (!commonAnc) commonAnc = host;
    CGFloat fsOp = AutoACChainOpacity(fs, commonAnc), hostOp = AutoACChainOpacity(host, commonAnc);
    CGFloat alpha = hostOp > 0.02 ? MIN(1.0, fsOp / hostOp) : fsOp;
    gBottomFading = (fsOp > 0.01 && fsOp < 0.99) || (hostOp > 0.01 && hostOp < 0.99) || [fs.layer animationForKey:@"opacity"] != nil;
    for (UIButton *b in buttons.allValues) {
        if (b.hidden) continue;
        if (fabs(b.alpha - alpha) > 0.01) b.alpha = alpha;
        b.userInteractionEnabled = alpha > 0.05;
    }
    if (!alphaOnly && fs.superview && bar.window && fs.layer.animationKeys.count == 0) {   // thẳng cột ⚙️: độ dịch tính từ vị trí GỐC (không phụ thuộc transform hiện tại) nên không dao động; không đụng khi nút đang chạy hiệu ứng
        CGFloat gx = 0, gs = 0;
        if (AutoACTopGrid(bar.window, &gx, &gs)) {
            CGFloat gxHost = [host convertPoint:CGPointMake(gx, 0) fromView:bar.window].x;
            CGFloat baseX = [host convertPoint:fs.center fromView:fs.superview].x;
            CGFloat want = gxHost - baseX;
            CGFloat old = [objc_getAssociatedObject(fs, kAutoACFSShiftKey) doubleValue];
            if (fabs(want) > 40.0) want = old;   // số đo bất thường (đang xoay/chạy hiệu ứng): giữ giá trị cũ, không nhảy về 0 rồi nhảy lại → hết lệch lúc lắc
            if (fabs(want - old) > 1.0) objc_setAssociatedObject(fs, kAutoACFSShiftKey, @(round(want * 2.0) / 2.0), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    if (tools.count == 0) {
        for (UIButton *b in buttons.allValues) b.hidden = YES;
        AutoACRowGlassBegin();
        AutoACFullscreenGlass(bar, fs, alpha);
        AutoACRowGlassEnd([NSString stringWithFormat:@"b%p", bar]);
        return;
    }
    CGFloat clockRight = 10.0;   // mép phải khung giờ AutoAC (cùng hàng): nút và kính hàng dưới không được đè lên
    {
        UIView *pk = AutoACGetter(bar, @"peekableView");
        UIView *cp = [pk isKindOfClass:UIView.class] ? [pk viewWithTag:kAutoACClockTag] : nil;
        if (cp && !cp.hidden && cp.window && CGRectGetWidth(cp.bounds) > 4) {
            CGRect cr = [host convertRect:cp.bounds fromView:cp];
            CGRect fr = [host convertRect:fs.bounds fromView:fs];
            if (fabs(CGRectGetMidY(cr) - CGRectGetMidY(fr)) < 30) clockRight = MAX(clockRight, CGRectGetMaxX(cr) + 8.0);
        }
        // tên phân cảnh của YouTube (cùng hàng, ngay sau đồng hồ): hiện thì nút dưới phải tránh nó, hết phân cảnh thì tự co lại
        UIView *chap = nil;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:[pk isKindOfClass:UIView.class] ? pk : bar];
        for (NSUInteger visited = 0; q.count && visited < 120 && !chap; visited++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if ([v.accessibilityIdentifier isEqualToString:@"id.player.current.chapter.title.view"]) { chap = v; break; }
            [q addObjectsFromArray:v.subviews];
        }
        if (chap && !chap.hidden && chap.alpha > 0.05 && chap.window && CGRectGetWidth(chap.bounds) > 8) {
            CGRect cr2 = [host convertRect:chap.bounds fromView:chap];
            CGRect fr = [host convertRect:fs.bounds fromView:fs];
            if (fabs(CGRectGetMidY(cr2) - CGRectGetMidY(fr)) < 30 && CGRectGetMaxX(cr2) < CGRectGetMinX(fr)) clockRight = MAX(clockRight, CGRectGetMaxX(cr2) + 8.0);
        }
    }
    AutoACRowGlassBegin();
    AutoACBottomGlass(bar, host, fs, buttons.allValues, clockRight);
    AutoACFullscreenGlass(bar, fs, alpha);
    AutoACRowGlassEnd([NSString stringWithFormat:@"b%p", bar]);
    if (alphaOnly) return;

    CGRect fsRect = [host convertRect:fs.bounds fromView:fs];
    if (CGRectIsEmpty(fsRect) || fsRect.origin.x <= 0 || fsRect.origin.y < -4) {
        if (nowT - [objc_getAssociatedObject(bar, kLastGoodKey) doubleValue] < 0.8) return;   // khung nút đang chạy hiệu ứng: giữ nguyên, đừng ẩn
        for (UIButton *b in buttons.allValues) b.hidden = YES;
        return;
    }
    objc_setAssociatedObject(bar, kLastGoodKey, @(nowT), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!buttons) {
        buttons = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(bar, kAutoACBottomToolsKey, buttons, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL portraitNow = bar.window && CGRectGetWidth(bar.window.bounds) < CGRectGetHeight(bar.window.bounds);   // dọc: hàng dưới tối đa 5 icon, xếp đều theo bước gốc
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%p|%.0f,%.0f,%.0f,%.0f|%.0f|C%.0f|", host, fsRect.origin.x, fsRect.origin.y, fsRect.size.width, fsRect.size.height, gAutoACToolStep, clockRight];
    [sig appendString:AutoACGlassOn(kGlassTopKey) ? @"G|" : @"-|"];
    { CGFloat ccSig = 0; if (bar.window && AutoACTopCCX(bar.window, &ccSig)) [sig appendFormat:@"CC%.0f|", ccSig]; }
    [sig appendFormat:@"T%.0f|P%d|", kPlayerToolSize, portraitNow];
    NSArray<NSNumber *> *freeFracs = nil;
    NSArray<NSDictionary *> *freeTools = AutoACToolsByFrac(tools, 1, &freeFracs);   // nil = chưa chỉnh vị trí tự do: giữ cách căn giữa cũ
    if (freeTools) for (NSNumber *f in freeFracs) [sig appendFormat:@"F%.3f|", f.doubleValue];
    BOOL allPresent = YES;
    NSSet<NSString *> *botWanted = objc_getAssociatedObject(bar, kAutoACBotWantedKey);
    for (NSDictionary *tool in tools) {
        [sig appendString:tool[@"title"]];
        UIButton *existing = buttons[tool[@"title"]];
        BOOL shouldShow = !botWanted || [botWanted containsObject:tool[@"title"]];   // nút dư vì thiếu chỗ ẩn chủ ý: không tính là thiếu
        if (!existing || existing.superview != host || (existing.hidden && shouldShow)) allPresent = NO;
    }
    if (allPresent && [sig isEqualToString:objc_getAssociatedObject(bar, kAutoACBottomSigKey) ?: @""]) return;
    objc_setAssociatedObject(bar, kAutoACBottomSigKey, [sig copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // mép trái của cụm icon gốc đang nằm sát nút toàn màn hình (CC, tắt tiếng...): các nút của AutoAC xếp tiếp về bên trái
    NSMutableSet<UIView *> *ours = [NSMutableSet setWithArray:buttons.allValues];
    NSMutableArray<NSValue *> *near = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:host];
    NSUInteger visited = 0;
    while (queue.count && visited++ < 300) {
        UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
        for (UIView *sub in v.subviews) {
            if ([ours containsObject:sub] || sub.hidden || sub.alpha < 0.01 || sub == fs) continue;
            CGRect r = [host convertRect:sub.bounds fromView:sub];
            CGFloat cw = CGRectGetWidth(r), ch = CGRectGetHeight(r);
            if (cw >= 16 && cw <= 64 && ch >= 16 && ch <= 64 && fabs(CGRectGetMidY(r) - CGRectGetMidY(fsRect)) < 14 &&
                CGRectGetMaxX(r) <= CGRectGetMinX(fsRect) + 2) {
                [near addObject:[NSValue valueWithCGRect:r]];
            } else if (cw > 64 || ch > 64) {
                [queue addObject:sub];
            }
        }
    }
    [near sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) {
        CGFloat x = CGRectGetMaxX(a.CGRectValue), y = CGRectGetMaxX(b.CGRectValue);
        return x > y ? NSOrderedAscending : (x < y ? NSOrderedDescending : NSOrderedSame);
    }];
    CGFloat edge = CGRectGetMinX(fsRect), anchorMid = CGRectGetMidX(fsRect);   // anchorMid: tâm icon ngoài cùng bên trái của cụm gốc
    NSMutableArray<NSNumber *> *clusterMids = [NSMutableArray arrayWithObject:@(anchorMid)];
    for (NSValue *v in near) {
        CGRect r = v.CGRectValue;
        if (CGRectGetMaxX(r) > edge + 2) continue;
        if (edge - CGRectGetMaxX(r) < 24) { edge = CGRectGetMinX(r); anchorMid = CGRectGetMidX(r); [clusterMids addObject:@(anchorMid)]; } else break;
    }
    UIView *multi = AutoACGetter(bar, @"multiFeedElementView");
    if (AutoACControlShown(multi)) {
        CGRect mr = [host convertRect:multi.bounds fromView:multi];
        if (CGRectGetMinX(mr) < edge) { edge = CGRectGetMinX(mr); anchorMid = CGRectGetMidX(mr); [clusterMids addObject:@(anchorMid)]; }
    }

    // cùng bước với hàng trên (đo từ cột icon gốc cạnh bánh răng); chưa đo được thì lấy bước giữa hai icon gốc cạnh nhau ở hàng dưới, cuối cùng 46
    CGFloat step = AutoACMeasureTopStep(bar.window);
    if (step > 0) gAutoACToolStep = step; else step = gAutoACToolStep;
    if (step <= 0 && clusterMids.count > 1) step = AutoACColumnsStep(@[clusterMids[clusterMids.count - 2], clusterMids.lastObject]);
    if (step <= 0) step = kPlayerToolSize + 8.0;
    step = MAX(step, kPlayerToolSize + 6.0);   // hai nút không bao giờ chồng nhau
    {   // cột đầu tiên của hàng dưới rơi đúng ô lưới của hàng trên (gốc ở bánh răng), không nằm đè lên cụm icon gốc
        CGFloat gx = 0, topStep = 0;
        if (bar.window && AutoACTopGrid(bar.window, &gx, &topStep) && topStep > 0) {
            step = topStep;
            CGFloat wanted = anchorMid - step;
            CGFloat wx = [host convertPoint:CGPointMake(wanted, 0) toView:bar.window].x;
            NSInteger n = (NSInteger)llround((gx - wx) / step);
            CGFloat snapped = gx - (CGFloat)n * step;
            if (snapped > wx + 2.0) snapped -= step;   // không bao giờ lấn sang phải vào cụm icon gốc
            if (fabs(snapped - wx) < step * 0.45) anchorMid = [host convertPoint:CGPointMake(snapped, 0) fromView:bar.window].x + step;
        }
    }
    // Dàn đều hàng dưới theo chiều ngang (mọi vị trí): căn giữa trong trình phát thay vì chỉ bên phải
    CGFloat size = kPlayerToolSize, y = CGRectGetMidY(fsRect) - size / 2;
    CGFloat hostW = CGRectGetWidth(host.bounds);
    CGFloat groupW_ = tools.count > 0 ? (CGFloat)(tools.count - 1) * step + size : size;
    (void)hostW; (void)groupW_;
    CGFloat ccLeft = anchorMid - step - size / 2.0;   // cột ngay bên trái nút toàn màn hình = cột CC: mép phải kính hàng dưới thẳng cột với CC
    CGFloat rightAlignedX = ccLeft - (CGFloat)MAX((NSInteger)tools.count - 1, 0) * step;
    CGFloat startX = round(MAX(rightAlignedX, clockRight));
    NSMutableSet<NSString *> *wanted = [NSMutableSet set];
    NSUInteger botIdx = 0;
    NSArray<NSDictionary *> *drawTools = freeTools ?: tools;
    NSArray<NSNumber *> *freeCenters = nil;
    if (freeTools) {   // vị trí tự do: từ mép trái trình phát đến sát cụm icon gốc cạnh nút toàn màn hình
        CGFloat minC = clockRight + size / 2.0;
        CGFloat gapStep = step;   // cùng bước với hàng trên và hai cột dọc
        CGFloat maxC = MAX(anchorMid, minC + gapStep);   // ô cuối của lưới chính là nút toàn màn hình (ô 0): khoảng cách icon cuối ↔ toàn màn hình bằng mọi khoảng khác
        // vùng đặt tự do trải từ sát mép khung giờ đến nút toàn màn hình (đúng như bảng demo): không co theo số icon, nếu không ô xa nhất bị kẹp về giữa hàng
        NSMutableArray<NSNumber *> *offs = [NSMutableArray arrayWithObject:@0];   // phần tử đầu = nút toàn màn hình (ô 0)
        // bảng demo chỉ có `board` ô; trình phát thật (nhất là toàn màn hình ngang) có nhiều ô hơn: nút ở nửa trái của bảng bám mép trái khung giờ, nửa phải bám nút toàn màn hình
        NSInteger board = kOverlayBoardBottom;
        NSInteger cellsReal = (NSInteger)floor(MAX(maxC - minC, 0.0) / gapStep + 0.001) + 1;   // số ô đúng bước gốc (ô 0 là nút toàn màn hình)
        if ((NSInteger)freeFracs.count > MAX(cellsReal - 1, 1) && freeFracs.count == drawTools.count) {   // thiếu chỗ: giữ các nút gần toàn màn hình, ẩn nút xa nhất
            NSRange keep = NSMakeRange(freeFracs.count - (NSUInteger)MAX(cellsReal - 1, 1), (NSUInteger)MAX(cellsReal - 1, 1));
            freeFracs = [freeFracs subarrayWithRange:keep];
            drawTools = [drawTools subarrayWithRange:keep];
        }
        NSInteger Mreal = MAX(cellsReal, (NSInteger)freeFracs.count + 1);
        NSSet<NSNumber *> *runBot = AutoACFirstSlotRun(freeFracs);
        for (NSNumber *f in freeFracs) {
            NSInteger fv = f.integerValue;
            if (fv < 0) { [offs addObject:@(-1)]; continue; }
            if (fv >= (board + 1) / 2 && ![runBot containsObject:f]) fv = MAX(Mreal - 2 - MAX(board - 1 - fv, 0), 0);
            [offs addObject:@(fv + 1)];
        }
        NSArray<NSNumber *> *allC = AutoACOverlayGridCenters(offs, minC, maxC, gapStep, size + 4.0, YES);
        freeCenters = allC.count > 1 ? [allC subarrayWithRange:NSMakeRange(1, allC.count - 1)] : @[];   // nhiều nút: các nút dãn sát nhau rồi dừng ở khoảng cách tối thiểu cố định (size + 4)
    }
    if (portraitNow) {   // chế độ dọc: tối đa 3 icon (phần dư ẩn, chỉ hiện ở toàn màn hình), xếp liền nhau theo bước gốc, không chừa ô trống
        if (drawTools.count > 3) drawTools = AutoACKeepTools(drawTools, 3);   // dọc: tối đa 3 icon, chừa chỗ cho tên phân cảnh; giữ các nút gần cột CC
        freeCenters = nil;
        CGFloat ccFallback = anchorMid - step;
        startX = round(ccFallback - size / 2.0 - (CGFloat)(MAX((NSInteger)drawTools.count, 1) - 1) * step);
    }
    CGFloat ccShift = 0;   // icon ngoài cùng bên phải luôn thẳng cột với CC (kính hàng dưới vuông góc với CC)
    {
        CGFloat ccWin = 0;
        if (drawTools.count > 0 && bar.window && AutoACTopCCX(bar.window, &ccWin)) {
            CGFloat ccHost = [host convertPoint:[bar.window convertPoint:CGPointMake(ccWin, 0) toView:nil] fromView:nil].x;
            NSInteger n = (NSInteger)drawTools.count;
            if (!freeCenters) {   // xếp đều: ô cuối đúng tâm CC; không thu bước, thiếu chỗ thì chỉ hiện số icon vừa đúng bước gốc
                CGFloat span = ccHost - (clockRight + size / 2.0);
                NSInteger cap = MAX(1, (NSInteger)floor(MAX(span, 0.0) / step + 0.001) + 1);
                if (n > cap) { drawTools = AutoACKeepTools(drawTools, (NSUInteger)cap); n = (NSInteger)drawTools.count; }
                startX = round(ccHost - size / 2.0 - (CGFloat)(n - 1) * step);
            } else if (freeCenters.count > 0) {   // vị trí tự do: dịch cả hàng để icon ngoài cùng sát CC, nhưng không để icon đầu lấn vào khung giờ
                CGFloat hi = -CGFLOAT_MAX, lo = CGFLOAT_MAX;
                for (NSNumber *c in freeCenters) { hi = MAX(hi, c.doubleValue); lo = MIN(lo, c.doubleValue); }
                ccShift = round(ccHost - hi);
                if (fabs(ccShift) > 80) ccShift = 0;   // lệch quá xa: đo sai, bỏ qua
                CGFloat minShift = clockRight - (lo - size / 2.0);
                if (ccShift < minShift) ccShift = MIN(minShift, 0);
            }
        }
    }
    for (NSDictionary *tool in drawTools) {   // dàn từ trái sang phải theo thứ tự danh sách
        NSString *title = tool[@"title"];
        [wanted addObject:title];
        UIButton *b = buttons[title];
        if (!b) {
            AutoACTrace("create bottom tool button");
            b = AutoACMakeToolButton(tool);
            b.alpha = alpha;
            buttons[title] = b;
        }
        if (b.superview != host) [host addSubview:b];
        CGFloat fx = (freeCenters && botIdx < freeCenters.count) ? freeCenters[botIdx].doubleValue - size / 2.0 : startX + (CGFloat)botIdx * step;
        CGRect frame = CGRectMake(round(fx + ccShift), round(y), size, size);
        if (!isfinite(frame.origin.x) || !isfinite(frame.origin.y)) continue;   // số đo hỏng lúc thu phóng: bỏ qua, không gán khung NaN
        if (!CGRectEqualToRect(b.frame, frame)) b.frame = frame;
        AutoACApplyRowToolStyle(b);
        b.hidden = NO;
        botIdx++;
    }
    for (NSString *title in buttons) buttons[title].hidden = ![wanted containsObject:title];
    objc_setAssociatedObject(bar, kAutoACBotWantedKey, [wanted copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    AutoACRefreshSleepButton();
}

void AutoACInstallPlayerFloatHook(void) {
    AutoACHook(@"YTMainAppControlsOverlayView", @"layoutSubviews", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_) {
            if (original) ((void (*)(id, SEL))original)(self_, selector);
            if (!gControlsOverlays) gControlsOverlays = [NSHashTable weakObjectsHashTable];
            [gControlsOverlays addObject:self_];
            AutoACEnsurePlayerFloat(self_);
            AutoACEnsureVerticalColumn(self_, NO);    // cột trái
            AutoACEnsureVerticalColumn(self_, YES);   // cột phải
            AutoACApplyNativeTransport(self_);
            AutoACRescanDownloadOverlays(NO);   // trang xem video đang hiện: bảo đảm nút Tải xuống gốc có nút phủ (độc lập với nút nổi)
        };
    });
    AutoACHook(@"YTInlinePlayerBarContainerView", @"layoutSubviews", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_) {
            if (original) ((void (*)(id, SEL))original)(self_, selector);
            if (!gBottomBars) gBottomBars = [NSHashTable weakObjectsHashTable];
            [gBottomBars addObject:self_];
            AutoACEnsureBottomRow(self_, NO);
        };
    });
    // Khung giờ chạy độc lập với Kính lỏng và với nhịp bố trí hàng nút dưới: mỗi giây tự cập nhật trên mọi thanh dưới đang hiển thị
    dispatch_async(dispatch_get_main_queue(), ^{
        NSTimer *clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            static BOOL clockWasOn = YES;
            if (![kPrefs boolForKey:kShowClockKey]) {
                if (clockWasOn) {   // vừa tắt: gỡ viên thuốc và trả khung giờ gốc, đúng một lần (trước đây lặp mỗi giây khi đang tắt)
                    clockWasOn = NO;
                    for (UIView *bar in gBottomBars.allObjects) if (bar.window) AutoACUpdateClock(bar);
                }
                return;
            }
            clockWasOn = YES;
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
            for (UIView *bar in gBottomBars.allObjects) if (bar.window) AutoACUpdateClock(bar);
        }];
        clockTimer.tolerance = 0.2;
    });
}

void AutoACInstallShortsButtonHooks(void) {
    for (NSString *cls in @[@"YTReelWatchPlaybackOverlayView", @"YTReelContainerView", @"YTReelContentView",
                            @"YTReelPlayerView", @"YTShortsPlayerView", @"YTShortsPlayerViewControllerView"]) {
        AutoACHook(cls, @"layoutSubviews", NO, "v16", ^id(IMP original, SEL selector) {
            return ^void(UIView *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                AutoACEnsureShortsButton(self_);
            };
        });
    }
    for (NSString *cls in @[@"YTShortsPlayerViewController", @"YTReelPlayerViewController", @"YTReelWatchRootViewController",
                            @"YTAppReelWatchRootViewController", @"YTReelContainerViewController"]) {
        AutoACHook(cls, @"viewDidLayoutSubviews", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(UIViewController *self_) {
                if (original) ((void (*)(id, SEL))original)(self_, selector);
                if (self_.isViewLoaded) AutoACEnsureShortsButton(self_.view);
            };
        });
    }
}


void AutoACInstallPostToolsHooks(void) {
    AutoACInstallCommentCellHook();
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(),
                       ^{ AutoACAttachCommentGestures(); });
    }];
    AutoACHook(@"YTImageZoomNode", @"didEnterVisibleState", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id receiver) {
            if (original) ((void (*)(id, SEL))original)(receiver, selector);
            if (![kPrefs boolForKey:kPostImageKey]) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIView *view = AutoACNodeValue(receiver, @"view");
                if (![view isKindOfClass:UIView.class] || !view.window) return;
                UIResponder *r = view;
                while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
                Class viewer = NSClassFromString(@"YTInterstitialElementsViewControllerImpl");
                if (!viewer || ![r isKindOfClass:viewer]) return;
                gZoomNode = receiver;
                AutoACAttachPostSaveButton(((UIViewController *)r).view);
            });
        };
    });
}

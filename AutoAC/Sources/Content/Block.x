#import "AutoAC.h"


#pragma mark - SponsorBlock: tự bỏ qua đoạn tài trợ, tự quảng bá...

static NSArray<NSDictionary<NSString *, NSString *> *> *AutoACSponsorCategories(void) {
    return @[@{@"id": @"sponsor", @"desc": AutoACT(@"Quảng cáo trả phí trong video"), @"name": AutoACT(@"Tài trợ")},
             @{@"id": @"selfpromo", @"desc": AutoACT(@"Tự giới thiệu hàng, kênh"), @"name": AutoACT(@"Tự quảng bá")},
             @{@"id": @"interaction", @"desc": AutoACT(@"Xin thích, đăng ký, theo dõi"), @"name": AutoACT(@"Nhắc nhở tương tác")},
             @{@"id": @"intro", @"desc": AutoACT(@"Đoạn mở đầu lặp lại"), @"name": AutoACT(@"Đoạn mở đầu")},
             @{@"id": @"outro", @"desc": AutoACT(@"Màn hình kết, credit"), @"name": AutoACT(@"Đoạn kết, credit")},
             @{@"id": @"preview", @"desc": AutoACT(@"Cảnh xem trước, tóm tắt"), @"name": AutoACT(@"Xem trước, tóm tắt")},
             @{@"id": @"music_offtopic", @"desc": AutoACT(@"Đoạn nói trong video nhạc"), @"name": AutoACT(@"Phần không phải nhạc")},
             @{@"id": @"filler", @"desc": AutoACT(@"Đoạn lan man, ít quan trọng"), @"name": AutoACT(@"Đoạn thừa")}];
}

static NSArray<NSString *> *AutoACSponsorEnabled(void) {
    NSArray *stored = [kPrefs arrayForKey:kSponsorCatsKey];
    return stored ?: @[@"sponsor", @"selfpromo", @"interaction", @"intro", @"outro"];
}

static NSString *gSponsorVideo = nil;
NSArray<NSDictionary *> *gSponsorSegments = nil;
static NSMutableSet<NSString *> *gSponsorSkipped = nil;
static CFTimeInterval gSponsorLastSeek = 0;    // thời điểm seek gần nhất → cooldown 1,5 s tránh lặp
static double gSponsorLastSeekEnd = -1;         // vị trí seek gần nhất → không skip lại cùng điểm
static BOOL gSponsorRetried = NO;               // đã thử tải lại một lần cho video hiện tại

// 4 ký tự hex đầu của SHA-256(mã video): SponsorBlock trả về mọi video có cùng tiền tố, app tự chọn đúng video → máy chủ không biết bạn xem video nào
static NSString *AutoACSponsorHashPrefix(NSString *videoID) {
    NSData *raw = [videoID dataUsingEncoding:NSUTF8StringEncoding];
    if (raw.length == 0) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(raw.bytes, (CC_LONG)raw.length, digest);
    return [NSString stringWithFormat:@"%02x%02x", digest[0], digest[1]];
}

void AutoACSponsorLoad(NSString *videoID) {
    if (![kPrefs boolForKey:kSponsorKey] || videoID.length == 0) return;
    if ([videoID isEqualToString:gSponsorVideo]) return;
    gSponsorVideo = [videoID copy];
    gSponsorSegments = nil;
    gSponsorSkipped = [NSMutableSet set];
    gSponsorLastSeek = 0;
    gSponsorLastSeekEnd = -1;
    gSponsorRetried = NO;
    NSArray<NSString *> *cats = AutoACSponsorEnabled();
    if (cats.count == 0) return;
    NSData *catData = [NSJSONSerialization dataWithJSONObject:cats options:0 error:nil];
    NSString *prefix = AutoACSponsorHashPrefix(videoID);
    if (prefix.length == 0) return;
    NSURLComponents *c = [NSURLComponents componentsWithString:[@"https://sponsor.ajay.app/api/skipSegments/" stringByAppendingString:prefix]];
    c.queryItems = @[[NSURLQueryItem queryItemWithName:@"categories"
                                                 value:[[NSString alloc] initWithData:catData encoding:NSUTF8StringEncoding]]];
    if (!c.URL) return;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:c.URL];
    request.timeoutInterval = 10;
    NSString *requested = [videoID copy];
    [[AutoACPrivateSession() dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (error || status >= 500 || status == 429 || status == 0) {
            // Lỗi mạng / máy chủ bận: thử lại một lần sau 4 giây (nếu vẫn đang xem video này)
            dispatch_async(dispatch_get_main_queue(), ^{
                if (![requested isEqualToString:gSponsorVideo] || gSponsorRetried) return;
                gSponsorRetried = YES;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    if (![requested isEqualToString:gSponsorVideo]) return;
                    gSponsorVideo = nil;
                    AutoACSponsorLoad(requested);
                });
            });
            return;
        }
        if (status != 200 || data.length == 0 || data.length > 1048576) return;   // 404: video chưa có đoạn nào
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:NSArray.class]) return;
        // Trả lời theo tiền tố: [{videoID, segments:[…]}, …] gồm cả video khác cùng tiền tố → chỉ lấy đúng video đang xem
        NSMutableArray *candidates = [NSMutableArray array];
        for (id entry in (NSArray *)json) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            id owner = entry[@"videoID"], nested = entry[@"segments"];
            if ([owner isKindOfClass:NSString.class] && [nested isKindOfClass:NSArray.class]) {
                if ([owner isEqualToString:requested]) [candidates addObjectsFromArray:nested];
            } else if (entry[@"segment"]) {
                [candidates addObject:entry];   // dạng cũ: mỗi phần tử là một đoạn
            }
        }
        NSMutableArray *list = [NSMutableArray array];
        for (id item in candidates) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            id category = item[@"category"], values = item[@"segment"], action = item[@"actionType"];
            if (![category isKindOfClass:NSString.class] || ![cats containsObject:category]) continue;
            if ([action isKindOfClass:NSString.class] && ![action isEqualToString:@"skip"]) continue;
            if (![values isKindOfClass:NSArray.class] || [values count] != 2) continue;
            if (![values[0] respondsToSelector:@selector(doubleValue)] || ![values[1] respondsToSelector:@selector(doubleValue)]) continue;   // NSNull / kiểu lạ
            double start = [values[0] doubleValue], end = [values[1] doubleValue];
            if (start < 0 || end <= start + 0.1) continue;
            // Dùng UUID từ API làm key (nếu có) → ổn định hơn key tính toán
            NSString *segID;
            id uuid = item[@"UUID"] ?: item[@"uuid"];
            if ([uuid isKindOfClass:NSString.class] && ((NSString *)uuid).length > 4)
                segID = uuid;
            else
                segID = [NSString stringWithFormat:@"%.3f-%.3f", start, end];
            [list addObject:@{@"start": @(start), @"end": @(end), @"category": category, @"id": segID}];
        }
        // ── Sắp xếp theo thời điểm bắt đầu ──
        [list sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [@([a[@"start"] doubleValue]) compare:@([b[@"start"] doubleValue])];
        }];
        // ── Hợp nhất đoạn chồng lên nhau hoặc liền kề (cách ≤ 2,5 s) → tránh lặp vô tận khi skip ──
        NSMutableArray *merged = [NSMutableArray array];
        for (NSDictionary *seg in list) {
            if (!merged.count) { [merged addObject:seg]; continue; }
            NSDictionary *prev = merged.lastObject;
            double prevEnd = [prev[@"end"] doubleValue];
            double thisStart = [seg[@"start"] doubleValue];
            if (thisStart <= prevEnd + 2.5) {
                double thisEnd = [seg[@"end"] doubleValue];
                if (thisEnd > prevEnd) {
                    NSMutableDictionary *m = [prev mutableCopy];
                    m[@"end"] = @(thisEnd);
                    [merged replaceObjectAtIndex:merged.count - 1 withObject:m];
                }
            } else {
                [merged addObject:seg];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([requested isEqualToString:gSponsorVideo]) gSponsorSegments = [merged copy];
        });
    }] resume];
}
// Tua tới `seconds` bằng seekToTime: chỉ khi tham số đúng là số thực (double/float). Chữ ký khác (vd CMTime) thì bỏ qua,
// vì truyền sai kiểu qua objc_msgSend làm hỏng đối số hoặc sập app.
 BOOL AutoACSeekSeconds(id player, double seconds) {
    SEL seek = NSSelectorFromString(@"seekToTime:");
    if (!player || ![player respondsToSelector:seek]) return NO;
    Method m = class_getInstanceMethod([player class], seek);
    if (!m) return NO;
    char type[16] = {0};
    method_getArgumentType(m, 2, type, sizeof(type));
    if (type[0] == 'd') ((void (*)(id, SEL, double))objc_msgSend)(player, seek, seconds);
    else if (type[0] == 'f') ((void (*)(id, SEL, float))objc_msgSend)(player, seek, (float)seconds);
    else return NO;
    return YES;
}

void AutoACSponsorEvaluate(id player, double time) {
    NSArray<NSDictionary *> *segments = gSponsorSegments;
    if (segments.count == 0 || ![kPrefs boolForKey:kSponsorKey]) return;
    for (NSDictionary *seg in segments) {
        double start = [seg[@"start"] doubleValue], end = [seg[@"end"] doubleValue];
        if (time < start || time >= end - 0.4) continue;
        if ([gSponsorSkipped containsObject:seg[@"id"]]) continue;
        if (!AutoACSeekSeconds(player, end)) return;   // tua không được thì không đánh dấu đã bỏ qua, nhịp sau thử lại
        [gSponsorSkipped addObject:seg[@"id"]];
        if (![kPrefs boolForKey:kSponsorAlertKey]) return;
        NSString *name = seg[@"category"];
        for (NSDictionary *d in AutoACSponsorCategories()) if ([d[@"id"] isEqualToString:name]) name = d[@"name"];
        dispatch_async(dispatch_get_main_queue(), ^{
            AutoACShowHub(@"forward.end.fill", UIColor.systemGreenColor, AutoACT(@"Đã bỏ qua"), name, 2.0);
        });
        return;
    }
}
// ── "Đoạn hay nhất" (poi_highlight): khác với các loại ở trên, đây KHÔNG tự động tua qua — chỉ tải sẵn thời điểm để người
//    dùng tự bấm nhảy tới khi muốn (giống cách SponsorBlock gốc xử lý loại này: mặc định là thao tác thủ công, không tự động)
static NSString *gSponsorHighlightVideo = nil;
double gSponsorHighlightTime = -1;

void AutoACSponsorPOILoad(NSString *videoID) {
    if (![kPrefs boolForKey:kSponsorPOIKey] || videoID.length == 0) return;
    if ([videoID isEqualToString:gSponsorHighlightVideo]) return;
    gSponsorHighlightVideo = [videoID copy];
    gSponsorHighlightTime = -1;
    NSData *catData = [NSJSONSerialization dataWithJSONObject:@[@"poi_highlight"] options:0 error:nil];
    NSString *prefix = AutoACSponsorHashPrefix(videoID);
    if (prefix.length == 0 || !catData) return;
    NSURLComponents *c = [NSURLComponents componentsWithString:[@"https://sponsor.ajay.app/api/skipSegments/" stringByAppendingString:prefix]];
    c.queryItems = @[[NSURLQueryItem queryItemWithName:@"categories"
                                                 value:[[NSString alloc] initWithData:catData encoding:NSUTF8StringEncoding]]];
    if (!c.URL) return;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:c.URL];
    request.timeoutInterval = 10;
    NSString *requested = [videoID copy];
    [[AutoACPrivateSession() dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (status != 200 || data.length == 0 || data.length > 1048576) return;   // 404: video chưa có đoạn hay nhất nào được gắn
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:NSArray.class]) return;
        double best = -1, bestVotes = -INFINITY;
        for (id entry in (NSArray *)json) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            id owner = entry[@"videoID"], nested = entry[@"segments"];
            NSArray *segs = nil;
            if ([owner isKindOfClass:NSString.class] && [nested isKindOfClass:NSArray.class]) {
                if (![owner isEqualToString:requested]) continue;
                segs = nested;
            } else if (entry[@"segment"]) {
                segs = @[entry];
            }
            for (id item in segs) {
                if (![item isKindOfClass:NSDictionary.class]) continue;
                id category = item[@"category"], values = item[@"segment"];
                if (![category isKindOfClass:NSString.class] || ![category isEqualToString:@"poi_highlight"]) continue;
                if (![values isKindOfClass:NSArray.class] || [(NSArray *)values count] == 0) continue;
                if (![values[0] respondsToSelector:@selector(doubleValue)]) continue;
                double t = [values[0] doubleValue];
                if (t < 0) continue;
                // Nhiều người có thể gắn đoạn hay nhất ở vị trí khác nhau: chọn đoạn nhiều phiếu nhất
                double votes = [item[@"votes"] respondsToSelector:@selector(doubleValue)] ? [item[@"votes"] doubleValue] : 0;
                if (best < 0 || votes > bestVotes) { best = t; bestVotes = votes; }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([requested isEqualToString:gSponsorHighlightVideo]) gSponsorHighlightTime = best;
        });
    }] resume];
}

// Bấm lặp lại: lần 1 nhảy tới đoạn hay nhất (nhớ vị trí cũ), lần 2 quay lại đúng vị trí cũ đó, lần 3 lại nhảy tới…
static NSString *gSponsorHighlightReturnVideo = nil;
static double gSponsorHighlightReturnTime = -1;

NSInteger AutoACJumpToHighlight(id player) {
    NSString *video = gSponsorHighlightVideo;
    BOOL pendingReturn = gSponsorHighlightReturnTime >= 0 && [video isEqualToString:gSponsorHighlightReturnVideo];
    if (pendingReturn) {
        double back = gSponsorHighlightReturnTime;
        gSponsorHighlightReturnTime = -1;
        gSponsorHighlightReturnVideo = nil;
        return AutoACSeekSeconds(player, back) ? 2 : 0;
    }
    if (gSponsorHighlightTime < 0) return 0;
    double before = AutoACCurrentTime();
    if (!AutoACSeekSeconds(player, gSponsorHighlightTime)) return 0;
    gSponsorHighlightReturnVideo = [video copy];
    gSponsorHighlightReturnTime = before;
    return 1;
}

CGPoint gLastMenuAnchor;
// ── Khung bảng phụ dùng chung (Sponsor block, Tuỳ chỉnh tab): nút quay lại tròn kính, tiêu đề cân giữa,
//    nút Mặc định là icon bên phải đầu khung ──
@interface AutoACEdgeBackTarget : NSObject
+ (instancetype)shared;
@end
@implementation AutoACEdgeBackTarget
+ (instancetype)shared { static AutoACEdgeBackTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [AutoACEdgeBackTarget new]; }); return t; }
- (void)edge:(UIScreenEdgePanGestureRecognizer *)g {
    UIView *bd = g.view;
    if (!bd) return;
    CGFloat w = MAX(CGRectGetWidth(bd.bounds), 1);
    CGFloat dx = MAX(0, [g translationInView:bd].x);
    if (g.state == UIGestureRecognizerStateChanged) {   // trang đi theo ngón tay, mờ dần, không nảy
        for (UIView *v in bd.subviews) { v.transform = CGAffineTransformMakeTranslation(dx, 0); v.alpha = 1 - 0.55 * MIN(dx / w, 1); }
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGFloat vx = [g velocityInView:bd].x;
        UIButton *b = objc_getAssociatedObject(g, "acBack");
        BOOL commit = g.state == UIGestureRecognizerStateEnded && b && (dx > w * 0.3 || vx > 650);
        CGFloat remain = commit ? (w - dx) : dx;
        NSTimeInterval dur = MIN(0.28, MAX(0.12, remain / MAX(fabs(vx), 700)));
        [UIView animateWithDuration:dur delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            for (UIView *v in bd.subviews) { v.transform = commit ? CGAffineTransformMakeTranslation(w, 0) : CGAffineTransformIdentity; v.alpha = commit ? 0 : 1; }
        } completion:^(BOOL f) {
            if (commit) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
        }];
    }
}
@end
 void AutoACShowPanel(NSString *titleText, NSString *subText, UIView *content, CGFloat top,
                            NSString *resetTitle, void (^reset)(void)) {
    UIWindow *window = AutoACKeyWindow();
    if (!window || gMenu) return;
    if (CACurrentMediaTime() - gDismissStamp < 0.3) { gNavDir = 1; gNavStamp = CACurrentMediaTime(); }   // mở ngay sau menu: chuyển trang kiểu đẩy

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

    // Thanh tiêu đề
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    UIVisualEffectView *backGlass = AutoACMakeGlass(19);
    backGlass.translatesAutoresizingMaskIntoConstraints = NO;
    UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
    back.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
    [back setImage:[UIImage systemImageNamed:@"chevron.left" withConfiguration:cfg] forState:UIControlStateNormal];
    back.tintColor = UIColor.labelColor;
    back.accessibilityLabel = AutoACT(@"Quay lại menu");
    [back addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        // Quay lại kiểu iOS: bảng trượt sang phải, menu trượt vào từ trái; menu hiện ngay nên không lộ nền YouTube
        UIView *old = gMenu;
        gMenu = nil;
        gNavDir = -1; gNavStamp = CACurrentMediaTime();
        gMenuRestoreScroll = YES;   // menu dựng lại ở đúng vị trí cuộn lúc rời đi
        [[UISelectionFeedbackGenerator new] selectionChanged];
        AutoACShowMenu(gLastMenuAnchor);
        old.userInteractionEnabled = NO;
        CGFloat ow = CGRectGetWidth(old.bounds);
        [UIView animateWithDuration:0.3 delay:0.0 usingSpringWithDamping:1.0 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            old.alpha = 0;
            for (UIView *v in old.subviews) v.transform = CGAffineTransformMakeScale(0.95, 0.95);
        } completion:^(BOOL finished) { [old removeFromSuperview]; }];
    }] forControlEvents:UIControlEventTouchUpInside];
    [backGlass.contentView addSubview:back];
    // Vuốt từ mép trái sang phải để quay lại, giống iPhone
    {
        UIScreenEdgePanGestureRecognizer *edge = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:AutoACEdgeBackTarget.shared action:@selector(edge:)];
        edge.edges = UIRectEdgeLeft;
        objc_setAssociatedObject(edge, "acBack", back, OBJC_ASSOCIATION_ASSIGN);
        [backdrop addGestureRecognizer:edge];
    }
    UILabel *title = AutoACLabel(titleText, 17, UIFontWeightBold, UIColor.labelColor);
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.textAlignment = NSTextAlignmentCenter;
    UILabel *sub = AutoACLabel(subText, 11.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.textAlignment = NSTextAlignmentCenter;
    [header addSubview:backGlass];
    [header addSubview:title];
    [header addSubview:sub];

    content.translatesAutoresizingMaskIntoConstraints = NO;
    [blur.contentView addSubview:header];
    [blur.contentView addSubview:content];
    [backdrop addSubview:card];
    [window addSubview:backdrop];
    gMenu = backdrop;

    AutoACPinCardWidth(card, window);
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:backdrop.centerXAnchor],
        [card.widthAnchor constraintLessThanOrEqualToConstant:kMenuMaxWidth],
        [card.leadingAnchor constraintGreaterThanOrEqualToAnchor:backdrop.safeAreaLayoutGuide.leadingAnchor constant:16],
        [card.topAnchor constraintEqualToAnchor:backdrop.topAnchor constant:top],
        [card.bottomAnchor constraintLessThanOrEqualToAnchor:backdrop.safeAreaLayoutGuide.bottomAnchor constant:-24],
        [blur.topAnchor constraintEqualToAnchor:card.topAnchor],
        [blur.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [blur.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [blur.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [header.topAnchor constraintEqualToAnchor:blur.contentView.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:blur.contentView.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:blur.contentView.trailingAnchor],
        [header.heightAnchor constraintEqualToConstant:60],
        [backGlass.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:14],
        [backGlass.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [backGlass.widthAnchor constraintEqualToConstant:38],
        [backGlass.heightAnchor constraintEqualToConstant:38],
        [back.topAnchor constraintEqualToAnchor:backGlass.contentView.topAnchor],
        [back.bottomAnchor constraintEqualToAnchor:backGlass.contentView.bottomAnchor],
        [back.leadingAnchor constraintEqualToAnchor:backGlass.contentView.leadingAnchor],
        [back.trailingAnchor constraintEqualToAnchor:backGlass.contentView.trailingAnchor],
        [title.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [title.centerYAnchor constraintEqualToAnchor:header.centerYAnchor constant:-8],
        [sub.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:1],
        [content.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [content.leadingAnchor constraintEqualToAnchor:blur.contentView.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:blur.contentView.trailingAnchor],
        [content.bottomAnchor constraintEqualToAnchor:blur.contentView.bottomAnchor constant:-8],
    ]];

    // Nút Mặc định: icon kính tròn bên phải đầu khung, đối diện nút "<" (chạm ra ngoài khung để đóng)
    if (reset) {
        UIVisualEffectView *resetGlass = AutoACMakeGlass(19);
        resetGlass.translatesAutoresizingMaskIntoConstraints = NO;
        UIButton *rb = [UIButton buttonWithType:UIButtonTypeSystem];
        rb.translatesAutoresizingMaskIntoConstraints = NO;
        [rb setImage:[UIImage systemImageNamed:@"arrow.counterclockwise" withConfiguration:cfg] forState:UIControlStateNormal];
        rb.tintColor = UIColor.systemRedColor;
        rb.accessibilityLabel = resetTitle ?: AutoACT(@"Mặc định");
        [rb addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { reset(); }]
     forControlEvents:UIControlEventTouchUpInside];
        [resetGlass.contentView addSubview:rb];
        [header addSubview:resetGlass];
        [NSLayoutConstraint activateConstraints:@[
            [resetGlass.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-14],
            [resetGlass.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
            [resetGlass.widthAnchor constraintEqualToConstant:38],
            [resetGlass.heightAnchor constraintEqualToConstant:38],
            [rb.topAnchor constraintEqualToAnchor:resetGlass.contentView.topAnchor],
            [rb.bottomAnchor constraintEqualToAnchor:resetGlass.contentView.bottomAnchor],
            [rb.leadingAnchor constraintEqualToAnchor:resetGlass.contentView.leadingAnchor],
            [rb.trailingAnchor constraintEqualToAnchor:resetGlass.contentView.trailingAnchor],
        ]];
    }

    [window layoutIfNeeded];
    AutoACPopIn(card, backdrop);
}

void AutoACShowSponsorCategories(void) {
    UIWindow *window = AutoACKeyWindow();
    if (!window || gMenu) return;

    UIStackView *rows = [[UIStackView alloc] init];
    rows.axis = UILayoutConstraintAxisVertical;
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray *enabled = AutoACSponsorEnabled();
    // Một dòng công tắc: tên, ghi chú, trạng thái, hành động khi đổi
    void (^addRow)(NSString *, NSString *, BOOL, void (^)(BOOL)) = ^(NSString *nameText, NSString *noteText, BOOL on, void (^changed)(BOOL)) {
        UIView *row = [[UIView alloc] init];
        row.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *name = AutoACLabel(nameText, 15.5, UIFontWeightMedium, UIColor.labelColor);
        name.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *note = AutoACLabel(noteText ?: @"", 11.5, UIFontWeightRegular, UIColor.secondaryLabelColor);
        note.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:note];
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.translatesAutoresizingMaskIntoConstraints = NO;
        toggle.transform = CGAffineTransformMakeScale(kAutoACSwitchScale, kAutoACSwitchScale);
        toggle.on = on;
        __weak UISwitch *weakToggle = toggle;
        [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { changed(weakToggle.on); }]
         forControlEvents:UIControlEventValueChanged];
        UIView *line = [[UIView alloc] init];
        line.translatesAutoresizingMaskIntoConstraints = NO;
        line.backgroundColor = [UIColor.separatorColor colorWithAlphaComponent:0.5];
        [row addSubview:name]; [row addSubview:toggle]; [row addSubview:line];
        [NSLayoutConstraint activateConstraints:@[
            [row.heightAnchor constraintEqualToConstant:58],
            [name.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:16],
            [name.bottomAnchor constraintEqualToAnchor:row.centerYAnchor constant:1],
            [name.trailingAnchor constraintLessThanOrEqualToAnchor:toggle.leadingAnchor constant:-10],
            [note.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
            [note.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:1],
            [note.trailingAnchor constraintLessThanOrEqualToAnchor:toggle.leadingAnchor constant:-10],
            [toggle.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-kAutoACEdgeInset - 2],
            [toggle.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [line.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:16],
            [line.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [line.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
            [line.heightAnchor constraintEqualToConstant:0.5]]];
        [rows addArrangedSubview:row];
    };
    // Hai công tắc chung ở đầu bảng
    addRow(AutoACT(@"Bật tự bỏ qua"), AutoACT(@"Dữ liệu từ sponsor.ajay.app"), [kPrefs boolForKey:kSponsorKey], ^(BOOL on) {
        [kPrefs setBool:on forKey:kSponsorKey];
        gSponsorVideo = nil;
        if (on) AutoACSponsorLoad(AutoACCurrentVideoID());   // bật giữa chừng: áp dụng ngay cho video đang xem
        else { gSponsorSegments = nil; gSponsorSkipped = nil; }
    });
    addRow(AutoACT(@"Báo khi bỏ qua"), AutoACT(@"Hiện thông báo nhỏ"), [kPrefs boolForKey:kSponsorAlertKey], ^(BOOL on) {
        [kPrefs setBool:on forKey:kSponsorAlertKey];
    });
    addRow(AutoACT(@"Đoạn hay nhất"), AutoACT(@"Không tự tua, chỉ để nút Overlay nhảy tới"), [kPrefs boolForKey:kSponsorPOIKey], ^(BOOL on) {
        [kPrefs setBool:on forKey:kSponsorPOIKey];
        gSponsorHighlightVideo = nil;
        if (on) AutoACSponsorPOILoad(AutoACCurrentVideoID());
        else gSponsorHighlightTime = -1;
    });
    for (NSDictionary *d in AutoACSponsorCategories()) {
        NSString *cat = d[@"id"];
        addRow(d[@"name"], d[@"desc"], [enabled containsObject:cat], ^(BOOL on) {
            NSMutableArray *list = [AutoACSponsorEnabled() mutableCopy];
            if (on) { if (![list containsObject:cat]) [list addObject:cat]; } else [list removeObject:cat];
            [kPrefs setObject:list forKey:kSponsorCatsKey];
            gSponsorVideo = nil;   // tải lại đoạn cho video hiện tại
            AutoACSponsorLoad(AutoACCurrentVideoID());
        });
    }
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = NO;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [scroll addSubview:rows];
    NSLayoutConstraint *fit = [scroll.heightAnchor constraintEqualToAnchor:rows.heightAnchor];
    fit.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        fit,
        [rows.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [rows.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
    ]];
    CGFloat top = MIN(MAX(gLastMenuAnchor.y + 24, window.safeAreaInsets.top + 8), CGRectGetHeight(window.bounds) * 0.35);
    AutoACShowPanel(@"SponsorBlock", AutoACT(@"Tự bỏ qua, báo, loại đoạn"), scroll, top, AutoACT(@"Mặc định"), ^{
        [kPrefs removeObjectForKey:kSponsorCatsKey];
        gSponsorVideo = nil;
        AutoACSponsorLoad(AutoACCurrentVideoID());
        AutoACDismissMenu();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ AutoACShowSponsorCategories(); });
    });
}

// ── Ẩn nhãn "Có quảng cáo trả phí" trên trình phát (tự viết; cùng mục đích với YTNoPaidPromo, repo đó không có giấy phép nên không nhúng) ──
 void AutoACInstallPaidPromoHooks(void) {
    for (NSString *cls in @[@"YTMainAppVideoPlayerOverlayViewController", @"YTInlineMutedPlaybackPlayerOverlayViewController"]) {
        AutoACHook(cls, @"setPaidContentWithPlayerData:", NO, "v24", ^id(IMP original, SEL selector) {
            return ^void(id self_, id data) {
                if ([kPrefs boolForKey:kHidePaidPromoKey]) return;
                if (original) ((void (*)(id, SEL, id))original)(self_, selector, data);
            };
        });
    }
    AutoACHook(@"YTMainAppVideoPlayerOverlayViewController", @"playerOverlayProvider:didInsertPlayerOverlay:", NO, "v32",
               ^id(IMP original, SEL selector) {
        return ^void(id self_, id provider, id overlay) {
            if ([kPrefs boolForKey:kHidePaidPromoKey]) {
                SEL idSel = NSSelectorFromString(@"overlayIdentifier");
                id ident = [overlay respondsToSelector:idSel] ? ((id (*)(id, SEL))objc_msgSend)(overlay, idSel) : nil;
                if ([ident isKindOfClass:NSString.class] && [ident isEqualToString:@"player_overlay_paid_content"]) return;
            }
            if (original) ((void (*)(id, SEL, id, id))original)(self_, selector, provider, overlay);
        };
    });
}

static BOOL AutoACPromosOff(void) { return [kPrefs boolForKey:kHidePromosKey]; }

void AutoACInstallPromoHooks(void) {
    for (NSArray *entry in @[@[@"YTMealbarPromoController", @"showMealbarPromoWithEvent:"],
                             @[@"YTPromosheetController", @"presentPromosheetWithEvent:"]]) {
        AutoACHook(entry[0], entry[1], NO, "v24", ^id(IMP original, SEL selector) {
            return ^void(id self_, id event) {
                if (AutoACPromosOff()) return;
                if (original) ((void (*)(id, SEL, id))original)(self_, selector, event);
            };
        });
    }
    for (NSString *name in @[@"showUpgradeDialog", @"showOldUpgradeDialog"]) {
        AutoACHook(@"YTUpgradeController", name, NO, "v16", ^id(IMP original, SEL selector) {
            return ^void(id self_) {
                if (AutoACPromosOff()) return;
                if (original) ((void (*)(id, SEL))original)(self_, selector);
            };
        });
    }
    for (NSArray *entry in @[@[@"YTGlobalConfig", @"shouldShowUpgrade"],
                             @[@"YTGlobalConfig", @"shouldShowUpgradeDialog"],
                             @[@"YTYouThereControllerImpl", @"shouldShowYouTherePrompt"],
                             @[@"YTYouThereController", @"shouldShowYouTherePrompt"],
                             @[@"YTColdConfig", @"enableYouthereCommandsOnIos"]]) {
        AutoACHook(entry[0], entry[1], NO, "B16", ^id(IMP original, SEL selector) {
            return ^BOOL(id self_) {
                if (AutoACPromosOff()) return NO;
                return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
            };
        });
    }
    // Lời nhắc "Video đã tạm dừng. Tiếp tục xem?" còn có thể được gọi thẳng, không qua hàm kiểm tra ở trên
    for (NSString *cls in @[@"YTYouThereControllerImpl", @"YTYouThereController"]) {
        AutoACHook(cls, @"showYouTherePrompt", NO, "v16", ^id(IMP original, SEL selector) {
            return ^void(id self_) {
                if (AutoACPromosOff()) return;
                if (original) ((void (*)(id, SEL))original)(self_, selector);
            };
        });
    }
    // Màn hình xen kẽ toàn màn hình do máy chủ gửi: chặn khi lệnh là lời mời Premium / mealbar (không chặn bài đăng, ảnh)
    AutoACHook(@"YTIShowFullscreenInterstitialCommand", @"shouldThrottleInterstitial", NO, "B16", ^id(IMP original, SEL selector) {
        return ^BOOL(id self_) {
            if (AutoACPromosOff()) {
                NSString *text = [[self_ description] lowercaseString];
                BOOL content = NO;
                for (NSString *w in @[@"post", @"image", @"lightbox", @"attachment"]) if ([text containsString:w]) { content = YES; break; }
                if (!content) {
                    for (NSString *w in @[@"premium", @"upsell", @"mealbar", @"promo_sheet", @"promosheet"]) if ([text containsString:w]) return YES;
                }
            }
            return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
        };
    });
}

// ── Logo Premium trên thanh trên cùng ──
static NSBundle *AutoACInnertubeBundle(void) {
    NSBundle *main = NSBundle.mainBundle;
    for (NSString *path in @[[main.resourcePath stringByAppendingPathComponent:@"Innertube_Resources.bundle"],
                             [main.resourcePath stringByAppendingPathComponent:@"Frameworks/Module_Framework.framework/Innertube_Resources.bundle"]]) {
        NSBundle *b = [NSBundle bundleWithPath:path];
        if (b) return b;
    }
    return nil;
}
static BOOL AutoACShouldSwapLogo(NSString *name) {
    if (![name isKindOfClass:NSString.class] || name.length < 12 || [name rangeOfString:@"youtube_logo" options:NSCaseInsensitiveSearch].location == NSNotFound) return NO;   // đường nóng: mọi lần nạp ảnh đều qua đây, kiểm tên trước rồi mới đọc cài đặt
    if ([name rangeOfString:@"premium" options:NSCaseInsensitiveSearch].location != NSNotFound) return NO;
    return [kPrefs boolForKey:kPremiumLogoKey];
}
static NSString *AutoACPremiumLogoName(NSString *name, UITraitCollection *traits) {
    BOOL dark = [name.lowercaseString containsString:@"dark"] || traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    return dark ? @"youtube_premium_logo_white" : @"youtube_premium_logo";
}
static void AutoACInstallPremiumLogoImageHooks(void) {
    AutoACHook(@"UIImage", @"imageNamed:inBundle:compatibleWithTraitCollection:", YES, "@", ^id(IMP original, SEL selector) {
        return ^id(id self_, NSString *name, NSBundle *bundle, UITraitCollection *traits) {
            if (AutoACShouldSwapLogo(name)) {
                UIImage *premium = ((UIImage *(*)(id, SEL, id, id, id))original)(self_, selector, AutoACPremiumLogoName(name, traits), AutoACInnertubeBundle() ?: bundle, traits);
                if (premium) return premium;
            }
            return ((id (*)(id, SEL, id, id, id))original)(self_, selector, name, bundle, traits);
        };
    });
    AutoACHook(@"UIImage", @"imageNamed:inBundle:", YES, "@", ^id(IMP original, SEL selector) {
        return ^id(id self_, NSString *name, NSBundle *bundle) {
            if (AutoACShouldSwapLogo(name)) {
                UIImage *premium = ((UIImage *(*)(id, SEL, id, id))original)(self_, selector, AutoACPremiumLogoName(name, UIScreen.mainScreen.traitCollection), AutoACInnertubeBundle() ?: bundle);
                if (premium) return premium;
            }
            return ((id (*)(id, SEL, id, id))original)(self_, selector, name, bundle);
        };
    });
}
void AutoACInstallPremiumLogoHook(void) {
    AutoACInstallPremiumLogoImageHooks();
}

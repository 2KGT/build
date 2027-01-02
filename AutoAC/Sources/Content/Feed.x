#import "AutoAC.h"



// Đang ở trình phát Shorts (đặt khi quét thấy lớp Shorts hiển thị): tuyệt đối không ẩn gì của Shorts lúc này
CFTimeInterval gShortsOnScreenAt = 0;


void AutoACApplyContentRules(UIView *view) {
    AutoACAttachDownloadOverlay(view);
    NSString *ident = view.accessibilityIdentifier;
    if (ident.length == 0) return;
    // Thanh sản phẩm / liên kết tiếp thị (Shopee, Lazada, TikTok Shop…) dưới mép video ở trang xem: ẩn khi bật "Ẩn nhãn quảng cáo trả phí"
    if ([kPrefs boolForKey:kHidePaidPromoKey] && !(gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.5)) {
        NSString *li = ident.lowercaseString;
        BOOL shelfy = [li containsString:@"shopping"] || [li containsString:@"product"] || [li containsString:@"merch"] || [li containsString:@"affiliate"] || [li containsString:@"shelf"] || [li containsString:@"carousel"];
        if (shelfy && AutoACWatchPageOnScreen()) {
            NSString *label = view.accessibilityLabel.lowercaseString ?: @"";
            BOOL named = [li containsString:@"shopping"] || [li containsString:@"product"] || [li containsString:@"merch"] || [li containsString:@"affiliate"];
            BOOL brand = NO;
            for (NSString *w in @[@"shopee", @"lazada", @"tiktok shop", @"tiktokshop", @"tiki"]) if ([label containsString:w]) { brand = YES; break; }
            if (named || brand) { AutoACSetOwnedHidden(view, YES); AutoACEvent(@"ẩn thanh sản phẩm: %@ %@", NSStringFromClass(view.class), ident); return; }
        }
    }
    // Thẻ mời Premium / hộp thoại nâng cấp: nhận theo mã của view (premium_upsell, premium_promo, update_dialog, upgrade_dialog)
    if ([ident rangeOfString:@"premium" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [ident rangeOfString:@"_dialog" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [ident rangeOfString:@".dialog" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        if ([kPrefs boolForKey:kHidePromosKey]) {
            NSString *norm = [[ident lowercaseString] stringByReplacingOccurrencesOfString:@"." withString:@"_"];
            for (NSString *w in @[@"premium_upsell", @"premium_promo", @"update_dialog", @"upgrade_dialog"]) {
                if ([norm containsString:w]) { AutoACSetOwnedHidden(view, YES); return; }
            }
        }
    }
    // Khi Short đang hiện: ghi lại mã view của lớp phủ (hiện ở Chẩn đoán) và ẩn thẻ sản phẩm/giỏ hàng nếu bật.
    // Chỉ chạy trong khoảng thời gian Short đang trên màn hình, không đụng trang chủ hay danh sách.
    BOOL shortsOn = gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.5;
    if (shortsOn) {
        if (gOverlaySeen.count < 60 && [kPrefs boolForKey:kDiagKey]) {
            if (!gOverlaySeen) gOverlaySeen = [NSMutableOrderedSet orderedSet];
            [gOverlaySeen addObject:[NSString stringWithFormat:@"%@ · %@", NSStringFromClass(view.class), ident]];
        }
        if (([kPrefs boolForKey:kHidePaidPromoKey] || [kPrefs boolForKey:kHideShopTagKey])) {
            for (NSString *w in @[@"shop", @"product", @"cart", @"merch", @"offer"]) {
                if ([ident rangeOfString:w options:NSCaseInsensitiveSearch].location != NSNotFound) {
                    AutoACSetOwnedHidden(view, YES);
                    return;
                }
            }
        }
    }
    // Chỉ còn các nút trong cột nút của Short (id.reel_…). Hàng Short, bài đăng, Mix, game KHÔNG ẩn ở đây nữa:
    // ẩn view/ô trong danh sách để lại khoảng trắng lớn khi lướt; việc đó do bộ lọc dữ liệu lo.
    if ([ident rangeOfString:@"id.reel_" options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == NSNotFound) return;
    static NSDictionary<NSString *, NSString *> *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rules = @{@"id.reel_like_button": kShortsLikeKey,
                  @"id.reel_comment_button": kShortsCommentKey,
                  @"id.reel_share_button": kShortsShareKey,
                  @"id.reel_remix_button": kShortsRemixKey,
                  @"id.reel_pivot_button": kShortsSoundKey};
    });
    NSString *low = ident.lowercaseString;
    NSString *key = rules[low];
    if (!key && ([low containsString:@"save"] || [low containsString:@"playlist"] || [low containsString:@"bookmark"]))
        key = kShortsSaveKey;   // nút Lưu của Shorts: nhận theo tên định danh trong cột nút "id.reel_…"
    if (!key) return;
    AutoACSetOwnedHidden(view, [kPrefs boolForKey:key]);
}

//    kết quả được nhớ theo từng phần tử nên chỉ in mô tả một lần.
// 2) cellForItemAtIndexPath: ô hàng Short bị XOÁ khỏi danh sách (deleteItemsAtIndexPaths) thay vì ẩn, nên không để lại khoảng trắng.
//    Bản trước ẩn ô bằng thuộc tính hidden: ô vẫn chiếm chỗ nên trang Đăng ký trắng một khoảng lớn.
// Chỉ lọc ở tab Trang chủ. Đăng ký, Thư viện và mọi tab khác giữ nguyên danh sách của YouTube: ở đó bỏ phần tử hay ô
// để lại khoảng trắng cỡ một ô video. Tab hiện tại đọc từ thanh tab (chỉ ở luồng chính, nhớ 0,5 giây) và được chốt ngay lúc bấm đổi tab (ACGPivotItemSetSelected);
// không đọc được tab thì KHÔNG lọc.
// ── Trang kênh nằm trên tab Trang chủ nên mã tab vẫn là FEwhat_to_watch: phải nhận riêng trang kênh để không xoá Short trong tab Shorts của kênh ──
static BOOL AutoACVCIsChannelPage(UIViewController *vc) {
    if ([NSStringFromClass(vc.class) rangeOfString:@"Channel" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    for (NSString *name in @[@"browseId", @"browseID", @"channelId", @"channelID", @"ownerChannelId"]) {
        SEL sel = NSSelectorFromString(name);
        if (![vc respondsToSelector:sel]) continue;
        id v = ((id (*)(id, SEL))objc_msgSend)(vc, sel);
        if ([v isKindOfClass:NSString.class] && ([(NSString *)v hasPrefix:@"UC"] || [(NSString *)v hasPrefix:@"FEchannel"] || [(NSString *)v hasPrefix:@"@"])) return YES;
    }
    return NO;
}
static BOOL AutoACScanVisibleChannelPage(UIViewController *vc, NSInteger depth) {
    if (!vc || depth > 12) return NO;
    BOOL shown = vc.isViewLoaded && vc.view.window && !vc.view.hidden && vc.view.alpha > 0.05;
    if (!shown && depth > 0) return NO;
    if (shown && AutoACVCIsChannelPage(vc)) return YES;
    for (UIViewController *child in vc.childViewControllers) if (AutoACScanVisibleChannelPage(child, depth + 1)) return YES;
    if (vc.presentedViewController && AutoACScanVisibleChannelPage(vc.presentedViewController, depth + 1)) return YES;
    return NO;
}
static BOOL gListTabEverRead = NO;
static void AutoACRefreshListScope(void) {
    static CFTimeInterval at = -10;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - at < 0.5 || now < gListScopeLockUntil || ![NSThread isMainThread]) return;
    at = now;
    UIWindow *w = AutoACKeyWindow();
    if (!w) return;
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    ACGCollectPivotItems(w, items);
    NSString *ident = nil;
    for (UIView *item in items) {
        if (!ACGPivotItemSelected(item)) continue;
        ident = ACGPivotItemIdentifier(item);
        break;
    }
    if (ident.length && gListTabIdent.length && ![gListTabIdent ?: @"" isEqualToString:ident]) AutoACAction(@"đổi tab: %@ → %@", gListTabIdent.length ? gListTabIdent : @"?", ident);
    if (ident.length) { gListTabIdent = ident; gListTabEverRead = YES; }   // không đọc được thì giữ tab trước (trước đây bị xoá → coi như "chưa biết" → quét mô tả ở mọi tab)
    // Chỉ lọc khi CHẮC CHẮN là Trang chủ. Không đọc được tab thì KHÔNG lọc: lọc nhầm ở Đăng ký/Thư viện để lại khoảng trắng cỡ một ô video.
    gListOnChannelPage = AutoACScanVisibleChannelPage(w.rootViewController, 0);
    gListFilterAllowed = [ident isEqualToString:@"FEwhat_to_watch"] && !gListOnChannelPage;
    if (ident.length == 0) at = now - 0.3;   // chưa đọc được: thử lại sau 0,2 giây thay vì chờ 0,5 giây
}
static BOOL AutoACDescLooksLikeVideo(NSString *d) {
    for (NSString *m in @[@"watchEndpoint", @"watch_endpoint", @"videoId", @"video_id", @"/watch?v="])
        if ([d rangeOfString:m options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}
static void AutoACNoteFilter(NSString *note) {
    @synchronized (kAutoACFilterLockKey) {
        if (!gFilterNotes) gFilterNotes = [NSMutableOrderedSet orderedSet];
        if (gFilterNotes.count < 10) [gFilterNotes addObject:note];
    }
}
// Hạn mức an toàn: mỗi loại mục (thẻ Premium, Mix, game) chỉ được bỏ tối đa `limit` lần mỗi 20 giây.
// Vượt hạn mức nghĩa là bộ nhận diện đang khớp nhầm hàng loạt: giữ lại mục thay vì làm trống danh sách.
static BOOL AutoACDropBudget(NSInteger slot, NSInteger limit) {
    static CFTimeInterval start[8];
    static NSInteger count[8];
    @synchronized (kAutoACFilterLockKey) {
        CFTimeInterval now = CACurrentMediaTime();
        if (now - start[slot] > 20.0) { start[slot] = now; count[slot] = 0; }
        if (count[slot] >= limit) return NO;
        count[slot]++;
        return YES;
    }
}
static void AutoACNotePremiumIdent(NSString *ident) {
    if (ident.length == 0 || ![kPrefs boolForKey:kDiagKey]) return;
    for (NSString *w in @[@"premium", @"music", @"upsell", @"banner", @"short", @"reel"]) {
        if ([ident rangeOfString:w options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        if (!gPremiumSeen) gPremiumSeen = [NSMutableOrderedSet orderedSet];
        if (gPremiumSeen.count < 12) [gPremiumSeen addObject:ident];
        return;
    }
}
// Trang xem video đang mở (trình phát chiếm gần hết bề ngang, không phải mini player): các bộ lọc danh sách bên dưới
// chỉ dành cho trang chủ, nên ở trang xem phải để nguyên mọi phần tử (thanh Kênh / Thích / Tải xuống / Bình luận…)
// Lớp view gốc của trình phát Short (YTReelWatchRootView, kể cả lớp con hoặc tên đổi nhẹ ở bản YouTube mới). Chỉ gọi trên luồng chính.
 BOOL AutoACIsReelRootClass(Class c) {
    static Class exact; static CFMutableDictionaryRef memo;
    if (!c) return NO;
    if (!exact) exact = NSClassFromString(@"YTReelWatchRootView");
    if (c == exact) return YES;
    if (!memo) memo = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    const void *hit = CFDictionaryGetValue(memo, (__bridge const void *)c);
    if (hit) return hit == (const void *)2;
    BOOL yes = NO;
    for (Class k = c; k && !yes; k = class_getSuperclass(k)) {
        const char *n = class_getName(k);
        if (n && (strstr(n, "ReelWatchRoot") || strstr(n, "ShortsWatchRoot"))) yes = YES;
    }
    CFDictionarySetValue(memo, (__bridge const void *)c, yes ? (const void *)2 : (const void *)1);
    return yes;
}
static BOOL gWatchPageOn = NO;
BOOL AutoACWatchPageOnScreen(void) {
    if (![NSThread isMainThread]) return gWatchPageOn;   // luồng nền không đọc view: dùng kết quả lần gần nhất
    BOOL on = NO;
    id vc = gPlayerVC;
    UIView *v = [vc isKindOfClass:UIViewController.class] ? ((UIViewController *)vc).viewIfLoaded : nil;
    UIWindow *w = v.window;
    BOOL inShorts = NO;   // trình phát của Short cũng là gPlayerVC: không được tính là trang xem video (nếu tính thì bộ chặn PiP Short tự thả)
    for (UIView *p = v; p && !inShorts; p = p.superview) inShorts = AutoACIsReelRootClass(p.class);
    if (w && !inShorts && !v.hidden && v.alpha > 0.05) {
        CGRect r = [v convertRect:v.bounds toView:w];
        on = CGRectGetWidth(r) > CGRectGetWidth(w.bounds) * 0.6 && CGRectGetHeight(r) > 120;
    }
    gWatchPageOn = on;
    return on;
}

// Nhận diện phần tử video ĐANG phát trực tiếp theo mô tả của phần tử (huy hiệu LIVE / biểu tượng live)
static BOOL AutoACDescLooksLive(NSString *d) {
    if (d.length == 0) return NO;
    static NSArray<NSString *> *needles;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ needles = @[@"outline_experimental/live_", @"badge_style_type_live_now", @"style_live_now",
                                        @"live_badge", @"live_now", @"livebadge", @"livenow",
                                        @"liveBroadcastDetails", @"isLiveBroadcast", @"watching_now", @"watchingnow",
                                        @"concurrent_viewers", @"is_live_stream"]; });
    NSString *low = [d lowercaseString];
    for (NSString *n in needles) if ([low containsString:n]) return YES;
    return NO;
}

// Nhận diện phần tử video có nhãn "do AI tạo / nội dung tổng hợp" trong mô tả của phần tử
static BOOL AutoACLooksAIGenerated(NSString *d) {
    // Chấm điểm: nhãn rõ ràng (mạnh) = 2 điểm, dấu hiệu phụ (yếu) = 1 điểm; từ 2 điểm trở lên mới coi là video AI
    static NSArray<NSString *> *strong, *weak;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        strong = @[@"ai-generated", @"ai generated", @"ai_generated", @"aigenerated", @"altered or synthetic", @"synthetic media",
                   @"made with ai", @"created with ai", @"generated with ai", @"generated by ai", @"made by ai", @"created by ai",
                   @"#aivideo", @"#aiart", @"#aimusic", @"#aislop", @"#aigc", @"#sora", @"#veo", @"#midjourney",
                   @"generado por ia", @"généré par ia", @"généré par l'ia", @"ai-generiert", @"von ki generiert", @"ai生成", @"ai 생성", @"ia generado",
                   @"do ai tạo", @"được tạo bằng ai", @"tạo bằng ai", @"nội dung tổng hợp", @"đã thay đổi hoặc tổng hợp", @"ai tạo ra"];
        weak = @[@"ai video", @"ai music", @"ai cover", @"ai song", @"ai voice", @"giọng ai", @"lồng tiếng ai", @"text-to-video", @"text to video",
                 @"midjourney", @"stable diffusion", @"kling", @"runway", @"hailuo", @"luma ai", @"chatgpt", @"deepfake", @"voice clone",
                 @"trí tuệ nhân tạo", @"synthetic", @"\"veo\"", @"\"sora\""];
    });
    NSString *low = [d lowercaseString];
    NSInteger score = 0;
    for (NSString *n in strong) if ([low containsString:n]) return YES;
    for (NSString *n in weak) if ([low containsString:n]) score++;
    if (score == 0 && [d containsString:@"\"AI\""]) score++;   // thẻ "AI" đứng riêng
    return score >= 2;
}


// Tổng số ô đang có trong danh sách (mọi section): dùng để không xoá nốt những ô cuối làm tab trống
static NSInteger AutoACTotalItemCount(id collection) {
    if (![collection isKindOfClass:UICollectionView.class]) return 0;
    UICollectionView *cv = (UICollectionView *)collection;
    NSInteger total = 0, sections = MIN(cv.numberOfSections, 200);
    for (NSInteger i = 0; i < sections; i++) total += [cv numberOfItemsInSection:i];
    return total;
}
static const void *kAutoACCellDeletedKey = &kAutoACCellDeletedKey;
static BOOL gAutoACDeletingCell = NO;

// Lọc một ô của danh sách: chỉ còn xoá video do AI tạo (hàng Short và video trực tiếp đã lọc ở mức section, thẻ Premium ẩn ở mức view).
// Dùng chung cho hai đường YouTube lấy ô: -[UICollectionView cellForItemAtIndexPath:] và -[YTAsyncCollectionView collectionView:cellForItemAtIndexPath:].
static id AutoACFilterFeedCell(id self_, UICollectionViewCell *cell, NSIndexPath *indexPath) {
    AutoACRefreshListScope();
    BOOL aiOn = [kPrefs boolForKey:kHideAIKey];
    if (!cell || !(aiOn || [kPrefs boolForKey:kDiagKey])) return cell;
    BOOL blocked = (gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.5) || AutoACWatchPageOnScreen();
    id node = nil;
    BOOL drop = NO;
    if ([cell respondsToSelector:@selector(node)]) {
        node = ((id (*)(id, SEL))objc_msgSend)(cell, @selector(node));
        NSString *ident = [node respondsToSelector:@selector(accessibilityIdentifier)] ? [node accessibilityIdentifier] : nil;
        if (!blocked) { gFeedCellsSeen++; AutoACNotePremiumIdent(ident); }
        NSString *label = [node respondsToSelector:@selector(accessibilityLabel)] ? [node accessibilityLabel] : nil;
        if (aiOn && !blocked && ((ident.length > 0 && AutoACLooksAIGenerated(ident)) || (label.length > 0 && AutoACLooksAIGenerated(label)))) drop = YES;
    }
    if (drop && indexPath && [self_ respondsToSelector:@selector(deleteItemsAtIndexPaths:)]) {
        // Mỗi phần tử chỉ xoá MỘT lần, không xoá lồng nhau, không xoá nốt vài ô cuối để danh sách không bao giờ bị xoá sạch.
        id key = node ?: cell;
        if (gAutoACDeletingCell || objc_getAssociatedObject(key, kAutoACCellDeletedKey)) return cell;
        if (AutoACTotalItemCount(self_) <= 3) return cell;
        objc_setAssociatedObject(key, kAutoACCellDeletedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gDropBanner++;
        gAutoACDeletingCell = YES;
        ((void (*)(id, SEL, id))objc_msgSend)(self_, @selector(deleteItemsAtIndexPaths:), @[indexPath]);
        gAutoACDeletingCell = NO;
    }
    return cell;
}

// ── Lọc ở mức "section" (hàng nội dung) TRƯỚC khi YouTube dựng ô: hàng Short và video trực tiếp ──
// Bỏ cả section khỏi danh sách trước khi dựng nên không để lại ô trống và không phải xoá ô khi đang cuộn.
// Nhận diện dựa trên dữ liệu gốc (protobuf) của section, không quét mô tả văn bản của phần tử.
static const void *kAutoACSecBytesKey = &kAutoACSecBytesKey;
static const void *kAutoACSecKindKey = &kAutoACSecKindKey;

static BOOL AutoACSecIsYTObject(id obj) {
    return obj != nil && [NSStringFromClass([obj class]) hasPrefix:@"YT"];
}
static id AutoACSecChild(id obj, SEL sel) {
    if (!AutoACSecIsYTObject(obj) || ![obj respondsToSelector:sel]) return nil;
    id v = ((id (*)(id, SEL))objc_msgSend)(obj, sel);
    return [v isKindOfClass:NSObject.class] ? v : nil;
}
static NSData *AutoACSecBytes(id obj) {
    if (!AutoACSecIsYTObject(obj)) return nil;
    NSData *cached = objc_getAssociatedObject(obj, kAutoACSecBytesKey);
    if (cached) return cached.length ? cached : nil;
    id d = AutoACSecChild(obj, @selector(data));
    if (![d isKindOfClass:NSData.class]) d = nil;
    objc_setAssociatedObject(obj, kAutoACSecBytesKey, d ?: [NSData data], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return d;
}
// Dữ liệu các mục con (tối đa 12 mục mỗi nhóm) khi section không có dữ liệu riêng
static NSData *AutoACSecDescendantBytes(id section) {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"contentsArray", @"itemsArray", @"content", @"elementRenderer", @"shelfRenderer",
                  @"horizontalListRenderer", @"itemSectionRenderer", @"expandedShelfContentsRenderer"];
    });
    NSMutableData *all = nil;
    for (NSString *name in names) {
        id child = AutoACSecChild(section, NSSelectorFromString(name));
        if (!child) continue;
        NSArray *entries = [child isKindOfClass:NSArray.class] ? child : @[child];
        NSUInteger taken = 0;
        for (id entry in entries) {
            if (taken++ >= 12) break;
            NSData *b = AutoACSecBytes(entry);
            if (b.length == 0) continue;
            if (!all) all = [NSMutableData data];
            [all appendData:b];
        }
    }
    return all;
}
static BOOL AutoACSecBytesContain(NSData *hay, NSArray<NSString *> *needles) {
    if (hay.length == 0) return NO;
    for (NSString *needle in needles) {
        NSData *pattern = [needle dataUsingEncoding:NSASCIIStringEncoding];
        if (pattern.length == 0) continue;
        if ([hay rangeOfData:pattern options:0 range:NSMakeRange(0, hay.length)].location != NSNotFound) return YES;
    }
    return NO;
}
// Tìm không phân biệt hoa/thường (chỉ A-Z) trong dữ liệu thô; kim có thể chứa UTF-8 (tiếng Việt khớp đúng chữ)
static BOOL AutoACBytesContainCI(NSData *hay, const char *const *needles) {
    if (hay.length == 0) return NO;
    NSUInteger n = MIN(hay.length, (NSUInteger)65536);
    uint8_t *buf = (uint8_t *)malloc(n);
    if (!buf) return NO;
    const uint8_t *src = hay.bytes;
    for (NSUInteger i = 0; i < n; i++) buf[i] = (src[i] >= 'A' && src[i] <= 'Z') ? src[i] + 32 : src[i];
    BOOL hit = NO;
    for (const char *const *p = needles; *p && !hit; p++) hit = memmem(buf, n, *p, strlen(*p)) != NULL;
    free(buf);
    return hit;
}
// ── Kênh AI: danh sách chặn + danh sách nghi ngờ (AiSList) tải về, lưu cache 4 giờ, khớp theo @handle / mã kênh trong dữ liệu thô của hàng ──
static NSSet<NSString *> *gAIChannelSet = nil;
static BOOL gAIChannelLoading = NO;

static NSURL *AutoACAIListFile(NSString *name) {
    NSURL *base = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *dir = [base URLByAppendingPathComponent:@"AutoAC" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir URLByAppendingPathComponent:name];
}
static void AutoACAIListParseInto(NSMutableSet<NSString *> *out, NSString *text) {
    [text enumerateLinesUsingBlock:^(NSString *line, __unused BOOL *stop) {
        NSString *e = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (e.length < 3 || [e hasPrefix:@"!"]) return;
        if ([e hasPrefix:@"@"]) [out addObject:e.lowercaseString];
        else if ([e hasPrefix:@"UC"] && e.length == 24) [out addObject:e];
    }];
}
static void AutoACAIListLoadCached(void) {
    NSMutableSet *set = [NSMutableSet set];
    for (NSString *n in @[@"ai_blocklist.txt", @"ai_warnlist.txt"]) {
        NSString *t = [NSString stringWithContentsOfURL:AutoACAIListFile(n) encoding:NSUTF8StringEncoding error:nil];
        if (t.length) AutoACAIListParseInto(set, t);
    }
    if (set.count) @synchronized (kAIListFetchedKey) { gAIChannelSet = set; }
}
static NSData *AutoACAIListDownload(NSString *url) {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    req.timeoutInterval = 30;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSData *body = nil;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, __unused NSError *err) {
        NSInteger st = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (st == 200 && data.length > 0 && data.length < 8 * 1024 * 1024) body = data;
        dispatch_semaphore_signal(done);
    }] resume];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(35 * NSEC_PER_SEC)));
    return body;
}
static void AutoACAIListRefreshIfNeeded(void) {
    @synchronized (kAIListFetchedKey) {
        if (gAIChannelLoading) return;
        gAIChannelLoading = YES;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL have; @synchronized (kAIListFetchedKey) { have = gAIChannelSet.count > 0; }
        if (!have) AutoACAIListLoadCached();
        @synchronized (kAIListFetchedKey) { have = gAIChannelSet.count > 0; }
        double last = [kPrefs doubleForKey:kAIListFetchedKey];
        if (!have || NSDate.date.timeIntervalSince1970 - last > 4 * 3600) {
            NSData *b = AutoACAIListDownload(@"https://raw.githubusercontent.com/Override92/AiSList/main/AiSList/aislist_blocklist.txt");
            NSData *w = AutoACAIListDownload(@"https://raw.githubusercontent.com/Override92/AiSList/main/AiSList/aislist_warnlist.txt");
            if (b) [b writeToURL:AutoACAIListFile(@"ai_blocklist.txt") atomically:YES];
            if (w) [w writeToURL:AutoACAIListFile(@"ai_warnlist.txt") atomically:YES];
            if (b || w) {
                [kPrefs setDouble:NSDate.date.timeIntervalSince1970 forKey:kAIListFetchedKey];
                AutoACAIListLoadCached();
            }
        }
        @synchronized (kAIListFetchedKey) { gAIChannelLoading = NO; }
    });
}
static BOOL AutoACAIHandleByte(unsigned char c) { return isalnum(c) || c == '_' || c == '-' || c == '.' || c >= 0x80; }
// Dữ liệu thô là protobuf: chuỗi "@handle" đứng sau byte độ dài, mã kênh "UC…" dài 24 ký tự
static BOOL AutoACBytesFromAIChannel(NSData *bytes) {
    if (bytes.length < 8) return NO;
    NSSet<NSString *> *set; @synchronized (kAIListFetchedKey) { set = gAIChannelSet; }
    if (set.count == 0) return NO;
    const unsigned char *raw = bytes.bytes;
    NSUInteger len = MIN(bytes.length, (NSUInteger)262144);
    NSMutableSet<NSString *> *handles = [NSMutableSet set], *channels = [NSMutableSet set];
    for (NSUInteger i = 2; i < len; i++) {
        if (raw[i] == '@') {
            NSUInteger size = 0;
            if (raw[i - 1] == '/' && i >= 3 && (raw[i - 3] & 0x07) == 2) size = (NSUInteger)raw[i - 2] - 1;
            else if ((raw[i - 2] & 0x07) == 2) size = raw[i - 1];
            if (size < 4 || size > 100 || i + size > len) continue;
            BOOL ok = YES;
            for (NSUInteger k = i + 1; k < i + size && ok; k++) ok = AutoACAIHandleByte(raw[k]);
            if (!ok) continue;
            NSString *h = [[NSString alloc] initWithBytes:raw + i length:size encoding:NSUTF8StringEncoding];
            if (h) [handles addObject:h.lowercaseString];
        } else if (raw[i] == 'U' && i + 24 <= len && raw[i + 1] == 'C' && (raw[i - 1] == 24 || raw[i - 1] == '/')) {
            BOOL ok = YES;
            for (NSUInteger k = i + 2; k < i + 24 && ok; k++) ok = isalnum(raw[k]) || raw[k] == '_' || raw[k] == '-';
            if (!ok) continue;
            NSString *c = [[NSString alloc] initWithBytes:raw + i length:24 encoding:NSASCIIStringEncoding];
            if (c) [channels addObject:c];
        }
    }
    if (channels.count > 1) return NO;   // hàng gộp nhiều kênh: không kết luận
    for (NSString *h in handles) if ([set containsObject:h]) return YES;
    for (NSString *c in channels) if ([set containsObject:c]) return YES;
    return NO;
}
// Nhãn rõ ràng → AI ngay; dấu hiệu phụ chỉ tính khi có từ 2 loại khác nhau trở lên (giảm chặn nhầm)
static BOOL AutoACBytesLookAI(NSData *d) {
    if (AutoACBytesContainCI(d, kAutoACAINeedles)) return YES;
    if (AutoACBytesFromAIChannel(d)) return YES;   // kênh nằm trong danh sách kênh AI / nghi ngờ AI
    if (d.length == 0) return NO;
    NSUInteger n = MIN(d.length, (NSUInteger)65536);
    uint8_t *buf = (uint8_t *)malloc(n);
    if (!buf) return NO;
    const uint8_t *src = d.bytes;
    for (NSUInteger i = 0; i < n; i++) buf[i] = (src[i] >= 'A' && src[i] <= 'Z') ? src[i] + 32 : src[i];
    int hits = 0;
    for (const char *const *p = kAutoACAIWeakNeedles; *p && hits < 2; p++) if (memmem(buf, n, *p, strlen(*p)) != NULL) hits++;
    free(buf);
    return hits >= 2;
}
static BOOL AutoACSecEntryIsReel(id entry);
static BOOL AutoACSecEntryIsReel(id entry) {
    SEL has = NSSelectorFromString(@"hasReelItemRenderer");
    if (!AutoACSecIsYTObject(entry)) return NO;
    if ([entry respondsToSelector:has] && ((BOOL (*)(id, SEL))objc_msgSend)(entry, has)) return YES;
    id nested = AutoACSecChild(entry, NSSelectorFromString(@"elementRenderer"));
    if (nested && nested != entry && [nested respondsToSelector:has] && ((BOOL (*)(id, SEL))objc_msgSend)(nested, has)) return YES;
    return NO;
}
// Loại nội dung của một section (nhớ kết quả theo từng section). Thanh chip lọc không bao giờ bị lọc.
static NSUInteger AutoACSectionKind(id section) {
    if (!AutoACSecIsYTObject(section)) return 0;
    if ([NSStringFromClass([section class]) isEqualToString:@"YTIFeedFilterChipBarRenderer"]) return 0;
    NSNumber *memo = objc_getAssociatedObject(section, kAutoACSecKindKey);
    if (memo) return memo.unsignedIntegerValue;
    NSUInteger kind = 0;
    NSArray *entries = AutoACSecChild(section, NSSelectorFromString(@"contentsArray"));
    if ([entries isKindOfClass:NSArray.class] && entries.count > 0) {
        BOOL allReel = YES;
        for (id entry in entries) if (!AutoACSecEntryIsReel(entry)) { allReel = NO; break; }
        if (allReel) kind |= AutoACSecShorts;
    }
    NSData *bytes = AutoACSecBytes(section);
    if (bytes.length == 0) bytes = AutoACSecDescendantBytes(section);
    if (bytes.length > 0) {
        // Hàng game (Playables): có mã playables/mini_app và KHÔNG có ảnh bìa video (i.ytimg.com/vi/)
        if (AutoACBytesContainCI(bytes, kAutoACGameNeedles) && !AutoACSecBytesContain(bytes, @[@"ytimg.com/vi/", @"ytimg.com/vi_webp/", @"watchendpoint", @"reelwatchendpoint"]))
            kind |= AutoACSecGame;
        if (!(kind & AutoACSecShorts) && AutoACSecBytesContain(bytes, @[@"/oar2.jpg", @"reel_shelf", @"reelwatchendpoint", @"shorts_lockup",
                                                                         @"shorts_shelf", @"shorts_video_cell", @"shortslockup",
                                                                         @"shortslockupviewmodel", @"shortsshelfeml"])) kind |= AutoACSecShorts;
        // Video đang phát trực tiếp mang biểu tượng huy hiệu LIVE
        if (AutoACSecBytesContain(bytes, @[@"youtube_outline_experimental/live_24pt", @"youtube_outline_experimental/live_",
                                           @"youtube_outline/live_", @"youtube_fill_experimental/live_", @"_live_24pt", @"live_16pt", @"live_20pt",
                                           @"BADGE_STYLE_TYPE_LIVE_NOW", @"badge_style_type_live_now", @"STYLE_LIVE_NOW", @"style_live_now",
                                           @"live_badge", @"LIVE_BADGE", @"LIVE_NOW", @"live_now", @"live_lockup", @"is_live_stream",
                                           @"liveBadge", @"liveNow", @"liveBroadcastDetails", @"\"is_live\"", @"isLiveBroadcast",
                                           @"watching_now", @"watchingNow", @"concurrent_viewers"])) kind |= AutoACSecLive;
    }
    objc_setAssociatedObject(section, kAutoACSecKindKey, @(kind), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return kind;
}
// Mã trang duyệt (FEwhat_to_watch, FEsubscriptions, mã kênh…) của bộ điều khiển danh sách hoặc bộ điều khiển cha của nó
static NSString *AutoACFeedBrowseID(id receiver) {
    id walk = receiver;
    for (NSUInteger depth = 0; walk != nil && depth < 12; depth++) {
        for (NSString *name in @[@"browseID", @"browseIdentifier"]) {
            SEL sel = NSSelectorFromString(name);
            if (![walk respondsToSelector:sel]) continue;
            id v = ((id (*)(id, SEL))objc_msgSend)(walk, sel);
            if ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) return v;
        }
        SEL parentSel = NSSelectorFromString(@"parentViewController");
        id parent = [walk respondsToSelector:parentSel] ? ((id (*)(id, SEL))objc_msgSend)(walk, parentSel) : nil;
        if (!parent || parent == walk) break;
        walk = parent;
    }
    return nil;
}
static BOOL AutoACIsChannelBrowseID(NSString *bid) {
    if ([bid hasPrefix:@"UC"] || [bid hasPrefix:@"@"] || [bid isEqualToString:@"CHANNELS"]) return YES;
    NSRange slash = [bid rangeOfString:@"/" options:NSBackwardsSearch];
    if (slash.location == NSNotFound) return NO;
    NSString *tab = [[bid substringFromIndex:slash.location + 1] lowercaseString];
    return [@[@"videos", @"shorts", @"streams", @"live", @"community", @"playlists", @"featured", @"home"] containsObject:tab];
}
// Section chứa nhiều kết quả (tìm kiếm) có xen hàng Short: chỉ bỏ các mục Short. Trả về NO khi phải bỏ cả section.
static BOOL AutoACDropShortsEntries(id section) {
    id contents = AutoACSecChild(section, NSSelectorFromString(@"contentsArray"));
    if (![contents isKindOfClass:NSMutableArray.class] || [contents count] < 2) return NO;
    NSMutableIndexSet *drop = [NSMutableIndexSet indexSet];
    [(NSArray *)contents enumerateObjectsUsingBlock:^(id entry, NSUInteger index, __unused BOOL *stop) {
        if (AutoACSectionKind(entry) & AutoACSecShorts) [drop addIndex:index];
    }];
    if (drop.count == [contents count]) return NO;
    if (drop.count == 0) return YES;
    [(NSMutableArray *)contents removeObjectsAtIndexes:drop];
    return YES;
}
// Section có video do AI tạo: bỏ riêng các mục khớp (giữ phần còn lại). Trả về NO khi phải bỏ cả section.
static BOOL AutoACDropAIEntries(id section) {
    if (!AutoACSecIsYTObject(section) || [NSStringFromClass([section class]) isEqualToString:@"YTIFeedFilterChipBarRenderer"]) return YES;
    id contents = AutoACSecChild(section, NSSelectorFromString(@"contentsArray"));
    if ([contents isKindOfClass:NSMutableArray.class] && [contents count] > 0) {
        NSMutableIndexSet *drop = [NSMutableIndexSet indexSet];
        [(NSArray *)contents enumerateObjectsUsingBlock:^(id entry, NSUInteger index, __unused BOOL *stop) {
            if (AutoACBytesLookAI(AutoACSecBytes(entry))) [drop addIndex:index];
        }];
        if (drop.count == 0) return YES;
        if (drop.count == [contents count]) return NO;
        [(NSMutableArray *)contents removeObjectsAtIndexes:drop];
        gDropBanner += drop.count;
        return YES;
    }
    return !AutoACBytesLookAI(AutoACSecBytes(section));
}
static NSArray *AutoACFilterFeedSections(id receiver, NSArray *sections) {
    if (![sections isKindOfClass:NSArray.class] || sections.count == 0) return sections;
    BOOL hideShorts = [kPrefs boolForKey:kHideShortsShelfKey];
    BOOL hideLive = [kPrefs boolForKey:kHideLiveKey];
    BOOL hideGames = [kPrefs boolForKey:kHideGamesKey];
    BOOL hideAI = [kPrefs boolForKey:kHideAIKey];
    if (!hideShorts && !hideLive && !hideGames && !hideAI) return sections;
    if (hideAI) AutoACAIListRefreshIfNeeded();
    NSString *bid = AutoACFeedBrowseID(receiver);
    // Chỉ lọc ở Trang chủ / Đăng ký (mã rõ ràng) — mọi mã trang khác (Bạn, Xem sau, danh sách phát, tải xuống, trang kênh…) giữ nguyên, khỏi tốn thời gian quét dữ liệu thô
    if (bid.length && ![bid hasPrefix:@"FEwhat_to_watch"] && ![bid hasPrefix:@"FEsubscriptions"] && ![bid isEqualToString:@"UNKNOWN"] && ![bid hasPrefix:@"FEsearch"] && ![bid hasPrefix:@"search"]) return sections;
    CFTimeInterval secT0 = CACurrentMediaTime();
    // Lịch sử, thư viện và mọi trang kênh (kể cả tab Trực tiếp của YouTube, tab Shorts của kênh): giữ nguyên toàn bộ
    if ([@[@"FEhistory", @"FElibrary", @"FEplaylist_aggregation"] containsObject:bid ?: @""]) return sections;
    if ([bid hasPrefix:@"VL"] || [bid hasPrefix:@"FEdownloads"] || [bid hasPrefix:@"FEplaylist"] || [bid hasPrefix:@"FElib"] || [bid hasPrefix:@"FEhist"]) return sections;   // danh sách phát, Xem sau, Tải xuống…: không có gì để lọc, quét chỉ tốn thời gian
    // Mã trang không rõ (trống hoặc "UNKNOWN"): chỉ lọc khi tab đang chọn là Trang chủ / Đăng ký. Tab Bạn và các trang phụ nạp lô riêng mà không mang mã → trước đây bị lọc nhầm (mất hàng Short/shelf của Lịch sử, Danh sách phát)
    if (bid.length == 0 || [bid isEqualToString:@"UNKNOWN"]) {
        if (gListOnChannelPage) return sections;
        NSString *tabIdent = gListTabIdent;
        if (tabIdent.length == 0) bid = @"FEwhat_to_watch";   // chưa đọc được tab (mới mở app): coi như Trang chủ như trước
        else if ([tabIdent isEqualToString:@"FEwhat_to_watch"] || [tabIdent isEqualToString:@"FEsubscriptions"]) bid = tabIdent;
        else return sections;
    }
    if (bid.length ? AutoACIsChannelBrowseID(bid) : gListOnChannelPage) return sections;
    if (!([bid isEqualToString:@"FEwhat_to_watch"] || [bid isEqualToString:@"FEsubscriptions"])) hideLive = NO;
    if (![bid isEqualToString:@"FEwhat_to_watch"]) hideGames = NO;   // game chỉ ẩn ở Trang chủ
    if (hideLive) {
        // Chip "Trực tiếp" của Trang chủ / Đăng ký nạp một trang toàn video live: lô nào có từ nửa số section là live thì giữ lại
        NSUInteger live = 0;
        for (id section in sections) if (AutoACSectionKind(section) & AutoACSecLive) live++;
        if (live >= 3 && live * 2 >= sections.count) hideLive = NO;
    }
    if (!hideShorts && !hideLive && !hideGames && !hideAI) return sections;
    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:sections.count];
    for (id section in sections) {
        NSUInteger kind = AutoACSectionKind(section);
        if (hideShorts && (kind & AutoACSecShorts)) {
            if (AutoACDropShortsEntries(section)) { [filtered addObject:section]; continue; }
            gDropShelf++;
            AutoACNoteFilter([NSString stringWithFormat:AutoACT(@"bỏ section Short ở %@"), bid ?: @"?"]);
            continue;
        }
        if (hideGames && (kind & AutoACSecGame)) {
            gDropGame++;
            AutoACNoteFilter([NSString stringWithFormat:AutoACT(@"bỏ section game ở %@"), bid ?: @"?"]);
            continue;
        }
        if (hideAI && !AutoACDropAIEntries(section)) {
            gDropShelf++;
            AutoACNoteFilter([NSString stringWithFormat:AutoACT(@"bỏ section video AI ở %@"), bid ?: @"?"]);
            continue;
        }
        if (hideLive && (kind & AutoACSecLive)) {
            gDropLive++;
            AutoACNoteFilter([NSString stringWithFormat:AutoACT(@"bỏ section video trực tiếp ở %@"), bid ?: @"?"]);
            continue;
        }
        [filtered addObject:section];
    }
    {
        double ms = (CACurrentMediaTime() - secT0) * 1000.0;
        if (ms > 40.0) AutoACEvent(@"lọc section chậm: %.0fms · %lu section · mã=%@ · tab=%@", ms, (unsigned long)sections.count, bid ?: @"-", gListTabIdent ?: @"-");
    }
    return filtered;
}

// Làm mới thanh tab ngay khi màn hình Short hiện / biến mất (đổi nền, màu icon, kể cả tab thêm), rồi lặp lại sau khi chuyển cảnh xong
static void ACGRefreshBarForReel(void) {
    void (^run)(void) = ^{
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
                for (NSUInteger visited = 0; queue.count != 0 && visited < 3000; visited++) {
                    UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
                    if (ACGIsPivotBarView(v)) { ACGApplyPivotBarBackground(v); ACGRecolorExtraTabs(v); [v setNeedsLayout]; return; }
                    [queue addObjectsFromArray:v.subviews];
                }
            }
        }
    };
    run();
    for (NSNumber *d in @[@0.15, @0.5]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), run);
}

void AutoACInstallShortsShelfHooks(void) {
    AutoACHook(@"YTAppReelWatchRootViewController", @"viewWillAppear:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIViewController *self_, BOOL animated) {
            if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, animated);
            gACGVisibleReelRoot = self_;
            ACGRefreshBarForReel();
        };
    });
    AutoACHook(@"YTAppReelWatchRootViewController", @"viewDidDisappear:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIViewController *self_, BOOL animated) {
            if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, animated);
            if (gACGVisibleReelRoot == self_) gACGVisibleReelRoot = nil;
            ACGRefreshBarForReel();
        };
    });
    AutoACHook(@"YTInnerTubeCollectionViewController", @"sectionControllersForSectionRenderers:reloadingSectionControllerByRenderer:", NO, "@", ^id(IMP original, SEL selector) {
        return ^id(id self_, NSArray *sections, id reload) {
            NSArray *filtered = AutoACFilterFeedSections(self_, sections);
            return ((id (*)(id, SEL, id, id))original)(self_, selector, filtered, reload);
        };
    });
    AutoACHook(@"YTIElementRenderer", @"elementData", NO, "@16", ^id(IMP original, SEL selector) {
        return ^id(id self_) {
            // Hàm gốc (kèm bộ quét quảng cáo của YouTube X bên dưới, `getAdString` đo thấy 1–3,5 giây ở tab Bạn / Xem sau) chạy lại cho từng phần tử mỗi lần bố cục:
            // kết quả của một phần tử không đổi nên ghi nhớ theo phần tử (mọi tab) để chỉ quét một lần
            static const void *kElemCacheKey = &kElemCacheKey;
            id (^cachedOriginal)(id) = ^id(id obj) {
                id cached = objc_getAssociatedObject(obj, kElemCacheKey);
                if (cached) return cached;
                id result = ((id (*)(id, SEL))original)(obj, selector);
                if (result) objc_setAssociatedObject(obj, kElemCacheKey, result, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                return result;
            };
            static BOOL fPost, fMix, fGame, fAI, fLive;
            static CFTimeInterval at = -10;
            CFTimeInterval now = CACurrentMediaTime();
            if (now - at > 1.0) {   // hàm này chạy rất nhiều lần khi lướt: đọc cài đặt nhớ 1 giây
                fPost = [kPrefs boolForKey:kHideCommunityKey];
                fMix = [kPrefs boolForKey:kHideMixesKey]; fGame = [kPrefs boolForKey:kHideGamesKey];
                fAI = [kPrefs boolForKey:kHideAIKey];
                fLive = [kPrefs boolForKey:kHideLiveKey];
                at = now;
                // Làm mới tab hiện tại (rate-limited 0,5 s bên trong) để gListFilterAllowed có dữ liệu
                AutoACRefreshListScope();
            }
            // Hàng Short và video trực tiếp KHÔNG lọc ở đây nữa: đã lọc ở mức section (AutoACFilterFeedSections).
            // Bài đăng / Mix / game chỉ lọc ở Trang chủ (bỏ phần tử ở tab khác để lại khoảng trắng).
            BOOL others = fPost || fMix || fGame || fLive;   // thẻ Premium không xử lý ở đây nữa: chỉ nhận theo mã của ô (AutoACFilterFeedCell)
            // Chỉ quét mô tả ở Trang chủ / Đăng ký / tìm kiếm: ở tab Bạn, Xem sau… `description` của một phần tử có thể tốn hàng trăm ms (log đo khựng 1,2–3,5 giây ở tab Bạn)
            NSString *tabScope = gListTabIdent;
            BOOL scopeTabOK = (tabScope.length == 0 && !gListTabEverRead) || [tabScope isEqualToString:@"FEwhat_to_watch"] || [tabScope isEqualToString:@"FEsubscriptions"] || [tabScope hasPrefix:@"FEsearch"] || [tabScope hasPrefix:@"search"];
            BOOL otherScope = others && scopeTabOK && gListFilterAllowed && !(gShortsOnScreenAt > 0 && now - gShortsOnScreenAt < 2.5) && !AutoACWatchPageOnScreen();
            // Lọc video AI chỉ cần ở Trang chủ / Đăng ký (và tìm kiếm, vốn thuộc tab đang chọn). Ở tab Bạn, Xem sau… không có video AI cần ẩn,
            // mà `description` của từng phần tử là việc rất nặng: báo cáo đo thấy vào tab Bạn bị treo 4,2 giây vì chạy nó cho cả trăm phần tử lịch sử / danh sách phát
            NSString *tabNow = gListTabIdent;
            BOOL aiTabOK = (tabNow.length == 0 && !gListTabEverRead) || [tabNow isEqualToString:@"FEwhat_to_watch"] || [tabNow isEqualToString:@"FEsubscriptions"];
            BOOL aiHere = fAI && aiTabOK && !AutoACWatchPageOnScreen() && !(gShortsOnScreenAt > 0 && now - gShortsOnScreenAt < 2.5);
            if (!otherScope && !aiHere) return cachedOriginal(self_);
            static const void *kVerdictKey = &kVerdictKey;
            NSNumber *verdict = objc_getAssociatedObject(self_, kVerdictKey);   // 0 giữ, 3 bài đăng, 4 Mix, 5 game, 7 video AI
            if (!verdict) {
                // Ngân sách thời gian: `description` rất nặng (đo thấy một lượt nạp tab treo 1–3 giây). Mỗi vòng lặp sự kiện tối đa 50ms cho việc này;
                // hết ngân sách thì phần tử đó tạm để nguyên (chưa ghi kết luận) và được xét lại ở lần gọi sau
                static double spentMs; static BOOL resetQueued;
                // Trần theo cửa sổ 3 giây: tổng cộng ≤ 200ms cho việc quét mô tả, quá thì thôi quét tới hết cửa sổ (trước đây nhiều vòng × 50ms cộng lại thành khựng 1–3 giây ở tab Bạn / Xem sau)
                static double winStart, winSpent;
                if (now - winStart > 3.0) { winStart = now; winSpent = 0; }
                if (winSpent > 200.0) return cachedOriginal(self_);
                if (spentMs > 50.0) {
                    if (!resetQueued) { resetQueued = YES; dispatch_async(dispatch_get_main_queue(), ^{ spentMs = 0; resetQueued = NO; }); }
                    return cachedOriginal(self_);
                }
                CFTimeInterval t0 = CACurrentMediaTime();
                if (!resetQueued) { resetQueued = YES; dispatch_async(dispatch_get_main_queue(), ^{ spentMs = 0; resetQueued = NO; }); }
                NSString *d = [self_ description];
                NSInteger v = 0;
                if (d.length && ![d containsString:@"history*"]) {
                    if ([d containsString:@"id.ui.backstage.original_post"] || [d containsString:@"id_ui_backstage_original_post"] ||
                             [d containsString:@"backstage_original_post"]) v = 3;
                    else if ([d containsString:@"feed_nudge"]) v = 4;
                    else if ([d containsString:@"playables"] || [d containsString:@"playable_"] || [d containsString:@"mini_app"] || [d containsString:@"game_shelf"] || [d containsString:@"mini_games"]) v = 5;
                    else if (AutoACLooksAIGenerated(d)) v = 7;
                    else if (AutoACDescLooksLive(d)) v = 8;
                }
                // Mục 4 / 5 / 6 (Mix, game, thẻ Premium) mà mô tả lại là video thật thì chắc chắn khớp nhầm: giữ lại
                if (v >= 4 && v <= 5 && AutoACDescLooksLikeVideo(d)) {
                    AutoACNoteFilter([NSString stringWithFormat:AutoACT(@"mục %ld có dấu hiệu video → giữ (%lu ký tự)"), (long)v, (unsigned long)d.length]);
                    v = 0;
                }
                verdict = @(v);
                spentMs += (CACurrentMediaTime() - t0) * 1000.0; winSpent += (CACurrentMediaTime() - t0) * 1000.0;
                objc_setAssociatedObject(self_, kVerdictKey, verdict, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            switch (verdict.integerValue) {
                case 3: if (fPost && otherScope) { gDropPost++; return nil; } break;
                case 4: if (fMix && otherScope) { if (AutoACDropBudget(4, 4)) { gDropMix++; return nil; } AutoACNoteFilter(AutoACT(@"Mix vượt hạn mức → giữ lại")); } break;
                case 5: if (fGame && otherScope) { if (AutoACDropBudget(5, 4)) { gDropGame++; return nil; } AutoACNoteFilter(AutoACT(@"game vượt hạn mức → giữ lại")); } break;
                case 7: if (aiHere) { gDropShelf++; return nil; } break;
                case 8: if (fLive && otherScope && !gListOnChannelPage) {
                            if (AutoACDropBudget(3, 6)) { gDropLive++; return nil; }
                            AutoACNoteFilter(AutoACT(@"video trực tiếp vượt hạn mức → giữ lại"));
                        } break;
            }
            return cachedOriginal(self_);
        };
    });
    AutoACHook(@"YTAsyncCollectionView", @"cellForItemAtIndexPath:", NO, "@", ^id(IMP original, SEL selector) {
        return ^id(id self_, NSIndexPath *indexPath) {
            UICollectionViewCell *cell = ((id (*)(id, SEL, id))original)(self_, selector, indexPath);
            return AutoACFilterFeedCell(self_, cell, indexPath);
        };
    });
    AutoACHook(@"YTAsyncCollectionView", @"collectionView:cellForItemAtIndexPath:", NO, "@", ^id(IMP original, SEL selector) {
        return ^id(id self_, id collectionView, NSIndexPath *indexPath) {
            UICollectionViewCell *cell = ((id (*)(id, SEL, id, id))original)(self_, selector, collectionView, indexPath);
            return AutoACFilterFeedCell(self_, cell, indexPath);
        };
    });
    AutoACHook(@"YTReelWatchHeaderView", @"setActionElement:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id element) {
            if (([kPrefs boolForKey:kHidePaidPromoKey] || [kPrefs boolForKey:kHideShopTagKey])) return;
            ((void (*)(id, SEL, id))original)(self_, selector, element);
        };
    });
}

// ── Ẩn Short phát trực tiếp (gộp vào công tắc "Ẩn Trực tiếp"): videoType 4 = live, 7 = xem trước live ──
static NSInteger AutoACReelVideoType(id obj) {
    if (!obj) return 0;
    SEL sel = NSSelectorFromString(@"videoType");
    if (![obj respondsToSelector:sel]) return 0;
    switch (AutoACReturnKind(obj, sel)) {
        case 'q': case 'l': return ((NSInteger (*)(id, SEL))objc_msgSend)(obj, sel);
        case 'Q': case 'L': return (NSInteger)((NSUInteger (*)(id, SEL))objc_msgSend)(obj, sel);
        case 'i': return ((int (*)(id, SEL))objc_msgSend)(obj, sel);
        case 'I': return (NSInteger)((unsigned int (*)(id, SEL))objc_msgSend)(obj, sel);
        case 's': return ((short (*)(id, SEL))objc_msgSend)(obj, sel);
        case 'c': return ((signed char (*)(id, SEL))objc_msgSend)(obj, sel);
        default: return 0;
    }
}

static BOOL AutoACLiveShortType(NSInteger t) { return t == 4 || t == 7; }

static BOOL AutoACLiveShortEndpoint(id endpoint) {
    if (!endpoint || ![kPrefs boolForKey:kHideLiveKey]) return NO;
    id reel = endpoint;
    if (![endpoint respondsToSelector:NSSelectorFromString(@"videoType")]) {
        SEL ws = NSSelectorFromString(@"reelWatchEndpoint");
        if (![endpoint respondsToSelector:ws] || AutoACReturnKind(endpoint, ws) != '@') return NO;
        reel = ((id (*)(id, SEL))objc_msgSend)(endpoint, ws);
    }
    return AutoACLiveShortType(AutoACReelVideoType(reel));
}

static BOOL AutoACLiveShortModel(id model) {
    if (!model || ![kPrefs boolForKey:kHideLiveKey]) return NO;
    Class reelCls = NSClassFromString(@"YTReelModel");
    if (!reelCls || ![model isKindOfClass:reelCls]) return NO;
    return AutoACLiveShortType(AutoACReelVideoType(model));
}

void AutoACInstallLiveShortsHooks(void) {
    AutoACHook(@"YTReelContentModel", @"makeContentModelForEntry:", YES, "@", ^id(IMP original, SEL selector) {
        return ^id(id self_, id entry) {
            SEL cs = NSSelectorFromString(@"command");
            if (entry && [kPrefs boolForKey:kHideLiveKey] && [entry respondsToSelector:cs] && AutoACReturnKind(entry, cs) == '@') {
                id cmd = ((id (*)(id, SEL))objc_msgSend)(entry, cs);
                if (AutoACLiveShortEndpoint(cmd)) return nil;
            }
            return ((id (*)(id, SEL, id))original)(self_, selector, entry);
        };
    });
    AutoACHook(@"YTReelContentModel", @"shouldDisplay", NO, "B", ^id(IMP original, SEL selector) {
        return ^BOOL(id self_) {
            if (AutoACLiveShortModel(self_)) return NO;
            return ((BOOL (*)(id, SEL))original)(self_, selector);
        };
    });
    AutoACHook(@"YTReelDataSource", @"setReels:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, NSOrderedSet *reels) {
            if ([kPrefs boolForKey:kHideLiveKey] && [reels isKindOfClass:NSOrderedSet.class] && reels.count > 0) {
                NSMutableOrderedSet *kept = [NSMutableOrderedSet orderedSetWithCapacity:reels.count];
                for (id r in reels) if (!AutoACLiveShortModel(r)) [kept addObject:r];
                ((void (*)(id, SEL, id))original)(self_, selector, kept);
                return;
            }
            ((void (*)(id, SEL, id))original)(self_, selector, reels);
        };
    });
    AutoACHook(@"YTReelDataSource", @"insertContentModel:atIndex:", NO, "B", ^id(IMP original, SEL selector) {
        return ^BOOL(id self_, id model, NSUInteger idx) {
            if (AutoACLiveShortModel(model)) return NO;
            return ((BOOL (*)(id, SEL, id, NSUInteger))original)(self_, selector, model, idx);
        };
    });
    AutoACHook(@"YTReelDataSource", @"insertEndpoint:atIndex:", NO, "B", ^id(IMP original, SEL selector) {
        return ^BOOL(id self_, id ep, NSUInteger idx) {
            if (AutoACLiveShortEndpoint(ep)) return NO;
            return ((BOOL (*)(id, SEL, id, NSUInteger))original)(self_, selector, ep, idx);
        };
    });
    AutoACTrace("live shorts hooks installed");
}

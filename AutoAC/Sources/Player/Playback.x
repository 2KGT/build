#import "AutoAC.h"



#pragma mark - Hẹn giờ ngủ

// Chế độ "Cuối video" (giống hẹn giờ gốc của YouTube): dừng đúng lúc video hiện tại hết, không tự phát video kế
BOOL gSleepAtEnd = NO;
static NSString *gSleepAtEndVideo = nil;
BOOL AutoACSleepActive(void) { return gSleepEnd != nil || gSleepAtEnd; }

static void AutoACSleepEndFinish(NSUInteger token) {
    if (token != gSleepToken || !gSleepAtEnd) return;
    gSleepAtEnd = NO;
    gSleepAtEndVideo = nil;
    AutoACRefreshSleepButton();
    id player = gPlayerVC;
    SEL pause = NSSelectorFromString(@"pause");
    if ([player respondsToSelector:pause]) ((void (*)(id, SEL))objc_msgSend)(player, pause);
    AutoACShowHub(@"pause.circle.fill", UIColor.systemIndigoColor, AutoACT(@"Đã tạm dừng"), AutoACT(@"Hết video"), 2.6);
}

// Theo dõi mỗi 0,5 giây; còn dưới ~1,2 giây thì hẹn đúng lúc rồi dừng (nhịp báo thời gian của YouTube thưa nên không dựa vào nó)
static void AutoACSleepEndPoll(NSUInteger token) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (token != gSleepToken || !gSleepAtEnd) return;
        NSString *vid = AutoACCurrentVideoID();
        if (gSleepAtEndVideo.length && vid.length && ![vid isEqualToString:gSleepAtEndVideo]) {   // đã sang video khác (YouTube tự chuyển kịp): dừng ngay
            AutoACSleepEndFinish(token);
            return;
        }
        id player = gPlayerVC;
        double duration = player ? AutoACPlayerDouble(player, @[@"currentVideoTotalMediaTime", @"currentVideoTotalTime",
                                                                  @"currentVideoDuration", @"totalMediaTime"]) : 0;
        double time = player ? AutoACPlayerDouble(player, @[@"currentVideoMediaTime", @"currentVideoTime"]) : 0;
        if (duration > 1 && time > 0) {
            double rate = AutoACPlayerDouble(player, @[@"currentPlaybackRate", @"playbackRate", @"currentRate"]);
            if (rate <= 0) rate = 1;
            double remaining = (duration - time) / rate;
            if (remaining <= 1.2) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(remaining - 0.15, 0.0) * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (token != gSleepToken || !gSleepAtEnd) return;
                    id p = gPlayerVC;
                    double t2 = p ? AutoACPlayerDouble(p, @[@"currentVideoMediaTime", @"currentVideoTime"]) : 0;
                    if (t2 > 0 && (duration - t2) / rate > 1.2) { AutoACSleepEndPoll(token); return; }   // người dùng đã tua lại
                    AutoACSleepEndFinish(token);
                });
                return;
            }
        }
        AutoACSleepEndPoll(token);
    });
}

void AutoACSetSleepTimer(NSInteger minutes) {
    gSleepToken++;
    NSUInteger token = gSleepToken;
    gSleepAtEnd = NO;
    gSleepAtEndVideo = nil;
    if (minutes == 0) {
        gSleepEnd = nil;
        AutoACRefreshSleepButton();
        AutoACShowHub(@"moon", UIColor.systemGrayColor, AutoACT(@"Đã tắt hẹn giờ"), @"", 2.0);
        return;
    }
    if (minutes < 0) {   // Cuối video
        gSleepEnd = nil;
        gSleepAtEnd = YES;
        gSleepAtEndVideo = AutoACCurrentVideoID();
        AutoACRefreshSleepButton();
        AutoACShowHub(@"moon.fill", UIColor.systemIndigoColor, AutoACT(@"Dừng khi hết video"), @"", 2.2);
        AutoACSleepEndPoll(token);
        return;
    }
    gSleepEnd = [NSDate dateWithTimeIntervalSinceNow:minutes * 60.0];
    AutoACRefreshSleepButton();
    AutoACShowHub(@"moon.fill", UIColor.systemIndigoColor,
                  [NSString stringWithFormat:AutoACT(@"Dừng sau %ld phút"), (long)minutes], @"", 2.2);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(minutes * 60.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (token != gSleepToken) return;
        gSleepEnd = nil;
        AutoACRefreshSleepButton();
        id player = gPlayerVC;
        SEL pause = NSSelectorFromString(@"pause");
        if ([player respondsToSelector:pause]) ((void (*)(id, SEL))objc_msgSend)(player, pause);
        AutoACShowHub(@"pause.circle.fill", UIColor.systemIndigoColor, AutoACT(@"Đã tạm dừng"), AutoACT(@"Hẹn giờ"), 2.6);
    });
}
#pragma mark - Phụ đề, bình luận, ảnh bài đăng

static NSString *AutoACClock(long ms) {
    long s = ms / 1000;
    if (s >= 3600) return [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, (s / 60) % 60, s % 60];
    return [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
}

// Phụ đề json3: events[].segs[].utf8, mốc tStartMs
static NSString *AutoACParseJSON3(NSData *data, BOOL stamps) {
    id obj = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSArray *events = [obj isKindOfClass:NSDictionary.class] ? obj[@"events"] : nil;
    if (![events isKindOfClass:NSArray.class]) return nil;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSDictionary *e in events) {
        if (![e isKindOfClass:NSDictionary.class]) continue;
        NSArray *segs = e[@"segs"];
        if (![segs isKindOfClass:NSArray.class]) continue;
        NSMutableString *t = [NSMutableString string];
        for (NSDictionary *s in segs) {
            NSString *u = [s isKindOfClass:NSDictionary.class] ? s[@"utf8"] : nil;
            if ([u isKindOfClass:NSString.class]) [t appendString:u];
        }
        NSString *line = [[t stringByReplacingOccurrencesOfString:@"\n" withString:@" "]
                          stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (line.length == 0) continue;
        if (stamps) line = [NSString stringWithFormat:@"[%@] %@", AutoACClock([e[@"tStartMs"] longValue]), line];
        [lines addObject:line];
    }
    return lines.count ? [lines componentsJoinedByString:@"\n"] : nil;
}

static void AutoACShareTextFile(NSString *text, NSString *name) {
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[name stringByAppendingString:@".txt"]];
    [text writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[[NSURL fileURLWithPath:file]] applicationActivities:nil];
    UIViewController *top = AutoACTopViewController();
    share.popoverPresentationController.sourceView = top.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 1, 1);
    [top presentViewController:share animated:YES completion:nil];
}
static void AutoACOfferText(NSString *text, NSString *name) {
    AutoACPresentSheet(name, nil, @[AutoACT(@"Sao chép"), AutoACT(@"Lưu thành tệp .txt")], ^(NSInteger i) {
        if (i == 0) { AutoACCopyText(text, AutoACT(@"Đã sao chép")); return; }
        AutoACShareTextFile(text, name);
    });
}

static BOOL gSubDirect = NO, gSubSaveFile = NO;   // chế độ một chạm từ menu tải: sao chép luôn / lưu tệp luôn
static void AutoACFetchSubtitle(NSDictionary *track, BOOL stamps, NSString *tlang) {
    BOOL direct = gSubDirect, saveFile = gSubSaveFile; gSubDirect = gSubSaveFile = NO;
    NSString *base = track[@"baseUrl"];
    if (![base isKindOfClass:NSString.class]) return;
    NSString *urlString = [base stringByAppendingString:@"&fmt=json3"];
    if (tlang.length) urlString = [urlString stringByAppendingFormat:@"&tlang=%@", tlang];
    AutoACShowHub(@"captions.bubble.fill", UIColor.systemBlueColor, AutoACT(@"Đang lấy phụ đề"), @"", 60);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSURL *url = [NSURL URLWithString:urlString];
        NSInteger status = 0;
        NSData *data = url ? AutoACHTTP([NSURLRequest requestWithURL:url], &status) : nil;
        NSString *text = status == 200 ? AutoACParseJSON3(data, stamps) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [gHub removeFromSuperview];
            if (text.length == 0) {
                AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor,
                              AutoACT(@"Không lấy được phụ đề"), AutoACT(@"Video có thể không có phụ đề"), 2.8);
                return;
            }
            NSString *name = stamps ? AutoACT(@"Phụ đề kèm thời gian") : AutoACT(@"Phụ đề");
            if (saveFile) AutoACShareTextFile(text, name);
            else if (direct) AutoACCopyText(text, AutoACT(@"Đã sao chép phụ đề"));
            else AutoACOfferText(text, name);
        });
    });
}

void AutoACCopySubtitles(BOOL stamps, NSString *tlang) {
    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
        NSArray *tracks = json[@"captions"][@"playerCaptionsTracklistRenderer"][@"captionTracks"];
        if (![tracks isKindOfClass:NSArray.class] || tracks.count == 0) {
            gSubDirect = gSubSaveFile = NO;
            AutoACShowHub(@"exclamationmark.circle.fill", UIColor.systemOrangeColor,
                          AutoACT(@"Video không có phụ đề"), @"", 2.6);
            return;
        }
        if (tracks.count == 1) { AutoACFetchSubtitle(tracks[0], stamps, tlang); return; }
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSDictionary *t in tracks) {
            NSDictionary *n = t[@"name"];
            NSString *label = [n isKindOfClass:NSDictionary.class] ? (n[@"simpleText"] ?: n[@"runs"][0][@"text"]) : nil;
            [names addObject:[label isKindOfClass:NSString.class] ? label : (t[@"languageCode"] ?: AutoACT(@"Phụ đề"))];
        }
        AutoACPresentSheet(AutoACT(@"Chọn phụ đề"), nil, names, ^(NSInteger i) {
            AutoACFetchSubtitle(tracks[i], stamps, tlang);
        });
    });
}

// Ngôn ngữ đích = ngôn ngữ của thiết bị
static NSString *AutoACDeviceLangCode(void) {
    NSString *pref = NSLocale.preferredLanguages.firstObject ?: @"vi";
    if ([pref hasPrefix:@"zh-Hant"] || [pref hasPrefix:@"zh-TW"] || [pref hasPrefix:@"zh-HK"]) return @"zh-TW";
    if ([pref hasPrefix:@"zh"]) return @"zh-CN";
    NSString *base = [pref componentsSeparatedByString:@"-"].firstObject;
    if ([base isEqualToString:@"nb"] || [base isEqualToString:@"nn"]) return @"no";
    if ([base isEqualToString:@"he"]) return @"iw";
    return base.length ? base : @"vi";
}
static NSString *AutoACDeviceLangName(void) {
    NSString *code = AutoACDeviceLangCode();
    NSString *name = [[NSLocale localeWithLocaleIdentifier:@"vi"] localizedStringForLanguageCode:[code componentsSeparatedByString:@"-"].firstObject];
    return name.length ? name : code;
}

// Dịch bằng Google (gtx), sang ngôn ngữ thiết bị
static void AutoACTranslateTo(NSString *text, NSString *lang, void (^done)(NSString *result)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *target = lang.length ? lang : AutoACDeviceLangCode();
        // Văn bản dài (mô tả, bình luận dài) làm URL GET quá dài nên máy chủ trả 414/400 dù mạng vẫn tốt:
        // gửi bằng POST (nội dung trong body) và cắt thành từng đoạn ≤ 1800 ký tự theo dòng
        NSMutableArray<NSString *> *chunks = [NSMutableArray array];
        NSMutableString *cur = [NSMutableString string];
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
            if (cur.length > 0 && cur.length + line.length + 1 > 1800) { [chunks addObject:[cur copy]]; [cur setString:@""]; }
            NSString *rest = line;
            while (rest.length > 1800) {
                if (cur.length > 0) { [chunks addObject:[cur copy]]; [cur setString:@""]; }
                [chunks addObject:[rest substringToIndex:1800]]; rest = [rest substringFromIndex:1800];
            }
            if (cur.length > 0) [cur appendString:@"\n"];
            [cur appendString:rest];
        }
        if (cur.length > 0) [chunks addObject:[cur copy]];

        NSMutableString *out = [NSMutableString string];
        BOOL failed = NO;
        for (NSString *chunk in chunks) {
            NSUInteger before = out.length;
            NSInteger status = 0;
            static NSString *const kUA = @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
            // Nhiều đường dịch: bị giới hạn tần suất (HTTP 429) ở đường này thì thử đường kế
            // Đường đã thành công lần trước được thử đầu tiên; đường vừa bị 429 nghỉ 90 giây (trước đây luôn thử đường 0 trước nên mỗi lần dịch đều mất một vòng thất bại)
            static int preferred = 0; static CFTimeInterval badUntil[3];
            int order[3]; int n = 0; int used = -1;
            CFTimeInterval nowT = CACurrentMediaTime();
            order[n++] = preferred;
            for (int r = 0; r < 3; r++) if (r != preferred) order[n++] = r;
            for (int k = 0; k < 3 && out.length == before; k++) {
                int route = order[k]; used = route;
                if (k > 0 && badUntil[route] > nowT && k < 2) continue;   // đường đang nghỉ: bỏ qua trừ khi là đường cuối cùng
                if (k > 0) [NSThread sleepForTimeInterval:0.3];
                NSMutableURLRequest *req = nil;
                if (route == 0) {
                    req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&dt=t&tl=" stringByAppendingString:target]]];
                    req.HTTPMethod = @"POST";
                    [req setValue:@"application/x-www-form-urlencoded; charset=UTF-8" forHTTPHeaderField:@"Content-Type"];
                    req.HTTPBody = [[@"q=" stringByAppendingString:AutoACEscapeForQuery(chunk)] dataUsingEncoding:NSUTF8StringEncoding];
                } else if (route == 1) {
                    req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=" stringByAppendingString:target]]];
                    req.HTTPMethod = @"POST";
                    [req setValue:@"application/x-www-form-urlencoded; charset=UTF-8" forHTTPHeaderField:@"Content-Type"];
                    req.HTTPBody = [[@"q=" stringByAppendingString:AutoACEscapeForQuery(chunk)] dataUsingEncoding:NSUTF8StringEncoding];
                } else {
                    req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://translate.google.com/translate_a/single?client=gtx&sl=auto&dt=t&tl=" stringByAppendingString:target]]];
                    req.HTTPMethod = @"POST";
                    [req setValue:@"application/x-www-form-urlencoded; charset=UTF-8" forHTTPHeaderField:@"Content-Type"];
                    req.HTTPBody = [[@"q=" stringByAppendingString:AutoACEscapeForQuery(chunk)] dataUsingEncoding:NSUTF8StringEncoding];
                }
                [req setValue:kUA forHTTPHeaderField:@"User-Agent"];
                req.timeoutInterval = 20;
                NSData *data = AutoACHTTP(req, &status);
                id obj = (status == 200 && data.length) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
                if (!obj) { AutoACLog(@"thông báo", @"dịch: đường %d HTTP %ld", route, (long)status); if (status == 429) badUntil[route] = CACurrentMediaTime() + 90; continue; }
                if ([obj isKindOfClass:NSDictionary.class]) {           // dict-chrome-ex: {"sentences":[{"trans":…}]}
                    for (NSDictionary *sn in obj[@"sentences"]) {
                        if ([sn isKindOfClass:NSDictionary.class] && [sn[@"trans"] isKindOfClass:NSString.class]) [out appendString:sn[@"trans"]];
                    }
                } else if ([obj isKindOfClass:NSArray.class] && [obj count] > 0) {
                    id first = obj[0];
                    if ([first isKindOfClass:NSString.class]) [out appendString:first];                         // ["bản dịch", …]
                    else if ([first isKindOfClass:NSArray.class] && [first count] > 0 && [first[0] isKindOfClass:NSString.class] && ![first[0] isEqualToString:@""] && route != 0 && route != 2 && [first count] == 2 && [first[1] isKindOfClass:NSString.class] && [first[1] length] < 8)
                        [out appendString:first[0]];                                                            // [["bản dịch","en"]]
                    else if ([first isKindOfClass:NSArray.class]) {                                              // gtx: [[["đoạn","gốc",…],…],…]
                        for (id p in first) {
                            if ([p isKindOfClass:NSArray.class] && [p count] > 0 && [p[0] isKindOfClass:NSString.class]) [out appendString:p[0]];
                        }
                    }
                }
            }
            if (out.length > before && used >= 0) preferred = used;
            if (out.length == before) {
                AutoACLog(@"thông báo", @"dịch lỗi mọi đường: HTTP cuối %ld · đoạn %lu ký tự", (long)status, (unsigned long)chunk.length);
                failed = YES; break;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done((!failed && out.length) ? [out copy] : nil); });
    });
}

static void AutoACTranslateAndShowTo(NSString *text, BOOL copyToo, NSString *lang) {
    AutoACShowHub(@"character.bubble.fill", UIColor.systemBlueColor, AutoACT(@"Đang dịch"), @"", 60);
    AutoACTranslateTo(text, lang, ^(NSString *result) {
        [gHub removeFromSuperview];
        if (!result) {
            AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không dịch được"), AutoACT(@"Kiểm tra kết nối mạng"), 2.6);
            return;
        }
        if (copyToo) { AutoACCopyText(result, AutoACT(@"Đã dịch và sao chép")); return; }
        gSheetBoxMessage = YES;
        AutoACPresentSheet(AutoACT(@"Bản dịch"), result, @[AutoACT(@"Sao chép bản dịch")], ^(NSInteger i) {
            AutoACCopyText(result, AutoACT(@"Đã sao chép bản dịch"));
        });
    });
}

static void AutoACTranslateAndShow(NSString *text, BOOL copyToo) { AutoACTranslateAndShowTo(text, copyToo, nil); }

// Danh sách ngôn ngữ để chọn khi nhấn giữ "Dịch ngôn ngữ"
static void AutoACPickLanguage(void (^picked)(NSString *code)) {
    NSArray<NSString *> *codes = @[@"vi", @"en", @"zh-CN", @"zh-TW", @"ja", @"ko", @"fr", @"de", @"es", @"pt", @"ru", @"it", @"th", @"id", @"ms", @"hi", @"ar", @"tr", @"nl", @"pl", @"uk"];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *c in codes) {
        NSString *n = [c isEqualToString:@"zh-CN"] ? AutoACT(@"Tiếng Trung (giản thể)") : [c isEqualToString:@"zh-TW"] ? AutoACT(@"Tiếng Trung (phồn thể)")
            : [[NSLocale localeWithLocaleIdentifier:@"vi"] localizedStringForLanguageCode:c];
        if (n.length == 0) n = c;
        n = [[[n substringToIndex:1] uppercaseString] stringByAppendingString:[n substringFromIndex:1]];
        [names addObject:n];
    }
    AutoACPresentSheet(AutoACT(@"Dịch sang"), nil, names, ^(NSInteger i) { if (picked) picked(codes[i]); });
}
static void AutoACOpenYouTubeURL(NSString *path) {
    NSURL *app = [NSURL URLWithString:[@"youtube://www.youtube.com/" stringByAppendingString:path]];
    NSURL *web = [NSURL URLWithString:[@"https://www.youtube.com/" stringByAppendingString:path]];
    [UIApplication.sharedApplication openURL:app options:@{} completionHandler:^(BOOL ok) {
        if (!ok && web) [UIApplication.sharedApplication openURL:web options:@{} completionHandler:nil];
    }];
}
// Kênh của chủ video đang xem
void AutoACOpenOwnerChannel(void) {
    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
        id details = json[@"videoDetails"];
        NSString *channel = [details isKindOfClass:NSDictionary.class] ? details[@"channelId"] : nil;
        if ([channel isKindOfClass:NSString.class] && channel.length) AutoACOpenYouTubeURL([@"channel/" stringByAppendingString:channel]);
        else AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không tìm thấy kênh"), @"", 2.2);
    });
}
// Tìm @handle của người bình luận: nhãn chỉ chứa đúng một @tên trong cây node của bình luận
static NSString *AutoACFindHandleIn(id node, NSUInteger depth) {
    if (!node || depth > 12) return nil;
    for (NSString *key in @[@"attributedText", @"text"]) {
        id v = AutoACNodeValue(node, key);
        NSString *t = [v isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)v string] : ([v isKindOfClass:NSString.class] ? v : nil);
        t = [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length > 1 && t.length < 60 && [t hasPrefix:@"@"] && [t rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet].location == NSNotFound) return t;
    }
    for (id child in AutoACNodeValue(node, @"subnodes")) {
        NSString *h = AutoACFindHandleIn(child, depth + 1);
        if (h.length) return h;
    }
    return nil;
}

// Bảng công cụ văn bản dùng chung cho bình luận và tiêu đề video.
static CFTimeInterval gTextToolsAt = 0;
static void AutoACPresentTextToolsEx(NSString *heading, NSString *text, NSString *copiedMsg, NSString *handle, BOOL withChannel) {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gTextToolsAt < 1.0) return;   // hai cơ chế cùng nhận một lần nhấn giữ thì chỉ mở một bảng
    gTextToolsAt = now;
    [[UIImpactFeedbackGenerator.alloc initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    gSheetHoldRows = [NSIndexSet indexSetWithIndex:1];
    gSheetHoldHandler = ^(NSInteger i) {
        AutoACPickLanguage(^(NSString *code) { AutoACTranslateAndShowTo(text, NO, code); });
    };
    NSMutableArray<NSString *> *opts = [@[AutoACT(@"Sao chép"), AutoACT(@"Dịch ngôn ngữ")] mutableCopy];
    if (withChannel) [opts addObject:AutoACT(@"Xem kênh YouTube")];
    AutoACPresentSheet(heading, [NSString stringWithFormat:AutoACT(@"Chạm Dịch ngôn ngữ: dịch sang %@ · Nhấn giữ: chọn ngôn ngữ khác"), AutoACDeviceLangName()],
        opts, ^(NSInteger i) {
        if (i == 2) { if (handle.length) AutoACOpenYouTubeURL(handle); else AutoACOpenOwnerChannel(); }
        else if (i == 0) AutoACCopyText(text, copiedMsg);
        else AutoACTranslateAndShow(text, NO);
    });
}
void AutoACPresentTextTools(NSString *heading, NSString *text, NSString *copiedMsg, NSString *handle) {
    AutoACPresentTextToolsEx(heading, text, copiedMsg, handle, YES);
}

// Thông tin video (mô tả) cho video đang xem
void AutoACShowVideoInfo(void) {
    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
        id details = json[@"videoDetails"];
        NSString *desc = [details isKindOfClass:NSDictionary.class] ? details[@"shortDescription"] : nil;
        NSString *title = [details isKindOfClass:NSDictionary.class] ? details[@"title"] : nil;
        if ([desc isKindOfClass:NSString.class] && desc.length) AutoACPresentTextToolsEx(AutoACT(@"Mô tả video"), desc, AutoACT(@"Đã sao chép mô tả"), nil, NO);
        else if ([title isKindOfClass:NSString.class] && title.length) AutoACPresentTextTools(AutoACT(@"Tiêu đề video"), title, AutoACT(@"Đã sao chép tiêu đề"), nil);
    });
}

id AutoACNodeValue(id node, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    return [node respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(node, selector) : nil;
}
static id AutoACFindExpandable(id node, NSUInteger depth) {
    if (!node || depth > 12) return nil;
    if ([NSStringFromClass([node class]) isEqualToString:@"ELMExpandableTextNode"]) return node;
    for (id child in AutoACNodeValue(node, @"subnodes")) {
        id found = AutoACFindExpandable(child, depth + 1);
        if (found) return found;
    }
    return nil;
}
static NSString *AutoACNodeText(id node, NSUInteger depth) {
    if (!node || depth > 4) return nil;
    NSString *text = [AutoACNodeValue(node, @"attributedText") string];
    if (text.length) return text;
    for (id child in AutoACNodeValue(node, @"subnodes")) {
        text = AutoACNodeText(child, depth + 1);
        if (text.length) return text;
    }
    return nil;
}
static UIView *AutoACCommentCellAt(UIView *window, CGPoint point) {
    UIView *cell = [window hitTest:point withEvent:nil];
    while (cell && ![NSStringFromClass(cell.class) isEqualToString:@"_ASCollectionViewCell"]) cell = cell.superview;
    return cell;
}

static id AutoACFindCommentNode(id node, NSUInteger depth) {
    if (!node || depth > 4) return nil;
    if ([NSStringFromClass([node class]) containsString:@"CommentNode"]) return node;
    for (id child in AutoACNodeValue(node, @"subnodes")) {
        id found = AutoACFindCommentNode(child, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void AutoACShowCommentSheet(NSString *text, id node);
@implementation AutoACCommentHandler
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (gSheetBackdrop.superview) return NO;   // đang có bảng chọn: không xử lý nhấn giữ phía sau
    if (![kPrefs boolForKey:kCommentToolsKey]) return NO;
    UIView *cell = AutoACCommentCellAt(g.view, [g locationInView:g.view]);
    return AutoACFindCommentNode(AutoACNodeValue(cell, @"node"), 0) != nil;
}
- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIView *window = g.view;
    CGPoint point = [g locationInView:window];
    UIView *cell = AutoACCommentCellAt(window, point);
    id cellNode = AutoACFindCommentNode(AutoACNodeValue(cell, @"node"), 0);
    if (!cellNode) return;
    id textNode = AutoACFindExpandable(cellNode, 0);   // nhấn giữ bất kỳ đâu trong bình luận (kể cả biểu tượng trả lời) đều dùng được
    NSString *text = AutoACNodeText(textNode, 0);
    if (text.length == 0) return;
    AutoACShowCommentSheet(text, cellNode);
}
@end

static NSString *AutoACCommentLabelText(id node, NSUInteger depth) {
    if (!node || depth > 12) return nil;
    id ident = AutoACNodeValue(node, @"accessibilityIdentifier");
    if ([ident isKindOfClass:NSString.class] && [ident isEqualToString:@"id.comment.content.label"]) {
        NSString *t = [AutoACNodeValue(node, @"attributedText") string];
        if (t.length) return t;
    }
    for (id child in AutoACNodeValue(node, @"subnodes")) {
        NSString *t = AutoACCommentLabelText(child, depth + 1);
        if (t.length) return t;
    }
    return nil;
}

static void AutoACShowCommentSheet(NSString *text, id node) {
    AutoACTrace("comment long-press");
    AutoACPresentTextTools(AutoACT(@"Bình luận"), text, AutoACT(@"Đã sao chép bình luận"), AutoACFindHandleIn(node, 0));
}
@implementation AutoACCellPress
+ (instancetype)shared { static AutoACCellPress *i; static dispatch_once_t o; dispatch_once(&o, ^{ i = [AutoACCellPress new]; }); return i; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || ![kPrefs boolForKey:kCommentToolsKey]) return;
    id node = AutoACNodeValue(g.view, @"keepalive_node");
    NSString *text = AutoACCommentLabelText(node, 0);
    if (text.length == 0) text = AutoACNodeText(AutoACFindExpandable(node, 0), 0);
    if (text.length == 0) { AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không đọc được bình luận"), @"", 2.0); return; }
    AutoACShowCommentSheet(text, node);
}
@end
void AutoACInstallCommentCellHook(void) {
    AutoACHook(@"_ASDisplayView", @"setKeepalive_node:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(UIView *self_, id node) {
            if (original) ((void (*)(id, SEL, id))original)(self_, selector, node);
            if (![kPrefs boolForKey:kCommentToolsKey] || objc_getAssociatedObject(self_, &kAutoACCellPressKey)) return;
            if (![NSStringFromClass([node class]) containsString:@"ELMContainerNode"]) return;   // lọc rẻ trước, vì hàm này chạy cho mọi view
            if (![[self_ description] containsString:@"id.ui.comment_cell"]) return;
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[AutoACCellPress shared]
                                                                                             action:@selector(pressed:)];
            lp.minimumPressDuration = 0.45;
            lp.delegate = [AutoACCellPress shared];
            [self_ addGestureRecognizer:lp];
            objc_setAssociatedObject(self_, &kAutoACCellPressKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        };
    });
}

// Nhấn giữ tiêu đề video (trang xem) → Sao chép / Dịch ngôn ngữ / Dịch và sao chép
static BOOL AutoACClassIsWatchOrPlayer(UIView *v) {
    NSString *c = NSStringFromClass(v.class);
    return [c containsString:@"Watch"] || [c containsString:@"Player"] || [c containsString:@"Fullscreen"];
}
// Điểm chạm có nằm trong trang xem / trình phát không (trả về view tại điểm chạm)
static UIView *AutoACTitleViewAt(UIView *window, CGPoint point) {
    UIView *hit = [window hitTest:point withEvent:nil];
    NSUInteger steps = 0;
    for (UIView *v = hit; v && steps < 20; v = v.superview, steps++) if (AutoACClassIsWatchOrPlayer(v)) return hit;
    // Shorts: chỉ nhận đúng dòng tiêu đề của lớp phủ Short (mã eml.shorts-video-title…)
    steps = 0;
    for (UIView *v = hit; v && steps < 8; v = v.superview, steps++) if ([v.accessibilityIdentifier containsString:@"shorts-video-title"]) return hit;
    return nil;
}
static BOOL AutoACIsShortsTitleHit(UIView *hit) {
    NSUInteger steps = 0;
    for (UIView *v = hit; v && steps < 8; v = v.superview, steps++) if ([v.accessibilityIdentifier containsString:@"shorts-video-title"]) return YES;
    return NO;
}
static NSString *AutoACNormTitle(NSString *t) {
    t = [t stringByReplacingOccurrencesOfString:@"…" withString:@""];
    return [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *gAutoACKnownTitle, *gAutoACKnownTitleVID;   // tiêu đề thật đã lấy được của video hiện tại: lần sau khỏi gọi mạng
// chữ của các view / node quanh điểm chạm (từ trong ra ngoài)
static void AutoACTitleCandidates(UIView *hit, NSMutableArray<NSString *> *cands, NSMutableArray<NSString *> *chain) {
    NSUInteger steps = 0;
    for (UIView *v = hit; v && steps < 14; v = v.superview, steps++) {
        id node = AutoACNodeValue(v, @"node");
        NSString *t = node ? AutoACNodeText(node, 0) : nil;
        if (t.length == 0 && [v isKindOfClass:UILabel.class]) t = ((UILabel *)v).text;
        if (t.length == 0 && v.accessibilityLabel.length) t = v.accessibilityLabel;
        if (t.length > 0 && t.length < 600) [cands addObject:t];
        [chain addObject:[NSString stringWithFormat:@"%@#%@", NSStringFromClass(v.class), v.accessibilityIdentifier ?: @""]];
    }
}
// nút, thanh tua, kính và các khung Overlay không phải tiêu đề: nhấn giữ ở đó bỏ qua (không hiện "Đang lấy thông tin")
static BOOL AutoACTitleHitRejected(UIView *hit) {
    NSUInteger steps = 0;
    for (UIView *v = hit; v && steps < 7; v = v.superview, steps++) {
        if ([v isKindOfClass:UIControl.class] || [v isKindOfClass:UIVisualEffectView.class]) return YES;
        if ([v.accessibilityIdentifier containsString:@"button"]) return YES;   // nút của YouTube (Đặt câu hỏi, Báo vi phạm, Lưu…): không phải tiêu đề
        NSString *c = NSStringFromClass(v.class);
        if ([c containsString:@"AutoAC"] || [c containsString:@"Glass"] || [c containsString:@"Scrub"] || [c containsString:@"PlayerBar"] || [c containsString:@"Slider"] || [c containsString:@"Pivot"] || [c containsString:@"Button"] || [c containsString:@"FullscreenActions"]) return YES;
    }
    return NO;
}
@implementation AutoACTitleHandler
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (gSheetBackdrop.superview) return NO;
    if (AutoACTitlePillTextAt(g.view, [g locationInView:g.view]).length) return [kPrefs boolForKey:kCommentToolsKey];
    if (![kPrefs boolForKey:kCommentToolsKey]) return NO;
    CGPoint pt = [g locationInView:g.view];
    if (AutoACIsShortsTitleHit([g.view hitTest:pt withEvent:nil])) return YES;   // dòng tiêu đề / chú thích của Short: luôn nhận, không qua các bộ lọc bên dưới
    UIView *cell = AutoACCommentCellAt(g.view, pt);
    if (cell && AutoACFindCommentNode(AutoACNodeValue(cell, @"node"), 0)) return NO;   // chỉ bỏ qua khi thật sự là ô bình luận (ô tiêu đề cũng là _ASCollectionViewCell)
    UIView *hit = AutoACTitleViewAt(g.view, pt);
    if (!hit || AutoACTitleHitRejected(hit)) return NO;
    NSMutableArray<NSString *> *c = [NSMutableArray array];
    AutoACTitleCandidates(hit, c, nil);
    for (NSString *t in c) if (AutoACNormTitle(t).length >= 8) return YES;   // không có chữ nào giống tiêu đề: không bắt đầu
    return NO;
}
- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *pillText = AutoACTitlePillTextAt(g.view, [g locationInView:g.view]);
    if (pillText.length) { AutoACPresentTextTools(AutoACT(@"Tiêu đề video"), pillText, AutoACT(@"Đã sao chép tiêu đề"), nil); return; }
    UIView *hit = AutoACTitleViewAt(g.view, [g locationInView:g.view]);
    AutoACEvent(@"title long-press: bắt đầu, view=%@", hit ? NSStringFromClass(hit.class) : @"-");
    if (!hit) return;
    // gom chữ của các view/node quanh điểm chạm, rồi đối chiếu với tiêu đề thật của video
    NSMutableArray<NSString *> *cands = [NSMutableArray array];
    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    AutoACTitleCandidates(hit, cands, chain);
    BOOL shortsTitle = AutoACIsShortsTitleHit(hit);
    if (shortsTitle && AutoACCurrentVideoID().length == 0) {   // không biết mã video của Short: dùng chữ đang hiện trên màn hình
        NSString *best = nil;
        for (NSString *c in cands) { NSString *n = AutoACNormTitle(c); if (n.length > best.length) best = n; }
        if (best.length) { AutoACPresentTextTools(AutoACT(@"Tiêu đề video"), best, AutoACT(@"Đã sao chép tiêu đề"), nil); return; }
    }
    if (gAutoACKnownTitle.length && !shortsTitle && [gAutoACKnownTitleVID isEqualToString:AutoACCurrentVideoID() ?: @""]) {   // đã biết tiêu đề: mở ngay, không gọi mạng
        for (NSString *c in cands) {
            NSString *n = AutoACNormTitle(c);
            if (n.length >= 4 && ([gAutoACKnownTitle hasPrefix:n] || [n hasPrefix:gAutoACKnownTitle] || [n containsString:gAutoACKnownTitle])) {
                AutoACPresentTextTools(AutoACT(@"Tiêu đề video"), gAutoACKnownTitle, AutoACT(@"Đã sao chép tiêu đề"), nil);
                return;
            }
        }
    }
    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
        id details = json[@"videoDetails"];
        NSString *title = [details isKindOfClass:NSDictionary.class] ? details[@"title"] : nil;
        if (![title isKindOfClass:NSString.class] || title.length == 0) return;
        gAutoACKnownTitle = title; gAutoACKnownTitleVID = vid ?: @"";
        if (shortsTitle) { AutoACPresentTextTools(AutoACT(@"Tiêu đề video"), title, AutoACT(@"Đã sao chép tiêu đề"), nil); return; }   // nhấn giữ đúng dòng tiêu đề Short
        for (NSString *c in cands) {
            NSString *n = AutoACNormTitle(c);
            if (n.length >= 4 && ([title hasPrefix:n] || [n hasPrefix:title] || [n containsString:title])) {
                AutoACPresentTextTools(AutoACT(@"Tiêu đề video"), title, AutoACT(@"Đã sao chép tiêu đề"), nil);
                return;
            }
        }
        // không phải tiêu đề: thử mô tả (chữ quanh điểm chạm là một đoạn của mô tả video)
        NSString *desc = [details isKindOfClass:NSDictionary.class] ? details[@"shortDescription"] : nil;
        if ([desc isKindOfClass:NSString.class] && desc.length > 0) {
            NSString *flat = [[desc componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsJoinedByString:@" "];
            for (NSString *c in cands) {
                NSString *n = [[[AutoACNormTitle(c) componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsJoinedByString:@" "] copy];
                if (n.length < 12) continue;
                NSString *probe = n.length > 40 ? [n substringToIndex:40] : n;
                if ([flat containsString:probe] || [flat hasPrefix:n]) {
                    AutoACPresentTextToolsEx(AutoACT(@"Mô tả video"), desc, AutoACT(@"Đã sao chép mô tả"), nil, NO);
                    return;
                }
            }
        }
        AutoACEvent(@"title long-press: không khớp tiêu đề/mô tả. chữ=%@ chuỗi=%@", [cands componentsJoinedByString:@" | "], [chain componentsJoinedByString:@" > "]);
    });
}
@end

static NSURL *AutoACOriginalImageURL(NSURL *url);

// ── Ảnh bìa kênh: nhấn giữ vào ảnh bìa → xem / phóng to / lưu / chia sẻ ──
@interface AutoACImageViewer : NSObject <UIScrollViewDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *root;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) UIScrollView *scroll;
+ (instancetype)shared;
@end
static NSString *const kAutoACBannerSeen = @"banner";
@implementation AutoACImageViewer
+ (instancetype)shared { static AutoACImageViewer *v; static dispatch_once_t o; dispatch_once(&o, ^{ v = [AutoACImageViewer new]; }); return v; }
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)s { return self.imageView; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    if (self.scroll.zoomScale > 1.01) return NO;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:g.view];
    return v.y > 0 && fabs(v.y) > fabs(v.x);   // chỉ vuốt xuống
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return NO; }
- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *root = self.root;
    if (!root) return;
    CGFloat dy = MAX(0, [g translationInView:root].y);
    UIView *content = self.scroll;
    if (g.state == UIGestureRecognizerStateChanged) {
        content.transform = CGAffineTransformMakeTranslation(0, dy);
        root.backgroundColor = [UIColor colorWithWhite:0 alpha:MAX(0.2, 1 - dy / 400.0)];
        for (UIView *b in root.subviews) if (b != self.scroll) b.alpha = MAX(0, 1 - dy / 150.0);
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGFloat vy = [g velocityInView:root].y;
        if (g.state == UIGestureRecognizerStateEnded && (dy > 120 || vy > 900)) {
            [UIView animateWithDuration:0.2 animations:^{
                content.transform = CGAffineTransformMakeTranslation(0, root.bounds.size.height);
                root.backgroundColor = UIColor.clearColor; root.alpha = 0;
            } completion:^(BOOL f) { [self close]; }];
        } else {
            [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{
                content.transform = CGAffineTransformIdentity;
                root.backgroundColor = UIColor.blackColor;
                for (UIView *b in root.subviews) b.alpha = 1;
            } completion:nil];
        }
    }
}
- (void)close { self.scroll.transform = CGAffineTransformIdentity; [self.root removeFromSuperview]; self.root = nil; self.imageView = nil; self.scroll = nil; }
- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (self.scroll.zoomScale > 1.01) [self.scroll setZoomScale:1 animated:YES];
    else {
        CGPoint p = [g locationInView:self.imageView];
        CGFloat z = 3; CGSize sz = self.scroll.bounds.size;
        [self.scroll zoomToRect:CGRectMake(p.x - sz.width / (2 * z), p.y - sz.height / (2 * z), sz.width / z, sz.height / z) animated:YES];
    }
}
- (void)save {
    UIImage *img = self.imageView.image;
    if (!img) return;
    NSURL *url = self.url;
    AutoACShowHub(@"photo", UIColor.systemBlueColor, AutoACT(@"Đang lưu ảnh"), @"", 60);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *data = nil;
        if (url) { NSInteger st = 0; data = AutoACHTTP([NSURLRequest requestWithURL:AutoACOriginalImageURL(url)], &st); if (st != 200 || data.length < 500) data = nil; }
        if (!data) data = UIImageJPEGRepresentation(img, 0.95);
        dispatch_async(dispatch_get_main_queue(), ^{
            [gHub removeFromSuperview];
            AutoACPhotosAdd(^{ PHAssetCreationRequest *r = [PHAssetCreationRequest creationRequestForAsset]; [r addResourceWithType:PHAssetResourceTypePhoto data:data options:nil]; }, ^(BOOL ok) {
                if (ok) AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã lưu ảnh vào Ảnh"), @"", 2.0);
                else AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không lưu được, hãy cấp quyền Ảnh"), @"", 2.8);
            });
        });
    });
}
- (void)share:(UIButton *)b {
    if (!self.imageView.image) return;
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[self.imageView.image] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = b;
    UIViewController *top = AutoACKeyWindow().rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:vc animated:YES completion:nil];
}
@end

void AutoACShowImageViewer(UIImage *image, NSURL *url) {
    if (!image) return;
    UIWindow *window = AutoACKeyWindow();
    if (!window) return;
    AutoACImageViewer *v = AutoACImageViewer.shared;
    [v close];
    UIView *root = [[UIView alloc] initWithFrame:window.bounds];
    root.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    root.backgroundColor = UIColor.blackColor;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:root.bounds];
    scroll.autoresizingMask = root.autoresizingMask;
    scroll.delegate = v; scroll.minimumZoomScale = 1; scroll.maximumZoomScale = 6;
    scroll.showsHorizontalScrollIndicator = scroll.showsVerticalScrollIndicator = NO;
    UIImageView *iv = [[UIImageView alloc] initWithImage:image];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.frame = scroll.bounds;
    iv.userInteractionEnabled = YES;
    [scroll addSubview:iv];
    [root addSubview:scroll];
    UITapGestureRecognizer *dt = [[UITapGestureRecognizer alloc] initWithTarget:v action:@selector(doubleTap:)];
    dt.numberOfTapsRequired = 2;
    [iv addGestureRecognizer:dt];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:v action:@selector(pan:)];
    pan.delegate = v;
    [root addGestureRecognizer:pan];
    UIEdgeInsets safe = window.safeAreaInsets;
    UIButton *(^pill)(NSString *, SEL, CGFloat, CGFloat) = ^UIButton *(NSString *sym, SEL sel, CGFloat x, CGFloat y) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
        [b setImage:[UIImage systemImageNamed:sym withConfiguration:cfg] forState:UIControlStateNormal];
        b.tintColor = UIColor.whiteColor;
        b.frame = CGRectMake(x, y, 44, 44);
        b.layer.cornerRadius = 22; b.clipsToBounds = YES;
        b.backgroundColor = [UIColor colorWithWhite:0.16 alpha:0.92];   // nền đặc, không nhoè
        b.layer.borderWidth = 0.5; b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
        [b addTarget:v action:sel forControlEvents:UIControlEventTouchUpInside];
        [root addSubview:b];
        return b;
    };
    CGFloat w = window.bounds.size.width;
    CGFloat h = window.bounds.size.height, by = h - safe.bottom - 14 - 44;
    UIButton *close = pill(@"xmark", @selector(close), 14, safe.top + 10);
    close.accessibilityLabel = AutoACT(@"Đóng");
    UIButton *save = pill(@"square.and.arrow.down", @selector(save), 20, by);   // góc dưới trái
    save.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleRightMargin;
    UIButton *share = pill(@"square.and.arrow.up", @selector(share:), w - 20 - 44, by);   // góc dưới phải
    share.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin;
    save.accessibilityLabel = AutoACT(@"Lưu vào Ảnh");
    v.root = root; v.imageView = iv; v.scroll = scroll; v.url = url;
    root.alpha = 0;
    [window addSubview:root];
    [UIView animateWithDuration:0.2 animations:^{ root.alpha = 1; }];
}

// tìm khung ảnh rộng (ảnh bìa) quanh điểm chạm
static UIView *AutoACFindBannerIn(UIView *v, CGPoint ptInWindow, UIWindow *window, NSUInteger depth) {
    if (depth > 6 || v.hidden || v.alpha < 0.05) return nil;
    CGRect r = [v convertRect:v.bounds toView:window];
    if (!CGRectContainsPoint(r, ptInWindow)) return nil;
    if (r.size.width >= 280 && r.size.height >= 50 && r.size.width / MAX(r.size.height, 1) >= 2.2 && r.size.width / MAX(r.size.height, 1) <= 9) {
        BOOL img = ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) || v.layer.contents != nil;
        if (img) return v;
    }
    // ảnh đại diện kênh: khung vuông bo tròn, đủ lớn để không bắt nhầm ảnh nhỏ trong danh sách
    if (r.size.width >= 56 && r.size.width <= 260 && fabs(r.size.width - r.size.height) < 2 && v.layer.cornerRadius >= r.size.width / 2 - 1.5) {
        BOOL img = ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) || v.layer.contents != nil;
        if (img) return v;
    }
    for (UIView *sub in v.subviews.reverseObjectEnumerator) {
        UIView *hit = AutoACFindBannerIn(sub, ptInWindow, window, depth + 1);
        if (hit) return hit;
    }
    return nil;
}
static UIView *AutoACBannerAt(UIView *window, CGPoint pt) {
    UIView *hit = [window hitTest:pt withEvent:nil];
    if (!hit) return nil;
    NSUInteger steps = 0;
    for (UIView *v = hit; v && steps < 14; v = v.superview, steps++) if (AutoACClassIsWatchOrPlayer(v)) return nil;
    steps = 0;
    for (UIView *v = hit; v && steps < 10; v = v.superview, steps++) {
        UIView *b = AutoACFindBannerIn(v, pt, (UIWindow *)window, 0);
        if (b) return b;
    }
    return nil;
}
// Ảnh bìa / đại diện vẽ bằng CALayer.contents (khung ELM không có view con riêng): duyệt cây layer từ các view cha của điểm chạm
static BOOL AutoACLayerLooksLikeChannelImage(CGRect r) {
    CGFloat w = r.size.width, h = MAX(r.size.height, 1);
    if (w >= 280 && h >= 50 && w / h >= 2.2 && w / h <= 9) return YES;
    return w >= 56 && w <= 260 && fabs(w - h) < 2;
}
static void AutoACFindLayerImage(CALayer *l, CGPoint pt, CALayer *windowLayer, int depth, UIImage **out, NSMutableArray<NSString *> *cands) {
    if (*out || depth > 8 || l.hidden || l.opacity < 0.05f) return;
    CGRect r = [l convertRect:l.bounds toLayer:windowLayer];
    if (!CGRectContainsPoint(r, pt)) return;
    id c = l.contents;
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
        BOOL round = l.cornerRadius >= MIN(r.size.width, r.size.height) / 2 - 1.5;
        BOOL wide = r.size.width / MAX(r.size.height, 1) >= 2.2;
        if (cands.count < 8) [cands addObject:[NSString stringWithFormat:@"%@ {%.0fx%.0f} r=%.0f", NSStringFromClass(l.class), r.size.width, r.size.height, l.cornerRadius]];
        if (AutoACLayerLooksLikeChannelImage(r) && (wide || round || r.size.width >= 56)) {
            *out = [UIImage imageWithCGImage:(__bridge CGImageRef)c];
            return;
        }
    }
    for (CALayer *s in l.sublayers.reverseObjectEnumerator) { AutoACFindLayerImage(s, pt, windowLayer, depth + 1, out, cands); if (*out) return; }
}
static UIImage *AutoACLayerImageAt(UIView *window, CGPoint pt, NSMutableArray<NSString *> *cands) {
    UIView *hit = [window hitTest:pt withEvent:nil];
    if (!hit) return nil;
    NSUInteger steps = 0;
    for (UIView *v = hit; v && steps < 14; v = v.superview, steps++) if (AutoACClassIsWatchOrPlayer(v)) return nil;
    UIImage *out = nil;
    steps = 0;
    for (UIView *v = hit; v && steps < 10 && !out; v = v.superview, steps++) AutoACFindLayerImage(v.layer, pt, window.layer, 0, &out, cands);
    return out;
}
static UIImage *AutoACImageOfView(UIView *v, NSURL **urlOut) {
    if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) {
        UIImage *im = ((UIImageView *)v).image;
        (void)urlOut; return im;
    }
    id c = v.layer.contents;
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) return [UIImage imageWithCGImage:(__bridge CGImageRef)c];
    return nil;
}
@interface AutoACBannerHandler : NSObject <UIGestureRecognizerDelegate>
@end
@implementation AutoACBannerHandler
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (gSheetBackdrop.superview) return NO;   // đang có bảng chọn: không xử lý nhấn giữ phía sau
    if (![kPrefs boolForKey:kPostImageKey]) return NO;
    CGPoint pt = [g locationInView:g.view];
    if (AutoACBannerAt(g.view, pt)) return YES;
    return AutoACLayerImageAt(g.view, pt, nil) != nil;
}
- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIView *b = AutoACBannerAt(g.view, [g locationInView:g.view]);
    UIImage *img = b ? AutoACImageOfView(b, NULL) : nil;
    id node = b ? AutoACNodeValue(b, @"node") : nil;
    NSURL *url = node ? AutoACNodeValue(node, @"URL") : nil;
    if (![url isKindOfClass:NSURL.class]) url = nil;
    NSMutableArray<NSString *> *cands = [NSMutableArray array];
    if (!img) img = AutoACLayerImageAt(g.view, [g locationInView:g.view], cands);
    AutoACEvent(@"ảnh bìa/đại diện: view=%@ ảnh=%@ url=%@ layer=%@", b ? NSStringFromClass(b.class) : @"-", img ? @"có" : @"không", url.absoluteString ?: @"-", cands.count ? [cands componentsJoinedByString:@" | "] : @"-");
    if (!img) return;
    [UIImpactFeedbackGenerator.new impactOccurred];
    NSURL *keepURL = url;
    AutoACPresentSheet(AutoACT(@"Ảnh kênh"), @"", @[AutoACT(@"Lưu vào thư viện Ảnh"), AutoACT(@"Bảng chia sẻ / Tệp"), AutoACT(@"Xem và phóng to")], ^(NSInteger i) {
        AutoACImageViewer *v = AutoACImageViewer.shared;
        if (i == 2) { AutoACShowImageViewer(img, keepURL); return; }
        if (i != 0 && i != 1) return;
        v.imageView = [[UIImageView alloc] initWithImage:img];
        v.url = keepURL;
        if (i == 0) [v save]; else [v share:nil];
    });
}
@end
static AutoACBannerHandler *gBannerHandler;
static char kAutoACBannerGestureKey;


static AutoACTitleHandler *gTitleHandler;
static AutoACCommentHandler *gCommentHandler;

void AutoACAttachCommentGestures(void) {
    if (![kPrefs boolForKey:kCommentToolsKey]) return;
    if (!gCommentHandler) gCommentHandler = [AutoACCommentHandler new];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (objc_getAssociatedObject(window, &kAutoACCommentGestureKey)) continue;
            UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
                initWithTarget:gCommentHandler action:@selector(pressed:)];
            press.minimumPressDuration = 0.5;
            press.delegate = gCommentHandler;
            [window addGestureRecognizer:press];
            objc_setAssociatedObject(window, &kAutoACCommentGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!gTitleHandler) gTitleHandler = [AutoACTitleHandler new];
            UILongPressGestureRecognizer *titlePress = [[UILongPressGestureRecognizer alloc] initWithTarget:gTitleHandler action:@selector(pressed:)];
            titlePress.minimumPressDuration = 0.5;
            titlePress.delegate = gTitleHandler;
            [window addGestureRecognizer:titlePress];
            objc_setAssociatedObject(window, &kAutoACTitleGestureKey, titlePress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!gBannerHandler) gBannerHandler = [AutoACBannerHandler new];
            UILongPressGestureRecognizer *bannerPress = [[UILongPressGestureRecognizer alloc] initWithTarget:gBannerHandler action:@selector(pressed:)];
            bannerPress.minimumPressDuration = 0.5;   // chạm thường giữ nguyên hành vi YouTube; nhấn giữ mở menu ảnh
            bannerPress.delegate = gBannerHandler;
            [window addGestureRecognizer:bannerPress];
            objc_setAssociatedObject(window, &kAutoACBannerGestureKey, bannerPress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}


// ── Ảnh bài đăng: nút lưu ở màn xem ảnh ──
static NSURL *AutoACOriginalImageURL(NSURL *url) {
    NSString *text = url.absoluteString;
    NSRange crop = [text rangeOfString:@"c-fcrop"];
    if (crop.location != NSNotFound)
        return [NSURL URLWithString:[[text substringToIndex:crop.location] stringByAppendingString:@"nd-v1"]] ?: url;
    NSRange slash = [text rangeOfString:@"/" options:NSBackwardsSearch];
    if (slash.location == NSNotFound) return url;
    NSRange eq = [text rangeOfString:@"=" options:NSBackwardsSearch range:NSMakeRange(slash.location, text.length - slash.location)];
    if (eq.location == NSNotFound) return url;
    return [NSURL URLWithString:[[text substringToIndex:eq.location] stringByAppendingString:@"=s0"]] ?: url;
}

__weak id gZoomNode;
@implementation AutoACPostSaveTarget
+ (instancetype)shared { static AutoACPostSaveTarget *t; static dispatch_once_t o; dispatch_once(&o, ^{ t = [AutoACPostSaveTarget new]; }); return t; }
- (void)saveTapped:(UIButton *)sender {
    NSURL *url = AutoACNodeValue(gZoomNode, @"URL");
    if (![url isKindOfClass:NSURL.class]) {
        AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Ảnh chưa tải xong"), @"", 2.2);
        return;
    }
    sender.enabled = NO;
    AutoACShowHub(@"photo", UIColor.systemBlueColor, AutoACT(@"Đang lưu ảnh"), @"", 60);
    NSURL *original = AutoACOriginalImageURL(url);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSInteger status = 0;
        NSData *data = AutoACHTTP([NSURLRequest requestWithURL:original], &status);
        if (status != 200 || data.length < 500) data = AutoACHTTP([NSURLRequest requestWithURL:url], &status);
        dispatch_async(dispatch_get_main_queue(), ^{
            [gHub removeFromSuperview];
            sender.enabled = YES;
            if (data.length < 500) {
                AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor, AutoACT(@"Không tải được ảnh"), @"", 2.6);
                return;
            }
            AutoACPhotosAdd(^{
                PHAssetCreationRequest *r = [PHAssetCreationRequest creationRequestForAsset];
                [r addResourceWithType:PHAssetResourceTypePhoto data:data options:nil];
            }, ^(BOOL ok) {
                if (ok) AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã lưu ảnh vào Ảnh"), @"", 2.0);
                else AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không lưu được, hãy cấp quyền Ảnh"), @"", 2.8);
            });
        });
    });
}
@end

void AutoACAttachPostSaveButton(UIView *container) {
    UIButton *existing = objc_getAssociatedObject(container, &kAutoACPostSaveKey);
    if (existing && existing.superview == container) { [container bringSubviewToFront:existing]; return; }
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
    [button setImage:[UIImage systemImageNamed:@"square.and.arrow.down" withConfiguration:cfg] forState:UIControlStateNormal];
    button.tintColor = UIColor.whiteColor;
    button.accessibilityLabel = AutoACT(@"Lưu vào Ảnh");
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.5f;
    button.layer.shadowRadius = 3;
    button.layer.shadowOffset = CGSizeZero;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button addTarget:AutoACPostSaveTarget.shared action:@selector(saveTapped:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(container, &kAutoACPostSaveKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [container addSubview:button];
    [NSLayoutConstraint activateConstraints:@[
        [button.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:12],
        [button.topAnchor constraintEqualToAnchor:container.safeAreaLayoutGuide.topAnchor constant:8],
        [button.widthAnchor constraintEqualToConstant:44],
        [button.heightAnchor constraintEqualToConstant:44]]];
}

void AutoACCopySubtitlesDirect(void) { gSubDirect = YES; gSubSaveFile = NO; AutoACCopySubtitles(NO, nil); }
void AutoACDownloadSubtitles(void) { gSubSaveFile = YES; gSubDirect = NO; AutoACCopySubtitles(NO, nil); }
void AutoACCopyLinkDirect(void) {
    NSString *videoID = AutoACCurrentVideoID();
    if (videoID.length == 0) { AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2); return; }
    AutoACCopyText([@"https://youtu.be/" stringByAppendingString:videoID], AutoACT(@"Đã sao chép liên kết"));
}

static NSString *AutoACTransCode(void) {
    NSString *code = AutoACDeviceLangCode();
    if ([code isEqualToString:@"zh-CN"]) code = @"zh-Hans"; else if ([code isEqualToString:@"zh-TW"]) code = @"zh-Hant";
    return code;
}
static NSString *AutoACSubTransCode(NSString *code) {
    if ([code isEqualToString:@"zh-CN"]) return @"zh-Hans";
    if ([code isEqualToString:@"zh-TW"]) return @"zh-Hant";
    return code;
}
void AutoACShowCopyMenu(void) {
    NSString *videoID = AutoACCurrentVideoID();
    if (videoID.length == 0) {
        AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.2);
        return;
    }
    double seconds = AutoACCurrentTime();
    NSString *link = [@"https://youtu.be/" stringByAppendingString:videoID];
    // Gọn, theo thứ tự a-z: Liên kết, Mô tả, Phụ đề, Tiêu đề
    NSArray<NSString *> *top = @[AutoACT(@"Liên kết"), AutoACT(@"Mô tả"), AutoACT(@"Phụ đề"), AutoACT(@"Tiêu đề")];
    gSheetBackHandler = ^{ AutoACReopenDownloadMenu(); };
    AutoACPresentSheet(AutoACT(@"Sao chép"), nil, top, ^(NSInteger t) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (t == 0) {          // Liên kết
                BOOL hasTime = seconds >= 1;
                NSMutableArray *names = [NSMutableArray arrayWithObject:AutoACT(@"Liên kết")];
                if (hasTime) [names addObject:AutoACT(@"Liên kết tại thời điểm này")];
                if (!hasTime) { AutoACCopyText(link, AutoACT(@"Đã sao chép liên kết")); return; }
                gSheetBackHandler = ^{ AutoACShowCopyMenu(); };
                AutoACPresentSheet(AutoACT(@"Liên kết"), nil, names, ^(NSInteger i) {
                    if (i == 0) AutoACCopyText(link, AutoACT(@"Đã sao chép liên kết"));
                    else AutoACCopyText([link stringByAppendingFormat:@"?t=%ld", (long)seconds], AutoACT(@"Đã sao chép liên kết"));
                });
            } else if (t == 1) {   // Mô tả
                gSheetHoldRows = [NSIndexSet indexSetWithIndex:0];
                gSheetHoldHandler = ^(NSInteger i) {
                    AutoACPickLanguage(^(NSString *code) {
                        AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
                            NSString *d = json[@"videoDetails"][@"shortDescription"];
                            if ([d isKindOfClass:NSString.class] && d.length) AutoACTranslateAndShowTo(d, NO, code);
                            else AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không đọc được mô tả"), @"", 2.2);
                        });
                    });
                };
                gSheetBackHandler = ^{ AutoACShowCopyMenu(); };
                AutoACPresentSheet(AutoACT(@"Mô tả"), AutoACT(@"Chạm Dịch mô tả: dịch sang ngôn ngữ thiết bị · Nhấn giữ: chọn ngôn ngữ khác"),
                                   @[AutoACT(@"Dịch mô tả"), AutoACT(@"Sao chép mô tả")], ^(NSInteger i) {
                    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
                        NSString *d = json[@"videoDetails"][@"shortDescription"];
                        if (![d isKindOfClass:NSString.class] || d.length == 0) { AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không đọc được mô tả"), @"", 2.2); return; }
                        if (i == 1) AutoACCopyText(d, AutoACT(@"Đã sao chép mô tả"));
                        else AutoACTranslateAndShowTo(d, NO, nil);
                    });
                });
            } else if (t == 2) {   // Phụ đề
                gSheetHoldRows = [NSIndexSet indexSetWithIndex:1];
                gSheetHoldHandler = ^(NSInteger i) {
                    AutoACPickLanguage(^(NSString *code) { AutoACCopySubtitles(NO, AutoACSubTransCode(code)); });
                };
                gSheetBackHandler = ^{ AutoACShowCopyMenu(); };
                AutoACPresentSheet(AutoACT(@"Phụ đề"), AutoACT(@"Dòng dịch: nhấn giữ để chọn ngôn ngữ dịch"),
                                   @[AutoACT(@"Phụ đề"), AutoACT(@"Phụ đề dịch theo ngôn ngữ thiết bị"), AutoACT(@"Phụ đề kèm thời gian")], ^(NSInteger i) {
                    if (i == 0) AutoACCopySubtitles(NO, nil);
                    else if (i == 2) AutoACCopySubtitles(YES, nil);
                    else AutoACCopySubtitles(NO, AutoACTransCode());
                });
            } else {               // Tiêu đề
                AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
                    NSString *text = json[@"videoDetails"][@"title"];
                    AutoACCopyText([text isKindOfClass:NSString.class] ? text : nil, AutoACT(@"Đã sao chép tiêu đề"));
                });
            }
        });
    });
}

// Luồng có sẵn âm thanh + hình để mở bằng trình phát ngoài: muxed tốt nhất, không có thì HLS
static NSString *AutoACPlayableURL(NSDictionary *json) {
    NSDictionary *streaming = json[@"streamingData"];
    if (![streaming isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *best = nil;
    for (NSDictionary *f in streaming[@"formats"]) {
        if (![f[@"url"] isKindOfClass:NSString.class]) continue;
        if (!best || [f[@"height"] integerValue] > [best[@"height"] integerValue]) best = f;
    }
    if (best) return best[@"url"];
    NSString *hls = streaming[@"hlsManifestUrl"];
    return [hls isKindOfClass:NSString.class] && hls.length > 0 ? hls : nil;
}

NSString *AutoACEscapeForQuery(NSString *value) {
    NSMutableCharacterSet *allowed = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
    [allowed removeCharactersInString:@"&=+?:/#%"];
    return [value stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

void AutoACShowWheel(UIView *button, NSArray<NSString *> *texts, NSIndexSet *accentRows, NSInteger startRow,
                            void (^onChange)(NSInteger), void (^onSettle)(NSInteger));

// Mở luồng của video đang xem bằng trình phát đã chọn: 0 = system (AVPlayer), 1 = Infuse, 2 = VLC
static void AutoACOpenExternal(NSInteger i) {
    double seconds = AutoACCurrentTime();
    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *videoID) {
        NSString *url = AutoACPlayableURL(json);
        if (url.length == 0) {
            AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor,
                          AutoACT(@"Video này không có luồng để phát ngoài"), @"", 3.0);
            return;
        }
        {
            if (i == 0) {
                AutoACPausePlayer();
                AVPlayer *player = [AVPlayer playerWithURL:[NSURL URLWithString:url]];
                AVPlayerViewController *controller = [AVPlayerViewController new];
                controller.player = player;
                controller.allowsPictureInPicturePlayback = YES;
                if (seconds > 1) {
                    [player seekToTime:CMTimeMakeWithSeconds(seconds, NSEC_PER_SEC)
                       toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
                }
                [AutoACTopViewController() presentViewController:controller animated:YES completion:^{ [player play]; }];
                // Luồng bị từ chối hoặc hỏng thì trình phát chỉ đen màn hình: báo lỗi và đóng lại
                __weak AVPlayerViewController *weakController = controller;
                for (NSNumber *delay in @[@2.5, @7.0]) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        AVPlayerViewController *c = weakController;
                        if (c && c.presentingViewController && player.currentItem.status == AVPlayerItemStatusFailed) {
                            AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor, AutoACT(@"Không phát được luồng này"), @"", 3.0);
                            [c dismissViewControllerAnimated:YES completion:nil];
                        }
                    });
                }
                return;
            }
            NSString *scheme = (i == 1) ? @"infuse://x-callback-url/play?url=" : @"vlc-x-callback://x-callback-url/stream?url=";
            NSString *link = [scheme stringByAppendingString:AutoACEscapeForQuery(url)];
            if (i == 1 && seconds >= 1) link = [link stringByAppendingFormat:@"&position=%ld", (long)seconds];   // Infuse có tham số position (giây); VLC không có
            NSURL *open = [NSURL URLWithString:link];
            AutoACPausePlayer();
            [UIApplication.sharedApplication openURL:open options:@{} completionHandler:^(BOOL ok) {
                if (!ok) {
                    AutoACResumePlayer();   // không mở được app: trả lại trạng thái đang phát
                    AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor,
                                  i == 1 ? AutoACT(@"Chưa cài Infuse") : AutoACT(@"Chưa cài VLC"), @"", 2.6);
                }
            }];
        }
    });
}
// Chọn trình phát ngoài bằng bánh xe, cùng kiểu với tốc độ và hẹn giờ: cuộn hoặc chạm một hàng, dừng lại là mở
 void AutoACShowExternalMenu(UIView *button) {
    // Thứ tự System, Tắt, Infuse, VLC; mỗi lần mở bánh xe đứng ở Tắt (thả ở đó thì không làm gì), cuộn hoặc chạm hàng khác để mở
    NSArray<NSString *> *names = @[@"System", AutoACT(@"Tắt"), @"Infuse", @"VLC"];
    AutoACShowWheel(button, names, [NSIndexSet indexSetWithIndex:1], 1, nil, ^(NSInteger r) {
        if (r < 0 || r >= (NSInteger)names.count || r == 1) return;
        AutoACOpenExternal(r == 0 ? 0 : r - 1);   // hàng 0 = System (0), hàng 2 = Infuse (1), hàng 3 = VLC (2)
    });
}

void AutoACSaveThumbnail(void) {
    NSString *videoID = AutoACCurrentVideoID();
    if (videoID.length == 0) {
        AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.4);
        return;
    }
    AutoACShowHub(@"photo", UIColor.systemBlueColor, AutoACT(@"Đang tải ảnh bìa"), @"", 60);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *image = nil;
        for (NSString *name in @[@"maxresdefault", @"sddefault", @"hqdefault"]) {
            NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/%@.jpg", videoID, name]];
            NSInteger status = 0;
            NSData *data = AutoACHTTP([NSURLRequest requestWithURL:url], &status);
            if (status == 200 && data.length > 2000) image = [UIImage imageWithData:data];
            if (image) break;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!image) {
                AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor, AutoACT(@"Không tải được ảnh bìa"), @"", 2.8);
                return;
            }
            AutoACPhotosAdd(^{ [PHAssetChangeRequest creationRequestForAssetFromImage:image]; }, ^(BOOL ok) {
                if (ok) AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã lưu ảnh bìa vào Ảnh"), @"", 2.0);
                else AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor,
                                   AutoACT(@"Không lưu được, hãy cấp quyền Ảnh"), @"", 2.8);
            });
        });
    });
}


#pragma mark - Tốc độ mở video, tua chạm đúp, mở ở trạng thái tạm dừng

// Gửi tốc độ cho đối tượng có setPlaybackRate: / setRate:, đi dần qua eventsDelegate, playbackController...
static BOOL AutoACDeliverRate(id target, NSString *name, double rate) {
    SEL selector = NSSelectorFromString(name);
    if (![target respondsToSelector:selector]) return NO;
    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 3) return NO;
    switch ([signature getArgumentTypeAtIndex:2][0]) {
        case 'd': ((void (*)(id, SEL, double))objc_msgSend)(target, selector, rate); return YES;
        case 'f': ((void (*)(id, SEL, float))objc_msgSend)(target, selector, (float)rate); return YES;
        default: return NO;
    }
}

BOOL AutoACApplyRate(id object, double rate, NSInteger depth) {
    if (!object || depth > 2) return NO;
    if (AutoACDeliverRate(object, @"setPlaybackRate:", rate)) return YES;
    if (depth == 0 && AutoACDeliverRate(object, @"setRate:", rate)) return YES;
    for (NSString *name in @[@"eventsDelegate", @"playbackController", @"playerController"]) {
        SEL selector = NSSelectorFromString(name);
        if (![object respondsToSelector:selector]) continue;
        id child = ((id (*)(id, SEL))objc_msgSend)(object, selector);
        if (child != object && AutoACApplyRate(child, rate, depth + 1)) return YES;
    }
    return NO;
}


static NSString *AutoACRateName(double rate) {
    return rate <= 0 ? AutoACT(@"Theo YouTube") : [NSString stringWithFormat:@"%gx", rate];
}

// Một tuỳ chọn số: hiện bảng chọn, lưu vào `key`
static void AutoACPickNumber(NSString *title, NSString *key, NSArray<NSNumber *> *values,
                             NSString *(^nameFor)(double)) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSNumber *v in values) [names addObject:nameFor(v.doubleValue)];
    double current = [kPrefs doubleForKey:key];
    AutoACPresentSheet(title, [AutoACT(@"Hiện tại: ") stringByAppendingString:nameFor(current)], names, ^(NSInteger i) {
        [kPrefs setDouble:values[i].doubleValue forKey:key];
        AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, names[i], @"", 1.6);
    });
}

void AutoACShowPlaybackSettings(void) {
    NSString *rateLine = [AutoACT(@"Tốc độ khi mở video: ") stringByAppendingString:AutoACRateName([kPrefs doubleForKey:kStartRateKey])];
    double tap = [kPrefs doubleForKey:kDoubleTapKey];
    NSString *tapLine = [AutoACT(@"Tua chạm đúp: ") stringByAppendingString:tap > 0 ? [NSString stringWithFormat:AutoACT(@"%g giây"), tap] : AutoACT(@"Theo YouTube")];
    AutoACPresentSheet(AutoACT(@"Tốc độ và tua"), nil, @[rateLine, tapLine], ^(NSInteger i) {
        if (i == 0) {
            AutoACPickNumber(AutoACT(@"Tốc độ khi mở video"), kStartRateKey, @[@0, @0.5, @0.75, @1, @1.25, @1.5, @1.75, @2, @2.5, @3],
                             ^NSString *(double v) { return AutoACRateName(v); });
        } else {
            AutoACPickNumber(AutoACT(@"Tua khi chạm đúp"), kDoubleTapKey, @[@0, @5, @10, @15, @20, @30, @45, @60],
                             ^NSString *(double v) { return v > 0 ? [NSString stringWithFormat:AutoACT(@"%g giây"), v] : AutoACT(@"Theo YouTube"); });
        }
    });
}


#pragma mark - Tự cuộn Shorts

static id AutoACParentVC(id receiver) {
    SEL selector = NSSelectorFromString(@"parentViewController");
    return [receiver respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(receiver, selector) : nil;
}

static id AutoACFindShortsController(id receiver) {
    id current = receiver;
    for (NSInteger i = 0; current && i < 10; i++) {
        NSString *name = NSStringFromClass([current class]).lowercaseString;
        if ([name containsString:@"shorts"] || [name containsString:@"reel"]) return current;
        id parent = AutoACParentVC(current);
        if (parent && parent != current) current = parent;
        else if ([current isKindOfClass:UIResponder.class]) current = ((UIResponder *)current).nextResponder;
        else break;
    }
    return nil;
}

static BOOL AutoACAdvanceShort(id controller, id sender) {
    for (NSString *name in @[@"reelContentViewRequestsAdvanceToNextVideo:", @"advanceToNextVideo:",
                             @"advanceToNextVideo", @"scrollToNextVideo"]) {
        SEL selector = NSSelectorFromString(name);
        Method method = class_getInstanceMethod([controller class], selector);
        if (!method) continue;
        if (method_getNumberOfArguments(method) == 3) ((void (*)(id, SEL, id))objc_msgSend)(controller, selector, sender);
        else ((void (*)(id, SEL))objc_msgSend)(controller, selector);
        return YES;
    }
    SEL reelAdvance = NSSelectorFromString(@"advanceToNextReelWithTransitionType:");
    id current = controller;
    for (NSInteger depth = 0; current && depth < 8; depth++) {
        Method method = class_getInstanceMethod([current class], reelAdvance);
        if (method) {
            char type[8] = {0};
            method_getArgumentType(method, 2, type, sizeof(type));
            if (strchr("qQiIlL", type[0]) && type[1] == 0) {
                ((void (*)(id, SEL, long long))objc_msgSend)(current, reelAdvance, 0);
                return YES;
            }
        }
        id parent = AutoACParentVC(current);
        current = parent && parent != current ? parent
            : ([current isKindOfClass:UIResponder.class] ? ((UIResponder *)current).nextResponder : nil);
    }
    UIView *view = [controller isKindOfClass:UIViewController.class] ? ((UIViewController *)controller).view : nil;
    for (UIView *candidate = view.superview; candidate; candidate = candidate.superview) {
        if (![candidate isKindOfClass:UIScrollView.class]) continue;
        UIScrollView *pager = (UIScrollView *)candidate;
        CGFloat page = CGRectGetHeight(pager.bounds);
        if (page < 100 || page < CGRectGetHeight(view.bounds) * 0.9) continue;
        CGFloat next = round(pager.contentOffset.y / page) * page + page;
        if (next > pager.contentSize.height - page + 1) break;
        [pager setContentOffset:CGPointMake(pager.contentOffset.x, next) animated:YES];
        return YES;
    }
    return NO;
}

double AutoACPlayerDouble(id player, NSArray<NSString *> *names) {
    for (NSString *name in names) {
        SEL selector = NSSelectorFromString(name);
        if (![player respondsToSelector:selector]) continue;
        char kind = AutoACReturnKind(player, selector);   // chỉ gọi khi hàm trả đúng số thực: trả struct (CMTime…) gọi kiểu double sẽ ghi vào vùng nhớ rác
        double v;
        if (kind == 'd') v = ((double (*)(id, SEL))objc_msgSend)(player, selector);
        else if (kind == 'f') v = ((float (*)(id, SEL))objc_msgSend)(player, selector);
        else continue;
        if (v > 0 && isfinite(v)) return v;
    }
    return 0;
}
// Gọi mỗi lần thời gian phát đổi. Bản cũ chỉ ra tay khi còn dưới 0,35 giây, nhưng nhịp báo thời gian thưa hơn thế
// nên thường bỏ lỡ và Short vẫn lặp. Nay hẹn giờ ngay khi còn dưới 1,2 giây để hành động đúng lúc Short sắp hết.
 void AutoACShortsTick(id player) {
    double duration = AutoACPlayerDouble(player, @[@"currentVideoTotalMediaTime", @"currentVideoTotalTime",
                                                    @"currentVideoDuration", @"totalMediaTime"]);
    if (duration <= 1) return;
    double time = AutoACPlayerDouble(player, @[@"currentVideoMediaTime", @"currentVideoTime"]);
    if (time < duration * 0.5) {
        objc_setAssociatedObject(player, &kAutoACShortsSkipKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    double remaining = duration - time;
    if (remaining > 1.2) return;
    if ([objc_getAssociatedObject(player, &kAutoACShortsSkipKey) boolValue]) return;
    id shorts = AutoACFindShortsController(player);
    if (!shorts) return;
    objc_setAssociatedObject(player, &kAutoACShortsSkipKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gAdvTickArmed++;
    AutoACTrace("shorts end armed: no loop");
    __weak id weakPlayer = player;
    __weak id weakShorts = shorts;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(remaining - 0.12, 0.0) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id p = weakPlayer, s = weakShorts;
        if (!p || !s || AutoACShortsMode() == AutoACShortsModeLoop) return;   // chế độ Lặp: để YouTube tự lặp
        double now = AutoACPlayerDouble(p, @[@"currentVideoMediaTime", @"currentVideoTime"]);
        if (now > 0 && now < duration * 0.5) return;   // người dùng đã tua lại hoặc đã sang Short khác
        // Không lặp: chuyển sang Short kế nếu cho phép cuộn, ngược lại dừng ở cuối
        BOOL advanced = NO;
        if (AutoACShortsMode() == AutoACShortsModeScroll) {   // chế độ Tự cuộn: sang Short kế; chế độ Không cuộn: dừng ở cuối
            advanced = AutoACAdvanceShort(s, p);
            if (!advanced) {   // lần đầu chưa cuộn được (YouTube chưa sẵn sàng): thử lại một lần trước khi dừng
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    id p2 = weakPlayer, s2 = weakShorts;
                    if (!p2 || !s2 || AutoACShortsMode() != AutoACShortsModeScroll) return;
                    if (!AutoACAdvanceShort(s2, p2) && [p2 respondsToSelector:@selector(pause)]) ((void (*)(id, SEL))objc_msgSend)(p2, @selector(pause));
                });
                return;
            }
        }
        if (!advanced && [p respondsToSelector:@selector(pause)]) ((void (*)(id, SEL))objc_msgSend)(p, @selector(pause));
    });
}

// Chặn YouTube tự cuộn sang Short kế khi Short phát hết (công tắc Tắt tự cuộn Short).
// Ngoài các lớp đã biết, dò thêm mọi lớp Reel/Shorts có hàm "…RequestsAdvance…" để không phụ thuộc tên lớp của từng bản YouTube.

#pragma mark - Bật sửa lỗi phát
static double gPFTime = 0;
static BOOL gPFRetry = NO;

static id AutoACPFCall(id o, NSString *name) {
    return AutoACGetter(o, name);
}

static BOOL AutoACPFReload(id pvc) {
    id video = AutoACPFCall(pvc, @"activeVideo");
    SEL reloadSel = NSSelectorFromString(@"player:reloadWithContext:");
    Class ctxClass = NSClassFromString(@"MLPlayerReloadContext");
    SEL ctxInit = NSSelectorFromString(@"initWithStartPlayback:refreshStreamingData:");
    if (!video || !ctxClass || ![video respondsToSelector:reloadSel]) return NO;
    id media = AutoACPFCall(video, @"mediaPlayer");
    if (!media) return NO;
    id alloc = [ctxClass alloc];
    if (![alloc respondsToSelector:ctxInit]) return NO;
    id ctx = ((id (*)(id, SEL, BOOL, BOOL))objc_msgSend)(alloc, ctxInit, YES, YES);
    if (!ctx) return NO;
    ((void (*)(id, SEL, id, id))objc_msgSend)(video, reloadSel, media, ctx);
    return YES;
}

static void AutoACPFRetryEvent(id overlay) {
    id responder = AutoACPFCall(overlay, @"parentResponder");
    Class ec = NSClassFromString(@"YTPlayerTapToRetryResponderEvent");
    SEL f = NSSelectorFromString(@"eventWithFirstResponder:");
    if (!responder || !ec || ![ec respondsToSelector:f]) return;
    id ev = ((id (*)(Class, SEL, id))objc_msgSend)(ec, f, responder);
    SEL send = NSSelectorFromString(@"send");
    if (ev && [ev respondsToSelector:send]) ((void (*)(id, SEL))objc_msgSend)(ev, send);
}

static double AutoACPFPos(id pvc) {
    SEL t = NSSelectorFromString(@"currentVideoMediaTime");
    return [pvc respondsToSelector:t] ? ((double (*)(id, SEL))objc_msgSend)(pvc, t) : -1;
}

static void AutoACPFSeek(id pvc, double pos) {
    AutoACSeekSeconds(pvc, pos);
}

void AutoACInstallNoAutoplayHook(void) {
    AutoACHook(@"YTPlaybackConfig", @"setStartPlayback:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, BOOL start) {
            // Đang ở Shorts thì giữ nguyên: ép NO ở đây làm Short kế tiếp không tự phát khi cuộn sang, trông như Short không tự cuộn
            BOOL inShorts = gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.0;
            if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, inShorts ? start : NO);   // ngoài Shorts: không tự bắt đầu phát
        };
    });
}

void AutoACInstallPlayFixHooks(void) {
    AutoACHook(@"YTPlayerViewController", @"currentVideoMediaTime", NO, "d", ^id(IMP original, SEL selector) {
        return ^double(id self_) {
            double v = original ? ((double (*)(id, SEL))original)(self_, selector) : 0;
            gPFTime = v;
            return v;
        };
    });
    AutoACHook(@"YTMainAppVideoPlayerOverlayViewController", @"handleError:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id error) {
            NSError *e = [error isKindOfClass:NSError.class] ? error : nil;
            if (gPFRetry || !e || ![e.domain isEqualToString:@"com.google.ios.youtube.ErrorDomain.playback"] || !(e.code == 14 || e.code == 0)) {
                if (original) ((void (*)(id, SEL, id))original)(self_, selector, error);
                return;
            }
            gPFRetry = YES;
            id pvc = AutoACPFCall(self_, @"parentViewController");
            double saved = gPFTime;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (AutoACPFPos(pvc) > saved + 0.15) { gPFRetry = NO; return; }   // vẫn đang phát bình thường
                if (!AutoACPFReload(pvc)) AutoACPFRetryEvent(self_);
                if (!pvc) { gPFRetry = NO; return; }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    AutoACPFSeek(pvc, saved);
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        if (AutoACPFPos(pvc) <= saved + 0.05) {   // vẫn kẹt: thử lần cuối
                            if (!AutoACPFReload(pvc)) AutoACPFRetryEvent(self_);
                            AutoACPFSeek(pvc, saved);
                        }
                        gPFRetry = NO;
                    });
                });
            });
        };
    });
}

void AutoACInstallShortsNoScrollHook(void) {
    NSMutableSet<NSString *> *done = [NSMutableSet set];
    void (^hookAdvance)(NSString *, NSString *) = ^(NSString *cls, NSString *selName) {
        NSString *key = [cls stringByAppendingString:selName];
        if ([done containsObject:key]) return;
        [done addObject:key];
        AutoACHook(cls, selName, NO, "v", ^id(IMP original, SEL selector) {
            return ^void(id self_, id sender) {
                gAdvSeen++; gAdvLast = [NSString stringWithFormat:@"%@ %@", cls, selName];
                if (AutoACShortsMode() != AutoACShortsModeScroll) { gAdvBlocked++; AutoACTrace("shorts advance blocked"); return; }   // Lặp và Không cuộn đều chặn YouTube tự cuộn
                if (original) ((void (*)(id, SEL, id))original)(self_, selector, sender);
            };
        });
    };
    for (NSString *cls in @[@"YTShortsPlayerViewController", @"YTReelPlayerViewController", @"YTReelWatchRootViewController",
                            @"YTAppReelWatchRootViewController", @"YTReelContainerViewController", @"YTReelPlaybackViewController"]) {
        hookAdvance(cls, @"reelContentViewRequestsAdvanceToNextVideo:");
    }
    AutoACEnsureClassScan();
    Class *classes = gScanClasses;
    unsigned int count = gScanCount;
    for (unsigned int i = 0; i < count; i++) {
        const char *cname = class_getName(classes[i]);
        if (!cname || !(strstr(cname, "Reel") || strstr(cname, "Short"))) continue;
        unsigned int mcount = 0;
        Method *methods = class_copyMethodList(classes[i], &mcount);
        for (unsigned int m = 0; m < mcount; m++) {
            NSString *name = NSStringFromSelector(method_getName(methods[m]));
            if (![name containsString:@"RequestsAdvance"] || method_getNumberOfArguments(methods[m]) != 3) continue;
            char ret[8] = {0};
            method_getReturnType(methods[m], ret, sizeof(ret));
            if (ret[0] == 'v') hookAdvance(@(cname), name);
        }
        free(methods);
    }
}

#pragma mark - Tính năng bổ sung 2.1.84: xác minh tuổi, giới hạn phát, phụ đề ngôn ngữ, PiP Short, danh sách chờ, logo Premium

id AutoACMsgObj(id obj, NSString *name) {
    SEL s = NSSelectorFromString(name);
    if (!obj || ![obj respondsToSelector:s]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, s);
}
// ── Bỏ xác minh tuổi ──
// Cách 1: mọi yêu cầu InnerTube (YTI…Request) có trường racyCheckOk / contentCheckOk được đặt sẵn = YES,
//         tức là báo cho máy chủ "đã xác nhận nội dung nhạy cảm", nên video không bị chặn bằng màn hình xác nhận.
// Cách 2: các lớp màn hình xác minh tuổi (tên có AgeVerif / AgeGate / AgeCheck) trả NO cho hàm kiểu "bắt buộc / có nên hiện".
// Hook tự bỏ qua nếu lớp hay hàm không có trong bản YouTube đang dùng.
 void AutoACInstallAgeHooks(void) {
    AutoACEnsureClassScan();
    Class *all = gScanClasses;
    unsigned int count = gScanCount;
    if (!all) return;
    NSMutableArray<NSString *> *requestClasses = [NSMutableArray array], *ageClasses = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) {
        const char *cn = class_getName(all[i]);
        if (!cn || cn[0] != 'Y' || cn[1] != 'T') continue;
        if (cn[2] == 'I' && strstr(cn, "Request")) {
            if (class_getInstanceMethod(all[i], NSSelectorFromString(@"setRacyCheckOk:")) ||
                class_getInstanceMethod(all[i], NSSelectorFromString(@"setContentCheckOk:"))) [requestClasses addObject:@(cn)];
        } else if (strstr(cn, "AgeVerif") || strstr(cn, "AgeGate") || strstr(cn, "AgeCheck")) {
            [ageClasses addObject:@(cn)];
        }
    }
    for (NSString *name in requestClasses) {
        AutoACHook(name, @"init", NO, "@16", ^id(IMP original, SEL selector) {
            return ^id(id self_) {
                id r = original ? ((id (*)(id, SEL))original)(self_, selector) : self_;
                if (r && [kPrefs boolForKey:kNoAgeVerifyKey]) {
                    for (NSString *setter in @[@"setRacyCheckOk:", @"setContentCheckOk:"]) {
                        SEL s = NSSelectorFromString(setter);
                        if ([r respondsToSelector:s]) ((void (*)(id, SEL, BOOL))objc_msgSend)(r, s, YES);
                    }
                }
                return r;
            };
        });
    }
    for (NSString *name in ageClasses) {
        Class c = NSClassFromString(name);
        unsigned int mc = 0;
        Method *ms = c ? class_copyMethodList(c, &mc) : NULL;
        for (unsigned int j = 0; j < mc; j++) {
            const char *t = method_getTypeEncoding(ms[j]);
            if (!t || strncmp(t, "B16", 3) != 0) continue;
            NSString *sn = NSStringFromSelector(method_getName(ms[j]));
            if (!([sn containsString:@"Required"] || [sn hasPrefix:@"shouldShow"] || [sn hasPrefix:@"shouldPresent"] || [sn hasPrefix:@"shouldPrompt"])) continue;
            AutoACHook(name, sn, NO, "B16", ^id(IMP original, SEL selector) {
                return ^BOOL(id self_) {
                    if ([kPrefs boolForKey:kNoAgeVerifyKey]) return NO;
                    return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
                };
            });
        }
        if (ms) free(ms);
    }
    for (NSString *cls in @[@"YTIPlayabilityStatus", @"YTPlayerResponse", @"YTIPlayerResponse"]) {
        for (NSString *name in @[@"isAgeRestricted", @"requiresAgeVerification", @"shouldShowAgeGate", @"ageGateRequired", @"isAgeVerified", @"isAgeAllowed"]) {
            AutoACHook(cls, name, NO, "B16", ^id(IMP original, SEL selector) {
                return ^BOOL(id self_) {
                    if (![kPrefs boolForKey:kNoAgeVerifyKey]) return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
                    NSString *n = NSStringFromSelector(selector).lowercaseString;
                    return [n containsString:@"verified"] || [n containsString:@"allowed"];
                };
            });
        }
    }
    AutoACTrace("age hooks installed");
}
// ── Bỏ giới hạn phát: video dành cho trẻ em vẫn thu nhỏ được (miniplayer) ──
// Máy chủ gửi miniplayerRenderer.playbackMode = PAUSED_ONLY (2) cho video trẻ em; đổi thành ALLOW (1).
 void AutoACInstallPlayLimitHooks(void) {
    AutoACHook(@"YTIMiniplayerRenderer", @"playbackMode", NO, "i16", ^id(IMP original, SEL selector) {
        return ^int(id self_) {
            int mode = original ? ((int (*)(id, SEL))original)(self_, selector) : 0;
            if ([kPrefs boolForKey:kNoPlayLimitKey] && mode != 0 && mode != 1) return 1;
            return mode;
        };
    });
    AutoACHook(@"YTIMiniplayerRenderer", @"playbackMode", NO, "q16", ^id(IMP original, SEL selector) {   // một số bản trả NSInteger thay vì int
        return ^long(id self_) {
            long mode = original ? ((long (*)(id, SEL))original)(self_, selector) : 0;
            if ([kPrefs boolForKey:kNoPlayLimitKey] && mode != 0 && mode != 1) return 1;
            return mode;
        };
    });
    for (NSString *cls in @[@"YTIPlayabilityStatus", @"YTPlayerResponse", @"YTIPlayerResponse"]) {
        AutoACHook(cls, @"isMiniplayerRendererPlaybackModePauseOnly", NO, "B16", ^id(IMP original, SEL selector) {
            return ^BOOL(id self_) {
                if ([kPrefs boolForKey:kNoPlayLimitKey]) return NO;
                return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
            };
        });
        for (NSString *name in @[@"isPlayableInMiniPlayer", @"isPlayableInMiniplayer"]) {
            AutoACHook(cls, name, NO, "B16", ^id(IMP original, SEL selector) {
                return ^BOOL(id self_) {
                    if ([kPrefs boolForKey:kNoPlayLimitKey]) return YES;
                    return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
                };
            });
        }
    }
}

// ── Phụ đề theo ngôn ngữ thiết bị ──
// Sau khi video kích hoạt, tìm danh sách phụ đề có sẵn, chọn bản có mã ngôn ngữ trùng ngôn ngữ thiết bị rồi đặt làm phụ đề đang dùng.
// Tìm theo tên hàm (nhiều bản YouTube đặt tên khác nhau); không thấy hàm nào thì bỏ qua, không làm gì.
static const void *kAutoACCaptionDoneKey = &kAutoACCaptionDoneKey;
static NSHashTable *gCaptionControllers = nil;
static const void *kAutoACCapAppliedKey = &kAutoACCapAppliedKey;

static NSString *AutoACTrackLang(id track) {
    id lang = AutoACObj(track, @[@"languageCode", @"languageID", @"languageId", @"code"]);
    return [lang isKindOfClass:NSString.class] ? [(NSString *)lang lowercaseString] : nil;
}
// Chọn bản phụ đề khớp ngôn ngữ thiết bị: ưu tiên bản người làm (VSSID bắt đầu bằng "."), rồi bản tự tạo ("a."), rồi bản khác cùng ngôn ngữ
static id AutoACBestDeviceTrack(NSArray *tracks) {
    NSString *want = [[AutoACDeviceLangCode().lowercaseString componentsSeparatedByString:@"-"].firstObject copy];
    if (want.length == 0) return nil;
    id best = nil; NSInteger bestRank = NSIntegerMax;
    for (id t in tracks) {
        NSString *code = AutoACTrackLang(t);
        if (code.length == 0) continue;
        NSString *base = [code componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]].firstObject;
        if (![base isEqualToString:want]) continue;
        id v = AutoACObj(t, @[@"VSSID", @"vssId", @"vssID"]);
        NSString *vss = [v isKindOfClass:NSString.class] ? v : @"";
        NSInteger rank = [vss hasPrefix:@"."] ? 0 : ([vss hasPrefix:@"a."] ? 1 : 2);
        if (rank < bestRank) { bestRank = rank; best = t; }
    }
    return best;
}
static NSArray *AutoACTrackArray(id tracks) {
    if ([tracks isKindOfClass:NSArray.class]) return tracks;
    id objs = AutoACMsgObj(tracks, @"allObjects");
    return [objs isKindOfClass:NSArray.class] ? objs : nil;
}
static void AutoACSelectCaptionTrack(id track) {
    if (!track) return;
    NSString *key = [NSString stringWithFormat:@"%@|%@", AutoACTrackLang(track) ?: @"", AutoACObj(track, @[@"VSSID", @"vssId"]) ?: @""];
    SEL sel = NSSelectorFromString(@"setSelectedCaptionTrack:selectionReason:");
    for (id c in gCaptionControllers.allObjects) {
        if (![c respondsToSelector:sel]) continue;
        if ([objc_getAssociatedObject(c, kAutoACCapAppliedKey) isEqual:key]) continue;
        objc_setAssociatedObject(c, kAutoACCapAppliedKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
        ((void (*)(id, SEL, id, NSInteger))objc_msgSend)(c, sel, track, 1);
        AutoACTrace("device captions selected (controller)");
    }
}
void AutoACInstallCaptionHooks(void) {
    gCaptionControllers = [NSHashTable weakObjectsHashTable];
    AutoACHook(@"MLInnerTubeCaptionController", @"init", NO, "@16", ^id(IMP original, SEL selector) {
        return ^id(id self_) {
            id r = original ? ((id (*)(id, SEL))original)(self_, selector) : self_;
            if (r) @synchronized (gCaptionControllers) { [gCaptionControllers addObject:r]; }
            return r;
        };
    });
    // Khi danh sách phụ đề được đặt vào một lớp nào đó (tên có caption / player / playback), chọn bản đúng ngôn ngữ thiết bị
    NSSet *lists = [NSSet setWithArray:@[@"setAvailableCaptionTracks:", @"setCaptionTrackArray:", @"setUserVisibleCaptionTracks:", @"setTracklistCaptionTracks:"]];
    AutoACEnsureClassScan();
    Class *all = gScanClasses;
    unsigned int count = gScanCount;
    NSMutableArray<NSArray<NSString *> *> *targets = [NSMutableArray array];
    for (unsigned int i = 0; all && i < count; i++) {
        const char *cn = class_getName(all[i]);
        if (!cn || !((cn[0] == 'Y' && cn[1] == 'T') || (cn[0] == 'M' && cn[1] == 'L'))) continue;
        if (!strcasestr(cn, "caption") && !strcasestr(cn, "player") && !strcasestr(cn, "playback")) continue;
        unsigned int mc = 0;
        Method *ms = class_copyMethodList(all[i], &mc);
        for (unsigned int j = 0; j < mc; j++) {
            NSString *sn = NSStringFromSelector(method_getName(ms[j]));
            if ([lists containsObject:sn]) [targets addObject:@[@(cn), sn]];
        }
        if (ms) free(ms);
    }
    for (NSArray<NSString *> *t in targets) {
        AutoACHook(t[0], t[1], NO, "v24", ^id(IMP original, SEL selector) {
            return ^void(id self_, id tracks) {
                if (original) ((void (*)(id, SEL, id))original)(self_, selector, tracks);
                if (![kPrefs boolForKey:kSubsDeviceLangKey]) return;
                NSArray *list = AutoACTrackArray(tracks);
                id best = list.count ? AutoACBestDeviceTrack(list) : nil;
                if (!best) return;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    if ([kPrefs boolForKey:kSubsDeviceLangKey]) AutoACSelectCaptionTrack(best);
                });
            };
        });
    }
    AutoACTrace("caption hooks installed");
}

static BOOL AutoACTryDeviceCaptions(id playerVC) {
    for (id c in gCaptionControllers.allObjects) {
        id tracks = AutoACObj(c, @[@"availableCaptionTracks", @"captionTracks", @"captionTrackArray", @"userVisibleCaptionTracks", @"tracklistCaptionTracks"]);
        NSArray *list = AutoACTrackArray(tracks);
        id best = list.count ? AutoACBestDeviceTrack(list) : nil;
        if (best) { AutoACSelectCaptionTrack(best); return YES; }
    }
    NSString *want = [AutoACDeviceLangCode().lowercaseString componentsSeparatedByString:@"-"].firstObject;
    if (want.length == 0) return NO;
    NSMutableArray *holders = [NSMutableArray arrayWithObject:playerVC];
    for (NSString *g in @[@"activeVideo", @"currentVideo", @"singleVideo", @"captionsController", @"videoCaptionsController", @"playbackController"]) {
        id h = AutoACMsgObj(playerVC, g);
        if (h) [holders addObject:h];
    }
    for (id holder in holders) {
        id tracks = AutoACObj(holder, @[@"availableCaptionTracks", @"captionTracks", @"allCaptionTracks", @"captionTrackList", @"captionTrackArray"]);
        if (![tracks isKindOfClass:NSArray.class] || [(NSArray *)tracks count] == 0) continue;
        id best = nil;
        for (id t in (NSArray *)tracks) {
            id lang = AutoACObj(t, @[@"languageCode", @"languageID", @"languageId", @"vssId", @"code"]);
            if (![lang isKindOfClass:NSString.class]) continue;
            NSString *l = [(NSString *)lang lowercaseString];
            BOOL isAuto = [l hasPrefix:@"a."];
            if (isAuto) l = [l substringFromIndex:2];
            if ([l hasPrefix:@"."]) l = [l substringFromIndex:1];
            if (!([l isEqualToString:want] || [l hasPrefix:[want stringByAppendingString:@"-"]])) continue;
            if (!best || !isAuto) best = t;
            if (!isAuto) break;
        }
        if (!best) continue;
        for (NSString *name in @[@"setActiveCaptionTrack:", @"setCaptionTrack:", @"selectCaptionTrack:", @"setSelectedCaptionTrack:", @"setCurrentCaptionTrack:"]) {
            SEL s = NSSelectorFromString(name);
            if ([holder respondsToSelector:s]) {
                ((void (*)(id, SEL, id))objc_msgSend)(holder, s, best);
                AutoACTrace("device captions set");
                return YES;
            }
        }
    }
    return NO;
}

void AutoACScheduleDeviceCaptions(id playerVC) {
    __weak id weak = playerVC;
    NSString *vid = AutoACCurrentVideoID();
    for (NSNumber *delay in @[@1.2, @3.0, @6.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            id p = weak;
            if (!p || ![kPrefs boolForKey:kSubsDeviceLangKey]) return;
            NSString *cur = AutoACCurrentVideoID();
            if (vid.length && cur.length && ![cur isEqualToString:vid]) return;
            if ([objc_getAssociatedObject(p, kAutoACCaptionDoneKey) isEqual:cur ?: @""]) return;
            @try {
                if (AutoACTryDeviceCaptions(p)) objc_setAssociatedObject(p, kAutoACCaptionDoneKey, cur ?: @"", OBJC_ASSOCIATION_COPY_NONATOMIC);
            } @catch (NSException *e) {}
        });
    }
}

// ── Tắt tự PiP cho Shorts: thoát / ẩn app khi đang xem Short thì không tự bật hình trong hình ──
// Bản cũ chỉ chặn hàm ĐỌC canStartPictureInPictureAutomaticallyFromInline và tắt cờ lúc app sắp rời màn hình (quá muộn, hệ thống đã quyết định tự PiP),
// nên không có tác dụng. Bản này: (1) chặn cả hàm GHI cờ (YouTube bật lại cờ mỗi khi trình phát chạy), (2) trong lúc Short đang hiện thì giữ cờ ở trạng thái tắt
// cho mọi bộ điều khiển PiP (kể cả AVPlayerViewController) bằng nhịp 0,4 giây, rời Short thì trả lại giá trị cũ, (3) chặn khởi động PiP khi app không còn ở tiền cảnh.
static NSHashTable *gPiPControllers = nil;   // AVPictureInPictureController / AVPlayerViewController đã thấy (tham chiếu yếu)
static const void *kAutoACPiPWasKey = &kAutoACPiPWasKey;
static BOOL gAutoACResigning = NO;   // đang trong lúc app sắp rời màn hình (applicationState lúc này vẫn là Active)
// Nhận diện Short bằng chính cây view (YTReelWatchRootView đang hiện), không phụ thuộc nhịp nút Short / tab dock vốn có thể trễ hoặc dừng khi app sắp ra nền
// Dò theo controller đang hiện (nhẹ, không phụ thuộc độ sâu cây view): controller Short phủ quá nửa màn hình thì đang xem Short
static BOOL AutoACReelVCVisible(UIViewController *vc, UIWindow *w, int depth) {
    if (!vc || depth > 10) return NO;
    if (vc.isViewLoaded) {
        UIView *v = vc.view;
        const char *n = object_getClassName(vc);
        if (v.window == w && !v.hidden && v.alpha > 0.01 && n && (strstr(n, "ReelWatch") || strstr(n, "ShortsPlayer") || strstr(n, "ReelPlayer") || strstr(n, "ShortsWatch"))) {
            CGRect r = CGRectIntersection([v convertRect:v.bounds toView:w], w.bounds);
            if (!CGRectIsNull(r) && CGRectGetWidth(r) * CGRectGetHeight(r) > CGRectGetWidth(w.bounds) * CGRectGetHeight(w.bounds) * 0.5) return YES;
        }
    }
    for (UIViewController *c in vc.childViewControllers) if (AutoACReelVCVisible(c, w, depth + 1)) return YES;
    if (vc.presentedViewController && AutoACReelVCVisible(vc.presentedViewController, w, depth + 1)) return YES;
    return NO;
}
// Trình phát video thường (không phải Short) đang chiếm đáng kể màn hình (trang xem, toàn màn hình, khung ngang…): lúc này PiP tự động phải được để yên.
static BOOL AutoACMainPlayerFront(void) {
    id vc = gPlayerVC;
    UIView *v = [vc isKindOfClass:UIViewController.class] ? ((UIViewController *)vc).viewIfLoaded : nil;
    UIWindow *w = v.window;
    if (!w || v.hidden || v.alpha < 0.05) return NO;
    for (UIView *p = v; p; p = p.superview) if (AutoACIsReelRootClass(p.class)) return NO;
    CGRect r = CGRectIntersection([v convertRect:v.bounds toView:w], w.bounds);
    return !CGRectIsNull(r) && CGRectGetWidth(r) * CGRectGetHeight(r) > CGRectGetWidth(w.bounds) * CGRectGetHeight(w.bounds) * 0.25;
}
static BOOL AutoACReelRootVisible(void) {
    static CFTimeInterval last; static BOOL cached;
    if (![NSThread isMainThread]) return cached;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last < 0.3) return cached;
    last = now; cached = NO;
    UIWindow *w = AutoACKeyWindow();
    if (!w) return NO;
    // Bản cũ chỉ duyệt 600 view / 12 tầng nên cây view sâu của YouTube thường không tới được YTReelWatchRootView → không nhận ra Short, PiP không bị chặn
    const NSUInteger kMaxViews = 6000; const int kMaxDepth = 40;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w], *next = [NSMutableArray array];
    NSUInteger visited = 0;
    for (int depth = 0; depth < kMaxDepth && q.count && !cached; depth++) {
        for (UIView *v in q) {
            if (visited++ > kMaxViews) break;
            if (v.hidden || v.alpha < 0.01) continue;
            if (v.window && CGRectGetWidth(v.bounds) > 100 && AutoACIsReelRootClass(v.class)) {
                // phải THỰC SỰ phủ màn hình: view Short còn nằm trong cây (tab ẩn, nằm ngoài khung) không được tính là đang xem Short — nếu tính thì PiP tự động của video thường bị chặn nhầm
                CGRect vr = CGRectIntersection([v convertRect:v.bounds toView:w], w.bounds);
                if (!CGRectIsNull(vr) && CGRectGetWidth(vr) * CGRectGetHeight(vr) > CGRectGetWidth(w.bounds) * CGRectGetHeight(w.bounds) * 0.5) { cached = YES; break; }
            }
            [next addObject:v];
        }
        NSMutableArray *t = q; q = next; next = t; [next removeAllObjects];
        if (visited > kMaxViews) break;
    }
    if (!cached) cached = AutoACReelVCVisible(w.rootViewController, w, 0);
    if (cached && (AutoACWatchPageOnScreen() || AutoACMainPlayerFront())) cached = NO;   // video thường đang phủ lên Short
    return cached;
}
static BOOL AutoACShortsPiPBlockedNow(void) {
    static CFTimeInterval reelSeen = 0;
    if (AutoACReelRootVisible()) { reelSeen = CACurrentMediaTime(); return YES; }
    if (AutoACWatchPageOnScreen() || AutoACMainPlayerFront()) { reelSeen = 0; return NO; }   // đang xem video thường: PiP tự động của nó không bị chặn
    if (reelSeen > 0 && CACurrentMediaTime() - reelSeen < 3.0) return YES;   // video thường đang phủ lên: không chặn theo mốc thời gian cũ của Short (trước đây trễ tới 6 giây làm PiP video thường cũng bị chặn nhầm)
    BOOL yes = (gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 6.0) || gACGShortsTabActive;   // đang ở tab Short cũng tính, phòng nhịp nhận diện Short bị trễ
    static CFTimeInterval lastYes = 0;   // giữ chặn thêm 3 giây sau lần nhận diện Short cuối: nhịp nhận diện chập chờn (log cũ: "thả" giữa lúc đang xem Short) không còn làm hở cửa
    CFTimeInterval nowT = CACurrentMediaTime();
    if (yes) lastYes = nowT;
    return yes || (lastYes > 0 && nowT - lastYes < 3.0);
}
BOOL AutoACShortsPiPBlocked(void) {
    if (![kPrefs boolForKey:kNoShortsPiPKey]) return NO;
    if (gPiPResignLatch) return YES;
    return AutoACShortsPiPBlockedNow();
}
// PiP do người dùng chủ động bấm (app đang ở tiền cảnh, không phải đang thoát, vừa chạm màn hình trong ~1 giây): được phép cả khi đang ở Short.
// "Tắt tự short PIP" chỉ chặn PiP TỰ bật lúc thoát/ẩn app; cờ tự động vẫn bị giữ ở NO nên hệ thống không tự vào PiP.
static BOOL AutoACUserPiPIntent(void) {
    if (gAutoACResigning || gPiPResignLatch) return NO;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    return gAutoACLastTouchEnd > 0 && CACurrentMediaTime() - gAutoACLastTouchEnd < 1.0;
}
static BOOL gPiPReadRaw = NO;   // đang đọc cờ thật (bỏ qua việc hook ép trả NO)
static NSObject *AutoACPiPLock(void) { static NSObject *l; static dispatch_once_t o; dispatch_once(&o, ^{ l = [NSObject new]; }); return l; }
static void AutoACTrackPiPController(id controller) {
    if (!controller) return;
    @synchronized (AutoACPiPLock()) {   // có thể gọi từ luồng nền
        if (!gPiPControllers) gPiPControllers = [NSHashTable weakObjectsHashTable];
        [gPiPControllers addObject:controller];
    }
}
NSUInteger AutoACPiPTrackedCount(void) { @synchronized (AutoACPiPLock()) { return gPiPControllers.allObjects.count; } }
// Tên hàm có từ "pip" đứng riêng theo kiểu camelCase (shortsPipEnabled, enablePIPForShorts) nhưng KHÔNG khớp pipeline / pipe…
static BOOL AutoACNameHasPipWord(NSString *name) {
    NSUInteger n = name.length;
    for (NSUInteger i = 0; i + 3 <= n; i++) {
        unichar a = [name characterAtIndex:i], b = [name characterAtIndex:i + 1], c = [name characterAtIndex:i + 2];
        if ((a | 0x20) != 'p' || (b | 0x20) != 'i' || (c | 0x20) != 'p') continue;
        if (i > 0) { unichar pv = [name characterAtIndex:i - 1]; if (isalpha(pv) && !(a >= 'A' && a <= 'Z')) continue; }   // giữa một từ thường (vd "equip…") thì bỏ
        if (i + 3 < n) { unichar nx = [name characterAtIndex:i + 3]; if (nx >= 'a' && nx <= 'z') continue; }   // "pipe", "pipeline"
        return YES;
    }
    return NO;
}
// Tên các lớp nằm trong chính app YouTube (executable + Frameworks) thoả điều kiện `match`
static NSArray<NSString *> *AutoACAppClassNames(BOOL (^match)(const char *name)) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    const char *mainPath = (NSBundle.mainBundle.bundlePath ?: @"").UTF8String;
    if (!mainPath || !mainPath[0]) return out;
    unsigned int imgCount = 0;
    const char **imgs = objc_copyImageNames(&imgCount);
    for (unsigned int i = 0; i < imgCount; i++) {
        if (!imgs[i] || strstr(imgs[i], mainPath) == NULL) continue;
        unsigned int cc = 0;
        const char **names = objc_copyClassNamesForImage(imgs[i], &cc);
        for (unsigned int j = 0; j < cc; j++) if (match(names[j])) [out addObject:[NSString stringWithUTF8String:names[j]]];
        if (names) free(names);
    }
    if (imgs) free(imgs);
    return out;
}
// Bộ điều khiển PiP này thuộc trình phát Short? Đi theo delegate của bộ điều khiển rồi chuỗi parentResponder, gặp lớp tên Reel / Shorts là đúng.
// Chính xác hơn việc đoán Short qua cây view: mỗi bộ điều khiển tự cho biết nó của trình phát nào, nên không lệ thuộc Short đang hiện trên màn hình hay không.
static BOOL AutoACControllerOwnedByShorts(id controller) {
    if (!controller || ![kPrefs boolForKey:kNoShortsPiPKey]) return NO;
    Ivar iv = class_getInstanceVariable(object_getClass(controller), "_delegate");
    if (!iv) return NO;
    const char *ty = ivar_getTypeEncoding(iv);
    if (!ty || ty[0] != '@') return NO;
    id current = object_getIvar(controller, iv);
    SEL parentSel = NSSelectorFromString(@"parentResponder");
    for (int depth = 0; current && depth < 10; depth++) {
        const char *cn = object_getClassName(current);
        if (cn && (strstr(cn, "Reel") || strstr(cn, "Shorts"))) return YES;
        if (![current respondsToSelector:parentSel] || AutoACReturnKind(current, parentSel) != '@') break;
        current = ((id (*)(id, SEL))objc_msgSend)(current, parentSel);
    }
    return NO;
}
// Tắt mọi PiP đang chạy (trừ PiP do nút AutoAC bật)
static void AutoACStopActivePiPControllers(void) {
    NSArray *all; @synchronized (AutoACPiPLock()) { all = gPiPControllers.allObjects; }
    id own = [AutoACPiP shared].controller;
    for (id c in all) {
        if (c == own) continue;
        if ([c respondsToSelector:@selector(isPictureInPictureActive)] && ((BOOL (*)(id, SEL))objc_msgSend)(c, @selector(isPictureInPictureActive)) && [c respondsToSelector:@selector(stopPictureInPicture)])
            ((void (*)(id, SEL))objc_msgSend)(c, @selector(stopPictureInPicture));
    }
}
// Tắt cờ tự PiP ở mọi bộ điều khiển đã biết (nhớ giá trị cũ), hoặc trả lại giá trị cũ khi không còn chặn
static void AutoACSyncShortsPiPFlags(void) {
    static SEL autoSel, setSel;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        autoSel = NSSelectorFromString(@"canStartPictureInPictureAutomaticallyFromInline");
        setSel = NSSelectorFromString(@"setCanStartPictureInPictureAutomaticallyFromInline:");
    });
    NSArray *all;
    @synchronized (AutoACPiPLock()) { all = gPiPControllers.allObjects; }
    if (all.count == 0) return;
    BOOL block = AutoACShortsPiPBlocked();
    static BOOL lastBlock = NO;
    if (block != lastBlock) { lastBlock = block; AutoACAction(@"PiP Short: %@ (%lu bộ điều khiển)", block ? @"đang CHẶN" : @"thả", (unsigned long)all.count); }
    for (id c in all) {
        if (![c respondsToSelector:autoSel] || ![c respondsToSelector:setSel]) continue;
        NSNumber *was = objc_getAssociatedObject(c, kAutoACPiPWasKey);
        if (block) {
            gPiPReadRaw = YES;
            BOOL cur = ((BOOL (*)(id, SEL))objc_msgSend)(c, autoSel);
            gPiPReadRaw = NO;
            if (!was) objc_setAssociatedObject(c, kAutoACPiPWasKey, @(cur), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (cur) { ((void (*)(id, SEL, BOOL))objc_msgSend)(c, setSel, NO); gPiPFlagForced++; }
        } else if (was) {
            objc_setAssociatedObject(c, kAutoACPiPWasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ((void (*)(id, SEL, BOOL))objc_msgSend)(c, setSel, was.boolValue);
        }
    }
}
void AutoACInstallShortsPiPHooks(void) {
    for (NSString *init in @[@"initWithPlayerLayer:", @"initWithContentSource:"]) {
        AutoACHook(@"AVPictureInPictureController", init, NO, "@24", ^id(IMP original, SEL selector) {
            return ^id(id self_, id arg) {
                id r = original ? ((id (*)(id, SEL, id))original)(self_, selector, arg) : self_;
                AutoACTrackPiPController(r);
                if (AutoACShortsPiPBlocked()) AutoACSyncShortsPiPFlags();
                return r;
            };
        });
    }
    for (NSString *cls in @[@"AVPictureInPictureController", @"AVPlayerViewController"]) {
        // GHI cờ: YouTube bật cờ mỗi khi trình phát chạy → trong lúc Short hiện, ép luôn là NO (và nhớ giá trị YouTube muốn để trả lại sau)
        AutoACHook(cls, @"setCanStartPictureInPictureAutomaticallyFromInline:", NO, "v20", ^id(IMP original, SEL selector) {
            return ^void(id self_, BOOL value) {
                AutoACTrackPiPController(self_);
                if (AutoACShortsPiPBlocked()) {
                    if (!objc_getAssociatedObject(self_, kAutoACPiPWasKey)) objc_setAssociatedObject(self_, kAutoACPiPWasKey, @(value), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    if (value) gPiPFlagForced++;
                    value = NO;
                }
                if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, value);
            };
        });
        AutoACHook(cls, @"canStartPictureInPictureAutomaticallyFromInline", NO, "B16", ^id(IMP original, SEL selector) {
            return ^BOOL(id self_) {
                if (!gPiPReadRaw && AutoACShortsPiPBlocked()) return NO;
                return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
            };
        });
    }
    AutoACHook(@"AVPictureInPictureController", @"startPictureInPicture", NO, "v16", ^id(IMP original, SEL selector) {
        return ^void(id self_) {
            // chặn mọi lần tự gọi khi đang ở Short (không phụ thuộc thứ tự thông báo rời app: lúc đó applicationState vẫn là Active); chỉ nút PiP của AutoAC được qua
            if (!gAutoACOwnPiPStarting && !AutoACUserPiPIntent() && AutoACShortsPiPBlocked()) {
                gPiPBlockedStarts++;
                AutoACAction(@"đã chặn PiP tự bật khi thoát Short (lần %ld)", (long)gPiPBlockedStarts);
                return;
            }
            if (original) ((void (*)(id, SEL))original)(self_, selector);
        };
    });
    // Lớp PiP của chính YouTube: bản mới gọi PiP qua các lớp này (không đi qua cờ canStart… của AVKit) nên chặn thêm ở đây.
    // Chỉ gắn các hàm KHÔNG tham số, trả về void (kiểu "v16") có tên chứa invoke/start/enter + PictureInPicture / PIP; hàm trả BOOL dạng canInvoke… trả NO khi đang chặn.
    {
        NSMutableArray<NSString *> *hooked = [NSMutableArray array];
        NSMutableOrderedSet<NSString *> *pipClasses = [NSMutableOrderedSet orderedSetWithArray:@[@"YTPlayerPIPController", @"MLPIPController", @"YTPIPController", @"YTBackgroundPiPController", @"YTPlayerViewController"]];
        // Bản YouTube mới đổi tên / tách lớp PiP: quét thêm mọi lớp trong app có "PIP" hoặc "PictureInPicture" trong tên (chỉ lớp điều khiển, bỏ view / nút)
        [pipClasses addObjectsFromArray:AutoACAppClassNames(^BOOL(const char *nm) {
            if (!(strcasestr(nm, "pictureinpicture") || strcasestr(nm, "PIP"))) return NO;
            return !(strcasestr(nm, "pipeline") || strcasestr(nm, "button") || strcasestr(nm, "view") || strcasestr(nm, "cell") || strcasestr(nm, "node") || strcasestr(nm, "test"));
        })];
        for (NSString *cn in pipClasses) {
            Class cls = NSClassFromString(cn);
            if (!cls) continue;
            unsigned int n = 0;
            Method *ms = class_copyMethodList(cls, &n);
            for (unsigned int i = 0; i < n; i++) {
                NSString *name = NSStringFromSelector(method_getName(ms[i]));
                NSString *low = name.lowercaseString;
                if ([name containsString:@":"]) continue;
                BOOL pipy = [low containsString:@"pictureinpicture"] || AutoACNameHasPipWord(name);   // "pip" trần khớp nhầm pipeline…: chỉ nhận từ "pip" đứng riêng
                if (!pipy) continue;
                const char *t = method_getTypeEncoding(ms[i]);
                if (!t) continue;
                BOOL isVoid = strncmp(t, "v16", 3) == 0;
                BOOL isBool = strncmp(t, "B16", 3) == 0;
                BOOL startish = [low hasPrefix:@"maybeinvoke"] || [low hasPrefix:@"invoke"] || [low hasPrefix:@"maybestart"] || [low hasPrefix:@"autostart"] || [low hasPrefix:@"startpictureinpicture"] || [low hasPrefix:@"enterpictureinpicture"] || [low hasPrefix:@"maybeenter"]
                                  || [low hasPrefix:@"begin"] || [low hasPrefix:@"trigger"] || [low hasPrefix:@"maybetrigger"] || [low hasPrefix:@"maybebegin"] || [low hasPrefix:@"startautomatic"] || [low hasPrefix:@"startpip"] || [low hasPrefix:@"enterpip"];
                BOOL askish = [low hasPrefix:@"ispictureinpictureallowed"] || [low hasPrefix:@"iseligibleforpictureinpicture"] || [low hasPrefix:@"canautostart"] || [low hasPrefix:@"shouldautostart"] || [low hasPrefix:@"shouldstartpip"] || [low hasPrefix:@"shouldinvoke"] || [low hasPrefix:@"caninvoke"]
                                 || [low hasPrefix:@"canenable"] || [low hasPrefix:@"shouldenable"] || [low hasPrefix:@"shouldallow"] || [low hasPrefix:@"canallow"] || [low hasPrefix:@"canstart"] || [low hasPrefix:@"shouldstart"] || [low hasPrefix:@"cantrigger"] || [low hasPrefix:@"shouldtrigger"] || [low hasPrefix:@"shouldbegin"] || [low hasPrefix:@"canbegin"];
                if (isVoid && startish) {
                    if (AutoACHook(cn, name, NO, "v16", ^id(IMP original, SEL selector) {
                        return ^void(id self_) {
                            if (!gAutoACOwnPiPStarting && !AutoACUserPiPIntent() && (AutoACShortsPiPBlocked() || AutoACControllerOwnedByShorts(self_))) { gPiPYTBlocked++; AutoACAction(@"đã chặn %@ của YouTube khi ở Short", NSStringFromSelector(selector)); return; }
                            if (original) ((void (*)(id, SEL))original)(self_, selector);
                        };
                    })) [hooked addObject:[NSString stringWithFormat:@"%@.%@", cn, name]];
                } else if (isBool && askish) {
                    if (AutoACHook(cn, name, NO, "B16", ^id(IMP original, SEL selector) {
                        return ^BOOL(id self_) {
                            if (!gAutoACOwnPiPStarting && !AutoACUserPiPIntent() && (AutoACShortsPiPBlocked() || AutoACControllerOwnedByShorts(self_))) return NO;
                            return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
                        };
                    })) [hooked addObject:[NSString stringWithFormat:@"%@.%@", cn, name]];
                }
            }
            if (ms) free(ms);
        }
        // Cấu hình của YouTube (YTColdConfig/YTHotConfig…): tính năng "PiP cho Short" bật/tắt ngay từ cờ cấu hình. Quét các hàm BOOL không tham số có tên chứa
        // (short|reel) và (pip|pictureinpicture) trong mọi lớp *Config* của app và trả NO khi công tắc bật. Không phụ thuộc nhận diện Short / thời điểm rời app.
        {
            unsigned int imgCount = 0;
            const char **imgs = objc_copyImageNames(&imgCount);
            NSString *mainPath = NSBundle.mainBundle.bundlePath ?: @"";
            for (unsigned int ii = 0; ii < imgCount; ii++) {
                if (!imgs[ii] || strstr(imgs[ii], mainPath.UTF8String) == NULL) continue;   // chỉ ảnh nằm trong app YouTube (executable + Frameworks)
                unsigned int cc = 0;
                const char **names = objc_copyClassNamesForImage(imgs[ii], &cc);
                for (unsigned int ci = 0; ci < cc; ci++) {
                    if (!strcasestr(names[ci], "config")) continue;
                    NSString *cn = [NSString stringWithUTF8String:names[ci]];
                    Class cls = NSClassFromString(cn);
                    if (!cls) continue;
                    unsigned int mc = 0;
                    Method *ms = class_copyMethodList(cls, &mc);
                    for (unsigned int mi = 0; mi < mc; mi++) {
                        NSString *name = NSStringFromSelector(method_getName(ms[mi])), *low = name.lowercaseString;
                        if ([name containsString:@":"]) continue;
                        if (!([low containsString:@"short"] || [low containsString:@"reel"])) continue;
                        if (![low containsString:@"pictureinpicture"] && !AutoACNameHasPipWord(name)) continue;   // CHỈ cờ PiP thật (cả "…Pip…" đứng riêng); "pip" trần khớp nhầm pipeline/progress… (đã gây treo app)
                        BOOL bad = NO;
                        for (NSString *x in @[@"android", @"fix", @"logging", @"badge", @"autoadvance", @"resume", @"leak", @"pipeline", @"creation", @"effect"]) if ([low containsString:x]) { bad = YES; break; }
                        if (bad) continue;
                        const char *t = method_getTypeEncoding(ms[mi]);
                        if (!t || strncmp(t, "B16", 3) != 0) continue;
                        if (AutoACHook(cn, name, NO, "B16", ^id(IMP original, SEL selector) {
                            return ^BOOL(id self_) {
                                static BOOL cached; static CFTimeInterval at;   // hàm cấu hình được gọi cực dày: chỉ đọc cài đặt mỗi giây
                                CFTimeInterval nowC = CACurrentMediaTime();
                                if (nowC - at > 1.0) { at = nowC; cached = [kPrefs boolForKey:kNoShortsPiPKey]; }
                                if (cached) return NO;   // công tắc bật: YouTube coi như Short không có PiP
                                return original ? ((BOOL (*)(id, SEL))original)(self_, selector) : NO;
                            };
                        })) [hooked addObject:[NSString stringWithFormat:@"%@.%@", cn, name]];
                    }
                    if (ms) free(ms);
                }
                if (names) free(names);
            }
            if (imgs) free(imgs);
        }
        gPiPYTHooked = hooked.count ? [hooked componentsJoinedByString:@", "] : @"(không có hàm khớp)";
    }
    // Nhịp giữ cờ: ngay khi Short hiện là tắt, rời Short là trả lại. Khi không ở Short và không có gì cần trả lại thì không làm gì (rất nhẹ).
    dispatch_async(dispatch_get_main_queue(), ^{
        NSTimer *pipTimer = [NSTimer timerWithTimeInterval:0.4 repeats:YES block:^(NSTimer *t) { AutoACSyncShortsPiPFlags(); }];
        pipTimer.tolerance = 0.2;   // gộp nhịp, đỡ đánh thức CPU
        [[NSRunLoop mainRunLoop] addTimer:pipTimer forMode:NSRunLoopCommonModes];   // chế độ chung: vẫn chạy khi đang vuốt cuộn Short (bản cũ dừng lúc đang chạm màn hình)
    });
    // Chốt thêm ở các mốc rời app (nếu nhịp chưa kịp chạy)
    for (NSNotificationName name in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification]) {
        [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            gAutoACResigning = YES;
            if ([n.name isEqualToString:UIApplicationWillResignActiveNotification] && [kPrefs boolForKey:kNoShortsPiPKey] && AutoACShortsPiPBlockedNow()) gPiPResignLatch = YES;   // chốt trạng thái "đang ở Short" cho cả thời gian ở nền
            AutoACSyncShortsPiPFlags();
            if (!AutoACShortsPiPBlocked()) return;
            AutoACStopActivePiPControllers();   // lỡ đã bật thì tắt ngay
            if ([n.name isEqualToString:UIApplicationDidEnterBackgroundNotification]) {
                // PiP có thể bật trễ sau khi app đã ra nền: kiểm tra lại vài lần trong vài giây đầu
                for (NSNumber *d in @[@0.05, @0.3, @0.8, @1.5, @3.0]) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        if (gPiPResignLatch && [kPrefs boolForKey:kNoShortsPiPKey]) { AutoACSyncShortsPiPFlags(); AutoACStopActivePiPControllers(); }
                    });
                }
            }
        }];
    }
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { gAutoACResigning = NO; gPiPResignLatch = NO; AutoACSyncShortsPiPFlags(); }];
}

// ── Giảm chói video HDR: tắt dải động mở rộng (EDR) trên lớp hiển thị video để màn hình không vượt độ sáng SDR ──
static void AutoACTameHDRLayer(CALayer *layer, int depth) {
    if (!layer || depth > 5) return;
    // KVC thay cho thuộc tính trực tiếp: wantsExtendedDynamicRangeContent chỉ có trong SDK mới (build được cả với SDK cũ)
    if ([layer respondsToSelector:@selector(setWantsExtendedDynamicRangeContent:)] && [[layer valueForKey:@"wantsExtendedDynamicRangeContent"] boolValue])
        [layer setValue:@NO forKey:@"wantsExtendedDynamicRangeContent"];
    SEL pdr = NSSelectorFromString(@"setPreferredDynamicRange:");   // iOS 17+: "standard" = CADynamicRangeStandard
    if ([layer respondsToSelector:pdr]) {
        NSString *cur = [layer valueForKey:@"preferredDynamicRange"];
        if (![cur isKindOfClass:NSString.class] || ![cur isEqualToString:@"standard"]) [layer setValue:@"standard" forKey:@"preferredDynamicRange"];
    }
    for (CALayer *sub in [layer.sublayers copy]) AutoACTameHDRLayer(sub, depth + 1);
}

void AutoACInstallHDRHooks(void) {
    for (NSString *cn in @[@"MLHAMSBDLSampleBufferRenderingView", @"MLAVPlayerLayerView", @"YTPlayerView"]) {
        AutoACHook(cn, @"layoutSubviews", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(id self_) {
                ((void (*)(id, SEL))original)(self_, selector);
                if (![kPrefs boolForKey:kHDRDimKey]) return;
                @try { AutoACTameHDRLayer(((UIView *)self_).layer, 0); } @catch (__unused NSException *e) {}
            };
        });
        AutoACHook(cn, @"didMoveToWindow", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(id self_) {
                ((void (*)(id, SEL))original)(self_, selector);
                if (![kPrefs boolForKey:kHDRDimKey] || !((UIView *)self_).window) return;
                @try { AutoACTameHDRLayer(((UIView *)self_).layer, 0); } @catch (__unused NSException *e) {}
            };
        });
    }
    AutoACTrace("hdr hooks installed");
}
static char kNotchAspectKey, kNotchBaseKey;
static BOOL gNotchUserZoomed = NO;
static __weak UIView *gNotchActivePlayer;
NSMapTable<Class, NSValue *> *gNotchOriginals;

static id AutoACNotchObj(id obj, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    if (!obj || ![obj respondsToSelector:sel] || AutoACReturnKind(obj, sel) != '@') return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel);
}
static BOOL AutoACNotchBool(id obj, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    if (!obj || ![obj respondsToSelector:sel]) return NO;
    char k = AutoACReturnKind(obj, sel);
    return (k == 'B' || k == 'c') && ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel);
}
static BOOL AutoACNotchFramesMatch(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.5 && fabs(a.origin.y - b.origin.y) < 0.5 &&
           fabs(a.size.width - b.size.width) < 0.5 && fabs(a.size.height - b.size.height) < 0.5;
}
static UIView *AutoACNotchPlayerForVideo(UIView *video) {
    UIView *v = video.superview;
    for (int d = 0; v && d < 3; d++, v = v.superview)
        if ([NSStringFromClass(v.class) isEqualToString:@"YTPlayerView"]) return v;
    return nil;
}
static CGRect AutoACNotchFrame(UIView *player, UIView *video, CGRect base) {
    if (!player || ![kPrefs boolForKey:kNotchSafeKey]) return base;
    UIWindow *w = player.window;
    if (!w || gNotchUserZoomed || AutoACNotchBool(player, @"zoomToFill") || !CGAffineTransformIsIdentity(video.transform)) return base;
    CGRect inWindow = [player convertRect:player.bounds toView:nil];
    double aspect = [objc_getAssociatedObject(player, &kNotchAspectKey) doubleValue];
    if (!AutoACNotchFramesMatch(inWindow, w.bounds) || aspect <= 0 || base.size.height <= 0) return base;   // chỉ khi toàn màn hình thật
    UIView *container = video.superview;
    if (!container || !AutoACNotchFramesMatch(base, container.bounds)) return base;   // đang zoom: khung lớn hơn vùng chứa
    UIEdgeInsets safe = player.safeAreaInsets;
    CGFloat side = MAX(safe.left, safe.right);
    if (player.bounds.size.width <= player.bounds.size.height || side <= 0) return base;
    CGFloat width = base.size.width - 2 * side + kNotchSlack;
    CGFloat shown = MIN(base.size.width, aspect * base.size.height);
    if (shown <= width + 0.5) return base;
    return CGRectMake(CGRectGetMidX(base) - width / 2, base.origin.y, width, base.size.height);
}
// Không còn thay setFrame: của lớp video (thay hàm hệ thống kiểu đó đụng vào bước thu phóng của YouTube và gây crash).
// Sau mỗi lần YouTube bố cục xong ta chỉ chỉnh khung một lần, và chỉ khi khung đang đúng là khung gốc hoặc khung ta đặt lần trước.
// YouTube đang thu phóng (khung/biến đổi lạ) thì không đụng vào.
static void AutoACNotchRefit(UIView *player) {
    UIView *video = AutoACNotchObj(player, @"renderingView");
    if (![video isKindOfClass:UIView.class]) return;
    UIView *container = video.superview;
    if (![container isKindOfClass:UIView.class]) return;
    NSValue *lastValue = objc_getAssociatedObject(video, &kNotchBaseKey);
    const BOOL enabled = [kPrefs boolForKey:kNotchSafeKey];
    if (!enabled && !lastValue) return;   // chưa từng chỉnh và đang tắt: không làm gì
    if (!CGAffineTransformIsIdentity(video.transform)) return;   // đang thu phóng bằng biến đổi
    const CGRect base = container.bounds;
    const CGRect current = video.frame;
    const BOOL atBase = AutoACNotchFramesMatch(current, base);
    const BOOL atLast = lastValue != nil && AutoACNotchFramesMatch(current, lastValue.CGRectValue);
    if (!atBase && !atLast) return;   // khung lạ: YouTube đang thu phóng hoặc tự đổi khung
    CGRect target = enabled ? AutoACNotchFrame(player, video, base) : base;
    if (!AutoACNotchFramesMatch(target, current)) {
        video.frame = target;
        gNotchActivePlayer = player;
    }
    if (AutoACNotchFramesMatch(target, base)) objc_setAssociatedObject(video, &kNotchBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else objc_setAssociatedObject(video, &kNotchBaseKey, [NSValue valueWithCGRect:target], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void AutoACNotchStartZoom(void) {
    if (gNotchUserZoomed) return;
    gNotchUserZoomed = YES;
    UIView *p = gNotchActivePlayer;
    if (p) AutoACNotchRefit(p);
}

void AutoACInstallNotchHooks(void) {
    if (UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPhone) return;
    AutoACHook(@"YTPlayerView", @"layoutSubviews", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_) {
            ((void (*)(id, SEL))original)(self_, selector);
            @try { AutoACNotchRefit(self_); } @catch (__unused NSException *e) {}
        };
    });
    AutoACHook(@"YTPlayerView", @"setAspectRatio:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, CGFloat ratio) {
            ((void (*)(id, SEL, CGFloat))original)(self_, selector, ratio);
            NSNumber *prev = objc_getAssociatedObject(self_, &kNotchAspectKey);
            if (!prev || fabs(prev.doubleValue - ratio) > 0.001) gNotchUserZoomed = NO;   // video mới: về cỡ thường
            objc_setAssociatedObject(self_, &kNotchAspectKey, @(ratio), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [(UIView *)self_ setNeedsLayout];
        };
    });
    AutoACHook(@"YTVideoFreeZoomOverlayView", @"didRecognizePinch:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id rec) {
            if ([kPrefs boolForKey:kNotchSafeKey]) AutoACNotchStartZoom();
            ((void (*)(id, SEL, id))original)(self_, selector, rec);
        };
    });
    AutoACHook(@"YTVideoFreeZoomOverlayView", @"showLabelForSnapState:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, NSInteger state) {
            if (state == 0 && gNotchUserZoomed) {   // quay về cỡ gốc
                gNotchUserZoomed = NO;
                UIView *p = gNotchActivePlayer;
                if (p) AutoACNotchRefit(p);
            }
            ((void (*)(id, SEL, NSInteger))original)(self_, selector, state);
        };
    });
    for (NSString *cn in @[@"MLHAMSBDLSampleBufferRenderingView", @"MLAVPlayerLayerView"]) {
        AutoACHook(cn, @"handlePinchBegan", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(id self_) {
                if ([kPrefs boolForKey:kNotchSafeKey]) AutoACNotchStartZoom();
                ((void (*)(id, SEL))original)(self_, selector);
            };
        });
    }
    AutoACTrace("notch hooks installed");
}

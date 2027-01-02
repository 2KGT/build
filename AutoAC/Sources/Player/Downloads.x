#import "AutoAC.h"


#pragma mark - Tải xuống
// Phiên mạng riêng cho mọi yêu cầu của AutoAC (dịch, SponsorBlock, tải xuống): tạm thời, không nhận / gửi cookie, không ghi cache ra đĩa,
// nên không bao giờ dính cookie đăng nhập của YouTube hay để lại dấu vết yêu cầu trong URLCache của app.
 NSURLSession *AutoACPrivateSession(void) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        config.HTTPShouldSetCookies = NO;
        config.HTTPCookieStorage = nil;
        config.URLCache = nil;
        config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        config.TLSMinimumSupportedProtocolVersion = tls_protocol_version_TLSv12;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

#pragma mark - Đăng nhập của app (chỉ để đọc danh sách phát riêng tư)
// Token "Bearer ..." của tài khoản đang đăng nhập trong app. Ba nguồn, ưu tiên theo độ tin cậy giảm dần:
//  1) "mạnh" — header mà CHÍNH APP đã tự ký cho một yêu cầu THẬT của nó tới youtubei.googleapis.com. Đây là header app
//     đang thực sự dùng để duyệt/phát, nên chắc chắn đủ phạm vi quyền. Chỉ quan sát thụ động, AutoAC không tự tạo ra nó.
//  2) "yếu" — token đọc trực tiếp từ accessToken/authToken/oauthToken của bộ đăng nhập khi app tự hỏi nó. Có thể là
//     token cho một dịch vụ Google khác, không đủ quyền gọi youtubei (log 2.1.218 từng thấy "insufficient authentication
//     scopes" với token loại này) — chỉ dùng khi chưa có nguồn (1).
//  3) "dò" — ký thử một yêu cầu rỗng qua bộ đăng nhập cuối cùng thấy được. Chỉ dùng một lần rồi bỏ ngay, không giữ lại.
// Không bao giờ ghi các giá trị này ra log, chỉ gửi tới youtubei.googleapis.com. Dùng xong một lượt tải danh sách là xoá
// khỏi bộ nhớ ngay (AutoACClearAuthHeader) — lần sau bắt buộc lấy lại, không giữ token nằm im lâu dài trong app.
static NSString *gAutoACAuthHeaderStrong = nil;   // nguồn (1)
static NSString *gAutoACAuthHeaderWeak = nil;      // nguồn (2)
static id gAutoACAuthorizer = nil;                 // nguồn (3) — xoá ngay sau một lần dùng, không giữ qua lần gọi sau
static NSString *const kAutoACAuthLock = @"AutoACAuthLock";

static void AutoACNoteAuthToken(id token) {
    if (![token isKindOfClass:NSString.class] || ((NSString *)token).length == 0) return;
    @synchronized (kAutoACAuthLock) { gAutoACAuthHeaderWeak = [@"Bearer " stringByAppendingString:token]; }
}

// Gọi SAU khi app đã tự ký xong một yêu cầu thật của chính nó — chỉ đọc lại header đã ký, không tự tạo ra.
static void AutoACNoteSignedRequest(id request) {
    if (![request isKindOfClass:NSURLRequest.class]) return;
    if (![((NSURLRequest *)request).URL.host isEqualToString:@"youtubei.googleapis.com"]) return;
    NSString *header = [(NSURLRequest *)request valueForHTTPHeaderField:@"Authorization"];
    if (!header.length) return;
    @synchronized (kAutoACAuthLock) { gAutoACAuthHeaderStrong = header; }
}

static void AutoACNoteAuthorizer(id receiver, id request) {
    if (!receiver || ![request isKindOfClass:NSURLRequest.class]) return;
    NSString *host = ((NSURLRequest *)request).URL.host;
    if ([host rangeOfString:@"youtube"].location == NSNotFound) return;
    @synchronized (kAutoACAuthLock) { gAutoACAuthorizer = receiver; }
}

// Gắn vào bộ đăng nhập nội bộ của YouTube. Tên lớp/selector có thể đổi giữa các bản YouTube —
// AutoACHook tự bỏ qua khi không khớp, không văng app.
void AutoACInstallAuthCapture(void) {
    for (NSString *cls in @[@"SSOAuthorization", @"SSOAuthorizationImpl", @"GNPSSOAuthorizationService"]) {
        for (NSString *sel in @[@"accessToken", @"authToken", @"oauthToken"]) {
            AutoACHook(cls, sel, NO, "@16", ^id(IMP original, SEL selector) {
                return ^id(id self_) {
                    id token = original ? ((id (*)(id, SEL))original)(self_, selector) : nil;
                    AutoACNoteAuthToken(token);
                    return token;
                };
            });
        }
    }
    // Đọc lại header THẬT sau khi app tự ký xong một yêu cầu của chính nó — nguồn (1), đáng tin nhất.
    // Không đụng vào khối `handler`: chữ ký thật của nó (bao nhiêu tham số, kiểu gì) không chắc chắn, gọi nhầm chữ ký
    // là lý do khiến bản 2.1.219 bị crash (SEGV ngay trong khối này). Giờ chỉ gọi lại nguyên handler, không bọc.
    AutoACHook(@"SSOAuthorizationImpl", @"authorizeRequest:completionHandler:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id request, id handler) {
            AutoACNoteAuthorizer(self_, request);
            if (original) ((void (*)(id, SEL, id, id))original)(self_, selector, request, handler);
            AutoACNoteSignedRequest(request);   // đọc sau khi gọi xong — chỉ bắt được nếu việc ký diễn ra đồng bộ
        };
    });
    AutoACHook(@"SSOAuthorizationImpl", @"authorizeRequest:callback:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id request, id callback) {
            AutoACNoteAuthorizer(self_, request);
            if (original) ((void (*)(id, SEL, id, id))original)(self_, selector, request, callback);
            AutoACNoteSignedRequest(request);
        };
    });
}

// Trả về header "Bearer ..." theo thứ tự ưu tiên (1) → (2) → (3) ở trên, hoặc nil nếu chưa có gì.
static NSString *AutoACYouTubeAuthHeader(void) {
    NSString *strongHeader, *weakHeader; id authorizer;
    @synchronized (kAutoACAuthLock) { strongHeader = gAutoACAuthHeaderStrong; weakHeader = gAutoACAuthHeaderWeak; authorizer = gAutoACAuthorizer; }
    if (strongHeader.length) return strongHeader;
    if (weakHeader.length) return weakHeader;
    SEL authorize = NSSelectorFromString(@"authorizeRequest:completionHandler:");
    if (authorizer && [authorizer respondsToSelector:authorize]) {
        NSMutableURLRequest *probe = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://youtubei.googleapis.com/youtubei/v1/browse"]];
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        ((void (*)(id, SEL, id, void (^)(id)))objc_msgSend)(authorizer, authorize, probe, ^(id error) { dispatch_semaphore_signal(done); });
        dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)));
        @synchronized (kAutoACAuthLock) { gAutoACAuthorizer = nil; }   // dùng một lần rồi bỏ ngay, không giữ qua lần gọi sau
        NSString *header = [probe valueForHTTPHeaderField:@"Authorization"];
        if (header.length) return header;
    }
    return nil;
}

// Dùng xong một lượt tải danh sách (thành công hay thất bại) là xoá hai header khỏi bộ nhớ — lần sau bắt buộc lấy lại,
// không để token nằm sẵn trong app lâu hơn mức cần thiết.
static void AutoACClearAuthHeader(void) {
    @synchronized (kAutoACAuthLock) { gAutoACAuthHeaderStrong = nil; gAutoACAuthHeaderWeak = nil; }
}

NSData *AutoACHTTP(NSURLRequest *request, NSInteger *status) {
    __block NSData *result = nil;
    __block NSInteger code = 0;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    NSURLSessionDataTask *task = [AutoACPrivateSession() dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            result = data;
            code = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            dispatch_semaphore_signal(done);
        }];
    [task resume];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((request.timeoutInterval > 0 ? request.timeoutInterval + 3 : 90) * NSEC_PER_SEC))) != 0) {
        [task cancel];
    }
    if (status) *status = code;
    return result;
}

static NSDictionary *AutoACAPIContext(NSString *visitor) {
    NSMutableDictionary *client = [@{
        @"clientName": @"VISIONOS", @"clientVersion": @"1.02",
        @"osName": @"visionOS", @"osVersion": @"26.5.23O471",
        @"deviceMake": @"Apple", @"deviceModel": @"RealityDevice17,1",
        @"userAgent": kDownloadUA, @"hl": @"en", @"gl": @"US"} mutableCopy];
    if (visitor.length > 0) client[@"visitorData"] = visitor;
    return @{@"client": client};
}

static NSMutableURLRequest *AutoACAPIRequest(NSString *path, NSDictionary *body, NSString *visitor) {
    NSURL *url = [NSURL URLWithString:[@"https://youtubei.googleapis.com/youtubei/v1/" stringByAppendingString:path]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    request.timeoutInterval = 10;   // mạng yếu: báo lỗi sau ~10 giây thay vì treo «Đang lấy thông tin» cả phút
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:kDownloadUA forHTTPHeaderField:@"User-Agent"];
    if (visitor.length > 0) [request setValue:visitor forHTTPHeaderField:@"X-Goog-Visitor-Id"];
    return request;
}

static NSString *gVisitorCache = nil;
NSString *AutoACFetchVisitor(void) {
    if (gVisitorCache.length) return gVisitorCache;   // dùng lại, bỏ một lượt gọi mạng mỗi lần tải
    for (int attempt = 0; attempt < 2; attempt++) {
        NSData *data = AutoACHTTP(AutoACAPIRequest(@"guide?prettyPrint=false&fields=responseContext.visitorData",
                                                   @{@"context": AutoACAPIContext(nil)}, nil), NULL);
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        id value = [json isKindOfClass:NSDictionary.class] ? json[@"responseContext"][@"visitorData"] : nil;
        if ([value isKindOfClass:NSString.class] && [(NSString *)value length] > 0) { gVisitorCache = value; return value; }
        [NSThread sleepForTimeInterval:0.4];
    }
    return nil;
}

NSDictionary *AutoACFetchPlayer(NSString *videoID, NSString *visitor) {
    NSDictionary *body = @{@"context": AutoACAPIContext(visitor), @"videoId": videoID,
                           @"contentCheckOk": @YES, @"racyCheckOk": @YES};
    NSData *data = AutoACHTTP(AutoACAPIRequest(@"player?prettyPrint=false", body, visitor), NULL);
    if (data.length == 0) data = AutoACHTTP(AutoACAPIRequest(@"player?prettyPrint=false", body, visitor), NULL);   // thử lại một lần
    id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [json isKindOfClass:NSDictionary.class] ? json : nil;
}

// Mỗi độ phân giải giữ một luồng H.264/MP4 tốt nhất (ghép được bằng AVFoundation, không cần FFmpeg)
static NSArray<NSDictionary *> *AutoACVideoChoices(NSDictionary *streaming) {
    NSMutableDictionary<NSNumber *, NSDictionary *> *best = [NSMutableDictionary dictionary];
    for (NSDictionary *f in streaming[@"adaptiveFormats"]) {
        NSString *mime = f[@"mimeType"];
        if (![mime hasPrefix:@"video/mp4"] || ![mime containsString:@"avc1"] || ![f[@"url"] isKindOfClass:NSString.class]) continue;
        NSNumber *height = @([f[@"height"] integerValue]);
        if (height.integerValue <= 0) continue;
        NSDictionary *current = best[height];
        if (!current || [f[@"bitrate"] longLongValue] > [current[@"bitrate"] longLongValue]) best[height] = f;
    }
    NSArray *keys = [best.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        return [b compare:a];
    }];
    NSMutableArray *out = [NSMutableArray array];
    for (NSNumber *k in keys) [out addObject:best[k]];
    return out;
}

// videos đã sắp theo chiều cao giảm dần (xem AutoACVideoChoices); trả về lựa chọn gần target nhất,
// ưu tiên mức cao nhất không vượt quá target, nếu target cao hơn mọi lựa chọn thì lấy cao nhất sẵn có
static NSDictionary *AutoACPickVideoByHeight(NSArray<NSDictionary *> *videos, NSInteger target) {
    if (videos.count == 0) return nil;
    if (target <= 0) return videos.firstObject;
    for (NSDictionary *f in videos) if ([f[@"height"] integerValue] <= target) return f;
    return videos.lastObject;   // target thấp hơn cả mức thấp nhất sẵn có
}

static NSDictionary *AutoACBestAudio(NSDictionary *streaming) {
    NSDictionary *best = nil;
    for (NSDictionary *f in streaming[@"adaptiveFormats"]) {
        if (![f[@"mimeType"] hasPrefix:@"audio/mp4"] || ![f[@"url"] isKindOfClass:NSString.class]) continue;
        if (!best || [f[@"bitrate"] longLongValue] > [best[@"bitrate"] longLongValue]) best = f;
    }
    return best;
}

// Mọi luồng âm thanh M4A, cao → thấp (bit rate, rồi tần số lấy mẫu)
static NSArray<NSDictionary *> *AutoACAudioChoices(NSDictionary *streaming) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *f in streaming[@"adaptiveFormats"]) {
        if (![f[@"mimeType"] hasPrefix:@"audio/mp4"] || ![f[@"url"] isKindOfClass:NSString.class]) continue;
        [out addObject:f];
    }
    // Bỏ bản chuẩn hoá âm lượng (DRC) và các dòng trùng thông số (cùng bitrate / tần số / dung lượng: chỉ khác thẻ ngôn ngữ ẩn) — trước đây mỗi mức hiện hai lần
    NSMutableArray *uniq = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *f in out) {
        if ([f[@"isDrc"] boolValue] || [f[@"url"] containsString:@"xtags=drc"] || [f[@"xtags"] containsString:@"drc"]) continue;
        NSString *key = [NSString stringWithFormat:@"%@|%@|%@", f[@"bitrate"], f[@"audioSampleRate"], f[@"contentLength"]];
        if ([seen containsObject:key]) continue;
        [seen addObject:key];
        [uniq addObject:f];
    }
    if (uniq.count) out = uniq;
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        long long x = [a[@"bitrate"] longLongValue], y = [b[@"bitrate"] longLongValue];
        if (x != y) return x < y ? NSOrderedDescending : NSOrderedAscending;
        return [b[@"audioSampleRate"] longLongValue] > [a[@"audioSampleRate"] longLongValue] ? NSOrderedDescending : NSOrderedAscending;
    }];
    return out;
}
// Tên chất lượng âm thanh theo bitrate (kiểu app nghe nhạc)
static NSString *AutoACAudioTier(NSDictionary *f) {   // tên mức kiểu ứng dụng nghe nhạc: Low / Normal / High / Very High / Lossless / Hi-Res
    long long kb = [f[@"bitrate"] longLongValue] / 1000;
    NSString *codec = [f[@"mimeType"] lowercaseString];
    if ([codec containsString:@"alac"] || [codec containsString:@"flac"]) return @"Lossless";
    if ([f[@"audioSampleRate"] longLongValue] >= 88200 || kb >= 320) return @"Hi-Res";
    if (kb >= 224) return @"Very High";
    if (kb >= 128) return @"High";
    if (kb >= 64) return @"Normal";
    return @"Low";
}
static NSString *AutoACSizeText(long long bytes) {
    if (bytes <= 0) return @"?";
    double kb = bytes / 1024.0;
    if (kb < 1024) return [NSString stringWithFormat:@"%.0f KB", kb];
    double mb = kb / 1024.0;
    if (mb < 1024) return [NSString stringWithFormat:@"%.1f MB", mb];
    return [NSString stringWithFormat:@"%.2f GB", mb / 1024.0];
}
// Mã chất lượng video theo chiều cao
static NSString *AutoACVideoTier(NSInteger h) {
    if (h <= 144) return @"LOWEST";
    if (h <= 240) return @"LOW";
    if (h <= 480) return @"SD";
    if (h <= 720) return @"HD";
    if (h <= 1080) return @"Full HD";
    if (h <= 1440) return @"2K";
    if (h <= 2160) return @"4K";
    return @"8K";
}
static NSString *gDLCustomName;   // tên tệp người dùng tự đặt trong bảng tải (dùng một lần cho video hiện tại)
static BOOL gDLNameFromEdit;
static void AutoACArmNameEdit(void) {   // bật khung tên chạm sửa được cho bảng kế tiếp
    gSheetBoxMessage = YES;
    gSheetNameEdit = ^(NSString *n) { gDLCustomName = n.length ? [n copy] : nil; };
}
static BOOL AutoACDownloadURL(NSURL *source, int64_t total, NSURL *dest, void (^progress)(int64_t bytes)) {
    NSFileManager *fm = NSFileManager.defaultManager;
    // Tải tiếp: tệp dở từ lần trước (thoát / đóng app / mất mạng) được giữ nguyên và nối tiếp từ đúng vị trí đã tải
    int64_t have = (int64_t)[[fm attributesOfItemAtPath:dest.path error:nil] fileSize];
    int64_t offset = 0;
    if (have > 0 && total > 0 && have <= total) offset = have;
    else if (have > 0) [fm removeItemAtURL:dest error:nil];   // không biết kích thước hoặc tệp lớn hơn dự kiến: tải lại từ đầu cho chắc
    if (total > 0 && offset >= total) { if (progress) progress(offset); return YES; }   // đã đủ byte
    if (offset == 0) [fm createFileAtPath:dest.path contents:nil attributes:nil];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:dest.path];
    if (!handle) return NO;
    [handle seekToEndOfFile];
    if (offset > 0 && progress) progress(offset);
    const int64_t chunk = 6 * 1024 * 1024;
    BOOL finished = NO;
    while (!finished) {
        while (gDLPaused && !gDLCancelled) [NSThread sleepForTimeInterval:0.3];   // tạm dừng giữa các đoạn
        if (gDLCancelled) { [handle closeFile]; return NO; }
        int64_t end = total > 0 ? MIN(offset + chunk, total) - 1 : offset + chunk - 1;
        NSData *data = nil;
        for (int attempt = 0; attempt < 4 && !data; attempt++) {
            if (attempt > 0) [NSThread sleepForTimeInterval:0.6 * attempt];
            // Lần chẵn: đoạn yêu cầu bằng header Range; lần lẻ: bằng tham số &range= trên URL (kiểu YouTube tự dùng).
            // Máy chủ video hay từ chối (403) một trong hai tuỳ loại URL, nên thử cả hai
            NSURL *reqURL = source;
            if (attempt % 2 == 1) {
                NSString *abs = source.absoluteString;
                if ([abs rangeOfString:@"range="].location == NSNotFound)
                    reqURL = [NSURL URLWithString:[abs stringByAppendingFormat:@"&range=%lld-%lld", offset, end]] ?: source;
            }
            NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:reqURL];
            if (attempt % 2 == 0) [request setValue:[NSString stringWithFormat:@"bytes=%lld-%lld", offset, end] forHTTPHeaderField:@"Range"];
            [request setValue:kDownloadUA forHTTPHeaderField:@"User-Agent"];
            request.timeoutInterval = 45;
            NSInteger status = 0;
            NSData *d = AutoACHTTP(request, &status);
            if ((status == 206 || status == 200) && d.length > 0) data = d;
            else AutoACLog(@"tải", @"đoạn %lld-%lld lần %d: HTTP %ld · %lu byte · host %@", offset, end, attempt, (long)status, (unsigned long)d.length, source.host);
        }
        if (!data) { [handle closeFile]; return NO; }
        @try { [handle writeData:data]; }
        @catch (__unused NSException *e) { [handle closeFile]; return NO; }   // đầy bộ nhớ máy / lỗi ghi: dừng tải thay vì sập app
        offset += (int64_t)data.length;
        if (progress) progress(offset);
        finished = total > 0 ? offset >= total : (int64_t)data.length < chunk;
    }
    [handle closeFile];
    return YES;
}

static NSString *AutoACSafeFileName(NSString *name) {
    NSMutableString *s = [NSMutableString string];
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\n\r\t"];
    for (NSUInteger i = 0; i < name.length; i++) {
        unichar c = [name characterAtIndex:i];
        [s appendString:[bad characterIsMember:c] ? @" " : [NSString stringWithCharacters:&c length:1]];
    }
    NSString *trim = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (trim.length > 80) trim = [trim substringToIndex:80];
    return trim.length > 0 ? trim : @"YouTube";
}


static void AutoACReleaseDir(NSString *dir) {   // xoá đúng thư mục của lần tải này (lần tải kế tiếp có thể đã đổi gHeldDir)
    if ([gHeldDir isEqualToString:dir]) gHeldDir = nil;
    if (dir.length == 0) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [NSFileManager.defaultManager removeItemAtPath:dir error:nil];
    });
}

static void AutoACShareFile(NSURL *file, NSString *dir) {
    UIViewController *top = AutoACTopViewController();
    if (!top || !file) { AutoACReleaseDir(dir); return; }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file]
                                                                        applicationActivities:nil];
    // Chia sẻ xong (lưu, gửi hay đóng bảng) thì xoá bản tạm
    share.completionWithItemsHandler = ^(UIActivityType type, BOOL completed, NSArray *items, NSError *err) {
        AutoACReleaseDir(dir);
    };
    share.popoverPresentationController.sourceView = top.view;
    share.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMaxY(top.view.bounds) - 1, 1, 1);
    [top presentViewController:share animated:YES completion:nil];
}
// Xin quyền "chỉ thêm vào Ảnh" rồi chạy `change`; `done` luôn được gọi trên main queue
 void AutoACPhotosAdd(void (^change)(void), void (^done)(BOOL ok)) {
    void (^run)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
        if (status != PHAuthorizationStatusAuthorized && status != PHAuthorizationStatusLimited) {
            dispatch_async(dispatch_get_main_queue(), ^{ done(NO); });
            return;
        }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:change
            completionHandler:^(BOOL success, NSError *error) {
                dispatch_async(dispatch_get_main_queue(), ^{ done(success); });
            }];
    };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:run];
}

// ── Tải cả danh sách phát: video của một đợt không mở bảng chia sẻ từng cái. Video lưu thẳng vào Ảnh; âm thanh (hoặc video không lưu được
// vào Ảnh) gom vào một thư mục và mở MỘT bảng chia sẻ khi cả đợt xong ──
static NSDictionary *gDLCurrentJob = nil;                // lượt tải đang chạy, cùng dạng với gDLQueueMeta: {id, audio, photos, tries}
NSMutableDictionary<NSString *, NSString *> *gDLBatchTitles = nil;   // mã video → tên, để hàng đợi hiện tên thay vì mã
static NSMutableSet<NSString *> *gDLBatchIDs = nil;        // video đang chờ / đang tải thuộc đợt tải danh sách phát
static NSMutableArray<NSURL *> *gDLBatchFiles = nil;       // tệp đã tải xong của đợt, chờ chia sẻ
static NSInteger gDLBatchTargetHeight = -1;                // chất lượng video đã chọn cho video đầu của đợt, áp cho các video sau trong cùng đợt (-1: chưa chọn / hỏi như bình thường)
NSInteger gDLBatchDone = 0, gDLBatchFail = 0, gDLBatchTotal = 0;
static BOOL AutoACDownloadQueueEmpty(void);

static BOOL AutoACBatchHas(NSString *jobID) { return jobID.length > 0 && [gDLBatchIDs containsObject:jobID]; }

static NSURL *AutoACBatchFolder(void) {   // tên không chứa "AutoAC-" và nằm ngoài Caches nên bộ dọn cache không đụng tới
    NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *dir = [docs URLByAppendingPathComponent:@"PlaylistDownloads" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static void AutoACBatchShareAll(void) {
    NSArray<NSURL *> *files = [gDLBatchFiles copy];
    [gDLBatchFiles removeAllObjects];
    NSInteger done = gDLBatchDone, fail = gDLBatchFail;
    gDLBatchDone = 0; gDLBatchFail = 0; gDLBatchTotal = 0;
    AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor,
                  [NSString stringWithFormat:AutoACT(@"Đã xong %ld video"), (long)done],
                  fail > 0 ? [NSString stringWithFormat:AutoACT(@"%ld video lỗi"), (long)fail] : @"", 3.2);
    if (files.count == 0) return;
    UIViewController *top = AutoACTopViewController();
    if (!top) return;   // tệp vẫn nằm trong thư mục, được dọn ở đợt sau
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:files applicationActivities:nil];
    share.completionWithItemsHandler = ^(UIActivityType type, BOOL completed, NSArray *items, NSError *err) {
        for (NSURL *f in files) [NSFileManager.defaultManager removeItemAtURL:f error:nil];
    };
    share.popoverPresentationController.sourceView = top.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMaxY(top.view.bounds) - 1, 1, 1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [top presentViewController:share animated:YES completion:nil];
    });
}

// Gọi sau mỗi video của đợt xong hoặc lỗi: hết video chờ và hàng đợi trống thì kết thúc đợt
static void AutoACBatchFinish(void) {
    if (gDLBatchTotal == 0 || gDLBatchIDs.count > 0 || !AutoACDownloadQueueEmpty()) return;
    AutoACBatchShareAll();
}

static void AutoACBatchItemFailed(NSString *jobID) {
    if (!AutoACBatchHas(jobID)) return;
    [gDLBatchIDs removeObject:jobID];
    gDLBatchFail++;
    AutoACBatchFinish();
}

// Nhận tệp của video thuộc đợt: chuyển vào thư mục gom. Trả YES nếu đã xử lý (không mở bảng chia sẻ riêng)
static BOOL AutoACBatchCollect(NSString *jobID, NSURL *file, NSString *dir) {
    if (!AutoACBatchHas(jobID)) return NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *folder = AutoACBatchFolder();
    NSString *base = file.lastPathComponent.stringByDeletingPathExtension, *ext = file.pathExtension;
    NSURL *dest = [folder URLByAppendingPathComponent:file.lastPathComponent];
    for (NSUInteger n = 2; [fm fileExistsAtPath:dest.path] && n < 500; n++)
        dest = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"%@ (%lu).%@", base, (unsigned long)n, ext]];
    [gDLBatchIDs removeObject:jobID];
    if ([fm moveItemAtURL:file toURL:dest error:nil]) { [gDLBatchFiles addObject:dest]; gDLBatchDone++; }
    else gDLBatchFail++;
    AutoACReleaseDir(dir);
    AutoACShowHub(@"arrow.down.circle.fill", UIColor.systemBlueColor,
                  [NSString stringWithFormat:AutoACT(@"Đã tải %ld/%ld"), (long)(gDLBatchDone + gDLBatchFail), (long)gDLBatchTotal], @"", 1.4);
    AutoACBatchFinish();
    return YES;
}

static void AutoACDownloadFinishedOne(NSURL *file, NSString *error) {
    dispatch_async(dispatch_get_main_queue(), ^{
        gDownloading = NO;
        NSString *jobID = [gDLCurrentJob[@"id"] isKindOfClass:NSString.class] ? gDLCurrentJob[@"id"] : nil;   // video vừa xong (nếu thuộc đợt danh sách phát)
        NSString *myDir = gHeldDir;
        gDLPaused = NO;
        BOOL wasCancelled = gDLCancelled;
        gDLCancelled = NO;
        BOOL toPhotos = gToPhotos;
        gToPhotos = NO;
        if (wasCancelled) {
            AutoACShowHub(@"xmark.circle.fill", UIColor.systemGrayColor, AutoACT(@"Đã huỷ tải"), @"", 1.8);
            AutoACReleaseDir(myDir);
            AutoACBatchItemFailed(jobID);
            return;
        }
        if (!file) {
            AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemRedColor,
                          error ?: AutoACT(@"Tải không thành công"), @"", 3.0);
            if ([gHeldDir isEqualToString:myDir]) gHeldDir = nil;   // tải lỗi / bị ngắt: GIỮ phần đã tải dở để lần sau tải tiếp (chỉ xoá khi người dùng huỷ)
            AutoACBatchItemFailed(jobID);
            return;
        }
        if (toPhotos && [file.pathExtension.lowercaseString isEqualToString:@"mp4"]) {
            AutoACPhotosAdd(^{ [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:file]; },
                            ^(BOOL ok) {
                if (ok) {
                    AutoACReleaseDir(myDir);   // đã có bản trong Ảnh: xoá bản tạm
                    if (AutoACBatchHas(jobID)) {   // video của đợt: chỉ báo tiến độ, không báo từng video
                        [gDLBatchIDs removeObject:jobID];
                        gDLBatchDone++;
                        AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor,
                                      [NSString stringWithFormat:AutoACT(@"Đã tải %ld/%ld"), (long)(gDLBatchDone + gDLBatchFail), (long)gDLBatchTotal], AutoACT(@"Đã lưu vào Ảnh"), 1.6);
                        AutoACBatchFinish();
                    } else {
                        AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã lưu vào Ảnh"), @"", 2.0);
                    }
                } else if (!AutoACBatchCollect(jobID, file, myDir)) {   // không lưu được vào Ảnh: video của đợt thì gom lại chia sẻ một lần
                    AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor,
                                  AutoACT(@"Không lưu được vào Ảnh"), AutoACT(@"Mở chia sẻ"), 2.6);
                    AutoACShareFile(file, myDir);
                }
            });
            return;
        }
        if (AutoACBatchCollect(jobID, file, myDir)) return;   // video / âm thanh của đợt danh sách phát: gom lại, chia sẻ một lần khi xong cả đợt
        AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đã tải xong"), @"", 1.8);
        if (![kPrefs boolForKey:kShareAfterKey]) { if ([gHeldDir isEqualToString:myDir]) gHeldDir = nil; return; }   // không mở chia sẻ: thả khoá, bộ dọn sẽ xử lý tệp tạm
        AutoACShareFile(file, myDir);
    });
}

// Hàng đợi tải: bấm tải khi đang có video được tải thì xếp hàng, tải lần lượt từng video
NSMutableArray<void (^)(void)> *gDLQueue = nil;
NSMutableArray<NSString *> *gDLQueueIDs = nil;   // ID video của từng mục đang chờ (hiện ở trang Thông tin)
static NSMutableArray<NSDictionary *> *gDLQueueMeta = nil;   // {id, audio, photos, tries} song song với gDLQueue, để lưu lại
static NSInteger gDLResumeTries = 0;                     // số lần đã tự tiếp tục của lượt sắp bắt đầu (chống lặp vô hạn nếu tải làm app thoát)

// Lưu lượt tải đang chạy và hàng đợi để mở lại app thì tiếp tục (bị thoát giữa chừng không mất)
static BOOL AutoACDownloadQueueEmpty(void) { return gDLQueue.count == 0; }

BOOL AutoACDownloadBusy(void) {
    if (gDownloading || gDLQueue.count > 0 || gHeldDir.length > 0) return YES;
    return [[kPrefs arrayForKey:kDLPendingKey] count] > 0;   // còn lượt tải dở sẽ tự tiếp tục khi mở lại app
}

static void AutoACPersistDownloads(void) {
    NSMutableArray *list = [NSMutableArray array];
    if (gDLCurrentJob) [list addObject:gDLCurrentJob];
    if (gDLQueueMeta.count) [list addObjectsFromArray:gDLQueueMeta];
    if (list.count) [kPrefs setObject:list forKey:kDLPendingKey]; else [kPrefs removeObjectForKey:kDLPendingKey];
}

// Mã video đang tải hiện tại (nil nếu không có lượt nào đang chạy)
NSString *AutoACCurrentDownloadVideoID(void) {
    NSString *vid = gDLCurrentJob[@"id"];
    return [vid isKindOfClass:NSString.class] ? vid : nil;
}

// Huỷ toàn bộ: lượt đang tải + mọi mục trong hàng chờ (kể cả của đợt tải cả danh sách phát) + lượt dở đã lưu để mở lại app không tự tiếp tục
void AutoACCancelAllDownloads(void) {
    NSUInteger queued = gDLQueueIDs.count;
    gDLCancelled = YES; gDLPaused = NO;   // huỷ lượt đang chạy: vòng lặp tải (polling gDLCancelled) tự thoát ở nhịp kế tiếp
    [gDLQueue removeAllObjects];
    [gDLQueueIDs removeAllObjects];
    [gDLQueueMeta removeAllObjects];
    [gDLBatchIDs removeAllObjects];
    [gDLBatchFiles removeAllObjects];
    [gDLBatchTitles removeAllObjects];
    gDLBatchDone = 0; gDLBatchFail = 0; gDLBatchTotal = 0; gDLBatchTargetHeight = -1;
    gDLResumeTries = 0;
    gDLCurrentJob = nil;
    [kPrefs removeObjectForKey:kDLPendingKey];   // không tự tiếp tục lượt dở khi mở lại app
    [NSFileManager.defaultManager removeItemAtURL:AutoACBatchFolder() error:nil];
    AutoACShowHub(@"xmark.circle.fill", UIColor.systemGrayColor, AutoACT(@"Đã huỷ toàn bộ"),
                  queued > 0 ? [NSString stringWithFormat:AutoACT(@"Đã bỏ %lu mục trong hàng chờ"), (unsigned long)queued] : @"", 2.2);
}

static void AutoACDownloadFinished(NSURL *file, NSString *error) {
    AutoACDownloadFinishedOne(file, error);
    dispatch_async(dispatch_get_main_queue(), ^{ gDLCurrentJob = nil; AutoACPersistDownloads(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gDownloading || gDLQueue.count == 0) return;
        void (^next)(void) = gDLQueue.firstObject;
        [gDLQueue removeObjectAtIndex:0];
        if (gDLQueueIDs.count) [gDLQueueIDs removeObjectAtIndex:0];
        if (gDLQueueMeta.count) [gDLQueueMeta removeObjectAtIndex:0];
        next();
    });
}

static void AutoACMux(NSURL *video, NSURL *audio, NSURL *output) {
    AVURLAsset *va = [AVURLAsset URLAssetWithURL:video options:nil];
    AVURLAsset *aa = [AVURLAsset URLAssetWithURL:audio options:nil];
    AVAssetTrack *vt = [va tracksWithMediaType:AVMediaTypeVideo].firstObject;
    AVAssetTrack *at = [aa tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!vt || !at) { AutoACDownloadFinished(nil, AutoACT(@"Không ghép được video và âm thanh")); return; }
    CMTime duration = CMTimeMinimum(va.duration, aa.duration);
    AVMutableComposition *composition = [AVMutableComposition composition];
    AVMutableCompositionTrack *ct = [composition addMutableTrackWithMediaType:AVMediaTypeVideo
                                                             preferredTrackID:kCMPersistentTrackID_Invalid];
    AVMutableCompositionTrack *cat = [composition addMutableTrackWithMediaType:AVMediaTypeAudio
                                                              preferredTrackID:kCMPersistentTrackID_Invalid];
    NSError *error = nil;
    [ct insertTimeRange:CMTimeRangeMake(kCMTimeZero, duration) ofTrack:vt atTime:kCMTimeZero error:&error];
    [cat insertTimeRange:CMTimeRangeMake(kCMTimeZero, duration) ofTrack:at atTime:kCMTimeZero error:&error];
    ct.preferredTransform = vt.preferredTransform;
    // Ghép giữ nguyên luồng (nhanh, không mất chất lượng); nếu thất bại thì thử lại với preset chất lượng cao nhất
    __block void (^attempt)(NSString *, BOOL) = nil;
    attempt = ^(NSString *preset, BOOL last) {
        AVAssetExportSession *export = [[AVAssetExportSession alloc] initWithAsset:composition presetName:preset];
        [NSFileManager.defaultManager removeItemAtURL:output error:nil];
        export.outputURL = output;
        export.outputFileType = AVFileTypeMPEG4;
        export.shouldOptimizeForNetworkUse = YES;
        [export exportAsynchronouslyWithCompletionHandler:^{
            BOOL ok = export.status == AVAssetExportSessionStatusCompleted;
            if (!ok && !last) { attempt(AVAssetExportPresetHighestQuality, YES); return; }
            attempt = nil;
            [NSFileManager.defaultManager removeItemAtURL:video error:nil];
            [NSFileManager.defaultManager removeItemAtURL:audio error:nil];
            AutoACDownloadFinished(ok ? output : nil, ok ? nil : AutoACT(@"Ghép video và âm thanh thất bại"));
        }];
    };
    attempt(AVAssetExportPresetPassthrough, NO);
}

static void AutoACProgressHub(double fraction, NSString *label) {
    static NSInteger lastStep = -1;
    gDLFraction = fraction;
    gDLLabel = label;
    NSInteger step = (NSInteger)(fraction * 10);
    if (step == lastStep) return;
    lastStep = step;
    dispatch_async(dispatch_get_main_queue(), ^{
        AutoACShowHub(@"arrow.down.circle.fill", UIColor.systemBlueColor,
                      [NSString stringWithFormat:@"%@ %ld%%", label, (long)MIN(100, step * 10)], @"", 60);
    });
}

// Tải theo lựa chọn: video (kèm âm thanh ghép) hoặc chỉ âm thanh
static void AutoACRunDownload(NSDictionary *video, NSDictionary *audio, NSString *title) {
    gDLPaused = NO; gDLCancelled = NO; gDLFraction = 0;
    gDLName = title;
    gDLLabel = video ? AutoACT(@"Đang tải video") : AutoACT(@"Đang tải âm thanh");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        // Thư mục cố định theo video (trong Application Support, không phải tmp/Caches) để tải tiếp được sau khi thoát app và không bị bộ dọn xoá
        NSString *jobID = [gDLCurrentJob[@"id"] isKindOfClass:NSString.class] ? gDLCurrentJob[@"id"] : NSUUID.UUID.UUIDString;
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *dir = [[support URLByAppendingPathComponent:@"AutoACPartial" isDirectory:YES]
                      URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@", AutoACSafeFileName(jobID), video ? @"v" : @"a"] isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
        gHeldDir = dir.path;   // giữ thư mục này khỏi bị dọn cho tới khi tải xong và dùng xong
        NSString *name = AutoACSafeFileName(title);
        int64_t vTotal = video ? [video[@"contentLength"] longLongValue] : 0;
        int64_t aTotal = audio ? [audio[@"contentLength"] longLongValue] : 0;
        __block int64_t vBytes = 0, aBytes = 0;
        double sum = (double)MAX(vTotal + aTotal, 1);
        NSString *label = video ? AutoACT(@"Đang tải video") : AutoACT(@"Đang tải âm thanh");

        NSURL *videoFile = video ? [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"video-%@.mp4", video[@"itag"] ?: @"0"]] : nil;   // theo itag: đổi độ phân giải thì không nối nhầm tệp
        NSURL *audioFile = audio ? [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"audio-%@.m4a", audio[@"itag"] ?: @"0"]] : nil;
        if (video && !AutoACDownloadURL([NSURL URLWithString:video[@"url"]], vTotal, videoFile, ^(int64_t b) {
                vBytes = b; AutoACProgressHub((vBytes + aBytes) / sum, label); })) {
            AutoACDownloadFinished(gDLCancelled ? videoFile : nil, AutoACT(@"Không tải được video")); return;
        }
        if (audio && !AutoACDownloadURL([NSURL URLWithString:audio[@"url"]], aTotal, audioFile, ^(int64_t b) {
                aBytes = b; AutoACProgressHub((vBytes + aBytes) / sum, label); })) {
            AutoACDownloadFinished(gDLCancelled ? audioFile : nil, AutoACT(@"Không tải được âm thanh")); return;
        }
        if (video && audio) {
            dispatch_async(dispatch_get_main_queue(), ^{
                gDLLabel = AutoACT(@"Đang ghép tệp"); gDLFraction = 1;
                AutoACShowHub(@"film.stack", UIColor.systemOrangeColor, AutoACT(@"Đang ghép tệp"), @"", 60);
            });
            AutoACMux(videoFile, audioFile, [dir URLByAppendingPathComponent:[name stringByAppendingString:@".mp4"]]);
        } else if (video) {
            NSURL *out = [dir URLByAppendingPathComponent:[name stringByAppendingString:@".mp4"]];
            [NSFileManager.defaultManager moveItemAtURL:videoFile toURL:out error:nil];
            AutoACDownloadFinished(out, nil);
        } else {
            NSURL *out = [dir URLByAppendingPathComponent:[name stringByAppendingString:@".m4a"]];
            [NSFileManager.defaultManager moveItemAtURL:audioFile toURL:out error:nil];
            AutoACDownloadFinished(out, nil);
        }
    });
}

static void AutoACBeginDownloadID(NSString *videoID, BOOL audioOnly);
static void AutoACBeginDownload(BOOL audioOnly) {
    NSString *videoID = AutoACCurrentVideoID();
    if (videoID.length == 0) {
        AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.4);
        return;
    }
    if (gDownloading) {
        if (!gDLQueue) gDLQueue = [NSMutableArray array];
        if (!gDLQueueIDs) gDLQueueIDs = [NSMutableArray array];
        if (!gDLQueueMeta) gDLQueueMeta = [NSMutableArray array];
        [gDLQueueIDs addObject:videoID];
        BOOL photos = gToPhotos;
        [gDLQueueMeta addObject:@{@"id": videoID, @"audio": @(audioOnly), @"photos": @(photos), @"tries": @0}];
        [gDLQueue addObject:^{ gToPhotos = photos; AutoACBeginDownloadID(videoID, audioOnly); }];
        AutoACPersistDownloads();
        AutoACShowHub(@"text.badge.plus", UIColor.systemOrangeColor, AutoACT(@"Đã thêm vào hàng đợi tải"),
                      [NSString stringWithFormat:@"%lu", (unsigned long)gDLQueue.count], 2.2);
        return;
    }
    AutoACBeginDownloadID(videoID, audioOnly);
}

static void AutoACBeginDownloadID(NSString *videoID, BOOL audioOnly) {
    gDownloading = YES;
    BOOL resumed = gDLResumeTries > 0;   // tiếp tục lượt dở khi mở lại app: không hỏi chất lượng, lấy mức cao nhất
    gDLCurrentJob = @{@"id": videoID, @"audio": @(audioOnly), @"photos": @(gToPhotos), @"tries": @(gDLResumeTries)};
    gDLResumeTries = 0;
    AutoACPersistDownloads();
    gDLPaused = NO; gDLCancelled = NO; gDLFraction = 0; gDLLabel = AutoACT(@"Đang chuẩn bị");
    AutoACShowHub(@"magnifyingglass", UIColor.systemBlueColor, AutoACT(@"Đang lấy thông tin"), @"", 60);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *json = AutoACFetchPlayer(videoID, AutoACFetchVisitor());
        NSDictionary *streaming = json[@"streamingData"];
        NSString *title = json[@"videoDetails"][@"title"] ?: videoID;
        if (gDLCustomName.length && !AutoACBatchHas(videoID)) title = [gDLCustomName copy];
        NSString *origTitle = json[@"videoDetails"][@"title"] ?: videoID;
        NSDictionary *audio = AutoACBestAudio(streaming);
        NSArray<NSDictionary *> *videos = AutoACVideoChoices(streaming);

        if (![streaming isKindOfClass:NSDictionary.class] || (audioOnly ? !audio : (videos.count == 0 || !audio))) {
            NSString *reason = json[@"playabilityStatus"][@"reason"];
            AutoACDownloadFinished(nil, reason.length ? reason : (json ? AutoACT(@"Video này không hỗ trợ tải") : AutoACT(@"Mạng yếu, không lấy được thông tin")));
            return;
        }
        if (audioOnly) {
            NSArray<NSDictionary *> *choices = AutoACAudioChoices(streaming);
            if (choices.count < 2 || resumed || ![kPrefs boolForKey:kAskQualityKey] || AutoACBatchHas(videoID)) { NSString *fn = gDLCustomName.length ? gDLCustomName : origTitle; gDLCustomName = nil; AutoACRunDownload(nil, audio, fn); return; }
            NSMutableArray<NSString *> *names = [NSMutableArray array];
            for (NSDictionary *f in choices) {   // gọn như video: «Cao 244k • 1.8 GB»
                [names addObject:[NSString stringWithFormat:@"%@ %ldk • %@", AutoACAudioTier(f), (long)([f[@"bitrate"] longLongValue] / 1000), AutoACSizeText([f[@"contentLength"] longLongValue])]];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                NSDictionary *savedJob = gDLCurrentJob;
                gDownloading = NO; gDLCurrentJob = nil; AutoACPersistDownloads();   // chưa chọn thì chưa là lượt tải dở: huỷ bảng sẽ không bị tự tiếp tục
                AutoACShowHub(@"checkmark", UIColor.systemBlueColor, AutoACT(@"Chọn chất lượng"), @"", 1.0);
                gSheetBackHandler = ^{ AutoACReopenDownloadMenu(); };
                AutoACArmNameEdit();
                AutoACPresentSheet(AutoACT(@"Chọn chất lượng âm thanh"), title, names, ^(NSInteger i) {
                    gDownloading = YES; gDLCurrentJob = savedJob; AutoACPersistDownloads();
                    NSString *finalName = gDLCustomName.length ? gDLCustomName : origTitle; gDLCustomName = nil;
                    AutoACRunDownload(nil, choices[i], finalName);
                });
            });
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL batch = AutoACBatchHas(videoID);
            // Trong một đợt tải danh sách phát: hỏi chất lượng MỘT LẦN cho video đầu, các video sau tự áp cùng mức
            // (độ cao gần nhất có sẵn), thay vì hỏi từng video hoặc luôn luôn lấy cao nhất không hỏi gì.
            if (batch && gDLBatchTargetHeight >= 0) {
                NSString *fn = gDLCustomName.length ? gDLCustomName : origTitle; gDLCustomName = nil;
                AutoACRunDownload(AutoACPickVideoByHeight(videos, gDLBatchTargetHeight), audio, fn);
                return;
            }
            if (resumed || ![kPrefs boolForKey:kAskQualityKey] || (batch && videos.count < 2)) {
                NSString *fn = gDLCustomName.length ? gDLCustomName : origTitle; gDLCustomName = nil;
                if (batch) gDLBatchTargetHeight = 0;   // không hỏi được (ví dụ chỉ 1 mức sẵn có): các video sau cũng lấy cao nhất, không hỏi lại
                AutoACRunDownload(videos.firstObject, audio, fn);
                return;
            }
            NSMutableArray<NSString *> *names = [NSMutableArray array];
            for (NSDictionary *f in videos) {
                NSInteger h = [f[@"height"] integerValue];
                [names addObject:[NSString stringWithFormat:@"%@ %ldp • %@", AutoACVideoTier(h), (long)h, AutoACSizeText([f[@"contentLength"] longLongValue])]];
            }
            NSDictionary *savedJob = gDLCurrentJob;
            gDownloading = NO; gDLCurrentJob = nil; AutoACPersistDownloads();
            AutoACShowHub(@"checkmark", UIColor.systemBlueColor, AutoACT(@"Chọn chất lượng"), @"", 1.0);
            gSheetBackHandler = ^{ AutoACReopenDownloadMenu(); };
            AutoACArmNameEdit();
            AutoACPresentSheet(batch ? AutoACT(@"Chất lượng video — áp cho cả danh sách phát") : AutoACT(@"Chất lượng video"), title, names, ^(NSInteger i) {
                gDownloading = YES; gDLCurrentJob = savedJob; AutoACPersistDownloads();
                NSString *finalName = gDLCustomName.length ? gDLCustomName : origTitle; gDLCustomName = nil;
                if (batch) gDLBatchTargetHeight = [videos[i][@"height"] integerValue];   // nhớ lại cho các video tiếp theo trong đợt
                AutoACRunDownload(videos[i], audio, finalName);
            });
        });
    });
}
// Mở lại app: tiếp tục lượt tải dở và hàng đợi đã lưu (tải lại từ đầu vì tệp tạm đã bị dọn; mỗi mục thử lại tối đa 2 lần)
 void AutoACResumeDownloadsOnce(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    NSArray *saved = [kPrefs arrayForKey:kDLPendingKey];
    [kPrefs removeObjectForKey:kDLPendingKey];
    if (saved.count == 0 || gDownloading) return;
    NSMutableArray<NSDictionary *> *jobs = [NSMutableArray array];
    for (id d in saved) {
        if (![d isKindOfClass:NSDictionary.class] || ![d[@"id"] isKindOfClass:NSString.class] || [d[@"id"] length] == 0) continue;
        NSInteger tries = [d[@"tries"] integerValue] + 1;
        if (tries > 2) continue;
        [jobs addObject:@{@"id": d[@"id"], @"audio": @([d[@"audio"] boolValue]), @"photos": @([d[@"photos"] boolValue]), @"tries": @(tries)}];
    }
    if (jobs.count == 0) return;
    AutoACShowHub(@"arrow.clockwise.circle.fill", UIColor.systemBlueColor, AutoACT(@"Tiếp tục tải video dở"),
                  [NSString stringWithFormat:@"%lu", (unsigned long)jobs.count], 2.8);
    for (NSUInteger n = 0; n < jobs.count; n++) {
        NSDictionary *j = jobs[n];
        NSString *vid = j[@"id"]; BOOL audio = [j[@"audio"] boolValue], photos = [j[@"photos"] boolValue];
        NSInteger tries = [j[@"tries"] integerValue];
        void (^start)(void) = ^{ gToPhotos = photos; gDLResumeTries = tries; AutoACBeginDownloadID(vid, audio); };
        if (n == 0) { start(); continue; }
        if (!gDLQueue) gDLQueue = [NSMutableArray array];
        if (!gDLQueueIDs) gDLQueueIDs = [NSMutableArray array];
        if (!gDLQueueMeta) gDLQueueMeta = [NSMutableArray array];
        [gDLQueue addObject:start]; [gDLQueueIDs addObject:vid]; [gDLQueueMeta addObject:j];
    }
    AutoACPersistDownloads();
}

void AutoACStartDownload(BOOL audioOnly) {
    NSString *videoID = AutoACCurrentVideoID();
    if (videoID.length == 0) {
        AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.4);
        return;
    }
    gToPhotos = NO;
    gDLCustomName = nil;
    if (audioOnly || ![kPrefs boolForKey:kAskDestKey]) {
        AutoACBeginDownload(audioOnly);
        return;
    }
    BOOL native = AutoACNativeDownloadAvailable(videoID);
    NSMutableArray *opts = [@[AutoACT(@"Bảng chia sẻ / Tệp"), AutoACT(@"Lưu vào thư viện Ảnh")] mutableCopy];
    if (native) [opts addObject:AutoACT(@"Lưu vào thư viện YouTube")];
    // Lấy tên video để hiện trong khung tên tệp (chạm để đổi tên)
    AutoACWithPlayerInfo(^(NSDictionary *json, NSString *vid) {
        id details = json[@"videoDetails"];
        NSString *t = [details isKindOfClass:NSDictionary.class] && [details[@"title"] isKindOfClass:NSString.class] ? details[@"title"] : nil;
        gSheetBackHandler = ^{ AutoACReopenDownloadMenu(); };
        if (t.length) AutoACArmNameEdit();
        AutoACPresentSheet(AutoACT(@"Lưu video vào đâu?"), t, opts, ^(NSInteger i) {
            if (native && i == 2) { AutoACReplayNativeDownload(); return; }
            gToPhotos = (i == 1);
            AutoACBeginDownload(NO);
        });
    });
}

#pragma mark - Tải cả danh sách phát

// Đưa nhiều video vào hàng đợi tải cùng lúc (video đầu chạy ngay nếu đang rảnh, còn lại xếp hàng)
static void AutoACEnqueuePlaylistDownload(NSArray<NSString *> *ids, NSDictionary<NSString *, NSString *> *titles, BOOL audioOnly) {
    if (ids.count == 0) return;
    if (!gDLBatchTitles) gDLBatchTitles = [NSMutableDictionary dictionary];
    if (!gDLBatchIDs) gDLBatchIDs = [NSMutableSet set];
    if (!gDLBatchFiles) gDLBatchFiles = [NSMutableArray array];
    if (!gDLQueue) gDLQueue = [NSMutableArray array];
    if (!gDLQueueIDs) gDLQueueIDs = [NSMutableArray array];
    if (!gDLQueueMeta) gDLQueueMeta = [NSMutableArray array];
    if (gDLBatchIDs.count == 0 && gDLBatchFiles.count == 0) { [NSFileManager.defaultManager removeItemAtURL:AutoACBatchFolder() error:nil]; [gDLBatchTitles removeAllObjects]; gDLBatchTargetHeight = -1; }
    [gDLBatchTitles addEntriesFromDictionary:titles ?: @{}];   // đợt mới: dọn tệp còn sót của đợt trước
    BOOL photos = !audioOnly;   // video lưu thẳng vào Ảnh; âm thanh gom lại chia sẻ một lần
    BOOL startNow = !gDownloading;
    NSUInteger added = 0;
    for (NSString *vid in ids) {
        if ([gDLBatchIDs containsObject:vid] || [gDLQueueIDs containsObject:vid]) continue;
        NSString *captured = [vid copy];
        [gDLBatchIDs addObject:captured];
        added++;
        if (startNow && added == 1) { gToPhotos = photos; gDLBatchTotal++; AutoACBeginDownloadID(captured, audioOnly); continue; }
        [gDLQueueIDs addObject:captured];
        [gDLQueueMeta addObject:@{@"id": captured, @"audio": @(audioOnly), @"photos": @(photos), @"tries": @0}];
        [gDLQueue addObject:^{ gToPhotos = photos; AutoACBeginDownloadID(captured, audioOnly); }];
        gDLBatchTotal++;
    }
    AutoACPersistDownloads();
    AutoACEvent(@"Hàng chờ danh sách phát: thêm %lu video (%@)", (unsigned long)added, audioOnly ? AutoACT(@"âm thanh") : AutoACT(@"video"));
    AutoACShowHub(@"text.badge.plus", UIColor.systemOrangeColor,
                  [NSString stringWithFormat:AutoACT(@"Đã thêm %lu video vào hàng đợi tải"), (unsigned long)added], @"", 2.6);
}

static NSURLRequest *AutoACPlaylistRequest(NSString *path, NSDictionary *extra) {
    NSMutableDictionary *body = [@{@"context": @{@"client": @{@"clientName": @"WEB", @"clientVersion": kPlaylistWebVersion, @"hl": @"en", @"gl": @"US"}}} mutableCopy];
    [body addEntriesFromDictionary:extra];
    NSString *url = [NSString stringWithFormat:@"https://www.youtube.com/youtubei/v1/%@?prettyPrint=false", path];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:kPlaylistWebUA forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"1" forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [request setValue:kPlaylistWebVersion forHTTPHeaderField:@"X-YouTube-Client-Version"];
    [request setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    return request;
}

static NSString *AutoACPlaylistText(id t) {
    if ([t isKindOfClass:NSString.class]) return t;
    if (![t isKindOfClass:NSDictionary.class]) return nil;
    if ([t[@"simpleText"] isKindOfClass:NSString.class]) return t[@"simpleText"];
    NSArray *runs = [t[@"runs"] isKindOfClass:NSArray.class] ? t[@"runs"] : nil;
    NSMutableString *out = [NSMutableString string];
    for (id r in runs) if ([r isKindOfClass:NSDictionary.class] && [r[@"text"] isKindOfClass:NSString.class]) [out appendString:r[@"text"]];
    return out.length ? out : nil;
}

static NSString *AutoACPlaylistFindToken(id node, int depth) {
    if (depth > 12) return nil;
    if ([node isKindOfClass:NSDictionary.class]) {
        if ([node[@"token"] isKindOfClass:NSString.class]) return node[@"token"];
        for (id v in [(NSDictionary *)node allValues]) { NSString *t = AutoACPlaylistFindToken(v, depth + 1); if (t) return t; }
    } else if ([node isKindOfClass:NSArray.class]) {
        for (id v in (NSArray *)node) { NSString *t = AutoACPlaylistFindToken(v, depth + 1); if (t) return t; }
    }
    return nil;
}

static void AutoACPlaylistAddItem(NSMutableArray<NSDictionary *> *items, NSMutableSet<NSString *> *seen, id vid, NSString *title) {
    if (![vid isKindOfClass:NSString.class] || [(NSString *)vid length] != 11 || [seen containsObject:vid]) return;
    [seen addObject:vid];
    [items addObject:@{@"id": vid, @"title": title.length ? title : vid}];
}

// Duyệt JSON của InnerTube: nhận playlistVideoRenderer (trang danh sách), playlistPanelVideoRenderer (endpoint next) và lockupViewModel (giao diện mới)
static void AutoACPlaylistWalk(id node, NSMutableArray<NSDictionary *> *items, NSMutableSet<NSString *> *seen, NSString **token, NSString **title, int depth) {
    if (depth > 60) return;
    if ([node isKindOfClass:NSArray.class]) {
        for (id x in (NSArray *)node) AutoACPlaylistWalk(x, items, seen, token, title, depth + 1);
        return;
    }
    if (![node isKindOfClass:NSDictionary.class]) return;
    NSDictionary *d = node;
    if (d[@"compactVideoModel"] != nil) return;   // dạng rút gọn, trùng với videoWithContextModel ở chỗ khác — bỏ qua
    for (NSString *key in @[@"playlistVideoRenderer", @"playlistPanelVideoRenderer"]) {
        NSDictionary *video = [d[key] isKindOfClass:NSDictionary.class] ? d[key] : nil;
        if (!video) continue;
        AutoACPlaylistAddItem(items, seen, video[@"videoId"], AutoACPlaylistText(video[@"title"]));
        return;   // không đi sâu vào từng video
    }
    NSDictionary *lockup = [d[@"lockupViewModel"] isKindOfClass:NSDictionary.class] ? d[@"lockupViewModel"] : nil;
    if (lockup) {
        NSString *type = [lockup[@"contentType"] isKindOfClass:NSString.class] ? lockup[@"contentType"] : @"";
        if ([type containsString:@"VIDEO"]) {
            NSString *t = nil;
            id meta = lockup[@"metadata"][@"lockupMetadataViewModel"][@"title"];
            if ([meta isKindOfClass:NSDictionary.class] && [meta[@"content"] isKindOfClass:NSString.class]) t = meta[@"content"];
            AutoACPlaylistAddItem(items, seen, lockup[@"contentId"], t);
        }
        return;
    }
    // Dạng "Element" mới mà client IOS trả về cho danh sách phát riêng tư: mã video nằm trong tham số "v" của
    // dragAndDropUrl, tiêu đề nằm trong lockupMetadataViewModel cùng chỗ với lockupViewModel ở trên.
    NSDictionary *ctxVideo = [d[@"videoWithContextModel"] isKindOfClass:NSDictionary.class] ? d[@"videoWithContextModel"] : nil;
    if (ctxVideo) {
        NSDictionary *videoData = [ctxVideo[@"videoWithContextData"] isKindOfClass:NSDictionary.class] ? ctxVideo[@"videoWithContextData"][@"videoData"] : nil;
        NSString *url = [videoData[@"dragAndDropUrl"] isKindOfClass:NSString.class] ? videoData[@"dragAndDropUrl"] : nil;
        NSString *vid = nil;
        if (url.length) {
            for (NSURLQueryItem *item in [NSURLComponents componentsWithString:url].queryItems ?: @[])
                if ([item.name isEqualToString:@"v"]) vid = item.value;
        }
        NSString *t = nil;
        id meta = videoData[@"lockupMetadata"][@"lockupMetadataViewModel"][@"title"];
        if ([meta isKindOfClass:NSDictionary.class] && [meta[@"content"] isKindOfClass:NSString.class]) t = meta[@"content"];
        AutoACPlaylistAddItem(items, seen, vid, t);
        return;
    }
    if ([d[@"continuationItemRenderer"] isKindOfClass:NSDictionary.class]) {
        NSString *t = AutoACPlaylistFindToken(d[@"continuationItemRenderer"], 0);
        if (t.length) *token = t;
        return;
    }
    NSDictionary *ctxToken = [d[@"continuationItemViewModel"] isKindOfClass:NSDictionary.class] ? d[@"continuationItemViewModel"] : nil;
    if (ctxToken) {
        NSString *t = nil;
        id tok = ctxToken[@"continuationCommand"][@"innertubeCommand"][@"continuationCommand"][@"token"];
        if ([tok isKindOfClass:NSString.class]) t = tok;
        else t = AutoACPlaylistFindToken(ctxToken, 0);   // dự phòng nếu YouTube đổi đường dẫn bên trong
        if (t.length) *token = t;
        return;
    }
    if (title && !*title && [d[@"playlistMetadataRenderer"] isKindOfClass:NSDictionary.class])
        *title = AutoACPlaylistText(d[@"playlistMetadataRenderer"][@"title"]);
    for (id v in d.allValues) AutoACPlaylistWalk(v, items, seen, token, title, depth + 1);
}

// Tóm tắt phản hồi để ghi vào nhật ký: mã HTTP, kích thước, thông báo lỗi / cảnh báo của YouTube, các khoá cấp cao nhất
static NSString *AutoACPlaylistReason(id json, NSInteger code, NSUInteger bytes) {
    NSMutableString *r = [NSMutableString stringWithFormat:@"HTTP %ld · %lu B", (long)code, (unsigned long)bytes];
    if (![json isKindOfClass:NSDictionary.class]) return r;
    NSDictionary *d = json;
    id err = d[@"error"];
    if ([err isKindOfClass:NSDictionary.class] && [err[@"message"] isKindOfClass:NSString.class]) [r appendFormat:@" · %@", err[@"message"]];
    if ([d[@"alerts"] isKindOfClass:NSArray.class]) {
        for (id a in d[@"alerts"]) {
            id ar = [a isKindOfClass:NSDictionary.class] ? a[@"alertRenderer"] : nil;
            NSString *t = [ar isKindOfClass:NSDictionary.class] ? AutoACPlaylistText(ar[@"text"]) : nil;
            if (t.length) { [r appendFormat:@" · %@", t]; break; }
        }
    }
    NSArray *keys = [[d.allKeys sortedArrayUsingSelector:@selector(compare:)] subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)8, d.count))];
    [r appendFormat:@" · keys %@", [keys componentsJoinedByString:@","]];
    return r;
}

// Đọc danh sách riêng tư bằng chính phiên đăng nhập của app (client IOS, có Authorization). Chỉ chạy khi đã có token;
// token sai hoặc hết hạn (401/403) thì dừng ngay, không dò tiếp — hàm gọi nó sẽ quay lại các bước ẩn danh phía dưới.
// Khi browse trả 200 kèm dữ liệu thật nhưng không lọc ra được video nào (client IOS đặt tên renderer khác WEB):
// liệt kê các khoá kiểu "...Renderer"/"...ViewModel" gặp nhiều nhất trong trang đầu, để biết cần nhận thêm khoá nào ở
// AutoACPlaylistWalk. Chỉ chạy khi thật sự cần (0 video), có giới hạn số nút duyệt để không treo máy với JSON vài MB.
static void AutoACCollectRendererKeys(id node, NSCountedSet *keys, NSUInteger *budget, int depth) {
    if (depth > 40 || *budget == 0) return;
    if ((*budget)-- == 0) return;
    if ([node isKindOfClass:NSArray.class]) {
        for (id x in (NSArray *)node) { if (*budget == 0) break; AutoACCollectRendererKeys(x, keys, budget, depth + 1); }
        return;
    }
    if (![node isKindOfClass:NSDictionary.class]) return;
    NSDictionary *d = node;
    for (NSString *key in d.allKeys) {
        if (![key isKindOfClass:NSString.class]) continue;
        if ([key hasSuffix:@"Renderer"] || [key hasSuffix:@"ViewModel"]) [keys addObject:key];
    }
    for (id v in d.allValues) { if (*budget == 0) break; AutoACCollectRendererKeys(v, keys, budget, depth + 1); }
}

static NSString *AutoACTopRendererKeys(id json, NSUInteger limit) {
    NSCountedSet *keys = [NSCountedSet set];
    NSUInteger budget = 30000;
    AutoACCollectRendererKeys(json, keys, &budget, 0);
    if (keys.count == 0) return @"(không thấy renderer nào)";
    NSArray<NSString *> *sorted = [keys.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSUInteger ca = [keys countForObject:a], cb = [keys countForObject:b];
        if (ca != cb) return ca > cb ? NSOrderedAscending : NSOrderedDescending;
        return [a compare:b];
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *k in sorted) { if (out.count >= limit) break; [out addObject:[NSString stringWithFormat:@"%@×%lu", k, (unsigned long)[keys countForObject:k]]]; }
    return [out componentsJoinedByString:@", "];
}

static NSArray<NSDictionary *> *AutoACFetchPlaylistItemsAuthed(NSString *bare, NSString *browseID, NSString *authHeader, NSString **titleOut, NSString **reasonOut) {
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSString *title = nil, *reason = nil;
    id firstPageJSON = nil;
    // Quay lại client IOS (đúng kiến trúc — app thật dùng Bearer OAuth cho IOS/ANDROID, không phải SAPISIDHASH theo
    // cookie như WEB; WEB với Bearer gần như chắc chắn bị từ chối). Dòng renderer trong chẩn đoán trước (buttonRenderer,
    // noAccessDialogRenderer…) không phải dấu hiệu bị từ chối — IOS trả video ở dạng mới "videoWithContextModel", còn
    // "...Renderer"/"...ViewModel" chỉ là khung menu/toolbar đi kèm cùng trang. AutoACPlaylistWalk giờ nhận thêm dạng này.
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"21.40.5";
    NSString *agent = [NSString stringWithFormat:@"com.google.ios.youtube/%@ (iPhone16,2; U; CPU iOS 18_6 like Mac OS X; en_US)", version];
    NSDictionary *extra = @{@"browseId": browseID};
    NSInteger pages = 0;
    while (pages < 80 && items.count < 3000) {
        NSDictionary *client = @{@"clientName": @"IOS", @"clientVersion": version, @"deviceMake": @"Apple",
            @"deviceModel": @"iPhone16,2", @"osName": @"iPhone", @"osVersion": @"18.6", @"hl": @"en", @"gl": @"US"};
        NSMutableDictionary *body = [@{@"context": @{@"client": client}} mutableCopy];
        [body addEntriesFromDictionary:extra];
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:
            [NSURL URLWithString:@"https://youtubei.googleapis.com/youtubei/v1/browse?prettyPrint=false"]];
        request.HTTPMethod = @"POST";
        request.timeoutInterval = 15.0;
        request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        [request setValue:agent forHTTPHeaderField:@"User-Agent"];
        [request setValue:@"5" forHTTPHeaderField:@"X-Youtube-Client-Name"];
        [request setValue:version forHTTPHeaderField:@"X-Youtube-Client-Version"];
        [request setValue:authHeader forHTTPHeaderField:@"Authorization"];
        NSInteger code = 0;
        NSData *data = AutoACHTTP(request, &code);
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (pages == 0) { reason = AutoACPlaylistReason(json, code, data.length); firstPageJSON = json; AutoACEvent(@"Danh sách phát %@ · %@: %@", @"browse/ios-auth", bare, reason); }
        if (code == 401 || code == 403) break;
        if (![json isKindOfClass:NSDictionary.class]) break;
        pages++;
        NSString *token = nil;
        NSUInteger before = items.count;
        AutoACPlaylistWalk(json, items, seen, &token, &title, 0);
        if (token.length == 0 || items.count == before) break;
        extra = @{@"continuation": token};
    }
    if (items.count == 0 && [firstPageJSON isKindOfClass:NSDictionary.class]) {
        AutoACEvent(@"Danh sách phát %@ · %@: 0 video dù browse có dữ liệu · renderer gặp nhiều nhất: %@",
                    @"browse/ios-auth", bare, AutoACTopRendererKeys(firstPageJSON, 10));
    }
    if (titleOut) *titleOut = title;
    if (reasonOut) *reasonOut = reason;
    return items;
}

// Đọc danh sách bằng mạng (không đăng nhập): lần lượt browse (WEB, có phân trang) → next (WEB) → browse (client VISIONOS như phần tải video)
static NSArray<NSDictionary *> *AutoACFetchPlaylistItems(NSString *playlistID, NSString **titleOut, NSString **reasonOut) {
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSString *title = nil, *reason = nil;
    NSString *bare = [playlistID hasPrefix:@"VL"] ? [playlistID substringFromIndex:2] : playlistID;
    NSString *browseID = [@"VL" stringByAppendingString:bare];

    NSString *authHeader = AutoACYouTubeAuthHeader();
    if (authHeader.length) {
        NSString *authTitle = nil, *authReason = nil;
        NSArray<NSDictionary *> *authItems = AutoACFetchPlaylistItemsAuthed(bare, browseID, authHeader, &authTitle, &authReason);
        AutoACClearAuthHeader();   // (bảo mật) dùng xong một lượt là xoá khỏi bộ nhớ, dù thành công hay không
        if (authItems.count) {
            if (titleOut) *titleOut = authTitle;
            if (reasonOut) *reasonOut = authReason;
            return authItems;
        }
    }

    NSDictionary *extra = @{@"browseId": browseID};
    NSInteger pages = 0;
    while (pages < 80 && items.count < 3000) {
        NSInteger code = 0;
        NSData *data = AutoACHTTP(AutoACPlaylistRequest(@"browse", extra), &code);
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (pages == 0) { reason = AutoACPlaylistReason(json, code, data.length); AutoACEvent(@"Danh sách phát %@ · %@: %@", @"browse/web", bare, reason); }
        if (![json isKindOfClass:NSDictionary.class]) break;
        pages++;
        NSString *token = nil;
        NSUInteger before = items.count;
        AutoACPlaylistWalk(json, items, seen, &token, &title, 0);
        if (token.length == 0 || items.count == before) break;
        extra = @{@"continuation": token};
    }
    if (items.count == 0) {
        NSInteger code = 0;
        NSData *data = AutoACHTTP(AutoACPlaylistRequest(@"next", @{@"playlistId": bare}), &code);
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *why = AutoACPlaylistReason(json, code, data.length);
        AutoACEvent(@"Danh sách phát %@ · %@: %@", @"next/web", bare, why);
        if ([json isKindOfClass:NSDictionary.class]) { NSString *token = nil; AutoACPlaylistWalk(json, items, seen, &token, &title, 0); }
    }
    if (items.count == 0) {
        NSString *visitor = AutoACFetchVisitor();
        NSInteger code = 0;
        NSData *data = AutoACHTTP(AutoACAPIRequest(@"browse?prettyPrint=false", @{@"context": AutoACAPIContext(visitor), @"browseId": browseID}, visitor), &code);
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *why = AutoACPlaylistReason(json, code, data.length);
        AutoACEvent(@"Danh sách phát %@ · %@: %@", @"browse/visionOS", bare, why);
        if ([json isKindOfClass:NSDictionary.class]) { NSString *token = nil; AutoACPlaylistWalk(json, items, seen, &token, &title, 0); }
    }
    if (titleOut) *titleOut = title;
    if (reasonOut) *reasonOut = reason;
    return items;
}

// ── Dự phòng cho danh sách riêng tư: lấy mã video từ dữ liệu trang đang mở (app đã đăng nhập nên có sẵn), chỉ gồm phần đã nạp ──
static BOOL gCollectAnyVideoID = NO;   // lượt dự phòng thứ hai: nhận mọi videoId của trang (danh sách riêng tư không có nhánh tên "Playlist")
static void AutoACCollectPlaylistIDs(id obj, int depth, BOOL inPlaylist, NSHashTable *seen, NSInteger *budget, NSMutableArray<NSString *> *ids, NSMutableSet<NSString *> *dedupe) {
    if (!obj || depth > 14 || *budget <= 0) return;
    if ([obj isKindOfClass:NSArray.class]) {
        for (id x in (NSArray *)obj) AutoACCollectPlaylistIDs(x, depth + 1, inPlaylist, seen, budget, ids, dedupe);
        return;
    }
    const char *cn = class_getName([obj class]);
    if (!cn || cn[0] != 'Y' || cn[1] != 'T' || cn[2] != 'I') return;
    if ([seen containsObject:obj]) return;
    [seen addObject:obj];
    (*budget)--;
    BOOL here = inPlaylist || gCollectAnyVideoID || strstr(cn, "Playlist") != NULL;   // chỉ lấy mã video nằm trong nhánh danh sách phát, không lấy video gợi ý
    for (Class c = [obj class]; c && c != NSObject.class; c = class_getSuperclass(c)) {
        const char *n = class_getName(c);
        if (n && strncmp(n, "GPB", 3) == 0) break;
        unsigned int pc = 0;
        objc_property_t *props = class_copyPropertyList(c, &pc);
        for (unsigned int i = 0; i < pc; i++) {
            const char *attrs = property_getAttributes(props[i]);
            if (!attrs || strncmp(attrs, "T@", 2) != 0) continue;
            NSString *name = @(property_getName(props[i]));
            if ([name hasPrefix:@"has"] || [name isEqualToString:@"unknownFields"] || [name isEqualToString:@"descriptor"]) continue;
            SEL sel = NSSelectorFromString(name);
            if (![obj respondsToSelector:sel]) continue;
            id v = nil;
            @try { v = ((id (*)(id, SEL))objc_msgSend)(obj, sel); } @catch (NSException *e) { continue; }
            if ([v isKindOfClass:NSString.class]) {
                if (here && [name isEqualToString:@"videoId"] && [(NSString *)v length] == 11 && ![dedupe containsObject:v]) { [dedupe addObject:v]; [ids addObject:v]; }
            } else if (v) {
                AutoACCollectPlaylistIDs(v, depth + 1, here, seen, budget, ids, dedupe);
            }
        }
        if (props) free(props);
    }
}

// Từ một đối tượng không phải YTI (bộ điều khiển trang, model...): đọc các thuộc tính có tên gợi ý dữ liệu rồi đi tiếp, tối đa vài tầng
static void AutoACCollectFromController(id obj, int level, NSHashTable *seen, NSInteger *budget, NSMutableArray<NSString *> *ids, NSMutableSet<NSString *> *dedupe) {
    if (!obj || level > 3 || *budget <= 0 || [seen containsObject:obj]) return;
    const char *cn = class_getName([obj class]);
    BOOL isYT = cn && cn[0] == 'Y' && cn[1] == 'T';
    if (isYT && cn[2] == 'I') { AutoACCollectPlaylistIDs(obj, 0, NO, seen, budget, ids, dedupe); return; }
    if (level > 0 && !isYT && ![obj isKindOfClass:UIViewController.class]) return;
    [seen addObject:obj];
    NSArray<NSString *> *hints = @[@"response", @"renderer", @"model", @"entries", @"sections", @"content", @"playlist", @"browse", @"watch", @"data", @"controller", @"item", @"list", @"collection", @"section", @"source", @"feed", @"result", @"page"];
    for (Class c = [obj class]; c && c != NSObject.class && c != UIViewController.class && c != UIResponder.class; c = class_getSuperclass(c)) {
        unsigned int pc = 0;
        objc_property_t *props = class_copyPropertyList(c, &pc);
        for (unsigned int i = 0; i < pc && *budget > 0; i++) {
            const char *attrs = property_getAttributes(props[i]);
            if (!attrs || strncmp(attrs, "T@", 2) != 0) continue;
            NSString *name = @(property_getName(props[i]));
            NSString *low = name.lowercaseString;
            BOOL hit = NO;
            for (NSString *h in hints) if ([low containsString:h]) { hit = YES; break; }
            if (!hit || [low containsString:@"delegate"] || [low containsString:@"view"] || [low containsString:@"parent"]) continue;
            SEL sel = NSSelectorFromString(name);
            if (![obj respondsToSelector:sel]) continue;
            id v = nil;
            @try { v = ((id (*)(id, SEL))objc_msgSend)(obj, sel); } @catch (NSException *e) { continue; }
            if ([v isKindOfClass:NSArray.class]) { AutoACCollectPlaylistIDs(v, 0, NO, seen, budget, ids, dedupe); continue; }
            if (v && ![v isKindOfClass:NSString.class] && ![v isKindOfClass:NSNumber.class]) AutoACCollectFromController(v, level + 1, seen, budget, ids, dedupe);
        }
        if (props) free(props);
    }
}

static void AutoACPlaylistRoots(UIViewController *vc, int depth, NSMutableArray *roots) {
    if (!vc || depth > 3 || [roots containsObject:vc]) return;
    [roots addObject:vc];
    for (UIViewController *child in vc.childViewControllers) AutoACPlaylistRoots(child, depth + 1, roots);
    if (vc.presentedViewController) AutoACPlaylistRoots(vc.presentedViewController, depth + 1, roots);
}

static NSArray<NSString *> *AutoACInAppPlaylistIDs(UIView *anchor) {
    NSMutableArray *roots = [NSMutableArray array];
    NSInteger hops = 0;
    for (UIResponder *r = anchor; r && hops < 40; r = r.nextResponder, hops++) if ([r isKindOfClass:UIViewController.class]) AutoACPlaylistRoots((UIViewController *)r, 0, roots);
    AutoACPlaylistRoots(AutoACTopViewController(), 0, roots);
    if (gPlayerVC && ![roots containsObject:gPlayerVC]) [roots addObject:gPlayerVC];
    NSMutableArray<NSString *> *ids = [NSMutableArray array];
    NSMutableArray<NSString *> *rootNames = [NSMutableArray array];
    for (id root in roots) [rootNames addObject:NSStringFromClass([root class])];
    for (int pass = 0; pass < 2 && ids.count == 0; pass++) {
        gCollectAnyVideoID = pass == 1;
        NSMutableSet<NSString *> *dedupe = [NSMutableSet set];
        NSHashTable *seen = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
        NSInteger budget = 60000;
        for (id root in roots) {
            AutoACCollectFromController(root, 0, seen, &budget, ids, dedupe);
            if (ids.count > 0) break;   // đã tìm thấy ở bộ điều khiển gần nút nhất
        }
        AutoACEvent(@"danh sách phát in-app lượt %d%@: %lu video", pass + 1, pass ? @" (nhận mọi videoId)" : @"", (unsigned long)ids.count);
    }
    gCollectAnyVideoID = NO;
    AutoACEvent(@"bộ điều khiển đã quét: %@", [rootNames componentsJoinedByString:@" > "]);
    AutoACEvent(@"Danh sách phát %@ · %@: %lu video từ %lu bộ điều khiển", @"in-app", @"", (unsigned long)ids.count, (unsigned long)roots.count);
    return ids;
}

static void AutoACStartPlaylistDownload(NSString *playlistID, UIView *anchor) {
    if (playlistID.length == 0) return;
    if ([anchor isKindOfClass:UIView.class] && anchor.window) AutoACSetPopAnchorFromView(anchor);
    AutoACShowHub(@"list.bullet.rectangle", UIColor.systemBlueColor, AutoACT(@"Đang đọc danh sách phát…"), @"", 20);
    NSString *pid = [playlistID copy];
    __weak UIView *weakAnchor = [anchor isKindOfClass:UIView.class] ? anchor : nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *title = nil, *reason = nil;
        NSArray<NSDictionary *> *items = AutoACFetchPlaylistItems(pid, &title, &reason);
        dispatch_async(dispatch_get_main_queue(), ^{
            NSMutableArray<NSString *> *ids = [NSMutableArray array];
            NSMutableDictionary<NSString *, NSString *> *titleMap = [NSMutableDictionary dictionary];
            for (NSDictionary *it in items) { [ids addObject:it[@"id"]]; titleMap[it[@"id"]] = it[@"title"]; }
            NSString *subtitle = [NSString stringWithFormat:AutoACT(@"%lu video"), (unsigned long)ids.count];
            if (ids.count == 0) {   // mạng không đọc được (thường là danh sách riêng tư): lấy phần đã nạp trên trang
                ids = [AutoACInAppPlaylistIDs(weakAnchor) mutableCopy];
                subtitle = [NSString stringWithFormat:AutoACT(@"%lu video đã nạp trên trang — cuộn xuống cuối để nạp thêm"), (unsigned long)ids.count];
            }
            if (ids.count == 0) {
                AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không đọc được danh sách phát"),
                              AutoACT(@"Xem Chẩn đoán → Nhật ký hoạt động"), 3.6);
                return;
            }
            AutoACPresentSheet(title.length ? title : AutoACT(@"Tải danh sách phát"), subtitle,
                               @[AutoACT(@"Tải tất cả video (lưu vào Ảnh)"), AutoACT(@"Tải tất cả âm thanh (chia sẻ khi xong)")], ^(NSInteger i) {
                AutoACEnqueuePlaylistDownload(ids, titleMap, i == 1);
            });
        });
    });
}

#pragma mark - Tác vụ nhanh: sao chép thông tin, phát ngoài, lưu ảnh bìa
// Thời điểm đang phát (giây); 0 nếu không đọc được
 double AutoACCurrentTime(void) {
    id player = gPlayerVC;
    if (!player) return 0;
    for (NSString *name in @[@"currentVideoMediaTime", @"currentVideoTime", @"currentMediaTime", @"mediaTime"]) {
        SEL selector = NSSelectorFromString(name);
        Method method = class_getInstanceMethod([player class], selector);
        if (!method) continue;
        char type[16] = {};
        method_getReturnType(method, type, sizeof(type));
        if (strcmp(type, @encode(double)) == 0) return ((double (*)(id, SEL))objc_msgSend)(player, selector);
        if (strcmp(type, @encode(float)) == 0) return ((float (*)(id, SEL))objc_msgSend)(player, selector);
    }
    return 0;
}

void AutoACPausePlayer(void) {
    id player = gPlayerVC;
    for (NSString *name in @[@"pauseVideo", @"pausePlayback", @"pause"]) {
        SEL selector = NSSelectorFromString(name);
        Method method = player ? class_getInstanceMethod([player class], selector) : NULL;
        if (method && method_getNumberOfArguments(method) == 2) {
            ((void (*)(id, SEL))objc_msgSend)(player, selector);
            return;
        }
    }
}

void AutoACResumePlayer(void) {
    id player = gPlayerVC;
    for (NSString *name in @[@"playVideo", @"playPlayback", @"play"]) {
        SEL selector = NSSelectorFromString(name);
        Method method = player ? class_getInstanceMethod([player class], selector) : NULL;
        if (method && method_getNumberOfArguments(method) == 2) {
            ((void (*)(id, SEL))objc_msgSend)(player, selector);
            return;
        }
    }
}
// Lấy thông tin video đang phát qua InnerTube rồi gọi `block` trên main queue (json có thể nil)
 void AutoACWithPlayerInfo(void (^block)(NSDictionary *json, NSString *videoID)) {
    NSString *videoID = AutoACCurrentVideoID();
    if (videoID.length == 0) {
        AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.4);
        return;
    }
    AutoACShowHub(@"magnifyingglass", UIColor.systemBlueColor, AutoACT(@"Đang lấy thông tin"), @"", 60);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *json = AutoACFetchPlayer(videoID, AutoACFetchVisitor());
        dispatch_async(dispatch_get_main_queue(), ^{
            [gHub removeFromSuperview];
            if (!json) AutoACShowHub(@"wifi.exclamationmark", UIColor.systemOrangeColor, AutoACT(@"Mạng yếu, không lấy được thông tin"), @"", 2.6);
            block(json, videoID);
        });
    });
}

void AutoACCopyText(NSString *text, NSString *doneMessage) {
    if (text.length == 0) {
        AutoACShowHub(@"exclamationmark.circle.fill", UIColor.systemOrangeColor, AutoACT(@"Không có thông tin"), @"", 2.2);
        return;
    }
    UIPasteboard.generalPasteboard.string = text;
    AutoACShowHub(@"checkmark.circle.fill", UIColor.systemGreenColor, doneMessage, @"", 1.8);
}

// ── Danh sách chờ cục bộ (Phát tiếp theo / Phát cuối cùng, không cần Premium) ──
// Lưu trong cài đặt của app: mỗi mục {id, title}. Hết video đang xem thì tự mở video đầu danh sách.
static NSArray<NSDictionary *> *AutoACQueueLoad(void) {
    id v = [kPrefs objectForKey:kLocalQueueListKey];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
static void AutoACQueueSave(NSArray *q) { [kPrefs setObject:q forKey:kLocalQueueListKey]; }

// mở bằng đường dẫn youtube:// chỉ là phương án cuối vì bản sideload có thể không nhận đường dẫn này.
static __weak id gACRouter;
static IMP gACRouterOrig;
static __weak id gACPlayerVC;
static id AutoACMessage(NSString *cn) {
    Class c = NSClassFromString(cn);
    SEL m = NSSelectorFromString(@"message");
    if (!c || ![c respondsToSelector:m]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(c, m);
}
static id AutoACWatchCommand(NSString *vid) {
    id endpoint = AutoACMessage(@"YTIWatchEndpoint");
    id command = AutoACMessage(@"YTICommand");
    if (!endpoint || !command) return nil;
    @try {
        [endpoint setValue:vid forKey:@"videoId"];
        [endpoint setValue:@0 forKey:@"startTimeSeconds"];
        [command setValue:endpoint forKey:@"watchEndpoint"];
    } @catch (NSException *e) { return nil; }
    return command;
}
static BOOL AutoACSendCommand(id command) {
    if (!command) return NO;
    id responder = gACPlayerVC;
    Class ev = NSClassFromString(@"YTCommandResponderEvent");
    SEL es = NSSelectorFromString(@"eventWithCommand:fromView:displayTitle:firstResponder:");
    if (responder && [ev respondsToSelector:es]) {
        @try {
            id e = ((id (*)(id, SEL, id, id, id, id))objc_msgSend)(ev, es, command, nil, nil, responder);
            if (e) { ((void (*)(id, SEL))objc_msgSend)(e, NSSelectorFromString(@"send")); return YES; }
        } @catch (NSException *e) {}
    }
    id router = gACRouter;
    IMP orig = gACRouterOrig;
    if (router && orig) {
        @try {
            return ((BOOL (*)(id, SEL, id, id, id, id))orig)(router, NSSelectorFromString(@"handleCommand:entry:fromView:sender:"), command, nil, nil, nil);
        } @catch (NSException *e) {}
    }
    return NO;
}

void AutoACQueueOpen(NSString *vid) {
    if (vid.length == 0) return;
    if (AutoACSendCommand(AutoACWatchCommand(vid))) { AutoACEvent(AutoACT(@"Hàng chờ: phát %@ trong app"), vid); return; }
    AutoACEvent(AutoACT(@"Hàng chờ: không gửi được lệnh phát %@ trong app, thử mở bằng đường dẫn"), vid);
    NSURL *u = [NSURL URLWithString:[@"youtube://www.youtube.com/watch?v=" stringByAppendingString:vid]];
    if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

static void AutoACQueueAddID(NSString *vid, BOOL next) {
    if (vid.length == 0) {
        AutoACShowHub(@"play.slash.fill", UIColor.systemOrangeColor, AutoACT(@"Hãy mở một video trước"), @"", 2.4);
        return;
    }
    NSMutableArray *q = [AutoACQueueLoad() mutableCopy];
    for (NSDictionary *d in [q copy]) if ([d[@"id"] isEqualToString:vid]) [q removeObject:d];
    NSDictionary *entry = @{@"id": vid, @"title": @""};
    AutoACEvent(@"hàng chờ: thêm %@ (%@), tổng %lu", vid, next ? @"tiếp theo" : @"cuối", (unsigned long)q.count + 1);
    if (next) [q insertObject:entry atIndex:0]; else [q addObject:entry];
    AutoACQueueSave(q);
    AutoACShowHub(@"text.badge.plus", UIColor.systemGreenColor,
                  next ? AutoACT(@"Sẽ phát tiếp theo") : AutoACT(@"Đã thêm vào cuối danh sách chờ"),
                  [NSString stringWithFormat:AutoACT(@"%lu video đang chờ"), (unsigned long)q.count], 2.2);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSDictionary *json = AutoACFetchPlayer(vid, AutoACFetchVisitor());
        NSString *title = [json isKindOfClass:NSDictionary.class] ? json[@"videoDetails"][@"title"] : nil;
        if (![title isKindOfClass:NSString.class] || title.length == 0) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSMutableArray *cur = [AutoACQueueLoad() mutableCopy];
            for (NSUInteger i = 0; i < cur.count; i++) {
                if ([cur[i][@"id"] isEqualToString:vid]) { cur[i] = @{@"id": vid, @"title": title}; break; }
            }
            AutoACQueueSave(cur);
        });
    });
}


void AutoACQueueShow(void) {
    NSArray<NSDictionary *> *q = AutoACQueueLoad();
    if (q.count == 0) {
        AutoACShowHub(@"list.bullet", UIColor.systemGrayColor, AutoACT(@"Danh sách chờ trống"), @"", 2.0);
        return;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    [q enumerateObjectsUsingBlock:^(NSDictionary *d, NSUInteger i, BOOL *stop) {
        NSString *t = [d[@"title"] length] ? d[@"title"] : d[@"id"];
        [names addObject:[NSString stringWithFormat:@"%lu. %@", (unsigned long)i + 1, t]];
    }];
    [names addObject:AutoACT(@"Xoá danh sách chờ")];
    AutoACPresentSheet(AutoACT(@"Danh sách chờ"), AutoACT(@"Chạm một video để phát ngay"), names, ^(NSInteger i) {
        if (i >= (NSInteger)q.count) {
            AutoACQueueSave(@[]);
            AutoACShowHub(@"trash.fill", UIColor.systemGrayColor, AutoACT(@"Đã xoá danh sách chờ"), @"", 1.8);
            return;
        }
        NSMutableArray *cur = [AutoACQueueLoad() mutableCopy];
        NSDictionary *d = q[i];
        [cur removeObject:d];
        AutoACQueueSave(cur);
        AutoACQueueOpen(d[@"id"]);
    });
}

static NSString *gQueueFiredID = nil;
void AutoACQueueTick(id player) {
    if (![kPrefs boolForKey:kLocalQueueKey]) return;
    if (player) gACPlayerVC = player;
    if (gLoopVideoID.length > 0) return;
    if (gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.0) return;
    NSString *cur = AutoACCurrentVideoID();
    if (cur.length == 0 || [cur isEqualToString:gQueueFiredID]) return;
    double duration = AutoACPlayerDouble(player, @[@"currentVideoTotalMediaTime", @"currentVideoTotalTime", @"currentVideoDuration", @"totalMediaTime"]);
    if (duration <= 3) return;
    double time = AutoACPlayerDouble(player, @[@"currentVideoMediaTime", @"currentVideoTime"]);
    double rate = MAX(AutoACPlayerDouble(player, @[@"currentPlaybackRate", @"playbackRate", @"currentRate"]), 1.0);
    if (time < duration * 0.5 || duration - time > 4.0 * rate) return;
    NSMutableArray *q = [AutoACQueueLoad() mutableCopy];
    NSDictionary *nextItem = nil;
    while (q.count > 0 && !nextItem) {
        id d = q.firstObject;
        [q removeObjectAtIndex:0];
        if ([d isKindOfClass:NSDictionary.class] && [d[@"id"] isKindOfClass:NSString.class] && ![d[@"id"] isEqualToString:cur]) nextItem = d;
    }
    AutoACQueueSave(q);
    if (!nextItem) return;
    gQueueFiredID = [cur copy];
    AutoACEvent(@"hàng chờ: %@ sắp hết (%.1f/%.1fs) → phát %@, còn %lu", cur, time, duration, nextItem[@"id"], (unsigned long)q.count);
    AutoACQueueOpen(nextItem[@"id"]);
}

// ── Menu "…" của video bất kỳ: mục "Phát tiếp theo / Phát cuối cùng trong danh sách chờ" của YouTube chạy vào danh sách chờ cục bộ ──
// Duyệt các renderer của menu (cây YTI…) để lấy videoId và nhận ra mục hàng chờ; thay hành động bằng hành động của AutoAC
// và thêm mục "Danh sách chờ". Không nhận ra được thì giữ nguyên menu của YouTube.
static NSString *AutoACFindVideoID(id obj, int depth, NSHashTable *seen, NSInteger *budget, BOOL *sawQueue) {
    if (!obj || depth > 8 || (*budget) <= 0) return nil;
    if ([obj isKindOfClass:NSArray.class]) {
        for (id x in (NSArray *)obj) {
            NSString *r = AutoACFindVideoID(x, depth + 1, seen, budget, sawQueue);
            if (r) return r;
        }
        return nil;
    }
    const char *cn = class_getName([obj class]);
    if (!cn || cn[0] != 'Y' || cn[1] != 'T' || cn[2] != 'I') return nil;
    if ([seen containsObject:obj]) return nil;
    [seen addObject:obj];
    (*budget)--;
    if (strstr(cn, "Queue")) *sawQueue = YES;
    NSString *found = nil;
    for (Class c = [obj class]; c && c != NSObject.class; c = class_getSuperclass(c)) {
        const char *n = class_getName(c);
        if (n && strncmp(n, "GPB", 3) == 0) break;
        unsigned int pc = 0;
        objc_property_t *props = class_copyPropertyList(c, &pc);
        for (unsigned int i = 0; i < pc && !found; i++) {
            const char *attrs = property_getAttributes(props[i]);
            if (!attrs || strncmp(attrs, "T@", 2) != 0) continue;
            NSString *name = @(property_getName(props[i]));
            if ([name hasPrefix:@"has"] || [name isEqualToString:@"unknownFields"] || [name isEqualToString:@"descriptor"]) continue;
            SEL sel = NSSelectorFromString(name);
            if (![obj respondsToSelector:sel]) continue;
            id v = nil;
            @try { v = ((id (*)(id, SEL))objc_msgSend)(obj, sel); } @catch (NSException *e) { continue; }
            if ([v isKindOfClass:NSString.class]) {
                if ([name isEqualToString:@"videoId"] && [(NSString *)v length] == 11) found = v;
            } else if (v) {
                found = AutoACFindVideoID(v, depth + 1, seen, budget, sawQueue);
            }
        }
        if (props) free(props);
        if (found) break;
    }
    return found;
}

static id AutoACMakeSheetAction(id like, NSString *title, void (^handler)(id action)) {
    Class cls = [like class];
    SEL factory = NSSelectorFromString(@"actionWithTitle:iconImage:style:handler:");
    if (![cls respondsToSelector:factory]) return nil;
    id icon = AutoACMsgObj(like, @"iconImage");
    NSNumber *style = nil;
    SEL st = NSSelectorFromString(@"style");
    if ([like respondsToSelector:st]) style = @(((long (*)(id, SEL))objc_msgSend)(like, st));
    return ((id (*)(Class, SEL, id, id, long, id))objc_msgSend)(cls, factory, title, icon, style.longValue, handler);
}

static NSString *AutoACActionTitle(id action) {
    id t = AutoACMsgObj(action, @"title");
    return [t isKindOfClass:NSString.class] ? t : @"";
}

// ── Đọc mã video / lệnh hàng chờ từ lệnh (command) của YouTube ──
static NSString *AutoACRegexFirst(NSString *pattern, NSString *text, NSRange range) {
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:range];
    if (!m || m.numberOfRanges < 2) return nil;
    return [text substringWithRange:[m rangeAtIndex:1]];
}

static NSString *AutoACCommandDump(id command) {
    if (!command) return nil;
    @try { return [command description]; } @catch (NSException *e) { return nil; }
}

static NSString *AutoACVideoIDFromCommand(id command, NSString *dump) {
    for (NSString *name in @[@"offlineVideoEndpoint", @"offlineVideoCommand"]) {
        id ep = AutoACMsgObj(command, name);
        id v = AutoACMsgObj(ep, @"videoId");
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] == 11) return v;
    }
    if (dump.length == 0) return nil;
    NSString *v = AutoACRegexFirst(@"video_?[iI]d:\\s*\"([A-Za-z0-9_-]{11})\"", dump, NSMakeRange(0, dump.length));
    if (v) return v;
    return AutoACRegexFirst(@"\\\\n\\\\013([A-Za-z0-9_-]{11})", dump, NSMakeRange(0, dump.length));
}

// Mã video nằm trong chuỗi byte (protobuf) của lệnh thêm hàng chờ: 0x0a 0x0b + 11 ký tự; 0x18 0x01 = phát tiếp theo, 0x18 0x02 = phát cuối
static NSString *AutoACVideoIDFromQueueParams(NSData *data, BOOL *playNext) {
    const unsigned char *b = (const unsigned char *)data.bytes;
    NSUInteger n = data.length;
    if (playNext) {
        *playNext = YES;
        for (NSUInteger i = 0; i + 1 < n; i++) {
            if (b[i] == 0x18 && (b[i + 1] == 0x01 || b[i + 1] == 0x02)) { *playNext = (b[i + 1] == 0x01); break; }
        }
    }
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"] invertedSet];
    for (NSUInteger i = 0; i + 12 < n; i++) {
        if (b[i] != 0x0a || b[i + 1] != 0x0b) continue;
        NSString *c = [[NSString alloc] initWithBytes:b + i + 2 length:11 encoding:NSUTF8StringEncoding];
        if (c.length == 11 && [c rangeOfCharacterFromSet:bad].location == NSNotFound) return c;
    }
    return nil;
}

// Lệnh thêm hàng chờ của YouTube (kể cả bản Premium bị thay bằng lệnh thật) → danh sách chờ cục bộ. Trả YES nếu đã xử lý.
static BOOL AutoACQueueHandleCommand(id command) {
    if (![kPrefs boolForKey:kLocalQueueKey]) return NO;
    NSString *dump = AutoACCommandDump(command);
    if (dump.length == 0) return NO;
    NSString *vid = nil;
    BOOL next = YES;
    if ([dump containsString:@"getWatchNextQueueAddCommand"]) {
        NSString *params = AutoACRegexFirst(@"getWatchNextQueueAddCommand\\]\\s*params:\\s*\"([^\"]+)\"", dump, NSMakeRange(0, dump.length));
        if (params.length == 0) return NO;
        NSString *decoded = [params stringByRemovingPercentEncoding] ?: params;
        NSData *data = [[NSData alloc] initWithBase64EncodedString:decoded options:NSDataBase64DecodingIgnoreUnknownCharacters];
        if (data.length == 0) return NO;
        vid = AutoACVideoIDFromQueueParams(data, &next);
    } else {
        NSRange marker = NSMakeRange(NSNotFound, 0);
        for (NSString *m in @[@"queue_add_endpoint", @"queueAddEndpoint", @"queue_add_menu_item_command", @"queueAddMenuItemCommand"]) {
            marker = [dump rangeOfString:m];
            if (marker.location != NSNotFound) break;
        }
        // chỉ nhận lệnh tự nó là thêm hàng chờ, không nhận menu có chứa mục hàng chờ ở trong
        if (marker.location == NSNotFound || marker.location > 300) return NO;
        if ([dump containsString:@"menu_renderer"] || [dump containsString:@"menuRenderer"] || [dump containsString:@"popup"]) return NO;
        NSRange tail = NSMakeRange(marker.location, dump.length - marker.location);
        vid = AutoACRegexFirst(@"video_?[iI]d:\\s*\"([A-Za-z0-9_-]{11})\"", dump, tail);
        NSString *up = dump.uppercaseString;
        next = [up containsString:@"AFTER_CURRENT"] || [up containsString:@"PLAY_NEXT"];
    }
    if (vid.length != 11) return NO;
    AutoACQueueAddID(vid, next);
    return YES;
}

// Người dùng không có Premium: YouTube đặt mục "Phát tiếp theo / cuối cùng" thành mục quảng cáo nâng cấp (SPunlimited)
// bên cạnh mục có lệnh thật (getWatchNextQueueAddCommand). Chép lệnh thật sang mục nâng cấp và bỏ biểu tượng khoá.
static id AutoACConditionalItem(id wrapper) {
    SEL getter = NSSelectorFromString(@"menuConditionalServiceItemRenderer");
    SEL has = NSSelectorFromString(@"hasMenuConditionalServiceItemRenderer");
    if (![wrapper respondsToSelector:getter] || ![wrapper respondsToSelector:has]) return nil;
    if (!((BOOL (*)(id, SEL))objc_msgSend)(wrapper, has)) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(wrapper, getter);
}

static void AutoACQueuePrepareRenderers(id renderers) {
    if (![renderers isKindOfClass:NSArray.class]) return;
    NSMutableDictionary<NSString *, id> *commands = [NSMutableDictionary dictionary];
    NSMutableArray *upsells = [NSMutableArray array];
    for (id wrapper in (NSArray *)renderers) {
        id item = AutoACConditionalItem(wrapper);
        if (!item) continue;
        NSString *dump = AutoACCommandDump(item);
        NSString *icon = [dump containsString:@"QUEUE_PLAY_NEXT"] ? @"next" : ([dump containsString:@"ADD_TO_REMOTE_QUEUE"] ? @"last" : nil);
        if (!icon) continue;
        if ([dump containsString:@"getWatchNextQueueAddCommand"]) {
            if (!commands[icon]) { id c = AutoACMsgObj(item, @"serviceEndpoint"); if (c) commands[icon] = c; }
        } else if ([dump containsString:@"SPunlimited"]) {
            [upsells addObject:@[item, icon]];
        }
    }
    for (NSArray *pair in upsells) {
        id command = commands[pair[1]];
        if (!command) continue;
        @try {
            [pair[0] setValue:command forKey:@"serviceEndpoint"];
            SEL clearIcon = NSSelectorFromString(@"setSecondaryIcon:");
            if ([pair[0] respondsToSelector:clearIcon]) ((void (*)(id, SEL, id))objc_msgSend)(pair[0], clearIcon, nil);
        } @catch (NSException *e) {}
    }
}

// Mở bảng tải của AutoAC cho video trong menu … (đợi menu gốc đóng hẳn rồi mới mở)
static void AutoACOpenDownloadFromMenu(NSString *vid, id anchorObj) {
    if (vid.length == 0) return;
    UIView *anchor = [anchorObj isKindOfClass:UIView.class] ? anchorObj : nil;
    if (anchor.window) AutoACSetPopAnchorFromView(anchor);
    NSString *captured = [vid copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        AutoACOpenDownloadMenuForID(captured, NO);
    });
}

// Lệnh tải gốc của YouTube: giữ lại để có thể gửi lại (cho vào "Đã tải xuống" của app) khi người dùng chọn
static id gNativeOfflineCommand; static __weak id gNativeOfflineView, gNativeOfflineSender;
static NSString *gNativeOfflineVID; static BOOL gNativeBypass;
BOOL AutoACNativeDownloadAvailable(NSString *vid) { return gNativeOfflineCommand && [gNativeOfflineVID isEqualToString:vid ?: @""]; }
void AutoACReplayNativeDownload(void) {
    if (!gNativeOfflineCommand) { AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không lưu được vào thư viện YouTube"), @"", 2.6); return; }
    gNativeBypass = YES;
    BOOL ok = AutoACSendCommand(gNativeOfflineCommand);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ gNativeBypass = NO; });
    AutoACEvent(@"tải: gửi lại lệnh tải gốc của YouTube → %@", ok ? @"đã gửi" : @"thất bại");
    if (ok) AutoACShowHub(@"arrow.down.circle.fill", UIColor.systemBlueColor, AutoACT(@"Đã thêm vào thư viện YouTube"), @"", 2.6);
    else AutoACShowHub(@"exclamationmark.triangle.fill", UIColor.systemOrangeColor, AutoACT(@"Không lưu được vào thư viện YouTube"), @"", 2.6);
}
static BOOL AutoACDownloadHandleCommand(id command, id view, id sender) {
    if (![kPrefs boolForKey:kPlayerButtonKey] || gNativeBypass) return NO;
    NSString *dump = AutoACCommandDump(command);
    if (dump.length == 0) return NO;
    NSString *low = dump.lowercaseString;
    if ([low containsString:@"remove"] || [low containsString:@"delete"] || [low containsString:@"pause"] || [low containsString:@"resume"]) return NO;
    NSString *vid = AutoACVideoIDFromCommand(command, dump);
    if (vid.length != 11) return NO;
    gNativeOfflineCommand = command; gNativeOfflineView = view; gNativeOfflineSender = sender; gNativeOfflineVID = [vid copy];
    AutoACOpenDownloadFromMenu(vid, [view isKindOfClass:UIView.class] ? view : sender);
    return YES;
}

// Nút "Tải xuống" ở đầu trang danh sách phát gửi lệnh offlinePlaylistEndpoint: chuyển sang tải cả danh sách bằng AutoAC
static NSString *AutoACPlaylistIDFromCommand(id command, NSString *dump) {
    for (NSString *name in @[@"offlinePlaylistEndpoint", @"offlinePlaylistCommand"]) {
        id ep = AutoACMsgObj(command, name);
        id v = AutoACMsgObj(ep, @"playlistId");
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length] >= 2) return v;
    }
    if (dump.length && [dump rangeOfString:@"offlinePlaylist" options:NSCaseInsensitiveSearch].location != NSNotFound)
        return AutoACRegexFirst(@"playlist_?[iI]d:\\s*\"([A-Za-z0-9_-]{2,64})\"", dump, NSMakeRange(0, dump.length));
    return nil;
}

static BOOL AutoACPlaylistDownloadHandleCommand(id command, id view, id sender, BOOL allowDump) {
    if (![kPrefs boolForKey:kPlayerButtonKey]) return NO;
    NSString *dump = allowDump ? AutoACCommandDump(command) : nil;
    if (dump.length) {
        NSString *low = dump.lowercaseString;
        if ([low containsString:@"remove"] || [low containsString:@"delete"] || [low containsString:@"pause"] || [low containsString:@"resume"]) return NO;
    }
    NSString *pid = AutoACPlaylistIDFromCommand(command, dump);
    if (pid.length == 0) return NO;
    AutoACStartPlaylistDownload(pid, [view isKindOfClass:UIView.class] ? view : sender);
    return YES;
}

static void AutoACHookCommandVoid(NSString *cls, BOOL (^take)(id command, id view, id sender)) {
    AutoACHook(cls, @"executeWithCommand:entry:fromView:sender:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id command, id entry, id view, id sender) {
            if (take(command, view, sender)) return;
            if (original) ((void (*)(id, SEL, id, id, id, id))original)(self_, selector, command, entry, view, sender);
        };
    });
    AutoACHook(cls, @"executeWithCommand:entry:fromView:sender:completionBlock:", NO, "v", ^id(IMP original, SEL selector) {
        return ^void(id self_, id command, id entry, id view, id sender, id block) {
            if (take(command, view, sender)) return;
            if (original) ((void (*)(id, SEL, id, id, id, id, id))original)(self_, selector, command, entry, view, sender, block);
        };
    });
}

static void AutoACHookRouter(NSString *cls) {
    AutoACHook(cls, @"handleCommand:entry:fromView:sender:", NO, "B", ^id(IMP original, SEL selector) {
        return ^BOOL(id self_, id command, id entry, id view, id sender) {
            if (self_ && original) { gACRouter = self_; gACRouterOrig = original; }
            if (AutoACQueueHandleCommand(command)) return YES;
            if (AutoACPlaylistDownloadHandleCommand(command, view, sender, NO)) return YES;
            return original ? ((BOOL (*)(id, SEL, id, id, id, id))original)(self_, selector, command, entry, view, sender) : NO;
        };
    });
    AutoACHook(cls, @"handleCommand:entry:fromView:sender:completionBlock:", NO, "B", ^id(IMP original, SEL selector) {
        return ^BOOL(id self_, id command, id entry, id view, id sender, id block) {
            if (AutoACQueueHandleCommand(command)) return YES;
            if (AutoACPlaylistDownloadHandleCommand(command, view, sender, NO)) return YES;
            return original ? ((BOOL (*)(id, SEL, id, id, id, id, id))original)(self_, selector, command, entry, view, sender, block) : NO;
        };
    });
}

static BOOL AutoACTitleIsDownload(NSString *t) {
    NSString *low = [t.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (low.length == 0 || low.length > 24) return NO;
    for (NSString *bad in @[@"đã ", @"xoá", @"xóa", @"remove", @"delete", @"downloaded", @"downloading", @"đang"]) if ([low containsString:bad]) return NO;
    return [low isEqualToString:@"tải xuống"] || [low isEqualToString:@"download"] || [low hasPrefix:@"tải xuống "] || [low hasPrefix:@"download "];
}

void AutoACInstallMenuQueueHook(void) {
    // Lớp 1: menu … dựng bằng YTMenuController — thay hành động của mục "Tải xuống" và "Phát tiếp theo / cuối cùng trong danh sách chờ"
    Class mc = NSClassFromString(@"YTMenuController");
    SEL sel = NSSelectorFromString(@"actionsForRenderers:fromView:entry:shouldLogItems:firstResponder:");
    Method m = mc ? class_getInstanceMethod(mc, sel) : NULL;
    const char *types = m ? method_getTypeEncoding(m) : NULL;
    if (types && types[0] == '@' && strstr(types, "@16@24@32B40")) {
        AutoACHook(@"YTMenuController", @"actionsForRenderers:fromView:entry:shouldLogItems:firstResponder:", NO, "@",
                   ^id(IMP original, SEL selector) {
            return ^id(id self_, id renderers, id view, id entry, BOOL log, id responder) {
                BOOL queueOn = [kPrefs boolForKey:kLocalQueueKey];
                BOOL dlOn = [kPrefs boolForKey:kPlayerButtonKey];
                if (queueOn) AutoACQueuePrepareRenderers(renderers);
                id result = ((id (*)(id, SEL, id, id, id, BOOL, id))original)(self_, selector, renderers, view, entry, log, responder);
                if ((!queueOn && !dlOn) || ![result isKindOfClass:NSArray.class] || [(NSArray *)result count] == 0) return result;
                @try {
                    // loại mục: 1 = phát tiếp theo, 2 = phát cuối, 3 = tải xuống
                    NSMutableArray<NSNumber *> *kinds = [NSMutableArray array];
                    BOOL any = NO;
                    for (id a in (NSArray *)result) {
                        NSString *title = AutoACActionTitle(a);
                        NSString *low = title.lowercaseString;
                        NSInteger kind = 0;
                        if (queueOn && ([low containsString:@"danh sách chờ"] || [low containsString:@"queue"] || [low containsString:@"hàng đợi"])) {
                            BOOL next = [low containsString:@"tiếp theo"] || [low containsString:@"next"];
                            BOOL last = [low containsString:@"cuối"] || [low containsString:@"last"] || [low containsString:@"end"] || [low containsString:@"add to"];
                            kind = next ? 1 : (last ? 2 : 0);
                        } else if (dlOn && AutoACTitleIsDownload(title)) {
                            kind = 3;
                        }
                        [kinds addObject:@(kind)];
                        if (kind) any = YES;
                    }
                    {
                        NSMutableArray<NSString *> *ts = [NSMutableArray array];
                        for (id a in (NSArray *)result) { NSString *t = AutoACActionTitle(a); if (t.length > 28) t = [t substringToIndex:28]; [ts addObject:t ?: @""]; if (ts.count >= 10) break; }
                        AutoACEvent(AutoACT(@"Menu …: %lu mục [%@] · mục nhận ra %@"), (unsigned long)[(NSArray *)result count], [ts componentsJoinedByString:@" | "], any ? AutoACT(@"có") : AutoACT(@"không"));
                    }
                    BOOL hasDLWord = NO;
                    for (id a in (NSArray *)result) { NSString *lt = AutoACActionTitle(a).lowercaseString; if ([lt containsString:@"tải xuống"] || [lt containsString:@"download"] || [lt containsString:@"đã tải"]) { hasDLWord = YES; break; } }
                    BOOL injectDL = dlOn && !hasDLWord;   // YouTube ẩn mục Tải xuống ở một số video: tự thêm mục của AutoAC
                    if (!any && !injectDL) return result;
                    NSString *vid = nil;
                    NSHashTable *seen = [NSHashTable weakObjectsHashTable];
                    NSInteger budget = 600;
                    if ([renderers isKindOfClass:NSArray.class]) {
                        for (id r in (NSArray *)renderers) {
                            BOOL q = NO;
                            NSString *v = AutoACFindVideoID(r, 0, seen, &budget, &q);
                            if (v && (!vid || q)) vid = v;
                        }
                    }
                    AutoACEvent(AutoACT(@"Menu …: mã video %@"), vid.length ? vid : AutoACT(@"không tìm được"));
                    if (vid.length == 0) return result;   // không biết video nào: giữ nguyên, lớp 2 (lệnh) vẫn có thể xử lý
                    NSMutableArray *actions = [(NSArray *)result mutableCopy];
                    NSInteger lastQueueIdx = -1;
                    NSString *captured = [vid copy];
                    for (NSUInteger i = 0; i < actions.count; i++) {
                        NSInteger kind = kinds[i].integerValue;
                        if (kind == 0) continue;
                        id a = actions[i];
                        id replacement = nil;
                        if (kind == 3) {
                            replacement = AutoACMakeSheetAction(a, AutoACActionTitle(a), ^(id action) { AutoACOpenDownloadFromMenu(captured, view); });
                        } else {
                            BOOL wantNext = (kind == 1);
                            replacement = AutoACMakeSheetAction(a, AutoACActionTitle(a), ^(id action) { AutoACQueueAddID(captured, wantNext); });
                            if (replacement) lastQueueIdx = (NSInteger)i;
                        }
                        if (replacement) actions[i] = replacement;
                    }
                    if (injectDL && actions.count) {
                        id dlItem = AutoACMakeSheetAction(actions[0], AutoACT(@"Tải xuống"), ^(id action) { AutoACOpenDownloadFromMenu(captured, view); });
                        if (dlItem) {
                            NSUInteger at = lastQueueIdx >= 0 ? (NSUInteger)lastQueueIdx + 1 : MIN((NSUInteger)1, actions.count);
                            [actions insertObject:dlItem atIndex:at];
                            AutoACEvent(@"Menu …: YouTube không có mục Tải xuống, đã thêm mục của AutoAC");
                        }
                    }
                    if (lastQueueIdx >= 0) {
                        id viewItem = AutoACMakeSheetAction(actions[lastQueueIdx], AutoACT(@"Danh sách chờ"), ^(id action) { AutoACQueueShow(); });
                        if (viewItem) [actions insertObject:viewItem atIndex:(NSUInteger)lastQueueIdx + 1];
                    }
                    return [result isKindOfClass:NSMutableArray.class] ? ({ [(NSMutableArray *)result setArray:actions]; result; }) : [actions copy];
                } @catch (NSException *e) {
                    return result;
                }
            };
        });
        AutoACTrace("menu hook installed");
    }
    // Lớp 2: bắt thẳng lệnh khi bấm (phòng khi lớp 1 không nhận ra mục hoặc không tìm được mã video)
    AutoACHookCommandVoid(@"YTQueueAddMenuItemCommandHandlerImpl", ^BOOL(id c, id v, id s) { return AutoACQueueHandleCommand(c); });
    AutoACHookCommandVoid(@"YTQueueAddMenuItemCommandHandler", ^BOOL(id c, id v, id s) { return AutoACQueueHandleCommand(c); });
    AutoACHookCommandVoid(@"YTGetWatchNextQueueAddCommandHandlerImpl", ^BOOL(id c, id v, id s) { return AutoACQueueHandleCommand(c); });
    AutoACHookCommandVoid(@"YTGetWatchNextQueueAddCommandHandler", ^BOOL(id c, id v, id s) { return AutoACQueueHandleCommand(c); });
    AutoACHookRouter(@"YTCommandRouter");
    AutoACHookRouter(@"YTAccountScopedCommandRouter");
    AutoACHookCommandVoid(@"YTOfflinePlaylistEndpointCommandHandlerImpl", ^BOOL(id c, id v, id s) { return AutoACPlaylistDownloadHandleCommand(c, v, s, YES); });
    AutoACHookCommandVoid(@"YTOfflinePlaylistEndpointCommandHandler", ^BOOL(id c, id v, id s) { return AutoACPlaylistDownloadHandleCommand(c, v, s, YES); });
    AutoACHookCommandVoid(@"YTOfflineVideoEndpointCommandHandlerImpl", ^BOOL(id c, id v, id s) { return AutoACDownloadHandleCommand(c, v, s); });
    AutoACHookCommandVoid(@"YTOfflineVideoEndpointCommandHandler", ^BOOL(id c, id v, id s) { return AutoACDownloadHandleCommand(c, v, s); });
    AutoACTrace("menu command hooks installed");
}

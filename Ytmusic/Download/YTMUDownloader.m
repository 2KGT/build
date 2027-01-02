// Downloads without FFmpeg: ask youtubei for a direct M4A stream, then fetch it in pieces.
// Approach taken from AutoAC (GPL-3.0).
#import "YTMUDownloader.h"
#import "YTMDownloads.h"
#import <Photos/Photos.h>
#import "Ytmusic.h"

static NSString *const kUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";

static BOOL gBusy;              // main thread only
static volatile int gStop;      // 0 chạy, 1 tạm dừng, 2 huỷ
static NSMutableArray<NSMutableDictionary *> *gJobs; // main thread only
static NSInteger gViewers;      // số khung trạng thái đang hiện trên màn hình
static NSString *const kPending = @"YTMUPending";

UIWindow *YTMUWindow(void) {
    UIWindow *any = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow) return window;
            if (!any && !window.hidden) any = window;
        }
    }
    return any;
}

static UIViewController *topController(void) {
    UIViewController *top = YTMUWindow().rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

@interface YTMUDownloader ()
+ (void)bannerTapped;
+ (void)closePage;
+ (void)save;
+ (void)pump;
+ (NSURL *)partFor:(NSString *)videoID;
+ (NSMutableDictionary *)jobFor:(NSString *)videoID;
@end

void YTMUMenu(NSString *title, NSString *message, NSArray<NSString *> *choices, void (^picked)(NSInteger index)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title.uppercaseString message:message preferredStyle:UIAlertControllerStyleAlert];
    @try {
        NSDictionary *style = @{NSForegroundColorAttributeName: UIColor.systemRedColor, NSFontAttributeName: [UIFont boldSystemFontOfSize:17]};
        [alert setValue:[[NSAttributedString alloc] initWithString:title.uppercaseString attributes:style] forKey:@"attributedTitle"];
    } @catch (NSException *e) {}
    [choices enumerateObjectsUsingBlock:^(NSString *choice, NSUInteger i, BOOL *stop) {
        [alert addAction:[UIAlertAction actionWithTitle:choice style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { picked(i); }]];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"CANCEL") style:UIAlertActionStyleCancel handler:nil]];
    [topController() presentViewController:alert animated:YES completion:nil];
}

// Thông báo nổi ở đầu màn hình, không chặn thao tác. seconds = 0: giữ tới khi có thông báo mới.
static UIButton *gBanner;

static void changed(void) { [NSNotificationCenter.defaultCenter postNotificationName:@"YTMUDownloadStatus" object:nil]; }

static void banner(NSString *text, NSTimeInterval seconds, BOOL announce) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = YTMUWindow();
        static NSUInteger serial;
        NSUInteger mine = ++serial;
        if (!gBanner) {
            gBanner = [UIButton buttonWithType:UIButtonTypeCustom];
            gBanner.backgroundColor = UIColor.secondarySystemBackgroundColor;
            gBanner.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            gBanner.titleLabel.numberOfLines = 2;
            gBanner.titleLabel.textAlignment = NSTextAlignmentCenter;
            [gBanner setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
            gBanner.layer.cornerRadius = 22;
            [gBanner addTarget:YTMUDownloader.class action:@selector(bannerTapped) forControlEvents:UIControlEventTouchUpInside];
        }
        [gBanner setTitle:text forState:UIControlStateNormal];
        gBanner.accessibilityLabel = text;
        gBanner.accessibilityHint = @"Chạm hai lần để mở trang Tải xuống";
        gBanner.frame = CGRectMake(24, window.safeAreaInsets.top + 4, window.bounds.size.width - 48, 44);
        if (gViewers > 0) [gBanner removeFromSuperview]; // đang xem trạng thái rồi
        else [window addSubview:gBanner];
        if (announce) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
        if (seconds > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (mine == serial) [gBanner removeFromSuperview];
        });
    });
}

static void showMessage(NSString *text) { banner(text, 3, YES); }

static void exportToFiles(NSURL *file) {
    UIViewController *top = topController();
    UIViewController *picker;
    if (@available(iOS 14.0, *)) {
        picker = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[file] asCopy:YES];
    } else {
        UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
        share.popoverPresentationController.sourceView = top.view;
        picker = share;
    }
    [top presentViewController:picker animated:YES completion:nil];
}

// Call from a background queue only.
static NSData *fetch(NSURLRequest *request, NSInteger *status) {
    __block NSData *result = nil;
    __block NSInteger code = 0;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            result = data;
            if ([response isKindOfClass:NSHTTPURLResponse.class]) code = ((NSHTTPURLResponse *)response).statusCode;
            dispatch_semaphore_signal(done);
        }];
    [task resume];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((request.timeoutInterval + 3) * NSEC_PER_SEC)))) {
        [task cancel];
        return nil;
    }
    if (status) *status = code;
    return result;
}

static NSDictionary *api(NSString *path, NSDictionary *extra, NSString *visitor) {
    NSMutableDictionary *client = [@{
        @"clientName": @"VISIONOS", @"clientVersion": @"1.02",
        @"osName": @"visionOS", @"osVersion": @"26.5.23O471",
        @"deviceMake": @"Apple", @"deviceModel": @"RealityDevice17,1",
        @"userAgent": kUA, @"hl": @"en", @"gl": @"US"} mutableCopy];
    if (visitor.length) client[@"visitorData"] = visitor;
    NSMutableDictionary *body = [@{@"context": @{@"client": client}} mutableCopy];
    [body addEntriesFromDictionary:extra];

    NSURL *url = [NSURL URLWithString:[@"https://youtubei.googleapis.com/youtubei/v1/" stringByAppendingString:path]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    request.timeoutInterval = 10;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:kUA forHTTPHeaderField:@"User-Agent"];
    if (visitor.length) [request setValue:visitor forHTTPHeaderField:@"X-Goog-Visitor-Id"];

    NSInteger status = 0;
    NSData *data = fetch(request, &status);
    YTMULog(@"API %@: HTTP %ld, %lu byte", [path componentsSeparatedByString:@"?"].firstObject, (long)status, (unsigned long)data.length);
    id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [json isKindOfClass:NSDictionary.class] ? json : nil;
}

static NSDictionary *bestAudio(NSDictionary *player) {
    NSDictionary *best = nil;
    for (NSDictionary *f in player[@"streamingData"][@"adaptiveFormats"]) {
        if (![f[@"mimeType"] hasPrefix:@"audio/mp4"] || ![f[@"url"] isKindOfClass:NSString.class]) continue;
        if ([f[@"isDrc"] boolValue]) continue;
        if (!best || [f[@"bitrate"] longLongValue] > [best[@"bitrate"] longLongValue]) best = f;
    }
    return best;
}

static NSDictionary *playerInfo(NSString *videoID) {
    NSDictionary *visit = api(@"guide?prettyPrint=false&fields=responseContext.visitorData", @{}, nil);
    NSString *visitor = visit[@"responseContext"][@"visitorData"];
    return api(@"player?prettyPrint=false", @{@"videoId": videoID ?: @"", @"contentCheckOk": @YES, @"racyCheckOk": @YES}, visitor);
}

static NSString *largestThumbnail(NSDictionary *player) {
    return [player[@"videoDetails"][@"thumbnail"][@"thumbnails"] lastObject][@"url"];
}

static BOOL downloadFile(NSURL *source, long long total, NSURL *dest, void (^progress)(float)) {
    long long have = [[NSFileManager.defaultManager attributesOfItemAtPath:dest.path error:nil] fileSize];
    if (total <= 0 || have > total) have = 0;
    if (!have) [NSFileManager.defaultManager createFileAtPath:dest.path contents:nil attributes:nil];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:dest.path];
    if (!handle) return NO;
    [handle seekToEndOfFile];
    const long long chunk = 1024 * 1024;
    long long offset = have;
    BOOL finished = total > 0 && offset == total;
    while (!finished && !gStop) {
        long long end = (total > 0 ? MIN(offset + chunk, total) : offset + chunk) - 1;
        NSData *piece = nil;
        for (int attempt = 0; attempt < 4 && !piece && !gStop; attempt++) {
            // The video servers sometimes refuse one of the two range styles, so alternate.
            BOOL inURL = attempt % 2 == 1;
            NSString *range = [NSString stringWithFormat:@"%lld-%lld", offset, end];
            NSURL *url = inURL ? [NSURL URLWithString:[source.absoluteString stringByAppendingFormat:@"&range=%@", range]] : source;
            NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
            if (!inURL) [request setValue:[@"bytes=" stringByAppendingString:range] forHTTPHeaderField:@"Range"];
            [request setValue:kUA forHTTPHeaderField:@"User-Agent"];
            request.timeoutInterval = 45;
            NSInteger status = 0;
            NSData *data = fetch(request, &status);
            if (data.length && (status == 206 || (status == 200 && (inURL || offset == 0)))) {
                piece = data;
                if (!inURL && status == 200) finished = YES; // the server sent the whole file
            }
        }
        if (!piece) {
            YTMULog(@"Máy chủ từ chối đoạn từ byte %lld", offset);
            break;
        }
        @try { [handle writeData:piece]; }
        @catch (NSException *e) { finished = NO; break; }
        offset += piece.length;
        if (total > 0) progress((float)offset / total);
        if (total > 0 ? offset >= total : (long long)piece.length < chunk) finished = YES;
    }
    [handle closeFile];
    return finished && !gStop;
}

static NSString *safeName(NSString *name) {
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\n\r\t"];
    NSString *s = [[name componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
    if (s.length > 80) s = [s substringWithRange:[s rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 80)]];
    return s.length ? s : @"YouTube Music";
}

@implementation YTMUDownloader

+ (void)bannerTapped {
    [gBanner removeFromSuperview];
    UIViewController *top = topController();
    if ([top isKindOfClass:UINavigationController.class] &&
        [((UINavigationController *)top).viewControllers.firstObject isKindOfClass:YTMDownloads.class]) return;
    YTMDownloads *page = [YTMDownloads new];
    page.title = LOC(@"DOWNLOADS");
    page.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:YTMUDownloader.class action:@selector(closePage)];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
    [top presentViewController:nav animated:YES completion:nil];
}

+ (void)closePage { [topController() dismissViewControllerAnimated:YES completion:nil]; }

+ (void)notify:(NSString *)text { showMessage(text); }

+ (NSArray<NSDictionary *> *)jobs { return [gJobs copy] ?: @[]; }

+ (void)save {
    NSMutableArray *list = [NSMutableArray array];
    for (NSDictionary *job in gJobs) {
        NSMutableDictionary *copy = [job mutableCopy];
        [copy removeObjectForKey:@"progress"];
        [list addObject:copy];
    }
    [NSUserDefaults.standardUserDefaults setObject:list forKey:kPending];
    changed();
}

+ (NSURL *)partFor:(NSString *)videoID {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *dir = [support URLByAppendingPathComponent:@"YTMUPartial" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir URLByAppendingPathComponent:[videoID stringByAppendingString:@".part"]];
}

+ (NSMutableDictionary *)jobFor:(NSString *)videoID {
    for (NSMutableDictionary *job in gJobs) if ([job[@"id"] isEqualToString:videoID]) return job;
    return nil;
}

+ (void)downloadAudio:(NSString *)videoID name:(NSString *)name coverURL:(NSString *)coverURL toFiles:(BOOL)toFiles {
    if (!videoID.length) return;
    [self restore]; // nạp lượt dở trước, không ghi đè mất
    if ([self jobFor:videoID]) { showMessage(@"Bài này đã có trong danh sách tải"); return; }
    [gJobs addObject:[@{@"id": videoID, @"name": name ?: @"", @"cover": coverURL ?: @"", @"files": @(toFiles)} mutableCopy]];
    if (gBusy) showMessage(@"Đã thêm vào hàng đợi");
    [self save];
    [self pump];
}

// Mở lại app: tải tiếp các lượt còn dở. Quá 3 lần dở dang thì chờ người dùng bấm thử lại.
+ (void)restore {
    if (gJobs) return;
    gJobs = [NSMutableArray array];
    for (NSDictionary *saved in [NSUserDefaults.standardUserDefaults arrayForKey:kPending]) {
        NSMutableDictionary *job = [saved mutableCopy];
        if ([job[@"tries"] integerValue] >= 3) job[@"error"] = @"Bị ngắt nhiều lần";
        [gJobs addObject:job];
    }
    [self pump];
}

+ (void)pause:(NSString *)videoID {
    NSMutableDictionary *job = [self jobFor:videoID];
    job[@"paused"] = @YES;
    if ([job[@"running"] boolValue]) gStop = 1;
    [self save];
}

+ (void)resume:(NSString *)videoID {
    NSMutableDictionary *job = [self jobFor:videoID];
    [job removeObjectForKey:@"paused"];
    [job removeObjectForKey:@"error"];
    [job removeObjectForKey:@"tries"];
    [self save];
    [self pump];
}

+ (void)cancel:(NSString *)videoID {
    NSMutableDictionary *job = [self jobFor:videoID];
    if (!job) return;
    if ([job[@"running"] boolValue]) gStop = 2;
    else [NSFileManager.defaultManager removeItemAtURL:[self partFor:videoID] error:nil];
    [gJobs removeObject:job];
    [self save];
}

+ (void)pump {
    if (gBusy) return;
    NSMutableDictionary *job = nil;
    for (NSMutableDictionary *j in gJobs) {
        [j removeObjectForKey:@"running"]; // cờ cũ còn lại sau khi app bị thoát
        if (!job && ![j[@"paused"] boolValue] && !j[@"error"]) job = j;
    }
    if (!job) { changed(); return; }
    gBusy = YES;
    gStop = 0;
    job[@"running"] = @YES;
    job[@"tries"] = @([job[@"tries"] integerValue] + 1);
    [self save];
    banner(@"Đang tải… (chạm để xem)", 0, YES);

    NSString *videoID = job[@"id"], *name = job[@"name"], *coverURL = job[@"cover"];
    BOOL toFiles = [job[@"files"] boolValue];
    long long oldSize = [job[@"size"] longLongValue];
    NSURL *part = [self partFor:videoID];

    // Gọi ở luồng nền khi lượt này kết thúc.
    void (^finish)(NSString *, NSURL *) = ^(NSString *error, NSURL *out) {
        dispatch_async(dispatch_get_main_queue(), ^{
            gBusy = NO;
            [job removeObjectForKey:@"running"];
            [job removeObjectForKey:@"tries"];
            if (out) {
                [gJobs removeObject:job];
                banner(toFiles ? @"Đã tải xong, chọn nơi lưu" : @"Đã tải xong (chạm để xem)", 3, YES);
                [NSNotificationCenter.defaultCenter postNotificationName:@"ReloadDataNotification" object:nil];
                if (toFiles) exportToFiles(out);
            } else if (gStop == 2) {
                [NSFileManager.defaultManager removeItemAtURL:part error:nil];
                banner(@"Đã huỷ tải", 2, YES);
            } else if (gStop == 1) {
                banner(@"Đã tạm dừng (chạm để xem)", 2, YES);
            } else {
                job[@"error"] = error ?: LOC(@"OOPS");
                banner(@"Tải thất bại (chạm để xem)", 3, YES);
            }
            [self save];
            [self pump];
        });
    };

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *player = playerInfo(videoID);
        NSDictionary *audio = bestAudio(player);
        YTMULog(@"Luồng âm thanh %@: itag=%@ size=%@ %@", videoID, audio[@"itag"], audio[@"contentLength"],
                player[@"playabilityStatus"][@"reason"] ?: @"");
        if (!audio) {
            NSString *reason = player[@"playabilityStatus"][@"reason"];
            finish(reason.length ? reason : LOC(@"LINK_NOT_FOUND"), nil);
            return;
        }
        NSFileManager *fm = NSFileManager.defaultManager;
        long long total = [audio[@"contentLength"] longLongValue];
        if (oldSize != total) [fm removeItemAtURL:part error:nil]; // khác luồng: tải lại từ đầu
        NSDictionary *info = player[@"videoDetails"];
        NSString *author = [info[@"author"] stringByReplacingOccurrencesOfString:@" - Topic" withString:@""];
        NSString *fallback = info[@"title"] ? [NSString stringWithFormat:@"%@ - %@", author, info[@"title"]] : videoID;
        NSString *base = safeName(name.length ? name : fallback);
        dispatch_async(dispatch_get_main_queue(), ^{
            job[@"size"] = @(total);
            job[@"name"] = base;
            [self save];
        });

        BOOL ok = downloadFile([NSURL URLWithString:audio[@"url"]], total, part, ^(float p) {
            dispatch_async(dispatch_get_main_queue(), ^{
                job[@"progress"] = @(p);
                changed();
                banner([NSString stringWithFormat:@"Đang tải %d%% (chạm để xem)", (int)(p * 100)], 0, NO);
            });
        });

        NSURL *documents = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *folder = toFiles ? [NSURL fileURLWithPath:NSTemporaryDirectory()]
                                : [documents URLByAppendingPathComponent:@"Ytmusic" isDirectory:YES];
        [fm createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        NSURL *out = [folder URLByAppendingPathComponent:[base stringByAppendingString:@".m4a"]];
        if (ok) {
            [fm removeItemAtURL:out error:nil]; // tải lại thì thay bản cũ
            ok = [fm moveItemAtURL:part toURL:out error:nil];
        }
        YTMULog(@"Tải %@: %@", videoID, ok ? @"xong" : gStop ? @"dừng" : @"THẤT BẠI");
        if (ok && !toFiles) {
            NSString *art = coverURL.length ? coverURL : largestThumbnail(player);
            NSData *cover = art.length ? [NSData dataWithContentsOfURL:[NSURL URLWithString:art]] : nil;
            UIImage *image = cover ? [UIImage imageWithData:cover] : nil;
            if (image) [UIImagePNGRepresentation(image) writeToURL:[folder URLByAppendingPathComponent:[base stringByAppendingString:@".png"]] atomically:YES];
        }
        finish(nil, ok ? out : nil);
    });
}

+ (void)saveCoverForVideoID:(NSString *)videoID toFiles:(BOOL)toFiles {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [self saveImage:largestThumbnail(playerInfo(videoID)) toFiles:toFiles];
    });
}

+ (void)saveImage:(NSString *)imageURL toFiles:(BOOL)toFiles {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *data = imageURL.length ? [NSData dataWithContentsOfURL:[NSURL URLWithString:imageURL]] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImage *image = data ? [UIImage imageWithData:data] : nil;
            if (!image) { showMessage(LOC(@"OOPS")); return; }

            if (toFiles) {
                NSURL *file = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"cover.png"];
                [UIImagePNGRepresentation(image) writeToURL:file atomically:YES];
                exportToFiles(file);
                return;
            }

            // Saving to Photos kills the app when its Info.plist has no usage text.
            if ([NSBundle.mainBundle objectForInfoDictionaryKey:@"NSPhotoLibraryAddUsageDescription"] ||
                [NSBundle.mainBundle objectForInfoDictionaryKey:@"NSPhotoLibraryUsageDescription"]) {
                [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                    [PHAssetChangeRequest creationRequestForAssetFromImage:image];
                } completionHandler:^(BOOL saved, NSError *error) {
                    dispatch_async(dispatch_get_main_queue(), ^{ showMessage(saved ? LOC(@"SAVED_TO_PHOTOS") : LOC(@"OOPS")); });
                }];
                return;
            }
            UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[image] applicationActivities:nil];
            share.excludedActivityTypes = @[UIActivityTypeSaveToCameraRoll];
            UIViewController *top = topController();
            share.popoverPresentationController.sourceView = top.view;
            [top presentViewController:share animated:YES completion:nil];
        });
    });
}

@end

@implementation YTMUStatusView

- (void)didMoveToWindow {
    [super didMoveToWindow];
    BOOL visible = self.window != nil;
    if (visible == self.counted) return;
    self.counted = visible;
    gViewers += visible ? 1 : -1;
    if (visible) [gBanner removeFromSuperview];
}

- (UIButton *)button:(NSString *)symbol label:(NSString *)label action:(SEL)action row:(NSInteger)row {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    b.tintColor = UIColor.labelColor;
    b.accessibilityLabel = label;
    b.tag = row;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (CGFloat)reload:(CGFloat)width {
    for (UIView *v in self.subviews) [v removeFromSuperview];
    self.jobs = [YTMUDownloader jobs];
    NSByteCountFormatter *bytes = [NSByteCountFormatter new];
    CGFloat y = 8;
    for (NSUInteger i = 0; i < self.jobs.count; i++) {
        NSDictionary *job = self.jobs[i];
        BOOL stopped = [job[@"paused"] boolValue] || job[@"error"];
        float p = [job[@"progress"] floatValue];
        long long size = [job[@"size"] longLongValue];

        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(16, y, width - 32, 76)];
        card.backgroundColor = UIColor.secondarySystemBackgroundColor;
        card.layer.cornerRadius = 14;
        CGFloat w = card.bounds.size.width - 112;

        UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, w, 20)];
        name.text = [job[@"name"] length] ? job[@"name"] : job[@"id"];
        name.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        name.textColor = UIColor.labelColor;

        UIProgressView *bar = [[UIProgressView alloc] initWithFrame:CGRectMake(14, 39, w, 4)];
        bar.progress = p;
        bar.progressTintColor = UIColor.systemRedColor;

        UILabel *detail = [[UILabel alloc] initWithFrame:CGRectMake(14, 50, w, 18)];
        detail.font = [UIFont systemFontOfSize:12];
        detail.textColor = job[@"error"] ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
        if (job[@"error"]) detail.text = job[@"error"];
        else if ([job[@"paused"] boolValue]) detail.text = @"Đã tạm dừng";
        else if (![job[@"running"] boolValue]) detail.text = @"Đang chờ";
        else if (!size) detail.text = @"Đang lấy liên kết…";
        else detail.text = [NSString stringWithFormat:@"%d%% · %@ / %@", (int)(p * 100),
                            [bytes stringFromByteCount:(long long)(p * size)], [bytes stringFromByteCount:size]];

        UIButton *toggle = [self button:job[@"error"] ? @"arrow.clockwise" : stopped ? @"play.fill" : @"pause.fill"
                                  label:stopped ? @"Tải tiếp" : @"Tạm dừng" action:@selector(toggle:) row:i];
        toggle.frame = CGRectMake(card.bounds.size.width - 92, 16, 44, 44);
        UIButton *cancel = [self button:@"xmark" label:@"Huỷ tải" action:@selector(cancelJob:) row:i];
        cancel.frame = CGRectMake(card.bounds.size.width - 48, 16, 44, 44);

        for (UIView *v in @[name, bar, detail, toggle, cancel]) [card addSubview:v];
        [self addSubview:card];
        y += 84;
    }
    return self.jobs.count ? y : 0;
}

- (void)toggle:(UIButton *)sender {
    NSDictionary *job = self.jobs[sender.tag];
    if ([job[@"paused"] boolValue] || job[@"error"]) [YTMUDownloader resume:job[@"id"]];
    else [YTMUDownloader pause:job[@"id"]];
}

- (void)cancelJob:(UIButton *)sender { [YTMUDownloader cancel:self.jobs[sender.tag][@"id"]]; }

@end

__attribute__((constructor)) static void restoreDownloads(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [YTMUDownloader restore]; });
}

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "YTMUDownloader.h"
#import "Ytmusic.h"

static BOOL YTMU(NSString *key) {
    NSDictionary *YTMUltimateDict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
    return [YTMUltimateDict[key] boolValue];
}

// Show what failed instead of letting the app close.
static void ytmuReport(NSException *e) {
    YTMULog(@"Lỗi tải %@: %@", e.name, e.reason);
    NSString *text = [NSString stringWithFormat:@"%@: %@\n%@", e.name, e.reason, [e.callStackSymbols componentsJoinedByString:@"\n"]];
    [UIPasteboard generalPasteboard].string = text;
    UIViewController *top = YTMUWindow().rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Lỗi tải (đã sao chép)" message:e.reason preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}

@interface UIView ()
- (UIViewController *)_viewControllerForAncestor;
@end

@interface ELMTouchCommandPropertiesHandler : NSObject
- (void)downloadAudio:(YTPlayerViewController *)playerResponse;
- (void)downloadCoverImage:(YTPlayerViewController *)playerResponse;
@end

// Tên selector khác nhau giữa các phiên bản YouTube Music: hỏi trước rồi mới gọi.
static id ytmuGet(id object, NSArray<NSString *> *names) {
    for (NSString *name in names) {
        SEL sel = NSSelectorFromString(name);
        if (![object respondsToSelector:sel]) continue;
        id value = ((id (*)(id, SEL))objc_msgSend)(object, sel);
        if (value) return value;
    }
    return nil;
}

static NSString *ytmuVideoID(id playerVC) {
    id value = ytmuGet(playerVC, @[@"currentVideoID", @"contentVideoID"])
        ?: ytmuGet(ytmuGet(playerVC, @[@"activeVideo"]), @[@"videoID"]);
    return [value isKindOfClass:NSString.class] ? value : nil;
}

// Thông tin bài trong app (ảnh bìa vuông). Không có thì bộ tải tự hỏi YouTube.
static YTIVideoDetails *ytmuDetails(id playerVC) {
    NSArray *names = @[@"contentPlayerResponse", @"playerResponse"];
    id response = ytmuGet(playerVC, names) ?: ytmuGet(ytmuGet(playerVC, @[@"activeVideo"]), names);
    return ytmuGet(ytmuGet(response, @[@"playerData"]), @[@"videoDetails"]);
}

%hook ELMTouchCommandPropertiesHandler
- (void)handleTap {
    @try {

    if (class_getInstanceVariable([self class], "_controller") == NULL) {
        return %orig;
    }


    if (class_getInstanceVariable([self class], "_tapRecognizer") == NULL) {
        return %orig;
    }

    ELMNodeController *node = [self valueForKey:@"_controller"];
    UIGestureRecognizer *tapRecognizer = [self valueForKey:@"_tapRecognizer"];

    if (node.key.length) YTMULog(@"Chạm nút %@ ở %@", node.key, NSStringFromClass([tapRecognizer.view._viewControllerForAncestor class]));

    if (![node.key isEqualToString:@"music_download_badge_1"]) {
        return %orig;
    }

    if (![tapRecognizer.view._viewControllerForAncestor isKindOfClass:%c(YTMNowPlayingViewController)]) {
        return %orig;
    }

    YTMNowPlayingViewController *playingVC = (YTMNowPlayingViewController *)tapRecognizer.view._viewControllerForAncestor;
    YTMWatchViewController *watchVC = (YTMWatchViewController *)playingVC.parentViewController;
    YTPlayerViewController *playerVC = watchVC.playerViewController;
    YTMULog(@"Bấm nút tải: player=%@ video=%@", NSStringFromClass([playerVC class]), ytmuVideoID(playerVC));
    if (ytmuVideoID(playerVC)) {
        NSDictionary *settings = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
        NSMutableArray<NSString *> *choices = [NSMutableArray array];
        if (YTMU(@"downloadAudio")) [choices addObject:LOC(@"DOWNLOAD_AUDIO")];
        if (YTMU(@"downloadCoverImage")) [choices addObject:LOC(@"DOWNLOAD_COVER")];
        if (!settings[@"copyLink"] || [settings[@"copyLink"] boolValue]) [choices addObject:@"Sao chép liên kết"];
        if (!choices.count) return %orig;

        void (^run)(NSString *) = ^(NSString *choice) {
            @try {
                if ([choice isEqualToString:LOC(@"DOWNLOAD_AUDIO")]) [self downloadAudio:playerVC];
                else if ([choice isEqualToString:LOC(@"DOWNLOAD_COVER")]) [self downloadCoverImage:playerVC];
                else {
                    UIPasteboard.generalPasteboard.string = [@"https://music.youtube.com/watch?v=" stringByAppendingString:ytmuVideoID(playerVC)];
                    [YTMUDownloader notify:@"Đã sao chép liên kết"];
                }
            } @catch (NSException *e) {
                ytmuReport(e);
            }
        };
        if (choices.count > 1) YTMUMenu(LOC(@"SELECT_ACTION"), nil, choices, ^(NSInteger i) { run(choices[i]); });
        else run(choices.firstObject);
    } else {
        YTAlertView *alertView = [%c(YTAlertView) infoDialog];
        alertView.title = LOC(@"DONT_RUSH");
        alertView.subtitle = LOC(@"DONT_RUSH_DESC");
        [alertView show];
    }
    } @catch (NSException *e) {
        ytmuReport(e);
    }
}

%new
- (void)downloadAudio:(YTPlayerViewController *)playerVC {
    YTIVideoDetails *details = ytmuDetails(playerVC);
    YTIThumbnailDetails_Thumbnail *thumbnail = [details.thumbnail.thumbnailsArray lastObject];
    NSString *name = details.title.length ? [NSString stringWithFormat:@"%@ - %@", details.author, details.title] : nil;
    NSString *videoID = ytmuVideoID(playerVC), *cover = thumbnail.URL;
    NSInteger saveTo = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"][@"saveTo"] integerValue];
    if (saveTo) {
        [YTMUDownloader downloadAudio:videoID name:name coverURL:cover toFiles:saveTo == 2];
        return;
    }
    YTMUMenu(@"Lưu vào đâu?", @"Tab Tải xuống: nghe ngay trong app.\nTệp: tự chọn thư mục trên máy.", @[@"Tab Tải xuống của app", @"Tệp (chọn thư mục)"], ^(NSInteger i) {
        [YTMUDownloader downloadAudio:videoID name:name coverURL:cover toFiles:i == 1];
    });
}

%new
- (void)downloadCoverImage:(YTPlayerViewController *)playerVC {
    YTIThumbnailDetails_Thumbnail *thumbnail = [ytmuDetails(playerVC).thumbnail.thumbnailsArray lastObject];
    NSString *videoID = ytmuVideoID(playerVC);
    NSString *url = [thumbnail.URL stringByReplacingOccurrencesOfString:[NSString stringWithFormat:@"w%u-h%u-", thumbnail.width, thumbnail.width] withString:@"w2048-h2048-"];
    void (^save)(BOOL) = ^(BOOL toFiles) {
        if (url.length) [YTMUDownloader saveImage:url toFiles:toFiles];
        else [YTMUDownloader saveCoverForVideoID:videoID toFiles:toFiles];
    };
    NSInteger saveTo = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"][@"saveTo"] integerValue];
    if (saveTo) save(saveTo == 2);
    else YTMUMenu(@"Lưu ảnh bìa vào đâu?", nil, @[@"Ảnh", @"Tệp (chọn thư mục)"], ^(NSInteger i) { save(i == 1); });
}
%end

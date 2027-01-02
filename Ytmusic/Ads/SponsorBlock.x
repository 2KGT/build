#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "Ytmusic.h"

#define ytmuBool(key) [[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"][key] boolValue]
#define ytmuInt(key) [[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"][key] integerValue]

// Thông báo bỏ đoạn có nút bấm (YTMToastController bản mới đã bỏ hàm cũ, gọi vào là văng app).
@interface YTMUSkipToast : UIButton
@property (nonatomic, copy) void (^handler)(void);
+ (void)show:(NSString *)message action:(NSString *)action seconds:(NSInteger)seconds handler:(void (^)(void))handler;
@end

@implementation YTMUSkipToast
+ (void)show:(NSString *)message action:(NSString *)action seconds:(NSInteger)seconds handler:(void (^)(void))handler {
    UIWindow *window = nil;
    for (UIWindow *w in UIApplication.sharedApplication.windows) if (w.isKeyWindow) window = w;
    if (!window) return;
    static __weak YTMUSkipToast *previous;
    [previous removeFromSuperview];
    YTMUSkipToast *toast = [YTMUSkipToast buttonWithType:UIButtonTypeCustom];
    previous = toast;
    toast.handler = handler;
    toast.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.97];
    toast.layer.cornerRadius = 22;
    toast.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    toast.titleLabel.adjustsFontSizeToFitWidth = YES;
    [toast setTitle:[NSString stringWithFormat:@"%@  ·  %@", message, action] forState:UIControlStateNormal];
    toast.frame = CGRectMake(24, window.safeAreaInsets.top + 4, window.bounds.size.width - 48, 44);
    [toast addTarget:toast action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [window addSubview:toast];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(seconds, 3) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [toast removeFromSuperview]; });
}
- (void)tapped {
    [self removeFromSuperview];
    if (self.handler) self.handler();
}
@end

%hook YTPlayerViewController
%property (nonatomic, strong) NSMutableDictionary *sponsorBlockValues;

- (void)playbackController:(id)arg1 didActivateVideo:(id)arg2 withPlaybackData:(id)arg3 {
    %orig;

    if (!ytmuBool(@"sponsorBlock")) return;

    self.sponsorBlockValues = [NSMutableDictionary dictionary];

    NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"https://sponsor.ajay.app/api/skipSegments?videoID=%@&categories=%@", self.currentVideoID, @"%5B%22music_offtopic%22%5D"]]];

    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (!error) {
            NSDictionary *jsonResponse = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([NSJSONSerialization isValidJSONObject:jsonResponse]) {
                NSMutableDictionary *segments = [NSMutableDictionary dictionary];
                for (NSDictionary *segmentDict in jsonResponse) {
                    NSString *uuid = segmentDict[@"UUID"];
                    [segments setObject:@(1) forKey:uuid];
                }

                [self.sponsorBlockValues setObject:jsonResponse forKey:self.currentVideoID];
                [self.sponsorBlockValues setObject:segments forKey:@"segments"];
            }
        }
    }] resume];
}

- (void)singleVideo:(id)video currentVideoTimeDidChange:(id)time {
    %orig;

    [self skipSegment];
}

- (void)potentiallyMutatedSingleVideo:(id)video currentVideoTimeDidChange:(id)time {
    %orig;

    [self skipSegment];
}

%new
- (void)skipSegment {
    if (ytmuBool(@"sponsorBlock") && [NSJSONSerialization isValidJSONObject:self.sponsorBlockValues]) {
        NSDictionary *sponsorBlockValues = [self.sponsorBlockValues objectForKey:self.currentVideoID];
        NSMutableDictionary *segmentSkipValues = [self.sponsorBlockValues objectForKey:@"segments"];

        for (NSDictionary *jsonDictionary in sponsorBlockValues) {
            NSString *uuid = [jsonDictionary objectForKey:@"UUID"];
            NSNumber *segmentSkipValue = [segmentSkipValues objectForKey:uuid];

            if (segmentSkipValue && [segmentSkipValue isEqual:@(1)]
                && [[jsonDictionary objectForKey:@"category"] isEqual:@"music_offtopic"]
                && self.currentVideoMediaTime >= [[jsonDictionary objectForKey:@"segment"][0] floatValue]
                && self.currentVideoMediaTime <= ([[jsonDictionary objectForKey:@"segment"][1] floatValue] - 1)) {

                [segmentSkipValues setObject:@(0) forKey:uuid];
                [self.sponsorBlockValues setObject:segmentSkipValues forKey:@"segments"];

                float start = [[jsonDictionary objectForKey:@"segment"][0] floatValue];
                float end = [[jsonDictionary objectForKey:@"segment"][1] floatValue];
                NSInteger seconds = ytmuInt(@"sbDuration");
                void (^unskip)(void) = ^{ [self seekToTime:start]; };

                if (ytmuInt(@"sbSkipMode") == 0) {
                    [self seekToTime:end];
                    [YTMUSkipToast show:LOC(@"SEGMENT_SKIPPED") action:LOC(@"UNSKIP") seconds:seconds handler:unskip];
                } else {
                    [YTMUSkipToast show:LOC(@"FOUND_SEGMENT") action:LOC(@"SKIP") seconds:seconds handler:^{
                        [self seekToTime:end];
                        [YTMUSkipToast show:LOC(@"SEGMENT_SKIPPED") action:LOC(@"UNSKIP") seconds:seconds handler:unskip];
                    }];
                }
            }
        }
    }
}
%end

%ctor {
    NSMutableDictionary *mutableDict = [NSMutableDictionary dictionaryWithDictionary:[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"]];

    if (mutableDict[@"sbSkipMode"] == nil) {
        [mutableDict setObject:@(0) forKey:@"sbSkipMode"];
    }

    if (mutableDict[@"sbDuration"] == nil) {
        [mutableDict setObject:@(10) forKey:@"sbDuration"];
    }

    [[NSUserDefaults standardUserDefaults] setObject:mutableDict forKey:@"YTMUltimate"];
}
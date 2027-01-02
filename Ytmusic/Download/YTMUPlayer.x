#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <MediaToolbox/MediaToolbox.h>
#import "YTMUPlayer.h"
#import "YTMUDownloader.h"

static __weak UIViewController *gAppPlayer; // trình phát của app, để tạm dừng khi nghe trong Thư viện

@interface YTMUMiniBar : UIView
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UIButton *play;
@property (nonatomic, strong) UIProgressView *progress;
@end
@implementation YTMUMiniBar
@end

@interface YTMUPlayer ()
+ (void)startCurrent:(double)fade;
+ (void)update;
+ (void)tick;
+ (void)swiped:(UISwipeGestureRecognizer *)g;
@end

static AVPlayer *gPlayer, *gOld; // gOld: bài đang nhỏ dần khi Auto Mix
static NSArray<NSString *> *gFiles;
static NSInteger gIndex;
static YTMUMiniBar *gBar;
static NSTimer *gTimer;
static UIImage *gCover;
static UIColor *gAccent;
static volatile float gRaw;
static float gLevel, gSpeed = 1, gFadeIn = 1, gFadeStep;
static BOOL gShuffle, gRepeat;

static NSDictionary *playerPrefs(void) { return [NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"] ?: @{}; }

static NSString *musicPath(NSString *name) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [[docs stringByAppendingPathComponent:@"Ytmusic"] stringByAppendingPathComponent:name];
}

// Đo độ to từ dữ liệu âm thanh để vẽ hiệu ứng và rung theo nhạc.
static void tapProcess(MTAudioProcessingTapRef tap, CMItemCount frames, MTAudioProcessingTapFlags flags, AudioBufferList *list,
                       CMItemCount *framesOut, MTAudioProcessingTapFlags *flagsOut) {
    if (MTAudioProcessingTapGetSourceAudio(tap, frames, list, flagsOut, NULL, framesOut) != noErr || !list->mNumberBuffers) return;
    const float *data = (const float *)list->mBuffers[0].mData;
    UInt32 count = list->mBuffers[0].mDataByteSize / sizeof(float);
    if (!data || !count) return;
    float sum = 0;
    for (UInt32 i = 0; i < count; i++) sum += data[i] * data[i];
    gRaw = sqrtf(sum / count);
}

static AVPlayerItem *makeItem(NSString *file) {
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:musicPath(file)]];
    AVAssetTrack *track = [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) return item;
    MTAudioProcessingTapCallbacks callbacks = {0};
    callbacks.version = kMTAudioProcessingTapCallbacksVersion_0;
    callbacks.process = tapProcess;
    MTAudioProcessingTapRef tap = NULL;
    if (MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap) != noErr || !tap) return item;
    AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    input.audioTapProcessor = tap;
    CFRelease(tap);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[input];
    item.audioMix = mix;
    return item;
}

static UIColor *averageColor(UIImage *image) {
    if (!image.CGImage) return nil;
    unsigned char p[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(p, 1, 1, 8, 4, space, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), image.CGImage);
    CGContextRelease(ctx);
    CGColorSpaceRelease(space);
    CGFloat h, s, b, a;
    [[UIColor colorWithRed:p[0] / 255.0 green:p[1] / 255.0 blue:p[2] / 255.0 alpha:1] getHue:&h saturation:&s brightness:&b alpha:&a];
    return [UIColor colorWithHue:h saturation:MAX(s, 0.45) brightness:MIN(MAX(b, 0.65), 0.9) alpha:1];
}

static UIButton *playButton(void) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.accessibilityLabel = @"Phát hoặc tạm dừng";
    [b addTarget:YTMUPlayer.class action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

// Cùng cỡ mini player của app: vuốt trái/phải đổi bài, vuốt xuống đóng, chạm để mở rộng.
static void buildBar(UIWindow *window) {
    CGFloat w = window.bounds.size.width - 42;
    gBar = [[YTMUMiniBar alloc] initWithFrame:CGRectMake(21, window.bounds.size.height - window.safeAreaInsets.bottom - 112, w, 56)];
    gBar.layer.cornerRadius = 28;
    gBar.clipsToBounds = YES;

    Class glass = NSClassFromString(@"UIGlassEffect");
    UIVisualEffectView *back = [[UIVisualEffectView alloc] initWithEffect:glass ? [glass new] : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    back.frame = gBar.bounds;
    [gBar addSubview:back];

    gBar.art = [[UIImageView alloc] initWithFrame:CGRectMake(8, 8, 40, 40)];
    gBar.art.layer.cornerRadius = 20;
    gBar.art.clipsToBounds = YES;
    gBar.art.contentMode = UIViewContentModeScaleAspectFill;
    gBar.art.tintColor = UIColor.labelColor;
    [gBar addSubview:gBar.art];

    gBar.title = [[UILabel alloc] initWithFrame:CGRectMake(58, 8, w - 58 - 56, 40)];
    gBar.title.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    gBar.title.numberOfLines = 2;
    [gBar addSubview:gBar.title];

    gBar.play = playButton();
    gBar.play.frame = CGRectMake(w - 52, 6, 44, 44);
    [gBar addSubview:gBar.play];

    gBar.progress = [[UIProgressView alloc] initWithFrame:CGRectMake(28, 52, w - 56, 2)];
    [gBar addSubview:gBar.progress];

    [gBar addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:YTMUPlayer.class action:@selector(openFullPlayer)]];
    for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight), @(UISwipeGestureRecognizerDirectionDown)]) {
        UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:YTMUPlayer.class action:@selector(swiped:)];
        swipe.direction = direction.unsignedIntegerValue;
        [gBar addGestureRecognizer:swipe];
    }
    gBar.isAccessibilityElement = NO;
    gBar.title.accessibilityHint = @"Chạm để mở rộng, vuốt để đổi bài";
}

static void remoteCommands(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MPRemoteCommandCenter *center = MPRemoteCommandCenter.sharedCommandCenter;
        void (^add)(MPRemoteCommand *, SEL) = ^(MPRemoteCommand *command, SEL action) {
            [command addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
                if (!gPlayer.currentItem) return MPRemoteCommandHandlerStatusCommandFailed;
                ((void (*)(id, SEL))[YTMUPlayer methodForSelector:action])(YTMUPlayer.class, action);
                return MPRemoteCommandHandlerStatusSuccess;
            }];
        };
        add(center.togglePlayPauseCommand, @selector(toggle));
        add(center.playCommand, @selector(toggle));
        add(center.pauseCommand, @selector(toggle));
        add(center.nextTrackCommand, @selector(next));
        add(center.previousTrackCommand, @selector(previous));
    });
}

static void pauseApp(void) {
    if ([gAppPlayer respondsToSelector:@selector(pause)]) [gAppPlayer performSelector:@selector(pause)];
}

@implementation YTMUPlayer

+ (NSString *)currentFile { return gPlayer.currentItem && gIndex < (NSInteger)gFiles.count ? gFiles[gIndex] : nil; }
+ (BOOL)isPlaying { return gPlayer.rate > 0; }
+ (float)level { return gLevel; }
+ (double)position { double t = CMTimeGetSeconds(gPlayer.currentTime); return t > 0 ? t : 0; }
+ (double)duration { double t = CMTimeGetSeconds(gPlayer.currentItem.duration); return t > 0 ? t : 0; }
+ (void)seek:(double)seconds { [gPlayer seekToTime:CMTimeMakeWithSeconds(MAX(seconds, 0), 600)]; }
+ (UIImage *)cover { return gCover; }
+ (UIColor *)accent {
    return [playerPrefs()[@"tintFromCover"] boolValue] && gAccent ? gAccent : UIColor.systemRedColor;
}
+ (float)speed { return gSpeed; }
+ (void)cycleSpeed {
    gSpeed = gSpeed >= 2 ? 0.75 : gSpeed + 0.25;
    if ([self isPlaying]) gPlayer.rate = gSpeed;
    [self update];
}
+ (BOOL)shuffle { return gShuffle; }
+ (void)toggleShuffle { gShuffle = !gShuffle; [self update]; }
+ (BOOL)repeatOne { return gRepeat; }
+ (void)toggleRepeat { gRepeat = !gRepeat; [self update]; }

+ (void)playFiles:(NSArray<NSString *> *)files index:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)files.count) return;
    BOOL same = [files[index] isEqualToString:[self currentFile]];
    gFiles = [files copy];
    gIndex = index;
    if (same) [self toggle];
    else [self startCurrent:0];
}

// fade > 0: bài mới to dần, bài cũ nhỏ dần trong khoảng đó (Auto Mix).
+ (void)startCurrent:(double)fade {
    pauseApp();
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    [gOld pause];
    gOld = fade > 0 ? gPlayer : nil;
    if (fade <= 0) [gPlayer pause];
    gPlayer = [AVPlayer playerWithPlayerItem:makeItem(gFiles[gIndex])];
    gFadeIn = fade > 0 ? 0 : 1;
    gFadeStep = fade > 0 ? 0.05 / fade : 0;
    gPlayer.volume = gFadeIn;
    gPlayer.rate = gSpeed;
    NSString *name = [gFiles[gIndex] stringByDeletingPathExtension];
    gCover = [UIImage imageWithContentsOfFile:musicPath([name stringByAppendingPathExtension:@"png"])];
    gAccent = averageColor(gCover);
    remoteCommands();
    if (!gTimer) gTimer = [NSTimer scheduledTimerWithTimeInterval:0.05 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [self update];
}

+ (void)tick {
    if (!gPlayer.currentItem) return;
    BOOL playing = [self isPlaying];
    float target = playing ? MIN(gRaw * 3.0f, 1.0f) : 0;
    float before = gLevel;
    gLevel = MAX(target, gLevel * 0.88f); // lắng dần khi tạm dừng hoặc im lặng
    double duration = [self duration], position = [self position];
    gBar.progress.progress = duration > 0 ? position / duration : 0;

    NSInteger haptics = [playerPrefs()[@"haptics"] integerValue];
    static CFAbsoluteTime last;
    if (haptics > 0 && playing && target > 0.25f && target > before * 1.25f && CFAbsoluteTimeGetCurrent() - last > 0.18) {
        last = CFAbsoluteTimeGetCurrent();
        UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:haptics == 1 ? UIImpactFeedbackStyleLight : haptics == 2 ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleHeavy];
        [g impactOccurred];
    }

    if (gFadeIn < 1 && playing) {
        gFadeIn = MIN(gFadeIn + gFadeStep, 1);
        gPlayer.volume = gFadeIn;
        gOld.volume = 1 - gFadeIn;
        if (gFadeIn >= 1) { [gOld pause]; gOld = nil; }
    }

    if (!playing && position < duration - 0.3) return;
    if (duration <= 0) return;
    BOOL mix = [playerPrefs()[@"autoMix"] boolValue] && !gRepeat && gFiles.count > 1 && duration > 20;
    double left = duration - position;
    if (mix && gFadeIn >= 1 && left < 6 && playing) {
        [self advance:1];
        [self startCurrent:6];
    } else if (left < 0.15) {
        if (gRepeat) { [self seek:0]; gPlayer.rate = gSpeed; }
        else [self next];
    }
}

+ (void)advance:(NSInteger)step {
    NSInteger count = gFiles.count;
    if (gShuffle && count > 1) gIndex = (gIndex + 1 + arc4random_uniform((uint32_t)count - 1)) % count;
    else gIndex = (gIndex + step + count) % count;
}

+ (void)update {
    NSString *file = [self currentFile];
    UIWindow *window = YTMUWindow();
    if (!file || !window) return;
    if (!gBar) { buildBar(window); [window addSubview:gBar]; }
    if (!gBar.superview) [window addSubview:gBar];
    NSString *name = [file stringByDeletingPathExtension];
    gBar.art.image = gCover ?: [UIImage systemImageNamed:@"music.note"];
    gBar.title.text = name;
    gBar.play.tintColor = [playerPrefs()[@"tintFromCover"] boolValue] ? [self accent] : UIColor.labelColor;
    gBar.progress.progressTintColor = [self accent];
    [gBar.play setImage:[UIImage systemImageNamed:[self isPlaying] ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];

    NSMutableDictionary *info = [@{MPMediaItemPropertyTitle: name, MPNowPlayingInfoPropertyPlaybackRate: @(gPlayer.rate),
                                   MPNowPlayingInfoPropertyElapsedPlaybackTime: @([self position])} mutableCopy];
    double total = CMTimeGetSeconds(gPlayer.currentItem.asset.duration);
    if (total > 0) info[MPMediaItemPropertyPlaybackDuration] = @(total);
    UIImage *cover = gCover;
    if (cover) info[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithBoundsSize:cover.size requestHandler:^UIImage *(CGSize s) { return cover; }];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = info;
    [NSNotificationCenter.defaultCenter postNotificationName:@"YTMUPlayerChanged" object:nil];
}

+ (void)toggle {
    if (gPlayer.rate > 0) {
        [gPlayer pause];
        [gOld pause];
    } else {
        pauseApp();
        gPlayer.rate = gSpeed;
    }
    [self update];
}

+ (void)next {
    if (!gFiles.count) return;
    [self advance:1];
    [self startCurrent:0];
}

+ (void)previous {
    if (!gFiles.count) return;
    if ([self position] > 3) { [self seek:0]; return; }
    [self advance:-1];
    [self startCurrent:0];
}

+ (void)swiped:(UISwipeGestureRecognizer *)g {
    if (g.direction == UISwipeGestureRecognizerDirectionDown) { [self stop]; return; }
    if (g.direction == UISwipeGestureRecognizerDirectionLeft) [self next];
    else { [self advance:-1]; [self startCurrent:0]; }
}

+ (void)openFullPlayer {
    UIViewController *top = YTMUWindow().rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    if (!gPlayer.currentItem || [top isKindOfClass:YTMUNowPlaying.class]) return;
    YTMUNowPlaying *full = [YTMUNowPlaying new];
    full.modalPresentationStyle = UIModalPresentationOverFullScreen;
    gBar.hidden = YES;
    [top presentViewController:full animated:YES completion:nil];
}

+ (void)showBar { gBar.hidden = NO; }

+ (void)stop {
    if (!gPlayer.currentItem) return;
    [gTimer invalidate];
    gTimer = nil;
    [gPlayer pause];
    [gOld pause];
    gOld = nil;
    gPlayer = nil;
    gLevel = gRaw = 0;
    [gBar removeFromSuperview];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:@"YTMUPlayerChanged" object:nil];
}

@end

// Phát bài trực tuyến thì đóng trình phát của Thư viện.
%hook YTPlayerViewController
- (void)playbackController:(id)controller didActivateVideo:(id)video withPlaybackData:(id)data {
    %orig;
    gAppPlayer = (UIViewController *)self;
    [YTMUPlayer stop];
}
%end

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "YTMUltimateSettingsController.h"
#import <objc/runtime.h>

static BOOL YTMU(NSString *key) {
    NSDictionary *YTMUltimateDict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
    return [YTMUltimateDict[key] boolValue];
}

@interface YTMNavigationBarView : UIView
@end

@interface QTMButton : UIButton
@property (nonatomic, copy, readwrite) NSString *accessibilityIdentifier;
@end

@interface YTMSortFilterButton : UIButton
@end

%hook QTMButton
- (void)layoutSubviews {
    %orig;
    if (YTMU(@"YTMUltimateIsEnabled") && YTMU(@"hideHistoryButton")) {
        if ([self.accessibilityIdentifier isEqualToString:@"id.navigation.history.button"]) {
            self.hidden = YES;
        }
    }
    if (YTMU(@"YTMUltimateIsEnabled") && YTMU(@"hideCastButton")) {
        if ([self.accessibilityIdentifier isEqualToString:@"id.mdx.playbackroute.button"]) {
            self.hidden = YES;
        }
    }
}
%end

%hook YTMNavigationBarView
- (void)layoutSubviews {
    %orig;

    NSArray *subviews = [self subviews];

    UIView *sortFilterButton = nil;
    for (UIView *subview in subviews) {
        if ([subview isKindOfClass:NSClassFromString(@"YTMSortFilterButton")]) {
            sortFilterButton = subview;
            break;
        }
    }

    if (YTMU(@"YTMUltimateIsEnabled") && YTMU(@"hideFilterButton")) {
        if (sortFilterButton != nil) {
            [sortFilterButton removeFromSuperview];
        }
    }
}
%end


// Long press on the logo (top leading corner) opens the tweak menu. It sits on the window,
// so it does not depend on which view draws the logo.
@interface YTMUMenuPress : NSObject <UIGestureRecognizerDelegate>
@end

@implementation YTMUMenuPress
+ (instancetype)shared {
    static YTMUMenuPress *one;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ one = [YTMUMenuPress new]; });
    return one;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    UIView *window = gesture.view;
    if (((UIWindow *)window).rootViewController.presentedViewController) return NO;
    CGPoint p = [touch locationInView:window];
    CGFloat x = window.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft ? window.bounds.size.width - p.x : p.x;
    CGFloat top = window.safeAreaInsets.top;
    return x <= 130 && p.y >= top && p.y <= top + 64;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b {
    return YES;
}
- (void)open:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    UIViewController *top = ((UIWindow *)gesture.view).rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[[YTMUltimateSettingsController alloc] init]];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [top presentViewController:nav animated:YES completion:nil];
}
@end

%hook UIWindow
- (void)becomeKeyWindow {
    %orig;
    static char kPress;
    if (objc_getAssociatedObject(self, &kPress)) return;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:[YTMUMenuPress shared] action:@selector(open:)];
    press.delegate = [YTMUMenuPress shared];
    [(UIWindow *)self addGestureRecognizer:press];
    objc_setAssociatedObject(self, &kPress, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
%end

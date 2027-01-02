// Giao diện Tối / Sáng / Hệ thống (0 / 1 / 2). Màu nền, chữ, icon của bản sáng nằm trong LightTheme/.
#import <UIKit/UIKit.h>

static NSDictionary *themePrefs(void) { return [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"]; }
static BOOL themeOn(void) { return [themePrefs()[@"YTMUltimateIsEnabled"] boolValue]; }
// Quyết định một lần lúc mở app: YouTube Music không tự vẽ lại màu khi iOS đổi giao diện.
static BOOL lightNow(void) {
    static BOOL light;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSInteger mode = [themePrefs()[@"appearance"] integerValue];
        light = themeOn() && (mode == 1 || (mode == 2 && UIScreen.mainScreen.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark));
    });
    return light;
}
static UIUserInterfaceStyle wanted(void) { return lightNow() ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark; }

%hook YTPageStyleControllerImpl
+ (NSInteger)pageStyle { return themeOn() ? (lightNow() ? 0 : 1) : %orig; }
- (NSInteger)pageStyle { return themeOn() ? (lightNow() ? 0 : 1) : %orig; }
%end

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    if (themeOn()) ((UIWindow *)self).overrideUserInterfaceStyle = wanted();
}
- (void)setOverrideUserInterfaceStyle:(UIUserInterfaceStyle)style {
    %orig(themeOn() ? wanted() : style);
}
%end

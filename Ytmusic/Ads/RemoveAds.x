#import <Foundation/Foundation.h>

static BOOL YTMU(NSString *key) {
    NSDictionary *YTMUltimateDict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
    return [YTMUltimateDict[key] boolValue];
}

static BOOL removeAds(void) {
    return YTMU(@"YTMUltimateIsEnabled") && YTMU(@"noAds");
}

%hook YTAdsInnerTubeContextDecorator
- (void)decorateContext:(id)arg1 {
    if (!removeAds()) return %orig;
}
%end

%hook YTDataUtils
- (id)spamSignalsDictionary {
    return removeAds() ? nil : %orig;
}
%end

%hook YTAdShieldUtils
- (id)spamSignalsDictionary {
    return removeAds() ? nil : %orig;
}
- (id)spamSignalsDictionaryWithoutIDFA {
    return removeAds() ? nil : %orig;
}
%end

%hook YTIPlayerResponse
- (BOOL)isMonetized {
    return removeAds() ? NO : %orig;
}
- (id)paidContentOverlayElementRendererOptions {
    return removeAds() ? nil : %orig;
}
- (BOOL)isCuepointAdsEnabled {
    return removeAds() ? NO : %orig;
}
- (id)adIntroRenderer {
    return removeAds() ? nil : %orig;
}
- (BOOL)isDAIEnabledPlayback {
    return removeAds() ? YES : %orig;
}
%end

// Drop the ad lists carried by the player response.
%hook YTIPlayerResponse
- (NSMutableArray *)playerAdsArray {
    return removeAds() ? [NSMutableArray array] : %orig;
}
- (NSMutableArray *)adSlotsArray {
    return removeAds() ? [NSMutableArray array] : %orig;
}
%end

// Hide promoted cards in feeds (same technique as other open-source YouTube tweaks).
@interface YTIElementRendererCompatibilityOptions : NSObject
- (BOOL)hasAdLoggingData;
@end

@interface YTIElementRenderer : NSObject
- (BOOL)hasCompatibilityOptions;
- (YTIElementRendererCompatibilityOptions *)compatibilityOptions;
@end

%hook YTIElementRenderer
- (NSData *)elementData {
    if (removeAds() && [self respondsToSelector:@selector(hasCompatibilityOptions)] &&
        self.hasCompatibilityOptions && [self.compatibilityOptions hasAdLoggingData]) {
        return nil;
    }
    return %orig;
}
%end

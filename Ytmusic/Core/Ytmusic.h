// Khai báo dùng chung của tweak (gộp từ Headers/).
#pragma once
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <rootless.h>

// MARK: ABCSwitch
@interface ABCSwitch : UIControl
@property (nonatomic, strong) UIColor *onTintColor;
@property (nonatomic, assign, readwrite, getter=isOn) BOOL on;
@end

// MARK: ELMNodeController
@interface ELMNodeController : NSObject
@property (nonatomic, assign, readonly) NSString *key;
@end

// MARK: GOOHUDMessageAction
@interface GOOHUDMessageAction : NSObject
@property (nonatomic, copy, readwrite) NSString *title;
- (void)setHandler:(void(^)(void))handler;
@end

// MARK: Localization
// Ytmusic.bundle: bản dịch và icon (xem Ytmusic.m)
@interface NSBundle (YTMU)
@property (class, nonatomic, readonly) NSBundle *ytmu_defaultBundle;
@end
#define LOC(key) [NSBundle.ytmu_defaultBundle localizedStringForKey:key value:nil table:nil]

// MARK: MDCButton
@interface MDCButton : UIButton
@end

// MARK: QTMIcon
@interface QTMIcon : NSObject
+ (UIImage *)imageWithName:(NSString *)name color:(UIColor *)color;
+ (UIImage *)tintImage:(UIImage *)image color:(UIColor *)color;
@end

// MARK: YTActionSheetAction
@interface YTActionSheetAction : NSObject
+ (instancetype)actionWithTitle:(NSString *)title iconImage:(UIImage *)image style:(NSInteger)style handler:(void (^)(void))handler;
+ (instancetype)actionWithTitle:(NSString *)title iconImage:(UIImage *)image  secondaryIconImage:(UIImage *)secondaryIconImage  accessibilityIdentifier:(NSString *)accessibilityIdentifier handler:(void (^)(void))handler; 
@end

// MARK: YTActionSheetController
@interface YTActionSheetController : NSObject
@property (nonatomic, strong, readwrite) UIView *sourceView;
- (void)addAction:(YTActionSheetAction *)action;
- (void)addHeaderWithTitle:(NSString *)title subtitle:(NSString *)subtitle;
- (void)presentFromViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void(^)(void))completion;
@end

// MARK: YTAlertView
@interface YTAlertView : UIView
@property (nonatomic, copy, readwrite) UIImage *icon;
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, copy, readwrite) NSString *subtitle;
@property (nonatomic, strong, readwrite) UIView *customContentView;
@property (nonatomic, assign, readwrite) UIEdgeInsets customContentViewInsets; //(8, 24, 0, 24) by default
- (CGRect)frameForDialog;
- (void)show;

+ (instancetype)infoDialog;
+ (instancetype)confirmationDialogWithAction:(void (^)(void))action actionTitle:(NSString *)actionTitle;
@end

// MARK: YTAssetLoader
@interface YTAssetLoader : NSObject
- (instancetype)initWithBundle:(NSBundle *)bundle;
- (UIImage *)imageNamed:(NSString *)image;
@end

// MARK: YTColorCalculations
@interface YTColorCalculations : NSObject
+ (UIColor *)themeColorForImage:(UIImage *)image textColor:(UIColor *)textColor;
@end

// MARK: YTCommonColorPalette
@interface YTCommonColorPalette : NSObject
- (UIColor *)textPrimary;
@end

// MARK: YTIAccessibilityData
@interface YTIAccessibilityData : NSObject
@property (nonatomic, copy, readwrite) NSString *label;
@end

// MARK: YTIAccessibilitySupportedDatas
@interface YTIAccessibilitySupportedDatas : NSObject
@property (nonatomic, strong, readwrite) YTIAccessibilityData *accessibilityData;
@end

// MARK: YTIBrowseEndpoint
@interface YTIBrowseEndpoint : NSObject
@property (nonatomic, copy, readwrite) NSString *browseId;
@end

// MARK: YTIIcon
@interface YTIIcon : NSObject
@property (nonatomic, assign, readwrite) int iconType;
@property (nonatomic, assign, readwrite) BOOL hasIconType;
- (UIImage *)iconImageWithColor:(UIColor *)color;
- (UIImage *)newIconImageWithColor:(UIColor *)color;
@end

// MARK: YTIFormattedString
@interface YTIFormattedString : NSObject
+ (id)formattedStringWithString:(id)arg1;
@end

// MARK: YTICommand
@interface YTICommand : NSObject
@property (nonatomic, readwrite, strong) YTIBrowseEndpoint *browseEndpoint;
@end

// MARK: YTIButtonRenderer
@interface YTIButtonRenderer : NSObject
@property (nonatomic, assign, readwrite) int style;
@property (nonatomic, assign, readwrite) int size;
@property (nonatomic, strong, readwrite) YTIIcon *icon;
@property (nonatomic, strong, readwrite) YTIFormattedString *text;
@property (nonatomic, strong, readwrite) YTIAccessibilityData *accessibility;
@property (nonatomic, strong, readwrite) YTIAccessibilitySupportedDatas *accessibilityData;
@property (nonatomic, strong, readwrite) YTICommand *command;
@end

// MARK: YTIFormatStream
@interface YTIFormatStream : NSObject
@property (nonatomic, copy, readwrite) NSString *URL;
@end

// MARK: YTIPivotBarItemRenderer
@interface YTIPivotBarItemRenderer : NSObject
@property (nonatomic, copy, readwrite) NSString *pivotIdentifier;
@property (nonatomic, copy, readwrite) NSString *targetId;
@property (nonatomic, strong, readwrite) YTIIcon *icon;
@property (nonatomic, strong, readwrite) YTIFormattedString *title;
@property (nonatomic, strong, readwrite) YTICommand *navigationEndpoint;
@property (nonatomic, strong, readwrite) YTIAccessibilitySupportedDatas *accessibility;
@end

// MARK: YTIPivotBarSupportedRenderers
@interface YTIPivotBarSupportedRenderers : NSObject
@property (nonatomic, strong, readwrite) YTIPivotBarItemRenderer *pivotBarItemRenderer;
@end

// MARK: YTIPivotBarRenderer
@interface YTIPivotBarRenderer : NSObject
- (NSMutableArray <YTIPivotBarSupportedRenderers *> *)itemsArray;
@end

// MARK: YTIPlayerOverlayActionSupportedRenderers
@interface YTIPlayerOverlayActionSupportedRenderers : NSObject
@property (nonatomic, strong, readwrite) YTIButtonRenderer *buttonRenderer;
@end

// MARK: YTIPlayerOverlayRenderer
@interface YTIPlayerOverlayRenderer : NSObject
@property (nonatomic, strong, readwrite) NSMutableArray *actionsArray;
@end

// MARK: YTIStreamingData
@interface YTIStreamingData : NSObject
@property (nonatomic, copy, readwrite) NSString *hlsManifestURL;
@property (nonatomic, copy, readwrite) NSMutableArray *adaptiveFormatsArray;
@end

// MARK: YTIThumbnailDetails
@interface YTIThumbnailDetails : NSObject
@property (nonatomic, strong, readwrite) NSMutableArray *thumbnailsArray;
@end

// MARK: YTIVideoDetails
@interface YTIVideoDetails : NSObject
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, copy, readwrite) NSString *author;
@property (nonatomic, strong, readwrite) YTIThumbnailDetails *thumbnail;
@end

// MARK: YTIPlayerResponse
@interface YTIPlayerResponse : NSObject
@property (nonatomic, assign, readonly) YTIStreamingData *streamingData;
@property (nonatomic, assign, readonly) YTIVideoDetails *videoDetails;
@end

// MARK: YTIThumbnailDetails_Thumbnail
@interface YTIThumbnailDetails_Thumbnail : NSObject
@property (nonatomic, copy, readwrite) NSString *URL;
@property (nonatomic, assign, readwrite) unsigned int width;
@end

// MARK: YTPlayerResponse
@interface YTPlayerResponse : NSObject
@property (nonatomic, assign, readonly) YTIPlayerResponse *playerData;
@end

// MARK: YTPlayerViewController
@interface YTPlayerViewController : UIViewController
@property (nonatomic, assign, readonly) YTPlayerResponse *playerResponse;
@property (readonly, nonatomic) NSString *contentVideoID;
@property (nonatomic, assign, readonly) CGFloat currentVideoTotalMediaTime;
@property (nonatomic, strong) NSMutableDictionary *sponsorBlockValues;

- (void)seekToTime:(CGFloat)time;
- (NSString *)currentVideoID;
- (CGFloat)currentVideoMediaTime;
- (void)skipSegment;
@end

// MARK: YTMWatchViewController
@interface YTMWatchViewController : UIViewController
@property (nonatomic, weak, readwrite) YTPlayerViewController *playerViewController;

- (void)resetMiniplayerRestrictions;
@end

// MARK: YTMNowPlayingViewController
@interface YTMNowPlayingViewController : UIViewController
@property (nonatomic, weak, readwrite) YTMWatchViewController *parentViewController;

- (void)didTapNextButton;
- (void)didTapPrevButton;
- (void)didTapSeekForwardButton;
- (void)didTapSeekBackwardButton;
- (void)longPressPrev:(UILongPressGestureRecognizer *)gesture;
- (void)longPressNext:(UILongPressGestureRecognizer *)gesture;
@end

// MARK: YTMActionRowView
@interface YTMActionRowView : UIView {
	UIScrollView *_scrollView;
	NSMutableArray *_actionButtons;
	NSMutableArray *_actionButtonsFromRenderers;
}

@property (nonatomic, weak, readonly) YTMNowPlayingViewController *parentResponder;

- (void)ytmuButtonAction:(MDCButton *)sender;
- (void)downloadAudio;
- (void)downloadCoverImage;
@end

// MARK: YTMActionSheetController
@interface YTMActionSheetController : YTActionSheetController
+ (instancetype)musicActionSheetController;
@end

// MARK: YTMBrowseViewController
@interface YTMBrowseViewController : UIViewController
@end

// MARK: YTMPlayerControlsView
@interface YTMPlayerControlsView : UIView
@property (nonatomic, assign) MDCButton *prevButton;
@property (nonatomic, assign) MDCButton *nextButton;
@property (nonatomic, assign) MDCButton *seekForwardButton;
@property (nonatomic, assign) MDCButton *seekBackwardButton;
@end

// MARK: YTMNowPlayingView
@interface YTMNowPlayingView : UIView
@property (nonatomic, assign, readonly) YTMPlayerControlsView *playerControlsView;
@end

// MARK: YTMToastController
@interface YTMToastController : NSObject
- (void)showMessage:(NSString *)message;
- (void)showMessage:(NSString *)message HUDMessageAction:(GOOHUDMessageAction *)action infoType:(int)infoType duration:(CGFloat)duration;
@end

// MARK: YTPageStyleController
@interface YTPageStyleController : NSObject
+ (YTCommonColorPalette *)currentColorPalette;
+ (NSInteger)pageStyle;
@property (nonatomic, assign, readwrite) NSInteger appThemeSetting;
@property (nonatomic, assign, readonly) NSInteger pageStyle;
@end

// MARK: YTQTMButton
@interface YTQTMButton : UIButton
- (void)setSizeWithPaddingAndInsets:(BOOL)sizeWithPaddingAndInsets;
@end

// MARK: YTPivotBarItemView
@interface YTPivotBarItemView : UIView
@property (nonatomic, strong, readwrite) YTQTMButton *navigationButton;
@end

// MARK: YTPivotBarView
@interface YTPivotBarView : UIView
@property (nonatomic, strong, readwrite) YTIPivotBarRenderer *renderer;
@end

// MARK: YTPivotBarViewController
@interface YTPivotBarViewController : UIViewController
- (void)selectItemWithPivotIdentifier:(NSString *)pivotIndentifier;
@end

// MARK: YTPlayabilityResolutionUserActionUIController
@interface YTPlayabilityResolutionUserActionUIController : NSObject
- (void)confirmAlertDidPressConfirm;
@end

// MARK: YTPlayerView
@interface YTPlayerView : UIView
@property (nonatomic, assign, readwrite) UIViewController *viewDelegate;
@property (nonatomic, assign, readwrite) YTPlayerViewController *playerViewDelegate;
- (void)prepareForDownloading:(UILongPressGestureRecognizer *)sender;
@end

// MARK: YTUIResources
@interface YTUIResources : NSObject
+ (UIImage *)audioOutline;
+ (UIImage *)downloadOutline;
+ (UIImage *)youtubePremiumBadgeLight;
+ (UIImage *)outlineImageWithColor:(UIColor *)imageColor;
@end

// MARK: Nhật ký (xem Core/YTMULog.m)
FOUNDATION_EXPORT void YTMULog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

FOUNDATION_EXPORT NSURL *YTMULogExport(void); // file .txt để gửi đi
FOUNDATION_EXPORT BOOL YTMULogEnabled(void);

FOUNDATION_EXPORT NSString *YTMULogText(void); // phần cuối nhật ký để xem nhanh

@interface YTMULogController : UIViewController
@end

// Settings/YTMUPages.m
@interface YTMUDownloadSettings : UITableViewController
@end
@interface YTMUStorageController : UITableViewController
@end
@interface YTMUTabOrderController : UIViewController
@end

// Xếp các dòng cài đặt theo tên A-Z (theo ngôn ngữ máy).
static inline NSArray<NSDictionary *> *YTMUSorted(NSArray<NSDictionary *> *rows) {
    return [rows sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"title"] localizedStandardCompare:b[@"title"]];
    }];
}

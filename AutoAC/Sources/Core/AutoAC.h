#pragma once
// AutoAC — khai báo dùng chung giữa các file (tự sinh từ Tweak.x, giữ nguyên thứ tự khai báo gốc)
#import <dlfcn.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <Photos/Photos.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <execinfo.h>
#import <signal.h>
#import <fcntl.h>
#import <unistd.h>
#pragma clang diagnostic ignored "-Wunused-function"
#pragma clang diagnostic ignored "-Wunused-variable"

// BuildInfo.h do build_engine.py tạo tự động (chứa version của lần build này).
// Không có file này thì tweak vẫn build bình thường, chỉ không hiện số version.
#if __has_include("BuildInfo.h")
#import "BuildInfo.h"
#endif
#ifndef TWEAK_BUILD_VERSION
#define TWEAK_BUILD_VERSION @"2.1.205"
#endif
#ifndef TWEAK_UPSTREAM_COUNT
#define TWEAK_UPSTREAM_COUNT 0
#endif
#ifndef TWEAK_UPSTREAM_INFO
#define TWEAK_UPSTREAM_INFO @""
#endif
// =1 khi bản build có YouTube X và đã bọc được công tắc (do build_engine.py ghi vào BuildInfo.h)
#ifndef TWEAK_UPSTREAM_YOUTUBEX_GATED
#define TWEAK_UPSTREAM_YOUTUBEX_GATED 0
#endif
// =1 khi bản build có NoYTPremium và đã bọc được công tắc: công tắc "NoYTPremium" điều khiển luôn cả phần của NoYTPremium
#ifndef TWEAK_UPSTREAM_NOYTPREMIUM_GATED
#define TWEAK_UPSTREAM_NOYTPREMIUM_GATED 0
#endif

#define kPrefs [NSUserDefaults standardUserDefaults]
extern NSString *AABWatchBarSummary(void) __attribute__((weak_import));
extern NSArray<NSString *> *AABFullscreenBarNames(void) __attribute__((weak_import));   // thanh toàn màn hình vừa vẽ (dùng cho báo cáo chẩn đoán)
extern void AABInstallActionBarModelHooks(void) __attribute__((weak_import));   // AutoACActionBar.mm (thanh thao tác); thiếu file thì bỏ qua
static NSString *const kRunningFlagKey = @"kAutoACRunningFlag";
static NSString *const kSafeLevelKey = @"kAutoACSafeLevel";
static NSString *const kBuildIDKey = @"kAutoACBuildID";
static NSString *const kDiagKey = @"kAutoACDiag";   // công tắc chẩn đoán hệ thống ở trang (i)
static const BOOL kAutoACRestoreNativeChromeChevronOff = NO;   // YES = không vẽ nút (v) mới, dùng lại nút gốc
static const BOOL kAutoACRestoreNativeChrome = YES;   // YES = trả nút toàn màn hình, nút (v), cụm cast / CC / ⚙️ về nguyên bản của YouTube: không co giãn, không dịch, không vòng trắng, không kính của AutoAC

typedef id (^AutoACHookMaker)(IMP original, SEL selector);

static NSString *const kCurrentBuildID = TWEAK_BUILD_VERSION;   // cùng một nguồn với BuildInfo.h
static NSString *const kAutoClearCacheKey = @"kAutoClearCache2";
static NSString *const kHideShortsKey = @"kHideShortsTab";
static NSString *const kYTXAdsKey = @"kYTXAds";                 // khoá do upstream.json đặt cho YouTube X
static NSString *const kYTXBackgroundKey = @"kYTXBackground";
static NSString *const kLoopKey = @"kLoopVideo";                // lặp video
static NSString *const kAutoplayOffKey = @"kAutoplayOff";       // tắt tự phát video kế tiếp
static NSString *const kAskQualityKey = @"kDLAskQuality";       // hỏi chất lượng trước khi tải
static NSString *const kShareAfterKey = @"kDLShareAfter";       // mở bảng chia sẻ sau khi tải
static NSString *const kAskDestKey = @"kDLAskDest";             // hỏi nơi lưu (Ảnh / chia sẻ) trước khi tải video
static NSString *const kHidePromosKey = @"kHidePromos";         // chặn popup khuyến mãi / nâng cấp Premium (cũng là khoá công tắc của NoYTPremium trong upstream.json)
// Cỡ công tắc và lề phải dùng chung toàn tweak: công tắc thu 0.82 như menu chính, mép phải của công tắc và nút thuốc cùng cách mép 12pt
static const CGFloat kAutoACSwitchScale = 0.82, kAutoACEdgeInset = 12.0;
static NSString *const kGlassTopKey = @"kGlassTop";         // kính lỏng cho thanh trên (nút tìm kiếm/thông báo, nút quay lại)
static NSString *const kGlassSheetKey = @"kGlassSheet";     // kính lỏng cho bảng chọn, hộp thoại
static NSString *const kGlassPlayerKey = @"kGlassPlayer";   // kính lỏng cho các nền mờ của trình phát
static NSString *const kHidePaidPromoKey = @"kHidePaidPromo";   // ẩn nhãn "Có quảng cáo trả phí" trên trình phát
static NSString *const kNoLaunchAnimKey = @"kNoLaunchAnim";     // bỏ hoạt ảnh logo khi mở app
static NSString *const kOpenPausedKey = @"kOpenPaused";         // mở video ở trạng thái tạm dừng
static NSString *const kStartRateKey = @"kStartRate";           // tốc độ phát khi mở video (0 = theo YouTube)
static NSString *const kDoubleTapKey = @"kDoubleTapSeconds";    // số giây tua khi chạm đúp (0 = theo YouTube)
static NSString *const kShortsLikeKey = @"kShortsHideLike";      // ẩn nút Thích của Shorts
static NSString *const kShortsCommentKey = @"kShortsHideComment";
static NSString *const kShortsShareKey = @"kShortsHideShare";
static NSString *const kShortsSaveKey = @"kShortsHideSave";
static NSString *const kShortsRemixKey = @"kShortsHideRemix";
static NSString *const kShortsSoundKey = @"kShortsHideSound";
static NSString *const kShortsPauseCardKey = @"kShortsHidePauseCard";
static NSString *const kHideCommunityKey = @"kHideCommunityPosts";
static NSString *const kHideMixesKey = @"kHideMixes";
static NSString *const kHideShopTagKey = @"kHideShopTag";   // ẩn thẻ sản phẩm / giỏ hàng trong Shorts (chỉ lớp phủ của Short đang xem)
static NSString *const kHideGamesKey = @"kHideGames";   // ẩn mục chơi game (Playables) khỏi trang chủ
static NSString *const kHideAIKey = @"kHideAIVideos";   // ẩn video do AI tạo khỏi toàn app
static NSString *const kHideLiveKey = @"kHideLiveVideos";   // ẩn video đang phát trực tiếp khỏi trang chủ và các tab
static NSString *const kNotchSafeKey = @"kNotchSafeVideo";   // toàn màn hình ngang: video rộng không chui xuống tai thỏ / Dynamic Island
static NSString *const kHDRDimKey = @"kHDRTameVideo";   // giảm chói video HDR: ép lớp hiển thị video về dải SDR
static NSString *const kHideShortsShelfKey = @"kHideShortsShelf";   // ẩn các hàng video Short trong trang chủ
static NSString *const kSponsorKey = @"kSponsorBlock";          // tự bỏ qua đoạn nhúng (SponsorBlock)
static NSString *const kSponsorCatsKey = @"kSponsorCategories"; // danh sách loại đoạn cần bỏ qua
static NSString *const kSponsorAlertKey = @"kSponsorAlert";     // hiện thông báo khi bỏ qua
static NSString *const kSponsorPOIKey = @"kSponsorPOI";         // tải đoạn hay nhất (poi_highlight) để nhảy tới thủ công (mặc định tắt, không tự tua)
static NSString *const kNoAutoplayKey = @"kNoAutoplay";   // không tự phát video khi mở (trang chủ và khi chọn video)
static NSString *const kPlayFixKey = @"kPlayFix";
static NSString *const kShortsLoopKey = @"kShortsLoop";             // Bật lặp Short: Short phát hết lặp lại (tắt = không lặp, mặc định)
// Chế độ Short khi phát hết (nhớ lâu dài, chỉ đổi khi bấm nút, kể cả sau khi thoát app): 0 = Lặp Short, 1 = Tự cuộn sang Short kế (mặc định), 2 = Không cuộn (dừng ở cuối)
static NSString *const kShortsModeKey = @"kShortsMode";
enum { AutoACShortsModeLoop = 0, AutoACShortsModeScroll = 1, AutoACShortsModeStop = 2 };
static NSString *const kPlayerSpeedBtnKey = @"kPlayerSpeedBtn";   // nút tốc độ dưới bánh răng
static NSString *const kPlayerFloatKey = @"kPlayerFloatBtn";    // nút tải bằng icon trong trình phát (video)
static NSString *const kPlayerPiPKey = @"kPlayerPiPBtn";         // nút PiP trong trình phát
static NSString *const kPlayerSleepBtnKey = @"kPlayerSleepBtn";   // nút hẹn giờ ngủ trong trình phát
static NSString *const kPlayerExternalKey = @"kPlayerExternalBtn";   // nút phát bằng trình phát ngoài trong trình phát
static NSString *const kPlayerQualityKey = @"kPlayerQualityBtn";   // nút chọn chất lượng video trong trình phát (mặc định tắt: kéo vào ở Tuỳ chỉnh Overlay)
static NSString *const kPlayerLoopKey = @"kPlayerLoopBtn";         // nút lặp video trong trình phát (mặc định tắt)
static NSString *const kPlayerPrevKey = @"kPlayerPrevBtn";         // nút Bài trước chuyển xuống Overlay (mặc định tắt: giữ nút gốc giữa video)
static NSString *const kPlayerPlayPauseKey = @"kPlayerPlayPauseBtn"; // nút Phát / Tạm dừng chuyển xuống Overlay
static NSString *const kPlayerNextKey = @"kPlayerNextBtn";         // nút Bài sau chuyển xuống Overlay
static NSString *const kPlayerScreenLockKey = @"kPlayerScreenLock"; // nút khoá màn hình (giữ màn hình sáng / lock) trong overlay
static NSString *const kPlayerMuteKey = @"kPlayerMuteBtn";         // nút im lặng (tắt / bật tiếng video) trong overlay
static NSString *const kPlayerShareBtnKey = @"kPlayerShareBtn";       // nút chia sẻ liên kết video (Overlay, mặc định tắt)
static NSString *const kPlayerCopyLinkBtnKey = @"kPlayerCopyLinkBtn";   // nút sao chép liên kết video (Overlay, mặc định tắt)
static NSString *const kPlayerSubsBtnKey = @"kPlayerSubsBtn";           // nút sao chép phụ đề (Overlay, mặc định tắt)
static NSString *const kPlayerSponsorBtnKey = @"kPlayerSponsorBtn";     // nút bật / tắt tự bỏ qua SponsorBlock (Overlay, mặc định tắt)
static NSString *const kPlayerPOIBtnKey = @"kPlayerPOIBtn";             // nút nhảy tới đoạn hay nhất (Overlay, mặc định tắt)
static NSString *const kOverlayAutoACKey = @"kOverlayAutoAC";   // công tắc tổng "Overlay AutoAC": tắt = trình phát dùng nút mặc định của YouTube
static NSString *const kOverlayMergeKey = @"kOverlayMergeTop";   // gộp hàng Overlay trên vào cùng hàng với thanh nút gốc của YouTube (cast, CC, ⚙️)
static NSString *const kOverlayTopKey = @"kOverlayTop";         // Tuỳ chỉnh Overlay: mã các nút ở hàng trên (dưới nút bánh răng), thứ tự trái → phải
static NSString *const kOverlayBottomKey = @"kOverlayBottom";   // Tuỳ chỉnh Overlay: mã các nút ở hàng dưới (cạnh nút toàn màn hình), thứ tự trái → phải
static NSString *const kOverlayLeftKey = @"kOverlayLeft";       // Tuỳ chỉnh Overlay: mã các nút ở cột dọc bên trái trình phát, thứ tự trên → dưới
static NSString *const kOverlayRightKey = @"kOverlayRight";     // Tuỳ chỉnh Overlay: mã các nút ở cột dọc bên phải trình phát, thứ tự trên → dưới
static NSString *const kOverlayPosKey = @"kOverlayPos";           // Tuỳ chỉnh Overlay: vị trí tự do của nút trong hàng trên / dưới, { "dải|mã": tỉ lệ 0…1 }
static NSString *const kOverlaySlotKey = @"kOverlaySlots";       // Tuỳ chỉnh Overlay: ô của nút, { "dải|mã": số ô } — hàng trên/dưới đếm từ ô sát bánh răng / cụm gốc (0) sang trái, cột dọc đếm từ trên xuống; cùng một số ô ở bảng và trên trình phát
static NSString *const kLockBtnPosKey = @"kLockBtnPos";         // vị trí nút Mở khoá khi đang khoá màn hình: { "x": tỉ lệ 0…1, "y": tỉ lệ 0…1 } theo khung trình phát; người dùng kéo tự do
static NSString *const kPlayerButtonKey = @"kPlayerButton";     // nút AutoAC ngay trên trình phát
static NSString *const kNoAgeVerifyKey = @"kNoAgeVerify";       // bỏ màn hình xác minh tuổi
static NSString *const kNoPlayLimitKey = @"kNoPlayLimit";       // bỏ giới hạn phát: miniplayer cho video trẻ em
static NSString *const kSubsDeviceLangKey = @"kSubsDeviceLang"; // ép phụ đề sang ngôn ngữ thiết bị
static NSString *const kShowClockKey = @"kShowClock";           // giờ thực + giờ kết thúc cạnh thời lượng video
static NSString *const kNoShortsPiPKey = @"kNoShortsPiP";       // không tự PiP Short khi thoát / ẩn app
static NSString *const kLocalQueueKey = @"kLocalQueue";         // danh sách chờ cục bộ (công tắc)
static NSString *const kLocalQueueListKey = @"kLocalQueueList"; // nội dung danh sách chờ
static NSString *const kPremiumLogoKey = @"kPremiumLogo";       // logo YouTube Premium

@interface YTCommerceEventGroupHandler : NSObject
@end

// Thanh tab dưới cùng của YouTube 21.x
@interface YTPivotBarView : UIView
@end

// Dọn Library/Caches và tmp của app. Không đụng Documents, Preferences, tải xuống.
// Trả về số byte đã giải phóng.
// Bấm tay: dọn mọi tệp cache không còn dùng (quá 90 giây); tự động: chỉ tệp quá 30 phút
static const NSTimeInterval kManualCleanAge = 90;
static const NSTimeInterval kAutoCleanAge = 1800;   // tự động: tệp không đụng tới quá 30 phút

// ── Thành phần dựng menu ─────────────────────────────────────────────────


static const CGFloat kMenuMaxWidth = 560;   // khung menu rộng tối đa, luôn căn giữa ở cả hai chiều màn hình
@interface AutoACHoldTarget : NSObject
@property (nonatomic, copy) void (^block)(void);
- (void)fire:(UILongPressGestureRecognizer *)g;
@end
extern const char kAutoACHoldTargetKey;
static NSString *const kDownloadUA =
    @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
static NSString *const kDLPendingKey = @"AutoACDLPending";

// Đọc danh sách video của một danh sách phát bằng InnerTube (client WEB, không cần đăng nhập: chỉ đọc được danh sách công khai / không công khai)
static NSString *const kPlaylistWebVersion = @"2.20260901.00.00";   // phiên bản client WEB gửi lên; cập nhật nếu YouTube từ chối
static NSString *const kPlaylistWebUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15";

static NSString *const kCommentToolsKey = @"kCommentTools";     // giữ bình luận để sao chép / dịch
static NSString *const kPostImageKey = @"kPostImageSave";       // nút lưu ảnh trong bài đăng

@interface AutoACCommentHandler : NSObject <UIGestureRecognizerDelegate>
@end

@interface AutoACCellPress : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)pressed:(UILongPressGestureRecognizer *)g;
@end

extern const char kAutoACCellPressKey;
@interface AutoACTitleHandler : NSObject <UIGestureRecognizerDelegate>
@end
extern const char kAutoACTitleGestureKey;
extern const char kAutoACCommentGestureKey;
extern const char kAutoACPostSaveKey;
@interface AutoACPostSaveTarget : NSObject
+ (instancetype)shared;
- (void)saveTapped:(UIButton *)sender;
@end

@interface AutoACItem : NSObject
@property (nonatomic, copy) NSString *category, *title, *sub, *desc, *symbol, *key;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, copy) void (^onChange)(void);
@property (nonatomic, copy) void (^action)(void);
@property (nonatomic, copy) NSString *sortKey;   // khoá xếp thứ tự thay cho tên (khi muốn đặt mục ngay dưới một mục khác)
@property (nonatomic) BOOL inlineRow;   // hành động xếp xen giữa các công tắc của nhóm
@end

#define kCatQuick (AutoACT(@"Tác vụ nhanh"))
#define kCatPlayer (AutoACT(@"Trong trình phát"))   // chức năng gắn vào nút AutoAC trên trình phát

@interface AutoACSettingsImporter : NSObject <UIDocumentPickerDelegate>
+ (instancetype)shared;
@end

#define ACGDebugLog(tag, ...) do { } while (0)
#define ACGDownloadLog(tag, ...) do { } while (0)

static NSInteger const ACGExtraIconTag = 0x59414349;
static NSInteger const ACGExtraLabelTag = 0x5941434A;
static const int32_t ACGIconOnlyItemCase = 318370163;
static const CGFloat ACGDarkScrimAlpha = 0.0;   // 2.1.105: bỏ lớp đen mờ phủ dưới kính Apple (chỉ còn kính thuần, giao diện tối do overrideUserInterfaceStyle)
static const CGFloat ACGWhiteScrimAlpha = 0.0;   // dock ở tab Short, app sáng: nền trắng TRONG SUỐT (trước đây 0.94 gần đặc)

static NSString *const ACGTintModeKey = @"ACG.Preference.Tabs.SelectedTint";
static NSString *const ACGTintColorKey = @"ACG.Preference.Tabs.SelectedTintColor";

// YouTube bản mới (giao diện máy chủ) bỏ tiêu đề của ô tab gốc nên "Hiện nhãn tab" không có chữ nào để hiện: AutoAC tự vẽ nhãn theo mã tab
static const NSInteger ACGFallbackLabelTag = 0x41434C46;
static NSString * const ACGDesignCompatibilityKey = @"UIDesignRequiresCompatibility";
static NSString *const ACGMinimizeKey = @"ACG.Preference.Tabs.GlassMinimize";

@interface ACGPlainMiniTap : NSObject
- (void)tapped:(UITapGestureRecognizer *)tap;
@end

@interface ACGHomeHold : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)held:(UILongPressGestureRecognizer *)g;
@end

@interface ACGLensDrag : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)pressed:(UILongPressGestureRecognizer *)g;
@end

static CGFloat const ACGMinimizeDistance = 64.0;

@interface ACGMinimizePanTracker : NSObject
@end

@interface ACGBarScrollTracker : NSObject
@end
static const NSInteger kACGPillWashTag = 9101, kACGPillButtonTag = 9102;

// Bảng Tuỳ chỉnh Overlay dạng trực quan: ba dải ngang (hàng trên, hàng dưới, đang tắt) + hai cột dọc (trái, phải), mỗi nút là một biểu tượng tròn.
// Nhấn giữ rồi kéo để đổi thứ tự hoặc sang dải khác; chạm để chọn một nút rồi đặt vị trí bằng nút kính (Trên / Dưới / Trái / Phải / Tất cả / Tắt).
// "Tất cả" = nút nằm ở cả hàng trên lẫn hàng dưới. Nút ở cột trái/phải là độc quyền (không cùng hàng ngang).
// Nút = đĩa 44 + 4 + chữ 14 = 62; khung chừa đều 12pt trên/dưới/trái/phải nên cao 62 + 24
// Khung trình phát thu nhỏ (≈ 1/2 cỡ thật): nút tròn 20 pt, bước 26 pt; vẫn đủ chỗ cho nhiều nút
// Khung "Giao diện phát" là bản thu nhỏ ĐÚNG TỈ LỆ của trình phát thật (ngang ≈ 844 × 390 pt): mọi kích thước (nút 36, bước 44, lề, hàng) nhân cùng hệ số gOverlayK
static const CGFloat kOverlayBoardHeight = 758.0;
static const CGFloat kOverlayClockW = 76.0;   // khung giờ ở demo (kính riêng, như trình phát thật)
static const CGFloat kOverlayDemoExtraGap = 4.0;   // khe thêm giữa hàng gốc (cast, tự động phát, CC, ⚙️) và hàng Overlay trên ở demo; cột trái/phải thấp xuống theo
static const CGFloat kOverlayGapDemo = 4.0;   // khe kính giữa các khung ở demo (thật 6pt trên nút 30pt → 4pt trên nút 20pt)
static const CGFloat kOverlayOffChipHeight = 60.0, kOverlayOffStripHeight = 74.0;
static const NSInteger kOverlayOffPerRow = 6;   // dải ĐANG ẨN: 6 nút mỗi hàng, nhiều hơn thì xuống dòng và dải tự cao thêm (giống TAB ĐANG ẨN)
static const CGFloat kOverlayOffRowPitch = kOverlayOffChipHeight + 6.0;

@interface AutoACOverlayChip : UIView
@property (nonatomic, copy) NSString *ident;
@property (nonatomic, assign) NSInteger strip;
@property (nonatomic, strong) UIView *disc;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) NSString *symbolName;
@property (nonatomic, assign) CGFloat shownDiameter;
@property (nonatomic, assign) BOOL tabMode;   // chip của bảng Tuỳ chỉnh tab: luôn hiện nhãn dưới nút
- (void)useTabMode;
@property (nonatomic, strong) UILabel *caption;
@property (nonatomic, strong) UIColor *tint;
@property (nonatomic, assign) BOOL picked;
- (instancetype)initWithEntry:(NSDictionary *)entry strip:(NSInteger)strip;
- (void)applyStrip:(NSInteger)strip;
@end

@interface AutoACOverlayBoard : UIView
@property (nonatomic, strong) NSMutableArray<NSMutableArray<NSString *> *> *lists;   // 0 hàng trên, 1 hàng dưới, 2 đang tắt, 3 cột trái, 4 cột phải
@property (nonatomic, copy) NSString *selectedIdent;
@property (nonatomic, strong) NSMutableDictionary<NSString *, AutoACOverlayChip *> *chips;   // khoá "dải|mã"
@property (nonatomic, strong) NSArray<UIView *> *strips;
@property (nonatomic, strong) NSArray<UILabel *> *hints;
@property (nonatomic, strong) NSArray<NSArray *> *headerParts;   // mỗi dải: biểu tượng, tiêu đề, chú thích
@property (nonatomic, strong) UIView *detail;
@property (nonatomic, strong) UIView *detailDisc;
@property (nonatomic, strong) UIImageView *detailIcon;
@property (nonatomic, strong) UILabel *detailTitle, *detailStatus, *detailCaption, *footer;
@property (nonatomic, strong) NSArray<UIView *> *posButtons;   // Trái / Trên / Dưới / Phải (thứ tự hiển thị)
@property (nonatomic, strong) UIButton *detailOffBtn;          // nút Tắt ở góc trên phải thẻ Chi tiết
@property (nonatomic, strong) UILabel *detailHeader;           // tiêu đề "Chi tiết" trên thẻ
@property (nonatomic, strong) UILabel *detailHeaderCaption;    // chú thích nhỏ bên phải tiêu đề "Chi tiết"
@property (nonatomic, weak) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat holderExtra;
@property (nonatomic, strong) NSLayoutConstraint *heightConstraint, *holderWish;   // chiều cao bảng tự đổi theo số hàng của dải ĐANG ẨN
@property (nonatomic, strong) AutoACOverlayChip *dragChip;
@property (nonatomic, assign) NSInteger holeStrip, holeIndex;   // hàng trên/dưới: holeIndex là Ô (vị trí tự do); các dải khác: thứ tự chèn
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *fracs;   // vị trí tự do { "dải|mã": số ô } của hàng trên / dưới / cột dọc
@property (nonatomic, strong) UIView *slotMarker;   // ô đích khi đang kéo nút trong hàng trên / dưới
@property (nonatomic, assign) CGPoint grab;
@property (nonatomic, strong) UIView *mock, *mockTrack, *mockFill;   // khung trình phát giả chứa hàng trên và hàng dưới
@property (nonatomic, strong) CAGradientLayer *mockGradient;
@property (nonatomic, strong) NSDictionary<NSString *, UIImageView *> *mockGhosts;   // ⏮️ ⏯️ ⏭️ gốc: mờ đi khi đã xếp xuống hàng
@property (nonatomic, strong) NSArray<UIImageView *> *mockExtras;                    // bánh răng, CC, chiếu màn hình, toàn màn hình (chỉ để tham chiếu)
@property (nonatomic, strong) UILabel *mockCaption;
@property (nonatomic, strong) UIView *mockBottomCapsule, *mockToolsCapsule;   // viên kính tím hàng dưới, viên kính hàng công cụ (như ảnh mẫu)
- (void)resetToDefault;
@end

static const CGFloat kTabRowPitch = 53.0, kTabChipHeight = 45.0, kTabStripPad = 10.0;   // nút cao 54 (icon 32 + tên), cách hàng 8; khung chừa đều 10pt bốn phía

@interface ACGTabBoard : UIView <UIColorPickerViewControllerDelegate>
@property (nonatomic, strong) NSMutableArray<NSMutableArray<NSString *> *> *lists;   // 0 đang hiện (có thứ tự), 1 đang ẩn
@property (nonatomic, copy) NSString *selectedIdent;
@property (nonatomic, strong) NSMutableDictionary<NSString *, AutoACOverlayChip *> *chips;   // khoá "dải|mã"
@property (nonatomic, strong) NSArray<UIView *> *strips;
@property (nonatomic, strong) NSArray<UILabel *> *hints;
@property (nonatomic, strong) NSArray<NSArray *> *headerParts;
@property (nonatomic, strong) UIView *detail, *detailDisc, *renameButton, *showButton, *hideButton;
@property (nonatomic, strong) UIImageView *detailIcon;
@property (nonatomic, strong) UILabel *detailTitle, *detailCaption, *footer, *settingsTitle, *settingsCaption, *detailHeader, *detailHeaderCaption;
@property (nonatomic, strong) UIView *settingsCard;
@property (nonatomic, strong) NSMutableArray<UIView *> *settingRows;
@property (nonatomic, weak) UIScrollView *scroll;
@property (nonatomic, weak) NSLayoutConstraint *heightConstraint;
@property (nonatomic, strong) AutoACOverlayChip *dragChip;
@property (nonatomic, assign) NSInteger holeStrip, holeIndex;
@property (nonatomic, assign) CGPoint grab;
@property (nonatomic, strong) NSArray<NSNumber *> *frozenSlots;   // trong lúc kéo: số ô mỗi dải được giữ nguyên để dải không nhảy
- (void)restoreYouTubeDefaults;
@end

// ── Biểu đồ dung lượng: thanh xếp chồng và thanh đo, vẽ bằng CoreGraphics (không ảnh hưởng hiệu năng cuộn) ──
@interface AutoACChartBar : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *values;   // độ dài từng đoạn (cùng đơn vị)
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@property (nonatomic) double total;                        // mẫu số; 0 = tổng các đoạn
@property (nonatomic) BOOL grown;
@end

// ── Biểu đồ tròn (vòng) phân bổ theo màu: mỗi đoạn là một CAShapeLayer, hiện dần theo vòng bằng mặt nạ strokeEnd (GPU, không vẽ lại) ──
@interface AutoACDonutView : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *values;
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@property (nonatomic) double total;
@property (nonatomic) CGFloat thickness;
@property (nonatomic, strong) UILabel *centerTop;
@property (nonatomic, strong) UILabel *centerBottom;
@property (nonatomic, copy) NSString *builtSig;
@property (nonatomic) BOOL grown;
@end

static NSString *const kCollapsedPrefix = @"kCollapsed.";

@interface AutoACGestureHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture;
- (void)dismissHint:(UITapGestureRecognizer *)gesture;
@end

// Nhấn giữ trong khối "TẢI XUỐNG · ĐANG CHẠY / HÀNG CHỜ": nút huỷ → huỷ toàn bộ (kèm xác nhận);
// tên tệp/video/âm thanh (đang tải hoặc đang trong hàng chờ) → mở ngay video đó trong app YouTube.
@interface AutoACDLPress : NSObject
+ (instancetype)shared;
- (void)cancelAll:(UILongPressGestureRecognizer *)g;
- (void)openCurrent:(UILongPressGestureRecognizer *)g;
- (void)openRow:(UILongPressGestureRecognizer *)g;
@end

extern const char kAutoACAttachedKey;
static NSString *const kLogoHintShownKey = @"kLogoHintShown";
static NSString *const kLogoHintCountKey = @"kLogoHintCount";   // số lần đã nhắc (tối đa 2: lần cài đầu và một lần ở bản cài kế tiếp)
static NSString *const kLogoHintBuildKey = @"kLogoHintBuild";   // bản cài đã nhắc gần nhất: mỗi bản cài chỉ nhắc một lần

// Thẻ mời dùng thử / mua Premium (YouTube Music Premium...) nhận theo mã định danh của phần tử.

// Mô tả có dấu hiệu của video thật (đường dẫn xem / mã video): thẻ quảng cáo, game, Mix không có các dấu hiệu này
static NSString *const kAutoACFilterLockKey = @"AutoACFilterLock";
enum { AutoACSecShorts = 1, AutoACSecLive = 2, AutoACSecGame = 4 };
static const char *const kAutoACAINeedles[] = {
    "ai generated", "ai-generated", "ai_generated", "aigenerated", "altered or synthetic", "synthetic media", "made with ai",
    "created with ai", "generated by ai", "generated with ai", "#aivideo", "#aiart", "#aigc", "veo 3", "veo3", "sora 2", "sora2",
    "do ai tạo", "được tạo bằng ai", "tạo bằng ai", "nội dung tổng hợp", "đã thay đổi hoặc tổng hợp", "ai tạo ra", NULL };
static const char *const kAutoACGameNeedles[] = {
    "playables", "mini_app", "miniapp", "game_shelf", "gaming_shelf", "mini_games", "minigame", "femini_app", "fegaming",
    "yt_playable", "playable_", "/playables", NULL };
static const char *const kAutoACAIWeakNeedles[] = {
    "ai video", "ai music", "ai cover", "ai song", "ai voice", "giọng ai", "lồng tiếng ai", "text-to-video", "midjourney",
    "stable diffusion", "kling", "hailuo", "deepfake", "voice clone", "trí tuệ nhân tạo", "#sora", "#veo", "#midjourney",
    "generado por ia", "généré par ia", "ai-generiert", "von ki generiert", "ai生成", NULL };
static NSString *const kAIListFetchedKey = @"AutoACAIListFetched";
#define kPlayerToolSize AutoACToolSize()
static const CGFloat kPlayerIconScale = 26.0 / 32.0;   // icon (ảnh chuẩn hoá 30pt) thu về ≈ 0,75 đường kính vòng kính, giống icon bánh răng gốc nằm trong kính của nó
static const CGFloat kFloatSize = 32;   // cỡ vòng kính của nút nổi: icon 22pt nằm giữa, chừa viền kính rộng hơn (trước 34)

// ── Phủ nút AutoAC lên nút "Tải xuống" gốc của YouTube dưới video ──
extern const char kAutoACDLOverlayKey;
// Gọi từ layoutSubviews của các lớp Shorts: một nút duy nhất, gắn vào lớp đang hiển thị giữa màn hình
// Nút Lưu của Shorts: nhận theo tên hiển thị (nhãn) vì mã định danh của nó không cố định
extern const char kAutoACSaveScanKey;
extern const char kAutoACPlaySymbolKey;
@interface AutoACSpeedReset : NSObject
+ (instancetype)shared;
- (void)handle:(UILongPressGestureRecognizer *)g;
@end
@interface AutoACPiP : NSObject <AVPictureInPictureControllerDelegate>
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *layer;
@property (nonatomic, strong) UIView *host;
@property (nonatomic, strong) AVPictureInPictureController *controller;
@property (nonatomic) BOOL busy;
@property (nonatomic) CFTimeInterval startedAt;
@property (nonatomic) double lastTime;   // giây đang phát trong PiP, nhớ lúc sắp thoát để đưa trình phát YouTube về đúng chỗ
// Pre-fetch stream URL khi video bắt đầu phát → bấm PiP thì dùng ngay, không chờ fetch
@property (nonatomic, strong) NSURL *preparedURL;
@property (nonatomic, copy) NSString *preparedVideoID;
@property (nonatomic, strong) NSURL *warmURL;   // URL của bộ phát đã dựng sẵn
@property (nonatomic, weak) UIView *shortsHost;       // PiP mở từ nút PiP trong Shorts: lớp Short chứa nút (nil = PiP của video thường)
@property (nonatomic, copy) NSString *forcedVideoID;  // mã Short được chọn (Shorts không đi qua gPlayerVC)
@property (nonatomic) double forcedTime;              // giây Short đang phát lúc bấm
+ (instancetype)shared;
- (void)toggle;
- (void)toggleForShortsID:(NSString *)videoID time:(double)time host:(UIView *)host;
- (void)stopForYouTube;
- (void)prepareForVideo:(NSString *)videoID;
- (void)prewarmWithURL:(NSURL *)url videoID:(NSString *)videoID;
@end

static const CGFloat kSpeedRow = 26;

@interface AutoACSpeedSource : NSObject <UIScrollViewDelegate>
@property (nonatomic, strong) NSArray<UILabel *> *labels;
@property (nonatomic, strong) NSIndexSet *accentRows;   // hàng nổi bật (mặc định, tắt): chạm tới thì rung mạnh hơn
@property (nonatomic, copy) void (^onChange)(NSInteger row);   // gọi ngay khi cuộn qua từng hàng (tốc độ)
@property (nonatomic, copy) void (^onSettle)(NSInteger row);   // gọi một lần khi dừng hẳn sau khi đổi hàng (hẹn giờ)
@property (nonatomic) BOOL changed;
@property (nonatomic) NSInteger lastRow;
@property (nonatomic) NSUInteger token;
@property (nonatomic, weak) UIScrollView *scroll;
- (void)labelTapped:(UITapGestureRecognizer *)tap;
- (void)refresh:(UIScrollView *)sv;
- (void)releasedAfter:(NSTimeInterval)delay;
@end
extern const char kAutoACLoopArmedKey;
@interface AutoACLockShield : UIView
@property (nonatomic, strong) UIButton *unlockButton;
@property (nonatomic, weak) UIView *anchorView;          // nút Khoá màn hình trên Overlay mà người dùng vừa bấm
@property (nonatomic) CGPoint anchorCenter;              // tâm nút đó (toạ độ của tấm chắn), chốt lúc khoá
@property (nonatomic) CGSize anchorBoundsSize;
@property (nonatomic) BOOL hasAnchor;
@property (nonatomic) BOOL draggingUnlock;                // đang kéo nút Mở khoá: layoutSubviews không đặt lại vị trí
@property (nonatomic) CGPoint dragStartCenter;
@property (nonatomic) BOOL previousIdle;
@property (nonatomic, strong) NSTimer *watch;
@property (nonatomic) NSInteger fadeToken;
@property (nonatomic, strong) NSMapTable<UIView *, NSNumber *> *hiddenSaved;   // trạng thái hidden gốc của các lớp điều khiển
@end

extern const char kAutoACToolsKey, kAutoACGearKey;
// Nút thu gọn (v) góc trái đối xứng với ⚙️ qua tâm trình phát: cùng tâm dọc, cách mép trái bằng đúng khoảng ⚙️ cách mép phải.
// Chỉ dịch bằng transform (không đụng khung YouTube đặt) và chỉ khi nút không đang chạy hiệu ứng riêng.
// Nút thu gọn (⌄) chỉ tồn tại ở chế độ dọc; chế độ ngang không bao giờ có nên mọi logic về nó bị bỏ qua (tránh nhầm nút khác góc trái là ⌄)
static const CGFloat kAutoACChevronNudgeX = 4.0;   // nút (v) chế độ dọc dịch sang trái (pt)
static const CGFloat kAutoACColGapOffset = 10.0;   // khoảng cách giữa mép icon của hai khung kề nhau: 10pt (kính mỗi bên đệm 2pt → khe kính 6pt), dùng cho cả 4 khung
static const CGFloat kAutoACTopRowExtraGap = 5.0;   // khe thêm giữa hàng gốc YouTube (cast, tự động phát, CC, ⚙️) và hàng Overlay trên: trước đây hai hàng dính nhau; cột trái/phải bắt đầu dưới hàng này nên tự thấp xuống theo

void AutoACOpenOwnerChannel(void);
void AutoACShowVideoInfo(void);
void AutoACPresentTextTools(NSString *heading, NSString *text, NSString *copiedMsg, NSString *handle);

NSString *AutoACTitlePillTextAt(UIView *root, CGPoint ptInRoot);
@interface AutoACTitlePill : UIView
@property (nonatomic, strong) UIVisualEffectView *glass;
@property (nonatomic, strong) UIView *clip;
@property (nonatomic, strong) UILabel *titleLabel, *subLabel;
@property (nonatomic, copy) NSString *marqueeSig;
@end

// Đồng bộ độ mờ / ẩn của các nút với nút bánh răng để chúng tự ẩn cùng thanh điều khiển của YouTube
extern const char kAutoACFloatLinkKey;
@interface AutoACFloatSync : NSObject
@property (nonatomic, weak) UIView *overlay;
@property (nonatomic) NSUInteger n;
@property (nonatomic) BOOL wasInvisible;
- (void)tick:(CADisplayLink *)link;
@end
extern const char kAutoACLoadingSpinnerKey;
static const CGFloat kAutoACFSRingRatio = 0.78;   // đường kính vòng tròn nút toàn màn hình / cỡ nút Overlay

@interface AutoACBottomSync : NSObject
@property (nonatomic, weak) UIView *bar;
@property (nonatomic) NSUInteger n;
@property (nonatomic, copy) NSString *lastSig;
- (void)tick:(CADisplayLink *)link;
@end
#define kAutoACClockTag 0xAC7C10

extern const char kAutoACShortsSkipKey;
// ── Tránh tai thỏ / Dynamic Island khi xem toàn màn hình ngang: video rộng (từ khoảng 2:1) được thu hẹp vào vùng an toàn ──
static const CGFloat kNotchSlack = 21.5;   // vùng an toàn rộng hơn tai thỏ thật; phần này vẫn chưa chạm Dynamic Island

#pragma mark - Biến dùng chung
extern NSInteger gSafeLevel;
extern NSInteger gAdvSeen;
extern NSInteger gAdvBlocked;
extern NSInteger gAdvTickArmed;
extern BOOL gListOnChannelPage;
extern BOOL gListFilterAllowed;
extern CFTimeInterval gListScopeLockUntil;
extern NSString *gListTabIdent;
extern NSInteger gFeedCellsSeen;
extern NSInteger gDropShelf;
extern NSInteger gDropPost;
extern NSInteger gDropMix;
extern NSInteger gDropGame;
extern NSInteger gDropBanner;
extern NSInteger gDropLive;
extern NSString *gAdvLast;
extern NSInteger gPiPBlockedStarts;
extern NSInteger gPiPFlagForced;
extern NSInteger gPiPYTBlocked;
extern NSString *gPiPYTHooked;
extern BOOL gBottomFading;
extern CFTimeInterval gAutoACLastTouchEnd;
extern BOOL gPiPResignLatch;
extern NSMutableOrderedSet<NSString *> *gReelSeen;
extern const void *kAutoACTopWantedKey;
extern const void *kAutoACBotWantedKey;
extern NSString *gFullscreenSnap;
extern NSMutableDictionary<NSNumber *, NSString *> *gSnapByLayout;
extern NSString *gLayoutsSeen;
extern NSString *gPlayPauseDiag;
extern NSString *gPlayerTopInfo;
extern NSMutableOrderedSet<NSString *> *gOverlaySeen;
extern NSMutableOrderedSet<NSString *> *gFilterNotes;
extern NSMutableOrderedSet<NSString *> *gPremiumSeen;
extern NSMutableArray<NSString *> *gAutoACEventLog;
extern NSInteger gACGScrollSetCount;
extern NSInteger gACGScrollNotifyCount;
extern NSInteger gACGFeedCount;
extern NSInteger gACGEligibleCount;
extern BOOL gACGNotifyHooked;
extern BOOL gACGSetOffsetHooked;
extern NSString *gACGLastScrollDesc;
extern Class *gScanClasses;
extern unsigned int gScanCount;
extern NSString *gPreviousTrace;
extern NSString *gPrevRunNote;
extern NSString *gHeldDir;
extern volatile CFTimeInterval gCacheMeasuredAt;
extern __weak UIView *gHub;
extern BOOL gCleaning;
extern __weak UIView *gMenu;
extern int gNavDir;
extern CFTimeInterval gNavStamp;
extern CFTimeInterval gDismissStamp;
extern BOOL gMenuRestoreScroll;
extern NSString *gStorageReport;
extern NSArray<NSArray *> *gStorageBreakdown;
extern unsigned long long gStorageRemovable;
extern unsigned long long gStorageCacheTotal;
extern __weak id gPlayerVC;
extern NSDate *gSleepEnd;
extern NSUInteger gSleepToken;
extern BOOL gDownloading;
extern BOOL gDLPaused;
extern BOOL gDLCancelled;
extern double gDLFraction;
extern NSString *gDLLabel;
extern NSString *gDLName;
extern BOOL gToPhotos;
extern NSString *gVideoIDOverride;
extern NSInteger gSheetSelected;
extern NSIndexSet *gSheetHoldRows;
extern NSArray<NSString *> *gSheetIcons;
extern BOOL gSheetBoxMessage;
extern void (^gSheetBackHandler)(void);
extern __weak UIView *gSheetBackdrop;
void AutoACReopenDownloadMenu(void);
void AutoACShowImageViewer(UIImage *image, NSURL *url);
BOOL AutoACNativeDownloadAvailable(NSString *vid);
void AutoACReplayNativeDownload(void);
extern void (^gSheetHoldHandler)(NSInteger index);
extern BOOL gSleepAtEnd;
extern NSMutableDictionary<NSString *, NSString *> *gDLBatchTitles;
extern NSInteger gDLBatchDone;
extern NSInteger gDLBatchFail;
extern NSInteger gDLBatchTotal;
extern NSMutableArray<void (^)(void)> *gDLQueue;
extern NSMutableArray<NSString *> *gDLQueueIDs;
extern __weak id gZoomNode;
extern void AutoACShowWheel(UIView *button, NSArray<NSString *> *texts, NSIndexSet *accentRows, NSInteger startRow, void (^onChange)(NSInteger), void (^onSettle)(NSInteger));
extern NSArray<NSDictionary *> *gSponsorSegments;
extern double gSponsorHighlightTime;   // thời điểm (giây) đoạn hay nhất của video đang xem; -1 nếu chưa có / không có
extern CGPoint gLastMenuAnchor;
extern NSInteger gACGTabSeen;
extern NSInteger gACGTabShown;
extern BOOL gACGTabHooked;
extern BOOL gACGGlassHooked;
extern __weak UIViewController *gACGVisibleReelRoot;
extern NSString *gACGIconColorDiag;
extern const void *ACGBarWhitenedKey;
extern BOOL gACGShortsTabActive;
extern NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSString *> *> *gACGExtraDump;
extern __weak UIView *ACGMinimizeBar;
extern BOOL ACGMinimizeEnabled;
extern NSString *ACGSelectedTabIdent;
extern CGFloat gAutoACToolStep;
extern NSString *gAutoACTitleDiag;
extern __weak UIWindow *gPressWindow;
extern CGPoint gPressStart;
extern NSUInteger gPressToken;
extern CFTimeInterval gShortsOnScreenAt;
extern NSHashTable<UIView *> *gBottomBars;
extern CFTimeInterval gLastTimeTickAt;
extern BOOL gAutoACOwnPiPStarting;
extern NSString *gLoopVideoID;
extern NSMapTable<Class, NSValue *> *gNotchOriginals;

#pragma mark - Hàm dùng chung
NSObject *AutoACGlobalLock(void);
void AutoACEnsureClassScan(void);
void AutoACEvent(NSString *fmt, ...);
void AutoACLog(NSString *cat, NSString *fmt, ...);          // ghi theo nhóm (kính, overlay, tab, thao tác…)
void AutoACLogDetail(NSString *cat, NSString *fmt, ...);    // như trên nhưng chỉ khi bật "Nhật ký chi tiết"
NSInteger AutoACLogLevel(void);                             // 0 tắt hẳn (không ghi gì), 2 chi tiết (khi bật Nhật ký chẩn đoán)
void AutoACStallWatchSet(BOOL on);   // đo khựng luồng chính, chỉ khi bật nhật ký chẩn đoán
NSArray<NSString *> *AutoACLogSnapshot(NSString *cat, NSUInteger limit);   // cat = nil: mọi nhóm, trộn theo thời gian
BOOL AutoACGlassNote(NSString *zone, NSString *state, NSString *detail);   // sổ trạng thái kính; ghi nhật ký khi ĐỔI trạng thái
NSString *AutoACGlassRegistryText(void);
void AutoACAction(NSString *fmt, ...);
void AutoACTrace(const char *msg);
NSInteger AutoACShortsMode(void);
UIWindow *AutoACKeyWindow(void);
NSString *AutoACVersionTag(void);
NSString *AutoACYouTubeVersion(void);
NSString *AutoACVersionLine(void);
UIVisualEffectView *AutoACMakeGlass(CGFloat radius);
void AutoACStyleShadow(UIView *container, float opacity, CGFloat radius, CGSize offset);
unsigned long long AutoACDirectorySize(NSString *path);
unsigned long long AutoACScanDir(NSString *dir, NSTimeInterval minAge, NSMutableArray<NSURL *> *removable, NSMutableArray<NSNumber *> *sizes);
unsigned long long AutoACClearCache(BOOL manual);
UIColor *AutoACSpeedAccent(void);
void AutoACShowHub(NSString *symbol, UIColor *tint, NSString *text, NSString *suffix, NSTimeInterval duration);
void AutoACShowCacheHub(unsigned long long bytes);
void AutoACSetPopAnchorFromView(UIView *v);
void AutoACSmooth(NSTimeInterval duration, CGFloat damping, void (^anim)(void), void (^done)(BOOL));
void AutoACPopIn(UIView *card, UIView *backdrop);
void AutoACDismissMenu(void);
void AutoACAddHighlight(UIButton *button);
void AutoACApplyShortsPreference(UIView *bar);
void AutoACFindViews(UIView *root, NSString *className, NSMutableArray<UIView *> *out);
void AutoACPinCardWidth(UIView *card, UIWindow *window);
void AutoACRefreshStorageReportForce(BOOL force, void (^done)(void));
NSString *AutoACFormatBytes(unsigned long long bytes);
NSString *AutoACCurrentVideoID(void);
UIViewController *AutoACTopViewController(void);
extern void (^gSheetNameEdit)(NSString *newName);
void AutoACPresentSheet(NSString *title, NSString *message, NSArray<NSString *> *options, void (^pick)(NSInteger index));
BOOL AutoACSleepActive(void);
void AutoACSetSleepTimer(NSInteger minutes);
NSURLSession *AutoACPrivateSession(void);
NSData *AutoACHTTP(NSURLRequest *request, NSInteger *status);
NSString *AutoACFetchVisitor(void);
void AutoACInstallAuthCapture(void);
NSDictionary *AutoACFetchPlayer(NSString *videoID, NSString *visitor);
void AutoACPhotosAdd(void (^change)(void), void (^done)(BOOL ok));
BOOL AutoACDownloadBusy(void);
void AutoACResumeDownloadsOnce(void);
void AutoACCancelAllDownloads(void);     // huỷ lượt đang tải + toàn bộ hàng chờ + đợt tải danh sách phát, kèm dọn lượt dở đã lưu
NSString *AutoACCurrentDownloadVideoID(void);   // mã video đang tải hiện tại (nil nếu không có)
void AutoACCheckForUpdate(void);         // nút "Kiểm tra cập nhật" ở trang Thông tin (gọi KyicUpdate.h nếu có)
void AutoACStartDownload(BOOL audioOnly);
double AutoACCurrentTime(void);
void AutoACPausePlayer(void);
void AutoACResumePlayer(void);
void AutoACWithPlayerInfo(void (^block)(NSDictionary *json, NSString *videoID));
void AutoACCopyText(NSString *text, NSString *doneMessage);
void AutoACCopySubtitles(BOOL stamps, NSString *tlang);
void AutoACCopySubtitlesDirect(void);
void AutoACDownloadSubtitles(void);
void AutoACCopyLinkDirect(void);
id AutoACNodeValue(id node, NSString *name);
void AutoACInstallCommentCellHook(void);
void AutoACAttachCommentGestures(void);
void AutoACAttachPostSaveButton(UIView *container);
void AutoACShowCopyMenu(void);
NSString *AutoACEscapeForQuery(NSString *value);
void AutoACShowExternalMenu(UIView *button);
void AutoACSaveThumbnail(void);
BOOL AutoACApplyRate(id object, double rate, NSInteger depth);
void AutoACShowPlaybackSettings(void);
void AutoACSponsorLoad(NSString *videoID);
BOOL AutoACSeekSeconds(id player, double seconds);
void AutoACSponsorEvaluate(id player, double time);
void AutoACSponsorPOILoad(NSString *videoID);   // tải thời điểm "đoạn hay nhất" (poi_highlight), nếu bật
NSInteger AutoACJumpToHighlight(id player);     // bấm lặp lại: 1=đã nhảy tới đoạn hay nhất (nhớ vị trí cũ), 2=đã quay lại vị trí cũ, 0=chưa có đoạn hay nhất
void AutoACShowPanel(NSString *titleText, NSString *subText, UIView *content, CGFloat top, NSString *resetTitle, void (^reset)(void));
void AutoACShowSponsorCategories(void);
NSComparisonResult AutoACCompareVI(NSString *a, NSString *b);
NSArray<NSString *> *AutoACAllPrefKeys(void);
void AutoACRestartHint(void);
void AutoACExportSettings(void);
void AutoACImportSettings(void);
BOOL ACGFeatureEnabled(NSString *key);
BOOL ACGIsPivotBarView(UIView *view);
BOOL ACGPivotItemSelected(UIView *view);
BOOL ACGBarShowsShorts(UIView *view);
BOOL ACGAppIsDark(UIView *view);
void ACGRecolorExtraTabs(UIView *anyItem);
NSInteger ACGTabBarGlassMode(void);
void ACGInstallLiquidGlassDesign(void);
void ACGCollectPivotItems(UIView *view, NSMutableArray<UIView *> *items);
UIVisualEffect *ACGMakeGlassEffect(BOOL interactive);
UIView *ACGSelectedPivotItem(UIView *bar);
BOOL ACGBarMinimized(UIView *bar);
void ACGBarSpring(NSTimeInterval response, CGFloat damping, NSTimeInterval delay, dispatch_block_t animations, void (^completion)(BOOL));
NSString *ACGPivotItemIdentifier(UIView *item);
BOOL ACGLiquidGlassAvailable(void);
BOOL ACGAutoHideIsHidden(UIView *bar);
id ACGNativeDockOwner(UIView *bar);
NSInteger ACGFrostedTabBarMode(void);
void ACGApplyPivotBarBackground(UIView *receiver);
void ACGRefreshPivotBarBackground(void);
void ACGInstallTabBarHooks(void);
UIView *ACGChoicePill(NSString *text, UIColor *tint, void (^tap)(void));
void ACGChoicePillSetActive(UIView *pill, BOOL active);
void ACGLayoutPillRow(NSArray<UIView *> *pills, CGFloat width, CGFloat y);
NSString *ACGDiagnosticsLine(void);
void AutoACOverlayLayout(NSArray<NSString *> **topOut, NSArray<NSString *> **bottomOut, NSArray<NSString *> **offOut);
NSString *AutoACOverlayNames(NSArray<NSString *> *ids);
void AutoACOverlayMigrateLegacy(void);
NSAttributedString *AutoACBoardEyebrowText(NSString *text, UIColor *accent);
NSAttributedString *AutoACBoardEyebrowWithSymbol(NSString *symbol, NSString *text, UIColor *accent);
void AutoACPresentOverlayEditor(void);
void ACGPresentTabEditor(void);
void AutoACPresentStoragePanel(void);
NSArray<AutoACItem *> *AutoACBuildItems(void);
UILabel *AutoACLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color);
void AutoACDumpTree(UIView *root, UIView *rel, int depth, int maxDepth, NSMutableArray<NSString *> *lines);
void AutoACShowMenu(CGPoint anchor);
BOOL AutoACPointIsOnLogo(UIWindow *window, CGPoint point);
void AutoACAttachToWindow(UIWindow *window);
void AutoACCancelPress(void);
void AutoACScheduleLogoHint(UIWindow *window);
BOOL AutoACHook(NSString *className, NSString *selectorName, BOOL classMethod, const char *prefix, AutoACHookMaker maker);
void AutoACInstallPaidPromoHooks(void);
void AutoACInstallPromoHooks(void);
void AutoACSetOwnedHidden(UIView *view, BOOL hide);
void AutoACApplyContentRules(UIView *view);
BOOL AutoACIsReelRootClass(Class c);
BOOL AutoACWatchPageOnScreen(void);
void AutoACInstallShortsShelfHooks(void);
BOOL AutoACGlassOn(__unused NSString *key);
UIVisualEffectView *AutoACMakeGlassViewStyle(BOOL clear);
void AutoACShapeGlass(UIVisualEffectView *glass, CGRect frame);
void AutoACInstallGlassChromeHooks(void);
void AutoACInstallContentHooks(void);
void AutoACOpenDownloadMenuForID(NSString *vid, BOOL inShorts);
CGFloat AutoACToolSize(void);
void AutoACAttachDownloadOverlay(UIView *view);
id AutoACObj(id receiver, NSArray<NSString *> *names);
void AutoACRelayoutPlayerButton(void);
void AutoACRelayoutPlayerTools(void);
void AutoACShowWheel(UIView *button, NSArray<NSString *> *texts, NSIndexSet *accentRows, NSInteger startRow, void (^onChange)(NSInteger), void (^onSettle)(NSInteger));
void AutoACLoopTick(id player);
void AutoACRefreshSleepButton(void);
char AutoACReturnKind(id obj, SEL sel);
id AutoACGetter(id obj, NSString *name);
void AutoACInstallPlayerFloatHook(void);
void AutoACInstallShortsButtonHooks(void);
void AutoACInstallPostToolsHooks(void);
double AutoACPlayerDouble(id player, NSArray<NSString *> *names);
void AutoACShortsTick(id player);
void AutoACInstallNoAutoplayHook(void);
void AutoACInstallPlayFixHooks(void);
void AutoACInstallShortsNoScrollHook(void);
id AutoACMsgObj(id obj, NSString *name);
void AutoACInstallAgeHooks(void);
void AutoACInstallPlayLimitHooks(void);
void AutoACInstallCaptionHooks(void);
void AutoACScheduleDeviceCaptions(id playerVC);
BOOL AutoACShortsPiPBlocked(void);
NSUInteger AutoACPiPTrackedCount(void);
void AutoACInstallShortsPiPHooks(void);
void AutoACInstallPremiumLogoHook(void);
void AutoACQueueOpen(NSString *vid);
void AutoACQueueShow(void);
void AutoACQueueTick(id player);
void AutoACInstallMenuQueueHook(void);
void AutoACInstallLiveShortsHooks(void);
void AutoACInstallHDRHooks(void);
void AutoACInstallNotchHooks(void);
BOOL AutoACUseVietnamese(void);
NSDictionary<NSString *, NSString *> *AutoACBundleStrings(void);
NSDictionary<NSString *, NSString *> *AutoACEnglishTable(void);
NSString *AutoACT(NSString *vi);
NSString *AutoACTranslateString(NSString *vi);

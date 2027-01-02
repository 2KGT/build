#import <UIKit/UIKit.h>

// keyWindow can be nil in scene based apps.
UIWindow *YTMUWindow(void);

// Downloads without FFmpeg. Approach taken from AutoAC (GPL-3.0).
// Hộp chọn ở giữa màn hình, tiêu đề in hoa có màu.
void YTMUMenu(NSString *title, NSString *message, NSArray<NSString *> *choices, void (^picked)(NSInteger index));

@interface YTMUDownloader : NSObject
+ (NSArray<NSDictionary *> *)jobs;
+ (void)notify:(NSString *)text;
+ (void)restore;
+ (void)pause:(NSString *)videoID;
+ (void)resume:(NSString *)videoID;
+ (void)cancel:(NSString *)videoID;
+ (void)downloadAudio:(NSString *)videoID name:(NSString *)name coverURL:(NSString *)coverURL toFiles:(BOOL)toFiles;
+ (void)saveImage:(NSString *)imageURL toFiles:(BOOL)toFiles;
+ (void)saveCoverForVideoID:(NSString *)videoID toFiles:(BOOL)toFiles;
@end

// Khung trạng thái ở đầu trang Tải xuống.
@interface YTMUStatusView : UIView
@property (nonatomic, strong) NSArray<NSDictionary *> *jobs;
@property (nonatomic, assign) BOOL counted;
- (CGFloat)reload:(CGFloat)width; // trả về chiều cao, 0 nếu không có gì
@end

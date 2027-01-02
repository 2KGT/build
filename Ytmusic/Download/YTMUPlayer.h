#import <UIKit/UIKit.h>

// Trình phát của trang Thư viện. Báo "YTMUPlayerChanged" khi đổi bài hoặc trạng thái.
@interface YTMUPlayer : NSObject
+ (void)playFiles:(NSArray<NSString *> *)files index:(NSInteger)index; // tên tệp trong Documents/Ytmusic
+ (NSString *)currentFile;
+ (BOOL)isPlaying;
+ (float)level;          // độ to hiện tại 0..1, cho hiệu ứng hình ảnh
+ (double)position;
+ (double)duration;
+ (void)seek:(double)seconds;
+ (UIImage *)cover;
+ (UIColor *)accent;     // màu lấy từ ảnh bìa nếu bật "Phát theo màu trang"
+ (float)speed;
+ (void)cycleSpeed;
+ (BOOL)shuffle;
+ (void)toggleShuffle;
+ (BOOL)repeatOne;
+ (void)toggleRepeat;
+ (void)toggle;
+ (void)next;
+ (void)previous;
+ (void)stop;
+ (void)openFullPlayer;
@end

// Cài đặt -> Hiệu ứng phát (YTMUNowPlaying.m)
@interface YTMUEffectsSettings : UITableViewController
@end
@interface YTMUNowPlaying : UIViewController
@end

// Lấy từ YTMACE (https://github.com/itzzace/ytmace), giấy phép MIT - xem LICENSE cùng thư mục.
// Thay cho phần ghi log của YTMACE: đưa vào Nhật ký của Ytmusic.
#import <Foundation/Foundation.h>

FOUNDATION_EXPORT void YTMULog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

#define YTMACEDebugLog(category, ...) ((void)0)
#define YTMACEDownloadLog(category, ...) YTMULog(__VA_ARGS__)

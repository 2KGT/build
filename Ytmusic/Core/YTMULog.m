// Nhật ký của tweak: ghi ra file, xem trong Cài đặt -> Nhật ký.
#import "Ytmusic.h"
#import <objc/runtime.h>

// Không đặt trong Caches để nút "Xoá bộ nhớ đệm" không xoá mất.
static NSString *logPath(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"ytmu.log"];
}

static dispatch_queue_t logQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("ytmu.log", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

static void append(NSString *line) {
    NSString *path = logPath();
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    unsigned long long size = [[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil] fileSize];
    if (size > 300 * 1024) [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!handle) {
        [data writeToFile:path atomically:YES];
        return;
    }
    @try {
        [handle seekToEndOfFile];
        [handle writeData:data];
    } @catch (NSException *e) {}
    [handle closeFile];
}

BOOL YTMULogEnabled(void) {
    id value = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"][@"logEnabled"];
    return value ? [value boolValue] : YES;
}

void YTMULog(NSString *format, ...) {
    if (!YTMULogEnabled()) return;
    va_list args;
    va_start(args, format);
    NSString *text = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSDateFormatter *time = [NSDateFormatter new];
    time.dateFormat = @"dd/MM HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"%@  %@\n", [time stringFromDate:NSDate.date], text];
    dispatch_async(logQueue(), ^{ append(line); });
}

// Cho biết class/hàm mà tweak đang hook có tồn tại trong bản app này không.
static NSString *diagnostics(void) {
    NSDictionary<NSString *, NSArray<NSString *> *> *wanted = @{
        @"YTPageStyleController": @[@"pageStyle"],
        @"YTPageStyleControllerImpl": @[@"pageStyle"],
        @"YTColor": @[@"black0"],
        @"YTCommonColorPalette": @[@"textPrimary", @"darkPalette", @"lightPalette"],
        @"YTPlayerViewController": @[@"playerResponse", @"contentPlayerResponse", @"activeVideo", @"currentVideoID", @"contentVideoID"],
        @"YTMWatchViewController": @[@"playerViewController"],
        @"YTMMiniPlayerViewController": @[],
        @"YTMWatchView": @[@"isExpanded"],
        @"YTPivotBarView": @[@"setRenderer:"],
        @"ELMTouchCommandPropertiesHandler": @[@"handleTap"],
        @"M3CLiquidGlass": @[@"isLiquidGlassAvailable"]};
    NSMutableString *out = [NSMutableString stringWithString:@"--- Kiểm tra hook ---\n"];
    for (NSString *name in [wanted.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        Class cls = NSClassFromString(name);
        [out appendFormat:@"%@: %@\n", name, cls ? @"có" : @"KHÔNG CÓ"];
        if (!cls) continue;
        for (NSString *method in wanted[name]) {
            SEL sel = NSSelectorFromString(method);
            NSString *kind = class_getInstanceMethod(cls, sel) ? @"-" : class_getClassMethod(cls, sel) ? @"+" : nil;
            [out appendFormat:@"    %@ %@\n", kind ?: @"thiếu", method];
        }
    }
    return out;
}

static NSString *report(void) {
    __block NSString *log = nil;
    dispatch_sync(logQueue(), ^{ log = [NSString stringWithContentsOfFile:logPath() encoding:NSUTF8StringEncoding error:nil]; });
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    return [NSString stringWithFormat:@"YouTube Music %@ | Ytmusic %@ | iOS %@\nBundle ngôn ngữ: %@\nCài đặt: %@\n\n%@\n--- Sự kiện ---\n%@",
            info[@"CFBundleShortVersionString"], @(OS_STRINGIFY(TWEAK_VERSION)), UIDevice.currentDevice.systemVersion,
            NSBundle.ytmu_defaultBundle ? @"tìm thấy" : @"KHÔNG THẤY",
            [NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"], diagnostics(), log ?: @"(chưa có)"];
}

NSURL *YTMULogExport(void) {
    NSDateFormatter *day = [NSDateFormatter new];
    day.dateFormat = @"yyyyMMdd-HHmm";
    NSString *name = [NSString stringWithFormat:@"Ytmusic-log-%@.txt", [day stringFromDate:NSDate.date]];
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:name];
    [report() writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return url;
}

NSString *YTMULogText(void) {
    __block NSString *log = nil;
    dispatch_sync(logQueue(), ^{ log = [NSString stringWithContentsOfFile:logPath() encoding:NSUTF8StringEncoding error:nil]; });
    if (log.length > 6000) log = [log substringFromIndex:log.length - 6000];
    return log.length ? log : @"(chưa có)";
}

static NSUncaughtExceptionHandler *previousHandler;

static void onCrash(NSException *e) {
    NSString *line = [NSString stringWithFormat:@"VĂNG APP %@: %@\n%@\n", e.name, e.reason,
                      [e.callStackSymbols componentsJoinedByString:@"\n"]];
    if (YTMULogEnabled()) append(line); // ghi ngay, app sắp thoát
    if (previousHandler) previousHandler(e);
}

__attribute__((constructor)) static void startLog(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        previousHandler = NSGetUncaughtExceptionHandler();
        NSSetUncaughtExceptionHandler(&onCrash);
        YTMULog(@"=== Mở app ===");
    });
}

@implementation YTMULogController {
    UITextView *_text;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Nhật ký";
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    _text = [[UITextView alloc] initWithFrame:self.view.bounds];
    _text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _text.editable = NO;
    _text.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    _text.textColor = UIColor.labelColor;
    _text.text = report();
    [self.view addSubview:_text];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.up"] style:UIBarButtonItemStylePlain target:self action:@selector(share:)],
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"doc.on.doc"] style:UIBarButtonItemStylePlain target:self action:@selector(copyLog)],
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"trash"] style:UIBarButtonItemStylePlain target:self action:@selector(clearLog)]];
}

- (void)copyLog {
    UIPasteboard.generalPasteboard.string = _text.text;
    self.title = @"Đã sao chép";
}

- (void)share:(UIBarButtonItem *)sender {
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[YTMULogExport()] applicationActivities:nil];
    sheet.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)clearLog {
    dispatch_sync(logQueue(), ^{ [NSFileManager.defaultManager removeItemAtPath:logPath() error:nil]; });
    _text.text = report();
}

@end

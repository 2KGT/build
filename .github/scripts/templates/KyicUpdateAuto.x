// KyicUpdateAuto.x — tự kiểm tra cập nhật khi mở app. Build tự chép vào dự án và thêm vào Makefile; không sửa tay.
// Tắt: KyicUpdateSetEnabled(NO) (công tắc trong tweak) hoặc đặt KYIC_AUTO_UPDATE=false khi build.
#import "KyicUpdate.h"

__attribute__((constructor)) static void KyicUpdateAutoInit(void) {
    NSBundle *main = NSBundle.mainBundle;
    if (!main.bundleIdentifier.length || [main.bundlePath hasSuffix:@".appex"]) return;   // bỏ qua tiến trình không phải app (extension…)
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                KyicCheckUpdateOnLaunch();
            });
        });
    }];
}

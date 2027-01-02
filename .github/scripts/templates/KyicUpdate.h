// KyicUpdate.h — kiểm tra cập nhật cho tweak. Build tự chép file này vào dự án (build_engine.py); không sửa trong thư mục dự án.
// Đã tự chạy khi mở app nhờ KyicUpdateAuto.x (cũng do build tạo). Dự án chỉ cần làm thêm nếu muốn:
//   • Nút "Kiểm tra cập nhật":   #import "KyicUpdate.h"   rồi gọi   KyicCheckUpdate();
//   • Công tắc tự kiểm tra:      KyicUpdateSetEnabled(YES/NO);   đọc lại bằng   KyicUpdateIsEnabled()
// Đọc TWEAK_BUILD_VERSION, TWEAK_PACKAGE_ID, TWEAK_UPDATE_URL từ BuildInfo.h (do build tạo ra mỗi lần build).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "BuildInfo.h"

#ifndef TWEAK_BUILD_VERSION
#define TWEAK_BUILD_VERSION @"0"
#endif

#ifndef TWEAK_PACKAGE_ID
#define TWEAK_PACKAGE_ID @""
#endif

#ifndef TWEAK_UPDATE_URL
#define TWEAK_UPDATE_URL @""
#endif

#define KYIC_FN __attribute__((unused)) static

// ── Cài đặt lưu trong NSUserDefaults, khoá theo Package ID nên nhiều tweak không đụng nhau ──
KYIC_FN NSString *KyicKey(NSString *suffix) {
    NSString *pkg = TWEAK_PACKAGE_ID;
    return [NSString stringWithFormat:@"kyic.update.%@.%@", pkg.length ? pkg : @"tweak", suffix];
}

KYIC_FN BOOL KyicUpdateIsEnabled(void) {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:KyicKey(@"enabled")];
    return v ? [v boolValue] : YES;              // mặc định BẬT
}

KYIC_FN void KyicUpdateSetEnabled(BOOL on) {
    [NSUserDefaults.standardUserDefaults setBool:on forKey:KyicKey(@"enabled")];
}

// ── So phiên bản theo từng số: bỏ chữ v, thiếu coi là 0 (1.0 == 1.0.0). Trả 1 / 0 / -1 ──
KYIC_FN NSInteger KyicVersionCompare(NSString *a, NSString *b) {
    NSCharacterSet *trim = [NSCharacterSet characterSetWithCharactersInString:@"vV \t\r\n"];
    NSArray<NSString *> *pa = [[a stringByTrimmingCharactersInSet:trim] componentsSeparatedByString:@"."];
    NSArray<NSString *> *pb = [[b stringByTrimmingCharactersInSet:trim] componentsSeparatedByString:@"."];
    NSUInteger n = MAX(pa.count, pb.count);
    for (NSUInteger i = 0; i < n; i++) {
        NSInteger x = i < pa.count ? pa[i].integerValue : 0;
        NSInteger y = i < pb.count ? pb[i].integerValue : 0;
        if (x != y) return x > y ? 1 : -1;
    }
    return 0;
}

// ── Ghi chú phát hành: bỏ ký tự markdown/HTML thô để đọc được trong hộp thoại ──
KYIC_FN NSString *KyicCleanNotes(id raw) {
    if (![raw isKindOfClass:NSString.class]) return @"";
    NSString *t = raw;
    for (NSString *junk in @[@"**", @"`", @"<b>", @"</b>", @"<code>", @"</code>", @"<i>", @"</i>"]) {
        t = [t stringByReplacingOccurrencesOfString:junk withString:@""];
    }
    NSRegularExpression *head = [NSRegularExpression regularExpressionWithPattern:@"^#{1,6}[ \\t]*" options:NSRegularExpressionAnchorsMatchLines error:nil];
    t = [head stringByReplacingMatchesInString:t options:0 range:NSMakeRange(0, t.length) withTemplate:@""];
    return [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

// ── Hộp thoại: chưa có màn hình để hiện (vừa mở app) thì thử lại vài lần, mỗi lần cách 2 giây ──
KYIC_FN UIViewController *KyicTopViewController(void) {
    UIWindow *win = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (win) break;
    }
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

KYIC_FN void KyicShowAlertTry(NSString *title, NSString *message, NSURL *openURL, int tries) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = KyicTopViewController();
        if (!top) {
            if (tries > 0) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    KyicShowAlertTry(title, message, openURL, tries - 1);
                });
            }
            return;
        }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        if (openURL) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Mở trang tải" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                [UIApplication.sharedApplication openURL:openURL options:@{} completionHandler:nil];
            }]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Để sau" style:UIAlertActionStyleCancel handler:nil]];
        } else {
            [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
        }
        [top presentViewController:alert animated:YES completion:nil];
    });
}

KYIC_FN void KyicShowAlert(NSString *title, NSString *message, NSURL *openURL) {
    KyicShowAlertTry(title, message, openURL, 5);
}

// ── Tải file JSON cập nhật, trả bản mới nhất của ĐÚNG app này (theo Package ID), hoặc lý do thất bại ──
typedef void (^KyicFetchDone)(NSDictionary *latest, NSString *why);

KYIC_FN void KyicFetchLatest(KyicFetchDone done) {
    NSString *urlString = TWEAK_UPDATE_URL;
    NSURL *feed = urlString.length ? [NSURL URLWithString:urlString] : nil;
    if (!feed) { done(nil, @"bản này chưa có địa chỉ kiểm tra cập nhật"); return; }
    NSURLSessionConfiguration *cfg = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.timeoutIntervalForRequest = 10;
    cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];
    [[session dataTaskWithURL:feed completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id root = (data && !err && code == 200) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSArray *apps = [root isKindOfClass:NSDictionary.class] ? root[@"apps"] : nil;
        NSDictionary *app = ([apps isKindOfClass:NSArray.class] && apps.count) ? apps[0] : nil;
        NSString *pkg = TWEAK_PACKAGE_ID;
        for (id a in ([apps isKindOfClass:NSArray.class] ? apps : @[])) {      // JSON có nhiều app: lấy đúng app này, không lấy bừa app đầu
            if ([a isKindOfClass:NSDictionary.class] && [a[@"bundleIdentifier"] isEqual:pkg]) { app = a; break; }
        }
        NSArray *versions = [app isKindOfClass:NSDictionary.class] ? app[@"versions"] : nil;
        NSDictionary *latest = ([versions isKindOfClass:NSArray.class] && versions.count) ? versions[0] : nil;
        NSString *newVer = [latest isKindOfClass:NSDictionary.class] ? latest[@"version"] : nil;
        if (![newVer isKindOfClass:NSString.class] || !newVer.length) {
            done(nil, err ? err.localizedDescription : (code != 200 ? [NSString stringWithFormat:@"máy chủ trả về %ld", (long)code] : @"file cập nhật chưa có phiên bản"));
            return;
        }
        done(latest, nil);
    }] resume];
}

KYIC_FN void KyicPresentUpdate(NSDictionary *latest) {
    NSString *link = latest[@"releaseURL"] ?: latest[@"downloadURL"];
    NSURL *open = [link isKindOfClass:NSString.class] ? [NSURL URLWithString:link] : nil;
    NSString *notes = KyicCleanNotes(latest[@"localizedDescription"]);
    if (notes.length > 600) notes = [[notes substringToIndex:600] stringByAppendingString:@"…"];
    NSString *msg = [NSString stringWithFormat:@"Có bản mới v%@ (đang dùng v%@).%@%@", latest[@"version"], TWEAK_BUILD_VERSION, notes.length ? @"\n\n" : @"", notes];
    KyicShowAlert(@"Có bản cập nhật", msg, open);
}

// Nút "Kiểm tra cập nhật": luôn hiện kết quả (có bản mới / đang là bản mới nhất / không kiểm tra được).
KYIC_FN void KyicCheckUpdate(void) {
    KyicFetchLatest(^(NSDictionary *latest, NSString *why) {
        if (!latest) {
            KyicShowAlert(@"Kiểm tra cập nhật", [NSString stringWithFormat:@"Không kiểm tra được (%@). Kiểm tra mạng rồi thử lại.", why], nil);
            return;
        }
        if (KyicVersionCompare(latest[@"version"], TWEAK_BUILD_VERSION) <= 0) {
            KyicShowAlert(@"Kiểm tra cập nhật", [NSString stringWithFormat:@"Đang là bản mới nhất (v%@).", TWEAK_BUILD_VERSION], nil);
            return;
        }
        KyicPresentUpdate(latest);
    });
}

// Tự kiểm tra khi mở app (KyicUpdateAuto.x gọi): im lặng, chỉ hiện khi có bản mới và CHƯA báo bản đó lần nào.
KYIC_FN void KyicCheckUpdateOnLaunch(void) {
    if (!KyicUpdateIsEnabled()) return;
    KyicFetchLatest(^(NSDictionary *latest, NSString *why) {
        if (!latest) return;
        NSString *newVer = latest[@"version"];
        if (KyicVersionCompare(newVer, TWEAK_BUILD_VERSION) <= 0) return;
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        NSString *last = [d stringForKey:KyicKey(@"last")];
        if (last.length && KyicVersionCompare(newVer, last) <= 0) return;
        [d setObject:newVer forKey:KyicKey(@"last")];
        KyicPresentUpdate(latest);
    });
}

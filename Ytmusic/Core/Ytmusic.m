// Tìm Ytmusic.bundle ở các vị trí thường gặp khi inject hoặc cài bằng .deb (cách của AutoAC, GPL-3.0).
#import "Ytmusic.h"
#import <dlfcn.h>

@implementation NSBundle (YTMU)

+ (NSBundle *)ytmu_defaultBundle {
    static NSBundle *bundle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *main = NSBundle.mainBundle.bundlePath;
        // Cạnh dylib: .../DynamicLibraries/Ytmusic.dylib -> .../Application Support/Ytmusic.bundle
        NSString *near = @"";
        static char marker;
        Dl_info info;
        if (dladdr(&marker, &info) && info.dli_fname) {
            NSString *dir = [[NSString stringWithUTF8String:info.dli_fname] stringByDeletingLastPathComponent];
            near = [[dir stringByAppendingPathComponent:@"../../Application Support/Ytmusic.bundle"] stringByStandardizingPath];
        }
        NSArray<NSString *> *paths = @[
            near,
            [main stringByAppendingPathComponent:@"Ytmusic.bundle"],
            [main stringByAppendingPathComponent:@"Frameworks/Ytmusic.bundle"],
            @"/var/jb/Library/Application Support/Ytmusic.bundle",
            @"/Library/Application Support/Ytmusic.bundle"];
        for (NSString *path in paths) {
            if ([NSFileManager.defaultManager fileExistsAtPath:path]) {
                bundle = [NSBundle bundleWithPath:path];
                if (bundle) break;
            }
        }
    });
    return bundle;
}

@end

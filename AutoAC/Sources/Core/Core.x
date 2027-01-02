#import "AutoAC.h"
#import <mach/mach.h>

// Shared associated-object keys (single address across all files)
const char kAutoACToolsKey = 0, kAutoACGearKey = 0;
const char kAutoACHoldTargetKey = 0;
const char kAutoACCellPressKey = 0;
const char kAutoACTitleGestureKey = 0;
const char kAutoACCommentGestureKey = 0;
const char kAutoACPostSaveKey = 0;
const char kAutoACAttachedKey = 0;
const char kAutoACDLOverlayKey = 0;
const char kAutoACSaveScanKey = 0;
const char kAutoACPlaySymbolKey = 0;
const char kAutoACLoopArmedKey = 0;
const char kAutoACFloatLinkKey = 0;
const char kAutoACLoadingSpinnerKey = 0;
const char kAutoACShortsSkipKey = 0;


NSInteger gSafeLevel = 0;
// Bộ đếm chẩn đoán Shorts: YouTube có gọi "tự sang Short kế" không, và bao nhiêu phần tử đã bị AutoAC chặn
NSInteger gAdvSeen = 0, gAdvBlocked = 0, gAdvTickArmed = 0;
BOOL gListOnChannelPage = NO;   // đang xem trang kênh (Trang chủ vẫn là tab đang chọn): không lọc Short / bài đăng ở đây
BOOL gListFilterAllowed = YES;   // tab hiện tại có được lọc danh sách không (chỉ Trang chủ)
CFTimeInterval gListScopeLockUntil = 0;   // vừa đổi tab: giữ kết quả của chính lần đổi tab, chưa cho quét lại
NSString *gListTabIdent = nil;
NSInteger gFeedCellsSeen = 0;   // số ô bảng tin đã duyệt qua (hiện ở Chẩn đoán để biết bộ lọc có chạy không)
NSInteger gDropShelf = 0, gDropPost = 0, gDropMix = 0, gDropGame = 0, gDropBanner = 0, gDropLive = 0;   // số mục đã bỏ khỏi danh sách (hiện ở Chẩn đoán)
NSString *gAdvLast = nil;
NSInteger gPiPBlockedStarts = 0, gPiPFlagForced = 0, gPiPYTBlocked = 0;   // chẩn đoán chặn PiP Short: số lần chặn startPictureInPicture / ép cờ về NO / chặn hàm PiP của YouTube
NSString *gPiPYTHooked = nil;   // các hàm PiP của YouTube đã gắn (hiện ở trang "i")
BOOL gBottomFading = NO;   // hàng dưới đang mờ dần/hiện lại: nhịp đồng bộ tăng lên 60
CFTimeInterval gAutoACLastTouchEnd = 0;   // lúc ngón tay nhấc ra gần nhất: phân biệt PiP do người dùng bấm với PiP tự bật khi thoát app
BOOL gPiPResignLatch = NO;   // chốt: lúc app rời màn hình mà đang ở Short thì giữ chặn suốt thời gian ở nền
NSMutableOrderedSet<NSString *> *gReelSeen = nil;   // mã · nhãn các nút cột phải của Shorts (hiện ở trang "i" để chẩn đoán)
const void *kAutoACTopWantedKey = &kAutoACTopWantedKey;   // tên nút hàng trên đang được hiện (nút dư vì thiếu chỗ bị ẩn chủ ý)
const void *kAutoACBotWantedKey = &kAutoACBotWantedKey;   // như trên cho hàng dưới
NSString *gFullscreenSnap;
NSMutableDictionary<NSNumber *, NSString *> *gSnapByLayout;   // ảnh chụp mới nhất của từng giá trị layout (2, 3…), không bị chụp sau đè lên
NSString *gLayoutsSeen;
NSString *gPlayPauseDiag = nil;   // trạng thái nút Phát/Dừng gốc và phát hiện đang tải (chẩn đoán)
NSString *gPlayerTopInfo = nil;   // các nút gốc hàng trên của trình phát đã thấy (chẩn đoán: nút tự động phát có hay không)
NSMutableOrderedSet<NSString *> *gOverlaySeen = nil;   // mã view thấy trong lớp phủ Shorts (để biết tên thẻ sản phẩm)
NSMutableOrderedSet<NSString *> *gFilterNotes;   // ghi chú bộ lọc danh sách: loại mục nào khớp từ khoá nào (chỉ tên từ khoá và độ dài, không chứa nội dung video)
NSMutableOrderedSet<NSString *> *gPremiumSeen;   // mã thẻ có chữ premium/music/upsell/banner đã thấy (hiện ở Chẩn đoán)

// ── Nhật ký hoạt động cho trang Chẩn đoán (i): vòng đệm các sự kiện gần nhất + bộ đếm cuộn / dock / làm sạch Short ──
NSMutableArray<NSString *> *gAutoACEventLog = nil;
NSInteger gACGScrollSetCount = 0, gACGScrollNotifyCount = 0, gACGFeedCount = 0, gACGEligibleCount = 0;
BOOL gACGNotifyHooked = NO, gACGSetOffsetHooked = NO;
NSString *gACGLastScrollDesc = nil;
NSObject *AutoACGlobalLock(void) {   // khoá riêng (trước đây mượn [NSUserDefaults class])
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}
// Danh sách class cần xét, quét objc_copyClassList đúng MỘT lần (trước đây quét 3 lần ngay lúc nạp, mỗi lần tạo NSString cho từng class)
Class *gScanClasses = NULL;
unsigned int gScanCount = 0;
void AutoACEnsureClassScan(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        unsigned int count = 0;
        Class *all = objc_copyClassList(&count);
        if (!all) return;
        Class *keep = (Class *)malloc(sizeof(Class) * (count ? count : 1));
        unsigned int n = 0;
        for (unsigned int i = 0; i < count; i++) {
            const char *cn = class_getName(all[i]);
            if (!cn) continue;
            if ((cn[0] == 'Y' && cn[1] == 'T') || (cn[0] == 'M' && cn[1] == 'L') || strstr(cn, "Reel") || strstr(cn, "Short")) keep[n++] = all[i];
        }
        free(all);
        gScanClasses = keep; gScanCount = n;
    });
}
// ── Nhật ký hoạt động (một hệ thống chung) ──
// Mỗi nhóm (sự kiện, thao tác, kính, overlay, tab, thông báo…) có bộ đệm vòng riêng nên nhóm ồn không đẩy mất nhóm khác.
// Dòng giống hệt dòng ngay trước trong cùng nhóm được gộp thành "×N". Khi xuất báo cáo, các nhóm trộn lại theo thứ tự thời gian.
// Hai nhóm cũ giữ nguyên định dạng dòng ("giờ nội dung" và "giờ ▶ nội dung") vì phần phát hiện lỗi đọc theo chữ.
static NSMutableDictionary<NSString *, NSMutableArray<NSMutableDictionary *> *> *gLogBuf;
static unsigned long long gLogSeq = 0;
static NSUInteger AutoACLogCap(NSString *cat) {
    static NSDictionary<NSString *, NSNumber *> *caps;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ caps = @{@"sự kiện": @120, @"thao tác": @160, @"kính": @220, @"overlay": @120, @"tab": @100, @"thông báo": @60, @"hiệu năng": @60}; });
    return caps[cat] ? caps[cat].unsignedIntegerValue : 100;
}
// Một công tắc duy nhất: "Nhật ký chẩn đoán" (trang (i)). Bật = báo cáo + ghi chi tiết. TẮT = không ghi gì cả (mức 0): mọi hàm ghi thoát ngay,
// hook chạm không xử lý, nên không tốn CPU/pin. (Nhật ký crash trong Documents/AutoAC_crash.log là hệ thống riêng, không đổi.)
NSInteger AutoACLogLevel(void) { return [kPrefs boolForKey:kDiagKey] ? 2 : 0; }
static NSString *AutoACLogClock(void) {
    static NSDateFormatter *df;
    if (!df) { df = [[NSDateFormatter alloc] init]; df.dateFormat = @"HH:mm:ss"; }
    return [df stringFromDate:NSDate.date];
}
static void AutoACLogPush(NSString *cat, NSString *tag, NSString *msg, BOOL throttle10s) {
    if (AutoACLogLevel() <= 0) return;
    @synchronized (AutoACGlobalLock()) {
        if (!gLogBuf) gLogBuf = [NSMutableDictionary dictionary];
        NSMutableArray<NSMutableDictionary *> *buf = gLogBuf[cat];
        if (!buf) { buf = [NSMutableArray array]; gLogBuf[cat] = buf; }
        NSString *now = AutoACLogClock();
        NSMutableDictionary *last = buf.lastObject;
        if (last && [last[@"msg"] isEqualToString:msg]) {   // lặp liên tiếp: gộp ×N
            last[@"n"] = @([last[@"n"] integerValue] + 1);
            last[@"end"] = now;
            last[@"seq"] = @(++gLogSeq);
            return;
        }
        if (throttle10s) {   // cùng nội dung xen kẽ với dòng khác (nhiều tab) chỉ ghi 1 lần / 10 s
            static NSMutableDictionary<NSString *, NSDate *> *recent;
            if (!recent) recent = [NSMutableDictionary dictionary];
            NSDate *prev = recent[msg], *d = NSDate.date;
            if (prev != nil && [d timeIntervalSinceDate:prev] < 10.0) return;
            if (recent.count > 200) [recent removeAllObjects];
            recent[msg] = d;
        }
        [buf addObject:[@{@"seq": @(++gLogSeq), @"time": now, @"tag": tag, @"msg": msg, @"n": @1} mutableCopy]];
        while (buf.count > AutoACLogCap(cat)) [buf removeObjectAtIndex:0];
    }
}
NSArray<NSString *> *AutoACLogSnapshot(NSString *cat, NSUInteger limit) {
    NSMutableArray<NSDictionary *> *all = [NSMutableArray array];
    @synchronized (AutoACGlobalLock()) {
        for (NSString *k in gLogBuf) {
            if (cat && ![k isEqualToString:cat]) continue;
            for (NSDictionary *e in gLogBuf[k]) [all addObject:[e copy]];
        }
    }
    [all sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"seq"] compare:b[@"seq"]]; }];
    if (limit > 0 && all.count > limit) [all removeObjectsInRange:NSMakeRange(0, all.count - limit)];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:all.count];
    for (NSDictionary *e in all) {
        NSInteger n = [e[@"n"] integerValue];
        NSString *line = [NSString stringWithFormat:@"%@ %@%@", e[@"time"], e[@"tag"], e[@"msg"]];
        if (n > 1) line = [line stringByAppendingFormat:@" ×%ld (đến %@)", (long)n, e[@"end"] ?: e[@"time"]];
        [out addObject:line];
    }
    return out;
}
void AutoACEvent(NSString *fmt, ...) {
    if (AutoACLogLevel() <= 0) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:AutoACT(fmt) arguments:ap];
    va_end(ap);
    AutoACLogPush(@"sự kiện", @"", msg, YES);
}
void AutoACAction(NSString *fmt, ...) {
    if (AutoACLogLevel() <= 0) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:AutoACT(fmt) arguments:ap];
    va_end(ap);
    AutoACLogPush(@"sự kiện", @"▶ ", msg, NO);
}
// Ghi theo nhóm: "giờ [nhóm] nội dung". Detail chỉ ghi khi bật "Nhật ký chi tiết".
void AutoACLog(NSString *cat, NSString *fmt, ...) {
    if (AutoACLogLevel() <= 0) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:AutoACT(fmt) arguments:ap];
    va_end(ap);
    AutoACLogPush(cat, [NSString stringWithFormat:@"[%@] ", cat], msg, NO);
}
void AutoACLogDetail(NSString *cat, NSString *fmt, ...) {
    if (AutoACLogLevel() < 2) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:AutoACT(fmt) arguments:ap];
    va_end(ap);
    AutoACLogPush(cat, [NSString stringWithFormat:@"[%@] ", cat], msg, NO);
}

// Đo độ khựng luồng chính: chỉ chạy khi "Nhật ký chẩn đoán" bật (tắt công tắc là gỡ hẳn bộ quan sát). Một vòng lặp sự kiện > 120ms ghi một dòng
// nhóm "hiệu năng" kèm tab đang xem và thời gian kể từ lần chạm gần nhất, để biết lúc nào khựng (ví dụ khi vào tab Bạn)
static CFRunLoopObserverRef gStallObs;
static volatile CFTimeInterval gStallLoopStart;
static mach_port_t gStallMainThread;
static dispatch_source_t gStallSampler;
static volatile CFTimeInterval gStallSampledFor;   // đầu vòng lặp đã lấy mẫu rồi (mỗi vòng chỉ một mẫu)

// Lấy mẫu ngăn xếp luồng chính lúc đang khựng: dừng luồng chính rất ngắn, đi theo chuỗi frame pointer vào mảng tĩnh (KHÔNG cấp phát
// bộ nhớ khi luồng chính đang bị dừng, tránh khoá chết), thả luồng ra rồi mới dịch địa chỉ ra tên hàm và ghi nhật ký
static void AutoACStallSample(double ms) {
    enum { kMax = 28 };
    static uintptr_t frames[kMax];
    int n = 0;
    thread_t t = gStallMainThread;
    if (t == MACH_PORT_NULL || thread_suspend(t) != KERN_SUCCESS) return;
    arm_thread_state64_t st;
    mach_msg_type_number_t cnt = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(t, ARM_THREAD_STATE64, (thread_state_t)&st, &cnt) == KERN_SUCCESS) {
        const uintptr_t mask = 0x7FFFFFFFFFULL;   // bỏ bit chữ ký con trỏ (PAC)
        frames[n++] = (uintptr_t)__darwin_arm_thread_state64_get_pc(st) & mask;
        uintptr_t fp = (uintptr_t)__darwin_arm_thread_state64_get_fp(st) & mask;
        uintptr_t lastFp = 0;
        while (n < kMax && fp != 0 && (fp & 0xF) == 0 && fp > lastFp) {
            uintptr_t pair[2] = {0, 0};
            vm_size_t got = 0;
            if (vm_read_overwrite(mach_task_self(), (vm_address_t)fp, sizeof(pair), (vm_address_t)pair, &got) != KERN_SUCCESS || got != sizeof(pair)) break;
            uintptr_t ret = pair[1] & mask;
            if (ret == 0) break;
            frames[n++] = ret;
            lastFp = fp;
            fp = pair[0] & mask;
        }
    }
    thread_resume(t);
    if (n == 0) return;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (int i = 0; i < n; i++) {
        Dl_info info = {0};
        if (!dladdr((const void *)frames[i], &info)) continue;
        NSString *img = info.dli_fname ? [[NSString stringWithUTF8String:info.dli_fname] lastPathComponent] : @"?";
        NSString *sym = info.dli_sname ? [NSString stringWithUTF8String:info.dli_sname] : [NSString stringWithFormat:@"+0x%lx", (unsigned long)(frames[i] - (uintptr_t)info.dli_fbase)];
        [parts addObject:[NSString stringWithFormat:@"%@:%@", [img hasPrefix:@"AutoAC"] ? @"AutoAC" : img, sym]];
    }
    AutoACLog(@"hiệu năng", @"  mẫu ngăn xếp lúc khựng >%.0fms: %@", ms, [parts componentsJoinedByString:@" ‹ "]);
}
void AutoACStallWatchSet(BOOL on) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ AutoACStallWatchSet(on); }); return; }
    if (on && !gStallObs) {
        gStallObs = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, kCFRunLoopAfterWaiting | kCFRunLoopBeforeWaiting, YES, 0, ^(CFRunLoopObserverRef obs, CFRunLoopActivity act) {
            if (act == kCFRunLoopAfterWaiting) { gStallLoopStart = CACurrentMediaTime(); return; }
            if (gStallLoopStart <= 0) return;
            double ms = (CACurrentMediaTime() - gStallLoopStart) * 1000.0;
            gStallLoopStart = 0;
            if (ms > 120.0) AutoACLog(@"hiệu năng", @"khựng %.0fms · tab %@", ms, gListTabIdent.length ? gListTabIdent : @"?");
        });
        if (gStallObs) CFRunLoopAddObserver(CFRunLoopGetMain(), gStallObs, kCFRunLoopCommonModes);
        gStallMainThread = mach_thread_self();
        gStallSampler = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
        dispatch_source_set_timer(gStallSampler, dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), 100 * NSEC_PER_MSEC, 20 * NSEC_PER_MSEC);
        dispatch_source_set_event_handler(gStallSampler, ^{
            static CFTimeInterval sampledLate;   // khựng dài: lấy thêm mẫu thứ hai ở mốc 1,2 giây để thấy chỗ kẹt thật sự
            CFTimeInterval start = gStallLoopStart;
            if (start <= 0) return;
            double ms = (CACurrentMediaTime() - start) * 1000.0;
            if (ms >= 1200.0 && start != sampledLate) { sampledLate = start; gStallSampledFor = start; AutoACStallSample(ms); return; }
            if (ms < 350.0 || start == gStallSampledFor) return;
            gStallSampledFor = start;
            AutoACStallSample(ms);
        });
        dispatch_resume(gStallSampler);
    } else if (!on && gStallObs) {
        if (gStallSampler) { dispatch_source_cancel(gStallSampler); gStallSampler = nil; }
        if (gStallMainThread != MACH_PORT_NULL) { mach_port_deallocate(mach_task_self(), gStallMainThread); gStallMainThread = MACH_PORT_NULL; }
        CFRunLoopRemoveObserver(CFRunLoopGetMain(), gStallObs, kCFRunLoopCommonModes);
        CFRelease(gStallObs);
        gStallObs = NULL;
        gStallLoopStart = 0;
    }
}
// Sổ trạng thái kính theo vùng: cập nhật mỗi lần gọi; chỉ ghi nhật ký khi trạng thái ĐỔI. Trả YES nếu vừa đổi.
static NSMutableDictionary<NSString *, NSDictionary *> *gGlassRegistry;
BOOL AutoACGlassNote(NSString *zone, NSString *state, NSString *detail) {
    if (AutoACLogLevel() <= 0) return NO;
    BOOL changed = NO;
    @synchronized (AutoACGlobalLock()) {
        if (!gGlassRegistry) gGlassRegistry = [NSMutableDictionary dictionary];
        NSDictionary *prev = gGlassRegistry[zone];
        changed = ![prev[@"state"] isEqualToString:state];
        if (changed || prev == nil) {
            if (gGlassRegistry.count > 60 && prev == nil) [gGlassRegistry removeAllObjects];
            gGlassRegistry[zone] = @{@"state": state, @"time": AutoACLogClock(), @"detail": detail ?: @""};
        }
    }
    if (changed) AutoACLog(@"kính", @"%@: %@%@", zone, state, detail.length ? [@" — " stringByAppendingString:detail] : @"");
    return changed;
}
NSString *AutoACGlassRegistryText(void) {
    NSMutableString *t = [NSMutableString string];
    @synchronized (AutoACGlobalLock()) {
        for (NSString *z in [gGlassRegistry.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            NSDictionary *d = gGlassRegistry[z];
            [t appendFormat:@"  %@: %@ · %@%@\n", z, d[@"state"], d[@"time"], [d[@"detail"] length] ? [@" · " stringByAppendingString:d[@"detail"]] : @""];
        }
    }
    return t;
}

// ── Nhật ký lỗi: ghi dấu vết và nguyên nhân crash vào Documents/AutoAC_crash.log ──
static int gTraceFD = -1;
NSString *gPreviousTrace = nil;
NSString *gPrevRunNote = nil;
static NSUncaughtExceptionHandler *gPrevExceptionHandler = NULL;

void AutoACTrace(const char *msg) {
    if (gTraceFD < 0 || !msg) return;
    write(gTraceFD, msg, strlen(msg));
    write(gTraceFD, "\n", 1);
}

// Bộ xử lý tín hiệu cũ (Crashlytics/GTM của YouTube...): trả lại sau khi ghi log để trình báo lỗi gốc vẫn nhận được crash
static struct sigaction gPrevSigActions[NSIG];
static volatile sig_atomic_t gInSignal = 0;
static volatile sig_atomic_t gInException = 0;
static uintptr_t gAutoACBase = 0;   // địa chỉ nạp của AutoAC.dylib: trừ vào địa chỉ khung để tra hàm bằng bản dylib chưa strip (atos / nm)

static void AutoACSignalHandler(int sig, siginfo_t *info, void *context) {
    if (gInSignal) { signal(sig, SIG_DFL); return; }   // vào lại (bộ xử lý khác gọi ngược về đây): thôi, để hệ thống xử lý
    gInSignal = 1;
    char head[48];
    int n = snprintf(head, sizeof(head), "CRASH signal %d\n", sig);
    if (gTraceFD >= 0) {
        write(gTraceFD, head, (size_t)n);
        {   // địa chỉ gây lỗi và thanh ghi: địa chỉ nhỏ (vài chục) = đọc con trỏ nil; địa chỉ lớn/lạ = đối tượng đã bị giải phóng hoặc không phải đối tượng
            char line[200];
            int m = snprintf(line, sizeof(line), "fault addr 0x%lx code %d\n", (unsigned long)(info ? info->si_addr : NULL), info ? info->si_code : 0);
            if (m > 0) write(gTraceFD, line, (size_t)m);
#if defined(__arm64__) || defined(__aarch64__)
            ucontext_t *uc = (ucontext_t *)context;
            if (uc && uc->uc_mcontext) {
                const unsigned long pc = (unsigned long)__darwin_arm_thread_state64_get_pc(uc->uc_mcontext->__ss);
                const unsigned long lr = (unsigned long)__darwin_arm_thread_state64_get_lr(uc->uc_mcontext->__ss);
                m = snprintf(line, sizeof(line), "pc 0x%lx lr 0x%lx x0 0x%llx x1 0x%llx x2 0x%llx x8 0x%llx\n", pc, lr,
                             (unsigned long long)uc->uc_mcontext->__ss.__x[0], (unsigned long long)uc->uc_mcontext->__ss.__x[1],
                             (unsigned long long)uc->uc_mcontext->__ss.__x[2], (unsigned long long)uc->uc_mcontext->__ss.__x[8]);
                if (m > 0) write(gTraceFD, line, (size_t)m);
                if (gAutoACBase != 0) {
                    m = snprintf(line, sizeof(line), "AutoAC pc off 0x%lx lr off 0x%lx\n", pc - (unsigned long)gAutoACBase, lr - (unsigned long)gAutoACBase);
                    if (m > 0) write(gTraceFD, line, (size_t)m);
                }
            }
#endif
        }
        void *frames[48];
        int count = backtrace(frames, 48);
        backtrace_symbols_fd(frames, count, gTraceFD);
        if (gAutoACBase != 0) {   // độ lệch trong dylib của từng khung thuộc AutoAC (vùng 48 MB đầu kể từ địa chỉ nạp)
            char line[96];
            int m = snprintf(line, sizeof(line), "AutoAC base 0x%lx\n", (unsigned long)gAutoACBase);
            if (m > 0) write(gTraceFD, line, (size_t)m);
            for (int i = 0; i < count; i++) {
                const uintptr_t addr = (uintptr_t)frames[i];
                if (addr < gAutoACBase || addr - gAutoACBase > 0x3000000) continue;
                m = snprintf(line, sizeof(line), "AutoAC off %d 0x%lx\n", i, (unsigned long)(addr - gAutoACBase));
                if (m > 0) write(gTraceFD, line, (size_t)m);
            }
        }
    }
    if (sig > 0 && sig < NSIG && (void *)gPrevSigActions[sig].sa_handler != NULL &&
        gPrevSigActions[sig].sa_handler != SIG_DFL && gPrevSigActions[sig].sa_handler != SIG_IGN &&
        (void *)gPrevSigActions[sig].sa_handler != (void *)AutoACSignalHandler) {
        sigaction(sig, &gPrevSigActions[sig], NULL);   // trình báo lỗi gốc nhận lại tín hiệu ngay sau khi hàm này trả về
    } else {
        signal(sig, SIG_DFL);
    }
    raise(sig);
}

static void AutoACExceptionHandler(NSException *e) {
    if (gInException) return;   // chống đệ quy: bộ xử lý của SDK khác lưu ta làm "bộ trước" rồi gọi ngược lại
    gInException = 1;
    NSString *reason = e.reason.length > 200 ? [e.reason substringToIndex:200] : e.reason;   // lý do có thể chứa nội dung người dùng: cắt ngắn
    NSString *text = [NSString stringWithFormat:@"CRASH exception %@: %@\n%@", e.name, reason,
                      [e.callStackSymbols componentsJoinedByString:@"\n"]];
    AutoACTrace(text.UTF8String);
    if (gPrevExceptionHandler) gPrevExceptionHandler(e);
}

// Cài (hoặc cài lại) bộ bắt lỗi; YouTube có trình báo lỗi riêng và có thể ghi đè bộ của mình, nên gọi lại nhiều lần
static void AutoACInstallCrashHandlers(void) {
    if (gAutoACBase == 0) {
        Dl_info info;
        if (dladdr((void *)&AutoACSignalHandler, &info) != 0) gAutoACBase = (uintptr_t)info.dli_fbase;
    }
    NSUncaughtExceptionHandler *current = NSGetUncaughtExceptionHandler();
    if (current != &AutoACExceptionHandler) {
        gPrevExceptionHandler = current;
        NSSetUncaughtExceptionHandler(&AutoACExceptionHandler);
    }
    static char altStack[65536];
    stack_t ss; ss.ss_sp = altStack; ss.ss_size = sizeof(altStack); ss.ss_flags = 0;
    sigaltstack(&ss, NULL);
    const int sigs[] = {SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGTRAP, SIGFPE};
    for (size_t i = 0; i < sizeof(sigs) / sizeof(sigs[0]); i++) {
        struct sigaction sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_sigaction = AutoACSignalHandler;
        sa.sa_flags = SA_ONSTACK | SA_SIGINFO;
        sigemptyset(&sa.sa_mask);
        struct sigaction old;
        memset(&old, 0, sizeof(old));
        if (sigaction(sigs[i], &sa, &old) == 0 && (void *)old.sa_handler != (void *)AutoACSignalHandler) gPrevSigActions[sigs[i]] = old;
    }
}

static void AutoACAtExit(void) { AutoACTrace("CRASH atexit: app gọi exit()"); }

static void AutoACSetupTrace(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (docs.length == 0) return;
    NSString *path = [docs stringByAppendingPathComponent:@"AutoAC_crash.log"];
    gPreviousTrace = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    // Giữ lại crash gần nhất qua các lần mở app sau (tệp chính bị ghi đè mỗi lần chạy): thoát chế độ an toàn hay mở lại app đều không làm mất
    if ([gPreviousTrace containsString:@"CRASH"]) {
        NSString *saved = [docs stringByAppendingPathComponent:@"AutoAC_lastcrash.log"];
        NSString *stamp = [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
        [[stamp stringByAppendingFormat:@"\n%@", gPreviousTrace] writeToFile:saved atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    gTraceFD = open(path.fileSystemRepresentation, O_WRONLY | O_CREAT | O_TRUNC, 0600);   // chỉ app này đọc được
    AutoACInstallCrashHandlers();
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
        object:nil queue:nil usingBlock:^(NSNotification *n) { AutoACTrace("MEMORY WARNING"); AutoACAction(@"CẢNH BÁO bộ nhớ thấp từ iOS"); }];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification
        object:nil queue:nil usingBlock:^(NSNotification *n) { AutoACTrace("enter background"); AutoACAction(@"app vào nền"); }];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil queue:nil usingBlock:^(NSNotification *n) { AutoACTrace("active"); AutoACAction(@"app hoạt động trở lại"); AutoACInstallCrashHandlers(); }];
    atexit(AutoACAtExit);
    AutoACTrace([@"start v" stringByAppendingString:TWEAK_BUILD_VERSION].UTF8String);
}
NSInteger AutoACShortsMode(void) {
    id stored = [[NSUserDefaults standardUserDefaults] objectForKey:kShortsModeKey];
    if ([stored respondsToSelector:@selector(integerValue)]) return MAX(0, MIN(2, [stored integerValue]));
    return [[NSUserDefaults standardUserDefaults] boolForKey:kShortsLoopKey] ? AutoACShortsModeLoop : AutoACShortsModeScroll;   // người dùng cũ: giữ lựa chọn lặp đã đặt
}

#pragma mark - Interfaces (khai báo tối thiểu, không phụ thuộc YouTubeHeader)

#pragma mark - Tiện ích
// Lấy cửa sổ đang hiển thị, không dùng keyWindow (đã deprecated từ iOS 13)
 UIWindow *AutoACKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) return w;
            if (!fallback) fallback = w;
        }
    }
    return fallback;
}
// "v1.1.1" hoặc "" nếu build không có thông tin version
 NSString *AutoACVersionTag(void) {
    NSString *v = TWEAK_BUILD_VERSION;
    return v.length > 0 ? [@"v" stringByAppendingString:v] : @"";
}
// Phiên bản YouTube đang chạy (CFBundleShortVersionString), "" nếu không đọc được
 NSString *AutoACYouTubeVersion(void) {
    NSString *v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    return [v isKindOfClass:NSString.class] ? v : @"";
}
// "v2.1.78 - (YouTube 20.40.1)": số phiên bản AutoAC và phiên bản YouTube đang dùng, cạnh nhau
 NSString *AutoACVersionLine(void) {
    NSString *tag = AutoACVersionTag(), *yt = AutoACYouTubeVersion();
    if (tag.length == 0) return yt.length ? [NSString stringWithFormat:@"YouTube %@", yt] : @"";
    return yt.length ? [NSString stringWithFormat:@"%@ - (YouTube %@)", tag, yt] : tag;
}

#pragma mark - Phiên bản & trạng thái dùng chung

__weak id gPlayerVC = nil;            // YTPlayerViewController đang phát (do hook gán)
NSDate *gSleepEnd = nil;
NSUInteger gSleepToken = 0;
BOOL gDownloading = NO;
BOOL gDLPaused = NO, gDLCancelled = NO;   // tạm dừng / huỷ tải (điều khiển từ trang Thông tin)
double gDLFraction = 0;
NSString *gDLLabel = nil;
NSString *gDLName = nil;
BOOL gToPhotos = NO;                  // lần tải hiện tại lưu thẳng vào Ảnh

NSString *gVideoIDOverride = nil;     // ID video của Shorts đang chọn (Shorts không đi qua gPlayerVC)

NSString *AutoACCurrentVideoID(void) {
    if (gVideoIDOverride.length > 0) return gVideoIDOverride;
    id player = gPlayerVC;
    SEL getter = NSSelectorFromString(@"currentVideoID");
    if (!player || ![player respondsToSelector:getter]) return nil;
    if (AutoACReturnKind(player, getter) != '@') return nil;
    id value = ((id (*)(id, SEL))objc_msgSend)(player, getter);
    return [value isKindOfClass:NSString.class] && [(NSString *)value length] > 0 ? value : nil;
}

UIViewController *AutoACTopViewController(void) {
    UIViewController *vc = AutoACKeyWindow().rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

// Bảng chọn nhỏ gọn kiểu kính lỏng, cùng phong cách menu logo (thay cho bảng hành động mặc định của hệ thống)
NSInteger gSheetSelected = -1;   // dòng đang chọn: tô màu chữ thay cho dấu ✓
// Nhấn giữ một dòng của bảng: đặt trước khi gọi AutoACPresentSheet (dùng một lần). Chạm thường vẫn gọi `pick`
NSIndexSet *gSheetHoldRows = nil;
BOOL gSheetBoxMessage = NO;   // thông điệp của bảng kế tiếp nằm trong khung (bản dịch), dùng một lần
NSArray<NSString *> *gSheetIcons = nil;   // tên SF Symbol cho từng dòng của bảng kế tiếp (dùng một lần)
void (^gSheetHoldHandler)(NSInteger index) = nil;
__weak UIView *gSheetBackdrop = nil;   // bảng chọn đang hiện (các cử chỉ nhấn giữ toàn cửa sổ phải bỏ qua)
void (^gSheetNameEdit)(NSString *newName) = nil;   // nếu đặt cùng gSheetBoxMessage: khung nội dung chạm được để đổi tên / xoá / khôi phục; dùng một lần
@interface AutoACTapBlock : NSObject
@property (nonatomic, copy) void (^block)(void);
- (void)tap:(UITapGestureRecognizer *)g;
@end
@implementation AutoACTapBlock
- (void)tap:(UITapGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateEnded && self.block) self.block(); }
@end
void (^gSheetBackHandler)(void) = nil;   // nếu đặt: hàng cuối tách thành «Quay lại» (xanh) + «Huỷ» (đỏ); dùng một lần
@implementation AutoACHoldTarget
- (void)fire:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [[UIImpactFeedbackGenerator.alloc initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    if (self.block) self.block();
}
@end
void AutoACPresentSheet(NSString *title, NSString *message, NSArray<NSString *> *options,
                               void (^pick)(NSInteger index)) {
    UIWindow *window = AutoACKeyWindow();
    if (!window) return;
    NSInteger selectedRow = gSheetSelected;
    gSheetSelected = -1;
    NSIndexSet *holdRows = gSheetHoldRows; void (^holdHandler)(NSInteger) = gSheetHoldHandler;
    gSheetHoldRows = nil; gSheetHoldHandler = nil;
    NSArray<NSString *> *rowIcons = gSheetIcons; gSheetIcons = nil;
    BOOL boxMessage = gSheetBoxMessage; gSheetBoxMessage = NO;
    void (^backHandler)(void) = gSheetBackHandler; gSheetBackHandler = nil;
    void (^nameEdit)(NSString *) = gSheetNameEdit; gSheetNameEdit = nil;

    UIButton *backdrop = [UIButton buttonWithType:UIButtonTypeCustom];
    backdrop.frame = window.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.backgroundColor = [UIColor colorWithWhite:0 alpha:0.18];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    AutoACStyleShadow(card, 0.22, 20, CGSizeMake(0, 8));
    UIVisualEffectView *blur = AutoACMakeGlass(26);
    [card addSubview:blur];

    __weak UIButton *weakBackdrop = backdrop;
    __weak UIView *weakCard = card;
    void (^close)(void (^)(void)) = ^(void (^after)(void)) {
        AutoACSmooth(0.26, 1.0, ^{
            weakBackdrop.alpha = 0;
            weakCard.alpha = 0;
            weakCard.transform = CGAffineTransformMakeScale(0.94, 0.94);
        }, ^(BOOL finished) {
            [weakBackdrop removeFromSuperview];
            if (after) after();
        });
    };
    [backdrop addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { close(nil); }]
       forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    if (title.length) {
        UILabel *t = AutoACLabel([title uppercaseStringWithLocale:NSLocale.currentLocale], 14, UIFontWeightBold, UIColor.systemBlueColor);
        t.textAlignment = NSTextAlignmentCenter;
        [stack addArrangedSubview:t];
        [stack setCustomSpacing:message.length ? 2 : 8 afterView:t];
    }
    if (message.length) {
        UILabel *m = AutoACLabel(message, boxMessage ? 15 : 12, UIFontWeightRegular, boxMessage ? UIColor.labelColor : UIColor.secondaryLabelColor);
        m.textAlignment = boxMessage ? NSTextAlignmentNatural : NSTextAlignmentCenter;
        m.numberOfLines = 0;
        if (boxMessage) {   // bản dịch nằm trong khung bo góc, cuộn được khi dài
            UIView *frameView = [[UIView alloc] init];
            frameView.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.06];
            frameView.layer.cornerRadius = 14; frameView.layer.cornerCurve = kCACornerCurveContinuous;
            frameView.layer.borderWidth = 1; frameView.layer.borderColor = [UIColor.systemBlueColor colorWithAlphaComponent:0.45].CGColor;
            UIScrollView *inner = [[UIScrollView alloc] init];
            inner.translatesAutoresizingMaskIntoConstraints = NO;
            m.translatesAutoresizingMaskIntoConstraints = NO;
            [inner addSubview:m];
            [frameView addSubview:inner];
            NSLayoutConstraint *natural = [inner.heightAnchor constraintEqualToAnchor:m.heightAnchor constant:24];
            natural.priority = UILayoutPriorityDefaultHigh;
            [NSLayoutConstraint activateConstraints:@[
                [inner.topAnchor constraintEqualToAnchor:frameView.topAnchor],
                [inner.bottomAnchor constraintEqualToAnchor:frameView.bottomAnchor],
                [inner.leadingAnchor constraintEqualToAnchor:frameView.leadingAnchor],
                [inner.trailingAnchor constraintEqualToAnchor:frameView.trailingAnchor],
                [inner.heightAnchor constraintLessThanOrEqualToConstant:300], natural,
                [m.topAnchor constraintEqualToAnchor:inner.contentLayoutGuide.topAnchor constant:12],
                [m.bottomAnchor constraintEqualToAnchor:inner.contentLayoutGuide.bottomAnchor constant:-12],
                [m.leadingAnchor constraintEqualToAnchor:inner.contentLayoutGuide.leadingAnchor constant:14],
                [m.trailingAnchor constraintEqualToAnchor:inner.contentLayoutGuide.trailingAnchor constant:-14],
                [m.widthAnchor constraintEqualToAnchor:inner.frameLayoutGuide.widthAnchor constant:-28]]];
            [stack addArrangedSubview:frameView];
            [stack setCustomSpacing:10 afterView:frameView];
            if (nameEdit) {   // chạm khung: sửa tên, xoá tên (về tên gốc) hoặc huỷ
                NSString *original = [message copy];
                UILabel *hint = AutoACLabel(AutoACT(@"Chạm vào khung để đổi tên tệp"), 11, UIFontWeightRegular, UIColor.secondaryLabelColor);
                hint.textAlignment = NSTextAlignmentCenter;
                [stack addArrangedSubview:hint];
                [stack setCustomSpacing:10 afterView:frameView];
                [stack setCustomSpacing:10 afterView:hint];
                __weak UILabel *weakLabel = m;
                AutoACTapBlock *tb = [AutoACTapBlock new];
                tb.block = ^{
                    UIAlertController *ac = [UIAlertController alertControllerWithTitle:AutoACT(@"Tên tệp") message:nil preferredStyle:UIAlertControllerStyleAlert];
                    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = weakLabel.text; tf.clearButtonMode = UITextFieldViewModeAlways; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
                    __weak UIAlertController *wac = ac;
                    [ac addAction:[UIAlertAction actionWithTitle:AutoACT(@"Lưu tên") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                        NSString *n = [wac.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                        if (n.length == 0) n = original;
                        weakLabel.text = n; nameEdit([n isEqualToString:original] ? nil : n);
                    }]];
                    [ac addAction:[UIAlertAction actionWithTitle:AutoACT(@"Xoá, dùng tên gốc") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
                        weakLabel.text = original; nameEdit(nil);
                    }]];
                    [ac addAction:[UIAlertAction actionWithTitle:AutoACT(@"Huỷ") style:UIAlertActionStyleCancel handler:nil]];
                    UIViewController *top = AutoACKeyWindow().rootViewController;
                    while (top.presentedViewController) top = top.presentedViewController;
                    [top presentViewController:ac animated:YES completion:nil];
                };
                UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:tb action:@selector(tap:)];
                [frameView addGestureRecognizer:tap];
                objc_setAssociatedObject(frameView, "acTapBlock", tb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        } else {
            [stack addArrangedSubview:m];
            [stack setCustomSpacing:8 afterView:m];
        }
    }
    UIButton *(^addRow)(NSString *, UIColor *, UIFontWeight, void (^)(void)) = ^UIButton *(NSString *name, UIColor *color, UIFontWeight weight, void (^tap)(void)) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b setTitle:name forState:UIControlStateNormal];
        [b setTitleColor:color forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:16 weight:weight];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.8;
        b.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.08];
        b.layer.cornerRadius = 14;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        [b.heightAnchor constraintEqualToConstant:46].active = YES;
        [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { tap(); }]
    forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:b];
        return b;
    };
    [options enumerateObjectsUsingBlock:^(NSString *name, NSUInteger idx, BOOL *stop) {
        UIButton *rowButton = addRow(name, (NSInteger)idx == selectedRow ? UIColor.systemBlueColor : UIColor.labelColor, (NSInteger)idx == selectedRow ? UIFontWeightBold : UIFontWeightMedium, ^{
            close(^{ if (pick) pick((NSInteger)idx); });
        });
        NSString *iconName = idx < rowIcons.count && [rowIcons[idx] length] ? rowIcons[idx] : nil;
        if (iconName) {   // biểu tượng ở đầu dòng, chữ căn trái ngay cạnh
            UIImageSymbolConfiguration *ic = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
            UIImage *img = [UIImage systemImageNamed:iconName withConfiguration:ic];
            if (img) {
                [rowButton setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
                rowButton.tintColor = (NSInteger)idx == selectedRow ? UIColor.systemBlueColor : UIColor.labelColor;
                rowButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
                rowButton.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
                rowButton.titleEdgeInsets = UIEdgeInsetsMake(0, 12, 0, -12);
            }
        }
        if (holdHandler && [holdRows containsIndex:idx]) {
            AutoACHoldTarget *target = [AutoACHoldTarget new];
            target.block = ^{ close(^{ holdHandler((NSInteger)idx); }); };
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(fire:)];
            lp.minimumPressDuration = 0.45;
            [rowButton addGestureRecognizer:lp];
            objc_setAssociatedObject(rowButton, &kAutoACHoldTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }];
    if (stack.arrangedSubviews.count > 1) [stack setCustomSpacing:18 afterView:stack.arrangedSubviews.lastObject];   // cách hàng Quay lại / Huỷ xa hơn để khỏi nhấn nhầm
    if (backHandler) {
        UIStackView *pair = [[UIStackView alloc] init];
        pair.axis = UILayoutConstraintAxisHorizontal; pair.spacing = 8; pair.distribution = UIStackViewDistributionFillEqually;
        NSArray *specs = @[@[AutoACT(@"Quay lại"), UIColor.systemBlueColor], @[AutoACT(@"Huỷ"), UIColor.systemRedColor]];
        for (NSUInteger k = 0; k < 2; k++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            [b setTitle:specs[k][0] forState:UIControlStateNormal];
            [b setTitleColor:specs[k][1] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
            b.backgroundColor = [(UIColor *)specs[k][1] colorWithAlphaComponent:0.14];
            b.layer.cornerRadius = 14; b.layer.cornerCurve = kCACornerCurveContinuous;
            [b.heightAnchor constraintEqualToConstant:46].active = YES;
            [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { close(k == 0 ? backHandler : nil); }] forControlEvents:UIControlEventTouchUpInside];
            [pair addArrangedSubview:b];
        }
        [stack addArrangedSubview:pair];
    } else
    addRow(AutoACT(@"Huỷ"), UIColor.systemRedColor, UIFontWeightSemibold, ^{ close(nil); });

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = NO;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [scroll addSubview:stack];
    [blur.contentView addSubview:scroll];
    [backdrop addSubview:card];
    [window addSubview:backdrop];
    gSheetBackdrop = backdrop;

    NSLayoutConstraint *fit = [scroll.heightAnchor constraintEqualToAnchor:stack.heightAnchor constant:24];
    fit.priority = UILayoutPriorityDefaultHigh;
    AutoACPinCardWidth(card, window);
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:backdrop.centerXAnchor],
        [card.widthAnchor constraintLessThanOrEqualToConstant:400],
        [card.bottomAnchor constraintEqualToAnchor:backdrop.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [card.topAnchor constraintGreaterThanOrEqualToAnchor:backdrop.safeAreaLayoutGuide.topAnchor constant:40],
        [blur.topAnchor constraintEqualToAnchor:card.topAnchor],
        [blur.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [blur.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [blur.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:blur.contentView.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:blur.contentView.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:blur.contentView.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:blur.contentView.trailingAnchor],
        fit,
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-12],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:12],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-12],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-24],
    ]];
    [window layoutIfNeeded];
    AutoACPopIn(card, backdrop);
}

%hook UIWindow

- (void)becomeKeyWindow {
    %orig;
    AutoACAttachToWindow(self);
    AutoACScheduleLogoHint(self);
    AutoACAttachCommentGestures();
}

- (void)sendEvent:(UIEvent *)event {
    %orig;
    if (event.type != UIEventTypeTouches) return;
    for (UITouch *t in event.allTouches) if (t.phase == UITouchPhaseEnded) { gAutoACLastTouchEnd = CACurrentMediaTime(); break; }

    NSSet<UITouch *> *touches = [event touchesForWindow:self];
    if (touches.count != 1) {
        if (gPressWindow == self) AutoACCancelPress();
        return;
    }

    UITouch *touch = touches.anyObject;
    CGPoint point = [touch locationInView:self];

    switch (touch.phase) {
        case UITouchPhaseBegan: {
            AutoACCancelPress();
            if (gMenu || !AutoACPointIsOnLogo(self, point)) break;

            gPressWindow = self;
            gPressStart = point;
            NSUInteger token = gPressToken;
            CGPoint start = point;
            __weak UIWindow *weakSelf = self;
            // 0.7s: sau cơ chế 1 (0.45s). Nếu menu đã mở thì bỏ qua.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                UIWindow *w = weakSelf;
                if (!w || token != gPressToken || gPressWindow != w || gMenu) return;
                AutoACCancelPress();
                AutoACShowMenu(start);
            });
            break;
        }
        case UITouchPhaseMoved:
            if (gPressWindow == self &&
                hypot(point.x - gPressStart.x, point.y - gPressStart.y) > 12) {
                AutoACCancelPress();
            }
            break;
        case UITouchPhaseEnded:
        case UITouchPhaseCancelled:
            if (gPressWindow == self) AutoACCancelPress();
            break;
        default:
            break;
    }
}

%end

#pragma mark - Hook thanh tab (ẩn Shorts)


%hook YTPivotBarView
- (void)layoutSubviews {
    %orig;
    AutoACApplyShortsPreference(self);
}
%end

#pragma mark - Fix Promo

%hook YTCommerceEventGroupHandler
- (void)addEventHandlers {}
%end

#pragma mark - Tự động dọn khi thoát app

static BOOL gDidAutoClean = NO;
static BOOL gBGCleaning = NO;

// Mở app: chỉ xoá nhanh tệp tải xuống bỏ lại trong tmp (lần trước app bị tắt đột ngột), không đụng cache khác
// để không tranh đĩa với lúc YouTube đang tải trang chủ.
static void AutoACAutoCleanOnce(void) {
    if (gDidAutoClean) return;
    gDidAutoClean = YES;
    if (![kPrefs boolForKey:kAutoClearCacheKey]) return;
    if (AutoACDownloadBusy()) return;   // còn tải dở / chưa lưu xong: không dọn gì cả
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        // Thư mục tải dở bị bỏ quên quá 3 ngày (không còn lượt tải nào chờ) mới được dọn
        NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        NSString *partialRoot = [support stringByAppendingPathComponent:@"AutoACPartial"];
        for (NSString *name in [fm contentsOfDirectoryAtPath:partialRoot error:nil]) {
            NSString *full = [partialRoot stringByAppendingPathComponent:name];
            NSDate *date = [[fm attributesOfItemAtPath:full error:nil] fileModificationDate];
            if (date && [date timeIntervalSinceNow] < -3 * 86400.0) [fm removeItemAtPath:full error:nil];
        }
        NSString *tmp = NSTemporaryDirectory();
        for (NSString *name in [fm contentsOfDirectoryAtPath:tmp error:nil]) {
            if (![name hasPrefix:@"AutoAC-"]) continue;
            NSString *full = [tmp stringByAppendingPathComponent:name];
            if (gHeldDir.length > 0 && [full hasPrefix:gHeldDir]) continue;
            [fm removeItemAtPath:full error:nil];
        }
    });
}

// Đưa app xuống nền (thoát app): dọn tệp cache cũ quá 30 phút, xin hệ thống thêm thời gian chạy nền để dọn cho xong.
// Không xoá cache mạng nên ảnh bìa vẫn còn ở lần mở sau.
static void AutoACCleanOnBackground(void) {
    if (![kPrefs boolForKey:kAutoClearCacheKey] || gBGCleaning || gCleaning) return;
    gBGCleaning = YES;
    gCleaning = YES;   // khoá chung: lượt dọn tay không chạy song song với lượt dọn nền
    __block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
    __block BOOL finished = NO;
    void (^finish)(void) = ^{   // luôn chạy trên luồng chính và chỉ một lần (hệ thống có thể gọi expirationHandler từ luồng khác, sau đó khối dọn gọi lần nữa)
        if (finished) return;
        finished = YES;
        gBGCleaning = NO;
        gCleaning = NO;
        if (task != UIBackgroundTaskInvalid) { [UIApplication.sharedApplication endBackgroundTask:task]; task = UIBackgroundTaskInvalid; }
    };
    task = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"AutoACClean" expirationHandler:^{ dispatch_async(dispatch_get_main_queue(), finish); }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        AutoACClearCache(NO);
        dispatch_async(dispatch_get_main_queue(), finish);
    });
}

#pragma mark - Chức năng bổ sung (hook qua runtime, tự bỏ qua nếu class/selector không tồn tại)

// Thay method bằng block do `maker` tạo ra. `prefix` là đầu chuỗi type encoding mong đợi
// (vd "B16" = BOOL, không tham số) để không hook nhầm khi YouTube đổi chữ ký.
 BOOL AutoACHook(NSString *className, NSString *selectorName, BOOL classMethod,
                       const char *prefix, AutoACHookMaker maker) {
    Class cls = NSClassFromString(className);
    if (!cls) return NO;
    SEL selector = NSSelectorFromString(selectorName);
    Class target = classMethod ? object_getClass(cls) : cls;
    Method method = class_getInstanceMethod(target, selector);
    if (!method) return NO;
    const char *types = method_getTypeEncoding(method);
    if (prefix && (!types || strncmp(types, prefix, strlen(prefix)) != 0)) return NO;

    IMP original = method_getImplementation(method);
    IMP replacement = imp_implementationWithBlock(maker(original, selector));
    if (!class_addMethod(target, selector, replacement, types)) {
        method_setImplementation(method, replacement);
    }
    return YES;
}


static void AutoACFinishStartup(UIViewController *controller) {
    SEL delegateSelector = NSSelectorFromString(@"delegate");
    id delegate = [controller respondsToSelector:delegateSelector]
        ? ((id (*)(id, SEL))objc_msgSend)(controller, delegateSelector) : nil;
    SEL complete = NSSelectorFromString(@"startupAnimationDidComplete");
    if ([delegate respondsToSelector:complete]) {
        ((void (*)(id, SEL))objc_msgSend)(delegate, complete);
        return;
    }
    SEL force = NSSelectorFromString(@"forceDismissStartupAnimationAnimated:");
    if ([delegate respondsToSelector:force]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(delegate, force, NO);
        return;
    }
    [controller dismissViewControllerAnimated:NO completion:nil];
}

static void AutoACInstallStartupHooks(void) {
    for (NSString *cls in @[@"YTStartupAnimationViewController", @"YTRiveStartupAnimationViewController"]) {
        // Hook viewWillAppear: để ẩn trước khi view lên màn hình — tránh thấy ảnh khởi động dù một khung hình
        AutoACHook(cls, @"viewWillAppear:", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(UIViewController *self_, BOOL animated) {
                if ([kPrefs boolForKey:kNoLaunchAnimKey]) self_.view.alpha = 0.0;
                if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, animated);
            };
        });
        // Hook viewDidAppear: để kết thúc startup controller ngay khi xuất hiện (đã transparent)
        AutoACHook(cls, @"viewDidAppear:", NO, "v", ^id(IMP original, SEL selector) {
            return ^void(UIViewController *self_, BOOL animated) {
                if (original) ((void (*)(id, SEL, BOOL))original)(self_, selector, animated);
                if ([kPrefs boolForKey:kNoLaunchAnimKey]) {
                    AutoACFinishStartup(self_);   // gọi đồng bộ — view đã transparent, không cần delay
                }
            };
        });
    }
}


static const void *kAutoACHiddenOwnKey = &kAutoACHiddenOwnKey;

void AutoACSetOwnedHidden(UIView *view, BOOL hide) {
    BOOL owned = objc_getAssociatedObject(view, kAutoACHiddenOwnKey) != nil;
    if (hide) {
        objc_setAssociatedObject(view, kAutoACHiddenOwnKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = YES;
        view.userInteractionEnabled = NO;
    } else if (owned) {
        objc_setAssociatedObject(view, kAutoACHiddenOwnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.hidden = NO;
        view.userInteractionEnabled = YES;
    }
}

static void AutoACInstallExtraHooks(void) {
    if ([kPrefs boolForKey:kNoAgeVerifyKey]) AutoACInstallAgeHooks();
    AutoACInstallPlayLimitHooks();
    AutoACInstallShortsPiPHooks();   // luôn gắn; việc chặn do cờ kNoShortsPiP quyết định lúc chạy (bật công tắc sau khi mở app vẫn có tác dụng)
    AutoACInstallPremiumLogoHook();
    AutoACInstallCaptionHooks();
    AutoACInstallMenuQueueHook();
    if (AABInstallActionBarModelHooks) AABInstallActionBarModelHooks();   // thanh thao tác + ẩn sản phẩm / tóm tắt AI trong danh sách
    AutoACInstallNotchHooks();   // công tắc "Tránh tai thỏ" quyết định lúc chạy
    AutoACInstallHDRHooks();   // công tắc "Giảm chói HDR" quyết định lúc chạy
    AutoACInstallLiveShortsHooks();   // luôn gắn; công tắc "Ẩn Trực tiếp" quyết định lúc chạy
}

static void AutoACInstallFeatureHooks(void) {
    if (gSafeLevel >= 2) return;   // mức 2 và 3: không cài hook tính năng (mức 3 chỉ giữ menu)
    AutoACTrace("install hooks");
    ACGInstallTabBarHooks();
    if (gSafeLevel < 1) ACGInstallLiquidGlassDesign();
    AutoACInstallShortsNoScrollHook();
    if ([kPrefs boolForKey:kPlayFixKey]) AutoACInstallPlayFixHooks();
    if ([kPrefs boolForKey:kNoAutoplayKey]) AutoACInstallNoAutoplayHook();
    AutoACInstallShortsButtonHooks();
    AutoACInstallPlayerFloatHook();
    AutoACInstallPostToolsHooks();
    AutoACInstallContentHooks();
    AutoACInstallPromoHooks();
    AutoACInstallPaidPromoHooks();
    AutoACInstallStartupHooks();
    AutoACInstallGlassChromeHooks();
    AutoACInstallExtraHooks();
    AutoACInstallAuthCapture();   // đọc token đăng nhập của app để tải được danh sách phát riêng tư

    // ── Ghi nhớ trình phát đang hoạt động (cho tải xuống, hẹn giờ, sao chép liên kết) ──
    AutoACHook(@"YTPlayerViewController", @"playbackController:didActivateVideo:withPlaybackData:", NO, "v40",
               ^id(IMP original, SEL selector) {
        return ^void(id self_, id a, id b, id c) {
            AutoACInstallCrashHandlers();
            AutoACTrace("didActivate: begin");
            ((void (*)(id, SEL, id, id, id))original)(self_, selector, a, b, c);
            AutoACTrace("didActivate: original done");
            gPlayerVC = self_;
            [[AutoACPiP shared] stopForYouTube];
            if ([kPrefs boolForKey:kPlayerPiPKey]) [[AutoACPiP shared] prepareForVideo:AutoACCurrentVideoID()];   // pre-fetch stream URL để bấm PiP là dùng ngay
            if ([kPrefs boolForKey:kSubsDeviceLangKey]) AutoACScheduleDeviceCaptions(self_);
            AutoACSponsorLoad(AutoACCurrentVideoID());
            AutoACSponsorPOILoad(AutoACCurrentVideoID());
            AutoACTrace("didActivate: end");
        };
    });


    // ── SponsorBlock: kiểm tra mỗi lần thời gian phát thay đổi ──
    for (NSString *name in @[@"singleVideo:currentVideoTimeDidChange:", @"potentiallyMutatedSingleVideo:currentVideoTimeDidChange:"]) {
        AutoACHook(@"YTPlayerViewController", name, NO, "v", ^id(IMP original, SEL selector) {
            return ^void(id self_, id video, id time) {
                if (original) ((void (*)(id, SEL, id, id))original)(self_, selector, video, time);
                gLastTimeTickAt = CACurrentMediaTime();
                { static BOOL once; if (!once) { once = YES; AutoACTrace("first time tick"); } }
                @try {   // nhịp này chạy hàng chục lần mỗi giây: lỗi ngoại lệ ở phần phụ không được phép làm sập video đang xem
                    [[AutoACPiP shared] stopForYouTube];
                    if (AutoACShortsMode() != AutoACShortsModeLoop) AutoACShortsTick(self_);
                    AutoACLoopTick(self_);
                    AutoACQueueTick(self_);
                    if (!gSponsorSegments) return;
                    static CFTimeInterval lastEval = 0;   // không cần kiểm tra SponsorBlock ở mọi nhịp thời gian (đoạn bỏ qua cách mép 0,4 giây)
                    CFTimeInterval nowT = CACurrentMediaTime();
                    if (nowT - lastEval < 0.25) return;
                    lastEval = nowT;
                    double current = AutoACPlayerDouble(self_, @[@"currentVideoMediaTime"]);
                    AutoACSponsorEvaluate(self_, current);
                } @catch (NSException *e) {
                    AutoACTrace("time tick exception");
                }
            };
        });
    }

}

%ctor {
    %init;
    AutoACSetupTrace();
    {   // bộ nhớ đệm mạng lớn hơn một chút: ảnh bìa, dữ liệu trang chủ nạp lại từ đĩa thay vì tải lại (chỉ nới, không bao giờ thu nhỏ)
        NSURLCache *cache = NSURLCache.sharedURLCache;
        NSUInteger mem = 48u * 1024u * 1024u, disk = 384u * 1024u * 1024u;
        if (cache != nil && (cache.memoryCapacity < mem || cache.diskCapacity < disk)) {
            cache.memoryCapacity = MAX(cache.memoryCapacity, mem);
            cache.diskCapacity = MAX(cache.diskCapacity, disk);
        }
    }
    {   // build mới: bắt đầu lại từ đầu, không giữ mức an toàn của bản cũ
        if (![[kPrefs stringForKey:kBuildIDKey] isEqualToString:kCurrentBuildID]) {
            [kPrefs setObject:kCurrentBuildID forKey:kBuildIDKey];
            [kPrefs setInteger:0 forKey:kSafeLevelKey];
            [kPrefs setBool:NO forKey:kRunningFlagKey];
        }
    }

    // Phát hiện lần chạy trước bị thoát bất ngờ (cờ chạy còn nguyên) rồi tự tắt dần nhóm rủi ro
    {
        NSInteger level = [kPrefs integerForKey:kSafeLevelKey];
        BOOL wasDirty = [kPrefs boolForKey:kRunningFlagKey];
        if (wasDirty && level < 3 && [gPreviousTrace containsString:@"CRASH"]) {   // chỉ crash thật mới tắt bớt; bị hệ thống tắt thì không
            level++;
            [kPrefs setInteger:level forKey:kSafeLevelKey];
        }
        gSafeLevel = level;
        [kPrefs setBool:YES forKey:kRunningFlagKey];
        [kPrefs synchronize];
        void (^clear)(NSNotification *) = ^(NSNotification *n) {
            [kPrefs setBool:NO forKey:kRunningFlagKey];
            [kPrefs synchronize];
        };
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                          object:nil queue:nil usingBlock:clear];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillTerminateNotification
                                                          object:nil queue:nil usingBlock:clear];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillEnterForegroundNotification
                                                          object:nil queue:nil usingBlock:^(NSNotification *n) {
            [kPrefs setBool:YES forKey:kRunningFlagKey];
        }];
        // Không còn hộp thoại bật lên: nguyên nhân thoát lần trước nằm trong mục "Chẩn đoán hệ thống" (nút i)
        gPrevRunNote = wasDirty ? ([gPreviousTrace containsString:@"CRASH"] ? AutoACT(@"lần chạy trước: CRASH (xem nhật ký bên dưới)")
                                   : AutoACT(@"lần chạy trước: app bị hệ thống tắt (thiếu bộ nhớ/treo), không phải lỗi AutoAC")) : AutoACT(@"lần chạy trước: bình thường");
    }

    // Mặc định BẬT tự dọn cache, chặn quảng cáo, phát nền (YouTube X) và thanh tab kính lỏng.
    // Ẩn tab Shorts, lặp video, tắt tự phát mặc định tắt.
    // Hai nút tải trong trình phát (nút thay nút Tải xuống gốc dưới video, icon tải cạnh nút tốc độ): mặc định BẬT cả hai, mỗi công tắc độc lập.
    [kPrefs registerDefaults:@{kAutoClearCacheKey: @YES, kYTXAdsKey: @YES, kYTXBackgroundKey: @YES,
                                                              kAskQualityKey: @YES, kShareAfterKey: @YES,
                               kAskDestKey: @YES, kHidePromosKey: @YES, kHidePaidPromoKey: @YES, kGlassTopKey: @YES, kGlassSheetKey: @YES, kGlassPlayerKey: @YES, kSponsorAlertKey: @NO,
                               kDiagKey: @YES, kPlayerButtonKey: @YES, kCommentToolsKey: @YES, kPostImageKey: @YES, kPlayerFloatKey: @YES, kOverlayAutoACKey: @YES, kPlayerSpeedBtnKey: @YES, kPlayerPiPKey: @YES, kPlayerSleepBtnKey: @YES, kPlayerExternalKey: @YES, kShortsLoopKey: @NO}];
    [kPrefs removeObjectForKey:@"ACG.Preference.Tabs.ShortsDarkOff"];   // 2.1.66-2.1.68: công tắc Dock tối ở Short đã bỏ
    AutoACOverlayMigrateLegacy();   // 2.1.64: hai công tắc hàng trên/hàng dưới → Tuỳ chỉnh Overlay
    [kPrefs removeObjectForKey:@"kOLEDMode"];   // chế độ OLED đã bỏ: xoá giá trị cũ
    [kPrefs removeObjectForKey:@"kShortsNoLoop"];   // 2.1.78: công tắc Tắt lặp Short đã đảo thành Bật lặp Short (kShortsLoop, mặc định tắt = không lặp như trước)
    // Thanh tab mặc định = thanh tab gốc của YouTube: KHÔNG đăng ký sẵn thứ tự, tên riêng, tab gốc ẩn/hiện (Trang chủ, Shorts, Tạo, Đăng ký, Bạn).
    // Chỉ các tab phụ do AutoAC thêm (Nhạc, Trực tiếp, …) mặc định ẩn, nếu không khoá chưa đặt sẽ bị coi là "hiện" và tự thêm vào thanh.
    [kPrefs registerDefaults:@{
        @"ACG.Preference.Tabs.GlassMinimize": @NO,
        @"ACG.Preference.Tabs.SelectedTint": @2,
        @"ACG.Preference.Tabs.SelectedTintColor": @"#FF3A30",
        @"ACG.Preference.Tabs.Hidden.Music": @YES,
        @"ACG.Preference.Tabs.Hidden.Live": @YES,
        @"ACG.Preference.Tabs.Hidden.Gaming": @YES,
        @"ACG.Preference.Tabs.Hidden.News": @YES,
        @"ACG.Preference.Tabs.Hidden.Posts": @YES,
        @"ACG.Preference.Tabs.Hidden.Sports": @YES,
        @"ACG.Preference.Tabs.Hidden.Learning": @YES,
        @"ACG.Preference.Tabs.Hidden.Fashion": @YES,
        @"ACG.Preference.Tabs.Hidden.Playlists": @YES,
        @"ACG.Preference.Tabs.Hidden.History": @YES,
        @"ACG.Preference.Tabs.Hidden.Notifs": @YES,
        @"ACG.Preference.Tabs.Hidden.WatchLater": @YES}];
    // Mặc định theo bản sao lưu 14/12/2026 (chỉ áp cho mục chưa từng được chỉnh; đặt sau AutoACOverlayMigrateLegacy)
    [kPrefs registerDefaults:@{
        @"ACG.Preference.Tabs.GlassMinimize": @NO,
        @"ACG.Preference.Tabs.SelectedTint": @2,
        @"ACG.Preference.Tabs.SelectedTintColor": @"#FF3A30",
        @"kAutoClearCache2": @YES,
        @"kCommentTools": @YES,
        @"kDLAskDest": @YES,
        @"kDLAskQuality": @YES,
        @"kDLShareAfter": @YES,
        @"kGlassPlayer": @YES,
        @"kGlassSheet": @YES,
        @"kGlassTop": @YES,
        @"kHideAIVideos": @NO,
        @"kHideGames": @YES,
        @"kHideLiveVideos": @NO,
        @"kHidePaidPromo": @YES,
        @"kHidePromos": @YES,
        @"kHideShopTag": @YES,
        @"kHideShortsShelf": @YES,
        @"kLocalQueue": @YES,
        @"kNoAgeVerify": @YES,
        @"kNoLaunchAnim": @YES,
        @"kNoPlayLimit": @YES,
        @"kNoShortsPiP": @YES,
        @"kOverlayBottom": @[@"pip", @"prev", @"next", @"playpause"],
        @"kOverlayLeft": @[],
        @"kOverlayRight": @[],
        @"kOverlaySlots": @{@"0|external": @4, @"0|quality": @3, @"0|screenlock": @0, @"0|sleep": @2, @"0|speed": @1, @"1|next": @1, @"1|pip": @3, @"1|playpause": @0, @"1|prev": @2},
        @"kOverlayTop": @[@"external", @"quality", @"sleep", @"speed", @"screenlock"],
        @"kPlayFix": @YES,
        @"kPlayerButton": @YES,
        @"kPlayerExternalBtn": @YES,
        @"kPlayerFloatBtn": @NO,
        @"kPlayerLoopBtn": @NO,
        @"kPlayerMuteBtn": @NO,
        @"kPlayerNextBtn": @YES,
        @"kPlayerPiPBtn": @YES,
        @"kPlayerPlayPauseBtn": @YES,
        @"kPlayerPrevBtn": @YES,
        @"kPlayerQualityBtn": @YES,
        @"kPlayerScreenLock": @YES,
        @"kPlayerSleepBtn": @YES,
        @"kPlayerSpeedBtn": @YES,
        @"kPostImageSave": @YES,
        @"kPremiumLogo": @YES,
        @"kShortsHidePauseCard": @YES,
        @"kShortsLoop": @NO,
        @"kShortsMode": @2,
        @"kShowClock": @YES,
        @"kSponsorAlert": @YES,
        @"kSponsorBlock": @YES,
        @"kSponsorCategories": @[@"sponsor", @"selfpromo", @"interaction", @"intro", @"outro", @"filler", @"preview"],
        @"kSubsDeviceLang": @YES,
        @"kYTXAds": @YES,
        @"kYTXBackground": @YES}];
    if ([kPrefs boolForKey:kHideShortsKey]) {   // công tắc Ẩn Shorts cũ đã bỏ: chuyển sang ẩn tab Shorts trong Tuỳ chỉnh tab
        [kPrefs setBool:YES forKey:@"ACG.Preference.Tabs.Hidden.Shorts"];
        [kPrefs removeObjectForKey:kHideShortsKey];
    }
    AutoACInstallFeatureHooks();
    AutoACTrace("hooks installed");

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidEnterBackgroundNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) { AutoACCleanOnBackground(); }];

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
        AutoACAttachToWindow(AutoACKeyWindow());
        AutoACAutoCleanOnce();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ AutoACResumeDownloadsOnce(); });
    }];

    // Phòng khi app đã active trước lúc dylib nạp xong
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        AutoACAttachToWindow(AutoACKeyWindow());
        AutoACAutoCleanOnce();
    });
}

// AutoACActionBar.mm — thanh thao tác dưới video: sắp xếp, ẩn, đưa vào menu ⋯ và bảng kéo-thả; ẩn thẻ sản phẩm / tóm tắt AI trong danh sách.
// Biên dịch cùng Tweak.x: thêm AutoACActionBar.mm vào AutoACTweak_FILES trong Makefile.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <string>
#import <vector>
#import <algorithm>

extern "C" NSString *AutoACTranslateString(NSString *vi);   // định nghĩa trong Tweak.x

#define AABPreferencesDidChangeNotification @"AutoACBarPrefsChanged"

static NSString *AABLocalized(NSString *key) {
    static NSDictionary<NSString *, NSString *> *vi;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        vi = @{@"Like": @"Thích", @"Dislike": @"Không thích", @"Share": @"Chia sẻ", @"Ask": @"Hỏi", @"Save": @"Lưu",
               @"Download": @"Tải xuống", @"Clip": @"Cắt đoạn", @"Remix": @"Remix", @"Thanks": @"Cảm ơn", @"Hype": @"Hype",
               @"Report": @"Báo cáo", @"⋯ Button": @"Nút ⋯", @"Hidden": @"Đang ẩn", @"Subscribe": @"Đăng ký", @"Reset": @"Đặt lại",
               @"Drop a button here to hide it.": @"Thả nút vào đây để ẩn.",
               @"Hold any button and drag it where you want it. Drag it off the bar to hide it.":
                   @"Nhấn giữ một nút và kéo đến nơi bạn muốn. Kéo ra khỏi thanh để ẩn."};
    });
    NSString *text = vi[key] ?: key;
    NSString *translated = AutoACTranslateString(text);   // theo ngôn ngữ app (vi/en)
    return translated ?: text;
}

static BOOL AABFeatureEnabled(NSString *key) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([key isEqualToString:@"AAB.Preference.Enabled"]) return YES;
    if ([key isEqualToString:@"AAB.Preference.BarsEnabled"]) { id v = [d objectForKey:key]; return v ? [v boolValue] : YES; }   // công tắc tổng Thanh tương tác + Menu tương tác
    if ([key isEqualToString:@"AAB.Preference.Overlay.ProductsHidden"]) return [d boolForKey:@"kHidePaidPromo"] || [d boolForKey:@"kHideShopTag"];
    if ([key isEqualToString:@"AAB.Preference.Feed.AISummariesHidden"]) return [d boolForKey:@"kHideAISummaries"];
    return [d boolForKey:key];
}
static void AABSetPreference(NSString *key, BOOL enabled) {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:AABPreferencesDidChangeNotification object:nil];
}
static id AABPreferenceObject(NSString *key) { return [NSUserDefaults.standardUserDefaults objectForKey:key]; }
static void AABSetPreferenceObject(NSString *key, id value) {
    if (value) [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:AABPreferencesDidChangeNotification object:nil];
}
static void AABDebugLog(NSString *tag, NSString *format, ...) {}
static UIColor *AABInterfaceSurfaceColor(UITraitCollection *traits) {
    UIUserInterfaceStyle style = traits.userInterfaceStyle;
    if (style == UIUserInterfaceStyleUnspecified) style = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    return style == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.16 alpha:1.0] : [UIColor colorWithWhite:0.95 alpha:1.0];
}
// Thay method của lớp YouTube, giữ IMP gốc (gọi cả khi method kế thừa từ lớp cha)
static BOOL AABInstallInstanceHook(NSString *className, NSString *selectorName, IMP replacement, IMP *originalStorage) {
    Class cls = NSClassFromString(className);
    if (!cls || !replacement) return NO;
    SEL sel = NSSelectorFromString(selectorName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP original = method_getImplementation(m);
    if (originalStorage) *originalStorage = original;
    if (!class_addMethod(cls, sel, replacement, method_getTypeEncoding(m))) method_setImplementation(m, replacement);
    return YES;
}


NS_ASSUME_NONNULL_BEGIN

// Drag the buttons under the video into order, or into a tray to hide them.
// Drawn like the bar this device gets: the iPhone row of icons next to
// Subscribe, or the row of chips with the like/dislike pill.
@interface AABActionBarLayoutView : UIView
// Called after a button moves or the order is reset.
@property(nonatomic, copy, nullable) void (^changeHandler)(void);
// Called when the view's height changes.
@property(nonatomic, copy, nullable) void (^heightHandler)(void);
- (CGFloat)heightForWidth:(CGFloat)width;
@end

// Thanh dưới thanh tiến trình khi xem toàn màn hình: thứ tự, vào menu ⋯, ẩn.
@interface AABFullscreenLayoutView : UIView
@property(nonatomic, copy, nullable) void (^changeHandler)(void);
@property(nonatomic, copy, nullable) void (^heightHandler)(void);
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)resetOrder;
@end

// Menu dưới video: cùng kiểu hàng trượt, ranh giới ⋯ cố định sau 4 nút (iPhone).


NS_ASSUME_NONNULL_END


// The iPhone bar under the video comes in the watch response as a list of
// buttons whose last entry is ⋯. YouTube's template shows as many as fit and
// moves the rest into ⋯, next to the ⋯ entry's own items (Save, Download,
// Report). Rewriting that list before the response is parsed puts YouTube's
// own buttons in the user's order, drops hidden ones, and lets ⋯ items take
// the free spots.

// Buttons YouTube has sent this device, so the editor only offers ones that
// exist here (Clip, Thanks and the like only show on some videos).
extern "C" void AABNoteActionBarButtons(NSArray<NSString *> *names) {
    static NSMutableSet<NSString *> *seen;
    static dispatch_once_t once;
    NSString *const key = @"AAB.State.ActionBarSeen";
    dispatch_once(&once, ^{
        id stored = [NSUserDefaults.standardUserDefaults objectForKey:key];
        seen = [NSMutableSet setWithArray:[stored isKindOfClass:NSArray.class] ? stored : @[]];
    });
    BOOL added = NO;
    @synchronized (seen) {
        for (NSString *name in names) {
            if (name.length != 0 && ![seen containsObject:name]) {
                [seen addObject:name];
                added = YES;
            }
        }
        if (added) [NSUserDefaults.standardUserDefaults setObject:seen.allObjects forKey:key];
    }
}

// Nút mà thanh toàn màn hình THỰC SỰ có trên máy này (từ phản hồi của YouTube): bảng demo chỉ hiện những nút này.
extern "C" void AABNoteFullscreenButtons(NSArray<NSString *> *names) {
    static NSMutableSet<NSString *> *seen;
    static dispatch_once_t once;
    NSString *const key = @"AAB.State.FullscreenSeen";
    dispatch_once(&once, ^{
        id stored = [NSUserDefaults.standardUserDefaults objectForKey:key];
        seen = [NSMutableSet setWithArray:[stored isKindOfClass:NSArray.class] ? stored : @[]];
    });
    BOOL added = NO;
    @synchronized (seen) {
        for (NSString *name in names) {
            if (name.length != 0 && ![seen containsObject:name]) { [seen addObject:name]; added = YES; }
        }
        if (added) [NSUserDefaults.standardUserDefaults setObject:seen.allObjects forKey:key];
    }
}

// The fullscreen bar's buttons in the order the response lists them, after
// any rewrite. Comments, Ask and ⋯ share one id in the drawn bar, so its
// layout code names them from this.
static NSArray<NSString *> *AABFullscreenNames;

extern "C" NSArray<NSString *> *AABFullscreenBarNames(void) {
    @synchronized (NSArray.class) {
        return AABFullscreenNames;
    }
}

static NSString *AABWatchSummary;

extern "C" NSString *AABWatchBarSummary(void) {
    @synchronized (NSArray.class) {
        return AABWatchSummary;
    }
}

static void AABSetFullscreenBarNames(NSArray<NSString *> *names) {
    @synchronized (NSArray.class) {
        AABFullscreenNames = [names copy];
    }
}

namespace {

struct PBField {
    uint64_t number;
    int type;
    uint64_t value;
    std::string bytes;
};

bool PBReadVarint(const std::string &data, size_t &index, uint64_t &out) {
    out = 0;
    for (int shift = 0; shift < 64; shift += 7) {
        if (index >= data.size()) return false;
        const uint8_t byte = (uint8_t)data[index++];
        out |= (uint64_t)(byte & 0x7f) << shift;
        if (byte < 0x80) return true;
    }
    return false;
}

void PBWriteVarint(std::string &out, uint64_t value) {
    while (value >= 0x80) {
        out.push_back((char)((value & 0x7f) | 0x80));
        value >>= 7;
    }
    out.push_back((char)value);
}

bool PBParse(const std::string &data, std::vector<PBField> &fields) {
    size_t index = 0;
    while (index < data.size()) {
        uint64_t key = 0;
        if (!PBReadVarint(data, index, key)) return false;
        PBField field;
        field.number = key >> 3;
        field.type = (int)(key & 7);
        field.value = 0;
        if (field.number == 0) return false;
        switch (field.type) {
            case 0:
                if (!PBReadVarint(data, index, field.value)) return false;
                break;
            case 1:
                if (index + 8 > data.size()) return false;
                field.bytes = data.substr(index, 8);
                index += 8;
                break;
            case 5:
                if (index + 4 > data.size()) return false;
                field.bytes = data.substr(index, 4);
                index += 4;
                break;
            case 2: {
                uint64_t length = 0;
                if (!PBReadVarint(data, index, length) || length > data.size() - index) return false;
                field.bytes = data.substr(index, (size_t)length);
                index += (size_t)length;
                break;
            }
            default:
                return false;
        }
        fields.push_back(std::move(field));
    }
    return true;
}

std::string PBSerialize(const std::vector<PBField> &fields) {
    std::string out;
    for (const PBField &field : fields) {
        PBWriteVarint(out, (field.number << 3) | (uint64_t)field.type);
        if (field.type == 0) {
            PBWriteVarint(out, field.value);
        } else if (field.type == 2) {
            PBWriteVarint(out, field.bytes.size());
            out += field.bytes;
        } else {
            out += field.bytes;
        }
    }
    return out;
}

PBField PBMessage(uint64_t number, const std::string &bytes) {
    PBField field;
    field.number = number;
    field.type = 2;
    field.value = 0;
    field.bytes = bytes;
    return field;
}

bool PBContains(const std::string &data, const char *needle) {
    return data.find(needle) != std::string::npos;
}

// Field numbers in the bar model.
const uint64_t AABBarModelField = 2185;      // the bar
const uint64_t AABBarEntryField = 1;         // one button, repeated
const uint64_t AABEntryRendererField = 10;   // the button's renderer
const uint64_t AABOverflowField = 37098;     // ⋯, inside its renderer
const uint64_t AABOverflowItemField = 2;     // ⋯'s own items
const uint64_t AABOverflowCopyField = 3;     // menu versions of the bar buttons

// The renderer kinds whose field number says what they are.
const uint64_t AABLikeRenderer = 484585818;
const uint64_t AABDislikeRenderer = 484590786;
const uint64_t AABSaveRenderer = 484598023;
const uint64_t AABDownloadRenderer = 33561776;
const uint64_t AABButtonRenderer = 461054335;
const uint64_t AABAskRenderer = 489973921;

// The setting name ("Like", "Save", ...) of a renderer, or nil.
NSString *AABRendererName(const std::string &renderer) {
    std::vector<PBField> fields;
    if (!PBParse(renderer, fields) || fields.empty()) return nil;
    const uint64_t kind = fields.front().number;
    if (kind == AABLikeRenderer) return @"Like";
    if (kind == AABDislikeRenderer) return @"Dislike";
    if (kind == AABSaveRenderer) return @"Save";
    if (kind == AABDownloadRenderer) return @"Download";
    if (kind == AABOverflowField) return @"Overflow";
    // Thanks comes in the same renderer as Ask in the fullscreen ⋯ menu.
    const bool thanks = PBContains(renderer, "/dollar_sign_heart") || PBContains(renderer, "/money_heart") ||
        PBContains(renderer, "/thanks");
    if (kind == AABAskRenderer) return thanks ? @"Thanks" : @"Ask";
    if (kind != AABButtonRenderer) return nil;
    if (PBContains(renderer, "/share_24pt") || PBContains(renderer, "id.video.share.button")) return @"Share";
    if (PBContains(renderer, "/spark_24pt") || PBContains(renderer, "you-chat-entrypoint")) return @"Ask";
    if (PBContains(renderer, "/flag_24pt")) return @"Report";
    if (PBContains(renderer, "/scissors")) return @"Clip";
    if (PBContains(renderer, "/remix")) return @"Remix";
    if (thanks) return @"Thanks";
    if (PBContains(renderer, "/hype")) return @"Hype";
    // Live chat replay has a chat bubble too; keep it apart from Comments.
    if (PBContains(renderer, "live_chat") || PBContains(renderer, "live-chat") || PBContains(renderer, "chat_replay")) return @"LiveChat";
    if (PBContains(renderer, "/text_bubble") || PBContains(renderer, "comment-item-section")) return @"Comments";
    if (PBContains(renderer, "/bookmark")) return @"Save";
    if (PBContains(renderer, "/download")) return @"Download";
    return nil;
}

// The renderer inside a bar entry.
bool AABEntryRenderer(const std::string &entry, std::string &renderer,
                         uint64_t rendererField = AABEntryRendererField) {
    std::vector<PBField> fields;
    if (!PBParse(entry, fields)) return false;
    for (const PBField &field : fields) {
        if (field.number == rendererField && field.type == 2) {
            renderer = field.bytes;
            return true;
        }
    }
    return false;
}

// Drops the text from the buttons inside a ⋯ item, like Save's toggle, which
// wraps its buttons instead of being one.
bool AABStripButtonTitles(std::string &message, int depth) {
    if (depth > 8) return false;
    std::vector<PBField> fields;
    if (!PBParse(message, fields)) return false;
    bool changed = false;
    std::vector<PBField> kept;
    for (PBField &field : fields) {
        if (field.type == 2) {
            if (field.number == AABButtonRenderer) {
                std::vector<PBField> button;
                if (PBParse(field.bytes, button)) {
                    const size_t before = button.size();
                    button.erase(std::remove_if(button.begin(), button.end(), [](const PBField &part) {
                        return part.number == 3 && part.type == 2;
                    }), button.end());
                    if (button.size() != before) {
                        field.bytes = PBSerialize(button);
                        changed = true;
                    }
                }
            } else if (AABStripButtonTitles(field.bytes, depth + 1)) {
                changed = true;
            }
        }
        kept.push_back(std::move(field));
    }
    if (changed) message = PBSerialize(kept);
    return changed;
}

// A ⋯ item drawn in the bar (Report) gets the bar's icon-button look; the
// menu's style shows as a grey pill there.
std::string AABBarVersion(const std::string &renderer) {
    std::vector<PBField> fields, button;
    if (!PBParse(renderer, fields) || fields.size() != 1) return renderer;
    if (fields.front().number != AABButtonRenderer) {
        // Save's menu version has a "Save" label that, even hidden, pushes the
        // icon out of its slot on some devices.
        std::string copy = renderer;
        AABStripButtonTitles(copy, 0);
        // Download's menu version is laid out as a pill (style 9), which leaves
        // its icon 16pt from the left of a bar slot. Style 7 is the plain icon.
        if (fields.front().number == AABDownloadRenderer) {
            std::vector<PBField> download;
            if (PBParse(fields.front().bytes, download)) {
                for (PBField &field : download) {
                    if (field.number == 14 && field.type == 0) field.value = 7;
                }
                std::vector<PBField> top;
                top.push_back(PBMessage(AABDownloadRenderer, PBSerialize(download)));
                copy = PBSerialize(top);
            }
        }
        return copy;
    }
    if (!PBParse(fields.front().bytes, button)) return renderer;
    // Ask and ⋯ are bare icons: style 3, kind 4, field 40 set.
    bool hasFlag = false, hasStyle = false;
    for (PBField &field : button) {
        // The menu row's style 9 draws dark icons on light; style 7 is the
        // plain bar icon (white on the player), like Download above.
        if (field.number == 7 && field.type == 0) { field.value = 7; hasStyle = true; }
        if (field.number == 11 && field.type == 0) field.value = 3;
        if (field.number == 13 && field.type == 0) field.value = 4;
        if (field.number == 40 && field.type == 0) { field.value = 1; hasFlag = true; }
    }
    // No title: even hidden it takes room and pushes the icon left.
    button.erase(std::remove_if(button.begin(), button.end(), [](const PBField &field) {
        return field.number == 3 && field.type == 2;
    }), button.end());
    if (!hasStyle) {
        PBField style;
        style.number = 7;
        style.type = 0;
        style.value = 7;
        button.push_back(style);
    }
    if (!hasFlag) {
        PBField flag;
        flag.number = 40;
        flag.type = 0;
        flag.value = 1;
        button.push_back(flag);
    }
    return PBSerialize({PBMessage(AABButtonRenderer, PBSerialize(button))});
}

// A bar button as a ⋯ row: titled (from its spoken label when it has no
// title) and in the menu's style. Goes through toggles, which wrap buttons.
std::string AABMenuVersion(const std::string &message, int depth = 0) {
    std::vector<PBField> fields;
    if (depth > 6 || !PBParse(message, fields)) return message;
    for (PBField &field : fields) {
        if (field.type != 2) continue;
        if (field.number != AABButtonRenderer) {
            field.bytes = AABMenuVersion(field.bytes, depth + 1);
            continue;
        }
        std::vector<PBField> button;
        if (!PBParse(field.bytes, button)) continue;
        std::string label;
        bool titled = false, hasMenuFlag = false;
        for (const PBField &part : button) {
            if (part.number == 3 && part.type == 2) titled = true;
            if (part.number == 5 && part.type == 2) label = part.bytes;
        }
        button.erase(std::remove_if(button.begin(), button.end(), [](const PBField &part) {
            return part.number == 40 && part.type == 0;
        }), button.end());
        for (PBField &part : button) {
            if (part.type != 0) continue;
            if (part.number == 7) part.value = 9;
            if (part.number == 13) part.value = 1;
            if (part.number == 14) { part.value = 1; hasMenuFlag = true; }
        }
        if (!hasMenuFlag) {
            PBField flag;
            flag.number = 14;
            flag.type = 0;
            flag.value = 1;
            button.push_back(flag);
        }
        if (!titled && !label.empty()) button.push_back(PBMessage(3, label));
        field.bytes = PBSerialize(button);
    }
    return PBSerialize(fields);
}

// A ⋯ row from a bar button. Toggles (Like, Dislike, Save) stay toggles so
// they still fill in and undo; their field 4 is the display style, 7 for a
// menu row as in YouTube's own ⋯ Save (0 in the bar draws it centered).
std::string AABMenuRow(const std::string &renderer) {
    std::string converted = AABMenuVersion(renderer);
    std::vector<PBField> top;
    if (!PBParse(converted, top) || top.size() != 1 || top.front().number == AABButtonRenderer ||
        top.front().type != 2) {
        return converted;
    }
    std::vector<PBField> toggle;
    if (!PBParse(top.front().bytes, toggle)) return converted;
    bool styled = false;
    for (PBField &field : toggle) {
        if (field.number == 4 && field.type == 0) {
            field.value = 7;
            styled = true;
        }
    }
    if (!styled) {
        PBField style;
        style.number = 4;
        style.type = 0;
        style.value = 7;
        toggle.push_back(style);
    }
    // Like and Dislike draw an animated icon the menu doesn't show; give
    // their off (1) and on (2) buttons YouTube's named thumb icons.
    for (PBField &field : toggle) {
        if (field.number != 1 || field.type != 2) continue;
        std::vector<PBField> wrapper;
        if (!PBParse(field.bytes, wrapper)) continue;
        for (PBField &inner : wrapper) {
            if (inner.type != 2) continue;
            std::vector<PBField> states;
            if (!PBParse(inner.bytes, states)) continue;
            for (PBField &state : states) {
                if ((state.number != 1 && state.number != 2) || state.type != 2) continue;
                std::vector<PBField> holder;
                if (!PBParse(state.bytes, holder) || holder.empty() || holder.front().number != AABButtonRenderer) continue;
                std::vector<PBField> button;
                if (!PBParse(holder.front().bytes, button)) continue;
                bool named = false;
                const char *thumb = nullptr;
                for (const PBField &part : button) {
                    if (part.number == 2 && part.type == 2) named = true;
                    if (part.number == 17 && part.type == 2) {
                        if (PBContains(part.bytes, "dislike")) thumb = "thumb_down_24pt";
                        else if (PBContains(part.bytes, "like")) thumb = "thumb_up_24pt";
                    }
                }
                if (named || thumb == nullptr) continue;
                std::string icon = std::string(state.number == 2 ? "youtube_fill_experimental/"
                                                                 : "youtube_outline_experimental/") + thumb;
                button.insert(button.begin(), PBMessage(2, icon));
                holder.front().bytes = PBSerialize(button);
                state.bytes = PBSerialize(holder);
            }
            inner.bytes = PBSerialize(states);
        }
        field.bytes = PBSerialize(wrapper);
    }
    top.front().bytes = PBSerialize(toggle);
    return PBSerialize(top);
}

struct AABBarItem {
    NSString *name;
    std::string barRenderer;
    std::string menuRenderer;
    NSUInteger position;
    bool hasMenu;  // YouTube sent a ⋯ version of it
    bool converted = false;  // came from a ⋯ row and was turned into a bar button
};

// Where a bar keeps its buttons. The iPhone bar under the video lists them as
// field 1 entries with the renderer in field 10; the fullscreen bar as field
// 10 entries with it in field 15. menuItems limits which ⋯ items may move into
// the bar (nil: any).
struct AABBarShape {
    uint64_t entryField;
    uint64_t rendererField;
    NSSet<NSString *> *menuItems;
    BOOL noteButtons;
    NSString *logName;
    BOOL menuFromOrder;  // the fullscreen bar: buttons in menuNames go into ⋯
    NSSet<NSString *> *menuNames;
};

const AABBarShape AABWatchBarShape = {AABBarEntryField, AABEntryRendererField, nil, YES, @"model", NO, nil};

// Like's own renderer (LikeButtonViewModel) draws as a "like this video
// along with N people" pill in a menu. Dislike's (DislikeButtonViewModel)
// draws a normal row that fills while its like status entity says Dislike.
// So Like uses Dislike's renderer with the like/unlike buttons, keyed on its
// own entity (not the shared one, or a dislike would fill it too), starting
// as "Dislike" (filled) when the video is liked. Tapping it sends YouTube's
// like or unlike and flips that entity.
static const int AABLikeStatusLike = 0;
static const int AABLikeStatusDislike = 1;
static const int AABLikeStatusIndifferent = 2;

// The private key for the ⋯ Like row: the shared like status key (base64url
// of a small proto, "=" percent-escaped) with an extra field 15, so it's a
// valid key of the same entity type that nothing else uses.
static NSString *AABOwnLikeKey(NSString *key) {
    if (key.length == 0) return nil;
    NSString *base = [[key stringByRemovingPercentEncoding] ?: key
        stringByReplacingOccurrencesOfString:@"-" withString:@"+"];
    base = [base stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    while (base.length % 4 != 0) base = [base stringByAppendingString:@"="];
    NSData *raw = [[NSData alloc] initWithBase64EncodedString:base options:0];
    if (raw.length == 0) return nil;
    NSMutableData *own = [raw mutableCopy];
    const uint8_t extra[] = {0x78, 0x01};
    [own appendBytes:extra length:sizeof(extra)];
    NSString *encoded = [own base64EncodedStringWithOptions:0];
    encoded = [encoded stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
    encoded = [encoded stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    return [encoded stringByReplacingOccurrencesOfString:@"=" withString:@"%3D"];
}

static BOOL AABIsOwnLikeKey(NSString *key) {
    NSString *base = [[key stringByRemovingPercentEncoding] ?: key
        stringByReplacingOccurrencesOfString:@"-" withString:@"+"];
    base = [base stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    while (base.length % 4 != 0) base = [base stringByAppendingString:@"="];
    NSData *raw = [[NSData alloc] initWithBase64EncodedString:base options:0];
    if (raw.length < 2) return NO;
    const uint8_t *bytes = (const uint8_t *)raw.bytes;
    return bytes[raw.length - 2] == 0x78 && bytes[raw.length - 1] == 0x01;
}

// Mirrors YouTube's like status into the ⋯ Like row's key: "Dislike" (which
// fills Dislike's renderer) while liked, Indifferent otherwise.
static IMP OriginalPendingAddEntity;
static IMP OriginalPendingUpdateEntity;

static id AABOwnLikeEntity(id entity) {
    static Class likeClass;
    static Class mutableClass;
    if (likeClass == Nil) {
        likeClass = NSClassFromString(@"YTLikeStatusEntityModel");
        mutableClass = NSClassFromString(@"YTMutableLikeStatusEntityModel");
    }
    if (likeClass == Nil || mutableClass == Nil || ![entity isKindOfClass:likeClass]) return nil;
    NSString *key = ((id (*)(id, SEL))objc_msgSend)(entity, @selector(entityKey));
    if (![key isKindOfClass:NSString.class] || AABIsOwnLikeKey(key)) return nil;
    NSString *ownKey = AABOwnLikeKey(key);
    if (ownKey == nil) return nil;
    id store = [entity respondsToSelector:@selector(entityStore)]
        ? ((id (*)(id, SEL))objc_msgSend)(entity, @selector(entityStore)) : nil;
    id own = ((id (*)(id, SEL, id, id))objc_msgSend)([mutableClass alloc],
        NSSelectorFromString(@"initWithEntityStore:entityKey:"), store, ownKey);
    if (own == nil) return nil;
    const int status = ((int (*)(id, SEL))objc_msgSend)(entity, NSSelectorFromString(@"likeStatus"));
    ((void (*)(id, SEL, int))objc_msgSend)(own, NSSelectorFromString(@"setLikeStatus:"),
        status == 0 ? 1 : 2);
    return own;
}

static void AABPendingAddEntity(id receiver, SEL selector, id entity, id options) {
    ((void (*)(id, SEL, id, id))OriginalPendingAddEntity)(receiver, selector, entity, options);
    id own = AABOwnLikeEntity(entity);
    if (own != nil) ((void (*)(id, SEL, id, id))OriginalPendingAddEntity)(receiver, selector, own, options);
}

static void AABPendingUpdateEntity(id receiver, SEL selector, id entity, id options, id mask, id merge) {
    ((void (*)(id, SEL, id, id, id, id))OriginalPendingUpdateEntity)(receiver, selector, entity, options, mask, merge);
    id own = AABOwnLikeEntity(entity);
    if (own != nil && OriginalPendingAddEntity != NULL) {
        ((void (*)(id, SEL, id, id))OriginalPendingAddEntity)(receiver, NSSelectorFromString(@"addOrReplaceEntity:options:"),
                                                             own, options);
    }
}

static std::string AABPlainLikeRow(const std::string &row) {
    std::vector<PBField> top;
    if (!PBParse(row, top) || top.size() != 1 || top.front().type != 2) return row;
    std::vector<PBField> wrapper;
    if (!PBParse(top.front().bytes, wrapper)) return row;
    const std::string title = AABLocalized(@"Like").UTF8String ?: "Like";
    std::string key;
    int status = AABLikeStatusIndifferent;
    std::vector<PBField> toggleField;
    for (PBField &field : wrapper) {
        if (field.number == 3 && field.type == 2) key = field.bytes;
        if (field.number == 6 && field.type == 2) {
            std::vector<PBField> entity;
            status = AABLikeStatusLike;  // proto3: an unset status is Like
            if (PBParse(field.bytes, entity)) {
                for (const PBField &part : entity) {
                    if (part.number == 2 && part.type == 0) status = (int)part.value;
                }
            }
        }
        if (field.number != 1 || field.type != 2) continue;
        std::vector<PBField> toggle;
        if (!PBParse(field.bytes, toggle)) continue;
        for (PBField &inner : toggle) {
            if (inner.type != 2) continue;
            std::vector<PBField> states;
            if (!PBParse(inner.bytes, states)) continue;
            for (PBField &state : states) {
                if ((state.number != 1 && state.number != 2) || state.type != 2) continue;
                std::vector<PBField> holder;
                if (!PBParse(state.bytes, holder) || holder.empty()) continue;
                std::vector<PBField> button;
                if (!PBParse(holder.front().bytes, button)) continue;
                std::vector<PBField> clean;
                for (PBField &part : button) {
                    if (part.number == 51) continue;
                    if ((part.number == 3 || part.number == 5) && part.type == 2) part.bytes = title;
                    clean.push_back(part);
                }
                holder.front().bytes = PBSerialize(clean);
                state.bytes = PBSerialize(holder);
            }
            inner.bytes = PBSerialize(states);
        }
        field.bytes = PBSerialize(toggle);
        toggleField.push_back(field);
    }
    if (key.empty() || toggleField.empty()) return row;
    NSString *ownKeyString = AABOwnLikeKey([NSString stringWithUTF8String:key.c_str()]);
    if (ownKeyString == nil) return row;
    const std::string ownKey = ownKeyString.UTF8String;
    std::vector<PBField> entity;
    entity.push_back(PBMessage(1, ownKey));
    PBField value;
    value.number = 2;
    value.type = 0;
    value.value = status == AABLikeStatusLike ? AABLikeStatusDislike : AABLikeStatusIndifferent;
    entity.push_back(value);
    std::vector<PBField> dislike;
    dislike.push_back(toggleField.front());
    dislike.push_back(PBMessage(2, ownKey));
    dislike.push_back(PBMessage(3, PBSerialize(entity)));
    PBField style;
    style.number = 4;
    style.type = 0;
    style.value = 7;
    dislike.push_back(style);
    std::vector<PBField> result;
    result.push_back(PBMessage(484590786, PBSerialize(dislike)));
    return PBSerialize(result);
}

bool AABRewriteBar(std::string &bar, NSArray<NSString *> *order, NSSet<NSString *> *hidden,
                      const AABBarShape &shape = AABWatchBarShape) {
    std::vector<PBField> fields;
    if (!PBParse(bar, fields)) return false;

    // The bar's buttons and the ⋯ entry.
    std::vector<AABBarItem> items;
    NSInteger overflowIndex = -1;
    size_t firstEntry = SIZE_MAX;
    std::vector<PBField> overflowEntry, overflowRenderer, overflow;
    for (size_t index = 0; index < fields.size(); index++) {
        const PBField &field = fields[index];
        if (field.number != shape.entryField || field.type != 2) continue;
        firstEntry = MIN(firstEntry, index);
        std::string renderer;
        if (!AABEntryRenderer(field.bytes, renderer, shape.rendererField)) return false;
        NSString *name = AABRendererName(renderer);
        if ([name isEqualToString:@"Overflow"]) {
            if (overflowIndex >= 0 || !PBParse(field.bytes, overflowEntry) || !PBParse(renderer, overflowRenderer)) {
                return false;
            }
            for (const PBField &inner : overflowRenderer) {
                if (inner.number == AABOverflowField && inner.type == 2 && !PBParse(inner.bytes, overflow)) return false;
            }
            overflowIndex = (NSInteger)index;
            continue;
        }
        items.push_back({name, renderer, renderer, items.size(), false});
    }
    if (overflowIndex < 0 || overflow.empty()) return false;

    // Menu versions of the bar's buttons, and ⋯'s own items.
    std::vector<PBField> menuKept;
    for (const PBField &part : overflow) {
        if (part.type != 2) continue;
        NSString *name = AABRendererName(part.bytes);
        if (part.number == AABOverflowCopyField) {
            for (AABBarItem &item : items) {
                if (name != nil && [item.name isEqualToString:name]) {
                    item.menuRenderer = part.bytes;
                    item.hasMenu = true;
                }
            }
        } else if (part.number == AABOverflowItemField) {
            // Báo cáo / Remix / Cảm ơn: lên thanh khi thứ tự đặt chúng trước ⋯ (thanh toàn màn hình)
            BOOL extraToBar = NO;
            if (shape.menuFromOrder && name != nil && [@[@"Report", @"Remix", @"Thanks"] containsObject:name]) {
                const NSUInteger own = [order indexOfObject:name], ovr = [order indexOfObject:@"Overflow"];
                extraToBar = own != NSNotFound && ovr != NSNotFound && own < ovr && ![hidden containsObject:name];
            }
            // Nút đã có trên thanh (ví dụ Đặt câu hỏi nằm ở cả thanh lẫn menu ⋯) chỉ được giữ một bản, không lặp
            BOOL already = NO;
            for (const AABBarItem &item : items) if (name != nil && [item.name isEqualToString:name]) { already = YES; break; }
            if (already && ![name isEqualToString:@"Overflow"]) continue;
            if (name != nil && ![name isEqualToString:@"Overflow"] &&
                (shape.menuItems == nil || [shape.menuItems containsObject:name] || extraToBar)) {
                items.push_back({name, AABBarVersion(part.bytes), part.bytes, items.size(), true, true});
            } else if (!(shape.menuFromOrder && name != nil && [hidden containsObject:name])) {
                // ⋯'s own items (Report, Remix, Thanks) can be removed in fullscreen.
                menuKept.push_back(part);
            }
        }
    }

    // Rows from ⋯ (Report, Remix) keep the menu's dark icon colour when drawn on
    // the player. Take the plain-button settings of a button YouTube drew on
    // the bar itself and copy them over (keeping the shape fields set above).
    if (shape.menuFromOrder) {
        std::vector<PBField> templateButton;
        NSString *templateName = nil;
        for (const AABBarItem &item : items) {
            if (item.converted) continue;
            std::vector<PBField> top, button;
            if (!PBParse(item.barRenderer, top) || top.size() != 1 || top.front().number != AABButtonRenderer) continue;
            if (!PBParse(top.front().bytes, button)) continue;
            templateButton = button;
            templateName = item.name;
            break;
        }
        NSMutableString *dump = [NSMutableString string];
        for (const PBField &field : templateButton) {
            if (field.type == 0) [dump appendFormat:@"%llu=%llu ", (unsigned long long)field.number, (unsigned long long)field.value];
        }
        AABDebugLog(@"actionbar", @"fullscreen template %@: %@", templateName ?: @"-", dump);
        if (!templateButton.empty()) {
            for (AABBarItem &item : items) {
                if (!item.converted) continue;
                std::vector<PBField> top, button;
                if (!PBParse(item.barRenderer, top) || top.size() != 1 || top.front().number != AABButtonRenderer) continue;
                if (!PBParse(top.front().bytes, button)) continue;
                std::vector<PBField> merged;
                for (const PBField &field : button) {
                    const bool shapeField = field.type == 0 &&
                        (field.number == 11 || field.number == 13 || field.number == 40);
                    bool templated = false;
                    if (field.type == 0 && !shapeField) {
                        for (const PBField &other : templateButton) if (other.number == field.number && other.type == 0) templated = true;
                    }
                    if (!templated) merged.push_back(field);
                }
                for (const PBField &other : templateButton) {
                    if (other.type != 0 || other.number == 11 || other.number == 13 || other.number == 40) continue;
                    merged.push_back(other);
                }
                item.barRenderer = PBSerialize({PBMessage(AABButtonRenderer, PBSerialize(merged))});
            }
        }
    }

    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithObject:@"Overflow"];
    for (const AABBarItem &item : items) {
        if (item.name != nil) [names addObject:item.name];
    }
    if (shape.noteButtons) AABNoteActionBarButtons(names);
    AABDebugLog(@"actionbar", @"%@ bar=%@", shape.logName, [names componentsJoinedByString:@","]);
    if (shape.menuFromOrder) {
        NSMutableArray<NSString *> *natural = [NSMutableArray array];
        for (const AABBarItem &item : items) [natural addObject:item.name ?: @"?"];
        [natural addObject:@"Overflow"];
        AABSetFullscreenBarNames(natural);
        AABNoteFullscreenButtons(natural);
    }
    if (!AABFeatureEnabled(@"AAB.Preference.BarsEnabled")) return false;   // công tắc tổng tắt: giữ nguyên thanh gốc của YouTube
    if (order.count == 0 && hidden.count == 0 && shape.menuNames.count == 0) return false;

    // Hidden ones go; the rest follow the saved order, then YouTube's.
    std::vector<AABBarItem> shown;
    for (const AABBarItem &item : items) {
        if (item.name != nil && [hidden containsObject:item.name]) continue;
        shown.push_back(item);
    }
    // Buttons the order doesn't name (e.g. live chat replay) keep YouTube's order among
    // themselves and go just before ⋯, which YouTube keeps last.
    const NSUInteger overflowRank = [order indexOfObject:@"Overflow"];
    std::stable_sort(shown.begin(), shown.end(), [order, overflowRank](const AABBarItem &left, const AABBarItem &right) {
        auto rank = [&](const AABBarItem &item) -> double {
            NSUInteger found = item.name != nil ? [order indexOfObject:item.name] : NSNotFound;
            if (found != NSNotFound) return (double)found;
            if (overflowRank != NSNotFound) return (double)overflowRank - 0.5 + (double)item.position / 100000.0;
            return (double)order.count + (double)item.position;
        };
        return rank(left) < rank(right);
    });

    // Buttons the user put in ⋯ go into its menu, as ⋯'s own items: the
    // landscape menu only lists those, the portrait sheet lists both. Ask can
    // come twice (on the bar and in ⋯), so each name goes in once.
    std::vector<PBField> movedIn;
    if (shape.menuFromOrder && shape.menuNames.count != 0) {
        std::vector<AABBarItem> bar;
        NSMutableSet<NSString *> *moved = [NSMutableSet set];
        for (const AABBarItem &item : shown) {
            if (item.name != nil && [shape.menuNames containsObject:item.name] &&
                [@[@"Like", @"Dislike", @"Comments", @"Save", @"Share", @"Ask", @"LiveChat"] containsObject:item.name]) {
                if ([moved containsObject:item.name]) continue;
                [moved addObject:item.name];
                // YouTube's menu Like is a "N other people" pill, so Like gets a
                // normal row made from its bar button like Dislike.
                const bool useMenu = item.hasMenu && ![item.name isEqualToString:@"Like"];
                std::string row = useMenu ? item.menuRenderer : AABMenuRow(item.barRenderer);
                if ([item.name isEqualToString:@"Like"]) row = AABPlainLikeRow(row);
                movedIn.push_back(PBMessage(AABOverflowItemField, row));
            } else {
                bar.push_back(item);
            }
        }
        shown = bar;
    }
    menuKept.insert(menuKept.end(), movedIn.begin(), movedIn.end());

    if (shape.menuFromOrder) {
        NSMutableArray<NSString *> *drawn = [NSMutableArray array];
        for (const AABBarItem &item : shown) [drawn addObject:item.name ?: @"?"];
        NSUInteger overflowAt = drawn.count;
        const NSUInteger overflowRank = [order indexOfObject:@"Overflow"];
        if (overflowRank != NSNotFound) {
            for (NSUInteger at = 0; at < drawn.count; at++) {
                const NSUInteger rank = [order indexOfObject:drawn[at]];
                if (rank != NSNotFound && rank > overflowRank) { overflowAt = at; break; }
            }
        }
        [drawn insertObject:@"Overflow" atIndex:overflowAt];
        AABSetFullscreenBarNames(drawn);
    }
    NSMutableArray<NSString *> *shownNames = [NSMutableArray array];
    for (const AABBarItem &item : shown) [shownNames addObject:item.name ?: @"?"];
    AABDebugLog(@"actionbar", @"%@ rewritten=%@,Overflow", shape.logName, [shownNames componentsJoinedByString:@","]);
    if (!shape.menuFromOrder) {
        @synchronized (NSArray.class) {
            AABWatchSummary = [NSString stringWithFormat:@"áp dụng: %@,Overflow · dùng thứ tự: %@ · ẩn: %@ · gốc YouTube: %@",
                [shownNames componentsJoinedByString:@","], [order componentsJoinedByString:@","] ?: @"-",
                [hidden.allObjects componentsJoinedByString:@","] ?: @"-", [names componentsJoinedByString:@","]];
        }
    }

    // ⋯ keeps its button and unknown items; its copies match the new bar.
    std::vector<PBField> newOverflow;
    bool copiesWritten = false;
    for (const PBField &part : overflow) {
        if (part.number == AABOverflowItemField && part.type == 2) continue;
        if (part.number == AABOverflowCopyField && part.type == 2) {
            if (!copiesWritten) {
                for (const PBField &kept : menuKept) newOverflow.push_back(kept);
                if (!shape.menuFromOrder) for (const AABBarItem &item : shown) newOverflow.push_back(PBMessage(AABOverflowCopyField, item.menuRenderer));
                copiesWritten = true;
            }
            continue;
        }
        newOverflow.push_back(part);
        // ⋯'s own items went right after its button.
        if (part.number == 1 && !copiesWritten) {
            for (const PBField &kept : menuKept) newOverflow.push_back(kept);
            if (!shape.menuFromOrder) for (const AABBarItem &item : shown) newOverflow.push_back(PBMessage(AABOverflowCopyField, item.menuRenderer));
            copiesWritten = true;
        }
    }
    if (!copiesWritten) {
        for (const PBField &kept : menuKept) newOverflow.push_back(kept);
        if (!shape.menuFromOrder) for (const AABBarItem &item : shown) newOverflow.push_back(PBMessage(AABOverflowCopyField, item.menuRenderer));
    }
    for (PBField &inner : overflowRenderer) {
        if (inner.number == AABOverflowField) inner.bytes = PBSerialize(newOverflow);
    }
    for (PBField &part : overflowEntry) {
        if (part.number == shape.rendererField) part.bytes = PBSerialize(overflowRenderer);
    }

    std::vector<PBField> rebuilt;
    for (size_t index = 0; index < fields.size(); index++) {
        if (index == firstEntry) {
            // ⋯ goes where the order puts it in the fullscreen bar, last otherwise.
            size_t overflowAt = shown.size();
            const NSUInteger overflowRank = shape.menuFromOrder ? [order indexOfObject:@"Overflow"] : NSNotFound;
            if (overflowRank != NSNotFound) {
                for (size_t at = 0; at < shown.size(); at++) {
                    const NSUInteger rank = shown[at].name != nil ? [order indexOfObject:shown[at].name] : NSNotFound;
                    if (rank != NSNotFound && rank > overflowRank) {
                        overflowAt = at;
                        break;
                    }
                }
            }
            for (size_t at = 0; at <= shown.size(); at++) {
                if (at == overflowAt) rebuilt.push_back(PBMessage(shape.entryField, PBSerialize(overflowEntry)));
                if (at == shown.size()) break;
                rebuilt.push_back(PBMessage(shape.entryField,
                                            PBSerialize({PBMessage(shape.rendererField, shown[at].barRenderer)})));
            }
        }
        if (fields[index].number == shape.entryField && fields[index].type == 2) continue;
        PBField field = fields[index];
        // Field 20 is how many entries the fullscreen bar shows (4 on iPad,
        // so three buttons and ⋯); the rest were cut. Fit everything the user
        // kept in the bar.
        if (shape.menuFromOrder && field.number == 20 && field.type == 0 && field.value < shown.size() + 1) {
            AABDebugLog(@"actionbar", @"fullscreen bar limit %llu -> %zu", (unsigned long long)field.value, shown.size() + 1);
            field.value = shown.size() + 1;
        }
        rebuilt.push_back(field);
    }
    bar = PBSerialize(rebuilt);
    return true;
}

// The chip bar (iPad, and iPhones that get the iPad layout): field 17 of
// its model is a flat list of {renderer} entries, the like/dislike pill one
// entry, and no ⋯. Reordering here instead of moving cells keeps the order
// when the row is too narrow and scrolls.
const uint64_t AABChipBarModelField = 389155117;
const uint64_t AABChipBarListField = 17;
const uint64_t AABPillRenderer = 484586709;

bool AABRewriteChipBar(std::string &model, NSArray<NSString *> *order, NSSet<NSString *> *hidden) {
    std::vector<PBField> fields;
    if (!PBParse(model, fields)) return false;
    bool changed = false;
    for (PBField &field : fields) {
        if (field.number != AABChipBarListField || field.type != 2) continue;
        std::vector<PBField> list;
        if (!PBParse(field.bytes, list)) return false;
        std::vector<AABBarItem> items;
        std::vector<PBField> others;
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        size_t first = SIZE_MAX;
        for (size_t index = 0; index < list.size(); index++) {
            const PBField &entry = list[index];
            if (entry.number != 1 || entry.type != 2) continue;
            first = MIN(first, index);
            std::vector<PBField> parts;
            NSString *name = nil;
            bool pill = false;
            if (PBParse(entry.bytes, parts) && !parts.empty() && parts.front().type == 2) {
                std::vector<PBField> renderer;
                pill = PBParse(parts.front().bytes, renderer) && !renderer.empty() &&
                    renderer.front().number == AABPillRenderer;
                name = pill ? @"Like" : AABRendererName(parts.front().bytes);
            }
            if (name != nil) [names addObject:name];
            if (pill) [names addObject:@"Dislike"];
            // The pill goes only when both halves are hidden; one half is
            // collapsed in the layout hooks.
            const bool gone = name != nil && [hidden containsObject:name] &&
                (!pill || [hidden containsObject:@"Dislike"]);
            if (!gone) items.push_back({name, entry.bytes, entry.bytes, items.size(), false});
        }
        AABNoteActionBarButtons(names);
        if (first == SIZE_MAX || (order.count == 0 && hidden.count == 0)) continue;
        // As above: unnamed buttons go just before ⋯, not after it.
        const NSUInteger overflowRank = [order indexOfObject:@"Overflow"];
        std::stable_sort(items.begin(), items.end(), [order, overflowRank](const AABBarItem &left, const AABBarItem &right) {
            auto rank = [&](const AABBarItem &item) -> double {
                NSUInteger found = item.name != nil ? [order indexOfObject:item.name] : NSNotFound;
                if (found != NSNotFound) return (double)found;
                if (overflowRank != NSNotFound) return (double)overflowRank - 0.5 + (double)item.position / 100000.0;
                return (double)order.count + (double)item.position;
            };
            return rank(left) < rank(right);
        });
        std::vector<PBField> rebuilt;
        for (size_t index = 0; index < list.size(); index++) {
            if (index == first) {
                for (const AABBarItem &item : items) rebuilt.push_back(PBMessage(1, item.barRenderer));
            }
            if (list[index].number == 1 && list[index].type == 2) continue;
            rebuilt.push_back(list[index]);
        }
        field.bytes = PBSerialize(rebuilt);
        changed = true;
    }
    if (changed) model = PBSerialize(fields);
    return changed;
}

// The fullscreen bar under the progress bar: same list as the bar under the
// video, in its own fields. Only ⋯ items the fullscreen editor knows can move in.
const uint64_t AABFullscreenBarModelField = 386137609;
const AABBarShape AABFullscreenBarShape = {10, 15, nil, NO, @"fullscreen", YES, nil};

struct AABBarPrefs {
    NSArray *fullscreenOrder;
    NSSet *fullscreenHidden;
    NSSet *fullscreenMenu;
};
static AABBarPrefs AABCurrentBarPrefs;

// Walks down the messages that hold the like button until a bar model.
bool AABRewriteMessage(std::string &message, int depth, NSArray *order, NSSet *hidden) {
    if (depth > 40) return false;
    std::vector<PBField> fields;
    if (!PBParse(message, fields)) return false;
    bool changed = false;
    for (PBField &field : fields) {
        if (field.type != 2 || !PBContains(field.bytes, "id.video.like.button")) continue;
        if (field.number == AABBarModelField) {
            std::string bar = field.bytes;
            if (AABRewriteBar(bar, order, hidden)) {
                field.bytes = bar;
                changed = true;
            }
        } else if (field.number == AABFullscreenBarModelField) {
            std::string bar = field.bytes;
            AABBarShape shape = AABFullscreenBarShape;
            shape.menuItems = [NSSet setWithArray:@[@"Like", @"Dislike", @"Comments", @"Save", @"Share", @"Ask", @"LiveChat"]];
            shape.menuNames = AABCurrentBarPrefs.fullscreenMenu;
            if (AABRewriteBar(bar, AABCurrentBarPrefs.fullscreenOrder, AABCurrentBarPrefs.fullscreenHidden, shape)) {
                field.bytes = bar;
                changed = true;
            }
        } else if (field.number == AABChipBarModelField) {
            std::string bar = field.bytes;
            if (AABRewriteChipBar(bar, order, hidden)) {
                field.bytes = bar;
                changed = true;
            }
        } else if (AABRewriteMessage(field.bytes, depth + 1, order, hidden)) {
            changed = true;
        }
    }
    if (changed) message = PBSerialize(fields);
    return changed;
}

NSArray<NSString *> *AABBarNames(void) {
    return @[@"Like", @"Dislike", @"Share", @"Ask", @"Save", @"Download", @"Clip",
             @"Remix", @"Thanks", @"Hype", @"Report"];
}

// Extras YouTube attaches to a video in lists (search, Home, suggestions):
// - products: a row under the title with a bag icon, "1 product · Earns
//   commission", in the lockup's list of metadata rows, and the product card;
// - AI summaries: the "Summary" box under the video.
// The product card and the summary both come next to the video (field 18) in
// field 33. Field 34 only comes with them and leaves an empty expand arrow.
const uint64_t AABLockupVideoField = 18;
const uint64_t AABLockupAttachmentField = 33;
const uint64_t AABLockupAttachmentTokenField = 34;
const uint64_t AABMetadataRowsField = 514549827;
const uint64_t AABMetadataRowField = 1;

const char *const AABProductMarkers[] = {
    "gstatic.com/shopping", "answer/6342839", "/bag_24pt",
};
// The summary's help link and feedback tag.
const char *const AABSummaryMarkers[] = {
    "answer/14089423", "PAfeedback_genai",
};

struct AABLockupStrip {
    bool products;
    bool summaries;
};

bool AABHasAny(const std::string &data, const char *const *markers, size_t count) {
    for (size_t i = 0; i < count; i++) {
        if (PBContains(data, markers[i])) return true;
    }
    return false;
}

bool AABHasProductMarker(const std::string &data) {
    return AABHasAny(data, AABProductMarkers,
                        sizeof(AABProductMarkers) / sizeof(*AABProductMarkers));
}

bool AABHasSummaryMarker(const std::string &data) {
    return AABHasAny(data, AABSummaryMarkers,
                        sizeof(AABSummaryMarkers) / sizeof(*AABSummaryMarkers));
}

bool AABHasStripMarker(const std::string &data, const AABLockupStrip &strip) {
    return (strip.products && AABHasProductMarker(data)) ||
        (strip.summaries && AABHasSummaryMarker(data));
}

// Drops the bag-icon row, and the empty row YouTube puts before it as a gap.
int AABStripProductRows(std::string &rows) {
    std::vector<PBField> fields;
    if (!PBParse(rows, fields)) return 0;
    int removed = 0;
    std::vector<PBField> kept;
    kept.reserve(fields.size());
    for (PBField &field : fields) {
        if (field.number == AABMetadataRowField && field.type == 2 &&
            PBContains(field.bytes, "/bag_24pt")) {
            if (!kept.empty() && kept.back().number == AABMetadataRowField &&
                kept.back().type == 2 && kept.back().bytes.empty()) {
                kept.pop_back();
            }
            removed++;
            continue;
        }
        kept.push_back(std::move(field));
    }
    if (removed != 0) rows = PBSerialize(kept);
    return removed;
}

int AABStripLockups(std::string &message, int depth, const AABLockupStrip &strip) {
    if (depth > 40) return 0;
    std::vector<PBField> fields;
    if (!PBParse(message, fields)) return 0;
    bool lockup = false;
    bool attachment = false;
    for (const PBField &field : fields) {
        if (field.type != 2) continue;
        if (field.number == AABLockupVideoField) lockup = true;
        if (field.number == AABLockupAttachmentField && AABHasStripMarker(field.bytes, strip)) {
            attachment = true;
        }
    }
    attachment = attachment && lockup;
    int removed = 0;
    std::vector<PBField> kept;
    kept.reserve(fields.size());
    for (PBField &field : fields) {
        if (attachment && (field.number == AABLockupAttachmentField ||
                           field.number == AABLockupAttachmentTokenField)) {
            if (field.number == AABLockupAttachmentField) removed++;
            continue;
        }
        if (field.type == 2 && AABHasStripMarker(field.bytes, strip)) {
            if (field.number == AABMetadataRowsField) {
                if (strip.products) removed += AABStripProductRows(field.bytes);
            } else {
                removed += AABStripLockups(field.bytes, depth + 1, strip);
            }
        }
        kept.push_back(std::move(field));
    }
    if (removed != 0) message = PBSerialize(kept);
    return removed;
}

}  // namespace

static bool AABDataHasAny(NSData *data, const char *const *markers, size_t count) {
    for (size_t i = 0; i < count; i++) {
        if (memmem(data.bytes, data.length, markers[i], strlen(markers[i])) != NULL) return true;
    }
    return false;
}

static NSData *AABWithoutProducts(NSData *data, NSString *source) {
    if (data.length == 0) return data;
    AABLockupStrip strip;
    strip.products = AABFeatureEnabled(@"AAB.Preference.Overlay.ProductsHidden") &&
        AABDataHasAny(data, AABProductMarkers,
                         sizeof(AABProductMarkers) / sizeof(*AABProductMarkers));
    strip.summaries = AABFeatureEnabled(@"AAB.Preference.Feed.AISummariesHidden") &&
        AABDataHasAny(data, AABSummaryMarkers,
                         sizeof(AABSummaryMarkers) / sizeof(*AABSummaryMarkers));
    if (!strip.products && !strip.summaries) return data;
    std::string message((const char *)data.bytes, data.length);
    int removed = AABStripLockups(message, 0, strip);
    AABDebugLog(@"products", @"%@ removed %d items (products=%d summaries=%d)",
                   source, removed, strip.products, strip.summaries);
    if (removed == 0) return data;
    return [NSData dataWithBytes:message.data() length:message.size()];
}

static NSData *AABRewrittenResponse(NSData *data) {
    static const char marker[] = "id.video.like.button";
    if (data.length == 0 || !AABFeatureEnabled(@"AAB.Preference.Enabled")) return data;
    data = AABWithoutProducts(data, @"watch");
    NSArray *order = AABPreferenceObject(@"AAB.Preference.ActionBar.Order");
    if (![order isKindOfClass:NSArray.class]) order = @[];
    NSMutableSet *hidden = [NSMutableSet set];
    for (NSString *name in AABBarNames()) {
        if (AABFeatureEnabled([NSString stringWithFormat:@"AAB.Preference.ActionBar.%@Hidden", name])) {
            [hidden addObject:name];
        }
    }
    NSArray *fullscreenOrder = AABPreferenceObject(@"AAB.Preference.Fullscreen.Order");
    NSMutableSet *fullscreenHidden = [NSMutableSet set];
    for (NSString *name in @[@"Like", @"Dislike", @"Comments", @"Save", @"Share", @"Ask", @"LiveChat", @"Report", @"Remix", @"Thanks"]) {
        if (AABFeatureEnabled([NSString stringWithFormat:@"AAB.Preference.Fullscreen.%@Hidden", name])) {
            [fullscreenHidden addObject:name];
        }
    }
    NSArray *fullscreenMenu = AABPreferenceObject(@"AAB.Preference.Fullscreen.InMenu");
    AABCurrentBarPrefs = {[fullscreenOrder isKindOfClass:NSArray.class] ? fullscreenOrder : @[], fullscreenHidden,
                             [NSSet setWithArray:[fullscreenMenu isKindOfClass:NSArray.class] ? fullscreenMenu : @[]]};
    // With nothing moved or hidden this only notes which buttons exist.
    if (memmem(data.bytes, data.length, marker, sizeof(marker) - 1) == NULL) return data;
    std::string message((const char *)data.bytes, data.length);
    if (!AABRewriteMessage(message, 0, order, hidden)) return data;
    return [NSData dataWithBytes:message.data() length:message.size()];
}

static IMP OriginalGetWatchInit;
static IMP OriginalGetWatchMerge;
static IMP OriginalWatchNextInit;
static IMP OriginalSearchInit;
static IMP OriginalBrowseInit;

static id AABGetWatchInit(id receiver, SEL selector, NSData *data, id registry, NSError **error) {
    return ((id (*)(id, SEL, id, id, NSError **))OriginalGetWatchInit)(
        receiver, selector, AABRewrittenResponse(data), registry, error);
}

static void AABGetWatchMerge(id receiver, SEL selector, NSData *data, id registry) {
    ((void (*)(id, SEL, id, id))OriginalGetWatchMerge)(receiver, selector, AABRewrittenResponse(data), registry);
}

static id AABWatchNextInit(id receiver, SEL selector, NSData *data, id registry, NSError **error) {
    return ((id (*)(id, SEL, id, id, NSError **))OriginalWatchNextInit)(
        receiver, selector, AABRewrittenResponse(data), registry, error);
}

static id AABSearchInit(id receiver, SEL selector, NSData *data, id registry, NSError **error) {
    if (AABFeatureEnabled(@"AAB.Preference.Enabled")) data = AABWithoutProducts(data, @"search");
    return ((id (*)(id, SEL, id, id, NSError **))OriginalSearchInit)(receiver, selector, data, registry, error);
}

static id AABBrowseInit(id receiver, SEL selector, NSData *data, id registry, NSError **error) {
    if (AABFeatureEnabled(@"AAB.Preference.Enabled")) data = AABWithoutProducts(data, @"browse");
    return ((id (*)(id, SEL, id, id, NSError **))OriginalBrowseInit)(receiver, selector, data, registry, error);
}

// "Video khác" ở thanh toàn màn hình: ẩn khi bật.
static NSString *const AABMoreVideosKey = @"AAB.Preference.Overlay.MoreVideosHidden";
static void (*OriginalRelatedVideosLayout)(id, SEL);
static void AABRelatedVideosLayout(UIView *receiver, SEL selector) {
    if (OriginalRelatedVideosLayout != NULL) OriginalRelatedVideosLayout(receiver, selector);
    @try {
        const BOOL hide = AABFeatureEnabled(AABMoreVideosKey) && AABFeatureEnabled(@"AAB.Preference.BarsEnabled");
        if (hide && !receiver.hidden) receiver.hidden = YES;
        else if (!hide && receiver.hidden && receiver.tag == 0x41414221) receiver.hidden = NO;
        if (hide) receiver.tag = 0x41414221;
    } @catch (__unused id e) {}
}

extern "C" void AABInstallActionBarModelHooks(void) {
    AABInstallInstanceHook(@"YTRelatedVideosView", @"layoutSubviews",
                           (IMP)AABRelatedVideosLayout, (IMP *)&OriginalRelatedVideosLayout);
    AABInstallInstanceHook(@"YTISearchResponse", @"initWithData:extensionRegistry:error:",
                              (IMP)AABSearchInit, &OriginalSearchInit);
    AABInstallInstanceHook(@"YTIBrowseResponse", @"initWithData:extensionRegistry:error:",
                              (IMP)AABBrowseInit, &OriginalBrowseInit);
    AABInstallInstanceHook(@"YTIGetWatchResponse", @"initWithData:extensionRegistry:error:",
                              (IMP)AABGetWatchInit, &OriginalGetWatchInit);
    AABInstallInstanceHook(@"YTIGetWatchResponse", @"mergeFromData:extensionRegistry:",
                              (IMP)AABGetWatchMerge, &OriginalGetWatchMerge);
    AABInstallInstanceHook(@"YTEntityStorePendingEdits", @"addOrReplaceEntity:options:",
                              (IMP)AABPendingAddEntity, &OriginalPendingAddEntity);
    AABInstallInstanceHook(@"YTEntityStorePendingEdits", @"updateEntity:options:mask:maskMergeOptions:",
                              (IMP)AABPendingUpdateEntity, &OriginalPendingUpdateEntity);
    AABInstallInstanceHook(@"YTIWatchNextResponse", @"initWithData:extensionRegistry:error:",
                              (IMP)AABWatchNextInit, &OriginalWatchNextInit);
}


// The same names the layout hooks use: "Like" goes with
// AAB.Preference.ActionBar.LikeHidden, and the saved order lists them all.
static NSString *const AABActionOrderKey = @"AAB.Preference.ActionBar.Order";
static NSString *const AABActionLayoutKey = @"AAB.State.ActionBarLayout";
static NSString *const AABBarZone = @"bar";
static NSString *const AABTrayZone = @"hidden";
static const CGFloat AABBarChipHeight = 32.0;

static NSArray<NSDictionary *> *AABBarButtons(void) {
    return @[
        @{@"name": @"Like", @"title": @"Like", @"symbol": @"hand.thumbsup", @"chip": @"1.2K"},
        @{@"name": @"Dislike", @"title": @"Dislike", @"symbol": @"hand.thumbsdown"},
        @{@"name": @"Share", @"title": @"Share", @"symbol": @"arrowshape.turn.up.right"},
        @{@"name": @"Ask", @"title": @"Ask", @"symbol": @"sparkle"},
        @{@"name": @"Save", @"title": @"Save", @"symbol": @"bookmark"},
        @{@"name": @"Download", @"title": @"Download", @"symbol": @"arrow.down.to.line"},
        @{@"name": @"Clip", @"title": @"Clip", @"symbol": @"scissors"},
        @{@"name": @"Remix", @"title": @"Remix", @"symbol": @"wand.and.stars"},
        @{@"name": @"Thanks", @"title": @"Thanks", @"symbol": @"heart"},
        @{@"name": @"Hype", @"title": @"Hype", @"symbol": @"flame"},
        @{@"name": @"Report", @"title": @"Report", @"symbol": @"flag"},
        @{@"name": @"Overflow", @"title": @"⋯ Button", @"symbol": @"ellipsis"}
    ];
}

static NSArray<NSString *> *AABBarDefaultOrder(void) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *button in AABBarButtons()) [names addObject:button[@"name"]];
    return names;
}

static NSString *AABBarHiddenKey(NSString *name) {
    return [NSString stringWithFormat:@"AAB.Preference.ActionBar.%@Hidden", name];
}

// The iPhone row of icons unless this device was seen with the chips.
static BOOL AABBarUsesChips(void) {
    NSString *seen = [NSUserDefaults.standardUserDefaults stringForKey:AABActionLayoutKey];
    if ([seen isEqualToString:@"chips"]) return YES;
    if ([seen isEqualToString:@"fixed"]) return NO;
    return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
}

#pragma mark - Chip

@interface AABBarChip : UIView
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *chipText;
@property(nonatomic, strong) UIImageView *icon;
@property(nonatomic, strong) UILabel *label;
@property(nonatomic, strong) UIView *separator;
@property(nonatomic, assign) BOOL chips;
@property(nonatomic, assign) BOOL inTray;
// A row in the ⋯ menu (the iPhone bar's buttons that don't fit).
@property(nonatomic, assign) BOOL row;
// Halves of the like/dislike pill.
@property(nonatomic, assign) BOOL joinedRight;
@property(nonatomic, assign) BOOL joinedLeft;
- (CGFloat)chipWidth;
- (void)applyStyle;
@end

@implementation AABBarChip

- (instancetype)initWithButton:(NSDictionary *)button {
    self = [super initWithFrame:CGRectZero];
    if (self == nil) return nil;
    self.name = button[@"name"];
    self.title = AABLocalized(button[@"title"]);
    self.chipText = button[@"chip"];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = self.title;
    self.layer.cornerRadius = AABBarChipHeight * 0.5;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    UIImage *image = [[UIImage systemImageNamed:button[@"symbol"]]
        imageByApplyingSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15.0
                                                                                           weight:UIImageSymbolWeightMedium]];
    self.icon = [[UIImageView alloc] initWithImage:[image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    self.icon.contentMode = UIViewContentModeCenter;
    [self addSubview:self.icon];
    self.label = [UILabel new];
    self.label.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    [self addSubview:self.label];
    self.separator = [UIView new];
    [self addSubview:self.separator];
    [self applyStyle];
    return self;
}

// In the tray every chip has its name. On the bar the iPhone row is just
// icons; the chips have YouTube's text, the like/dislike pill a count.
- (NSString *)labelText {
    if (self.inTray || self.row) return self.title;
    if (!self.chips) return nil;
    if ([self.name isEqualToString:@"Like"]) return self.chipText;
    if ([self.name isEqualToString:@"Dislike"] || [self.name isEqualToString:@"Overflow"]) return nil;
    return self.title;
}

- (CGFloat)chipWidth {
    NSString *text = [self labelText];
    if (text.length == 0) return [self.name isEqualToString:@"Dislike"] && self.joinedLeft ? 40.0 : AABBarChipHeight;
    const CGFloat textWidth = ceil([text sizeWithAttributes:@{NSFontAttributeName: self.label.font}].width);
    if ([self.name isEqualToString:@"Overflow"]) return 24.0 + textWidth;
    return 10.0 + 18.0 + 5.0 + textWidth + 12.0;
}

- (void)applyStyle {
    self.label.text = [self labelText];
    self.label.hidden = self.label.text.length == 0;
    UIColor *tint = UIColor.labelColor;
    self.icon.tintColor = tint;
    self.label.textColor = tint;
    if (self.inTray) {
        self.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.08];
    } else {
        self.backgroundColor = self.chips && !self.row ? [UIColor.labelColor colorWithAlphaComponent:0.10] : UIColor.clearColor;
    }
    // Viền nhạt theo labelColor (tự đổi theo sáng/tối): nền mờ ở trên không đủ để thấy ranh giới nút,
    // nhất là trên nền kính lỏng nhiều màu — viền cho ranh giới rõ dù nền thế nào
    const BOOL filled = self.inTray || (self.chips && !self.row);
    self.layer.borderWidth = filled ? 1.0 : 0.0;
    self.layer.borderColor = filled ? [UIColor.labelColor colorWithAlphaComponent:0.22].CGColor : nil;
    const BOOL pill = !self.inTray && !self.row && self.chips;
    CACornerMask corners = kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner;
    if (pill && self.joinedRight) corners = kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner;
    if (pill && self.joinedLeft) corners = kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner;
    self.layer.maskedCorners = corners;
    self.separator.hidden = !(pill && self.joinedLeft);
    self.separator.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.25];
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self applyStyle];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    const CGRect bounds = self.bounds;
    const CGFloat height = CGRectGetHeight(bounds);
    // "⋯ Button" already starts with the glyph.
    const BOOL glyphInTitle = [self.name isEqualToString:@"Overflow"] && !self.label.hidden;
    self.icon.hidden = glyphInTitle;
    if (glyphInTitle) {
        self.label.frame = CGRectMake(12.0, 0.0, CGRectGetWidth(bounds) - 24.0, height);
    } else if (self.label.hidden) {
        self.icon.frame = bounds;
    } else {
        self.icon.frame = CGRectMake(10.0, 0.0, 18.0, height);
        self.label.frame = CGRectMake(33.0, 0.0, CGRectGetWidth(bounds) - 33.0 - 8.0, height);
    }
    self.separator.frame = CGRectMake(0.0, 7.0, 1.0, height - 14.0);
}

@end

#pragma mark - Editor

@interface AABActionBarLayoutView ()
@property(nonatomic, assign) BOOL chips;
@property(nonatomic, assign) BOOL saving;
@property(nonatomic, strong) UILabel *hintLabel;
@property(nonatomic, strong) UIView *pageView;
@property(nonatomic, strong) NSMutableArray<UIView *> *marks;
@property(nonatomic, strong) UIView *avatar;
@property(nonatomic, strong) UILabel *subscribe;
@property(nonatomic, strong) UIView *channelName;
@property(nonatomic, strong) UIView *titleBar;
@property(nonatomic, strong) UIView *metaBar;
@property(nonatomic, strong) UIView *menuBox;
@property(nonatomic, strong) UIView *trayView;
@property(nonatomic, strong) UILabel *trayLabel;
@property(nonatomic, strong) UILabel *trayEmptyLabel;
@property(nonatomic, strong) UIButton *resetButton;
@property(nonatomic, strong) NSMutableDictionary<NSString *, AABBarChip *> *chipViews;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *zones;
@property(nonatomic, strong) AABBarChip *dragging;
@property(nonatomic, assign) CGPoint dragOffset;
@property(nonatomic, copy) NSString *targetZone;
@property(nonatomic, assign) NSUInteger targetIndex;
@property(nonatomic, strong) UISelectionFeedbackGenerator *selectionFeedback;
@end

@implementation AABActionBarLayoutView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) return nil;
    self.chips = AABBarUsesChips();
    self.selectionFeedback = [UISelectionFeedbackGenerator new];

    self.hintLabel = [UILabel new];
    self.hintLabel.numberOfLines = 0;
    self.hintLabel.textAlignment = NSTextAlignmentCenter;
    self.hintLabel.hidden = YES;   // chú thích gom về cuối trang
    [self addSubview:self.hintLabel];

    self.pageView = [UIView new];
    self.pageView.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.14];
    self.pageView.layer.cornerRadius = 14.0;
    self.pageView.layer.cornerCurve = kCACornerCurveContinuous;
    self.pageView.layer.borderWidth = 1.0;
    self.pageView.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.3].CGColor;
    self.pageView.clipsToBounds = YES;
    [self addSubview:self.pageView];
    [self buildPageMock];

    self.trayView = [UIView new];
    self.trayView.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.14];
    self.trayView.layer.cornerRadius = 14.0;
    self.trayView.layer.cornerCurve = kCACornerCurveContinuous;
    self.trayView.layer.borderWidth = 1.0;
    self.trayView.layer.borderColor = [self trayBorderColor].CGColor;
    [self addSubview:self.trayView];
    self.trayLabel = [UILabel new];
    self.trayLabel.text = AABLocalized(@"Hidden");
    self.trayLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.trayLabel.textColor = [UIColor.systemRedColor colorWithAlphaComponent:0.85];
    self.trayLabel.text = [AABLocalized(@"Hidden") uppercaseString];
    self.trayLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
    [self addSubview:self.trayLabel];   // tiêu đề nằm ngoài khung
    self.trayEmptyLabel = [UILabel new];
    self.trayEmptyLabel.text = AABLocalized(@"Drop a button here to hide it.");
    self.trayEmptyLabel.font = [UIFont systemFontOfSize:14.0];
    self.trayEmptyLabel.textColor = UIColor.tertiaryLabelColor;
    self.trayEmptyLabel.textAlignment = NSTextAlignmentCenter;
    [self.trayView addSubview:self.trayEmptyLabel];
    self.resetButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.resetButton setTitle:AABLocalized(@"Reset") forState:UIControlStateNormal];
    self.resetButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.resetButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    [self.resetButton addTarget:self action:@selector(resetOrder) forControlEvents:UIControlEventTouchUpInside];
    self.resetButton.hidden = YES;   // "Đặt lại" gộp vào nút khôi phục ở đầu bảng

    self.chipViews = [NSMutableDictionary dictionary];
    for (NSDictionary *button in AABBarButtons()) {
        AABBarChip *chip = [[AABBarChip alloc] initWithButton:button];
        chip.chips = self.chips;
        UILongPressGestureRecognizer *press =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleDrag:)];
        press.minimumPressDuration = 0.15;
        press.allowableMovement = CGFLOAT_MAX;
        [chip addGestureRecognizer:press];
        self.chipViews[chip.name] = chip;
        [self addSubview:chip];
    }
    [self setHint:nil];
    [self loadModel];
    // the Remove toggles on the same page hide buttons too
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged)
                                               name:AABPreferencesDidChangeNotification object:nil];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)preferencesChanged {
    if (self.dragging != nil || self.saving) return;
    NSDictionary *before = [self.zones copy];
    const CGFloat height = [self heightForWidth:CGRectGetWidth(self.bounds)];
    [self loadModel];
    if ([before isEqualToDictionary:self.zones]) return;
    [self animateToModel];
    if (self.heightHandler != nil && [self heightForWidth:CGRectGetWidth(self.bounds)] != height) {
        self.heightHandler();
    }
}

#pragma mark - Model

- (void)loadModel {
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    id stored = AABPreferenceObject(AABActionOrderKey);
    for (id name in [stored isKindOfClass:NSArray.class] ? stored : @[]) {
        if ([AABBarDefaultOrder() containsObject:name] && ![order containsObject:name]) [order addObject:name];
    }
    for (NSString *name in AABBarDefaultOrder()) {
        if (![order containsObject:name]) [order addObject:name];
    }
    // Clip, Remix, Thanks and Hype only show on some videos: offer them once
    // YouTube has sent one (or if they were hidden before).
    NSArray *seen = [NSUserDefaults.standardUserDefaults objectForKey:@"AAB.State.ActionBarSeen"];
    if (![seen isKindOfClass:NSArray.class]) seen = @[];
    NSArray *occasional = @[@"Clip", @"Remix", @"Thanks", @"Hype"];
    NSMutableArray *bar = [NSMutableArray array];
    NSMutableArray *hidden = [NSMutableArray array];
    // The chip bar has no ⋯ button.
    if (self.chips) [order removeObject:@"Overflow"];
    for (NSString *name in [order copy]) {
        if ([occasional containsObject:name] && ![seen containsObject:name] &&
            !AABFeatureEnabled(AABBarHiddenKey(name))) {
            [order removeObject:name];
        }
    }
    for (NSString *name in order) {
        [AABFeatureEnabled(AABBarHiddenKey(name)) ? hidden : bar addObject:name];
    }
    // The iPhone bar always ends with ⋯.
    if (!self.chips && [bar containsObject:@"Overflow"]) {
        [bar removeObject:@"Overflow"];
        [bar addObject:@"Overflow"];
    }
    self.zones = [@{AABBarZone: bar, AABTrayZone: hidden} mutableCopy];
    [self keepPillTogether:bar];
}

// The chips put like and dislike in one pill, where the first of them is.
- (void)keepPillTogether:(NSMutableArray<NSString *> *)bar {
    if (!self.chips) return;
    NSUInteger like = [bar indexOfObject:@"Like"], dislike = [bar indexOfObject:@"Dislike"];
    if (like == NSNotFound || dislike == NSNotFound || dislike == like + 1) return;
    const NSUInteger first = MIN(like, dislike);
    [bar removeObject:@"Like"];
    [bar removeObject:@"Dislike"];
    [bar insertObject:@"Dislike" atIndex:MIN(first, bar.count)];
    [bar insertObject:@"Like" atIndex:MIN(first, bar.count)];
}

#pragma mark - Page mock

- (UIView *)markWithAlpha:(CGFloat)alpha radius:(CGFloat)radius {
    UIView *mark = [UIView new];
    mark.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:alpha * 0.6];
    mark.layer.cornerRadius = radius;
    mark.userInteractionEnabled = NO;
    [self.pageView addSubview:mark];
    return mark;
}

// Stand-ins for the title, the channel and Subscribe around the bar.
- (void)buildPageMock {
    self.titleBar = [self markWithAlpha:0.2 radius:5.0];
    self.metaBar = [self markWithAlpha:0.1 radius:4.0];
    UIColor *accent = UIColor.systemOrangeColor;
    self.avatar = [UIView new];
    self.avatar.backgroundColor = [accent colorWithAlphaComponent:0.22];
    self.avatar.layer.cornerRadius = 14.0;
    self.avatar.layer.borderWidth = 1.5;
    self.avatar.layer.borderColor = [accent colorWithAlphaComponent:0.7].CGColor;
    self.avatar.userInteractionEnabled = NO;
    UIImageView *face = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"person.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold]]];
    face.tintColor = accent;
    face.contentMode = UIViewContentModeCenter;
    face.frame = CGRectMake(0, 0, 28.0, 28.0);
    [self.avatar addSubview:face];
    [self.pageView addSubview:self.avatar];
    UILabel *name = [UILabel new];
    name.text = AutoACTranslateString(@"Tên kênh") ?: @"Tên kênh";
    name.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    name.textColor = UIColor.labelColor;
    name.userInteractionEnabled = NO;
    self.channelName = name;
    [self.pageView addSubview:name];
    self.subscribe = [UILabel new];
    self.subscribe.text = AABLocalized(@"Subscribe");
    self.subscribe.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.subscribe.textAlignment = NSTextAlignmentCenter;
    self.subscribe.textColor = UIColor.systemBackgroundColor;
    self.subscribe.backgroundColor = UIColor.labelColor;   // đen/trắng như YouTube
    self.subscribe.layer.cornerRadius = 14.0;
    self.subscribe.layer.masksToBounds = YES;
    [self.pageView addSubview:self.subscribe];
    // YouTube's ⋯ sheet, holding what doesn't fit in the iPhone bar.
    self.menuBox = [UIView new];
    self.menuBox.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.07];
    self.menuBox.layer.cornerRadius = 12.0;
    self.menuBox.layer.cornerCurve = kCACornerCurveContinuous;
    self.menuBox.userInteractionEnabled = NO;
    [self.pageView addSubview:self.menuBox];
}

- (CGFloat)subscribeWidth {
    return ceil([self.subscribe.text sizeWithAttributes:@{NSFontAttributeName: self.subscribe.font}].width) + 28.0;
}

// The channel row's middle.
- (CGFloat)channelY {
    return 30.0;
}

// Where the bar's buttons start: beside Subscribe on the iPhone row, or on
// their own line under the channel with the chips.
- (CGFloat)barTop {
    return self.chips ? [self channelY] + 14.0 + 14.0 : [self channelY] - AABBarChipHeight * 0.5;
}

- (CGFloat)firstLineStart {
    return self.chips ? 14.0 : 14.0 + 28.0 + 8.0 + [self subscribeWidth] + 10.0;
}

- (void)layoutPageMock {
    const CGFloat width = CGRectGetWidth(self.pageView.bounds);
    const CGFloat y = [self channelY];
    self.titleBar.hidden = YES; self.metaBar.hidden = YES;   // bỏ thanh giả tiêu đề cho gọn
    self.avatar.frame = CGRectMake(14.0, y - 14.0, 28.0, 28.0);
    const CGFloat subscribeWidth = [self subscribeWidth];
    if (self.chips) {
        self.channelName.hidden = NO;
        self.channelName.frame = CGRectMake(50.0, y - 9.0, MIN(110.0, width * 0.3), 18.0);
        self.subscribe.frame = CGRectMake(width - 14.0 - subscribeWidth, y - 14.0, subscribeWidth, 28.0);
    } else {
        self.channelName.hidden = YES;
        self.subscribe.frame = CGRectMake(50.0, y - 14.0, subscribeWidth, 28.0);
    }
}

#pragma mark - Layout

- (void)setHint:(NSString *)title {
    self.hintLabel.text = title ?: AABLocalized(@"Hold any button and drag it where you want it. Drag it off the bar to hide it.");
    self.hintLabel.font = title != nil ? [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold]
                                       : [UIFont systemFontOfSize:14.0];
    self.hintLabel.textColor = title != nil ? UIColor.labelColor : UIColor.secondaryLabelColor;
}

- (CGFloat)panelWidthForWidth:(CGFloat)width {
    return width;   // rộng bằng các khung khác trong bảng
}

- (NSArray<NSString *> *)idsForZone:(NSString *)zone withDrag:(BOOL)withDrag {
    NSMutableArray *ids = [NSMutableArray arrayWithArray:self.zones[zone] ?: @[]];
    if (withDrag && self.dragging != nil && [self.targetZone isEqualToString:zone]) {
        [ids insertObject:self.dragging.name atIndex:MIN(self.targetIndex, ids.count)];
    }
    return ids;
}

// The bar wraps like a flow: the first line beside Subscribe (iPhone) and
// the rest under it. Like and dislike sit flush as one pill with the chips.
// How many buttons the iPhone bar shows before ⋯, like YouTube's on a phone.
static const NSUInteger AABFixedBarSlots = 4;
static const CGFloat AABFixedSlotWidth = 36.0;
static const CGFloat AABMenuRowHeight = 36.0;

// The iPhone bar: the first four next to Subscribe, then ⋯, the rest as
// rows in the ⋯ menu under it.
- (NSArray<NSValue *> *)fixedFrames:(NSArray<NSString *> *)ids width:(CGFloat)width gap:(NSUInteger)gap {
    NSMutableArray<NSString *> *sequence = [NSMutableArray array];
    const BOOL overflow = [ids containsObject:@"Overflow"];
    NSUInteger gapPosition = NSNotFound;
    for (NSUInteger index = 0; index <= ids.count; index++) {
        if (index == gap) {
            gapPosition = sequence.count;
            [sequence addObject:@""];
        }
        if (index < ids.count && ![ids[index] isEqualToString:@"Overflow"]) [sequence addObject:ids[index]];
    }
    const NSUInteger inBar = MIN(AABFixedBarSlots, sequence.count);
    const NSUInteger slots = inBar + (overflow ? 1 : 0);
    const CGFloat barX = width - 14.0 - (CGFloat)slots * AABFixedSlotWidth;
    const CGFloat barY = [self channelY] - AABBarChipHeight * 0.5;
    const CGFloat menuTop = [self channelY] + 14.0 + 14.0 + 8.0;
    NSMutableDictionary<NSString *, NSValue *> *byName = [NSMutableDictionary dictionary];
    for (NSUInteger position = 0; position < sequence.count; position++) {
        if (position == gapPosition) continue;
        CGRect frame;
        if (position < AABFixedBarSlots) {
            frame = CGRectMake(barX + (CGFloat)position * AABFixedSlotWidth + 2.0, barY, AABBarChipHeight,
                               AABBarChipHeight);
        } else {
            frame = CGRectMake(22.0, menuTop + (CGFloat)(position - AABFixedBarSlots) * AABMenuRowHeight,
                               width - 44.0, AABMenuRowHeight);
        }
        byName[sequence[position]] = [NSValue valueWithCGRect:frame];
    }
    if (overflow) {
        byName[@"Overflow"] = [NSValue valueWithCGRect:CGRectMake(barX + (CGFloat)inBar * AABFixedSlotWidth + 2.0, barY,
                                                                  AABBarChipHeight, AABBarChipHeight)];
    }
    NSMutableArray *frames = [NSMutableArray array];
    for (NSString *name in ids) [frames addObject:byName[name] ?: [NSValue valueWithCGRect:CGRectZero]];
    return frames;
}

// The ⋯ menu box around the rows, or empty.
- (CGRect)menuBoxFrameForIds:(NSArray<NSString *> *)ids width:(CGFloat)width {
    NSUInteger rows = 0;
    for (NSString *name in ids) if (![name isEqualToString:@"Overflow"]) rows++;
    rows = rows > AABFixedBarSlots ? rows - AABFixedBarSlots : 0;
    if (self.chips || rows == 0) return CGRectZero;
    const CGFloat top = [self channelY] + 14.0 + 14.0;
    return CGRectMake(14.0, top, width - 28.0, 16.0 + (CGFloat)rows * AABMenuRowHeight);
}

- (NSArray<NSValue *> *)barFrames:(NSArray<NSString *> *)ids width:(CGFloat)width
                              gap:(NSUInteger)gap gapWidth:(CGFloat)gapWidth {
    if (!self.chips) return [self fixedFrames:ids width:width gap:gap];
    const CGFloat spacing = self.chips ? 8.0 : 4.0;
    const CGFloat limit = width - 14.0;
    CGFloat x = [self firstLineStart], y = [self barTop];
    NSMutableArray *frames = [NSMutableArray array];
    for (NSUInteger index = 0; index <= ids.count; index++) {
        if (index == gap) {
            if (x + gapWidth > limit && x > 14.0) { x = 14.0; y += AABBarChipHeight + 8.0; }
            x += gapWidth + spacing;
        }
        if (index == ids.count) break;
        NSString *name = ids[index];
        const CGFloat chipWidth = [self.chipViews[name] chipWidth];
        if (x + chipWidth > limit && x > 14.0) { x = 14.0; y += AABBarChipHeight + 8.0; }
        [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, chipWidth, AABBarChipHeight)]];
        const BOOL flush = self.chips && [name isEqualToString:@"Like"] && index + 1 < ids.count &&
            [ids[index + 1] isEqualToString:@"Dislike"] && gap != index + 1;
        x += chipWidth + (flush ? 0.0 : spacing);
    }
    return frames;
}

- (NSArray<NSValue *> *)trayFrames:(NSArray<NSString *> *)ids width:(CGFloat)width
                               gap:(NSUInteger)gap gapWidth:(CGFloat)gapWidth {
    const CGFloat start = 14.0, limit = width - 14.0;
    CGFloat x = start, y = 12.0;
    NSMutableArray *frames = [NSMutableArray array];
    for (NSUInteger index = 0; index <= ids.count; index++) {
        if (index == gap) {
            if (x + gapWidth > limit) { x = start; y += AABBarChipHeight + 8.0; }
            x += gapWidth + 8.0;
        }
        if (index == ids.count) break;
        const CGFloat chipWidth = [self trayWidthOf:ids[index]];
        if (x + chipWidth > limit) { x = start; y += AABBarChipHeight + 8.0; }
        [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, chipWidth, AABBarChipHeight)]];
        x += chipWidth + 8.0;
    }
    return frames;
}

// A chip's width in the tray, where it shows its name.
- (CGFloat)trayWidthOf:(NSString *)name {
    AABBarChip *chip = self.chipViews[name];
    const CGFloat textWidth = ceil([chip.title sizeWithAttributes:@{NSFontAttributeName: chip.label.font}].width);
    if ([name isEqualToString:@"Overflow"]) return 24.0 + textWidth;
    return 10.0 + 18.0 + 5.0 + textWidth + 12.0;
}

- (CGFloat)bottomOf:(NSArray<NSValue *> *)frames minimum:(CGFloat)minimum {
    CGFloat bottom = minimum;
    for (NSValue *frame in frames) bottom = MAX(bottom, CGRectGetMaxY(frame.CGRectValue));
    return bottom;
}

- (CGFloat)pageHeightForWidth:(CGFloat)width {
    NSArray *ids = [self idsForZone:AABBarZone withDrag:YES];
    NSArray *frames = [self barFrames:ids width:width gap:NSNotFound gapWidth:0.0];
    const CGFloat box = CGRectGetMaxY([self menuBoxFrameForIds:ids width:width]);
    return MAX(box, [self bottomOf:frames minimum:[self barTop] + AABBarChipHeight]) + 16.0;
}

- (CGFloat)trayHeightForWidth:(CGFloat)width {
    NSArray *ids = [self idsForZone:AABTrayZone withDrag:YES];
    NSArray *frames = [self trayFrames:ids width:width gap:NSNotFound gapWidth:0.0];
    return [self bottomOf:frames minimum:12.0 + AABBarChipHeight] + 12.0;
}

- (CGFloat)heightForWidth:(CGFloat)width {
    const CGFloat inner = [self panelWidthForWidth:width];
    return [self pageHeightForWidth:inner] + 16.0 + 22.0 + [self trayHeightForWidth:inner] + 4.0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    const CGFloat width = [self panelWidthForWidth:CGRectGetWidth(self.bounds)];
    const CGFloat left = round((CGRectGetWidth(self.bounds) - width) * 0.5);
    self.hintLabel.frame = CGRectMake(left, 2.0, width, 40.0);
    self.pageView.frame = CGRectMake(left, 0.0, width, [self pageHeightForWidth:width]);
    [self layoutPageMock];
    self.trayLabel.frame = CGRectMake(left + 4.0, CGRectGetMaxY(self.pageView.frame) + 14.0, width - 8.0, 14.0);
    self.trayView.frame = CGRectMake(left, CGRectGetMaxY(self.pageView.frame) + 16.0 + 22.0, width,
                                     [self trayHeightForWidth:width]);
    self.trayEmptyLabel.frame = CGRectMake(16.0, 12.0, width - 32.0, AABBarChipHeight);
    if (self.dragging == nil) [self layoutChipsAnimated:NO];
}

// Frames in this view's coordinates, with room left for the dragged chip
// when it's headed into the zone.
- (NSArray<NSValue *> *)framesForZone:(NSString *)zone withGap:(BOOL)withGap {
    const BOOL target = withGap && self.dragging != nil && [zone isEqualToString:self.targetZone];
    const NSUInteger gap = target ? self.targetIndex : NSNotFound;
    NSArray *ids = self.zones[zone] ?: @[];
    UIView *panel = [zone isEqualToString:AABBarZone] ? self.pageView : self.trayView;
    const CGFloat width = CGRectGetWidth(panel.bounds);
    NSArray<NSValue *> *local;
    if (panel == self.pageView) {
        local = [self barFrames:ids width:width gap:gap gapWidth:target ? [self.dragging chipWidth] : 0.0];
    } else {
        local = [self trayFrames:ids width:width gap:gap gapWidth:target ? [self trayWidthOf:self.dragging.name] : 0.0];
    }
    NSMutableArray *frames = [NSMutableArray array];
    for (NSValue *frame in local) {
        [frames addObject:[NSValue valueWithCGRect:[panel convertRect:frame.CGRectValue toView:self]]];
    }
    return frames;
}

- (void)updatePillHalves {
    NSArray *bar = self.zones[AABBarZone];
    const NSUInteger like = [bar indexOfObject:@"Like"];
    const BOOL joined = self.chips && like != NSNotFound && like + 1 < bar.count &&
        [bar[like + 1] isEqualToString:@"Dislike"] &&
        !(self.dragging != nil && [self.targetZone isEqualToString:AABBarZone] && self.targetIndex == like + 1);
    AABBarChip *likeChip = self.chipViews[@"Like"], *dislikeChip = self.chipViews[@"Dislike"];
    const BOOL likeJoined = joined && likeChip != self.dragging && dislikeChip != self.dragging;
    if (likeChip.joinedRight != likeJoined || dislikeChip.joinedLeft != likeJoined) {
        likeChip.joinedRight = likeJoined;
        dislikeChip.joinedLeft = likeJoined;
        [likeChip applyStyle];
        [dislikeChip applyStyle];
    }
}

- (void)layoutChipsAnimated:(BOOL)animated {
    [self updatePillHalves];
    // Buttons this device hasn't had (Clip, Thanks, ...) aren't in any zone.
    for (AABBarChip *chip in self.chipViews.allValues) {
        BOOL listed = chip == self.dragging;
        for (NSString *zone in self.zones) listed = listed || [self.zones[zone] containsObject:chip.name];
        chip.hidden = !listed;
    }
    void (^apply)(void) = ^{
        for (NSString *zone in @[AABBarZone, AABTrayZone]) {
            NSArray<NSValue *> *frames = [self framesForZone:zone withGap:YES];
            NSArray<NSString *> *ids = self.zones[zone];
            for (NSUInteger index = 0; index < ids.count && index < frames.count; index++) {
                AABBarChip *chip = self.chipViews[ids[index]];
                if (chip == self.dragging) continue;
                const BOOL tray = [zone isEqualToString:AABTrayZone];
                const BOOL row = !self.chips && !tray && frames[index].CGRectValue.size.width > 60.0;
                if (chip.inTray != tray || chip.row != row) {
                    chip.inTray = tray;
                    chip.row = row;
                    [chip applyStyle];
                }
                chip.bounds = (CGRect){CGPointZero, frames[index].CGRectValue.size};
                chip.center = CGPointMake(CGRectGetMidX(frames[index].CGRectValue),
                                          CGRectGetMidY(frames[index].CGRectValue));
                [chip layoutIfNeeded];
            }
        }
        NSArray *barIds = [self idsForZone:AABBarZone withDrag:YES];
        const CGRect box = [self menuBoxFrameForIds:barIds width:CGRectGetWidth(self.pageView.bounds)];
        self.menuBox.alpha = CGRectIsEmpty(box) ? 0.0 : 1.0;
        if (!CGRectIsEmpty(box)) self.menuBox.frame = box;
        self.trayEmptyLabel.alpha = [self.zones[AABTrayZone] count] == 0 &&
            ![self.targetZone isEqualToString:AABTrayZone] ? 1.0 : 0.0;
    };
    if (!animated) {
        apply();
        return;
    }
    [UIView animateWithDuration:0.38 delay:0.0 usingSpringWithDamping:0.78 initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:apply completion:nil];
}

#pragma mark - Dragging

- (UIColor *)trayBorderColor {
    // Trắng cố định biến mất trên nền sáng: đổi sang labelColor để tự thích ứng sáng/tối
    return [UIColor.labelColor colorWithAlphaComponent:0.3];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (self.dragging == nil) self.trayView.layer.borderColor = [self trayBorderColor].CGColor;
    self.pageView.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.3].CGColor;
}

- (UIScrollView *)enclosingScrollView {
    for (UIView *view = self.superview; view != nil; view = view.superview) {
        if ([view isKindOfClass:UIScrollView.class]) return (UIScrollView *)view;
    }
    return nil;
}

- (NSString *)zoneAtPoint:(CGPoint)point {
    return CGRectContainsPoint(CGRectInset(self.pageView.frame, -20.0, -12.0), point) ? AABBarZone : AABTrayZone;
}

- (NSUInteger)indexInZone:(NSString *)zone atPoint:(CGPoint)point {
    // iPhone menu: the first four sit in the bar, the rest are full-width
    // rows. Work out the slot straight from the geometry (x for the bar,
    // y for the rows) instead of comparing against the shifting frames.
    if (!self.chips && [zone isEqualToString:AABBarZone]) {
        const CGPoint local = [self.pageView convertPoint:point fromView:self];
        NSUInteger others = 0;
        for (NSString *name in self.zones[AABBarZone]) if (![name isEqualToString:@"Overflow"]) others++;
        const BOOL overflow = [self.zones[AABBarZone] containsObject:@"Overflow"] ||
            [self.dragging.name isEqualToString:@"Overflow"];
        const NSUInteger total = others + ([self.dragging.name isEqualToString:@"Overflow"] ? 0 : 1);
        const NSUInteger inBar = MIN(AABFixedBarSlots, total);
        const CGFloat width = CGRectGetWidth(self.pageView.bounds);
        const CGFloat barX = width - 14.0 - (CGFloat)(inBar + (overflow ? 1 : 0)) * AABFixedSlotWidth;
        const CGFloat rowsEdge = [self channelY] + AABBarChipHeight * 0.5 + 10.0;
        const CGFloat menuTop = [self channelY] + 36.0;
        NSInteger position;
        if (total <= AABFixedBarSlots || local.y < rowsEdge) {
            position = (NSInteger)ceil((local.x - barX - AABFixedSlotWidth * 0.5) / AABFixedSlotWidth);
            position = MAX(0, MIN(position, (NSInteger)MIN(inBar, others)));
        } else {
            NSInteger row = (NSInteger)ceil((local.y - menuTop - AABMenuRowHeight * 0.5) / AABMenuRowHeight);
            position = (NSInteger)AABFixedBarSlots + MAX(0, row);
            position = MIN(position, (NSInteger)others);
            position = MAX(position, (NSInteger)MIN(AABFixedBarSlots, others));
        }
        return (NSUInteger)position;
    }
    NSUInteger index = 0;
    for (NSValue *value in [self framesForZone:zone withGap:NO]) {
        const CGRect frame = value.CGRectValue;
        const BOOL sameLine = point.y < CGRectGetMaxY(frame) + 4.0;
        if (point.y > CGRectGetMaxY(frame) + 4.0 || (sameLine && point.y > CGRectGetMinY(frame) - 4.0 &&
                                                       point.x > CGRectGetMidX(frame))) {
            index++;
        }
    }
    return index;
}

// With the chips nothing goes between like and dislike.
- (NSUInteger)clampIndex:(NSUInteger)index zone:(NSString *)zone {
    NSArray *ids = self.zones[zone];
    index = MIN(index, ids.count);
    if (!self.chips && [zone isEqualToString:AABBarZone]) {
        if ([self.dragging.name isEqualToString:@"Overflow"]) return ids.count;
        const NSUInteger overflow = [ids indexOfObject:@"Overflow"];
        return overflow == NSNotFound ? index : MIN(index, overflow);
    }
    if (!self.chips || ![zone isEqualToString:AABBarZone]) return index;
    const NSUInteger like = [ids indexOfObject:@"Like"];
    if (like != NSNotFound && like + 1 < ids.count && [ids[like + 1] isEqualToString:@"Dislike"] &&
        index == like + 1) {
        return [self.dragging.name isEqualToString:@"Dislike"] ? index : like + 2;
    }
    return index;
}

- (void)updateZoneBorders {
    const BOOL tray = self.dragging != nil && [self.targetZone isEqualToString:AABTrayZone];
    const BOOL bar = self.dragging != nil && [self.targetZone isEqualToString:AABBarZone];
    self.trayView.layer.borderColor = (tray ? UIColor.systemOrangeColor : [self trayBorderColor]).CGColor;
    self.pageView.layer.borderColor = (bar ? UIColor.systemOrangeColor : [UIColor colorWithWhite:1.0 alpha:0.35]).CGColor;
}

- (void)handleDrag:(UILongPressGestureRecognizer *)recognizer {
    AABBarChip *chip = (AABBarChip *)recognizer.view;
    const CGPoint point = [recognizer locationInView:self];
    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan: {
            self.dragging = chip;
            for (NSString *zone in self.zones) {
                const NSUInteger index = [self.zones[zone] indexOfObject:chip.name];
                if (index == NSNotFound) continue;
                [self.zones[zone] removeObjectAtIndex:index];
                self.targetZone = zone;
                self.targetIndex = index;
            }
            chip.joinedLeft = NO;
            chip.joinedRight = NO;
            chip.row = NO;
            [chip applyStyle];
            self.dragOffset = CGPointMake(point.x - chip.center.x, point.y - chip.center.y);
            [self enclosingScrollView].scrollEnabled = NO;
            [self bringSubviewToFront:chip];
            chip.layer.shadowColor = UIColor.blackColor.CGColor;
            chip.layer.shadowOpacity = 0.35;
            chip.layer.shadowRadius = 10.0;
            chip.layer.shadowOffset = CGSizeMake(0.0, 6.0);
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            [self.selectionFeedback prepare];
            [self setHint:chip.title];
            [UIView animateWithDuration:0.25 delay:0.0 usingSpringWithDamping:0.7 initialSpringVelocity:0.0
                                options:UIViewAnimationOptionAllowUserInteraction animations:^{
                chip.transform = CGAffineTransformMakeScale(1.2, 1.2);
                [self updateZoneBorders];
            } completion:nil];
            [self layoutChipsAnimated:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            chip.center = CGPointMake(point.x - self.dragOffset.x, point.y - self.dragOffset.y);
            NSString *zone = [self zoneAtPoint:point];
            const NSUInteger index = [self clampIndex:[self indexInZone:zone atPoint:point] zone:zone];
            if (![zone isEqualToString:self.targetZone] || index != self.targetIndex) {
                const BOOL zoneChanged = ![zone isEqualToString:self.targetZone];
                self.targetZone = zone;
                self.targetIndex = index;
                if (zoneChanged) {
                    chip.inTray = [zone isEqualToString:AABTrayZone];
                    [chip applyStyle];
                    const CGSize size = CGSizeMake(chip.inTray ? [self trayWidthOf:chip.name] : [chip chipWidth],
                                                   AABBarChipHeight);
                    [UIView animateWithDuration:0.2 animations:^{
                        chip.bounds = (CGRect){CGPointZero, size};
                        [chip layoutIfNeeded];
                    }];
                }
                [self.selectionFeedback selectionChanged];
                [self.selectionFeedback prepare];
                [UIView animateWithDuration:0.2 animations:^{ [self updateZoneBorders]; }];
                [self layoutChipsAnimated:YES];
                if (self.heightHandler != nil) self.heightHandler();
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            NSString *dropped = self.targetZone ?: AABBarZone;
            NSMutableArray *ids = self.zones[dropped];
            [ids insertObject:chip.name atIndex:MIN(self.targetIndex, ids.count)];
            // Moving one half of the pill brings the other along.
            if ([dropped isEqualToString:AABBarZone] && self.chips &&
                ([chip.name isEqualToString:@"Like"] || [chip.name isEqualToString:@"Dislike"])) {
                NSString *partner = [chip.name isEqualToString:@"Like"] ? @"Dislike" : @"Like";
                const NSUInteger at = [ids indexOfObject:partner];
                if (at != NSNotFound) {
                    [ids removeObjectAtIndex:at];
                    NSUInteger mine = [ids indexOfObject:chip.name];
                    [ids insertObject:partner atIndex:[partner isEqualToString:@"Dislike"] ? mine + 1 : mine];
                }
            }
            self.dragging = nil;
            self.targetZone = nil;
            [self enclosingScrollView].scrollEnabled = YES;
            [self setHint:nil];
            [self save];
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
            [self setNeedsLayout];
            [UIView animateWithDuration:0.42 delay:0.0 usingSpringWithDamping:0.72 initialSpringVelocity:0.0
                                options:UIViewAnimationOptionBeginFromCurrentState animations:^{
                chip.transform = CGAffineTransformIdentity;
                chip.layer.shadowOpacity = 0.0;
                [self updateZoneBorders];
                [self layoutIfNeeded];
                [self layoutChipsAnimated:NO];
            } completion:nil];
            if (self.heightHandler != nil) self.heightHandler();
            break;
        }
        default:
            break;
    }
}

#pragma mark - Saving

- (void)save {
    self.saving = YES;
    NSMutableArray *order = [NSMutableArray arrayWithArray:self.zones[AABBarZone]];
    [order addObjectsFromArray:self.zones[AABTrayZone]];
    NSArray *hidden = self.zones[AABTrayZone];
    for (NSString *name in AABBarDefaultOrder()) {
        const BOOL hide = [hidden containsObject:name];
        if (AABFeatureEnabled(AABBarHiddenKey(name)) != hide) AABSetPreference(AABBarHiddenKey(name), hide);
    }
    // Only the shown ones' order matters; the default order saves as none.
    NSArray *shown = self.zones[AABBarZone];
    NSMutableArray *defaultShown = [NSMutableArray array];
    for (NSString *name in AABBarDefaultOrder()) {
        if ([shown containsObject:name]) [defaultShown addObject:name];
    }
    AABSetPreferenceObject(AABActionOrderKey, [shown isEqualToArray:defaultShown] ? nil : order);
    self.saving = NO;
    if (self.changeHandler != nil) self.changeHandler();
}

- (void)animateToModel {
    [self setNeedsLayout];
    [UIView animateWithDuration:0.42 delay:0.0 usingSpringWithDamping:0.78 initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        [self layoutIfNeeded];
        [self layoutChipsAnimated:NO];
    } completion:nil];
}

// Back to YouTube's order; what's hidden stays hidden.
- (void)resetOrder {
    self.saving = YES;
    AABSetPreferenceObject(AABActionOrderKey, nil);
    for (NSString *name in AABBarDefaultOrder()) AABSetPreference(AABBarHiddenKey(name), NO);   // khôi phục cả nút đang ẩn
    self.saving = NO;
    [self loadModel];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self animateToModel];
    if (self.changeHandler != nil) self.changeHandler();
    if (self.heightHandler != nil) self.heightHandler();
}

@end

#pragma mark - Fullscreen bar editor

// Một hàng trượt ngang: [nút trên thanh] ⋯ [nút trong menu]. Nút ⋯ là ranh giới; thêm khay "Đã ẩn".
static NSString *const AABFSOrderKey = @"AAB.Preference.Fullscreen.Order";
static NSString *const AABFSMenuKey = @"AAB.Preference.Fullscreen.InMenu";
static NSString *const AABFSBar = @"bar";
static NSString *const AABFSHidden = @"hidden";
static const CGFloat AABFSChipH = 32.0;

static NSArray<NSString *> *AABFSPillDefault(void) {
    return @[@"Like", @"Dislike", @"Comments", @"Save", @"Share", @"Ask", @"LiveChat", @"Overflow"];
}
static NSArray<NSString *> *AABFSMenuOnly(void) { return @[@"Report", @"Remix", @"Thanks"]; }

static NSDictionary<NSString *, NSArray<NSString *> *> *AABFSInfo(void) {
    return @{@"Like": @[@"Thích", @"hand.thumbsup"], @"Dislike": @[@"Không thích", @"hand.thumbsdown"],
             @"Comments": @[@"Bình luận", @"text.bubble"], @"Save": @[@"Lưu", @"bookmark"],
             @"Share": @[@"Chia sẻ", @"arrowshape.turn.up.right"], @"Ask": @[@"Hỏi", @"sparkles"],
             @"LiveChat": @[@"Chat trực tiếp", @"bubble.left.and.bubble.right"], @"Overflow": @[@"Nút ⋯", @"ellipsis"],
             @"More": @[@"Video khác", @"rectangle.stack"], @"Report": @[@"Báo cáo", @"flag"],
             @"Remix": @[@"Remix", @"rectangle.on.rectangle"], @"Thanks": @[@"Cảm ơn", @"heart"]};
}

static BOOL AABFSCanHide(NSString *name) { return ![name isEqualToString:@"Overflow"]; }   // ẩn được mọi nút (trừ ranh giới ⋯)
static BOOL AABFSIsExtra(NSString *name) { return [AABFSMenuOnly() containsObject:name]; }   // Báo cáo / Remix / Cảm ơn: mặc định trong menu, nhưng đặt được lên thanh
static NSString *AABFSHiddenKey(NSString *name) {
    if ([name isEqualToString:@"More"]) return AABMoreVideosKey;
    return [NSString stringWithFormat:@"AAB.Preference.Fullscreen.%@Hidden", name];
}

@interface AABFSChip : UIView
@property(nonatomic, copy) NSString *name;
@property(nonatomic, strong) UIImageView *icon;
@property(nonatomic, strong) UILabel *label;
- (instancetype)initWithName:(NSString *)name mode:(NSInteger)mode;
- (CGFloat)chipWidth;
- (void)applyStyle:(NSInteger)kind;   // 0 trên thanh, 1 trong menu, 2 ẩn, 3 ranh giới ⋯
@end

@implementation AABFSChip
- (instancetype)initWithName:(NSString *)name mode:(NSInteger)mode {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.name = name;
    NSArray *info = AABFSInfo()[name];
    if (mode == 1) {
        for (NSDictionary *b in AABBarButtons()) {
            if ([b[@"name"] isEqualToString:name]) { info = @[AABLocalized(b[@"title"]), b[@"symbol"]]; break; }
        }
    }
    if (!info) info = @[name, @"questionmark"];
    self.layer.cornerRadius = AABFSChipH * 0.5;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    UIImage *image = [[UIImage systemImageNamed:info[1]] imageByApplyingSymbolConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightMedium]];
    self.icon = [[UIImageView alloc] initWithImage:[image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    self.icon.contentMode = UIViewContentModeCenter;
    [self addSubview:self.icon];
    self.label = [UILabel new];
    self.label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.label.text = AutoACTranslateString(info[0]) ?: info[0];
    [self addSubview:self.label];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = self.label.text;
    return self;
}
- (CGFloat)chipWidth {
    if ([self.name isEqualToString:@"Overflow"]) return 44;   // chỉ biểu tượng ⋯
    CGFloat w = ceil([self.label.text sizeWithAttributes:@{NSFontAttributeName: self.label.font}].width);
    return 10 + 18 + 5 + w + 12;
}
- (void)applyStyle:(NSInteger)kind {
    UIColor *teal = UIColor.systemIndigoColor;   // Thanh tương tác = chàm
    if (kind == 0) {
        self.backgroundColor = [teal colorWithAlphaComponent:0.18];
        self.icon.tintColor = teal; self.label.textColor = UIColor.labelColor;
    } else if (kind == 1) {
        self.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.22];
        self.icon.tintColor = UIColor.labelColor; self.label.textColor = UIColor.labelColor;
    } else if (kind == 2) {
        self.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.12];
        self.icon.tintColor = UIColor.tertiaryLabelColor; self.label.textColor = UIColor.secondaryLabelColor;
    } else {
        self.backgroundColor = [teal colorWithAlphaComponent:0.32];
        self.icon.tintColor = UIColor.labelColor; self.label.textColor = UIColor.labelColor;
    }
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.22].CGColor;
    BOOL only = [self.name isEqualToString:@"Overflow"];
    self.label.hidden = only;
    [self setNeedsLayout];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    self.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.22].CGColor;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.label.hidden) { self.icon.frame = self.bounds; return; }
    self.icon.frame = CGRectMake(10, 0, 18, self.bounds.size.height);
    self.label.frame = CGRectMake(33, 0, MAX(0, self.bounds.size.width - 33 - 8), self.bounds.size.height);
}
@end

@interface AABFullscreenLayoutView ()
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *zones;
@property(nonatomic, strong) NSMutableDictionary<NSString *, AABFSChip *> *chipViews;
@property(nonatomic, strong) UIView *barCard, *hiddenCard;
@property(nonatomic, strong) UIScrollView *barScroll;
@property(nonatomic, strong) UILabel *barTitle, *hiddenTitle, *hiddenEmpty;
@property(nonatomic, strong) AABFSChip *dragging;
@property(nonatomic, copy) NSString *dragFromZone;
@property(nonatomic, assign) NSUInteger dragFromIndex;
@property(nonatomic, copy) NSString *targetZone;
@property(nonatomic, assign) NSUInteger targetIndex;
@property(nonatomic, assign) CGPoint dragOffset, lastPoint;
@property(nonatomic, strong) CADisplayLink *link;
@property(nonatomic, assign) BOOL saving;
@end

@implementation AABFullscreenLayoutView

- (NSInteger)mode { return 0; }

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    UIColor *glass = [UIColor colorWithWhite:0.5 alpha:0.14];
    self.barCard = [UIView new];
    self.barCard.backgroundColor = glass;
    self.barCard.layer.cornerRadius = 18;
    self.barCard.layer.cornerCurve = kCACornerCurveContinuous;
    self.barCard.layer.borderWidth = 1.0;
    self.barCard.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.3].CGColor;
    [self addSubview:self.barCard];
    self.barTitle = [UILabel new];
    self.barTitle.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    self.barTitle.textColor = UIColor.secondaryLabelColor;
    self.barTitle.adjustsFontSizeToFitWidth = YES;
    self.barTitle.minimumScaleFactor = 0.75;
    self.barTitle.hidden = YES;   // chú thích gom về một dòng ở cuối trang
    [self.barCard addSubview:self.barTitle];
    self.barScroll = [UIScrollView new];
    self.barScroll.showsHorizontalScrollIndicator = NO;
    self.barScroll.alwaysBounceHorizontal = YES;
    self.barScroll.delaysContentTouches = NO;
    self.barScroll.clipsToBounds = YES;
    [self.barCard addSubview:self.barScroll];

    self.hiddenCard = [UIView new];
    self.hiddenCard.backgroundColor = glass;
    self.hiddenCard.layer.cornerRadius = 18;
    self.hiddenCard.layer.cornerCurve = kCACornerCurveContinuous;
    self.hiddenCard.layer.borderWidth = 1.0;
    self.hiddenCard.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.3].CGColor;
    [self addSubview:self.hiddenCard];
    self.hiddenTitle = [UILabel new];
    self.hiddenTitle.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    self.hiddenTitle.textColor = [UIColor.systemRedColor colorWithAlphaComponent:0.85];   // Đang ẩn = đỏ nhạt
    self.hiddenTitle.text = [(AutoACTranslateString(@"Đang ẩn") ?: @"") uppercaseString];
    [self addSubview:self.hiddenTitle];   // tiêu đề nằm ngoài khung
    self.hiddenEmpty = [UILabel new];
    self.hiddenEmpty.font = [UIFont systemFontOfSize:13];
    self.hiddenEmpty.textColor = UIColor.tertiaryLabelColor;
    self.hiddenEmpty.textAlignment = NSTextAlignmentCenter;
    self.hiddenEmpty.text = AutoACTranslateString(@"Thả nút vào đây") ?: @"";
    [self.hiddenCard addSubview:self.hiddenEmpty];

    self.chipViews = [NSMutableDictionary dictionary];
    NSMutableArray *all = [NSMutableArray arrayWithArray:AABFSPillDefault()];
    [all addObject:@"More"];
    [all addObjectsFromArray:AABFSMenuOnly()];
    if ([self mode] == 1) all = [AABBarDefaultOrder() mutableCopy];
    for (NSString *name in all) {
        AABFSChip *chip = [[AABFSChip alloc] initWithName:name mode:[self mode]];
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleDrag:)];
        press.minimumPressDuration = 0.15;
        press.allowableMovement = CGFLOAT_MAX;
        [chip addGestureRecognizer:press];
        self.chipViews[name] = chip;
    }
    [self loadModel];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(prefsChanged)
                                               name:AABPreferencesDidChangeNotification object:nil];
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [self.link invalidate]; }

- (void)prefsChanged {
    if (self.dragging || self.saving) return;
    NSDictionary *before = [self.zones copy];
    [self loadModel];
    if ([before isEqualToDictionary:self.zones]) return;
    [self setNeedsLayout];
    if (self.heightHandler) self.heightHandler();
}

#pragma mark Model

// Menu dưới video: bar = [nút…] với ⋯ sau 4 nút đầu (iPhone); ẩn = khay.
- (void)loadModelAction {
    NSMutableArray *order = [NSMutableArray array];
    id stored = AABPreferenceObject(AABActionOrderKey);
    for (id n in [stored isKindOfClass:NSArray.class] ? stored : @[]) {
        if ([AABBarDefaultOrder() containsObject:n] && ![order containsObject:n]) [order addObject:n];
    }
    for (NSString *n in AABBarDefaultOrder()) if (![order containsObject:n]) [order addObject:n];
    NSArray *seen = [NSUserDefaults.standardUserDefaults objectForKey:@"AAB.State.ActionBarSeen"];
    if (![seen isKindOfClass:NSArray.class]) seen = @[];
    NSArray *occasional = @[@"Clip", @"Remix", @"Thanks", @"Hype"];
    NSMutableArray *bar = [NSMutableArray array], *hidden = [NSMutableArray array];
    for (NSString *n in order) {
        if ([n isEqualToString:@"Overflow"]) continue;
        BOOL hide = AABFeatureEnabled(AABBarHiddenKey(n));
        if ([occasional containsObject:n] && ![seen containsObject:n] && !hide) continue;
        [hide ? hidden : bar addObject:n];
    }
    self.zones = [@{AABFSBar: bar, AABFSHidden: hidden} mutableCopy];
    [self normalizeBar];
}

- (void)saveAction {
    self.saving = YES;
    [self normalizeBar];
    NSMutableArray *shown = [NSMutableArray array];
    for (NSString *n in self.zones[AABFSBar]) if (![n isEqualToString:@"Overflow"]) [shown addObject:n];
    NSMutableArray *order = [shown mutableCopy];
    if (!AABBarUsesChips()) [order addObject:@"Overflow"];
    [order addObjectsFromArray:self.zones[AABFSHidden]];
    for (NSString *n in AABBarDefaultOrder()) {
        if ([n isEqualToString:@"Overflow"]) continue;
        BOOL hide = [self.zones[AABFSHidden] containsObject:n];
        if (AABFeatureEnabled(AABBarHiddenKey(n)) != hide) AABSetPreference(AABBarHiddenKey(n), hide);
    }
    NSMutableArray *defaultShown = [NSMutableArray array];
    for (NSString *n in AABBarDefaultOrder()) if ([shown containsObject:n]) [defaultShown addObject:n];
    AABSetPreferenceObject(AABActionOrderKey, [shown isEqualToArray:defaultShown] ? nil : order);
    self.saving = NO;
    if (self.changeHandler) self.changeHandler();
}

// bar = [trên thanh…, (Video khác), ⋯, trong menu…]
- (void)loadModel {
    if ([self mode] == 1) { [self loadModelAction]; return; }
    NSMutableArray *order = [NSMutableArray array];
    id stored = AABPreferenceObject(AABFSOrderKey);
    NSMutableArray *known = [NSMutableArray arrayWithArray:AABFSPillDefault()];
    [known addObjectsFromArray:AABFSMenuOnly()];
    for (id n in [stored isKindOfClass:NSArray.class] ? stored : @[]) {
        if ([known containsObject:n] && ![order containsObject:n]) [order addObject:n];
    }
    for (NSString *n in AABFSPillDefault()) {
        if ([order containsObject:n]) continue;
        NSUInteger ov = [order indexOfObject:@"Overflow"];
        if (ov != NSNotFound && ![n isEqualToString:@"Overflow"]) [order insertObject:n atIndex:ov]; else [order addObject:n];
    }
    id storedMenu = AABPreferenceObject(AABFSMenuKey);
    NSArray *menuNames = [storedMenu isKindOfClass:NSArray.class] ? storedMenu : @[];
    NSUInteger ovIndex = [order indexOfObject:@"Overflow"];
    NSMutableArray *pill = [NSMutableArray array], *menu = [NSMutableArray array], *hidden = [NSMutableArray array];
    for (NSString *n in order) {
        if ([n isEqualToString:@"Overflow"]) continue;
        BOOL extra = AABFSIsExtra(n);
        if (AABFSCanHide(n) && AABFeatureEnabled(AABFSHiddenKey(n))) [hidden addObject:n];
        else if (extra) { if ([order indexOfObject:n] > ovIndex) [menu addObject:n]; else [pill addObject:n]; }
        else if ([menuNames containsObject:n]) [menu addObject:n];
        else [pill addObject:n];
    }
    for (NSString *n in AABFSMenuOnly()) {
        if ([order containsObject:n]) continue;   // chưa từng sắp xếp: mặc định nằm trong menu ⋯
        if (AABFeatureEnabled(AABFSHiddenKey(n))) [hidden addObject:n]; else [menu addObject:n];
    }
    // chỉ hiện nút mà YouTube thực sự gửi cho thanh toàn màn hình trên máy này (đã ghi nhớ từ các video đã xem)
    id seenStored = [NSUserDefaults.standardUserDefaults objectForKey:@"AAB.State.FullscreenSeen"];
    NSArray *seenNames = [seenStored isKindOfClass:NSArray.class] ? seenStored : @[];
    if (seenNames.count > 0) {
        for (NSMutableArray *zone in @[pill, menu, hidden]) {
            NSIndexSet *gone = [zone indexesOfObjectsPassingTest:^BOOL(NSString *n, NSUInteger i, BOOL *stop) {
                return !AABFSIsExtra(n) && ![seenNames containsObject:n];
            }];
            [zone removeObjectsAtIndexes:gone];
        }
    }
    NSMutableArray *bar = [pill mutableCopy];
    if (AABFeatureEnabled(AABMoreVideosKey)) [hidden addObject:@"More"]; else [bar addObject:@"More"];
    [bar addObject:@"Overflow"];
    [bar addObjectsFromArray:menu];
    self.zones = [@{AABFSBar: bar, AABFSHidden: hidden} mutableCopy];
}

// Giữ quy tắc: Video khác trước ⋯; Báo cáo/Remix/Cảm ơn sau ⋯.
- (void)normalizeBar {
    NSMutableArray *bar = self.zones[AABFSBar];
    if ([self mode] == 1) {   // ⋯ luôn đứng sau 4 nút đầu (không có ở iPad)
        [bar removeObject:@"Overflow"];
        if (!AABBarUsesChips()) [bar insertObject:@"Overflow" atIndex:MIN((NSUInteger)4, bar.count)];
        return;
    }
    NSUInteger ov = [bar indexOfObject:@"Overflow"];
    if (ov == NSNotFound) { [bar addObject:@"Overflow"]; ov = bar.count - 1; }
    if ([bar indexOfObject:@"More"] != NSNotFound && [bar indexOfObject:@"More"] > ov) {
        [bar removeObject:@"More"]; [bar insertObject:@"More" atIndex:[bar indexOfObject:@"Overflow"]];
    }
}

- (void)save {
    if ([self mode] == 1) { [self saveAction]; return; }
    self.saving = YES;
    [self normalizeBar];
    NSArray *bar = self.zones[AABFSBar];
    NSUInteger ov = [bar indexOfObject:@"Overflow"];
    NSMutableArray *order = [NSMutableArray array], *menu = [NSMutableArray array];
    for (NSUInteger i = 0; i < bar.count; i++) {
        NSString *n = bar[i];
        if (![AABFSPillDefault() containsObject:n] && !AABFSIsExtra(n)) continue;
        [order addObject:n];
        if (i > ov && ![n isEqualToString:@"Overflow"] && !AABFSIsExtra(n)) [menu addObject:n];
    }
    for (NSString *n in self.zones[AABFSHidden]) if ([AABFSPillDefault() containsObject:n] || AABFSIsExtra(n)) [order addObject:n];
    for (NSString *n in AABFSPillDefault()) if (![order containsObject:n]) [order addObject:n];
    for (NSString *n in AABFSMenuOnly()) if (![order containsObject:n]) [order addObject:n];
    NSMutableArray *all = [NSMutableArray arrayWithArray:AABFSPillDefault()];
    [all addObjectsFromArray:AABFSMenuOnly()];
    [all addObject:@"More"];
    for (NSString *n in all) {
        if (![n isEqualToString:@"More"] && !AABFSCanHide(n)) continue;
        BOOL hide = [self.zones[AABFSHidden] containsObject:n];
        if (AABFeatureEnabled(AABFSHiddenKey(n)) != hide) AABSetPreference(AABFSHiddenKey(n), hide);
    }
    AABSetPreferenceObject(AABFSMenuKey, menu.count ? menu : nil);
    NSMutableArray *defaultOrder = [NSMutableArray arrayWithArray:AABFSPillDefault()];
    [defaultOrder addObjectsFromArray:AABFSMenuOnly()];
    AABSetPreferenceObject(AABFSOrderKey, [order isEqualToArray:defaultOrder] ? nil : order);
    self.saving = NO;
    if (self.changeHandler) self.changeHandler();
}

- (void)resetOrder {
    self.saving = YES;
    if ([self mode] == 1) {
        AABSetPreferenceObject(AABActionOrderKey, nil);
        for (NSString *n in AABBarDefaultOrder()) {
            if (![n isEqualToString:@"Overflow"] && AABFeatureEnabled(AABBarHiddenKey(n))) AABSetPreference(AABBarHiddenKey(n), NO);
        }
        self.saving = NO;
        [self loadModel];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        [self relayoutAnimated];
        if (self.changeHandler) self.changeHandler();
        if (self.heightHandler) self.heightHandler();
        return;
    }
    AABSetPreferenceObject(AABFSOrderKey, nil);
    AABSetPreferenceObject(AABFSMenuKey, nil);
    NSMutableArray *all = [NSMutableArray arrayWithArray:AABFSPillDefault()];
    [all addObjectsFromArray:AABFSMenuOnly()];
    [all addObject:@"More"];
    for (NSString *n in all) {
        if (![n isEqualToString:@"More"] && !AABFSCanHide(n)) continue;
        if (AABFeatureEnabled(AABFSHiddenKey(n))) AABSetPreference(AABFSHiddenKey(n), NO);
    }
    self.saving = NO;
    [self loadModel];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self relayoutAnimated];
    if (self.changeHandler) self.changeHandler();
    if (self.heightHandler) self.heightHandler();
}

#pragma mark Layout

static const CGFloat AABFSPad = 12.0, AABFSGap = 8.0, AABFSCardGap = 8.0, AABFSTop = 12.0, AABFSTitleH = 22.0;
static const CGFloat AABFSBarCardH = 10.0 + 32.0 + 10.0;

- (NSArray<NSString *> *)idsForZone:(NSString *)zone {
    NSMutableArray *ids = [NSMutableArray arrayWithArray:self.zones[zone] ?: @[]];
    if (self.dragging && [self.targetZone isEqualToString:zone]) [ids insertObject:self.dragging.name atIndex:MIN(self.targetIndex, ids.count)];
    return ids;
}

// Khung các nút trong dải ĐANG ẨN (xuống dòng) → chiều cao thẻ.
- (CGFloat)flowHiddenWidth:(CGFloat)width frames:(NSMutableDictionary<NSString *, NSValue *> *)out {
    NSArray *ids = [self idsForZone:AABFSHidden];
    CGFloat x = AABFSPad, y = AABFSTop, limit = width - AABFSPad;
    for (NSString *n in ids) {
        CGFloat w = MIN([self.chipViews[n] chipWidth], width - 2 * AABFSPad);
        if (x + w > limit && x > AABFSPad) { x = AABFSPad; y += AABFSChipH + AABFSGap; }
        if (out) out[n] = [NSValue valueWithCGRect:CGRectMake(x, y, w, AABFSChipH)];
        x += w + AABFSGap;
    }
    return y + AABFSChipH + AABFSPad;
}

- (CGFloat)heightForWidth:(CGFloat)width {
    return AABFSBarCardH + AABFSCardGap + AABFSTitleH + [self flowHiddenWidth:width frames:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    const CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) return;
    self.barCard.frame = CGRectMake(0, 0, width, AABFSBarCardH);
    self.barTitle.frame = CGRectMake(AABFSPad + 2, 8, width - 2 * AABFSPad - 4, 14);
    self.barScroll.frame = CGRectMake(0, 10, width, AABFSChipH);
    NSArray *barIds = [self idsForZone:AABFSBar];
    NSUInteger ov = [barIds indexOfObject:@"Overflow"];
    CGFloat x = AABFSPad;
    for (NSUInteger i = 0; i < barIds.count; i++) {
        NSString *n = barIds[i];
        AABFSChip *chip = self.chipViews[n];
        CGFloat w = [chip chipWidth];
        if (chip != self.dragging) {
            if (chip.superview != self.barScroll) [self.barScroll addSubview:chip];
            chip.frame = CGRectMake(x, 0, w, AABFSChipH);
            [chip applyStyle:[n isEqualToString:@"Overflow"] ? 3 : (i > ov ? 1 : 0)];
        }
        x += w + AABFSGap;
    }
    self.barScroll.contentSize = CGSizeMake(x - AABFSGap + AABFSPad, AABFSChipH);
    NSMutableDictionary *frames = [NSMutableDictionary dictionary];
    CGFloat hh = [self flowHiddenWidth:width frames:frames];
    self.hiddenCard.frame = CGRectMake(0, AABFSBarCardH + AABFSCardGap + AABFSTitleH, width, hh);
    self.hiddenTitle.frame = CGRectMake(AABFSPad - 6, AABFSBarCardH + AABFSCardGap + 4, width - 2 * AABFSPad, 14);
    NSArray *hidIds = [self idsForZone:AABFSHidden];
    self.hiddenEmpty.frame = CGRectMake(AABFSPad, AABFSTop, width - 2 * AABFSPad, AABFSChipH);
    self.hiddenEmpty.alpha = hidIds.count == 0 ? 1 : 0;
    for (NSString *n in hidIds) {
        AABFSChip *chip = self.chipViews[n];
        if (chip == self.dragging) continue;
        if (chip.superview != self.hiddenCard) [self.hiddenCard addSubview:chip];
        chip.frame = [frames[n] CGRectValue];
        [chip applyStyle:2];
    }
    if (self.dragging) [self bringSubviewToFront:self.dragging];
}

- (void)relayoutAnimated {
    [self setNeedsLayout];
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self layoutIfNeeded]; } completion:nil];
}

#pragma mark Drag

- (UIScrollView *)enclosingScroll {
    for (UIView *v = self.superview; v; v = v.superview) if ([v isKindOfClass:UIScrollView.class]) return (UIScrollView *)v;
    return nil;
}

- (void)updateTargetForPoint:(CGPoint)p {
    NSString *name = self.dragging.name;
    NSString *zone;
    BOOL canHide = [self mode] == 1 ? ![name isEqualToString:@"Overflow"] : (AABFSCanHide(name) || [name isEqualToString:@"More"]);
    if ([name isEqualToString:@"Overflow"] || !canHide) zone = AABFSBar;
    else zone = p.y < CGRectGetMaxY(self.barCard.frame) + AABFSCardGap * 0.5 ? AABFSBar : AABFSHidden;
    NSUInteger index = 0;
    NSMutableArray *others = self.zones[zone];
    if ([zone isEqualToString:AABFSBar]) {
        CGFloat px = p.x + self.barScroll.contentOffset.x;
        CGFloat x = AABFSPad;
        for (NSString *n in others) {
            CGFloat w = [self.chipViews[n] chipWidth];
            if (px > x + w * 0.5) index++;
            x += w + AABFSGap;
        }
    } else {
        NSMutableDictionary *frames = [NSMutableDictionary dictionary];
        NSString *savedZone = self.targetZone; self.targetZone = nil;
        [self flowHiddenWidth:CGRectGetWidth(self.bounds) frames:frames];
        self.targetZone = savedZone;
        CGFloat top = CGRectGetMinY(self.hiddenCard.frame);
        for (NSString *n in others) {
            CGRect f = CGRectOffset([frames[n] CGRectValue], 0, top);
            if (p.y > CGRectGetMaxY(f) || (p.y >= CGRectGetMinY(f) && p.x > CGRectGetMidX(f))) index++;
        }
    }
    if ([zone isEqualToString:self.targetZone] && index == self.targetIndex) return;
    self.targetZone = zone; self.targetIndex = index;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self relayoutAnimated];
    if (self.heightHandler) self.heightHandler();
}

// Kéo sát mép trái/phải của hàng thì tự cuộn.
- (void)autoScrollTick {
    if (!self.dragging) return;
    CGPoint p = self.lastPoint;
    if (p.y > CGRectGetMaxY(self.barCard.frame)) return;
    CGFloat w = CGRectGetWidth(self.bounds), dx = 0;
    if (p.x < 36) dx = -7; else if (p.x > w - 36) dx = 7;
    if (dx == 0) return;
    CGFloat maxX = MAX(0, self.barScroll.contentSize.width - CGRectGetWidth(self.barScroll.bounds));
    CGFloat nx = MIN(MAX(self.barScroll.contentOffset.x + dx, 0), maxX);
    if (nx == self.barScroll.contentOffset.x) return;
    self.barScroll.contentOffset = CGPointMake(nx, 0);
    [self updateTargetForPoint:p];
}

- (void)handleDrag:(UILongPressGestureRecognizer *)g {
    AABFSChip *chip = (AABFSChip *)g.view;
    CGPoint p = [g locationInView:self];
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            NSString *zone = nil; NSUInteger idx = NSNotFound;
            for (NSString *z in @[AABFSBar, AABFSHidden]) {
                NSUInteger i = [self.zones[z] indexOfObject:chip.name];
                if (i != NSNotFound) { zone = z; idx = i; break; }
            }
            if (!zone) return;
            self.dragFromZone = zone; self.dragFromIndex = idx;
            CGPoint center = [self convertPoint:chip.center fromView:chip.superview];
            [self.zones[zone] removeObjectAtIndex:idx];
            self.dragging = chip;
            [self addSubview:chip];
            chip.center = center;
            self.targetZone = zone; self.targetIndex = idx;
            self.dragOffset = CGPointMake(p.x - center.x, p.y - center.y);
            self.lastPoint = p;
            [self enclosingScroll].scrollEnabled = NO;
            self.barScroll.scrollEnabled = NO;
            self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(autoScrollTick)];
            [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
            [[UIImpactFeedbackGenerator new] impactOccurred];
            [UIView animateWithDuration:0.15 animations:^{ chip.transform = CGAffineTransformMakeScale(1.06, 1.06); chip.alpha = 0.92; }];
            [self setNeedsLayout];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            if (self.dragging != chip) return;
            self.lastPoint = p;
            chip.center = CGPointMake(p.x - self.dragOffset.x, p.y - self.dragOffset.y);
            [self updateTargetForPoint:p];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            if (self.dragging != chip) return;
            BOOL ok = g.state == UIGestureRecognizerStateEnded;
            NSString *zone = ok ? self.targetZone : self.dragFromZone;
            NSUInteger idx = ok ? self.targetIndex : self.dragFromIndex;
            NSMutableArray *list = self.zones[zone];
            [list insertObject:chip.name atIndex:MIN(idx, list.count)];
            [self.link invalidate]; self.link = nil;
            self.dragging = nil; self.targetZone = nil;
            [self normalizeBar];
            [self enclosingScroll].scrollEnabled = YES;
            self.barScroll.scrollEnabled = YES;
            // đưa nút về lại đúng vùng chứa trước khi hoạt ảnh
            CGPoint c = chip.center;
            if ([zone isEqualToString:AABFSBar]) { [self.barScroll addSubview:chip]; chip.center = [self.barScroll convertPoint:c fromView:self]; }
            else { [self.hiddenCard addSubview:chip]; chip.center = [self.hiddenCard convertPoint:c fromView:self]; }
            [UIView animateWithDuration:0.2 animations:^{ chip.transform = CGAffineTransformIdentity; chip.alpha = 1; }];
            [self relayoutAnimated];
            [self save];
            if (self.heightHandler) self.heightHandler();
            break;
        }
        default: break;
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    UIColor *border = [UIColor.labelColor colorWithAlphaComponent:0.3];
    self.barCard.layer.borderColor = border.CGColor;
    self.hiddenCard.layer.borderColor = border.CGColor;
}

@end




#import "AutoAC.h"


#pragma mark - Thanh tab và Liquid Glass
static BOOL ACGDebugLogsEnabled(void) { return NO; }
static BOOL ACGMasterEnabled(void) { return YES; }
BOOL ACGFeatureEnabled(NSString *key) { return key.length != 0 && [kPrefs boolForKey:key]; }
static id ACGPreferenceObject(NSString *key) { return key.length != 0 ? [kPrefs objectForKey:key] : nil; }
static void ACGSetPreference(NSString *key, BOOL value) { if (key.length) [kPrefs setBool:value forKey:key]; }
static void ACGSetPreferenceObject(NSString *key, id value) {
    if (!key.length) return;
    if (value) [kPrefs setObject:value forKey:key]; else [kPrefs removeObjectForKey:key];
}
static UIImage *ACGAssetImage(NSString *name, NSString *fallbackSymbol) {
    (void)name;
    if (fallbackSymbol.length == 0) return nil;
    UIImage *image = [UIImage systemImageNamed:fallbackSymbol];
    if (!image && [fallbackSymbol hasSuffix:@".fill"]) image = [UIImage systemImageNamed:[fallbackSymbol substringToIndex:fallbackSymbol.length - 5]];
    return image;
}

static NSMutableSet<NSString *> *gACGHookKeys;
static BOOL ACGInstallHook(NSString *className, NSString *selectorName, BOOL classMethod, IMP replacement, IMP *originalStorage) {
    if (className.length == 0 || selectorName.length == 0 || replacement == NULL) return NO;
    Class cls = NSClassFromString(className);
    if (cls == Nil) return NO;
    Class target = classMethod ? object_getClass(cls) : cls;
    if (target == Nil) return NO;
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod(target, selector);
    if (method == NULL) return NO;
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@", className, classMethod ? @"+" : @"-", selectorName];
    @synchronized (AutoACGlobalLock()) {
        if (!gACGHookKeys) gACGHookKeys = [NSMutableSet set];
        if ([gACGHookKeys containsObject:key]) return YES;
        IMP original = method_getImplementation(method);
        const char *types = method_getTypeEncoding(method);
        if (!class_addMethod(target, selector, replacement, types)) {
            Method direct = class_getInstanceMethod(target, selector);
            if (direct == NULL) return NO;
            method_setImplementation(direct, replacement);
        }
        if (originalStorage) *originalStorage = original;
        [gACGHookKeys addObject:key];
        return YES;
    }
}
static BOOL ACGInstallInstanceHook(NSString *className, NSString *selectorName, IMP replacement, IMP *originalStorage) {
    return ACGInstallHook(className, selectorName, NO, replacement, originalStorage);
}
static BOOL ACGInstallClassHook(NSString *className, NSString *selectorName, IMP replacement, IMP *originalStorage) {
    return ACGInstallHook(className, selectorName, YES, replacement, originalStorage);
}

BOOL ACGIsPivotBarView(UIView *view) {
    static Class barClass, floatingClass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        barClass = NSClassFromString(@"YTPivotBarView");
        floatingClass = NSClassFromString(@"YTFloatingPivotBarView");
    });
    return view != nil && ((barClass != Nil && [view isKindOfClass:barClass]) ||
                           (floatingClass != Nil && [view isKindOfClass:floatingClass]));
}

NSInteger gACGTabSeen = -1, gACGTabShown = -1;
static NSInteger gACGSubsNative = 0;   // thanh tab gốc của YouTube có tab Đăng ký không: 1 có, -1 không (YouTube mới đưa Đăng ký vào hàng tab của Trang chủ), 0 chưa biết
static const void *ACGBuiltTabKey = &ACGBuiltTabKey;   // đánh dấu renderer do AutoAC dựng (tab phụ)
BOOL gACGTabHooked = NO, gACGGlassHooked = NO;


static IMP OriginalSetPivotRenderer;
static IMP OriginalSetFloatingPivotRenderer;
static IMP OriginalPivotItemLayout;
static IMP OriginalPivotItemSetSelected;
static IMP OriginalPivotItemTraitChanged;
static IMP OriginalPivotLabelSetHidden;
static IMP OriginalPivotLabelSetAlpha;
static IMP OriginalPivotButtonLayout;
static IMP OriginalPivotBarLayout;
static IMP OriginalPivotControllerAppear;
static IMP OriginalSetDefaultSelectedPivot;
static BOOL ACGStartupNative;
static IMP OriginalPivotBarStyleColors;
static IMP OriginalPivotBarSetBackgroundStyle;


static const void *ACGDownloadsAssociation = &ACGDownloadsAssociation;
static const void *ACGTabAssociation = &ACGTabAssociation;
static const void *ACGTabSelectedAssociation = &ACGTabSelectedAssociation;
static const void *ACGTabDragOutAssociation = &ACGTabDragOutAssociation;
static BOOL ACGStencilRendering;
static BOOL ACGStartupApplied;
static NSString *ACGFirstVisiblePivot;


static id ACGValue(id receiver, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    return receiver != nil && [receiver respondsToSelector:selector]
        ? ((id (*)(id, SEL))objc_msgSend)(receiver, selector)
        : nil;
}

static void ACGSetValue(id receiver, NSString *selectorName, id value) {
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver != nil && [receiver respondsToSelector:selector]) {
        ((void (*)(id, SEL, id))objc_msgSend)(receiver, selector, value);
    }
}

static id ACGNew(NSString *className) {
    Class cls = NSClassFromString(className);
    return cls == Nil ? nil : [[cls alloc] init];
}

static id ACGMakeBrowsePivotItem(NSString *browseID,
                                    NSString *title,
                                    NSInteger iconType) {
    Class rendererClass = NSClassFromString(@"YTIPivotBarRenderer");
    SEL factory = NSSelectorFromString(@"pivotSupportedRenderersWithBrowseId:title:iconType:");
    if (rendererClass != Nil && [rendererClass respondsToSelector:factory]) {
        id renderer = ((id (*)(id, SEL, id, id, NSInteger))objc_msgSend)(
            rendererClass, factory, browseID, title, iconType
        );
        id item = ACGValue(renderer, @"pivotBarItemRenderer");
        if (item != nil) {
            ACGSetValue(item, @"setPivotIdentifier:", browseID);
        }
        if (renderer != nil) {
            return renderer;
        }
    }
    id browseEndpoint = ACGNew(@"YTIBrowseEndpoint");
    id command = ACGNew(@"YTICommand");
    id itemRenderer = ACGNew(@"YTIPivotBarItemRenderer");
    id supportedRenderer = ACGNew(@"YTIPivotBarSupportedRenderers");
    Class formattedClass = NSClassFromString(@"YTIFormattedString");
    SEL formattedSelector = NSSelectorFromString(@"formattedStringWithString:");
    if (browseEndpoint == nil || command == nil || itemRenderer == nil ||
        supportedRenderer == nil || formattedClass == Nil ||
        ![formattedClass respondsToSelector:formattedSelector]) {
        return nil;
    }
    ACGSetValue(browseEndpoint, @"setBrowseId:", browseID);
    ACGSetValue(command, @"setBrowseEndpoint:", browseEndpoint);
    ACGSetValue(itemRenderer, @"setPivotIdentifier:", browseID);
    ACGSetValue(itemRenderer, @"setNavigationEndpoint:", command);
    id icon = ACGValue(itemRenderer, @"icon");
    SEL setIconType = NSSelectorFromString(@"setIconType:");
    if ([icon respondsToSelector:setIconType]) {
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(icon, setIconType, iconType);
    }
    id formatted = ((id (*)(id, SEL, id))objc_msgSend)(
        formattedClass, formattedSelector, title
    );
    ACGSetValue(itemRenderer, @"setTitle:", formatted);
    ACGSetValue(supportedRenderer, @"setPivotBarItemRenderer:", itemRenderer);
    return supportedRenderer;
}

static NSInteger ACGSubscriptionsIconType(void) {
    static NSInteger value = -1;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class iconClass = NSClassFromString(@"YTIIcon");
        id descriptor = [iconClass respondsToSelector:@selector(descriptor)]
            ? ((id (*)(id, SEL))objc_msgSend)(iconClass, @selector(descriptor)) : nil;
        SEL fieldSelector = NSSelectorFromString(@"fieldWithName:");
        id field = [descriptor respondsToSelector:fieldSelector]
            ? ((id (*)(id, SEL, id))objc_msgSend)(descriptor, fieldSelector, @"iconType") : nil;
        id enumDescriptor = ACGValue(field, @"enumDescriptor");
        SEL lookup = NSSelectorFromString(@"getValue:forEnumTextFormatName:");
        if (![enumDescriptor respondsToSelector:lookup]) return;
        for (NSString *name in @[@"TAB_SUBSCRIPTIONS_CAIRO", @"TAB_SUBSCRIPTIONS"]) {
            int32_t found = 0;
            if (((BOOL (*)(id, SEL, int32_t *, id))objc_msgSend)(enumDescriptor, lookup, &found, name)) { value = found; break; }
        }
    });
    return value;
}

static NSInteger ACGInteger(id receiver, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    return receiver != nil && [receiver respondsToSelector:selector]
        ? ((NSInteger (*)(id, SEL))objc_msgSend)(receiver, selector)
        : 0;
}

static id ACGTabValue(id receiver, NSArray<NSString *> *selectors) {
    for (NSString *name in selectors) {
        SEL selector = NSSelectorFromString(name);
        if ([receiver respondsToSelector:selector]) {
            id value = ((id (*)(id, SEL))objc_msgSend)(receiver, selector);
            if (value != nil) {
                return value;
            }
        }
    }
    return nil;
}

static NSString *ACGTabToken(id item) {
    for (NSString *selectorName in @[
        @"pivotIdentifier",
        @"tabIdentifier",
        @"browseId"
    ]) {
        id value = ACGTabValue(item, @[selectorName]);
        if ([value isKindOfClass:NSString.class] && [value length] != 0) {
            return [value lowercaseString];
        }
    }
    NSArray<NSString *> *activeRenderers =
        ACGInteger(item, @"hasPivotBarItemRenderer") != 0
            ? @[@"pivotBarItemRenderer"]
            : (ACGInteger(item, @"hasPivotBarIconOnlyItemRenderer") != 0
                ? @[@"pivotBarIconOnlyItemRenderer"]
                : @[@"pivotBarItemRenderer", @"pivotBarIconOnlyItemRenderer"]);
    for (NSString *rendererName in activeRenderers) {
        id nested = ACGTabValue(item, @[rendererName]);
        if (nested != nil && nested != item) {
            NSString *token = ACGTabToken(nested);
            if (token.length != 0) {
                return token;
            }
        }
    }
    id renderer = ACGTabValue(item, @[@"renderer"]);
    if (renderer != nil && renderer != item) {
        NSString *token = ACGTabToken(renderer);
        if (token.length != 0) {
            return token;
        }
    }
    id endpoint = ACGTabValue(item, @[@"navigationEndpoint", @"endpoint"]);
    id browseEndpoint = ACGTabValue(endpoint, @[@"browseEndpoint"]);
    id browseID = ACGTabValue(browseEndpoint ?: endpoint, @[@"browseId"]);
    if ([browseID isKindOfClass:NSString.class] && [browseID length] != 0) {
        return [browseID lowercaseString];
    }
    id identifier = ACGTabValue(item, @[@"identifier"]);
    return [identifier isKindOfClass:NSString.class]
        ? [identifier lowercaseString]
        : @"";
}

static NSMutableDictionary<NSString *, NSString *> *ACGStartupIdentifiers;

static NSString *ACGRawTabIdentifier(id item, NSUInteger depth) {
    if (item == nil || depth > 3) return nil;
    for (NSString *name in @[@"pivotIdentifier", @"tabIdentifier", @"browseId"]) {
        id value = ACGTabValue(item, @[name]);
        if ([value isKindOfClass:NSString.class] && [value length] != 0) {
            return value;
        }
    }
    for (NSString *name in @[@"pivotBarItemRenderer", @"pivotBarIconOnlyItemRenderer",
                             @"renderer", @"navigationEndpoint", @"endpoint",
                             @"browseEndpoint"]) {
        id nested = ACGTabValue(item, @[name]);
        if (nested == nil || nested == item) continue;
        NSString *found = ACGRawTabIdentifier(nested, depth + 1);
        if (found.length != 0) return found;
    }
    return nil;
}

static void ACGNoteStartupIdentifier(NSString *canonical, id item) {
    if (canonical.length == 0) return;
    NSString *identifier = ACGRawTabIdentifier(item, 0);
    if (identifier.length == 0) return;
    if (ACGStartupIdentifiers == nil) {
        ACGStartupIdentifiers = [NSMutableDictionary dictionary];
    }
    if ([ACGStartupIdentifiers[canonical] isEqualToString:identifier]) return;
    ACGStartupIdentifiers[canonical] = identifier;
    [NSUserDefaults.standardUserDefaults
        setObject:ACGStartupIdentifiers.allKeys
           forKey:@"ACG.Preference.Tabs.Known"];
}

static NSString *ACGHideKeyForToken(NSString *token) {
    if ([token containsString:@"uc-9-kytw8zkzndhqj6fgpwq"] ||
        [token containsString:@"music_home"]) {
        return @"ACG.Preference.Tabs.Hidden.Music";
    }
    if ([token containsString:@"uc4r8dwomoi7cawx8_ljqhig"] ||
        [token containsString:@"trending_live"]) {
        return @"ACG.Preference.Tabs.Hidden.Live";
    }
    if ([token containsString:@"ucopncn46ubxvtpkmrmu4abg"] ||
        [token containsString:@"gaming"]) {
        return @"ACG.Preference.Tabs.Hidden.Gaming";
    }
    if ([token containsString:@"ucyfdidrxb8qhf0nx7iooyw"] ||
        [token containsString:@"news"]) {
        return @"ACG.Preference.Tabs.Hidden.News";
    }
    if ([token containsString:@"fecommunity"] ||
        [token containsString:@"communit"] ||
        [token containsString:@"post"]) {
        return @"ACG.Preference.Tabs.Hidden.Posts";
    }
    if ([token containsString:@"ucegdi0xixxz-qjofpf4jskw"] ||
        [token containsString:@"sports"]) {
        return @"ACG.Preference.Tabs.Hidden.Sports";
    }
    if ([token containsString:@"uctfrv9o2ahqozjjynzrv-xg"] ||
        [token containsString:@"learning"]) {
        return @"ACG.Preference.Tabs.Hidden.Learning";
    }
    if ([token containsString:@"ucrpq4p1ql_hg8rkxikm1moq"] ||
        [token containsString:@"fashion"]) {
        return @"ACG.Preference.Tabs.Hidden.Fashion";
    }
    if ([token containsString:@"feplaylist_aggregation"] ||
        [token containsString:@"playlist_aggregation"]) {
        return @"ACG.Preference.Tabs.Hidden.Playlists";
    }
    if ([token containsString:@"fehistory"] ||
        [token isEqualToString:@"history"]) {
        return @"ACG.Preference.Tabs.Hidden.History";
    }
    if ([token containsString:@"fenotifications_inbox"] ||
        [token containsString:@"notifications_inbox"]) {
        return @"ACG.Preference.Tabs.Hidden.Notifs";
    }
    if ([token isEqualToString:@"vlwl"] ||
        [token containsString:@"watch_later"]) {
        return @"ACG.Preference.Tabs.Hidden.WatchLater";
    }
    if ([token containsString:@"short"]) {
        return @"ACG.Preference.Tabs.Hidden.Shorts";
    }
    if ([token containsString:@"subscription"]) {
        return @"ACG.Preference.Tabs.Hidden.Subscriptions";
    }
    if ([token containsString:@"library"] ||
        [token containsString:@"you_tab"] ||
        [token isEqualToString:@"you"]) {
        return @"ACG.Preference.Tabs.Hidden.Library";
    }
    if ([token containsString:@"create"] ||
        [token containsString:@"upload"] ||
        [token containsString:@"plus"]) {
        return @"ACG.Preference.Tabs.Hidden.Create";
    }
    if ([token containsString:@"home"] ||
        [token containsString:@"what_to_watch"]) {
        return @"ACG.Preference.Tabs.Hidden.Home";
    }
    return nil;
}

static NSString *ACGCanonicalTabToken(NSString *token) {
    if ([token containsString:@"uc-9-kytw8zkzndhqj6fgpwq"] ||
        [token containsString:@"music_home"]) {
        return @"music";
    }
    if ([token containsString:@"uc4r8dwomoi7cawx8_ljqhig"] ||
        [token containsString:@"trending_live"]) {
        return @"live";
    }
    if ([token containsString:@"ucopncn46ubxvtpkmrmu4abg"] ||
        [token containsString:@"gaming"]) {
        return @"gaming";
    }
    if ([token containsString:@"ucyfdidrxb8qhf0nx7iooyw"] ||
        [token containsString:@"news"]) {
        return @"news";
    }
    if ([token containsString:@"fecommunity"] ||
        [token containsString:@"communit"] ||
        [token containsString:@"post"]) {
        return @"posts";
    }
    if ([token containsString:@"ucegdi0xixxz-qjofpf4jskw"] ||
        [token containsString:@"sports"]) {
        return @"sports";
    }
    if ([token containsString:@"uctfrv9o2ahqozjjynzrv-xg"] ||
        [token containsString:@"learning"]) {
        return @"learning";
    }
    if ([token containsString:@"ucrpq4p1ql_hg8rkxikm1moq"] ||
        [token containsString:@"fashion"]) {
        return @"fashion";
    }
    if ([token containsString:@"feplaylist_aggregation"] ||
        [token containsString:@"playlist_aggregation"]) {
        return @"playlists";
    }
    if ([token containsString:@"fehistory"] ||
        [token isEqualToString:@"history"]) {
        return @"history";
    }
    if ([token containsString:@"fenotifications_inbox"] ||
        [token containsString:@"notifications_inbox"]) {
        return @"notifications";
    }
    if ([token isEqualToString:@"vlwl"] ||
        [token containsString:@"watch_later"]) {
        return @"watchlater";
    }
    if ([token containsString:@"short"] || [token containsString:@"reel"]) {
        return @"shorts";
    }
    if ([token containsString:@"subscription"]) {
        return @"subscriptions";
    }
    if ([token containsString:@"library"] ||
        [token containsString:@"you_tab"] ||
        [token isEqualToString:@"you"]) {
        return @"you";
    }
    if ([token containsString:@"create"] ||
        [token containsString:@"upload"] ||
        [token containsString:@"plus"]) {
        return @"create";
    }
    if ([token containsString:@"home"] ||
        [token containsString:@"what_to_watch"]) {
        return @"home";
    }
    return token;
}

static NSArray *ACGTabItems(id renderer, NSString **setterName) {
    NSArray<NSString *> *getters = @[
        @"itemsArray",
        @"items",
        @"pivotBarItemsArray",
        @"pivotBarItems"
    ];
    NSArray<NSString *> *setters = @[
        @"setItemsArray:",
        @"setItems:",
        @"setPivotBarItemsArray:",
        @"setPivotBarItems:"
    ];
    for (NSUInteger index = 0; index < getters.count; index++) {
        id value = ACGTabValue(renderer, @[getters[index]]);
        if ([value isKindOfClass:NSArray.class]) {
            if (setterName != NULL) {
                *setterName = setters[index];
            }
            return value;
        }
    }
    return nil;
}

static NSInteger ACGTabOrderIndex(NSString *token, NSArray *order) {
    NSString *canonical = ACGCanonicalTabToken(token);
    for (NSUInteger index = 0; index < order.count; index++) {
        id value = order[index];
        if (![value isKindOfClass:NSString.class]) continue;
        NSString *entry = [value lowercaseString];
        if ([canonical isEqualToString:entry] ||
            [canonical isEqualToString:ACGCanonicalTabToken(entry)]) {
            return (NSInteger)index;
        }
    }
    for (NSUInteger index = 0; index < order.count; index++) {
        id value = order[index];
        if (![value isKindOfClass:NSString.class]) continue;
        if ([token containsString:[value lowercaseString]]) return (NSInteger)index;
    }
    return NSIntegerMax;
}

static void ACGApplyTabName(id item, NSString *token) {
    NSDictionary *names =
        [NSUserDefaults.standardUserDefaults dictionaryForKey:@"ACG.Preference.Tabs.Names"];
    NSString *replacement = names[token] ?: names[ACGCanonicalTabToken(token)];
    if (![replacement isKindOfClass:NSString.class] || replacement.length == 0) {
        return;
    }
    id target = ACGTabValue(item, @[
        @"pivotBarItemRenderer",
        @"pivotBarIconOnlyItemRenderer"
    ]) ?: item;
    Class formattedClass = NSClassFromString(@"YTIFormattedString");
    SEL formattedSelector = NSSelectorFromString(@"formattedStringWithString:");
    id value = replacement;
    if (formattedClass != Nil && [formattedClass respondsToSelector:formattedSelector]) {
        value = ((id (*)(id, SEL, id))objc_msgSend)(
            formattedClass,
            formattedSelector,
            replacement
        );
    }
    SEL selector = NSSelectorFromString(@"setTitle:");
    if ([target respondsToSelector:selector]) {
        ((void (*)(id, SEL, id))objc_msgSend)(target, selector, value);
    }
}

static BOOL ACGTabFieldSet(id message, NSString *field) {
    NSString *suffix = [[field substringToIndex:1].uppercaseString stringByAppendingString:[field substringFromIndex:1]];
    SEL has = NSSelectorFromString([@"has" stringByAppendingString:suffix]);
    return ![message respondsToSelector:has] || ((BOOL (*)(id, SEL))objc_msgSend)(message, has);
}
static NSString *ACGTabSetterName(NSString *field) {
    return [NSString stringWithFormat:@"set%@%@:", [field substringToIndex:1].uppercaseString, [field substringFromIndex:1]];
}
static int32_t ACGOneofCase(id message, NSString *oneof) {
    SEL selector = NSSelectorFromString([oneof stringByAppendingString:@"OneOfCase"]);
    return [message respondsToSelector:selector] ? ((int32_t (*)(id, SEL))objc_msgSend)(message, selector) : 0;
}
static void ACGSetTabTitleText(id target, NSString *text) {
    Class formattedClass = NSClassFromString(@"YTIFormattedString");
    SEL formattedSelector = NSSelectorFromString(@"formattedStringWithString:");
    id value = text;
    if (formattedClass != Nil && [formattedClass respondsToSelector:formattedSelector]) {
        value = ((id (*)(id, SEL, id))objc_msgSend)(formattedClass, formattedSelector, text);
    }
    SEL selector = NSSelectorFromString(@"setTitle:");
    if ([target respondsToSelector:selector]) ((void (*)(id, SEL, id))objc_msgSend)(target, selector, value);
}
static id ACGLabeledTab(id item) {
    if (ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden") || ACGOneofCase(item, @"items") != ACGIconOnlyItemCase) return item;
    id iconOnly = ACGValue(item, @"pivotBarIconOnlyItemRenderer");
    id label = ACGValue(ACGValue(ACGValue(iconOnly, @"accessibility"), @"accessibilityData"), @"label");
    id renderer = ACGNew(@"YTIPivotBarItemRenderer");
    id supported = ACGNew(@"YTIPivotBarSupportedRenderers");
    if (![label isKindOfClass:NSString.class] || [label length] == 0 || renderer == nil || supported == nil) return item;
    for (NSString *field in @[@"pivotIdentifier", @"targetId", @"navigationEndpoint", @"accessibility",
                              @"presentationStyle", @"trackingParams", @"progressIndicator",
                              @"onSelected", @"onDeselected", @"indicator", @"onLongPress"]) {
        if (ACGTabFieldSet(iconOnly, field)) ACGSetValue(renderer, ACGTabSetterName(field), ACGValue(iconOnly, field));
    }
    NSString *image = @{@5: @"icon", @10: @"thumbnail", @16: @"avatar"}[@(ACGOneofCase(iconOnly, @"image"))];
    if (image != nil) ACGSetValue(renderer, ACGTabSetterName(image), ACGValue(iconOnly, image));
    for (NSString *field in @[@"navigationType", @"notificationSelectionBehavior", @"isDisabled"]) {
        SEL getter = NSSelectorFromString(field);
        SEL setter = NSSelectorFromString(ACGTabSetterName(field));
        if (![iconOnly respondsToSelector:getter] || ![renderer respondsToSelector:setter] || !ACGTabFieldSet(iconOnly, field)) continue;
        if ([field isEqualToString:@"isDisabled"]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(renderer, setter, ((BOOL (*)(id, SEL))objc_msgSend)(iconOnly, getter));
        } else {
            ((void (*)(id, SEL, int32_t))objc_msgSend)(renderer, setter, ((int32_t (*)(id, SEL))objc_msgSend)(iconOnly, getter));
        }
    }
    ACGSetTabTitleText(renderer, label);
    ACGSetValue(supported, @"setPivotBarItemRenderer:", renderer);
    return supported;
}
static void ACGFillEmptyTabTitle(id item) {
    if (ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden")) return;
    id renderer = ACGValue(item, @"pivotBarItemRenderer");
    if (renderer == nil) return;
    id title = ACGValue(ACGValue(renderer, @"title"), @"stringWithFormattingRemoved");
    if ([title isKindOfClass:NSString.class] && [title length] != 0) return;
    id label = ACGValue(ACGValue(ACGValue(renderer, @"accessibility"), @"accessibilityData"), @"label");
    if (![label isKindOfClass:NSString.class] || [label length] == 0) return;
    ACGSetTabTitleText(renderer, label);
}
static IMP OriginalIsIconsOnly;
static BOOL ACGIsIconsOnly(id receiver, SEL selector) {
    if (!ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden")) return NO;
    return OriginalIsIconsOnly != NULL && ((BOOL (*)(id, SEL))OriginalIsIconsOnly)(receiver, selector);
}

static void ACGSetPivotRenderer(id receiver, SEL selector, id renderer) {
    if (renderer != nil) {
        NSString *setterName = nil;
        NSArray *items = ACGTabItems(renderer, &setterName);
        if (items != nil) {
            NSMutableArray *filtered = [NSMutableArray array];
            BOOL sawSubs = NO;
            for (id item in items) {
                id candidate = item;
                NSString *token = ACGTabToken(candidate);
                if ([ACGCanonicalTabToken(token) isEqualToString:@"subscriptions"]) sawSubs = YES;
                NSString *hideKey = ACGHideKeyForToken(token);
                ACGNoteStartupIdentifier(ACGCanonicalTabToken(token), candidate);
                if (ACGMasterEnabled() && hideKey != nil &&
                    [NSUserDefaults.standardUserDefaults boolForKey:hideKey]) {
                    continue;
                }
                if (ACGMasterEnabled() &&
                    [ACGCanonicalTabToken(token) isEqualToString:@"create"]) {
                    [filtered addObject:candidate];
                    continue;
                }
                if (ACGMasterEnabled()) {
                    candidate = ACGLabeledTab(candidate);
                    ACGApplyTabName(candidate, token);
                }
                [filtered addObject:candidate];
            }

            NSArray<NSDictionary *> *extraTabs = @[
                @{@"token": @"music", @"id": @"UC-9-kyTW8ZkZNDHQJ6FgpwQ",
                  @"title": AutoACT(@"Nhạc"), @"key": @"ACG.Preference.Tabs.Hidden.Music", @"icon": @1001},
                @{@"token": @"live", @"id": @"UC4R8DWoMoI7CAwX8_LjQHig",
                  @"title": AutoACT(@"Trực tiếp"), @"key": @"ACG.Preference.Tabs.Hidden.Live", @"icon": @1002},
                @{@"token": @"gaming", @"id": @"UCOpNcN46UbXVtpKMrmU4Abg",
                  @"title": AutoACT(@"Trò chơi"), @"key": @"ACG.Preference.Tabs.Hidden.Gaming", @"icon": @1003},
                @{@"token": @"news", @"id": @"UCYfdidRxbB8Qhf0Nx7ioOYw",
                  @"title": AutoACT(@"Tin tức"), @"key": @"ACG.Preference.Tabs.Hidden.News", @"icon": @1004},
                @{@"token": @"sports", @"id": @"UCEgdi0XIXXZ-qJOFPf4JSKw",
                  @"title": AutoACT(@"Thể thao"), @"key": @"ACG.Preference.Tabs.Hidden.Sports", @"icon": @1005},
                @{@"token": @"learning", @"id": @"UCtFRv9O2AHqOZjjynzrv-xg",
                  @"title": AutoACT(@"Học tập"), @"key": @"ACG.Preference.Tabs.Hidden.Learning", @"icon": @1006},
                @{@"token": @"fashion", @"id": @"UCrpQ4p1Ql_hG8rKXIKM1MOQ",
                  @"title": AutoACT(@"Thời trang"), @"key": @"ACG.Preference.Tabs.Hidden.Fashion", @"icon": @1007},
                @{@"token": @"playlists", @"id": @"FEplaylist_aggregation",
                  @"title": @"Playlist", @"key": @"ACG.Preference.Tabs.Hidden.Playlists", @"icon": @1008},
                @{@"token": @"history", @"id": @"FEhistory",
                  @"title": AutoACT(@"Lịch sử"), @"key": @"ACG.Preference.Tabs.Hidden.History", @"icon": @1009},
                @{@"token": @"notifications", @"id": @"FEnotifications_inbox",
                  @"title": AutoACT(@"Thông báo"), @"key": @"ACG.Preference.Tabs.Hidden.Notifs", @"icon": @1010},
                @{@"token": @"watchlater", @"id": @"VLWL",
                  @"title": AutoACT(@"Xem sau"), @"key": @"ACG.Preference.Tabs.Hidden.WatchLater", @"icon": @1011},
                @{@"token": @"posts", @"id": @"FEpost_home",
                  @"title": AutoACT(@"Bài đăng"), @"key": @"ACG.Preference.Tabs.Hidden.Posts", @"icon": @1012},
                @{@"token": @"subscriptions", @"id": @"FEsubscriptions",
                  @"title": AutoACT(@"Kênh đăng ký"), @"key": @"ACG.Preference.Tabs.Hidden.Subscriptions",
                  @"icon": @(ACGSubscriptionsIconType() > 0 ? ACGSubscriptionsIconType() : 1013)}
            ];
            gACGSubsNative = sawSubs ? 1 : -1;
            {   // ghi lại các tab GỐC mà YouTube thật sự cung cấp (kể cả tab đang bị người dùng ẩn): Tuỳ chỉnh tab dựa vào đây để không liệt kê tab không tồn tại (vd. Trang chủ)
                NSMutableArray<NSString *> *seenTokens = [[kPrefs arrayForKey:@"ACG.Preference.Tabs.NativeSeen"] mutableCopy] ?: [NSMutableArray array];   // chỉ thêm, không bớt: mảng gốc bị lọc lại ở lần gọi sau
                for (id it in items) {
                    NSString *ct = ACGCanonicalTabToken(ACGTabToken(it));
                    if ([ct isEqualToString:@"you"]) ct = @"library";
                    if (ct.length && ![seenTokens containsObject:ct]) [seenTokens addObject:ct];
                }
                if (seenTokens.count) [kPrefs setObject:seenTokens forKey:@"ACG.Preference.Tabs.NativeSeen"];
            }
            NSMutableSet<NSString *> *present = [NSMutableSet set];
            for (id item in filtered) {
                [present addObject:ACGCanonicalTabToken(ACGTabToken(item))];
            }
            NSDictionary *customNames =
                [NSUserDefaults.standardUserDefaults dictionaryForKey:@"ACG.Preference.Tabs.Names"];
            for (NSDictionary *entry in extraTabs) {
                NSString *token = entry[@"token"];
                if ([NSUserDefaults.standardUserDefaults boolForKey:entry[@"key"]] ||
                    [present containsObject:token]) {
                    continue;
                }
                // Đăng ký chỉ được thêm khi người dùng đã chọn rõ trong Tuỳ chỉnh tab (khoá có giá trị NO): không tự thêm cho ai chưa đặt
                if ([token isEqualToString:@"subscriptions"] &&
                    (!ACGMasterEnabled() || [NSUserDefaults.standardUserDefaults objectForKey:entry[@"key"]] == nil)) {
                    continue;
                }
                NSString *title = customNames[token] ?: entry[@"title"];
                id item = ACGMakeBrowsePivotItem(entry[@"id"],
                                                     title,
                                                     [entry[@"icon"] integerValue]);
                if (item != nil) {
                    objc_setAssociatedObject(item, ACGBuiltTabKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    id nestedItem = ACGValue(item, @"pivotBarItemRenderer");
                    if (nestedItem != nil) objc_setAssociatedObject(nestedItem, ACGBuiltTabKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    ACGNoteStartupIdentifier(token, item);
                    [filtered addObject:item];
                    [present addObject:token];
                }
            }

            if (ACGMasterEnabled()) {
                for (id item in filtered) {
                    if (![ACGCanonicalTabToken(ACGTabToken(item)) isEqualToString:@"create"]) ACGFillEmptyTabTitle(item);
                }
            }

            NSArray *order =
                [NSUserDefaults.standardUserDefaults arrayForKey:@"ACG.Preference.Tabs.Order"];
            if (ACGMasterEnabled() && order.count != 0) {
                [filtered sortUsingComparator:^NSComparisonResult(id left, id right) {
                    NSInteger leftIndex =
                        ACGTabOrderIndex(ACGTabToken(left), order);
                    NSInteger rightIndex =
                        ACGTabOrderIndex(ACGTabToken(right), order);
                    if (leftIndex == rightIndex) {
                        return NSOrderedSame;
                    }
                    return leftIndex < rightIndex
                        ? NSOrderedAscending
                        : NSOrderedDescending;
                }];
            }

            gACGTabSeen = (NSInteger)items.count;
            gACGTabShown = (NSInteger)filtered.count;
            NSString *firstIdentifier = filtered.count != 0 ? ACGRawTabIdentifier(filtered.firstObject, 0) : nil;
            if (firstIdentifier.length != 0) ACGFirstVisiblePivot = [firstIdentifier copy];
            SEL setter = NSSelectorFromString(setterName);
            if ([items isKindOfClass:NSMutableArray.class]) {
                [(NSMutableArray *)items setArray:filtered];
            } else if ([renderer respondsToSelector:setter]) {
                ((void (*)(id, SEL, id))objc_msgSend)(renderer, setter, filtered);
            }
        }
    }

    static Class floatingClass;
    if (floatingClass == Nil) floatingClass = NSClassFromString(@"YTFloatingPivotBarView");
    BOOL floating = floatingClass != Nil && [receiver isKindOfClass:floatingClass];
    if (floating) {
        NSArray *tabs = renderer != nil ? ACGTabItems(renderer, NULL) : nil;
        ACGDebugLog(@"tabbar", @"floating bar renderer tabs=%lu", (unsigned long)tabs.count);
    }
    IMP original = floating ? OriginalSetFloatingPivotRenderer : OriginalSetPivotRenderer;
    if (original != NULL) {
        ((void (*)(id, SEL, id))original)(receiver, selector, renderer);
    }
}

static BOOL ACGTabLabelsHidden(UIView *item) {
    BOOL hidden = ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden");
    static Class floatingClass;
    if (floatingClass == Nil) floatingClass = NSClassFromString(@"YTFloatingPivotBarView");
    SEL getter = NSSelectorFromString(@"hideLabel");
    SEL setter = NSSelectorFromString(@"setHideLabel:");
    if (floatingClass == Nil || ![item respondsToSelector:getter] || ![item respondsToSelector:setter]) return hidden;
    UIView *bar = item.superview;
    while (bar != nil && ![bar isKindOfClass:floatingClass]) bar = bar.superview;
    if (bar == nil) return hidden;
    if (((BOOL (*)(id, SEL))objc_msgSend)(item, getter) != hidden) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(item, setter, hidden);
        [item setNeedsLayout];
    }
    return hidden;
}

static const void *ACGLabelHiddenByUsKey = &ACGLabelHiddenByUsKey;
// Ẩn nhãn: ghi nhớ nhãn nào do AutoAC ẩn. Khi bật lại nhãn chỉ khôi phục đúng các nhãn đó,
// không ép hiện mọi UILabel (tránh lộ nhãn mà YouTube chủ ý ẩn).
static void ACGSetLabelsHidden(UIView *view, BOOL hidden) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:UILabel.class]) {
            BOOL mine = [objc_getAssociatedObject(subview, ACGLabelHiddenByUsKey) boolValue];
            if (hidden) {
                if (!mine) objc_setAssociatedObject(subview, ACGLabelHiddenByUsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                subview.hidden = YES;
                subview.alpha = 0.0;
            } else if (mine) {
                objc_setAssociatedObject(subview, ACGLabelHiddenByUsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                subview.hidden = NO;
                subview.alpha = 1.0;
            }
        }
        ACGSetLabelsHidden(subview, hidden);
    }
}

static BOOL ACGInsidePivotItem(UIView *view) {
    for (UIView *current = view.superview; current != nil; current = current.superview) {
        if ([NSStringFromClass(current.class) containsString:@"PivotBarItemView"]) {
            return YES;
        }
    }
    return NO;
}

static UIView *ACGPivotItemAncestor(UIView *view) {
    for (UIView *current = view.superview; current != nil; current = current.superview) {
        if ([NSStringFromClass(current.class) containsString:@"PivotBarItemView"]) {
            return current;
        }
    }
    return nil;
}

static void ACGPivotLabelSetHidden(UILabel *receiver,
                                      SEL selector,
                                      BOOL hidden) {
    if (ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden") &&
        ACGInsidePivotItem(receiver)) {
        if (!hidden) objc_setAssociatedObject(receiver, ACGLabelHiddenByUsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // do ta ép ẩn: bật lại nhãn phải khôi phục được
        hidden = YES;
    }
    if (OriginalPivotLabelSetHidden != NULL) {
        ((void (*)(id, SEL, BOOL))OriginalPivotLabelSetHidden)(
            receiver, selector, hidden
        );
    }
}

static void ACGPivotLabelSetAlpha(UILabel *receiver,
                                     SEL selector,
                                     CGFloat alpha) {
    if (ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden") &&
        ACGInsidePivotItem(receiver)) {
        if (alpha > 0.0) objc_setAssociatedObject(receiver, ACGLabelHiddenByUsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        alpha = 0.0;
    }
    if (OriginalPivotLabelSetAlpha != NULL) {
        ((void (*)(id, SEL, CGFloat))OriginalPivotLabelSetAlpha)(
            receiver, selector, alpha
        );
    }
}

static UIImageView *ACGFindImageView(UIView *view);

static BOOL ACGContainsLabel(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) return YES;
    for (UIView *child in view.subviews) {
        if (ACGContainsLabel(child)) return YES;
    }
    return NO;
}

static void ACGCollectIconCandidates(UIView *view,
                                        UIView *root,
                                        NSMutableArray<UIView *> *candidates) {
    if (view != root && ![view isKindOfClass:UILabel.class]) {
        NSString *name = NSStringFromClass(view.class).lowercaseString;
        CGFloat width = CGRectGetWidth(view.bounds);
        CGFloat height = CGRectGetHeight(view.bounds);
        BOOL iconClass = [view isKindOfClass:UIImageView.class] ||
            [name containsString:@"icon"] || [name containsString:@"image"];
        BOOL iconSize = width >= 12.0 && height >= 12.0 &&
            width <= 64.0 && height <= 64.0;
        if ((view.tag == 0x59414345 || view.tag == ACGExtraIconTag ||
             iconClass) && iconSize) {
            [candidates addObject:view];
        }
    }
    for (UIView *child in view.subviews) {
        ACGCollectIconCandidates(child, root, candidates);
    }
}

static UIView *ACGIconContainer(UIView *candidate, UIView *root) {
    UIView *container = candidate;
    while (container.superview != nil && container.superview != root) {
        UIView *parent = container.superview;
        if (ACGContainsLabel(parent) ||
            CGRectGetWidth(parent.bounds) > 80.0 ||
            CGRectGetHeight(parent.bounds) > 80.0) {
            break;
        }
        container = parent;
    }
    return container;
}

static void ACGCenterPivotIcon(UIView *view, BOOL centered) {
    if (!centered) return;
    NSMutableArray<UIView *> *candidates = [NSMutableArray array];
    ACGCollectIconCandidates(view, view, candidates);
    UIView *candidate = nil;
    CGFloat bestScore = CGFLOAT_MAX;
    CGPoint rootCenter = CGPointMake(CGRectGetMidX(view.bounds),
                                     CGRectGetMidY(view.bounds));
    for (UIView *item in candidates) {
        CGPoint center = [item.superview convertPoint:item.center toView:view];
        CGFloat score = fabs(center.x - rootCenter.x) +
            fabs(CGRectGetWidth(item.bounds) - 24.0) * 0.25 +
            (item.hidden ? 100.0 : 0.0);
        if (item.tag == 0x59414345 || item.tag == ACGExtraIconTag) {
            score -= 1000.0;
        }
        if (score < bestScore) {
            bestScore = score;
            candidate = item;
        }
    }
    UIView *iconView = candidate == nil ? nil : ACGIconContainer(candidate, view);
    if (iconView == nil || iconView.superview == nil) return;
    CGPoint target = [view convertPoint:CGPointMake(CGRectGetMidX(view.bounds),
                                                     CGRectGetMidY(view.bounds))
                                toView:iconView.superview];
    iconView.center = target;
}

static UILabel *ACGFindNativeLabel(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) {
        return (view.tag == 0x59414347 || view.tag == ACGExtraLabelTag)
            ? nil : (UILabel *)view;
    }
    for (UIView *subview in view.subviews) {
        UILabel *label = ACGFindNativeLabel(subview);
        if (label != nil) {
            return label;
        }
    }
    return nil;
}

static UIImageView *ACGFindImageView(UIView *view) {
    if ([view isKindOfClass:UIImageView.class]) {
        return (view.tag == 0x59414345 || view.tag == ACGExtraIconTag)
            ? nil : (UIImageView *)view;
    }
    for (UIView *subview in view.subviews) {
        UIImageView *imageView = ACGFindImageView(subview);
        if (imageView != nil) {
            return imageView;
        }
    }
    return nil;
}


static NSDictionary *ACGExtraTabIcon(NSString *token) {
    static NSDictionary *icons;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        icons = @{
            @"music": @[AutoACT(@"nhạc"), @"yt_outline_music_24pt_3x_Normal",
                         @"music_24pt_3x_Normal",
                         @"music.note", @"music.note"],
            @"live": @[AutoACT(@"trực tiếp"), @"live_24pt_3x_Normal", @"ic_youtube_live_3x_Normal",
                        @"dot.radiowaves.left.and.right",
                        @"dot.radiowaves.left.and.right"],
            @"gaming": @[AutoACT(@"trò chơi"), @"gaming_24pt_3x_Normal",
                          @"gaming_24pt_3x_Normal_fill",
                          @"gamecontroller", @"gamecontroller.fill"],
            @"news": @[AutoACT(@"tin tức"), @"news_24pt_3x_Normal", @"news_24pt_3x_Normal",
                        @"newspaper", @"newspaper.fill"],
            @"sports": @[AutoACT(@"thể thao"), @"G_sport", @"G_sport_fill",
                          @"trophy", @"trophy.fill"],
            @"learning": @[AutoACT(@"học tập"), @"G_Learning", @"G_Learning_fill",
                            @"graduationcap", @"graduationcap.fill"],
            @"fashion": @[AutoACT(@"thời trang"), @"fashion_24pt_3x_Normal",
                           @"fashion_24pt_3x_Normal",
                           @"tshirt", @"tshirt.fill"],
            @"playlists": @[@"playlist", @"playlist", @"playlist_fill",
                             @"music.note.list", @"music.note.list"],
            @"history": @[AutoACT(@"lịch sử"), @"history", @"history_fill",
                           @"clock.arrow.circlepath",
                           @"clock.arrow.circlepath"],
            @"notifications": @[AutoACT(@"thông báo"), @"ic_notifications_none_3x_Normal",
                                 @"ic_notifications_3x_Normal",
                                 @"bell", @"bell.fill"],
            @"watchlater": @[@"xem sau", @"clock_24pt_3x_Normal",
                              @"yt_fill_clock_24pt_3x_Normal",
                              @"clock", @"clock.fill"],
            @"posts": @[AutoACT(@"bài đăng"), @"", @"",
                         @"bubble.left.and.bubble.right",
                         @"bubble.left.and.bubble.right.fill"],
            @"subscriptions": @[@"subscriptions", @"", @"", @"rectangle.stack", @"rectangle.stack.fill"]   // chỉ dùng khi không tìm được icon gốc của YouTube
        };
    });
    NSArray *values = icons[token];
    return values == nil ? nil : @{
        @"normalAsset": values[1],      // values[0] là tên tab
        @"selectedAsset": values[2],
        @"normalSymbol": values[3],
        @"selectedSymbol": values[4]
    };
}

BOOL ACGPivotItemSelected(UIView *view) {
    if ([objc_getAssociatedObject(view, ACGTabDragOutAssociation) boolValue]) return NO;
    BOOL selected = [objc_getAssociatedObject(
        view,
        ACGTabSelectedAssociation
    ) boolValue];
    SEL selector = NSSelectorFromString(@"isSelected");
    if ([view respondsToSelector:selector]) {
        selected = selected ||
            ((BOOL (*)(id, SEL))objc_msgSend)(view, selector);
    }
    return selected ||
        ((view.accessibilityTraits & UIAccessibilityTraitSelected) != 0);
}

// Khoá ẩn của từng tab phụ: tab phụ đang ẩn thì không thể có ô nào trên thanh, nên không được vẽ icon thay thế
static NSString *ACGExtraHideKey(NSString *token) {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = @{@"music": @"ACG.Preference.Tabs.Hidden.Music", @"live": @"ACG.Preference.Tabs.Hidden.Live",
                 @"gaming": @"ACG.Preference.Tabs.Hidden.Gaming", @"news": @"ACG.Preference.Tabs.Hidden.News",
                 @"sports": @"ACG.Preference.Tabs.Hidden.Sports", @"learning": @"ACG.Preference.Tabs.Hidden.Learning",
                 @"fashion": @"ACG.Preference.Tabs.Hidden.Fashion", @"playlists": @"ACG.Preference.Tabs.Hidden.Playlists",
                 @"history": @"ACG.Preference.Tabs.Hidden.History", @"notifications": @"ACG.Preference.Tabs.Hidden.Notifs",
                 @"watchlater": @"ACG.Preference.Tabs.Hidden.WatchLater", @"posts": @"ACG.Preference.Tabs.Hidden.Posts",
                 @"subscriptions": @"ACG.Preference.Tabs.Hidden.Subscriptions"};
    });
    return keys[token];
}

static UIView *ACGPivotBarOf(UIView *view) {
    UIView *bar = view;
    while (bar != nil && !ACGIsPivotBarView(bar)) bar = bar.superview;
    return bar;
}

// Nhận biết màn hình Short đang hiện qua YTAppReelWatchRootViewController (không phụ thuộc ô tab đang chọn); đúng cả khi mở Short từ trang chủ / kênh.
__weak UIViewController *gACGVisibleReelRoot;
// Thanh tab đang ở trang Short?
 BOOL ACGBarShowsShorts(UIView *view) {
    UIView *bar = ACGPivotBarOf(view);
    if (bar == nil) return NO;
    UIViewController *reel = gACGVisibleReelRoot;
    if (reel != nil && reel.isViewLoaded && reel.view.window != nil && reel.view.window == bar.window) return YES;
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    ACGCollectPivotItems(bar, items);
    for (UIView *item in items) {
        if (ACGPivotItemSelected(item) && [ACGPivotItemIdentifier(item) isEqualToString:@"FEshorts"]) return YES;
    }
    return NO;
}

static const void *ACGIconColorCacheAssociation = &ACGIconColorCacheAssociation;
NSString *gACGIconColorDiag;   // hiện trong mục chẩn đoán: màu icon tab thêm lấy từ đâu

static void ACGNoteIconColor(NSString *key, NSString *source, UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    gACGIconColorDiag = [NSString stringWithFormat:@"%@ · %@ · RGB %.0f,%.0f,%.0f", key, source, r * 255, g * 255, b * 255];
}

// Giao diện hiện tại của APP (theo cửa sổ, không theo thanh tab vì AutoAC có thể ép thanh sang tối): chế độ tối → kính tối, icon trắng;
// chế độ sáng → kính trong như YouTube, icon đen.
// Tab Short + app sáng: nền thanh phủ trắng (xem ACGApplyShortsLightFill)
static const void *ACGWhiteScrimAppliedKey = &ACGWhiteScrimAppliedKey;
const void *ACGBarWhitenedKey = &ACGBarWhitenedKey;
static const void *ACGBarWhiteBgKey = &ACGBarWhiteBgKey;
static CGFloat gACGWhiteScrimNow = 0.34;   // độ đậm lớp trắng phủ kính (Short sáng: đậm hơn vì phía sau là nền đen)
static BOOL gACGPaintForDark = NO;                      // ACGPaintOneViewWhite đang gỡ nền đen đặc (chế độ tối) thay vì phủ trắng
BOOL gACGShortsTabActive = NO;   // dock đang ở tab Short (bỏ kính nền sau cụm nút trên cùng để không che nút "…" gốc)
static CGFloat gACGDarkScrimNow = 0.0;                 // độ đậm lớp tối phủ kính cho thanh đang xử lý

BOOL ACGAppIsDark(UIView *view) {
    UIUserInterfaceStyle style = view.window.traitCollection.userInterfaceStyle;
    if (style == UIUserInterfaceStyleUnspecified) style = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    return style == UIUserInterfaceStyleDark;
}

// Thanh tab luôn theo giao diện của APP, kể cả ở tab Short: YouTube đặt thanh tab sang tối riêng ở Short (thanh đen dù app sáng),
// AutoAC ép lại theo app (xem ACGApplyBarDarkGlass) nên màu icon / nhãn cũng theo app chứ không theo trait của thanh.
// Chế độ kính lỏng (glass mode 2): không ép tối riêng cho tab Short, màu icon / nhãn theo nền thực tế phía sau thanh.
static BOOL ACGTabShowsDark(UIView *view) {
    if (ACGTabBarGlassMode() != 2) {   // thanh không bị AutoAC ép giao diện: theo đúng trait thanh đang hiển thị (YouTube tự đặt tối ở Short)
        UIUserInterfaceStyle barStyle = view.traitCollection.userInterfaceStyle;
        if (barStyle != UIUserInterfaceStyleUnspecified) return barStyle == UIUserInterfaceStyleDark;
    }
    // Thanh bị AutoAC ép giao diện tối (tab Short: ACGApplyBarDarkGlass đặt dark = YES dù app sáng) thì icon / nhãn phải trắng.
    // Trước đây ở đây chỉ theo APP nên Short + app sáng ra icon / nhãn ĐEN trên kính tối.
    UIView *forcedBar = ACGPivotBarOf(view);
    if (forcedBar != nil && forcedBar.overrideUserInterfaceStyle == UIUserInterfaceStyleDark) return YES;
    // Kính lỏng ở tab Short: nền phía sau luôn đen và YouTube đặt thanh sang tối → icon thêm (Xem sau…) phải trắng dù app đang sáng
    if (ACGBarShowsShorts(view)) return YES;
    if (view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) return YES;
    return ACGAppIsDark(view);
}

// Màu icon / nhãn thường của thanh tab: tối → trắng, sáng → đen
static UIColor *ACGTabInk(UIView *view) {
    return ACGTabShowsDark(view) ? UIColor.whiteColor : [UIColor colorWithWhite:0.06 alpha:1.0];
}

static UIColor *ACGNativeSiblingIconColor(UIView *view) {
    UIColor *ink = ACGTabInk(view);
    BOOL darkNow = ACGTabShowsDark(view);
    ACGNoteIconColor(darkNow ? AutoACT(@"tối") : AutoACT(@"sáng"), darkNow ? AutoACT(@"chế độ tối: kính tối, icon trắng") : AutoACT(@"chế độ sáng: kính trong, icon đen"), ink);
    return ink;
}

static const void *ACGNativeImageHiddenByUsKey = &ACGNativeImageHiddenByUsKey;
NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSString *> *> *gACGExtraDump;   // "Short"/"thường" → tab → trạng thái lần cuối

static void ACGRecordExtraTab(UIView *view, NSString *token, NSString *note) {
    NSString *page = ACGBarShowsShorts(view) ? @"Short" : @"thường";
    if (gACGExtraDump == nil) gACGExtraDump = [NSMutableDictionary dictionary];
    NSMutableDictionary *bucket = gACGExtraDump[page];
    if (bucket == nil) { bucket = [NSMutableDictionary dictionary]; gACGExtraDump[page] = bucket; }
    UIImageView *icon = (UIImageView *)[view viewWithTag:ACGExtraIconTag];
    NSString *line;
    if (icon != nil) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        [icon.tintColor getRed:&r green:&g blue:&b alpha:&a];
        UIImageView *nativeImage = ACGFindImageView(view);
        line = [NSString stringWithFormat:AutoACT(@"%@ · icon %.0fx%.0f tại %.0f,%.0f · ẩn %d · mờ %.2f · màu %.0f,%.0f,%.0f · có ảnh %d · nằm trong cửa sổ %d · ô gốc ẩn %d · ô mờ %.2f"),
                note ?: AutoACT(@"vẽ icon"), icon.bounds.size.width, icon.bounds.size.height, icon.frame.origin.x, icon.frame.origin.y,
                icon.hidden, icon.alpha, r * 255, g * 255, b * 255, icon.image != nil, icon.window != nil,
                nativeImage.hidden, view.alpha];
    } else {
        line = note ?: AutoACT(@"không có icon thay thế");
    }
    bucket[token.length ? token : @"?"] = line;
}

// Vị trí icon và nhãn thật của một tab gốc cùng thanh, dùng làm mốc căn cho tab phụ
static BOOL ACGNativeTabRows(UIView *view, CGRect *iconFrame, CGRect *labelFrame) {
    for (UIView *sibling in view.superview.subviews) {
        if (sibling == view || ![NSStringFromClass(sibling.class) containsString:@"PivotBarItemView"]) continue;
        if ([sibling viewWithTag:ACGExtraIconTag] != nil) continue;   // bỏ qua tab phụ khác
        UIButton *button = nil;
        @try { button = [sibling valueForKey:@"navigationButton"]; } @catch (__unused NSException *exception) {}
        if (![button isKindOfClass:UIButton.class]) continue;
        UILabel *label = button.titleLabel;
        UIImageView *image = button.imageView;
        if (label.hidden || label.alpha < 0.01 || label.text.length == 0 || CGRectIsEmpty(label.frame) ||
            image == nil || image.hidden || CGRectIsEmpty(image.frame)) continue;
        *iconFrame = [button convertRect:image.frame toView:view];
        *labelFrame = [button convertRect:label.frame toView:view];
        return YES;
    }
    return NO;
}

static NSDictionary *ACGTabEntry(NSString *token);
static NSString *ACGTabDisplayName(NSDictionary *entry);

static void ACGLayoutTabIconAndLabel(UIView *view, UIView *icon, UILabel *label, BOOL hideLabel) {
    CGFloat width = CGRectGetWidth(view.bounds);
    CGFloat height = CGRectGetHeight(view.bounds);
    CGFloat size = 24.0;
    CGFloat labelHeight = ceil(label.font.lineHeight);
    CGFloat iconY = hideLabel ? (height - size) * 0.5 : (height - size - 2.0 - labelHeight) * 0.5;
    CGFloat labelY = iconY + size + 2.0;
    CGRect nativeIcon = CGRectZero;
    CGRect nativeLabel = CGRectZero;
    if (!hideLabel && ACGNativeTabRows(view, &nativeIcon, &nativeLabel)) {
        iconY = CGRectGetMidY(nativeIcon) - size * 0.5;
        labelY = CGRectGetMinY(nativeLabel);
        labelHeight = CGRectGetHeight(nativeLabel);
    }
    icon.frame = CGRectMake((width - size) * 0.5, iconY, size, size);
    label.frame = CGRectMake(0.0, labelY, width, labelHeight);
}

// Vẽ sẵn màu vào ảnh icon tab phụ (AlwaysOriginal): không phụ thuộc tintColor / tintAdjustmentMode / lớp kính phía trên đè màu,
// nên icon luôn đúng màu `ink` như ô gốc. Ảnh mẫu (template) được nhớ lại để đổi màu bất cứ lúc nào.
static const void *ACGExtraTemplateKey = &ACGExtraTemplateKey;
static const void *ACGExtraPaintedInkKey = &ACGExtraPaintedInkKey;
static void ACGPaintExtraIcon(UIImageView *icon, UIImage *templateImage, UIColor *ink) {
    if (templateImage != nil) objc_setAssociatedObject(icon, ACGExtraTemplateKey, templateImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIImage *base = objc_getAssociatedObject(icon, ACGExtraTemplateKey);
    if (base == nil || ink == nil) return;
    UIColor *painted = objc_getAssociatedObject(icon, ACGExtraPaintedInkKey);
    if (templateImage == nil && painted != nil && [painted isEqual:ink]) return;
    objc_setAssociatedObject(icon, ACGExtraPaintedInkKey, ink, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    icon.image = [base imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal];
    icon.tintColor = ink;
}

static void ACGApplyExtraTabIcon(UIView *view) {
    NSString *token = ACGCanonicalTabToken(ACGTabToken(view));
    NSDictionary *config = ACGExtraTabIcon(token);
    if (config == nil) {
        UILabel *nativeLabel = ACGFindNativeLabel(view);
        NSString *hint = [[NSString stringWithFormat:@"%@ %@ %@ %@",
            nativeLabel.text ?: @"", view.accessibilityLabel ?: @"",
            view.accessibilityIdentifier ?: @"", view.description ?: @""] lowercaseString];
        NSDictionary *aliases = @{
            @"music": @[@"music"],
            @"live": @[@"live"],
            @"gaming": @[@"gaming"],
            @"news": @[@"news"],
            @"sports": @[@"sports"],
            @"learning": @[@"learning"],
            @"fashion": @[@"fashion"],
            @"playlists": @[@"playlists", @"playlist"],
            @"history": @[@"history"],
            @"notifications": @[@"notifs", @"notifications"],
            @"watchlater": @[@"wlater", @"watch later"],
            @"posts": @[@"posts", @"post"]
        };
        for (NSString *candidate in aliases) {
            for (NSString *alias in aliases[candidate]) {
                if ([hint containsString:alias]) {
                    token = candidate;
                    config = ACGExtraTabIcon(token);
                    break;
                }
            }
            if (config != nil) break;
        }
    }
    if (config != nil && [token isEqualToString:@"subscriptions"]) {   // tab Đăng ký gốc giữ icon gốc; tab do AutoAC thêm cũng dùng icon gốc của YouTube nếu tìm được mã
        id r = nil;
        @try { r = [view valueForKey:@"renderer"]; } @catch (__unused NSException *e) {}
        id nested = ACGValue(r, @"pivotBarItemRenderer");
        BOOL built = objc_getAssociatedObject(r, ACGBuiltTabKey) != nil || (nested != nil && objc_getAssociatedObject(nested, ACGBuiltTabKey) != nil);
        if (!built || ACGSubscriptionsIconType() > 0) config = nil;
    }
    NSString *extraHideKey = config != nil ? ACGExtraHideKey(token) : nil;
    NSString *dropReason = nil;
    if (config != nil && (extraHideKey.length == 0 || ACGFeatureEnabled(extraHideKey))) {
        config = nil;   // tab phụ đang ẩn: đây là tab gốc (vd. Tạo) bị nhận nhầm
        dropReason = AutoACT(@"bỏ: khoá ẩn của tab này đang bật (coi là tab gốc)");
    }
    BOOL extraSelected = config != nil && ACGPivotItemSelected(view);
    if (config != nil && ACGAssetImage(config[extraSelected ? @"selectedAsset" : @"normalAsset"],
                                       config[extraSelected ? @"selectedSymbol" : @"normalSymbol"]) == nil) {
        config = nil;   // không có icon thay thế thì giữ icon gốc, không vẽ vòng tròn rỗng
        dropReason = AutoACT(@"bỏ: thiếu ảnh icon thay thế");
    }
    if (config == nil) {
        [[view viewWithTag:ACGExtraIconTag] removeFromSuperview];
        [[view viewWithTag:ACGExtraLabelTag] removeFromSuperview];
        UIImageView *hiddenNative = ACGFindImageView(view);
        if (hiddenNative != nil && [objc_getAssociatedObject(hiddenNative, ACGNativeImageHiddenByUsKey) boolValue]) {
            hiddenNative.hidden = NO;   // đã bỏ icon thay thế thì trả lại icon gốc, không để ô trống
            objc_setAssociatedObject(hiddenNative, ACGNativeImageHiddenByUsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (dropReason != nil) ACGRecordExtraTab(view, token, dropReason);
        return;
    }
    UIImageView *nativeImage = ACGFindImageView(view);
    if (nativeImage != nil) {
        nativeImage.hidden = YES;
        objc_setAssociatedObject(nativeImage, ACGNativeImageHiddenByUsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIImageView *icon = (UIImageView *)[view viewWithTag:ACGExtraIconTag];
    if (icon == nil) {
        icon = [[UIImageView alloc] initWithFrame:CGRectZero];
        icon.tag = ACGExtraIconTag;
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.userInteractionEnabled = NO;
        [view addSubview:icon];
    }
    BOOL selected = ACGPivotItemSelected(view);
    NSString *asset = config[selected ? @"selectedAsset" : @"normalAsset"];
    NSString *symbol = config[selected ? @"selectedSymbol" : @"normalSymbol"];
    UIImage *image = ACGAssetImage(asset, symbol);
    if (image == nil) {
        image = [UIImage systemImageNamed:@"circle"];
    }
    UIImage *templateImage = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    icon.image = templateImage;
    (void)ACGNativeSiblingIconColor(view);   // chỉ để ghi chẩn đoán
    // Màu động: thanh đã bị ép sáng/tối khớp app (hoặc theo YouTube ở Short) nên trait của icon luôn đúng, không phải tính lại sau
    // Cùng màu với ô gốc (ACGForceWhiteNativeIcon dùng đúng ACGTabInk): màu động theo trait của icon từng làm tab thêm bị đen ở Short khi trait thanh và giao diện app lệch nhau
    UIColor *foreground = ACGTabInk(view);
    icon.tintColor = foreground;
    ACGPaintExtraIcon(icon, templateImage, foreground);
    icon.hidden = NO;
    icon.alpha = 1.0;
    if (view.subviews.lastObject != icon) [view bringSubviewToFront:icon];
    UILabel *nativeLabel = ACGFindNativeLabel(view);
    UILabel *label = (UILabel *)[view viewWithTag:ACGExtraLabelTag];
    NSString *title = nativeLabel.text.length != 0
        ? nativeLabel.text : label.text;
    if (title.length == 0) {   // YouTube bản mới bỏ tiêu đề của ô: lấy tên từ danh mục tab của AutoAC
        NSDictionary *entry = ACGTabEntry(token);
        if (entry) title = ACGTabDisplayName(entry);
    }
    // Không có chữ nào để hiện (hoặc người dùng tắt nhãn): icon nằm giữa ô thay vì sát mép trên
    BOOL hideLabel = ACGTabLabelsHidden(view) || title.length == 0;
    UIFont *font = nativeLabel.font ?: label.font;
    if (nativeLabel != nil) {
        nativeLabel.text = @"";
        nativeLabel.hidden = YES;
        nativeLabel.alpha = 0.0;
    }
    if (label == nil) {
        label = [[UILabel alloc] initWithFrame:CGRectZero];
        label.tag = ACGExtraLabelTag;
        label.textAlignment = NSTextAlignmentCenter;
        label.userInteractionEnabled = NO;
        [view addSubview:label];
    }
    label.text = title;
    // Cỡ chữ nhãn tab phụ: như nhãn gốc (~10 pt), không để cỡ lạ của ô gốc làm chữ "Xem sau" phình to
    CGFloat labelSize = font != nil ? MIN(MAX(font.pointSize, 9.0), 10.5) : 10.0;
    label.font = font != nil ? [font fontWithSize:labelSize] : [UIFont systemFontOfSize:10.0 weight:UIFontWeightMedium];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    label.textColor = icon.tintColor;
    label.hidden = hideLabel;
    label.alpha = hideLabel ? 0.0 : 1.0;
    ACGLayoutTabIconAndLabel(view, icon, label, hideLabel);
    ACGRecordExtraTab(view, token, nil);
}
static const void *ACGNativeTextColorAssociation = &ACGNativeTextColorAssociation;
static const void *ACGNativeIconAssociation = &ACGNativeIconAssociation;
static IMP OriginalPivotLabelSetTextColor;
static NSInteger ACGTintMode;
static UIColor *ACGTintColor;
static UIImageView *ACGFindPhotoView(UIView *view);

static BOOL ACGRefreshTabTint(void) {
    NSInteger mode = [ACGPreferenceObject(ACGTintModeKey) integerValue];
    id stored = ACGPreferenceObject(ACGTintColorKey);
    NSString *value = [[([stored isKindOfClass:NSString.class] ? stored : @"#0A84FF")
        stringByReplacingOccurrencesOfString:@"#" withString:@""] uppercaseString];
    unsigned int rgb = 0x0A84FF;
    if (value.length == 6) [[NSScanner scannerWithString:value] scanHexInt:&rgb];
    UIColor *color = [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                                     green:((rgb >> 8) & 0xFF) / 255.0
                                      blue:(rgb & 0xFF) / 255.0
                                     alpha:1.0];
    BOOL changed = mode != ACGTintMode || ![color isEqual:ACGTintColor];
    ACGTintMode = mode;
    ACGTintColor = color;
    return changed;
}

static void ACGSetLabelColor(UILabel *label, UIColor *color) {
    if (color == nil || [label.textColor isEqual:color]) return;
    if (OriginalPivotLabelSetTextColor != NULL) {
        ((void (*)(id, SEL, id))OriginalPivotLabelSetTextColor)(label, @selector(setTextColor:), color);
    } else {
        label.textColor = color;
    }
}

static void ACGPivotLabelSetTextColor(UILabel *receiver, SEL selector, UIColor *color) {
    if (ACGTintMode != 0) {
        UIView *item = ACGPivotItemAncestor(receiver);
        if (item != nil) {
            objc_setAssociatedObject(receiver, ACGNativeTextColorAssociation, color,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (ACGPivotItemSelected(item)) color = ACGTintColor;
        }
    }
    if (OriginalPivotLabelSetTextColor != NULL) {
        ((void (*)(id, SEL, id))OriginalPivotLabelSetTextColor)(receiver, selector, color);
    }
}

static void ACGCollectLabels(UIView *view, NSMutableArray<UILabel *> *labels) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:UILabel.class]) [labels addObject:(UILabel *)subview];
        ACGCollectLabels(subview, labels);
    }
}

static void ACGApplyTabTint(UIView *item) {
    BOOL tinted = ACGTintMode != 0 && ACGPivotItemSelected(item);
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    ACGCollectLabels(item, labels);
    for (UILabel *label in labels) {
        if (label.tag == ACGExtraLabelTag) {
            // Nhãn tab phụ do AutoAC tự vẽ: màu theo icon (hoặc màu tab chọn). Trước đây nó bị coi như nhãn gốc nên
            // màu lần đầu (có thể là đen lúc sáng) bị nhớ rồi áp lại mãi, kể cả khi sang Short
            UIImageView *own = (UIImageView *)[item viewWithTag:ACGExtraIconTag];
            UIColor *want = (tinted && ACGTintMode != 0) ? ACGTintColor : own.tintColor;
            if (want != nil && ![label.textColor isEqual:want]) label.textColor = want;
            continue;
        }
        UIColor *native = objc_getAssociatedObject(label, ACGNativeTextColorAssociation);
        if (ACGTintMode == 0) {
            if (native == nil) continue;
            objc_setAssociatedObject(label, ACGNativeTextColorAssociation, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ACGSetLabelColor(label, native);
            continue;
        }
        if (native == nil && label.textColor != nil && ![label.textColor isEqual:ACGTintColor]) {
            native = label.textColor;
            objc_setAssociatedObject(label, ACGNativeTextColorAssociation, native,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        ACGSetLabelColor(label, tinted ? ACGTintColor : native);
    }
    BOOL avatar = [ACGPivotItemIdentifier(item) isEqualToString:@"FElibrary"] &&
        ACGFindPhotoView(item) != nil;
    BOOL tintIcon = tinted && ACGTintMode == 2 && !avatar;
    for (NSNumber *tag in @[@0x59414345, @(ACGExtraIconTag)]) {
        UIView *custom = [item viewWithTag:tag.integerValue];
        if (![custom isKindOfClass:UIImageView.class]) continue;
        if (tag.integerValue == ACGExtraIconTag) {
            // Icon tab phụ được vẽ sẵn màu vào ảnh (AlwaysOriginal) nên đổi tintColor không có tác dụng: phải vẽ lại ảnh,
            // nếu không tab phụ đang chọn không lên màu tab chọn và khi bỏ chọn vẫn giữ màu cũ
            ACGPaintExtraIcon((UIImageView *)custom, nil, tintIcon ? ACGTintColor : ACGTabInk(item));
        } else if (tintIcon) {
            custom.tintColor = ACGTintColor;
        }
    }
    UIImageView *icon = ACGFindImageView(item);
    NSArray *native = icon != nil ? objc_getAssociatedObject(icon, ACGNativeIconAssociation) : nil;
    if (native == nil) return;
    objc_setAssociatedObject(icon, ACGNativeIconAssociation, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (icon.image == native[1]) icon.image = native[0];
    icon.tintColor = native[2];
}

static IMP OriginalIconTintSelected;

static UIColor *ACGIconTintSelected(UIView *receiver, SEL selector) {
    if (ACGTintMode == 2 && ![ACGPivotItemIdentifier(receiver) isEqualToString:@"FElibrary"]) {
        return ACGTintColor;
    }
    return OriginalIconTintSelected == NULL ? nil
        : ((id (*)(id, SEL))OriginalIconTintSelected)(receiver, selector);
}

static void ACGRestyleSelectedTab(UIView *item) {
    SEL setter = NSSelectorFromString(@"setSelected:");
    if (!ACGPivotItemSelected(item) || ![item respondsToSelector:setter]) return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(item, setter, YES);
}

// Chế độ tối: nền thanh tab là kính tối nên icon và nhãn gốc trắng; chế độ sáng: kính trong, icon và nhãn đen. Chỉ ô đang chọn
// khi người dùng bật màu nhấn riêng thì dùng màu đó; ô ảnh đại diện (Bạn) giữ nguyên ảnh.
static void ACGForceWhiteNativeIcon(UIView *item) {
    UIImageView *extraIcon = (UIImageView *)[item viewWithTag:ACGExtraIconTag];
    if (extraIcon != nil) {
        // Tab phụ: icon do AutoAC tự vẽ, không ai đổi màu lại khi vào/ra Short hay đổi sáng/tối (trước đây bị bỏ qua → kẹt màu đen).
        // Nay đổi màu cùng lúc và cùng hàm màu với các ô gốc, nên luôn khớp với chúng.
        UIColor *want = (ACGTintMode == 2 && ACGPivotItemSelected(item)) ? ACGTintColor : ACGTabInk(item);
        if (![extraIcon.tintColor isEqual:want]) extraIcon.tintColor = want;
        BOOL inkChanged = ![want isEqual:objc_getAssociatedObject(extraIcon, ACGExtraPaintedInkKey)];
        ACGPaintExtraIcon(extraIcon, nil, want);
        if (inkChanged) ACGRecordExtraTab(item, ACGCanonicalTabToken(ACGTabToken(item)), AutoACT(@"tô lại"));
        if (ACGTintMode == 0) {
            UIColor *ink = ACGTabInk(item);
            NSMutableArray<UILabel *> *extraLabels = [NSMutableArray array];
            ACGCollectLabels(item, extraLabels);
            for (UILabel *l in extraLabels) ACGSetLabelColor(l, ink);
        }
        return;
    }
    if ([ACGPivotItemIdentifier(item) isEqualToString:@"FElibrary"] && ACGFindPhotoView(item) != nil) return;
    BOOL tinted = ACGTintMode == 2 && ACGPivotItemSelected(item);
    UIColor *ink = ACGTabInk(item);   // chế độ tối: trắng; chế độ sáng: đen
    UIColor *want = tinted ? ACGTintColor : ink;
    UIImageView *iv = ACGFindImageView(item);
    if (iv != nil && iv.image != nil) {
        if (iv.image.renderingMode != UIImageRenderingModeAlwaysTemplate) iv.image = [iv.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        if (![iv.tintColor isEqual:want]) iv.tintColor = want;
    }
    if (ACGTintMode == 0) {
        NSMutableArray<UILabel *> *labels = [NSMutableArray array];
        ACGCollectLabels(item, labels);
        for (UILabel *label in labels) if (label.tag != ACGExtraLabelTag) ACGSetLabelColor(label, ink);
    }
}

// Thanh kính lỏng: bật "Hiện nhãn tab" mà YouTube vẫn để nhãn ẩn / mờ (nhãn có chữ) thì hiện lại. Chỉ chạy ở thanh nổi, bỏ qua nhãn tab thêm do AutoAC vẽ.
static void ACGShowFloatingLabels(UIView *item) {
    static Class floatingClass;
    if (floatingClass == Nil) floatingClass = NSClassFromString(@"YTFloatingPivotBarView");
    if (floatingClass == Nil) return;
    UIView *bar = item.superview;
    while (bar != nil && ![bar isKindOfClass:floatingClass]) bar = bar.superview;
    if (bar == nil) return;
    if ([item viewWithTag:ACGExtraIconTag] != nil) return;   // tab thêm (Xem sau, Lịch sử…) tự vẽ nhãn riêng, nhãn gốc phải luôn ẩn: hiện lại sẽ bị ẩn ngay → lặp mỗi lần bố cục
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    ACGCollectLabels(item, labels);
    for (UILabel *label in labels) {
        if (label.tag == ACGExtraLabelTag || label.text.length == 0) continue;
        if (label.hidden || label.alpha < 0.01) {
            label.hidden = NO;
            label.alpha = 1.0;
            AutoACEvent(AutoACT(@"nhãn tab \"%@\" đang ẩn ở thanh nổi: hiện lại"), label.text);
        }
    }
}
static NSString *ACGFallbackTitle(UIView *item) {
    NSString *ident = ACGPivotItemIdentifier(item);
    if ([ident isEqualToString:@"FEwhat_to_watch"]) return AutoACT(@"Trang chủ");
    if ([ident isEqualToString:@"FEshorts"]) return @"Shorts";
    if ([ident isEqualToString:@"FEsubscriptions"]) return AutoACT(@"Kênh đăng ký");
    if ([ident isEqualToString:@"FElibrary"]) return AutoACT(@"Bạn");
    // các ô còn lại (nút + Tạo, tab phụ…): lấy tên trong danh mục tab của AutoAC để nhãn không bị thiếu khi bật nhãn
    NSString *canon = ACGCanonicalTabToken(ident.lowercaseString ?: @"");
    NSDictionary *entry = canon.length ? ACGTabEntry(canon) : nil;
    if (entry) return ACGTabDisplayName(entry);
    return nil;
}

static void ACGEnsureFallbackLabel(UIView *item, BOOL show) {
    UILabel *own = (UILabel *)[item viewWithTag:ACGFallbackLabelTag];
    UIButton *button = nil;
    @try { button = [item valueForKey:@"navigationButton"]; } @catch (__unused NSException *e) {}
    NSString *title = nil;
    if (show && [item viewWithTag:ACGExtraIconTag] == nil && [button isKindOfClass:UIButton.class] &&
        button.titleLabel.text.length == 0 && (ACGFindNativeLabel(item) == nil || ACGFindNativeLabel(item) == own || ACGFindNativeLabel(item).text.length == 0)) {
        static Class floatingClass;
        if (floatingClass == Nil) floatingClass = NSClassFromString(@"YTFloatingPivotBarView");
        UIView *bar = item.superview;
        while (bar != nil && floatingClass != Nil && ![bar isKindOfClass:floatingClass]) bar = bar.superview;
        if (bar != nil) title = ACGFallbackTitle(item);
    }
    if (title.length == 0) {
        if (own) { [own removeFromSuperview]; button.transform = CGAffineTransformIdentity; }
        return;
    }
    if (!own) {
        own = [[UILabel alloc] init];
        own.tag = ACGFallbackLabelTag;
        own.textAlignment = NSTextAlignmentCenter;
        own.userInteractionEnabled = NO;
        own.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightMedium];
        own.adjustsFontSizeToFitWidth = YES;
        own.minimumScaleFactor = 0.7;
        [item addSubview:own];
        AutoACEvent(AutoACT(@"nhãn tab %@: YouTube không đưa tiêu đề, AutoAC tự vẽ \"%@\""), ACGPivotItemIdentifier(item), title);
    }
    CGFloat height = CGRectGetHeight(item.bounds), width = CGRectGetWidth(item.bounds);
    CGFloat labelHeight = ceil(own.font.lineHeight);
    own.text = title;
    own.frame = CGRectMake(2.0, height - labelHeight - 4.0, MAX(width - 4.0, 10.0), labelHeight);
    BOOL tinted = ACGTintMode != 0 && ACGPivotItemSelected(item) && ACGTintColor != nil;
    own.textColor = tinted ? ACGTintColor : ACGTabInk(item);
    own.hidden = NO;
    own.alpha = 1.0;
    CGAffineTransform up = CGAffineTransformMakeTranslation(0.0, -(labelHeight + 2.0) * 0.5);   // icon lên một nửa chiều cao nhãn để cân với chữ
    if (!CGAffineTransformEqualToTransform(button.transform, up)) button.transform = up;
}

static void ACGAttachHomeHold(UIView *item);

static void ACGApplyPivotItemPresentation(UIView *view) {
    ACGAttachHomeHold(view);
    BOOL hideLabels = ACGTabLabelsHidden(view);
    ACGSetLabelsHidden(view, hideLabels);
    if (!hideLabels) ACGShowFloatingLabels(view);
    ACGApplyExtraTabIcon(view);
    ACGEnsureFallbackLabel(view, !hideLabels);
    ACGCenterPivotIcon(view, hideLabels);
    ACGApplyTabTint(view);
    ACGForceWhiteNativeIcon(view);
}

// Màu icon tab phụ theo các ô gốc, mà YouTube đổi màu ô gốc chậm hơn một nhịp khi vào/ra Short hoặc đổi sáng/tối:
// tính lại ngay rồi tính lại sau 0,12 s và 0,4 s cho mọi tab phụ trên thanh
static const void *ACGRecolorStampAssociation = &ACGRecolorStampAssociation;

void ACGRecolorExtraTabs(UIView *anyItem) {
    UIView *bar = anyItem;
    while (bar != nil && !ACGIsPivotBarView(bar)) bar = bar.superview;
    if (bar == nil) return;
    CFTimeInterval now = CACurrentMediaTime();   // mỗi ô đều báo đổi trait: gộp lại, 0,05 s chỉ tính một lần
    if (now - [objc_getAssociatedObject(bar, ACGRecolorStampAssociation) doubleValue] < 0.05) return;
    objc_setAssociatedObject(bar, ACGRecolorStampAssociation, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakBar = bar;
    void (^run)(void) = ^{
        UIView *strong = weakBar;
        if (strong == nil || strong.window == nil) return;
        NSMutableArray<UIView *> *items = [NSMutableArray array];
        ACGCollectPivotItems(strong, items);
        // mọi ô (cả ô gốc Trang chủ, Kênh đăng ký, Xem sau…): YouTube đặt lại màu icon gốc sau ta khi vào/ra Short nên phải tính lại, không chỉ tab phụ
        for (UIView *item in items) ACGApplyPivotItemPresentation(item);
    };
    run();
    for (NSNumber *delay in @[@0.12, @0.4, @1.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), run);
    }
}

static void ACGPivotButtonLayout(UIView *receiver, SEL selector) {
    if (OriginalPivotButtonLayout != NULL) {
        ((void (*)(id, SEL))OriginalPivotButtonLayout)(receiver, selector);
    }
    if (ACGTintMode != 0) {
        UIView *tintItem = ACGPivotItemAncestor(receiver);
        if (tintItem != nil) ACGApplyTabTint(tintItem);
    }
    UIView *item = ACGPivotItemAncestor(receiver);
    if (item == nil || CGRectIsEmpty(item.bounds) || !ACGTabLabelsHidden(item)) return;
    ACGSetLabelsHidden(receiver, YES);
    UIImageView *icon = nil;
    for (UIView *child in receiver.subviews) {
        if (![child isKindOfClass:UIImageView.class] || child.hidden ||
            CGRectGetWidth(child.bounds) < 12.0 ||
            CGRectGetHeight(child.bounds) < 12.0) {
            continue;
        }
        icon = (UIImageView *)child;
        break;
    }
    if (icon == nil) return;
    CGPoint target = [item convertPoint:CGPointMake(CGRectGetMidX(item.bounds),
                                                    CGRectGetMidY(item.bounds))
                                  toView:receiver];
    icon.center = target;
}

static BOOL ACGContainsCreateText(NSString *value) {
    NSString *text = value.lowercaseString;
    return [text containsString:@"create"] ||
        [text containsString:@"upload"] ||
        [text containsString:@"add video"];
}

static void ACGHideCreateViews(UIView *view) {
    BOOL hideCreate = [NSUserDefaults.standardUserDefaults boolForKey:@"ACG.Preference.Tabs.Hidden.Create"];
    for (UIView *subview in view.subviews) {
        NSString *label = subview.accessibilityLabel;
        NSString *identifier = subview.accessibilityIdentifier;
        NSString *className = NSStringFromClass(subview.class);
        if (hideCreate &&
            (ACGContainsCreateText(label) ||
             ACGContainsCreateText(identifier) ||
             ACGContainsCreateText(className))) {
            subview.hidden = YES;
            subview.userInteractionEnabled = NO;
        }
        ACGHideCreateViews(subview);
    }
}


// Kiểu thanh tab: 0 = tắt, 2 = Kính lỏng (dock kính tối kèm thấu kính; chỉ một đường kích hoạt duy nhất, theo công tắc "Bật kính lỏng").
NSInteger ACGTabBarGlassMode(void) {
    if (gSafeLevel >= 1) return 0;   // chế độ an toàn: tắt toàn bộ kính lỏng
    if (NSClassFromString(@"UIGlassEffect") == Nil) return 0;
    return [kPrefs boolForKey:kGlassTopKey] ? 2 : 0;
}

static IMP ACGOrigYouTubeGlass;
static IMP ACGOrigYouTubeGlassImpl;
static IMP ACGOrigGlassAvailable;
static IMP ACGOrigGlassCompute;
static IMP ACGOrigPivotGlassEffect;
static IMP ACGOrigPivotGlassEffectStyle;

static BOOL ACGForcedYouTubeGlass(IMP original, id receiver, SEL selector) {
    NSInteger mode = ACGTabBarGlassMode();
    BOOL value = original != NULL ? ((BOOL (*)(id, SEL))original)(receiver, selector) : NO;
    ACGDebugLog(@"glass", @"%@ %@ original=%d mode=%ld", NSStringFromClass(object_getClass(receiver)),
                   NSStringFromSelector(selector), value, (long)mode);
    if (mode == 2 && NSClassFromString(@"UIGlassEffect") != Nil) return YES;
    return value;
}

static BOOL ACGYouTubeGlass(id receiver, SEL selector) {
    return ACGForcedYouTubeGlass(ACGOrigYouTubeGlass, receiver, selector);
}

static BOOL ACGYouTubeGlassImpl(id receiver, SEL selector) {
    return ACGForcedYouTubeGlass(ACGOrigYouTubeGlassImpl, receiver, selector);
}

static BOOL ACGGlassAvailableValue(IMP original, id receiver, SEL selector) {
    BOOL value = original != NULL ? ((BOOL (*)(id, SEL))original)(receiver, selector) : NO;
    ACGDebugLog(@"glass", @"M3CLiquidGlass %@ original=%d", NSStringFromSelector(selector), value);
    if (ACGTabBarGlassMode() == 2 && NSClassFromString(@"UIGlassEffect") != Nil) return YES;
    return value;
}

static BOOL ACGGlassAvailable(id receiver, SEL selector) {
    return ACGGlassAvailableValue(ACGOrigGlassAvailable, receiver, selector);
}

static BOOL ACGGlassCompute(id receiver, SEL selector) {
    return ACGGlassAvailableValue(ACGOrigGlassCompute, receiver, selector);
}

static id ACGPivotGlassValue(id value, SEL selector) {
    NSInteger mode = ACGTabBarGlassMode();
    ACGDebugLog(@"glass", @"YTPivotBarView %@ effect=%@ mode=%ld", NSStringFromSelector(selector),
                   value != nil ? NSStringFromClass([value class]) : @"nil", (long)mode);
    return mode == 3 ? nil : value;
}

static id ACGPivotGlassEffect(id receiver, SEL selector) {
    id value = ((id (*)(id, SEL))ACGOrigPivotGlassEffect)(receiver, selector);
    return ACGPivotGlassValue(value, selector);
}

static id ACGPivotGlassEffectStyle(id receiver, SEL selector, NSInteger style) {
    id value = ((id (*)(id, SEL, NSInteger))ACGOrigPivotGlassEffectStyle)(receiver, selector, style);
    return ACGPivotGlassValue(value, selector);
}

static IMP ACGOrigFloatyBars;
static IMP ACGOrigFloatyBarsImpl;
static IMP ACGOrigFloatingStyle;
static IMP ACGOrigFloatingStyleImpl;
static IMP ACGOrigPivotSetFloatingStyle;

static BOOL ACGFloatyValue(IMP original, id receiver, SEL selector) {
    BOOL value = original != NULL ? ((BOOL (*)(id, SEL))original)(receiver, selector) : NO;
    NSInteger mode = ACGTabBarGlassMode();
    ACGDebugLog(@"glass", @"%@ %@ original=%d mode=%ld", NSStringFromClass(object_getClass(receiver)),
                   NSStringFromSelector(selector), value, (long)mode);
    if (mode == 2 && NSClassFromString(@"UIGlassEffect") != Nil) return YES;
    return value;
}

static BOOL ACGFloatyBars(id receiver, SEL selector) {
    return ACGFloatyValue(ACGOrigFloatyBars, receiver, selector);
}

static BOOL ACGFloatyBarsImpl(id receiver, SEL selector) {
    return ACGFloatyValue(ACGOrigFloatyBarsImpl, receiver, selector);
}

static long long ACGFloatingStyleValue(IMP original, id receiver, SEL selector) {
    long long value = original != NULL ? ((long long (*)(id, SEL))original)(receiver, selector) : 0;
    NSInteger mode = ACGTabBarGlassMode();
    ACGDebugLog(@"glass", @"%@ %@ original=%lld mode=%ld", NSStringFromClass(object_getClass(receiver)),
                   NSStringFromSelector(selector), value, (long)mode);
    if (mode == 2 && NSClassFromString(@"UIGlassEffect") != Nil) return 2;
    if (mode == 3) return 0;
    return value;
}

static long long ACGFloatingStyle(id receiver, SEL selector) {
    return ACGFloatingStyleValue(ACGOrigFloatingStyle, receiver, selector);
}

static long long ACGFloatingStyleImpl(id receiver, SEL selector) {
    return ACGFloatingStyleValue(ACGOrigFloatingStyleImpl, receiver, selector);
}

static void ACGPivotSetFloatingStyle(id receiver, SEL selector, long long style) {
    NSInteger mode = ACGTabBarGlassMode();
    if ((mode == 3) && style == 2) style = 0;
    ((void (*)(id, SEL, long long))ACGOrigPivotSetFloatingStyle)(receiver, selector, style);
}

static BOOL ACGMethodTypesMatch(Class cls, NSString *selector, BOOL meta, const char *prefix) {
    Method method = meta ? class_getClassMethod(cls, NSSelectorFromString(selector))
                         : class_getInstanceMethod(cls, NSSelectorFromString(selector));
    const char *types = method != NULL ? method_getTypeEncoding(method) : NULL;
    return types != NULL && strncmp(types, prefix, strlen(prefix)) == 0;
}

static IMP ACGOrigInfoDictionary;
static IMP ACGOrigInfoObject;

static NSDictionary *ACGInfoDictionary(NSBundle *self, SEL _cmd) {
    NSDictionary *info = ((id (*)(id, SEL))ACGOrigInfoDictionary)(self, _cmd);
    if (self != NSBundle.mainBundle || info[ACGDesignCompatibilityKey] == nil) return info;
    NSMutableDictionary *copy = [info mutableCopy];
    [copy removeObjectForKey:ACGDesignCompatibilityKey];
    return copy;
}

static id ACGInfoObject(NSBundle *self, SEL _cmd, NSString *key) {
    if (self == NSBundle.mainBundle && [key isEqualToString:ACGDesignCompatibilityKey]) {
        return nil;
    }
    return ((id (*)(id, SEL, id))ACGOrigInfoObject)(self, _cmd, key);
}

void ACGInstallLiquidGlassDesign(void) {
    gACGGlassHooked = YES;
    BOOL config = ACGMethodTypesMatch(NSClassFromString(@"YTColdConfig"),
        @"mainAppCoreClientIos27EnableLiquidGlass", NO, "B16") &&
        ACGInstallInstanceHook(@"YTColdConfig", @"mainAppCoreClientIos27EnableLiquidGlass",
            (IMP)ACGYouTubeGlass, &ACGOrigYouTubeGlass);
    BOOL impl = ACGMethodTypesMatch(NSClassFromString(@"YTColdConfigMainAppCoreClientImpl"),
        @"ios27EnableLiquidGlass", NO, "B16") &&
        ACGInstallInstanceHook(@"YTColdConfigMainAppCoreClientImpl", @"ios27EnableLiquidGlass",
            (IMP)ACGYouTubeGlassImpl, &ACGOrigYouTubeGlassImpl);
    BOOL available = ACGMethodTypesMatch(NSClassFromString(@"M3CLiquidGlass"),
        @"isLiquidGlassAvailable", YES, "B16") &&
        ACGInstallClassHook(@"M3CLiquidGlass", @"isLiquidGlassAvailable",
            (IMP)ACGGlassAvailable, &ACGOrigGlassAvailable);
    BOOL compute = ACGMethodTypesMatch(NSClassFromString(@"M3CLiquidGlass"),
        @"computeIsLiquidGlassAvailable", YES, "B16") &&
        ACGInstallClassHook(@"M3CLiquidGlass", @"computeIsLiquidGlassAvailable",
            (IMP)ACGGlassCompute, &ACGOrigGlassCompute);
    BOOL effect = ACGMethodTypesMatch(NSClassFromString(@"YTPivotBarView"), @"liquidGlassEffect", NO, "@16") &&
        ACGInstallInstanceHook(@"YTPivotBarView", @"liquidGlassEffect",
            (IMP)ACGPivotGlassEffect, &ACGOrigPivotGlassEffect);
    BOOL effectStyle = ACGMethodTypesMatch(NSClassFromString(@"YTPivotBarView"),
        @"liquidGlassEffectForPageStyle:", NO, "@24") &&
        ACGInstallInstanceHook(@"YTPivotBarView", @"liquidGlassEffectForPageStyle:",
            (IMP)ACGPivotGlassEffectStyle, &ACGOrigPivotGlassEffectStyle);
    BOOL floaty = ACGMethodTypesMatch(NSClassFromString(@"YTColdConfig"),
        @"mainAppCoreClientIosEnablePositionedFloatyBars", NO, "B16") &&
        ACGInstallInstanceHook(@"YTColdConfig", @"mainAppCoreClientIosEnablePositionedFloatyBars",
            (IMP)ACGFloatyBars, &ACGOrigFloatyBars);
    BOOL floatyImpl = ACGMethodTypesMatch(NSClassFromString(@"YTColdConfigMainAppCoreClientImpl"),
        @"iosEnablePositionedFloatyBars", NO, "B16") &&
        ACGInstallInstanceHook(@"YTColdConfigMainAppCoreClientImpl", @"iosEnablePositionedFloatyBars",
            (IMP)ACGFloatyBarsImpl, &ACGOrigFloatyBarsImpl);
    BOOL floatStyle = ACGMethodTypesMatch(NSClassFromString(@"YTColdConfig"),
        @"mainAppCoreClientIosFloatingBarStyle", NO, "q16") &&
        ACGInstallInstanceHook(@"YTColdConfig", @"mainAppCoreClientIosFloatingBarStyle",
            (IMP)ACGFloatingStyle, &ACGOrigFloatingStyle);
    BOOL floatStyleImpl = ACGMethodTypesMatch(NSClassFromString(@"YTColdConfigMainAppCoreClientImpl"),
        @"iosFloatingBarStyle", NO, "q16") &&
        ACGInstallInstanceHook(@"YTColdConfigMainAppCoreClientImpl", @"iosFloatingBarStyle",
            (IMP)ACGFloatingStyleImpl, &ACGOrigFloatingStyleImpl);
    BOOL pivotStyle = ACGMethodTypesMatch(NSClassFromString(@"YTPivotBarView"), @"setFloatingBarStyle:", NO, "v24") &&
        ACGInstallInstanceHook(@"YTPivotBarView", @"setFloatingBarStyle:",
            (IMP)ACGPivotSetFloatingStyle, &ACGOrigPivotSetFloatingStyle);
    ACGDownloadLog(@"glass", @"youtube glass hooks config=%d impl=%d available=%d compute=%d effect=%d style=%d "
                      "floaty=%d/%d floatStyle=%d/%d pivotStyle=%d mode=%ld",
                      config, impl, available, compute, effect, effectStyle, floaty, floatyImpl, floatStyle,
                      floatStyleImpl, pivotStyle, (long)ACGTabBarGlassMode());
    if (NSClassFromString(@"UIGlassEffect") == Nil) return;
    if (ACGTabBarGlassMode() != 2) return;   // giao diện kính lỏng tương thích toàn app đi cùng kiểu thanh tab Kính lỏng
    id info = (__bridge id)CFBundleGetInfoDictionary(CFBundleGetMainBundle());
    if ([info respondsToSelector:@selector(removeObjectForKey:)]) {
        @try {
            [info removeObjectForKey:ACGDesignCompatibilityKey];
        } @catch (__unused NSException *exception) {
        }
    }
    ACGInstallInstanceHook(@"NSBundle", @"infoDictionary",
        (IMP)ACGInfoDictionary, &ACGOrigInfoDictionary);
    ACGInstallInstanceHook(@"NSBundle", @"objectForInfoDictionaryKey:",
        (IMP)ACGInfoObject, &ACGOrigInfoObject);
}

static const void *ACGPivotBarSolidAssociation = &ACGPivotBarSolidAssociation;
static const void *ACGPivotBarFadedAssociation = &ACGPivotBarFadedAssociation;

static BOOL ACGViewContainsPivotItem(UIView *view) {
    static Class itemClass;
    if (itemClass == Nil) itemClass = NSClassFromString(@"YTPivotBarItemView");
    if (itemClass != Nil && [view isKindOfClass:itemClass]) return YES;
    for (UIView *subview in view.subviews) {
        if (ACGViewContainsPivotItem(subview)) return YES;
    }
    return NO;
}

void ACGCollectPivotItems(UIView *view, NSMutableArray<UIView *> *items) {
    static Class itemClass;
    if (itemClass == Nil) itemClass = NSClassFromString(@"YTPivotBarItemView");
    if (itemClass != Nil && [view isKindOfClass:itemClass]) {
        [items addObject:view];
        return;
    }
    for (UIView *subview in view.subviews) ACGCollectPivotItems(subview, items);
}

static NSHashTable<UIView *> *ACGPivotFadedViews(UIView *bar) {
    NSHashTable *faded = objc_getAssociatedObject(bar, ACGPivotBarFadedAssociation);
    if (faded == nil) {
        faded = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(bar, ACGPivotBarFadedAssociation, faded,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return faded;
}

static const void *ACGGlassLensMarkKey = &ACGGlassLensMarkKey;     // đặt trên chính thấu kính: các hàm phủ màu kính bỏ qua nó
static const void *ACGGlassLensBarKey = &ACGGlassLensBarKey;       // đặt trên thanh tab: trỏ tới thấu kính
static const void *ACGGlassLensTargetKey = &ACGGlassLensTargetKey; // khung đích gần nhất của thấu kính (NSValue)
static const void *ACGLensDragGestureKey = &ACGLensDragGestureKey;   // thanh tab: cử chỉ nhấn giữ; thấu kính: tab đang rê qua
static const void *ACGMiniStripSavedKey = &ACGMiniStripSavedKey;   // thanh tab: các lớp kính của YouTube đã tạm tắt khi thu gọn

UIVisualEffect *ACGMakeGlassEffect(BOOL interactive) {
    Class effectClass = NSClassFromString(@"UIGlassEffect");
    SEL styleSelector = NSSelectorFromString(@"effectWithStyle:");
    UIVisualEffect *effect = [effectClass respondsToSelector:styleSelector]
        ? ((id (*)(id, SEL, NSInteger))objc_msgSend)(effectClass, styleSelector, interactive ? 1 : 0)
        : [effectClass new];
    SEL interactiveSelector = NSSelectorFromString(@"setInteractive:");
    if (interactive && [effect respondsToSelector:interactiveSelector]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(effect, interactiveSelector, YES);
    }
    return effect;
}


UIView *ACGSelectedPivotItem(UIView *bar) {
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    ACGCollectPivotItems(bar, items);
    for (UIView *item in items) {
        if ([objc_getAssociatedObject(item, ACGTabSelectedAssociation) boolValue]) return item;
    }
    // Dự phòng (YouTube mới có thể không gọi setSelected: như trước, hoặc ô chọn sẵn từ lúc mở app): đọc trực tiếp thuộc tính selected của ô
    for (UIView *item in items) {
        BOOL sel = NO;
        @try { sel = [[item valueForKey:@"selected"] boolValue]; } @catch (__unused NSException *e) {}
        if (sel) return item;
    }
    return nil;
}

static NSArray<UIView *> *ACGSortedPivotItems(UIView *bar) {
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    ACGCollectPivotItems(bar, items);
    NSMutableArray<UIView *> *visible = [NSMutableArray array];
    for (UIView *item in items) {
        if (!item.hidden && CGRectGetWidth(item.bounds) > 0.0) [visible addObject:item];
    }
    [visible sortUsingComparator:^NSComparisonResult(UIView *left, UIView *right) {
        CGFloat a = CGRectGetMinX([left convertRect:left.bounds toView:bar]);
        CGFloat b = CGRectGetMinX([right convertRect:right.bounds toView:bar]);
        return a < b ? NSOrderedAscending : (a > b ? NSOrderedDescending : NSOrderedSame);
    }];
    return visible;
}


static const void *ACGPivotBarMinimizedAssociation = &ACGPivotBarMinimizedAssociation;
__weak UIView *ACGMinimizeBar;
BOOL ACGMinimizeEnabled;
static CGFloat ACGMinimizeProgress;

BOOL ACGBarMinimized(UIView *bar) {
    return bar != nil && [objc_getAssociatedObject(bar, ACGPivotBarMinimizedAssociation) boolValue];
}

void ACGBarSpring(NSTimeInterval response, CGFloat damping, NSTimeInterval delay,
                            dispatch_block_t animations, void (^completion)(BOOL)) {
    UIViewAnimationOptions options = UIViewAnimationOptionBeginFromCurrentState |
        UIViewAnimationOptionAllowUserInteraction;
    SEL spring = NSSelectorFromString(@"animateWithSpringDuration:bounce:initialSpringVelocity:delay:options:animations:completion:");
    if ([UIView respondsToSelector:spring]) {
        ((void (*)(id, SEL, NSTimeInterval, CGFloat, CGFloat, NSTimeInterval, UIViewAnimationOptions, id, id))objc_msgSend)(
            UIView.class, spring, response, 1.0 - damping, 0.0, delay, options, animations, completion);
    } else {
        [UIView animateWithDuration:response * 1.5 delay:delay usingSpringWithDamping:damping
              initialSpringVelocity:0.0 options:options animations:animations completion:completion];
    }
}

// ── Thu gọn thanh tab mặc định (không kính): thanh co lại thành một vòng tròn mờ chứa icon của tab đang chọn ──
static const void *ACGPlainMiniBgAssociation = &ACGPlainMiniBgAssociation;
static const void *ACGPlainMiniItemAssociation = &ACGPlainMiniItemAssociation;

static CGFloat ACGPlainMiniContentHeight(UIView *bar) {
    return MAX(CGRectGetHeight(bar.bounds) - bar.safeAreaInsets.bottom, 44.0);
}

static CGRect ACGPlainMiniCircle(UIView *bar) {
    CGFloat content = ACGPlainMiniContentHeight(bar);
    CGFloat size = MIN(48.0, content);
    return CGRectMake(16.0, (content - size) * 0.5, size, size);
}

static void ACGSetBarMinimized(UIView *bar, BOOL minimized);
static const void *ACGPlainMiniTapAssociation = &ACGPlainMiniTapAssociation;

@implementation ACGPlainMiniTap
- (void)tapped:(UITapGestureRecognizer *)tap {
    UIView *bar = tap.view;
    if (bar != nil && ACGBarMinimized(bar)) ACGSetBarMinimized(bar, NO);
}
@end

static void ACGPlainMiniEnsureBg(UIView *bar) {
    if (objc_getAssociatedObject(bar, ACGPlainMiniTapAssociation) == nil) {
        static ACGPlainMiniTap *target;
        if (target == nil) target = [ACGPlainMiniTap new];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:target action:@selector(tapped:)];
        tap.cancelsTouchesInView = NO;
        [bar addGestureRecognizer:tap];
        objc_setAssociatedObject(bar, ACGPlainMiniTapAssociation, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIVisualEffectView *bg = objc_getAssociatedObject(bar, ACGPlainMiniBgAssociation);
    if (bg != nil) {
        if (bg.superview != bar) [bar insertSubview:bg atIndex:0];
        if (ACGTabBarGlassMode() == 2 && ACGLiquidGlassAvailable() && [bg.effect isKindOfClass:NSClassFromString(@"UIGlassEffect") ?: NSObject.class]) {
            BOOL dark = ACGTabShowsDark(bar);   // vòng thu gọn theo giao diện như thanh tab: tối → kính tối, sáng → kính trong (Short: trắng)
            BOOL white = !dark && [objc_getAssociatedObject(bar, ACGBarWhitenedKey) boolValue];
            bg.contentView.backgroundColor = dark ? [UIColor colorWithWhite:0.0 alpha:ACGDarkScrimAlpha] : (white ? [UIColor colorWithWhite:1.0 alpha:ACGWhiteScrimAlpha] : nil);
            bg.overrideUserInterfaceStyle = dark ? UIUserInterfaceStyleDark : (white ? UIUserInterfaceStyleLight : UIUserInterfaceStyleUnspecified);
        }
        return;
    }
    if (ACGTabBarGlassMode() == 2 && ACGLiquidGlassAvailable()) {   // kiểu Kính lỏng: vòng tròn cũng là kính (tối ở chế độ tối, trong ở chế độ sáng)
        bg = [[UIVisualEffectView alloc] initWithEffect:ACGMakeGlassEffect(NO)];
        BOOL dark = ACGTabShowsDark(bar);
        bg.contentView.backgroundColor = dark ? [UIColor colorWithWhite:0.0 alpha:0.55] : nil;
        bg.overrideUserInterfaceStyle = dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;
    } else {
        bg = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    }
    bg.userInteractionEnabled = NO;
    bg.clipsToBounds = YES;
    bg.layer.cornerCurve = kCACornerCurveContinuous;
    bg.frame = CGRectMake(0, 0, CGRectGetWidth(bar.bounds), ACGPlainMiniContentHeight(bar));
    bg.alpha = 0.0;
    [bar insertSubview:bg atIndex:0];
    objc_setAssociatedObject(bar, ACGPlainMiniBgAssociation, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Icon của một tab (icon thay thế của tab phụ hoặc ảnh gốc): căn icon vào tâm vòng tròn thay vì căn cả ô, vì ô còn có nhãn bên dưới
static UIView *ACGPlainMiniIconView(UIView *item) {
    UIView *own = [item viewWithTag:ACGExtraIconTag];
    if (own != nil && !own.hidden && CGRectGetWidth(own.bounds) > 0.0) return own;
    UIImageView *image = ACGFindImageView(item);
    if (image != nil && !image.hidden && CGRectGetWidth(image.bounds) > 0.0) return image;
    return nil;
}

// Có icon / nhãn trong cây view này không (dùng để phân biệt lớp trang trí với phần chứa nội dung tab)
static BOOL ACGViewHasContent(UIView *view, int depth) {
    if ([view isKindOfClass:UIImageView.class] || [view isKindOfClass:UILabel.class]) return YES;
    if (depth <= 0) return NO;
    for (UIView *sub in view.subviews) if (ACGViewHasContent(sub, depth - 1)) return YES;
    return NO;
}

// Thu gọn: gỡ mọi lớp kính / nền của chính YouTube còn nằm trong thanh (viên thuốc rộng phía sau, viên chọn trong ô), chỉ để lại vòng tròn của AutoAC.
// Lớp kính được tắt bằng cách đặt effect = nil (các view con, tức icon, vẫn nguyên) và nhớ lại để trả khi mở ra; lớp trang trí không có icon / nhãn thì mờ đi.
static void ACGMiniStrip(UIView *view, UIView *skipA, NSMapTable<UIView *, NSDictionary *> *saved, NSHashTable<UIView *> *faded, int depth) {
    for (UIView *sub in view.subviews) {
        if (sub == skipA || objc_getAssociatedObject(sub, ACGGlassLensMarkKey) != nil) continue;
        if ([sub isKindOfClass:UIVisualEffectView.class]) {
            UIVisualEffectView *ev = (UIVisualEffectView *)sub;
            if (![saved objectForKey:ev] && ev.effect != nil) {
                [saved setObject:@{@"effect": ev.effect, @"bg": (id)(ev.contentView.backgroundColor ?: (id)NSNull.null)} forKey:ev];
                AutoACEvent(AutoACT(@"thu gọn: tắt lớp kính %@ %.0fx%.0f"), NSStringFromClass(ev.class), CGRectGetWidth(ev.bounds), CGRectGetHeight(ev.bounds));
            }
            if (ev.effect != nil) ev.effect = nil;
            if (ev.contentView.backgroundColor != nil) ev.contentView.backgroundColor = nil;
        } else if (!ACGViewHasContent(sub, 6) && !ACGViewContainsPivotItem(sub)) {
            if (sub.alpha > 0.0) { sub.alpha = 0.0; [faded addObject:sub]; }
            continue;
        } else if (![sub isKindOfClass:UIImageView.class] && ![sub isKindOfClass:UILabel.class]) {
            // ô / khối chứa icon mà tự vẽ viên thuốc (màu nền bo tròn hoặc viền): gỡ, nhớ để trả lại khi mở ra
            UIColor *c = sub.backgroundColor;
            BOOL hasBg = c != nil && CGColorGetAlpha(c.CGColor) > 0.01;
            BOOL hasBorder = sub.layer.borderWidth > 0.1;
            if ((hasBg || hasBorder) && ![saved objectForKey:sub]) {
                [saved setObject:@{@"bg": (id)(c ?: (id)NSNull.null), @"border": @(sub.layer.borderWidth)} forKey:sub];
                AutoACEvent(AutoACT(@"thu gọn: gỡ nền %@ %.0fx%.0f bán kính %.0f"), NSStringFromClass(sub.class), CGRectGetWidth(sub.bounds), CGRectGetHeight(sub.bounds), sub.layer.cornerRadius);
            }
            if ([saved objectForKey:sub]) {
                if (sub.backgroundColor != nil) sub.backgroundColor = nil;
                if (sub.layer.borderWidth > 0.0) sub.layer.borderWidth = 0.0;
            }
        }
        if (depth > 0) ACGMiniStrip(sub, skipA, saved, faded, depth - 1);
    }
}

static void ACGMiniRestoreEffects(UIView *bar) {
    NSMapTable<UIView *, NSDictionary *> *saved = objc_getAssociatedObject(bar, ACGMiniStripSavedKey);
    if (saved == nil) return;
    for (UIView *v in saved.keyEnumerator.allObjects) {
        NSDictionary *d = [saved objectForKey:v];
        id bg = d[@"bg"];
        UIColor *color = [bg isKindOfClass:UIColor.class] ? bg : nil;
        if ([v isKindOfClass:UIVisualEffectView.class] && d[@"effect"] != nil) {
            UIVisualEffectView *ev = (UIVisualEffectView *)v;
            ev.effect = d[@"effect"];
            ev.contentView.backgroundColor = color;
        } else {
            v.backgroundColor = color;
            v.layer.borderWidth = [d[@"border"] doubleValue];
        }
    }
    [saved removeAllObjects];
}

// Đặt trạng thái thu gọn / mở ra; dùng cả khi bố cục lại lúc đang thu gọn
static void ACGPlainMiniApply(UIView *bar, BOOL minimized) {
    UIVisualEffectView *bg = objc_getAssociatedObject(bar, ACGPlainMiniBgAssociation);
    UIView *selected = [objc_getAssociatedObject(bar, ACGPlainMiniItemAssociation) nonretainedObjectValue];
    NSHashTable<UIView *> *faded = ACGPivotFadedViews(bar);
    if (minimized && selected != nil) {
        CGRect circle = ACGPlainMiniCircle(bar);
        bg.frame = circle;
        bg.layer.cornerRadius = CGRectGetHeight(circle) * 0.5;
        bg.alpha = 1.0;
        for (UIView *sibling in bar.subviews) {   // nền gốc của thanh mờ đi, phần chứa các tab thì giữ
            if (sibling == bg || ACGViewContainsPivotItem(sibling)) continue;
            if (sibling.alpha > 0.0) { sibling.alpha = 0.0; [faded addObject:sibling]; }
        }
        {   // viên thuốc kính rộng của YouTube nằm trong phần chứa các tab (không mờ cả khối được vì còn icon): tắt riêng lớp kính
            NSMapTable<UIView *, NSDictionary *> *saved = objc_getAssociatedObject(bar, ACGMiniStripSavedKey);
            if (saved == nil) {
                saved = [NSMapTable weakToStrongObjectsMapTable];
                objc_setAssociatedObject(bar, ACGMiniStripSavedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            ACGMiniStrip(bar, bg, saved, faded, 6);
        }
        CGPoint target = CGPointMake(CGRectGetMidX(circle), CGRectGetMidY(circle));
        for (UIView *item in ACGSortedPivotItems(bar)) {
            if (item == selected) {
                item.transform = CGAffineTransformIdentity;
                UIView *icon = ACGPlainMiniIconView(item) ?: item;
                CGPoint natural = [bar convertPoint:CGPointMake(CGRectGetMidX(icon.bounds), CGRectGetMidY(icon.bounds)) fromView:icon];
                item.transform = CGAffineTransformMakeTranslation(target.x - natural.x, target.y - natural.y);
                item.alpha = 1.0;
                NSMutableArray<UILabel *> *labels = [NSMutableArray array];
                ACGCollectLabels(item, labels);
                for (UILabel *label in labels) {   // nhãn nằm dưới icon, ngoài vòng tròn nên bị cắt lẹm: ẩn nhãn khi thu gọn, mở ra thì hiện lại
                    if (label.alpha > 0.0) { label.alpha = 0.0; [faded addObject:label]; }
                }
            } else {
                item.alpha = 0.0;
            }
        }
    } else {
        bg.frame = CGRectMake(0, 0, CGRectGetWidth(bar.bounds), ACGPlainMiniContentHeight(bar));
        bg.layer.cornerRadius = 0.0;
        bg.alpha = 0.0;
        ACGMiniRestoreEffects(bar);
        for (UIView *item in ACGSortedPivotItems(bar)) {
            item.transform = CGAffineTransformIdentity;
            item.alpha = 1.0;
        }
        for (UIView *view in faded.allObjects) view.alpha = 1.0;
        [faded removeAllObjects];
    }
}

static void ACGPlainMinimize(UIView *bar, BOOL minimized) {
    objc_setAssociatedObject(bar, ACGPivotBarMinimizedAssociation, minimized ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ACGMinimizeProgress = minimized ? 1.0 : 0.0;
    if (minimized) ACGPlainMiniEnsureBg(bar);
    __weak UIView *weakBar = bar;
    ACGBarSpring(minimized ? 0.36 : 0.3, 0.72, 0.0, ^{
        ACGPlainMiniApply(bar, minimized);
    }, ^(__unused BOOL finished) {
        UIView *strongBar = weakBar;
        if (strongBar == nil || ACGBarMinimized(strongBar)) return;
        [(UIView *)objc_getAssociatedObject(strongBar, ACGPlainMiniBgAssociation) removeFromSuperview];
        objc_setAssociatedObject(strongBar, ACGPlainMiniBgAssociation, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

// Gọi mỗi lần thanh tab bố cục lại khi KHÔNG dùng kính: cập nhật cờ thu gọn và giữ nguyên trạng thái đang thu gọn
static BOOL ACGAutoHideIsHiddenForward(UIView *bar);
static CFTimeInterval ACGAutoHideToggledAtForward(void);

static void ACGPlainMiniSync(UIView *bar) {
    ACGMinimizeEnabled = ACGFeatureEnabled(ACGMinimizeKey);
    ACGMinimizeBar = bar;
    // Dock đang cần ẩn nhưng YouTube bố cục lại / hiện lại thanh (Short mở từ tab khác): ép ẩn lại, không đổi lên liên tục (chờ 0,6 giây sau lần đổi)
    if (!ACGBarMinimized(bar) && ACGAutoHideIsHiddenForward(bar) && CACurrentMediaTime() - ACGAutoHideToggledAtForward() > 0.6 &&
        CGAffineTransformIsIdentity(bar.transform) && bar.window != nil) {
        CGRect f = [bar convertRect:bar.bounds toView:bar.window];
        if (!bar.hidden && bar.alpha > 0.05 && CGRectGetMinY(f) < CGRectGetHeight(bar.window.bounds) - 4.0) {
            bar.transform = CGAffineTransformMakeTranslation(0, CGRectGetHeight(bar.bounds) + bar.window.safeAreaInsets.bottom + 8.0);
        }
    }
    if (!ACGBarMinimized(bar)) return;
    UIView *selected = ACGSelectedPivotItem(bar);
    UIView *recorded = [objc_getAssociatedObject(bar, ACGPlainMiniItemAssociation) nonretainedObjectValue];
    if (!ACGMinimizeEnabled || selected == nil || selected != recorded) {
        ACGPlainMinimize(bar, NO);   // tắt tính năng hoặc đổi tab: mở lại thanh tab (Shorts cũng thu gọn khi cuộn)
        return;
    }
    ACGPlainMiniEnsureBg(bar);
    ACGPlainMiniApply(bar, YES);
}

static void ACGSetBarMinimized(UIView *bar, BOOL minimized) {
    if (bar == nil || ACGBarMinimized(bar) == minimized) return;
    UIView *selected = ACGSelectedPivotItem(bar);
    AutoACEvent(AutoACT(@"thu gọn dock %@ (đã biết ô đang chọn: %@)"), minimized ? AutoACT(@"VÀO") : @"RA", selected ? AutoACT(@"có") : AutoACT(@"KHÔNG"));
    if (minimized) {
        if (selected == nil) return;
        objc_setAssociatedObject(bar, ACGPlainMiniItemAssociation, [NSValue valueWithNonretainedObject:selected], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    ACGPlainMinimize(bar, minimized);
}


static const void *ACGHomeHoldKey = &ACGHomeHoldKey;
static void ACGOpenVideoID(NSString *vid) { AutoACQueueOpen(vid); }

static void ACGHomeHoldAction(UIView *item);

@implementation ACGHomeHold
+ (instancetype)shared { static ACGHomeHold *s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [ACGHomeHold new]; }); return s; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (void)held:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    ACGHomeHoldAction(g.view);
}
@end

static void ACGHomeHoldAction(UIView *item) {
    static CFTimeInterval lastAt = 0;
    CFTimeInterval nowT = CACurrentMediaTime();
    if (nowT - lastAt < 2.0) return;   // hai cơ chế (cử chỉ ở ô Trang chủ và cử chỉ lướt kính) cùng nhận một lần nhấn giữ thì chỉ chạy một lần
    lastAt = nowT;
    UIView *bar = ACGPivotBarOf(item);
    UIGestureRecognizer *lensGesture = objc_getAssociatedObject(bar, ACGLensDragGestureKey);
    if ([lensGesture isKindOfClass:UIGestureRecognizer.class]) { lensGesture.enabled = NO; lensGesture.enabled = YES; }   // huỷ cú nhấc kính đang chạy
    [[UIImpactFeedbackGenerator new] impactOccurred];
    NSString *clip = [UIPasteboard.generalPasteboard.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *vid = nil;
    if (clip.length) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?:youtu\\.be/|[?&]v=|/shorts/|/live/|/embed/|/v/)([A-Za-z0-9_-]{11})" options:0 error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:clip options:0 range:NSMakeRange(0, clip.length)];
        if (m && m.numberOfRanges > 1) vid = [clip substringWithRange:[m rangeAtIndex:1]];
    }
    AutoACEvent(AutoACT(@"nhấn giữ Trang chủ: link %@"), vid ?: (clip.length ? AutoACT(@"không nhận ra") : AutoACT(@"trống")));
    if (vid.length) {
        AutoACShowHub(@"play.circle.fill", UIColor.systemGreenColor, AutoACT(@"Đang mở link đã sao chép"), @"", 1.4);
        ACGOpenVideoID(vid);
        return;
    }
    NSURL *url = clip.length ? [NSURL URLWithString:clip] : nil;
    NSString *host = url.host.lowercaseString;
    if (host && ([host hasSuffix:@"youtube.com"] || [host hasSuffix:@"youtu.be"])) {   // kênh, danh sách phát...: mở bằng đường dẫn youtube://
        NSURL *app = [NSURL URLWithString:[@"youtube://" stringByAppendingString:[clip substringFromIndex:[clip rangeOfString:@"://"].location + 3]]];
        if (app) { [UIApplication.sharedApplication openURL:app options:@{} completionHandler:nil]; return; }
    }
    AutoACShowHub(@"link.badge.plus", UIColor.systemOrangeColor, AutoACT(@"Chưa có link YouTube"), AutoACT(@"Hãy sao chép link video rồi nhấn giữ lại"), 2.2);
}

static void ACGAttachHomeHold(UIView *item) {
    if (objc_getAssociatedObject(item, ACGHomeHoldKey) != nil) return;
    NSString *homeId = [ACGPivotItemIdentifier(item) lowercaseString];
    if (homeId.length == 0 || !([homeId containsString:@"what_to_watch"] || [homeId isEqualToString:@"home"] || [homeId containsString:@"fehome"])) return;
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:ACGHomeHold.shared action:@selector(held:)];
    hold.minimumPressDuration = 0.5;
    hold.cancelsTouchesInView = NO;
    item.userInteractionEnabled = YES;
    hold.delegate = ACGHomeHold.shared;
    [item addGestureRecognizer:hold];
    objc_setAssociatedObject(item, ACGHomeHoldKey, hold, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Thấu kính kính lỏng trượt giữa các tab (như thanh tab iOS 26 gốc): một viên kính nằm sau ô đang chọn, lò xo trượt sang ô mới khi đổi tab
static id ACGPivotControllerForView(UIView *view);
static BOOL ACGNavigateToPivot(id controller, NSString *identifier);
static const void *ACGLensDraggingKey = &ACGLensDraggingKey;

static CGRect ACGLensRectForItem(UIView *item, UIView *host) {
    CGRect f = [host convertRect:item.bounds fromView:item];
    CGFloat h = MIN(CGRectGetHeight(f) - 6.0, 54.0);
    return CGRectMake(CGRectGetMinX(f) + 3.0, CGRectGetMidY(f) - h * 0.5, MAX(CGRectGetWidth(f) - 6.0, h), h);
}

static void ACGGlassLensSync(UIView *bar);

// ── Thấu kính hệ thống (_UILiquidLensView): đúng viên kính trượt của thanh tab Apple Music / App Store, có khúc xạ và viền sáng thật.
//    Dùng API riêng của UIKit nên chỉ tạo khi lớp có mặt; thiếu lớp hoặc công tắc tắt thì dùng viên kính UIGlassEffect như cũ. ──
static void ACGLensSetObject(id lens, NSString *name, id value) {
    SEL selector = NSSelectorFromString(name);
    if ([lens respondsToSelector:selector]) ((void (*)(id, SEL, id))objc_msgSend)(lens, selector, value);
}
static void ACGLensSetInteger(id lens, NSString *name, NSInteger value) {
    SEL selector = NSSelectorFromString(name);
    if ([lens respondsToSelector:selector]) ((void (*)(id, SEL, NSInteger))objc_msgSend)(lens, selector, value);
}
static void ACGLensSetBool(id lens, NSString *name, BOOL value) {
    SEL selector = NSSelectorFromString(name);
    if ([lens respondsToSelector:selector]) ((void (*)(id, SEL, BOOL))objc_msgSend)(lens, selector, value);
}
static BOOL ACGIsSystemLens(UIView *view) {
    Class lensClass = NSClassFromString(@"_UILiquidLensView");
    return lensClass != Nil && view != nil && [view isKindOfClass:lensClass];
}
static UIView *ACGMakeSystemLens(void) {
    Class lensClass = NSClassFromString(@"_UILiquidLensView");
    SEL initSelector = NSSelectorFromString(@"initWithRestingBackground:");
    if (lensClass == Nil || ![lensClass instancesRespondToSelector:initSelector]) return nil;
    // Nền nghỉ là kính lỏng thật (không dùng _UITabSelectionView: lớp trạng thái đó phủ một lớp mờ tối lên thanh)
    UIVisualEffectView *resting = [[UIVisualEffectView alloc] initWithEffect:ACGMakeGlassEffect(NO)];
    resting.backgroundColor = UIColor.clearColor;
    resting.userInteractionEnabled = NO;
    Class cornerClass = NSClassFromString(@"UICornerConfiguration");
    if (cornerClass && [cornerClass respondsToSelector:NSSelectorFromString(@"capsuleConfiguration")] && [resting respondsToSelector:NSSelectorFromString(@"setCornerConfiguration:")]) {
        id capsule = ((id (*)(id, SEL))objc_msgSend)(cornerClass, NSSelectorFromString(@"capsuleConfiguration"));
        ((void (*)(id, SEL, id))objc_msgSend)(resting, NSSelectorFromString(@"setCornerConfiguration:"), capsule);
    } else { resting.layer.cornerRadius = 20; resting.clipsToBounds = YES; }
    UIView *lens = ((id (*)(id, SEL, id))objc_msgSend)([lensClass alloc], initSelector, resting);
    if (![lens isKindOfClass:UIView.class]) return nil;
    ACGLensSetInteger(lens, @"setLiftedContentMode:", 1);
    ACGLensSetInteger(lens, @"setStyle:", 1);
    ACGLensSetBool(lens, @"setWarpsContentBelow:", YES);
    lens.userInteractionEnabled = NO;
    return lens;
}
// Nhấc / hạ viên kính (hiệu ứng khúc xạ chạy trong lúc nhấc)
static void ACGSetSystemLensLifted(UIView *lens, BOOL lifted, dispatch_block_t animations, dispatch_block_t done) {
    SEL selector = NSSelectorFromString(@"setLifted:animated:alongsideAnimations:completion:");
    if (![lens respondsToSelector:selector]) {
        [UIView animateWithDuration:0.3 animations:animations completion:^(BOOL finished) { if (done) done(); }];
        return;
    }
    void (^completion)(BOOL) = ^(BOOL finished) { if (done) done(); };
    ((void (*)(id, SEL, BOOL, BOOL, id, id))objc_msgSend)(lens, selector, lifted, YES, animations, completion);
}

// Nhấn giữ vào thanh tab thì thấu kính nhấc lên (to hơn), kéo ngón tay để lướt qua các tab, thả ra thì chọn tab ở dưới ngón tay
// Quét lớp kính / viên chọn thừa của YouTube nằm trong thanh (ngoài viên kính hệ thống của AutoAC): "DestOutView" gỡ hẳn; viên kính / viên chọn gốc ẩn đi.
// Không đi vào bên trong viên kính của AutoAC, không đụng kính nền chính của thanh và các ô tab.
// Lớp "trạng thái" của ô tab đang chọn (nền xám / mờ YouTube vẽ sau icon): ẩn đi để chỉ còn viên kính lỏng
static void ACGHideItemStateLayers(NSArray<UIView *> *items) {
    for (UIView *item in items) {
        CGSize isz = item.bounds.size;
        for (UIView *sub in item.subviews) {
            if (sub.alpha < 0.01 || sub.hidden) continue;
            if ([sub isKindOfClass:UIImageView.class] || [sub isKindOfClass:UILabel.class] || [sub isKindOfClass:UIButton.class]) continue;
            NSString *name = NSStringFromClass(sub.class);
            BOOL named = [sub isKindOfClass:UIVisualEffectView.class] || [name containsString:@"Glass"] || [name containsString:@"Backdrop"] ||
                         [name containsString:@"Highlight"] || [name containsString:@"Selection"] || [name containsString:@"Material"] || [name containsString:@"Pill"];
            BOOL bigPlain = sub.subviews.count == 0 && CGRectGetWidth(sub.bounds) >= isz.width * 0.6 && CGRectGetHeight(sub.bounds) >= isz.height * 0.5 &&
                            sub.backgroundColor != nil && CGColorGetAlpha(sub.backgroundColor.CGColor) > 0.01;
            if (named || bigPlain) { sub.alpha = 0.0; sub.hidden = YES; }
        }
    }
}

static void ACGSweepExtraLens(UIView *view, UIView *ownLens, NSInteger depth, NSMutableArray<NSString *> *log) {
    for (UIView *sub in view.subviews.copy) {
        if (sub == ownLens || objc_getAssociatedObject(sub, ACGGlassLensMarkKey) != nil) continue;
        NSString *name = NSStringFromClass(sub.class);
        if ([name containsString:@"PivotBarItemView"]) continue;
        if ([name containsString:@"DestOutView"]) { [log addObject:[AutoACT(@"gỡ ") stringByAppendingString:name]]; [sub removeFromSuperview]; continue; }
        if ([name containsString:@"LiquidLens"] || [name containsString:@"SelectionView"] || [name containsString:@"LensView"]) {
            if (!sub.hidden || sub.alpha > 0.01) { [log addObject:[AutoACT(@"ẩn ") stringByAppendingString:name]]; sub.hidden = YES; sub.alpha = 0.0; }
            continue;
        }
        // Viên chọn gốc của YouTube: UIView trơn cỡ một ô tab (≈64x44), nền đen mờ ~0,1, nằm ngay dưới viên kính AutoAC → hiện ra "vệt mờ" quanh Trang chủ.
        if ([name isEqualToString:@"UIView"] && sub.subviews.count == 0 && !sub.hidden && sub.alpha > 0.01) {
            CGSize sz = sub.bounds.size;
            CGFloat ba = sub.backgroundColor ? CGColorGetAlpha(sub.backgroundColor.CGColor) : 0;
            if (sz.width >= 40 && sz.width <= 140 && sz.height >= 30 && sz.height <= 56 && ba > 0.02 && ba < 0.4) {
                [log addObject:AutoACT(@"ẩn viên chọn gốc")];
                sub.hidden = YES; sub.alpha = 0.0;
                continue;
            }
        }
        if (depth > 0) ACGSweepExtraLens(sub, ownLens, depth - 1, log);
    }
}

@implementation ACGLensDrag
+ (instancetype)shared { static ACGLensDrag *s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [ACGLensDrag new]; }); return s; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    UIView *bar = g.view;
    UIView *lens = objc_getAssociatedObject(bar, ACGGlassLensBarKey);
    return lens != nil && lens.alpha > 0.5 && lens.superview != nil && !ACGBarMinimized(bar);
}
- (void)pressed:(UILongPressGestureRecognizer *)g {
    UIView *bar = g.view;
    UIView *lens = objc_getAssociatedObject(bar, ACGGlassLensBarKey);
    UIView *host = lens.superview;
    if (lens == nil || host == nil) return;
    BOOL sys = ACGIsSystemLens(lens);
    NSArray<UIView *> *items = ACGSortedPivotItems(bar);
    if (items.count < 2) return;
    CGFloat x = [g locationInView:host].x;
    ACGHideItemStateLayers(items);
    if (sys) {   // mỗi nhịp kéo: gỡ viên kính / lớp mờ gốc của YouTube nếu nó vừa được dựng lại (nguyên nhân "kính mờ bên dưới")
        NSMutableArray<NSString *> *swept = [NSMutableArray array];
        ACGSweepExtraLens(bar, lens, 4, swept);
        if (swept.count != 0) AutoACEvent(AutoACT(@"quét kính thừa khi kéo: %@"), [swept componentsJoinedByString:@", "]);
    }
    if (g.state == UIGestureRecognizerStateBegan) {
        // Nhấn giữ lâu tại ô Trang chủ mà không kéo: chạy chức năng mở link (cử chỉ kéo kính bắt đầu sau 0,2 giây nên thường giành mất cử chỉ riêng của ô)
        for (UIView *item in items) {
            NSString *hid = [ACGPivotItemIdentifier(item) lowercaseString];
            if (hid.length == 0 || !([hid containsString:@"what_to_watch"] || [hid isEqualToString:@"home"] || [hid containsString:@"fehome"])) continue;
            CGRect r = [host convertRect:item.bounds fromView:item];
            if (x < CGRectGetMinX(r) || x > CGRectGetMaxX(r)) break;
            __weak UILongPressGestureRecognizer *weakG = g;
            __weak UIView *weakItem = item;
            CGFloat startX = x;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UILongPressGestureRecognizer *gg = weakG;
                if (!gg || !weakItem) return;
                if (gg.state != UIGestureRecognizerStateBegan && gg.state != UIGestureRecognizerStateChanged) return;
                if (fabs([gg locationInView:host].x - startX) > 14.0) return;
                ACGHomeHoldAction(weakItem);
            });
            break;
        }
        objc_setAssociatedObject(bar, ACGLensDraggingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [[UISelectionFeedbackGenerator new] selectionChanged];
        if (sys) {   // nhấc lên trên các icon để khúc xạ / phóng to chúng
            ACGLensSetObject(lens, @"setLiftedContainerView:", host);
            [host bringSubviewToFront:lens];
            CGSize size = lens.bounds.size;
            ACGSetSystemLensLifted(lens, YES, ^{ lens.bounds = CGRectMake(0, 0, size.width + 18.0, size.height + 14.0); }, nil);
        } else ACGBarSpring(0.34, 0.7, 0.0, ^{ lens.transform = CGAffineTransformMakeScale(1.18, 1.12); }, nil);
    }
    UIView *hover = nil;
    CGFloat best = CGFLOAT_MAX;
    for (UIView *item in items) {
        CGRect r = [host convertRect:item.bounds fromView:item];
        CGFloat d = fabs(CGRectGetMidX(r) - x);
        if (d < best) { best = d; hover = item; }
    }
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
        CGRect first = [host convertRect:items.firstObject.bounds fromView:items.firstObject];
        CGRect last = [host convertRect:items.lastObject.bounds fromView:items.lastObject];
        CGFloat cx = MAX(CGRectGetMidX(first), MIN(CGRectGetMidX(last), x));
        UIView *prev = objc_getAssociatedObject(lens, ACGLensDragGestureKey);
        if (prev != hover) { objc_setAssociatedObject(lens, ACGLensDragGestureKey, hover, OBJC_ASSOCIATION_ASSIGN); if (g.state == UIGestureRecognizerStateChanged) [[UISelectionFeedbackGenerator new] selectionChanged]; }
        [UIView animateWithDuration:0.09 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
            lens.center = CGPointMake(cx, lens.center.y);
        } completion:nil];
        return;
    }
    // thả tay / huỷ
    objc_setAssociatedObject(bar, ACGLensDraggingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(lens, ACGLensDragGestureKey, nil, OBJC_ASSOCIATION_ASSIGN);
    UIView *selected = ACGSelectedPivotItem(bar);
    BOOL pick = g.state == UIGestureRecognizerStateEnded && hover != nil && hover != selected;
    CGRect dest = ACGLensRectForItem(pick ? hover : (selected ?: hover), host);
    if (sys) {
        __weak UIView *weakBar = bar;
        ACGSetSystemLensLifted(lens, NO, ^{
            lens.bounds = CGRectMake(0, 0, CGRectGetWidth(dest), CGRectGetHeight(dest));
            lens.center = CGPointMake(CGRectGetMidX(dest), CGRectGetMidY(dest));
        }, ^{ [weakBar setNeedsLayout]; });
    } else ACGBarSpring(0.4, 0.74, 0.0, ^{ lens.transform = CGAffineTransformIdentity; lens.frame = dest; }, nil);
    objc_setAssociatedObject(bar, ACGGlassLensTargetKey, [NSValue valueWithCGRect:dest], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (pick) {
        NSString *ident = ACGPivotItemIdentifier(hover);
        id controller = ACGPivotControllerForView(bar);
        AutoACEvent(AutoACT(@"kéo kính sang tab %@ (controller %@)"), ident ?: @"?", controller ? AutoACT(@"có") : AutoACT(@"KHÔNG"));
        if (!ACGNavigateToPivot(controller, ident) && [hover isKindOfClass:UIControl.class]) [(UIControl *)hover sendActionsForControlEvents:UIControlEventTouchUpInside];
        [[UIImpactFeedbackGenerator new] impactOccurred];
    }
    [bar setNeedsLayout];
}
@end

static const void *ACGShownDarkKey = &ACGShownDarkKey;
static void ACGGlassLensSync(UIView *bar) {
    UIView *lens = objc_getAssociatedObject(bar, ACGGlassLensBarKey);
    {   // vào / ra Short đổi kiểu sáng ↔ tối của dock: tô lại màu icon, nhãn (icon tab phụ không được còn đen trên nền tối)
        NSNumber *prevDark = objc_getAssociatedObject(bar, ACGShownDarkKey);
        BOOL darkNow = ACGTabShowsDark(bar);
        if (prevDark == nil || prevDark.boolValue != darkNow) {
            objc_setAssociatedObject(bar, ACGShownDarkKey, @(darkNow), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (prevDark != nil) ACGRecolorExtraTabs(bar);
        }
    }
    if (lens != nil && ACGIsSystemLens(lens)) {
        ACGHideItemStateLayers(ACGSortedPivotItems(bar));
        NSMutableArray<NSString *> *swept = [NSMutableArray array];
        ACGSweepExtraLens(bar, lens, 4, swept);
        if (swept.count != 0) AutoACEvent(AutoACT(@"quét kính thừa: %@"), [swept componentsJoinedByString:@", "]);
    }
    if ([objc_getAssociatedObject(bar, ACGLensDraggingKey) boolValue] && lens != nil) return;   // đang kéo kính: không đặt lại vị trí
    BOOL want = ACGTabBarGlassMode() == 2 && ACGLiquidGlassAvailable() && ACGMasterEnabled() && !ACGBarMinimized(bar);
    UIView *selected = want ? ACGSelectedPivotItem(bar) : nil;
    UIView *host = selected.superview;
    if (want && (selected == nil || host == nil || selected.hidden || CGRectGetWidth(selected.bounds) < 10.0 || ACGSortedPivotItems(bar).count < 2)) want = NO;
    if (!want) {
        if (lens != nil && lens.alpha > 0.0) {
            objc_setAssociatedObject(bar, ACGGlassLensTargetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [UIView animateWithDuration:0.15 animations:^{ lens.alpha = 0.0; }];
        }
        return;
    }
    if (lens == nil) {
        lens = ACGMakeSystemLens();
        if (lens == nil) {
            lens = [[UIVisualEffectView alloc] initWithEffect:ACGMakeGlassEffect(YES)];
            lens.userInteractionEnabled = NO;
            lens.clipsToBounds = YES;
            lens.layer.cornerCurve = kCACornerCurveContinuous;
        }
        AutoACEvent(AutoACT(@"viên kính thanh tab: %@"), NSStringFromClass(lens.class));
        lens.alpha = 0.0;
        objc_setAssociatedObject(lens, ACGGlassLensMarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(bar, ACGGlassLensBarKey, lens, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL moved = NO;
    BOOL sys = ACGIsSystemLens(lens);
    if (lens.superview != host) { [lens removeFromSuperview]; [host insertSubview:lens belowSubview:selected]; moved = YES; if (sys) ACGLensSetObject(lens, @"setLiftedContainerView:", host); }
    if (sys) {   // lớp "DestOutView" gốc của thanh (viên kính cũ của YouTube) chạy chậm theo sau viên kính hệ thống
        for (UIView *sub in bar.subviews.copy) if ([NSStringFromClass(sub.class) containsString:@"DestOutView"]) [sub removeFromSuperview];
        for (UIView *sub in host.subviews.copy) if ([NSStringFromClass(sub.class) containsString:@"DestOutView"]) [sub removeFromSuperview];
    }
    // Viên kính luôn nằm DƯỚI mọi icon (kể cả khi đổi tab): nếu nằm trên icon thì khúc xạ làm icon nhoè
    NSUInteger lensIndex = [host.subviews indexOfObject:lens];
    NSUInteger lowestItem = NSNotFound;
    for (UIView *item in ACGSortedPivotItems(bar)) {
        if (item.superview != host) continue;
        NSUInteger idx = [host.subviews indexOfObject:item];
        if (idx != NSNotFound && (lowestItem == NSNotFound || idx < lowestItem)) lowestItem = idx;
    }
    if (lowestItem != NSNotFound && lensIndex != NSNotFound && lensIndex > lowestItem) [host insertSubview:lens atIndex:lowestItem];
    else if (!sys && lensIndex > [host.subviews indexOfObject:selected]) [host insertSubview:lens belowSubview:selected];
    CGRect target = ACGLensRectForItem(selected, host);
    CGFloat h = CGRectGetHeight(target);
    if (objc_getAssociatedObject(bar, ACGLensDragGestureKey) == nil) {   // gắn cử chỉ nhấn giữ để lướt kính, một lần cho mỗi thanh
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:ACGLensDrag.shared action:@selector(pressed:)];
        press.minimumPressDuration = 0.2;
        press.allowableMovement = 1000.0;
        press.delegate = ACGLensDrag.shared;
        [bar addGestureRecognizer:press];
        objc_setAssociatedObject(bar, ACGLensDragGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        AutoACEvent(AutoACT(@"kính lướt: gắn vào %@, host %@ %.0fx%.0f, viên kính %.0fx%.0f"), NSStringFromClass(bar.class), NSStringFromClass(host.class), CGRectGetWidth(host.bounds), CGRectGetHeight(host.bounds), CGRectGetWidth(target), h);
    }
    BOOL dark = ACGTabShowsDark(bar);
    if (!sys) ((UIVisualEffectView *)lens).contentView.backgroundColor = dark ? [UIColor colorWithWhite:1.0 alpha:0.22] : [UIColor colorWithWhite:0.0 alpha:0.09];
    lens.overrideUserInterfaceStyle = dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    NSValue *last = objc_getAssociatedObject(bar, ACGGlassLensTargetKey);
    BOOL first = moved || last == nil || lens.alpha < 0.01;
    BOOL same = last != nil && fabs(last.CGRectValue.origin.x - target.origin.x) < 0.5 && fabs(last.CGRectValue.size.width - target.size.width) < 0.5 &&
                fabs(last.CGRectValue.origin.y - target.origin.y) < 0.5 && fabs(last.CGRectValue.size.height - target.size.height) < 0.5;
    if (same && !moved && lens.alpha > 0.99) return;
    objc_setAssociatedObject(bar, ACGGlassLensTargetKey, [NSValue valueWithCGRect:target], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!sys) lens.layer.cornerRadius = h * 0.5;
    if (first) {
        [lens.layer removeAllAnimations];
        lens.frame = target;
        [UIView animateWithDuration:0.2 animations:^{ lens.alpha = 1.0; }];
        return;
    }
    if (same) return;
    ACGBarSpring(0.42, 0.74, 0.0, ^{ lens.frame = target; lens.alpha = 1.0; }, nil);
}

NSString *ACGPivotItemIdentifier(UIView *item) {
    id renderer = nil;
    @try {
        renderer = [item valueForKey:@"renderer"];
    } @catch (__unused NSException *exception) {
    }
    id identifier = nil;
    @try {
        identifier = [renderer valueForKey:@"pivotIdentifier"];
    } @catch (__unused NSException *exception) {
    }
    if ([identifier isKindOfClass:NSString.class] && [identifier length] != 0) return identifier;
    // dự phòng: đọc accessibilityIdentifier dạng id.ui.pivotbar.<ID>.button ở các view con
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:item];
    NSUInteger guard = 0;
    while (queue.count && guard++ < 40) {
        UIView *v = queue.firstObject; [queue removeObjectAtIndex:0];
        NSString *aid = v.accessibilityIdentifier;
        if ([aid hasPrefix:@"id.ui.pivotbar."] && [aid hasSuffix:@".button"]) {
            NSString *mid = [aid substringWithRange:NSMakeRange(15, aid.length - 15 - 7)];
            if (mid.length) return mid;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return nil;
}

static UIImageView *ACGFindPhotoView(UIView *view) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:UIImageView.class] && !subview.hidden) {
            UIImage *image = ((UIImageView *)subview).image;
            if (image != nil && image.renderingMode != UIImageRenderingModeAlwaysTemplate &&
                CGRectGetWidth(subview.bounds) >= 12.0) {
                return (UIImageView *)subview;
            }
        }
        UIImageView *found = ACGFindPhotoView(subview);
        if (found != nil) return found;
    }
    return nil;
}


BOOL ACGLiquidGlassAvailable(void) {
    return gSafeLevel < 1 && NSClassFromString(@"UIGlassEffect") != Nil;
}


static IMP OriginalPivotBarPointInside;
static IMP OriginalPivotBarHitTest;

static BOOL ACGPivotBarPointInside(UIView *receiver, SEL selector, CGPoint point, UIEvent *event) {
    if (ACGBarMinimized(receiver)) return CGRectContainsPoint(CGRectInset(ACGPlainMiniCircle(receiver), -6.0, -6.0), point);
    return OriginalPivotBarPointInside != NULL &&
        ((BOOL (*)(id, SEL, CGPoint, id))OriginalPivotBarPointInside)(receiver, selector, point, event);
}

static UIView *ACGPivotBarHitTest(UIView *receiver, SEL selector, CGPoint point, UIEvent *event) {
    if (ACGBarMinimized(receiver)) {   // đang thu gọn: chỉ vòng tròn nhận chạm (chạm vào là mở lại), phần còn lại cho nội dung phía dưới
        return CGRectContainsPoint(CGRectInset(ACGPlainMiniCircle(receiver), -6.0, -6.0), point) ? receiver : nil;
    }
    if (!CGRectContainsPoint(receiver.bounds, point)) return nil;
    return OriginalPivotBarHitTest == NULL ? nil
        : ((id (*)(id, SEL, CGPoint, id))OriginalPivotBarHitTest)(receiver, selector, point, event);
}
static BOOL ACGMinimizeActive;
static __weak UIScrollView *ACGMinimizeScroll;
static CGFloat ACGMinimizeLastOffset;
static const void *ACGMinimizePanAssociation = &ACGMinimizePanAssociation;

static BOOL ACGMinimizeEligible(UIScrollView *scrollView, UIView *bar) {
    UIWindow *window = bar.window;
    if (window == nil || scrollView.window != window || bar.hidden || bar.alpha < 0.01) return NO;
    if (CGRectGetHeight(scrollView.bounds) < CGRectGetHeight(window.bounds) * 0.4) return NO;
    CGFloat range = scrollView.contentSize.height + scrollView.adjustedContentInset.top +
        scrollView.adjustedContentInset.bottom - CGRectGetHeight(scrollView.bounds);
    if (range < ACGMinimizeDistance * 1.5) return NO;
    if (!CGRectIntersectsRect([bar convertRect:bar.bounds toView:window], window.bounds)) return NO;
    UIView *selected = ACGSelectedPivotItem(bar);
    return selected != nil;
}

static void ACGApplyMinimizeProgress(__unused UIView *bar, CGFloat progress, __unused BOOL tracking) {
    ACGMinimizeProgress = progress;
}

static BOOL ACGBarUsesPanLogic(void);   // định nghĩa ở dưới: các tab ngoài Trang chủ dùng bộ theo dõi ngón tay riêng

@implementation ACGMinimizePanTracker

- (void)pan:(UIPanGestureRecognizer *)pan {
    UIScrollView *scrollView = (UIScrollView *)pan.view;
    UIView *bar = ACGMinimizeBar;
    if (!ACGMinimizeEnabled || bar == nil || ![scrollView isKindOfClass:UIScrollView.class] || ACGBarUsesPanLogic()) return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        if (!ACGMinimizeEligible(scrollView, bar)) return;
        ACGMinimizeActive = YES;
        ACGMinimizeScroll = scrollView;
        ACGMinimizeLastOffset = scrollView.contentOffset.y;
        return;
    }
    if (pan.state != UIGestureRecognizerStateEnded && pan.state != UIGestureRecognizerStateCancelled &&
        pan.state != UIGestureRecognizerStateFailed) return;
    if (!ACGMinimizeActive || ACGMinimizeScroll != scrollView) return;
    ACGMinimizeActive = NO;
    BOOL minimized = ACGBarMinimized(bar);
    CGFloat progress = ACGMinimizeProgress;
    CGFloat velocity = -[pan velocityInView:scrollView].y;
    if (pan.state == UIGestureRecognizerStateEnded && fabs(velocity) > 50.0) {
        CGFloat rate = scrollView.decelerationRate;
        CGFloat travel = velocity / 1000.0 * rate / MAX(0.0001, 1.0 - rate);
        CGFloat minY = -scrollView.adjustedContentInset.top;
        CGFloat maxY = MAX(minY, scrollView.contentSize.height + scrollView.adjustedContentInset.bottom -
                                 CGRectGetHeight(scrollView.bounds));
        CGFloat target = MAX(minY, MIN(maxY, scrollView.contentOffset.y + travel));
        progress += (target - scrollView.contentOffset.y) / ACGMinimizeDistance;
        if (target <= minY + 0.5) progress = 0.0;
    }
    if (progress >= 1.0) {
        if (minimized) ACGApplyMinimizeProgress(bar, 1.0, NO);
        else ACGSetBarMinimized(bar, YES);
    } else if (minimized) {
        ACGSetBarMinimized(bar, NO);
    } else {
        ACGApplyMinimizeProgress(bar, 0.0, NO);
    }
}

@end

// Thanh tab tự ẩn / thu gọn khi cuộn ở MỌI tab ngoài Trang chủ (Shorts, Đăng ký, Bạn, tab phụ…), giống Trang chủ:
// cuộn lên (sang video kế tiếp) thì ẩn, cuộn xuống thì hiện lại. Trang chủ giữ kiểu riêng (YouTube tự ẩn khi thu gọn tắt;
// thu gọn bật thì co theo quãng cuộn).
// và nền thanh tab đi cùng; không có hàm đó thì mới trượt thanh bằng transform. Thu gọn bật: co thành vòng tròn như cũ.
// Nhận cử chỉ theo hai đường, cùng một bộ cộng dồn: (1) khung cuộn dạng danh sách: đọc contentOffset ngay trong hook setContentOffset:
// (cũng là đường Trang chủ đã chạy được); (2) khung cuộn dạng trang (Shorts, nhảy từng trang): đo ngón tay kéo vì contentOffset chỉ đổi lúc chuyển trang.
static const void *ACGAutoHiddenAssociation = &ACGAutoHiddenAssociation;
static const void *ACGBarPanAssociation = &ACGBarPanAssociation;
NSString *ACGSelectedTabIdent;      // mã tab đang chọn (cập nhật khi đổi tab), nhờ đó không phải duyệt cây view mỗi lần cuộn
static __weak UIScrollView *ACGBarPanScroll;
static __weak UIScrollView *ACGBarOffsetScroll;
static CGFloat ACGBarPanLastY;
static CGFloat ACGBarOffsetLast;
static CGFloat ACGBarPanTravel;            // quãng nội dung đi lên cộng dồn kể từ lần đổi trạng thái (dương = cuộn lên, âm = cuộn xuống)
static CFTimeInterval ACGAutoHideToggledAt;   // lần đổi trạng thái gần nhất, để không đổi liên tục

BOOL ACGAutoHideIsHidden(UIView *bar) {
    return bar != nil && [objc_getAssociatedObject(bar, ACGAutoHiddenAssociation) boolValue];
}
static BOOL ACGAutoHideIsHiddenForward(UIView *bar) { return ACGAutoHideIsHidden(bar); }
static CFTimeInterval ACGAutoHideToggledAtForward(void) { return ACGAutoHideToggledAt; }
// Đối tượng của YouTube có hidePivotBar / showPivotBar: đi dọc chuỗi responder từ thanh tab (YTPivotBarView → YTPivotBarViewController → YTAppViewController)
 id ACGNativeDockOwner(UIView *bar) {
    SEL hide = NSSelectorFromString(@"hidePivotBar"), show = NSSelectorFromString(@"showPivotBar");
    UIViewController *root = bar.window.rootViewController ?: AutoACKeyWindow().rootViewController;
    if ([root respondsToSelector:hide] && [root respondsToSelector:show]) return root;
    for (UIResponder *r = bar; r != nil; r = r.nextResponder) {
        if ([r respondsToSelector:hide] && [r respondsToSelector:show]) return r;
    }
    return nil;
}

static void ACGAutoHideSet(UIView *bar, BOOL hide) {
    if (bar == nil) return;
    BOOL hidden = [objc_getAssociatedObject(bar, ACGAutoHiddenAssociation) boolValue];
    if (hidden == hide) return;
    objc_setAssociatedObject(bar, ACGAutoHiddenAssociation, hide ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ACGAutoHideToggledAt = CACurrentMediaTime();
    AutoACEvent(@"dock %@ (tab %@)", hide ? AutoACT(@"ẨN") : AutoACT(@"HIỆN"), ACGSelectedTabIdent ?: @"?");
    ACGBarPanTravel = 0;
    id owner = ACGNativeDockOwner(bar);
    if (owner != nil) {
        ((void (*)(id, SEL))objc_msgSend)(owner, NSSelectorFromString(hide ? @"hidePivotBar" : @"showPivotBar"));
        // YouTube mới: hàm gốc có thể không còn tác dụng với thanh tab nổi / kính lỏng. Kiểm tra sau một nhịp, không ẩn được thì trượt thanh bằng transform
        // Hàm gốc chỉ chắc chắn ăn ở tab Short: Short mở từ tab Đăng ký / tab khác thì YouTube có thể bỏ qua hoặc hiện lại ngay.
        // Kiểm tra nhiều nhịp (0,4 / 1,2 / 2,5 giây) và ép bằng transform khi thanh vẫn còn hiện.
        __weak UIView *weakBar = bar;
        for (NSNumber *delay in @[@0.4, @1.2, @2.5]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIView *b = weakBar;
                if (!b || !b.window || ACGAutoHideIsHidden(b) != hide) return;
                CGRect f = [b convertRect:b.bounds toView:b.window];
                BOOL stillShown = !b.hidden && b.alpha > 0.05 && CGRectGetMinY(f) < CGRectGetHeight(b.window.bounds) - 4.0;
                CGFloat d = CGRectGetHeight(b.bounds) + b.window.safeAreaInsets.bottom + 8.0;
                if (hide && stillShown) {
                    AutoACEvent(AutoACT(@"dock vẫn hiện sau %.1fs: ép ẩn bằng transform (tab %@)"), delay.doubleValue, ACGSelectedTabIdent ?: @"?");
                    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{ b.transform = CGAffineTransformMakeTranslation(0, d); } completion:nil];
                } else if (!hide && !CGAffineTransformIsIdentity(b.transform)) {
                    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{ b.transform = CGAffineTransformIdentity; } completion:nil];
                }
            });
        }
        return;
    }
    CGFloat distance = CGRectGetHeight(bar.bounds) + bar.window.safeAreaInsets.bottom + 8.0;
    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
        bar.transform = hide ? CGAffineTransformMakeTranslation(0, distance) : CGAffineTransformIdentity;
    } completion:nil];
}

// Tab hiện tại có dùng cách theo dõi riêng không: mọi tab đã biết mã và không phải Trang chủ.
// Chưa biết tab thì coi như Trang chủ (không làm gì) để khỏi chồng lên kiểu ẩn có sẵn của YouTube.
static BOOL ACGBarUsesPanLogic(void) {
    if (ACGSelectedTabIdent.length == 0 && ACGMinimizeBar != nil) {   // chưa có sự kiện đổi tab (mở app thẳng vào tab): lấy mã từ ô đang chọn
        NSString *ident = ACGPivotItemIdentifier(ACGSelectedPivotItem(ACGMinimizeBar));
        if (ident.length) ACGSelectedTabIdent = [ident copy];
    }
    // Thu gọn bật: dùng một bộ theo dõi duy nhất (cộng dồn quãng cuộn) cho MỌI tab kể cả Trang chủ. Đường riêng của Trang chủ đòi quá nhiều điều kiện
    // (khung cuộn đủ điều kiện ngay lúc bắt đầu kéo, v.v.) nên trên YouTube mới thường không bao giờ kích hoạt.
    if (ACGMinimizeEnabled && ACGMinimizeBar != nil) return YES;
    // Tự ẩn dock khi lướt lên ở MỌI trang (cả Trang chủ và các trang không có tab trên dock: Kênh đăng ký trong hàng tab của Trang chủ, kênh, cài đặt…).
    // Trước đây chỉ làm ở tab đã biết mã khác Trang chủ, nên trang không thuộc dock không bao giờ tự ẩn.
    return ACGMinimizeBar != nil;
}

// Khung cuộn chính của nội dung (cao ít nhất 40% cửa sổ); danh sách phải đủ dài để cuộn, Shorts cuộn theo trang thì luôn đủ
// Khung cuộn nằm trong menu / bảng chọn / bảng cài đặt của chính AutoAC: không phải nội dung YouTube, không được điều khiển dock
static BOOL ACGScrollInAutoACUI(UIView *v) {
    NSUInteger steps = 0;
    for (UIView *p = v; p && steps < 24; p = p.superview, steps++) {
        if (p == gMenu || p == gSheetBackdrop) return YES;
        NSString *c = NSStringFromClass(p.class);
        if ([c hasPrefix:@"AutoAC"] || [c hasPrefix:@"ACG"] || [c hasPrefix:@"AAB"]) return YES;
    }
    return NO;
}
static BOOL ACGBarScrollEligible(UIScrollView *scrollView, UIView *bar) {
    if (ACGScrollInAutoACUI(scrollView)) return NO;
    UIWindow *window = bar.window;
    if (window == nil || scrollView.window != window) return NO;
    if (CGRectGetHeight(scrollView.bounds) < CGRectGetHeight(window.bounds) * 0.4) return NO;
    if (CGRectGetWidth(scrollView.bounds) < CGRectGetWidth(window.bounds) * 0.6) return NO;
    if (scrollView.pagingEnabled) return YES;
    CGFloat range = scrollView.contentSize.height + scrollView.adjustedContentInset.top +
        scrollView.adjustedContentInset.bottom - CGRectGetHeight(scrollView.bounds);
    return range >= 60.0;
}

// Bộ cộng dồn chung: movement > 0 là nội dung đi lên (cuộn sang video kế tiếp) → ẩn / thu gọn; < 0 là cuộn xuống → hiện lại
static void ACGBarFeed(UIView *bar, CGFloat movement, BOOL paged, BOOL atTop) {
    BOOL hidden = ACGMinimizeEnabled ? ACGBarMinimized(bar) : ACGAutoHideIsHidden(bar);
    gACGFeedCount++;
    if ((movement > 0) != (ACGBarPanTravel > 0)) ACGBarPanTravel = 0;   // đổi chiều: tính lại từ đầu
    ACGBarPanTravel += movement;
    CGFloat hideAt = paged ? 22.0 : 28.0, showAt = paged ? 18.0 : 16.0;
    // Chống nhấp nháy: danh sách thường không đổi trạng thái dock liên tiếp trong 0,45 giây (trừ khi về đầu trang)
    static CFTimeInterval lastToggleAt;
    CFTimeInterval nowT = CACurrentMediaTime();
    BOOL cooling = !paged && !atTop && nowT - lastToggleAt < 0.45;
    if (ACGBarPanTravel >= hideAt && !hidden && !atTop) {
        if (cooling) return;
        lastToggleAt = nowT;
        if (ACGMinimizeEnabled) ACGSetBarMinimized(bar, YES); else ACGAutoHideSet(bar, YES);
        ACGBarPanTravel = 0;
    } else if ((ACGBarPanTravel <= -showAt || atTop) && hidden) {
        if (cooling) return;
        lastToggleAt = nowT;
        if (ACGMinimizeEnabled) ACGSetBarMinimized(bar, NO); else ACGAutoHideSet(bar, NO);
        ACGBarPanTravel = 0;
    }
}

// Đường (1): hook setContentOffset: của khung cuộn dạng danh sách đang được kéo hoặc đang trôi
static void ACGBarOffsetScrolled(UIScrollView *scrollView, UIView *bar) {
    BOOL shortsNow = gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.5;
    if (scrollView.pagingEnabled || !(scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating)) return;
    if (!ACGBarScrollEligible(scrollView, bar)) return;
    CGFloat y = scrollView.contentOffset.y, top = -scrollView.adjustedContentInset.top;
    if (scrollView != ACGBarOffsetScroll) {   // khung mới: lấy mốc, chưa tính quãng
        ACGBarOffsetScroll = scrollView;
        ACGBarOffsetLast = y;
        ACGBarPanTravel = 0;
        return;
    }
    CGFloat delta = y - ACGBarOffsetLast;
    ACGBarOffsetLast = y;
    // Danh sách nạp thêm nội dung hoặc ẩn/hiện dock làm đổi kích thước/inset → offset nhảy: không phải thao tác của người dùng
    static CGFloat lastContentH, lastInsetB;
    CGFloat contentH = scrollView.contentSize.height, insetB = scrollView.adjustedContentInset.bottom;
    BOOL layoutChanged = fabs(contentH - lastContentH) > 1.0 || fabs(insetB - lastInsetB) > 0.5;
    lastContentH = contentH; lastInsetB = insetB;
    if (layoutChanged) { ACGBarPanTravel = 0; return; }
    // Chạm đáy danh sách (kể cả nảy lại): không tính, tránh ẩn/hiện liên tục ở cuối trang
    CGFloat maxY = contentH + insetB - CGRectGetHeight(scrollView.bounds);
    if (y >= maxY - 0.5 && !(scrollView.pagingEnabled)) { ACGBarPanTravel = 0; return; }
    if (fabs(delta) < 0.01) return;
    if (fabs(delta) > 160.0) {   // bước nhảy: danh sách thường thì bỏ; Short mở từ tab khác (khung không đánh dấu paging) nhảy từng trang → tính theo hướng
        if (!shortsNow || CGRectGetHeight(scrollView.bounds) < CGRectGetHeight(bar.window.bounds) * 0.7) return;
        ACGBarFeed(bar, delta > 0 ? 30.0 : -30.0, YES, NO);
        return;
    }
    BOOL atTop = y <= top + 0.5;
    ACGBarFeed(bar, delta, NO, atTop);
}

// Đường (2): ngón tay kéo trên khung cuộn dạng trang (Shorts); với danh sách chỉ dùng lúc thả tay để hiện lại khi đã về đầu trang
@implementation ACGBarScrollTracker
- (void)pan:(UIPanGestureRecognizer *)pan {
    UIScrollView *scrollView = (UIScrollView *)pan.view;
    UIView *bar = ACGMinimizeBar;
    if (bar == nil || ![scrollView isKindOfClass:UIScrollView.class] || !ACGBarUsesPanLogic()) return;
    if (!ACGBarScrollEligible(scrollView, bar)) return;
    CGPoint translation = [pan translationInView:scrollView];
    if (pan.state == UIGestureRecognizerStateBegan || scrollView != ACGBarPanScroll) {
        ACGBarPanScroll = scrollView;
        ACGBarPanLastY = translation.y;
        if (pan.state == UIGestureRecognizerStateBegan) { ACGBarPanTravel = 0; return; }
    }
    BOOL paged = scrollView.pagingEnabled || (gShortsOnScreenAt > 0 && CACurrentMediaTime() - gShortsOnScreenAt < 2.5 &&
                                              CGRectGetHeight(scrollView.bounds) >= CGRectGetHeight(bar.window.bounds) * 0.7);
    CGFloat top = -scrollView.adjustedContentInset.top;
    BOOL atTop = scrollView.contentOffset.y <= top + 0.5 && !paged;
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        BOOL hidden = ACGMinimizeEnabled ? ACGBarMinimized(bar) : ACGAutoHideIsHidden(bar);
        if (atTop && hidden) { if (ACGMinimizeEnabled) ACGSetBarMinimized(bar, NO); else ACGAutoHideSet(bar, NO); }
        ACGBarPanScroll = nil;
        return;
    }
    if (pan.state != UIGestureRecognizerStateChanged || !paged) return;
    CGFloat step = translation.y - ACGBarPanLastY;
    ACGBarPanLastY = translation.y;
    if (fabs(translation.x) > fabs(translation.y) * 1.5 && fabs(translation.x) > 24.0) return;   // vuốt ngang: bỏ qua
    if (fabs(step) < 0.5 || fabs(step) > 240.0) return;
    ACGBarFeed(bar, -step, YES, NO);   // ngón tay kéo lên (step âm) = nội dung đi lên
}
@end

// Gắn bộ theo dõi ngón tay vào khung cuộn chính (một lần cho mỗi khung); gọi từ hook setContentOffset: nên phải nhẹ
static void ACGBarAttachPan(UIScrollView *scrollView, UIView *bar) {
    if (objc_getAssociatedObject(scrollView, ACGBarPanAssociation) != nil) return;
    if (!ACGBarScrollEligible(scrollView, bar)) return;
    static ACGBarScrollTracker *tracker;
    if (tracker == nil) tracker = [ACGBarScrollTracker new];
    objc_setAssociatedObject(scrollView, ACGBarPanAssociation, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [scrollView.panGestureRecognizer addTarget:tracker action:@selector(pan:)];
}

static IMP OriginalScrollSetContentOffset;


static void ACGScrollMoved(UIScrollView *receiver) {
    UIView *bar = ACGMinimizeBar;
    if (bar == nil) return;   // chưa có thanh tab để điều khiển: không còn việc nào ở dưới (trước đây vẫn chạy qua các điều kiện)
    if (gMenu != nil || gSheetBackdrop != nil) { if (ACGScrollInAutoACUI(receiver)) return; }   // cuộn trong menu AutoAC không được ẩn / hiện dock
    // Một lần cuộn gọi cả setContentOffset: lẫn _notifyDidScroll (cùng khung, cùng offset, cách nhau vài micro giây): chỉ xử lý lần đầu.
    // Lần thứ hai trước đây luôn ra delta 0 nên bỏ không đổi kết quả, chỉ tốn CPU (cuộn 120Hz → hơn 200 lần gọi/giây).
    static __weak UIScrollView *lastReceiver;
    static CGFloat lastOffsetY;
    static CFTimeInterval lastAt;
    CFTimeInterval nowAt = CACurrentMediaTime();
    CGFloat offsetY = receiver.contentOffset.y;
    if (receiver == lastReceiver && offsetY == lastOffsetY && nowAt - lastAt < 0.004) return;
    lastReceiver = receiver; lastOffsetY = offsetY; lastAt = nowAt;
    if (bar != nil && CGRectGetHeight(receiver.bounds) >= 300.0 && receiver.window == bar.window && (receiver.isTracking || receiver.isDragging || receiver.isDecelerating)) {
        gACGEligibleCount++;
        static CFTimeInterval lastDesc;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - lastDesc > 1.0 && AutoACLogLevel() > 0) {   // mô tả khung cuộn đang kéo, mỗi giây một lần, chỉ khi bật Nhật ký chẩn đoán
            lastDesc = now;
            gACGLastScrollDesc = [NSString stringWithFormat:@"%@ %.0fx%.0f offsetY=%.0f paging=%d range=%.0f", NSStringFromClass(receiver.class),
                receiver.bounds.size.width, receiver.bounds.size.height, receiver.contentOffset.y, receiver.pagingEnabled,
                receiver.contentSize.height - receiver.bounds.size.height];
        }
    }
    if (bar == nil) return;
    if (ACGBarUsesPanLogic()) {   // mọi tab ngoài Trang chủ (cả thu gọn bật lẫn tắt)
        ACGBarAttachPan(receiver, bar);
        ACGBarOffsetScrolled(receiver, bar);
        return;
    }
    if (!ACGMinimizeEnabled) return;   // Trang chủ khi thu gọn tắt: YouTube tự ẩn
    ACGAutoHideSet(bar, NO);   // bật thu gọn: nếu thanh còn đang bị ẩn bởi chế độ tự ẩn thì hiện lại
    if (objc_getAssociatedObject(receiver, ACGMinimizePanAssociation) == nil && receiver.isTracking) {
        static ACGMinimizePanTracker *tracker;
        if (tracker == nil) tracker = [ACGMinimizePanTracker new];
        objc_setAssociatedObject(receiver, ACGMinimizePanAssociation, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [receiver.panGestureRecognizer addTarget:tracker action:@selector(pan:)];
        if (ACGMinimizeEligible(receiver, bar)) {
            ACGMinimizeActive = YES;
            ACGMinimizeScroll = receiver;
            ACGMinimizeLastOffset = receiver.contentOffset.y;
        }
        return;
    }
    if (receiver != ACGMinimizeScroll) return;
    CGFloat y = receiver.contentOffset.y;
    BOOL minimized = ACGBarMinimized(bar);
    if (y <= -receiver.adjustedContentInset.top + 0.5) {
        ACGMinimizeLastOffset = y;
        if (minimized) ACGSetBarMinimized(bar, NO);
        else if (ACGMinimizeProgress > 0.0) ACGApplyMinimizeProgress(bar, 0.0, receiver.isTracking);
        return;
    }
    if (!ACGMinimizeActive || !receiver.isTracking) return;
    CGFloat delta = y - ACGMinimizeLastOffset;
    ACGMinimizeLastOffset = y;
    if (fabs(delta) < 0.01) return;
    CGFloat progress = ACGMinimizeProgress + delta / ACGMinimizeDistance;
    progress = MAX(minimized ? 0.01 : 0.0, MIN(1.0, progress));
    if (!minimized && progress >= 1.0) {
        ACGMinimizeActive = NO;
        ACGSetBarMinimized(bar, YES);
        return;
    }
    ACGApplyMinimizeProgress(bar, progress, YES);
}

static void ACGScrollSetContentOffset(UIScrollView *receiver, SEL selector, CGPoint offset) {
    if (OriginalScrollSetContentOffset != NULL) {
        ((void (*)(id, SEL, CGPoint))OriginalScrollSetContentOffset)(receiver, selector, offset);
    }
    gACGScrollSetCount++;
    ACGScrollMoved(receiver);
}

// YouTube / iOS mới có thể đổi contentOffset không qua setContentOffset: công khai: bắt thêm ở _notifyDidScroll (nơi UIKit báo scrollViewDidScroll).
// Hai đường dùng chung mốc offset nên một lần cuộn không bị tính hai lần.
static IMP OriginalScrollNotifyDidScroll;
static void ACGScrollNotifyDidScroll(UIScrollView *receiver, SEL selector) {
    if (OriginalScrollNotifyDidScroll != NULL) ((void (*)(id, SEL))OriginalScrollNotifyDidScroll)(receiver, selector);
    gACGScrollNotifyCount++;
    if ([receiver isKindOfClass:UIScrollView.class]) ACGScrollMoved(receiver);
}

static IMP OriginalHidePivotBarOnScroll;
static IMP OriginalUpdatePivotBarVisibility;

static BOOL ACGHidePivotBarOnScroll(id receiver, SEL selector) {
    if (ACGMinimizeEnabled) return NO;
    return OriginalHidePivotBarOnScroll != NULL &&
        ((BOOL (*)(id, SEL))OriginalHidePivotBarOnScroll)(receiver, selector);
}

static void ACGUpdatePivotBarVisibility(id receiver, SEL selector, UIScrollView *scrollView,
                                           CGFloat offsetY, BOOL atBottom) {
    if (ACGMinimizeEnabled) return;
    if (OriginalUpdatePivotBarVisibility != NULL) {
        ((void (*)(id, SEL, id, CGFloat, BOOL))OriginalUpdatePivotBarVisibility)(
            receiver, selector, scrollView, offsetY, atBottom);
    }
}


NSInteger ACGFrostedTabBarMode(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:@"ACG.Preference.Tabs.Frosted"];
    if ([stored respondsToSelector:@selector(integerValue)]) return MAX(0, MIN(2, [stored integerValue]));
    return ACGFeatureEnabled(@"ACG.Preference.Tabs.FrostedHidden") ? 2 : 0;
}

static IMP OriginalFrostedPermitted;

static BOOL ACGFrostedPermitted(id receiver, SEL selector) {
    NSInteger mode = ACGMasterEnabled() ? ACGFrostedTabBarMode() : 0;
    if (mode == 1) return YES;
    if (mode == 2) return NO;
    return OriginalFrostedPermitted != NULL && ((BOOL (*)(id, SEL))OriginalFrostedPermitted)(receiver, selector);
}

static NSString *ACGColorText(UIColor *color) {
    if (color == nil) return @"nil";
    CGFloat red = 0.0, green = 0.0, blue = 0.0, alpha = 0.0;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) return @"?";
    return [NSString stringWithFormat:@"%.2f,%.2f,%.2f,%.2f", red, green, blue, alpha];
}

static NSString *ACGPivotItemColors(UIView *item) {
    if (item == nil) return @"-";
    UIImageView *icon = ACGFindImageView(item);
    UILabel *label = ACGFindNativeLabel(item);
    return [NSString stringWithFormat:@"%@ icon=%@ label=%@", ACGPivotItemIdentifier(item) ?: @"?",
            ACGColorText(icon.tintColor), ACGColorText(label.textColor)];
}

static void ACGLogPivotState(UIView *receiver) {
    if (receiver.window == nil || !ACGDebugLogsEnabled()) return;
    UIView *selected = ACGSelectedPivotItem(receiver);
    UIView *other = nil;
    for (UIView *item in ACGSortedPivotItems(receiver)) {
        if (item != selected && !item.hidden) {
            other = item;
            break;
        }
    }
    NSString *selectedID = ACGPivotItemIdentifier(selected);
    NSString *state = [NSString stringWithFormat:
        @"tab=%@ shorts=%d minimized=%d alpha=%.2f hidden=%d bg=%@ style=%ld trait=%ld selected[%@] other[%@]",
        selectedID ?: @"none", [selectedID isEqualToString:@"FEshorts"], ACGBarMinimized(receiver),
        receiver.alpha, receiver.hidden, ACGColorText(receiver.backgroundColor),
        (long)receiver.overrideUserInterfaceStyle, (long)receiver.traitCollection.userInterfaceStyle,
        ACGPivotItemColors(selected), ACGPivotItemColors(other)];
    static NSString *lastState;
    if ([state isEqualToString:lastState]) return;
    lastState = state;
    ACGDebugLog(@"tabbar", @"%@", state);
}

// ── Kính lỏng tối: nền thanh tab kính lỏng của YouTube được phủ thêm lớp đen mờ nhẹ, và thanh luôn dùng giao diện tối
//    nên icon, nhãn trắng và rõ trên mọi nền (trang chủ sáng, video sáng…). Chỉ chạy ở kiểu thanh tab "Kính lỏng". ──
static const void *ACGDarkScrimAppliedKey = &ACGDarkScrimAppliedKey;
static const void *ACGBarForcedDarkKey = &ACGBarForcedDarkKey;

static void ACGDarkenGlassIn(UIView *view, NSInteger depth, BOOL dark) {
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    for (UIView *subview in view.subviews) {
        if ([NSStringFromClass(subview.class) containsString:@"PivotBarItemView"]) continue;
        if (objc_getAssociatedObject(subview, ACGGlassLensMarkKey) != nil) continue;
        if (glassClass != Nil && [subview isKindOfClass:UIVisualEffectView.class]) {
            UIVisualEffectView *effectView = (UIVisualEffectView *)subview;
            BOOL mine = [objc_getAssociatedObject(effectView, ACGDarkScrimAppliedKey) boolValue];
            if (dark && [effectView.effect isKindOfClass:glassClass]) {
                // đặt lại mỗi lượt vì độ đậm đổi khi vào / ra tab Short (trong suốt hơn)
                CGFloat curA = 0, curW = 0;
                UIColor *curBg = effectView.contentView.backgroundColor;
                BOOL same = mine && curBg && [curBg getWhite:&curW alpha:&curA] && curW < 0.01 && fabs(curA - gACGDarkScrimNow) < 0.005;
                if (!same) effectView.contentView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:gACGDarkScrimNow];
                if (effectView.overrideUserInterfaceStyle != UIUserInterfaceStyleDark) effectView.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
                if (!mine) objc_setAssociatedObject(effectView, ACGDarkScrimAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if (!dark && mine) {
                effectView.contentView.backgroundColor = nil;
                effectView.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
                objc_setAssociatedObject(effectView, ACGDarkScrimAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        if (depth > 0) ACGDarkenGlassIn(subview, depth - 1, dark);
    }
}

static const void *ACGBarForcedLightKey = &ACGBarForcedLightKey;

// Tab Short + app sáng: nền thanh trắng (YouTube phủ thanh tối ở Short). Trả về số lớp kính đã phủ trắng; on = NO thì gỡ phần AutoAC đã phủ.
static NSInteger ACGWhitenGlassIn(UIView *view, NSInteger depth, BOOL on) {
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    NSInteger count = 0;
    for (UIView *subview in view.subviews) {
        if ([NSStringFromClass(subview.class) containsString:@"PivotBarItemView"]) continue;
        if (objc_getAssociatedObject(subview, ACGGlassLensMarkKey) != nil) continue;
        if (glassClass != Nil && [subview isKindOfClass:UIVisualEffectView.class]) {
            UIVisualEffectView *effectView = (UIVisualEffectView *)subview;
            BOOL mine = [objc_getAssociatedObject(effectView, ACGWhiteScrimAppliedKey) boolValue];
            if (on && [effectView.effect isKindOfClass:glassClass]) {
                effectView.contentView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:gACGWhiteScrimNow];
                if (effectView.overrideUserInterfaceStyle != UIUserInterfaceStyleLight) effectView.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
                if (!mine) objc_setAssociatedObject(effectView, ACGWhiteScrimAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                count++;
            } else if (!on && mine) {
                effectView.contentView.backgroundColor = nil;
                effectView.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
                objc_setAssociatedObject(effectView, ACGWhiteScrimAppliedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        if (depth > 0) count += ACGWhitenGlassIn(subview, depth - 1, on);
    }
    return count;
}

// Nền đen còn sót của YouTube ở Short (view đặc màu tối, hoặc lớp mờ không phải kính lỏng như UIBlurEffect tối): phủ trắng, nhớ màu gốc để gỡ khi rời Short.
static const void *ACGShortsPaintedKey = &ACGShortsPaintedKey;

static BOOL ACGColorIsDarkSolid(UIColor *c) {
    if (c == nil) return NO;
    CGFloat r = 1, g = 1, b = 1, a = 0, w = 1;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) return a > 0.3 && (r + g + b) / 3.0 < 0.35;
    if ([c getWhite:&w alpha:&a]) return a > 0.3 && w < 0.35;
    return NO;
}

// Phủ trắng một view nếu là lớp mờ không phải kính lỏng hoặc view đặc màu tối. Trả về YES nếu đã phủ.
static BOOL ACGPaintOneViewWhite(UIView *sub, NSMapTable<UIView *, NSDictionary *> *saved) {
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    if (gACGPaintForDark) {   // app tối + tab Short: chỉ gỡ nền đen đặc để thấy video phía sau; lớp mờ / kính để nguyên
        if ([sub isKindOfClass:UIVisualEffectView.class] || !ACGColorIsDarkSolid(sub.backgroundColor)) return NO;
        if (![saved objectForKey:sub]) [saved setObject:@{@"bg": (id)(sub.backgroundColor ?: (id)NSNull.null)} forKey:sub];
        sub.backgroundColor = UIColor.clearColor;
        return YES;
    }
    if ([sub isKindOfClass:UIVisualEffectView.class]) {
        UIVisualEffectView *ev = (UIVisualEffectView *)sub;
        if (glassClass != Nil && [ev.effect isKindOfClass:glassClass]) return NO;   // kính lỏng đã có ACGWhitenGlassIn lo
        if (![saved objectForKey:ev]) [saved setObject:@{@"bg": (id)(ev.contentView.backgroundColor ?: (id)NSNull.null), @"style": @(ev.overrideUserInterfaceStyle)} forKey:ev];
        ev.contentView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:ACGWhiteScrimAlpha];
        if (ev.overrideUserInterfaceStyle != UIUserInterfaceStyleLight) ev.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        return YES;
    }
    if (ACGColorIsDarkSolid(sub.backgroundColor)) {
        if (![saved objectForKey:sub]) [saved setObject:@{@"bg": (id)(sub.backgroundColor ?: (id)NSNull.null)} forKey:sub];
        sub.backgroundColor = [UIColor colorWithWhite:1.0 alpha:ACGWhiteScrimAlpha];
        return YES;
    }
    return NO;
}

static NSInteger ACGPaintDarkViewsWhite(UIView *view, NSInteger depth, NSMapTable<UIView *, NSDictionary *> *saved) {
    NSInteger count = 0;
    for (UIView *sub in view.subviews) {
        if ([NSStringFromClass(sub.class) containsString:@"PivotBarItemView"]) continue;
        if (ACGPaintOneViewWhite(sub, saved)) count++;
        if (depth > 0) count += ACGPaintDarkViewsWhite(sub, depth - 1, saved);
    }
    return count;
}

// Nền đen của Short có thể nằm NGOÀI YTPivotBarView (view cha chứa thanh, hoặc view anh em phía sau thanh, kể cả dải an toàn phía dưới).
// Chỉ đụng tới view thấp (cỡ thanh tab + dải an toàn) nằm ở đáy màn hình để không bao giờ phủ trắng khung video.
static NSInteger ACGPaintDarkNearBar(UIView *bar, NSMapTable<UIView *, NSDictionary *> *saved) {
    UIView *parent = bar.superview;
    UIWindow *window = bar.window;
    if (!parent || !window) return 0;
    CGRect barRect = [bar convertRect:bar.bounds toView:window];
    CGFloat limitH = CGRectGetHeight(barRect) + window.safeAreaInsets.bottom + 60.0;
    NSInteger count = 0;
    if (parent != window && CGRectGetHeight(parent.bounds) <= limitH && ACGPaintOneViewWhite(parent, saved)) count++;
    for (UIView *sib in parent.subviews) {
        if (sib == bar || sib.hidden || sib.alpha < 0.01 || CGRectGetHeight(sib.bounds) > limitH) continue;
        CGRect r = [sib convertRect:sib.bounds toView:window];
        if (CGRectGetMinY(r) < CGRectGetMinY(barRect) - 30.0 || CGRectGetWidth(r) < CGRectGetWidth(window.bounds) * 0.5) continue;
        if (ACGPaintOneViewWhite(sib, saved)) count++;
        count += ACGPaintDarkViewsWhite(sib, 2, saved);
    }
    return count;
}

static void ACGRestorePaintedViews(UIView *bar) {
    NSMapTable<UIView *, NSDictionary *> *saved = objc_getAssociatedObject(bar, ACGShortsPaintedKey);
    if (!saved) return;
    for (UIView *v in saved.keyEnumerator.allObjects) {
        NSDictionary *d = [saved objectForKey:v];
        id bg = d[@"bg"];
        UIColor *color = [bg isKindOfClass:UIColor.class] ? bg : nil;
        if ([v isKindOfClass:UIVisualEffectView.class]) {
            ((UIVisualEffectView *)v).contentView.backgroundColor = color;
            v.overrideUserInterfaceStyle = (UIUserInterfaceStyle)[d[@"style"] integerValue];
        } else v.backgroundColor = color;
    }
    [saved removeAllObjects];
}

static const void *ACGItemLightForcedKey = &ACGItemLightForcedKey;
// Short sáng: ép mọi icon / nhãn của ô gốc sang màu đen (YouTube đặt chúng trắng ở Short bằng nhiều đường khác nhau)
static void ACGForceInkDeep(UIView *v, UIColor *ink, UIView *photo, int depth) {
    if (depth > 7 || v == photo) return;
    if (v.tag == ACGExtraIconTag || v.tag == ACGExtraLabelTag) return;
    if ([v isKindOfClass:UIImageView.class]) {
        UIImageView *iv = (UIImageView *)v;
        if (iv.image != nil) {
            if (iv.image.renderingMode != UIImageRenderingModeAlwaysTemplate) iv.image = [iv.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            if (![iv.tintColor isEqual:ink]) iv.tintColor = ink;
        }
    } else if ([v isKindOfClass:UILabel.class]) {
        ACGSetLabelColor((UILabel *)v, ink);
    } else if ([v isKindOfClass:UIButton.class]) {
        if (![v.tintColor isEqual:ink]) v.tintColor = ink;
    }
    for (UIView *sub in v.subviews) ACGForceInkDeep(sub, ink, photo, depth + 1);
}
static void ACGApplyShortsLightFill(UIView *bar, BOOL on) {
    BOOL was = [objc_getAssociatedObject(bar, ACGBarWhitenedKey) boolValue];
    if (!on && !was) return;
    NSInteger glass = ACGWhitenGlassIn(bar, 4, on);
    if (on) {
        NSMapTable<UIView *, NSDictionary *> *saved = objc_getAssociatedObject(bar, ACGShortsPaintedKey);
        if (!saved) { saved = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(bar, ACGShortsPaintedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        glass += ACGPaintDarkViewsWhite(bar, 5, saved);
        glass += ACGPaintDarkNearBar(bar, saved);
        if (ACGColorIsDarkSolid(bar.backgroundColor)) { glass += ACGPaintOneViewWhite(bar, saved) ? 1 : 0; }
        if (on != was) {   // vừa vào Short: YouTube hay đặt lại nền đen sau lượt bố cục này, nên bố cục lại sau một nhịp
            __weak UIView *weakBar = bar;
            for (NSNumber *delay in @[@0.25, @0.7]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakBar setNeedsLayout]; });
            }
        }
    } else ACGRestorePaintedViews(bar);
    BOOL whiteBg = [objc_getAssociatedObject(bar, ACGBarWhiteBgKey) boolValue];
    if (on && glass == 0 && !whiteBg) {   // thanh Short không có lớp kính nào để phủ: tô thẳng nền thanh màu trắng
        bar.backgroundColor = [UIColor colorWithWhite:1.0 alpha:ACGWhiteScrimAlpha];
        objc_setAssociatedObject(bar, ACGBarWhiteBgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ((!on || glass > 0) && whiteBg) {
        bar.backgroundColor = UIColor.clearColor;
        objc_setAssociatedObject(bar, ACGBarWhiteBgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    objc_setAssociatedObject(bar, ACGBarWhitenedKey, on ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (on) {   // mỗi lần bố cục thanh ở Short sáng: ép lại icon / nhãn đen cho mọi ô (YouTube hay đặt lại trắng)
        NSMutableArray<UIView *> *items = [NSMutableArray array];
        ACGCollectPivotItems(bar, items);
        for (UIView *item in items) {
            // YouTube đặt từng ô sang giao diện tối ở Short nên icon / nhãn gốc (màu động) vẫn trắng: ép từng ô sang giao diện sáng
            if (item.overrideUserInterfaceStyle != UIUserInterfaceStyleLight) item.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
            objc_setAssociatedObject(item, ACGItemLightForcedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ACGForceWhiteNativeIcon(item);
            if ([item viewWithTag:ACGExtraIconTag] == nil && !(ACGTintMode == 2 && ACGPivotItemSelected(item))) {
                ACGForceInkDeep(item, ACGTabInk(item), ACGFindPhotoView(item), 0);
            }
        }
    } else if (was) {   // rời Short / đổi sang tối: trả giao diện các ô về mặc định
        NSMutableArray<UIView *> *items = [NSMutableArray array];
        ACGCollectPivotItems(bar, items);
        for (UIView *item in items) {
            if (![objc_getAssociatedObject(item, ACGItemLightForcedKey) boolValue]) continue;
            item.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
            objc_setAssociatedObject(item, ACGItemLightForcedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    if (on != was) ACGRecolorExtraTabs(bar);   // vào / ra Short: tô lại icon và nhãn (đen trên nền trắng) vì YouTube đổi màu ô gốc chậm hơn một nhịp
}

// Tab Short + app tối: gỡ nền đen đặc YouTube phủ quanh dock để dock trong suốt (kính chỉ còn lớp tối nhẹ). Nhớ màu gốc để trả lại khi rời Short.
static const void *ACGBarShortsClearKey = &ACGBarShortsClearKey;
static void ACGApplyShortsDarkClear(UIView *bar, BOOL on) {
    BOOL was = [objc_getAssociatedObject(bar, ACGBarShortsClearKey) boolValue];
    if (!on && !was) return;
    if (on) {
        NSMapTable<UIView *, NSDictionary *> *saved = objc_getAssociatedObject(bar, ACGShortsPaintedKey);
        if (!saved) { saved = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(bar, ACGShortsPaintedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        gACGPaintForDark = YES;
        ACGPaintDarkViewsWhite(bar, 5, saved);
        ACGPaintDarkNearBar(bar, saved);
        if (ACGColorIsDarkSolid(bar.backgroundColor)) ACGPaintOneViewWhite(bar, saved);
        gACGPaintForDark = NO;
        if (!was) {   // YouTube hay đặt lại nền đen sau lượt bố cục này: bố cục lại sau một nhịp
            __weak UIView *weakBar = bar;
            for (NSNumber *delay in @[@0.25, @0.7]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakBar setNeedsLayout]; });
            }
        }
    } else ACGRestorePaintedViews(bar);
    objc_setAssociatedObject(bar, ACGBarShortsClearKey, on ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Dải đen dưới thanh tab, ở chân video Short: view đặc màu tối nằm đè lên vùng thanh tab hoặc dính đáy màn hình (có thể ở bất kỳ nhánh nào của cửa sổ,
// không chỉ cùng cha với thanh). Gỡ nền, nhớ màu gốc để trả lại khi rời Short.
static const void *ACGBarFootClearKey = &ACGBarFootClearKey;
static const void *ACGBarFootStampKey = &ACGBarFootStampKey;
// Màu nền có thể là màu động (đen ở giao diện tối): Short đặt cây view sang tối nên phải giải màu theo trait của chính view, không theo trait chung
static BOOL ACGViewBgIsDarkSolid(UIView *v) {
    UIColor *c = v.backgroundColor;
    if (c != nil) {
        UIColor *resolved = [c resolvedColorWithTraitCollection:v.traitCollection];
        if (ACGColorIsDarkSolid(resolved) || ACGColorIsDarkSolid(c)) return YES;
    }
    CGColorRef cg = v.layer.backgroundColor;
    return cg != NULL && ACGColorIsDarkSolid([UIColor colorWithCGColor:cg]);
}
static NSMutableArray<NSString *> *gACGFootCleared;   // lớp đã gỡ nền (cho báo cáo chẩn đoán)
static void ACGFootScan(UIView *v, int depth, UIView *bar, CGRect barRect, UIWindow *window, NSMapTable<UIView *, NSDictionary *> *saved, NSInteger *count, BOOL allowTall) {
    if (depth > 16 || v == bar || v.hidden || v.alpha < 0.01) return;
    // allowTall (app sáng): nền đen của chính trình phát Short phủ cả màn hình và nằm sau dock; gỡ nền đó (và cả khung cuộn) để dock trong suốt, không có dải màu nào
    if (v != window && !ACGIsPivotBarView(v) && ![v isKindOfClass:UIVisualEffectView.class] && ![v isKindOfClass:UIImageView.class] &&
        (allowTall || ![v isKindOfClass:UIScrollView.class]) && ACGViewBgIsDarkSolid(v)) {   // kiểm màu trước: rẻ hơn convertRect cho mọi view
        CGRect r = [v convertRect:v.bounds toView:window];
        CGFloat wh = CGRectGetHeight(window.bounds), ww = CGRectGetWidth(window.bounds);
        CGRect inter = CGRectIntersection(r, barRect);
        BOOL under = !CGRectIsNull(inter) && CGRectGetHeight(inter) >= CGRectGetHeight(barRect) * 0.5 && CGRectGetWidth(inter) >= CGRectGetWidth(barRect) * 0.5;
        BOOL foot = CGRectGetMaxY(r) >= wh - 1.0 && CGRectGetWidth(r) >= ww * 0.8;
        if ((under || foot) && (allowTall || CGRectGetHeight(r) <= wh * 0.6) && CGRectGetHeight(r) > 1.0) {
            if (![saved objectForKey:v]) [saved setObject:@{@"bg": (id)(v.backgroundColor ?: (id)NSNull.null)} forKey:v];
            v.backgroundColor = UIColor.clearColor;
            v.layer.backgroundColor = NULL;
            (*count)++;
            if (!gACGFootCleared) gACGFootCleared = [NSMutableArray array];
            if (gACGFootCleared.count < 8) [gACGFootCleared addObject:[NSString stringWithFormat:@"%@ %.0fx%.0f", NSStringFromClass(v.class), CGRectGetWidth(r), CGRectGetHeight(r)]];
        }
    }
    for (UIView *sub in v.subviews) ACGFootScan(sub, depth + 1, bar, barRect, window, saved, count, allowTall);
}
static void ACGClearShortsFootBlack(UIView *bar, BOOL on) {
    BOOL was = [objc_getAssociatedObject(bar, ACGBarFootClearKey) boolValue];
    if (!on) {
        if (was) { ACGRestorePaintedViews(bar); objc_setAssociatedObject(bar, ACGBarFootClearKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    UIWindow *window = bar.window;
    if (!window) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (was && now - [objc_getAssociatedObject(bar, ACGBarFootStampKey) doubleValue] < 0.5) return;   // YouTube đặt lại nền sau bố cục: quét lại nhưng không quá 2 lần / giây
    objc_setAssociatedObject(bar, ACGBarFootStampKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMapTable<UIView *, NSDictionary *> *saved = objc_getAssociatedObject(bar, ACGShortsPaintedKey);
    if (!saved) { saved = [NSMapTable weakToStrongObjectsMapTable]; objc_setAssociatedObject(bar, ACGShortsPaintedKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CGRect barRect = [bar convertRect:bar.bounds toView:window];
    NSInteger count = 0;
    [gACGFootCleared removeAllObjects];
    ACGFootScan(window, 0, bar, barRect, window, saved, &count, !ACGAppIsDark(bar));
    if (!was) AutoACEvent(AutoACT(@"Short: gỡ %ld lớp nền đen dưới thanh tab: %@"), (long)count, [gACGFootCleared componentsJoinedByString:@", "] ?: @"");
    objc_setAssociatedObject(bar, ACGBarFootClearKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static const void *ACGWindowStyleWatchKey = &ACGWindowStyleWatchKey;
static void ACGWatchWindowStyle(UIWindow *window) {
    if (window == nil || objc_getAssociatedObject(window, ACGWindowStyleWatchKey) != nil) return;
    objc_setAssociatedObject(window, ACGWindowStyleWatchKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // iOS 17+: tra lớp và hàm lúc chạy (không viết thẳng UITraitUserInterfaceStyle / registerForTraitChanges) để build được cả với SDK cũ hơn 17
    Class styleTrait = NSClassFromString(@"UITraitUserInterfaceStyle");
    SEL registerSel = NSSelectorFromString(@"registerForTraitChanges:withHandler:");
    if (styleTrait != Nil && [window respondsToSelector:registerSel]) {
        void (^handler)(id, UITraitCollection *) = ^(id env, UITraitCollection *previous) {
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;   // hệ thống đổi sáng/tối tạm thời để chụp ảnh chuyển app: không cần làm mới
            AutoACEvent(AutoACT(@"đổi giao diện sáng/tối → làm mới thanh tab"));
            ACGRefreshPivotBarBackground();
            for (NSNumber *delay in @[@0.15, @0.5]) {   // YouTube đổi màu ô gốc chậm hơn một nhịp
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ ACGRefreshPivotBarBackground(); });
            }
        };
        ((id (*)(id, SEL, id, id))objc_msgSend)(window, registerSel, @[styleTrait], handler);
    }
}

static const void *ACGShortsBackdropKey = &ACGShortsBackdropKey;
static void ACGApplyShortsBackdrop(UIView *bar, BOOL shorts) {
    UIView *host = bar.superview;
    if (host == nil) return;
    id saved = objc_getAssociatedObject(host, ACGShortsBackdropKey);
    if (shorts) {
        if (saved == nil) objc_setAssociatedObject(host, ACGShortsBackdropKey, host.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![host.backgroundColor isEqual:UIColor.blackColor]) host.backgroundColor = UIColor.blackColor;
    } else if (saved != nil) {
        host.backgroundColor = saved == NSNull.null ? nil : saved;
        objc_setAssociatedObject(host, ACGShortsBackdropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void ACGApplyBarDarkGlass(UIView *bar, BOOL dark) {
    ACGWatchWindowStyle(bar.window);
    gACGShortsTabActive = ACGBarShowsShorts(bar);
    if (ACGTabBarGlassMode() != 2) {   // kính lỏng tắt (hoặc chế độ an toàn): không ép giao diện / phủ gì lên thanh, gỡ phần đã áp trước đó
        BOOL had = [objc_getAssociatedObject(bar, ACGBarForcedDarkKey) boolValue] ||
                   [objc_getAssociatedObject(bar, ACGBarForcedLightKey) boolValue];
        if (had) {
            bar.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
            objc_setAssociatedObject(bar, ACGBarForcedDarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(bar, ACGBarForcedLightKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ACGDarkenGlassIn(bar, 4, NO);
        }
        ACGApplyShortsLightFill(bar, NO);
        ACGApplyShortsDarkClear(bar, NO);
        ACGClearShortsFootBlack(bar, NO);
        ACGApplyShortsBackdrop(bar, NO);
        return;
    }
    BOOL onShorts = ACGBarShowsShorts(bar);
    if (onShorts) dark = YES;
    BOOL forced = [objc_getAssociatedObject(bar, ACGBarForcedDarkKey) boolValue];
    if (dark) {
        if (bar.overrideUserInterfaceStyle != UIUserInterfaceStyleDark) bar.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        objc_setAssociatedObject(bar, ACGBarForcedLightKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!forced) objc_setAssociatedObject(bar, ACGBarForcedDarkKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        if (bar.overrideUserInterfaceStyle != UIUserInterfaceStyleLight) bar.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        objc_setAssociatedObject(bar, ACGBarForcedLightKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (forced) objc_setAssociatedObject(bar, ACGBarForcedDarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // Short: YouTube có thể phủ nền đen đặc lên thanh; ở chế độ sáng để trong suốt cho kính hiện ra
        UIColor *bg = bar.backgroundColor;
        CGFloat r = 1.0, g = 1.0, b = 1.0, a = 0.0, w = 1.0;
        BOOL solidDark = NO;
        if (bg != nil && [bg getRed:&r green:&g blue:&b alpha:&a]) solidDark = a > 0.5 && (r + g + b) / 3.0 < 0.25;
        else if (bg != nil && [bg getWhite:&w alpha:&a]) solidDark = a > 0.5 && w < 0.25;
        if (solidDark && ![objc_getAssociatedObject(bar, ACGBarWhiteBgKey) boolValue]) bar.backgroundColor = UIColor.clearColor;
    }
    gACGDarkScrimNow = ACGDarkScrimAlpha;   // 2.1.84: dock Short giống mọi tab: kính đen mờ trong suốt cùng độ đậm
    if (dark || forced) ACGDarkenGlassIn(bar, 4, dark);
    // Tab Short + app sáng: nền trắng trong suốt (icon, nhãn đen theo ACGTabInk); app tối: nền tối trong suốt; tab khác: gỡ
    gACGWhiteScrimNow = ACGWhiteScrimAlpha;   // 2.1.101: Short sáng dùng đúng độ đậm như mọi tab (đảo của Short tối)
    ACGApplyShortsLightFill(bar, NO);   // chỉ để gỡ phần đã sơn ở bản cũ; không còn sơn / quét lớp nền (nguyên nhân chớp video Short)
    ACGApplyShortsDarkClear(bar, NO);
    ACGClearShortsFootBlack(bar, NO);
    ACGApplyShortsBackdrop(bar, onShorts);
    // 2.1.84: dock ở MỌI tab cùng một kiểu kính lỏng: sáng → kính trắng trong suốt (icon, nhãn đen); tối → kính đen mờ (icon, nhãn trắng)
    // Kính thuần: không phủ lớp trắng mờ dưới kính Apple; gỡ lớp đã phủ nếu còn
    ACGWhitenGlassIn(bar, 4, NO);
}

static void ACGApplyPivotBarBackgroundInner(UIView *receiver);

void ACGApplyPivotBarBackground(UIView *receiver) {
    ACGApplyPivotBarBackgroundInner(receiver);
    ACGLogPivotState(receiver);
}

static void ACGApplyPivotBarBackgroundInner(UIView *receiver) {
    if (ACGRefreshTabTint()) {
        for (UIView *item in ACGSortedPivotItems(receiver)) {
            ACGRestyleSelectedTab(item);
            ACGApplyPivotItemPresentation(item);
        }
    }
    SEL blurSelector = NSSelectorFromString(@"blurView");
    UIView *blur = [receiver respondsToSelector:blurSelector]
        ? ((id (*)(id, SEL))objc_msgSend)(receiver, blurSelector)
        : nil;
    ACGPlainMiniSync(receiver);
    ACGGlassLensSync(receiver);
    ACGApplyBarDarkGlass(receiver, ACGAppIsDark(receiver));   // chế độ tối: kính đen nhạt, icon trắng; chế độ sáng: kính trong, icon đen (không ép tối)
    BOOL applied = [objc_getAssociatedObject(
        receiver, ACGPivotBarSolidAssociation) boolValue];
    if (!ACGMasterEnabled() || ACGFrostedTabBarMode() != 2) {
        if (!applied) return;
        blur.hidden = NO;
        receiver.backgroundColor = UIColor.clearColor;
        receiver.opaque = NO;
        objc_setAssociatedObject(receiver, ACGPivotBarSolidAssociation,
                                 nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    UIUserInterfaceStyle style = receiver.traitCollection.userInterfaceStyle;
    if (style == UIUserInterfaceStyleUnspecified) {
        style = receiver.window.traitCollection.userInterfaceStyle;
    }
    UIColor *solid = style == UIUserInterfaceStyleDark
        ? UIColor.blackColor
        : UIColor.whiteColor;
    blur.hidden = YES;
    for (UIView *sibling in receiver.subviews) {
        if (sibling != blur && [sibling isKindOfClass:UIVisualEffectView.class]) {
            sibling.hidden = YES;
        }
    }
    receiver.backgroundColor = solid;
    receiver.opaque = YES;
    objc_setAssociatedObject(receiver, ACGPivotBarSolidAssociation,
                             @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void ACGRefreshPivotBarsInView(UIView *view) {
    if (ACGIsPivotBarView(view)) {
        ACGApplyPivotBarBackground(view);
        ACGRecolorExtraTabs(view);   // tính lại màu icon / nhãn mọi ô theo giao diện hiện tại (kể cả khi override của thanh không đổi)
        return;
    }
    for (UIView *subview in view.subviews) {
        ACGRefreshPivotBarsInView(subview);
    }
}

void ACGRefreshPivotBarBackground(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden) ACGRefreshPivotBarsInView(window);
        }
    }
}

static void ACGPivotBarStyleColors(UIView *receiver, SEL selector) {
    if (OriginalPivotBarStyleColors != NULL) {
        ((void (*)(id, SEL))OriginalPivotBarStyleColors)(receiver, selector);
    }
    ACGApplyPivotBarBackground(receiver);
}

static void ACGPivotBarSetBackgroundStyle(UIView *receiver, SEL selector,
                                             int style) {
    if (OriginalPivotBarSetBackgroundStyle != NULL) {
        ((void (*)(id, SEL, int))OriginalPivotBarSetBackgroundStyle)(
            receiver, selector, style);
    }
    ACGApplyPivotBarBackground(receiver);
}

static NSString *ACGStartupTabToken(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    id stored = [defaults objectForKey:@"ACG.Preference.Tabs.Startup"];
    if ([stored isKindOfClass:NSString.class]) return stored;
    NSArray<NSString *> *legacy = @[@"", @"explore", @"subscriptions",
                                    @"shorts", @"library"];
    NSInteger index = [stored respondsToSelector:@selector(integerValue)]
        ? [stored integerValue] : 0;
    NSString *token = (index > 0 && index < (NSInteger)legacy.count)
        ? legacy[(NSUInteger)index] : @"";
    [defaults setObject:token forKey:@"ACG.Preference.Tabs.Startup"];
    return token;
}

static NSString *ACGStartupPivotIdentifier(NSString *token) {
    if (token.length == 0) return nil;
    NSDictionary<NSString *, NSString *> *known = @{
        @"home": @"FEwhat_to_watch",
        @"explore": @"FEexplore",
        @"subscriptions": @"FEsubscriptions",
        @"shorts": @"FEshorts",
        @"library": @"FElibrary",
        @"you": @"FElibrary"
    };
    NSString *identifier = known[token];
    if (identifier.length != 0) return identifier;
    return ACGStartupIdentifiers[token];
}

static NSString *ACGWantedStartupPivot(void) {
    NSString *identifier = ACGStartupPivotIdentifier(ACGStartupTabToken());
    if (identifier.length != 0) return identifier;
    if (ACGMasterEnabled() &&
        [NSUserDefaults.standardUserDefaults boolForKey:@"ACG.Preference.Tabs.Hidden.Home"] &&
        ACGFirstVisiblePivot.length != 0 && ![ACGFirstVisiblePivot isEqualToString:@"FEwhat_to_watch"]) {
        return ACGFirstVisiblePivot;
    }
    return nil;
}

static __weak id ACGPivotBarControllerRef;

static id ACGPivotControllerForView(UIView *view) {
    if (ACGPivotBarControllerRef != nil) return ACGPivotBarControllerRef;
    SEL lookup = NSSelectorFromString(@"pivotBarItemForIdentifier:");
    UIResponder *responder = view;
    while (responder != nil) {
        if ([responder respondsToSelector:lookup]) {
            ACGPivotBarControllerRef = responder;
            return responder;
        }
        responder = responder.nextResponder;
    }
    return nil;
}

static BOOL ACGNavigateToPivot(id controller, NSString *identifier) {
    if (controller == nil || identifier.length == 0) return NO;
    SEL lookup = NSSelectorFromString(@"pivotBarItemForIdentifier:");
    SEL tap = NSSelectorFromString(@"didTapItemWithRenderer:");
    if (![controller respondsToSelector:lookup] ||
        ![controller respondsToSelector:tap]) {
        return NO;
    }
    id item = ((id (*)(id, SEL, id))objc_msgSend)(controller, lookup, identifier);
    if (item == nil) return NO;
    ((void (*)(id, SEL, id))objc_msgSend)(controller, tap, item);
    return YES;
}

static void ACGApplyStartupTab(UIView *receiver) {
    if (ACGStartupApplied) return;
    NSString *identifier = ACGWantedStartupPivot();
    if (identifier.length == 0) {
        if (ACGFirstVisiblePivot.length != 0) ACGStartupApplied = YES;
        return;
    }
    static NSTimeInterval firstSeen = 0.0;
    const NSTimeInterval now = NSDate.timeIntervalSinceReferenceDate;
    if (firstSeen == 0.0) firstSeen = now;
    if (now - firstSeen > 8.0) {
        ACGStartupApplied = YES;
        return;
    }

    id controller = ACGPivotControllerForView(receiver);

    id target = controller ?: receiver;
    SEL current = NSSelectorFromString(@"selectedPivotIdentifier");
    if ([target respondsToSelector:current]) {
        id selected = ((id (*)(id, SEL))objc_msgSend)(target, current);
        if ([selected isKindOfClass:NSString.class] &&
            [selected caseInsensitiveCompare:identifier] == NSOrderedSame &&
            [NSUserDefaults.standardUserDefaults boolForKey:@"ACG.Preference.Tabs.Hidden.Home"]) {
            SEL selectItem = NSSelectorFromString(@"selectItemWithPivotIdentifier:");
            SEL setSelected = NSSelectorFromString(@"setSelectedPivotIdentifier:");
            if ([controller respondsToSelector:selectItem])
                ((void (*)(id, SEL, id))objc_msgSend)(controller, selectItem, @"FEwhat_to_watch");
            if ([controller respondsToSelector:setSelected])
                ((void (*)(id, SEL, id))objc_msgSend)(controller, setSelected, @"FEwhat_to_watch");
            @try {
                [controller setValue:@"FEwhat_to_watch" forKey:@"_pivotIdentifier"];
            } @catch (__unused NSException *exception) {
            }
            ACGNavigateToPivot(controller, identifier);
            ACGStartupApplied = YES;
            return;
        }
        if ([selected isKindOfClass:NSString.class] &&
            [selected caseInsensitiveCompare:identifier] == NSOrderedSame) {
            ACGStartupApplied = YES;
            return;
        }
    }

    if (ACGNavigateToPivot(controller, identifier)) return;

    SEL select = NSSelectorFromString(@"selectItemWithPivotIdentifier:");
    if ([target respondsToSelector:select]) {
        ((void (*)(id, SEL, id))objc_msgSend)(target, select, identifier);
    }
}

static void ACGSetDefaultSelectedPivot(id receiver, SEL selector, id identifier) {
    NSString *wanted = ACGStartupPivotIdentifier(ACGStartupTabToken());
    if (wanted.length != 0 && !ACGStartupApplied) {
        ACGStartupNative = YES;
        identifier = wanted;
    }
    if (OriginalSetDefaultSelectedPivot != NULL) {
        ((void (*)(id, SEL, id))OriginalSetDefaultSelectedPivot)(receiver, selector,
                                                                identifier);
    }
}

static void ACGScheduleStartupTab(id controller) {
    if (ACGStartupApplied) return;
    if (ACGWantedStartupPivot().length == 0 && ACGFirstVisiblePivot.length != 0) {
        ACGStartupApplied = YES;
        return;
    }
    static BOOL scheduled = NO;
    if (scheduled) return;
    scheduled = YES;
    const double delay = ACGStartupNative ? 0.0 : 0.35;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        scheduled = NO;
        SEL pivotView = NSSelectorFromString(@"pivotBarView");
        UIView *view = [controller respondsToSelector:pivotView]
            ? ((id (*)(id, SEL))objc_msgSend)(controller, pivotView)
            : nil;
        ACGApplyStartupTab(view);
        if (!ACGStartupApplied) ACGScheduleStartupTab(controller);
    });
}

static void ACGPivotControllerAppear(id receiver, SEL selector, BOOL animated) {
    if (OriginalPivotControllerAppear != NULL) {
        ((void (*)(id, SEL, BOOL))OriginalPivotControllerAppear)(receiver, selector,
                                                                animated);
    }
    ACGPivotBarControllerRef = receiver;
    ACGScheduleStartupTab(receiver);
}

static void ACGPivotBarLayout(UIView *receiver, SEL selector) {
    if (OriginalPivotBarLayout != NULL) {
        ((void (*)(id, SEL))OriginalPivotBarLayout)(receiver, selector);
    }
    ACGHideCreateViews(receiver);
    ACGApplyPivotBarBackground(receiver);
}

static IMP OriginalFloatingBarLayout;
static void ACGFloatingBarLayout(UIView *receiver, SEL selector) {
    if (OriginalFloatingBarLayout != NULL) {
        ((void (*)(id, SEL))OriginalFloatingBarLayout)(receiver, selector);
    }
    ACGHideCreateViews(receiver);
    ACGApplyPivotBarBackground(receiver);
}

static void ACGPivotItemLayout(UIView *receiver, SEL selector) {
    if (OriginalPivotItemLayout != NULL) {
        ((void (*)(id, SEL))OriginalPivotItemLayout)(receiver, selector);
    }
    ACGApplyPivotItemPresentation(receiver);
}

static void ACGPivotItemSetSelected(UIView *receiver,
                                       SEL selector,
                                       BOOL selected) {
    BOOL wasSelected = [objc_getAssociatedObject(receiver, ACGTabSelectedAssociation) boolValue];
    if (selected && !wasSelected) {
        // Đổi tab: chốt phạm vi lọc danh sách ngay, không chờ lần quét 0,5 giây. YouTube nạp phần tử của tab mới ngay khi bấm;
        // nếu cờ còn là "Trang chủ" thì hàng Short/bài đăng của tab Đăng ký bị bỏ và để lại ô trống.
        NSString *picked = ACGPivotItemIdentifier(receiver);
        ACGSelectedTabIdent = [picked copy] ?: @"";   // đổi tab: dock hiện lại và bắt đầu theo dõi lại từ đầu
        ACGBarPanScroll = nil;
        ACGBarPanTravel = 0;
        if (ACGMinimizeBar != nil) ACGAutoHideSet(ACGMinimizeBar, NO);
        if (![gListTabIdent ?: @"" isEqualToString:picked ?: @""]) AutoACAction(@"đổi tab: %@ → %@", gListTabIdent.length ? gListTabIdent : @"?", picked.length ? picked : @"?");
        gListTabIdent = picked;
        gListFilterAllowed = [picked isEqualToString:@"FEwhat_to_watch"];
        gListScopeLockUntil = CACurrentMediaTime() + 0.8;
    }
    if (OriginalPivotItemSetSelected != NULL) {
        ((void (*)(id, SEL, BOOL))OriginalPivotItemSetSelected)(
            receiver, selector, selected
        );
    }
    objc_setAssociatedObject(receiver,
                             ACGTabSelectedAssociation,
                             @(selected),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ACGApplyPivotItemPresentation(receiver);
    if (ACGStencilRendering) return;
    if (selected && !wasSelected) ACGRecolorExtraTabs(receiver);
    if (selected) {
        UIView *bar = receiver.superview;
        while (bar != nil && !ACGIsPivotBarView(bar)) {
            bar = bar.superview;
        }
        if (!wasSelected) { ACGSetBarMinimized(bar, NO); ACGAutoHideSet(bar, NO); }
        [bar setNeedsLayout];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        ACGApplyPivotItemPresentation(receiver);
    });
}

static void ACGPivotItemTraitChanged(UIView *receiver,
                                        SEL selector,
                                        UITraitCollection *previous) {
    if (OriginalPivotItemTraitChanged != NULL) {
        ((void (*)(id, SEL, id))OriginalPivotItemTraitChanged)(
            receiver, selector, previous
        );
    }
    ACGApplyPivotItemPresentation(receiver);
    dispatch_async(dispatch_get_main_queue(), ^{
        ACGApplyPivotItemPresentation(receiver);
    });
    ACGRecolorExtraTabs(receiver);
}

void ACGInstallTabBarHooks(void) {
    gACGTabHooked = YES;
    ACGRefreshTabTint();
    ACGInstallClassHook(@"YTFloatingBarExperiment", @"isIconsOnly", (IMP)ACGIsIconsOnly, &OriginalIsIconsOnly);
    ACGInstallInstanceHook(@"YTPivotBarItemView",
                              @"iconTintColorSelected",
                              (IMP)ACGIconTintSelected,
                              &OriginalIconTintSelected);
    ACGInstallInstanceHook(@"UILabel",
                              @"setTextColor:",
                              (IMP)ACGPivotLabelSetTextColor,
                              &OriginalPivotLabelSetTextColor);
    ACGInstallInstanceHook(@"UILabel",
                              @"setHidden:",
                              (IMP)ACGPivotLabelSetHidden,
                              &OriginalPivotLabelSetHidden);
    ACGInstallInstanceHook(@"UILabel",
                              @"setAlpha:",
                              (IMP)ACGPivotLabelSetAlpha,
                              &OriginalPivotLabelSetAlpha);
    ACGInstallInstanceHook(@"YTQTMButton",
                              @"layoutSubviews",
                              (IMP)ACGPivotButtonLayout,
                              &OriginalPivotButtonLayout);
    ACGInstallInstanceHook(@"YTPivotBarView",
                              @"setRenderer:",
                              (IMP)ACGSetPivotRenderer,
                              &OriginalSetPivotRenderer);
    Method floatingSetter = class_getInstanceMethod(NSClassFromString(@"YTFloatingPivotBarView"),
                                                    @selector(setRenderer:));
    const char *floatingTypes = floatingSetter != NULL ? method_getTypeEncoding(floatingSetter) : NULL;
    BOOL floatingHooked = floatingTypes != NULL && strncmp(floatingTypes, "v24@0:8@16", 10) == 0 &&
        ACGInstallInstanceHook(@"YTFloatingPivotBarView", @"setRenderer:",
                                  (IMP)ACGSetPivotRenderer, &OriginalSetFloatingPivotRenderer);
    ACGDownloadLog(@"tabbar", @"floating bar hook=%d types=%s", floatingHooked, floatingTypes ?: "-");
    ACGInstallInstanceHook(@"YTPivotBarItemView",
                              @"layoutSubviews",
                              (IMP)ACGPivotItemLayout,
                              &OriginalPivotItemLayout);
    ACGInstallInstanceHook(@"YTPivotBarItemView",
                              @"setSelected:",
                              (IMP)ACGPivotItemSetSelected,
                              &OriginalPivotItemSetSelected);
    ACGInstallInstanceHook(@"YTPivotBarItemView",
                              @"traitCollectionDidChange:",
                              (IMP)ACGPivotItemTraitChanged,
                              &OriginalPivotItemTraitChanged);
    ACGInstallInstanceHook(@"YTPivotBarView",
                              @"layoutSubviews",
                              (IMP)ACGPivotBarLayout,
                              &OriginalPivotBarLayout);
    {   // thanh nổi là lớp riêng (hoặc lớp con tự định nghĩa layoutSubviews): gắn cùng logic nền / màu
        Class floating = NSClassFromString(@"YTFloatingPivotBarView"), base = NSClassFromString(@"YTPivotBarView");
        SEL layout = @selector(layoutSubviews);
        BOOL own = floating != Nil && base != Nil &&
            (![floating isSubclassOfClass:base] ||
             class_getMethodImplementation(floating, layout) != class_getMethodImplementation(base, layout));
        if (own) ACGInstallInstanceHook(@"YTFloatingPivotBarView", @"layoutSubviews",
                                           (IMP)ACGFloatingBarLayout, &OriginalFloatingBarLayout);
    }
    ACGInstallInstanceHook(@"YTPivotBarView",
                              @"pointInside:withEvent:",
                              (IMP)ACGPivotBarPointInside,
                              &OriginalPivotBarPointInside);
    // Hook cuộn luôn được gắn: thu gọn bật thì dùng cho thu gọn, tắt thì dùng cho tự ẩn thanh tab ở mọi tab ngoài Trang chủ
    ACGInstallInstanceHook(@"UIScrollView",
                              @"setContentOffset:",
                              (IMP)ACGScrollSetContentOffset,
                              &OriginalScrollSetContentOffset);
    gACGNotifyHooked = ACGInstallInstanceHook(@"UIScrollView",
                              @"_notifyDidScroll",
                              (IMP)ACGScrollNotifyDidScroll,
                              &OriginalScrollNotifyDidScroll);
    if (ACGFeatureEnabled(ACGMinimizeKey)) {   // thu gọn thanh tab: gắn hook chặn kiểu ẩn của YouTube khi tính năng đang bật
        ACGInstallInstanceHook(@"YTScrollableNavigationController",
                                  @"hidePivotBarOnScroll",
                                  (IMP)ACGHidePivotBarOnScroll,
                                  &OriginalHidePivotBarOnScroll);
        ACGInstallInstanceHook(@"YTScrollableNavigationController",
                                  @"updatePivotBarVisibilityForScrollView:contentOffsetY:isAtBottom:",
                                  (IMP)ACGUpdatePivotBarVisibility,
                                  &OriginalUpdatePivotBarVisibility);
    }
    ACGInstallInstanceHook(@"YTPivotBarViewController",
                              @"isFrostedPivotBarPermitted",
                              (IMP)ACGFrostedPermitted,
                              &OriginalFrostedPermitted);
    ACGInstallInstanceHook(@"YTPivotBarView",
                              @"hitTest:withEvent:",
                              (IMP)ACGPivotBarHitTest,
                              &OriginalPivotBarHitTest);
    ACGInstallInstanceHook(@"YTPivotBarViewController",
                              @"viewDidAppear:",
                              (IMP)ACGPivotControllerAppear,
                              &OriginalPivotControllerAppear);
    ACGInstallInstanceHook(@"YTAppPivotBarController",
                              @"setDefaultSelectedPivotIdentifier:",
                              (IMP)ACGSetDefaultSelectedPivot,
                              &OriginalSetDefaultSelectedPivot);
    ACGInstallInstanceHook(@"YTPivotBarView",
                              @"styleBackgroundColors",
                              (IMP)ACGPivotBarStyleColors,
                              &OriginalPivotBarStyleColors);
    ACGInstallInstanceHook(@"YTPivotBarView",
                              @"setBackgroundStyle:",
                              (IMP)ACGPivotBarSetBackgroundStyle,
                              &OriginalPivotBarSetBackgroundStyle);
}


#pragma mark - Bảng "Thanh tab"

static const void *ACGTabSwitchKey = &ACGTabSwitchKey;

static NSArray<NSDictionary *> *ACGTabCatalog(void);
static NSString *ACGTabDisplayName(NSDictionary *entry);
// Danh sách "Mặc định mở": luôn theo TAB ĐANG HIỆN (đúng thứ tự, đúng tên riêng); chọn "Mặc định" = YouTube tự quyết định
static void ACGStartupDestinations(NSArray<NSString *> **outTitles, NSArray<NSString *> **outValues) {
    NSMutableArray<NSString *> *dTitles = [NSMutableArray arrayWithObject:AutoACT(@"Mặc định")];
    NSMutableArray<NSString *> *dValues = [NSMutableArray arrayWithObject:@""];
    {
        NSMutableArray<NSDictionary *> *active = [NSMutableArray array];
        for (NSDictionary *tab in ACGTabCatalog()) {
            id stored = [kPrefs objectForKey:tab[@"key"]];
            BOOL isHidden = [stored respondsToSelector:@selector(boolValue)] ? [stored boolValue] : NO;
            if (!isHidden) [active addObject:tab];
        }
        NSArray *order = [kPrefs arrayForKey:@"ACG.Preference.Tabs.Order"];
        if (order.count) [active sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            NSUInteger l = [order indexOfObject:a[@"id"]], r = [order indexOfObject:b[@"id"]];
            l = l == NSNotFound ? NSUIntegerMax : l; r = r == NSNotFound ? NSUIntegerMax : r;
            return l < r ? NSOrderedAscending : (l > r ? NSOrderedDescending : NSOrderedSame);
        }];
        NSString *selected = [kPrefs stringForKey:@"ACG.Preference.Tabs.Startup"];
        for (NSDictionary *tab in active) { [dTitles addObject:ACGTabDisplayName(tab)]; [dValues addObject:tab[@"id"]]; }
        if (selected.length && ![dValues containsObject:selected]) {   // tab đang chọn đã bị ẩn: vẫn giữ trong danh sách để không mất lựa chọn
            NSDictionary *entry = nil;
            for (NSDictionary *tab in ACGTabCatalog()) if ([tab[@"id"] isEqualToString:selected]) entry = tab;
            [dTitles addObject:entry ? ACGTabDisplayName(entry) : selected]; [dValues addObject:selected];
        }
        if (outTitles) *outTitles = dTitles;
        if (outValues) *outValues = dValues;
        return;
    }
    NSArray<NSArray<NSString *> *> *destinations = @[
        @[@"", AutoACT(@"Mặc định"), @""],
        @[@"home", AutoACT(@"Trang chủ"), @"ACG.Preference.Tabs.Hidden.Home"],
        @[@"explore", AutoACT(@"Khám phá"), @""],
        @[@"subscriptions", AutoACT(@"Kênh đăng ký"), @"ACG.Preference.Tabs.Hidden.Subscriptions"],
        @[@"shorts", @"Shorts", @"ACG.Preference.Tabs.Hidden.Shorts"],
        @[@"library", AutoACT(@"Bạn"), @"ACG.Preference.Tabs.Hidden.Library"],
        @[@"create", AutoACT(@"Tạo"), @"ACG.Preference.Tabs.Hidden.Create"],
        @[@"music", AutoACT(@"Nhạc"), @"ACG.Preference.Tabs.Hidden.Music"],
        @[@"live", AutoACT(@"Trực tiếp"), @"ACG.Preference.Tabs.Hidden.Live"],
        @[@"gaming", AutoACT(@"Trò chơi"), @"ACG.Preference.Tabs.Hidden.Gaming"],
        @[@"news", AutoACT(@"Tin tức"), @"ACG.Preference.Tabs.Hidden.News"],
        @[@"posts", AutoACT(@"Bài đăng"), @"ACG.Preference.Tabs.Hidden.Posts"],
        @[@"sports", AutoACT(@"Thể thao"), @"ACG.Preference.Tabs.Hidden.Sports"],
        @[@"learning", AutoACT(@"Học tập"), @"ACG.Preference.Tabs.Hidden.Learning"],
        @[@"fashion", AutoACT(@"Thời trang"), @"ACG.Preference.Tabs.Hidden.Fashion"],
        @[@"playlists", @"Playlist", @"ACG.Preference.Tabs.Hidden.Playlists"],
        @[@"history", AutoACT(@"Lịch sử"), @"ACG.Preference.Tabs.Hidden.History"],
        @[@"notifications", AutoACT(@"Thông báo"), @"ACG.Preference.Tabs.Hidden.Notifs"],
        @[@"watchlater", AutoACT(@"Xem sau"), @"ACG.Preference.Tabs.Hidden.WatchLater"]
    ];
    NSString *selected = [kPrefs stringForKey:@"ACG.Preference.Tabs.Startup"];
    NSArray<NSString *> *known = [kPrefs arrayForKey:@"ACG.Preference.Tabs.Known"];
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSArray<NSString *> *entry in destinations) {
        NSString *token = entry[0];
        NSString *hideKey = entry[2];
        BOOL hidden = hideKey.length != 0 && [kPrefs boolForKey:hideKey];
        NSString *canonical = [token isEqualToString:@"library"] ? @"you" : token;
        if (token.length != 0 && known.count != 0 && ![known containsObject:canonical] && ![token isEqualToString:selected]) continue;
        if (hidden && ![token isEqualToString:selected]) continue;
        [titles addObject:entry[1]];
        [values addObject:token];
    }
    if (outTitles) *outTitles = titles;
    if (outValues) *outValues = values;
}

static NSUInteger ACGTintIndex(void) {
    NSInteger mode = [ACGPreferenceObject(@"ACG.Preference.Tabs.SelectedTint") integerValue];
    return (NSUInteger)MAX(0, MIN(2, mode));
}
static NSString *ACGTintHex(void) {
    id stored = ACGPreferenceObject(@"ACG.Preference.Tabs.SelectedTintColor");
    return [stored isKindOfClass:NSString.class] ? stored : @"#0A84FF";
}
static UIColor *ACGTintSwatchColor(void) {
    NSString *value = [[ACGTintHex() stringByReplacingOccurrencesOfString:@"#" withString:@""] uppercaseString];
    unsigned int rgb = 0x0A84FF;
    if (value.length == 6) [[NSScanner scannerWithString:value] scanHexInt:&rgb];
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}
static NSString *ACGTintHexFromColor(UIColor *color) {
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) return @"#0A84FF";
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(red * 255.0), (int)lround(green * 255.0), (int)lround(blue * 255.0)];
}

// Áp lại nhãn/màu cho mọi ô tab đang hiện. AutoACRelayoutPivotBars chỉ khớp đúng tên lớp "YTPivotBarView"
// nên bỏ sót thanh kính (YTFloatingPivotBarView) và nhãn không đổi cho tới khi thanh tự bố trí lại.
static void ACGRefreshPivotTree(UIView *root) {
    NSString *name = NSStringFromClass(root.class);
    if ([name containsString:@"PivotBarItemView"]) {
        ACGApplyPivotItemPresentation(root);
        [root setNeedsLayout];
        [root layoutIfNeeded];
        if (!ACGTabLabelsHidden(root)) ACGApplyPivotItemPresentation(root);   // sau khi YouTube xếp lại nhãn và icon
        return;
    }
    for (UIView *sub in root.subviews) ACGRefreshPivotTree(sub);
    if ([name containsString:@"PivotBarView"]) {
        [root setNeedsLayout];
        [root layoutIfNeeded];
    }
}

static void ACGRefreshPivotLabelsOnce(void) {
    // Thanh kính nổi có thể nằm ở cửa sổ khác cửa sổ chính, nên duyệt mọi cửa sổ của mọi scene
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
    }
    UIWindow *key = AutoACKeyWindow();
    if (key && ![windows containsObject:key]) [windows addObject:key];
    for (UIWindow *w in windows) ACGRefreshPivotTree(w);
}

static void ACGRefreshPivotLabels(void) {
    ACGRefreshPivotLabelsOnce();
    // YouTube xếp lại nhãn sau vài nhịp bố trí; áp lại vài lần để trạng thái mới không bị ghi đè
    for (NSNumber *delay in @[@0.12, @0.4, @0.9]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ ACGRefreshPivotLabelsOnce(); });
    }
}

// Hộp chọn dạng thả xuống: chạm vào hộp mở danh sách để chọn; chạm ngoài hộp không có phản hồi
// Hộp chọn kính lỏng: chạm vào hộp mở danh sách nổi lên giữa màn hình; mục đang chọn tô màu xanh (không dùng dấu ✓)
static UIView *ACGValueMenu(NSString *text, NSArray<NSString *> *titles, NSUInteger selected, void (^pick)(NSUInteger)) {
    UIVisualEffectView *glass = AutoACMakeGlass(14);
    glass.frame = CGRectMake(0, 0, 80, 28);
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = glass.bounds;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b setTitle:text forState:UIControlStateNormal];
    [b setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.8;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 6);
    __weak UIButton *weakB = b;
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        AutoACSetPopAnchorFromView(weakB);
        gSheetSelected = (NSInteger)selected;
        AutoACPresentSheet(nil, nil, titles, ^(NSInteger index) { if (pick && index >= 0) pick((NSUInteger)index); });
    }] forControlEvents:UIControlEventTouchUpInside];
    [glass.contentView addSubview:b];
    return glass;
}

// Nút kính dạng viên thuốc cùng kiểu với ACGValueMenu nhưng chỉ chạm là chạy (không mở danh sách); kích thước đặt bằng .frame
__attribute__((unused)) static UIView *ACGActionPill(NSString *text, void (^tap)(void)) {
    UIVisualEffectView *glass = AutoACMakeGlass(14);
    glass.frame = CGRectMake(0, 0, 80, 28);   // đặt khung trước khi thêm nút để autoresizing co giãn đúng
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = glass.bounds;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b setTitle:text forState:UIControlStateNormal];
    [b setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.8;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 6);
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { if (tap) tap(); }] forControlEvents:UIControlEventTouchUpInside];
    [glass.contentView addSubview:b];
    return glass;
}

// Nút kính dạng viên thuốc có trạng thái màu: đang chọn thì nền và viền ngả màu `tint`; chạm xuống thì sáng màu ngay và nhún nhẹ.
static const void *kACGPillTintKey = &kACGPillTintKey;

UIView *ACGChoicePill(NSString *text, UIColor *tint, void (^tap)(void)) {
    UIVisualEffectView *glass = AutoACMakeGlass(14);
    glass.frame = CGRectMake(0, 0, 80, 28);
    UIView *wash = [[UIView alloc] initWithFrame:glass.bounds];
    wash.tag = kACGPillWashTag;
    wash.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    wash.userInteractionEnabled = NO;
    wash.alpha = 0;
    wash.backgroundColor = [tint colorWithAlphaComponent:0.30];
    wash.layer.cornerRadius = 14;
    wash.layer.cornerCurve = kCACornerCurveContinuous;
    wash.layer.borderWidth = 1.0;
    wash.layer.borderColor = [tint colorWithAlphaComponent:0.85].CGColor;
    [glass.contentView addSubview:wash];
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = kACGPillButtonTag;
    b.frame = glass.bounds;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b setTitle:text forState:UIControlStateNormal];
    [b setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.8;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 6);
    __weak UIView *weakGlass = glass;
    __weak UIView *weakWash = wash;
    // chạm xuống: sáng màu ngay và nhún nhẹ
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            weakGlass.transform = CGAffineTransformMakeScale(0.96, 0.96);
            weakWash.alpha = 1;
        } completion:nil];
    }] forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    // nhả tay (trong hay ngoài nút): hết nhún
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            weakGlass.transform = CGAffineTransformIdentity;
        } completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    // nhả trong nút: chạy việc; trạng thái màu cuối do chỗ gọi đặt lại bằng ACGChoicePillSetActive
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        [[UISelectionFeedbackGenerator new] selectionChanged];
        if (tap) tap();
    }] forControlEvents:UIControlEventTouchUpInside];
    // nhả ngoài nút / huỷ: về lại đúng trạng thái đang chọn
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        UIView *g = weakGlass;
        UIView *w = weakWash;
        if (g && w) w.alpha = [objc_getAssociatedObject(g, &kACGPillTintKey) boolValue] ? 1 : 0;
    }] forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    [glass.contentView addSubview:b];
    return glass;
}
// Đặt trạng thái đang chọn (màu nền, viền, chữ) cho nút thuốc tạo bởi ACGChoicePill
 void ACGChoicePillSetActive(UIView *pill, BOOL active) {
    if (!pill) return;
    UIView *content = [pill isKindOfClass:UIVisualEffectView.class] ? ((UIVisualEffectView *)pill).contentView : pill;
    UIView *wash = [content viewWithTag:kACGPillWashTag];
    UIButton *b = (UIButton *)[content viewWithTag:kACGPillButtonTag];
    if (!wash || !b) return;
    objc_setAssociatedObject(pill, &kACGPillTintKey, active ? @YES : @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIColor *tint = wash.layer.borderColor ? [UIColor colorWithCGColor:wash.layer.borderColor] : UIColor.systemBlueColor;
    [UIView animateWithDuration:0.2 animations:^{ wash.alpha = active ? 1 : 0; }];
    [b setTitleColor:active ? [tint colorWithAlphaComponent:1.0] : UIColor.systemBlueColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:active ? UIFontWeightBold : UIFontWeightSemibold];
}
// Xếp các nút thuốc cùng cỡ, cách đều, cân đối hai bên trong một hàng
 void ACGLayoutPillRow(NSArray<UIView *> *pills, CGFloat width, CGFloat y) {
    NSUInteger n = pills.count;
    if (n == 0 || width <= 0) return;
    CGFloat gap = 8, height = 28;
    CGFloat w = MAX(floor((width - 2 * kAutoACEdgeInset - (n - 1) * gap) / n), 48);
    CGFloat x = floor((width - (n * w + (n - 1) * gap)) / 2);
    for (UIView *pill in pills) {
        pill.transform = CGAffineTransformIdentity;
        pill.bounds = CGRectMake(0, 0, w, height);
        pill.center = CGPointMake(x + w / 2, y + height / 2);
        x += w + gap;
    }
}

// Tab YouTube hiển thị mặc định là Trang chủ, Shorts, Tạo, Kênh đăng ký, Bạn; các tab dưới đây là tab phụ do AutoAC thêm, mặc định ẩn
static NSArray<NSString *> *ACGExtraTabTokens(void) {
    return @[@"music", @"live", @"gaming", @"news", @"sports", @"learning", @"fashion", @"playlists", @"history", @"notifications", @"watchlater", @"posts"];
}

NSString *ACGDiagnosticsLine(void) {
    NSString *tabs = [NSString stringWithFormat:AutoACT(@"kiểu %@ · thu nhỏ %@ · tab ẩn %lu · thứ tự %lu · tên riêng %lu"),
        ACGTabBarGlassMode() == 2 ? AutoACT(@"Kính lỏng") : AutoACT(@"Mặc định"),
        ACGFeatureEnabled(@"ACG.Preference.Tabs.GlassMinimize") ? AutoACT(@"bật") : AutoACT(@"tắt"),
        (unsigned long)({ NSUInteger n = 0; for (NSString *k in kPrefs.dictionaryRepresentation.allKeys) if ([k hasPrefix:@"ACG.Preference.Tabs.Hidden."] && [kPrefs boolForKey:k]) n++; n; }),
        (unsigned long)[kPrefs arrayForKey:@"ACG.Preference.Tabs.Order"].count,
        (unsigned long)[kPrefs dictionaryForKey:@"ACG.Preference.Tabs.Names"].count];
    return tabs;
}


#pragma mark - Tuỳ chỉnh tab (bảng kéo thả, cùng kiểu với Tuỳ chỉnh Overlay)

// Danh sách tab: mã, tên mặc định, biểu tượng, khoá lưu trạng thái ẨN
static NSArray<NSDictionary *> *ACGTabCatalog(void) {
    NSArray<NSArray<NSString *> *> *rows = @[
        @[@"home", AutoACT(@"Trang chủ"), @"house", @"ACG.Preference.Tabs.Hidden.Home"],
        @[@"shorts", @"Shorts", @"play.rectangle", @"ACG.Preference.Tabs.Hidden.Shorts"],
        @[@"create", AutoACT(@"Tạo"), @"plus.circle", @"ACG.Preference.Tabs.Hidden.Create"],
        @[@"subscriptions", AutoACT(@"Kênh đăng ký"), @"rectangle.stack", @"ACG.Preference.Tabs.Hidden.Subscriptions"],
        @[@"library", AutoACT(@"Bạn"), @"person.circle", @"ACG.Preference.Tabs.Hidden.Library"],
        @[@"music", AutoACT(@"Nhạc"), @"music.note", @"ACG.Preference.Tabs.Hidden.Music"],
        @[@"live", AutoACT(@"Trực tiếp"), @"dot.radiowaves.left.and.right", @"ACG.Preference.Tabs.Hidden.Live"],
        @[@"gaming", AutoACT(@"Trò chơi"), @"gamecontroller", @"ACG.Preference.Tabs.Hidden.Gaming"],
        @[@"news", AutoACT(@"Tin tức"), @"newspaper", @"ACG.Preference.Tabs.Hidden.News"],
        @[@"posts", AutoACT(@"Bài đăng"), @"bubble.left.and.bubble.right", @"ACG.Preference.Tabs.Hidden.Posts"],
        @[@"sports", AutoACT(@"Thể thao"), @"trophy", @"ACG.Preference.Tabs.Hidden.Sports"],
        @[@"learning", AutoACT(@"Học tập"), @"graduationcap", @"ACG.Preference.Tabs.Hidden.Learning"],
        @[@"fashion", AutoACT(@"Thời trang"), @"tshirt", @"ACG.Preference.Tabs.Hidden.Fashion"],
        @[@"playlists", @"Playlist", @"music.note.list", @"ACG.Preference.Tabs.Hidden.Playlists"],
        @[@"history", AutoACT(@"Lịch sử"), @"clock.arrow.circlepath", @"ACG.Preference.Tabs.Hidden.History"],
        @[@"notifications", AutoACT(@"Thông báo"), @"bell", @"ACG.Preference.Tabs.Hidden.Notifs"],
        @[@"watchlater", AutoACT(@"Xem sau"), @"clock", @"ACG.Preference.Tabs.Hidden.WatchLater"],
    ];
    NSMutableArray<NSDictionary *> *list = [NSMutableArray array];
    for (NSArray<NSString *> *r in rows) [list addObject:@{@"id": r[0], @"title": r[1], @"symbol": r[2], @"key": r[3]}];
    return list;
}

static NSDictionary *ACGTabEntry(NSString *token) {
    for (NSDictionary *e in ACGTabCatalog()) if ([e[@"id"] isEqualToString:token]) return e;
    return nil;
}

// Tên đang dùng cho tab (tên riêng nếu có, không thì tên mặc định)
static NSString *ACGTabDisplayName(NSDictionary *entry) {
    NSString *custom = [kPrefs dictionaryForKey:@"ACG.Preference.Tabs.Names"][entry[@"id"]];
    return custom.length ? custom : entry[@"title"];
}

// Số nút mỗi hàng (ít nhất 6, nhiều hơn khi màn hình rộng), bề rộng nút và khoảng cách giữa các nút (dải tự xuống hàng khi nhiều tab)
static CGFloat gTabSideMargin = 12.0;   // lề ngang từ mép dải đến mép nút: vòng icon (32pt, căn giữa nút) cách mép ~12pt như lề trên

static void ACGTabMetrics(CGFloat boardWidth, NSInteger *perRow, CGFloat *gap, CGFloat *chipWidth) {
    CGFloat inner = boardWidth - 24.0;
    NSInteger n = MAX(6, (NSInteger)floor(inner / 52.0));   // ít nhất 6 nút mỗi hàng, dàn đều sát mép trái và mép phải của dải
    CGFloat w = MIN(MAX(floor(inner / n), 30.0), 64.0);
    gTabSideMargin = MAX(12.0 - (w - 32.0) / 2.0, 0.0);   // nút rộng thì lùi ra mép: vòng icon luôn cách mép đều ~12pt hai bên
    inner = boardWidth - 2.0 * gTabSideMargin;
    w = MIN(w, floor(inner / n));
    CGFloat spread = n > 1 ? (inner - n * w) / (n - 1) : 0;
    if (perRow) *perRow = n;
    if (gap) *gap = MAX(spread, 0.0);
    if (chipWidth) *chipWidth = w;
}

static UIColor *ACGTabStripColor(NSInteger strip) { return UIColor.systemGreenColor; }   // cả hai dải đều dùng xanh lá (đang hiện và đang ẩn)

// Sau khi xoá tên tuỳ chỉnh: chữ nhãn trên dock thật còn tên cũ (tên chỉ được áp lúc YouTube dựng thanh), nên trả về tên mặc định ngay
static void ACGRevertNamesInTree(UIView *root, NSDictionary<NSString *, NSString *> *oldNames, BOOL inItem) {
    BOOL item = inItem || [NSStringFromClass(root.class) containsString:@"PivotBarItemView"];
    if (item && [root isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)root;
        for (NSString *token in oldNames) {
            if (![label.text isEqualToString:oldNames[token]]) continue;
            NSDictionary *entry = ACGTabEntry(token);
            NSString *title = entry ? ACGTabDisplayName(entry) : nil;
            if (title.length) label.text = title;
            break;
        }
    }
    for (UIView *sub in root.subviews) ACGRevertNamesInTree(sub, oldNames, item);
}
static void ACGRevertLiveTabNames(NSDictionary<NSString *, NSString *> *oldNames) {
    if (oldNames.count == 0) return;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) ACGRevertNamesInTree(w, oldNames, NO);
    }
}

@implementation ACGTabBoard

static NSString *ACGTabKey(NSInteger strip, NSString *ident) { return [NSString stringWithFormat:@"%ld|%@", (long)strip, ident]; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _chips = [NSMutableDictionary dictionary];
        _settingRows = [NSMutableArray array];
        [self loadLists];
        NSMutableArray<UIView *> *strips = [NSMutableArray array];
        NSMutableArray<UILabel *> *hints = [NSMutableArray array];
        NSMutableArray<NSArray *> *parts = [NSMutableArray array];
        NSArray<NSString *> *symbols = @[@"rectangle.bottomthird.inset.filled", @"eye.slash"];
        NSArray<NSString *> *names = @[AutoACT(@"TAB ĐANG HIỆN"), AutoACT(@"TAB ĐANG ẨN")];
        NSArray<NSString *> *captions = @[AutoACT(@"Trên thanh tab, từ trái sang phải"), AutoACT(@"Không hiện trên thanh tab")];
        for (NSInteger s = 0; s < 2; s++) {
            UIColor *tint = ACGTabStripColor(s);
            UIView *strip = [[UIView alloc] init];
            strip.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:(s == 0 ? 0.08 : 0.05)];   // thẻ mờ như bảng Xoá thủ công; dock đậm hơn một chút để giống thanh tab thật
            strip.layer.cornerRadius = 20;
            strip.layer.cornerCurve = kCACornerCurveContinuous;
            strip.layer.borderWidth = 0.5;
            strip.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.14].CGColor;
            [self addSubview:strip];
            [strips addObject:strip];
            UILabel *hint = [[UILabel alloc] init];
            hint.text = AutoACT(@"Kéo tab vào đây");
            hint.font = [UIFont systemFontOfSize:12];
            hint.textColor = UIColor.tertiaryLabelColor;
            hint.textAlignment = NSTextAlignmentCenter;
            [strip addSubview:hint];
            [hints addObject:hint];
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
            UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbols[(NSUInteger)s] withConfiguration:cfg]];
            icon.tintColor = tint;
            icon.contentMode = UIViewContentModeCenter;
            UILabel *title = [[UILabel alloc] init];
            title.text = names[(NSUInteger)s];
            title.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
            title.textColor = (s == 1) ? UIColor.systemRedColor : tint;   // TAB ĐANG ẨN (strip 1) dùng đỏ, còn lại theo tint
            title.attributedText = AutoACBoardEyebrowText(names[(NSUInteger)s], s == 1 ? UIColor.systemRedColor : tint);
            UILabel *caption = [[UILabel alloc] init];
            caption.text = captions[(NSUInteger)s];
            caption.font = [UIFont systemFontOfSize:11];
            caption.textColor = UIColor.tertiaryLabelColor;
            caption.textAlignment = NSTextAlignmentRight;
            caption.adjustsFontSizeToFitWidth = YES;
            caption.minimumScaleFactor = 0.75;
            [self addSubview:icon];
            [self addSubview:title];
            [self addSubview:caption];
            [parts addObject:@[icon, title, caption]];
        }
        _strips = strips;
        _hints = hints;
        _headerParts = parts;

        _detail = [[UIView alloc] init];
        _detail.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.05];
        _detail.layer.cornerRadius = 18;
        _detail.layer.cornerCurve = kCACornerCurveContinuous;
        _detail.layer.borderWidth = 0.5;
        _detail.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.12].CGColor;
        [self addSubview:_detail];
        _detailDisc = [[UIView alloc] initWithFrame:CGRectMake(14, 15, 36, 36)];
        _detailDisc.layer.cornerRadius = 12;
        _detailDisc.layer.cornerCurve = kCACornerCurveContinuous;
        _detailDisc.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.12];
        [_detail addSubview:_detailDisc];
        _detailIcon = [[UIImageView alloc] initWithFrame:_detailDisc.bounds];
        _detailIcon.tintColor = UIColor.labelColor;
        _detailIcon.contentMode = UIViewContentModeCenter;
        [_detailDisc addSubview:_detailIcon];
        _detailTitle = [[UILabel alloc] init];
        _detailTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _detailTitle.textColor = UIColor.labelColor;
        _detailTitle.adjustsFontSizeToFitWidth = YES;
        _detailTitle.minimumScaleFactor = 0.8;
        [_detail addSubview:_detailTitle];
        _detailCaption = [[UILabel alloc] init];
        _detailCaption.font = [UIFont systemFontOfSize:11.5];
        _detailCaption.textColor = UIColor.secondaryLabelColor;
        [_detail addSubview:_detailCaption];
        // nút kính đổi tên tab đang chọn (cùng hàng và cùng kích thước với nút Hiện/Ẩn)
        __weak ACGTabBoard *weakBoard = self;
        // ba nút thuốc cùng hàng, cùng cỡ: Hiện (xanh lá), Ẩn (cam), Đổi tên (xanh dương)
        _showButton = ACGChoicePill(AutoACT(@"Hiện"), UIColor.systemGreenColor, ^{ [weakBoard applyVisibility:YES]; });
        _hideButton = ACGChoicePill(AutoACT(@"Ẩn"), UIColor.systemOrangeColor, ^{ [weakBoard applyVisibility:NO]; });
        _renameButton = ACGChoicePill(AutoACT(@"Đổi tên"), UIColor.systemBlueColor, ^{ [weakBoard renameTapped]; });
        [_detail addSubview:_showButton];
        [_detail addSubview:_hideButton];
        [_detail addSubview:_renameButton];

        _settingsTitle = [[UILabel alloc] init];
        {   // biểu tượng drop trước chữ "KÍNH LỎNG", màu tím
            NSTextAttachment *att = [[NSTextAttachment alloc] init];
            UIImageSymbolConfiguration *attCfg = [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold];
            att.image = [[UIImage systemImageNamed:@"drop.fill" withConfiguration:attCfg] imageWithTintColor:UIColor.systemPurpleColor renderingMode:UIImageRenderingModeAlwaysOriginal];
            att.bounds = CGRectMake(0, -2, 13, 13);
            NSMutableAttributedString *titleAS = [[NSMutableAttributedString alloc] initWithAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
            [titleAS appendAttributedString:[[NSAttributedString alloc] initWithString:AutoACT(@"  KÍNH LỎNG") attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold], NSForegroundColorAttributeName: UIColor.systemPurpleColor}]];
            (void)titleAS;
            _settingsTitle.attributedText = AutoACBoardEyebrowWithSymbol(@"drop.fill", [AutoACT(@"  KÍNH LỎNG") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet], UIColor.systemPurpleColor);
        }
        _settingsTitle.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        _settingsTitle.textColor = UIColor.systemPurpleColor;
        [self addSubview:_settingsTitle];
        _settingsCaption = [[UILabel alloc] init];
        _settingsCaption.text = AutoACT(@"Hiệu ứng thanh tab");
        _settingsCaption.font = [UIFont systemFontOfSize:11];
        _settingsCaption.textColor = UIColor.tertiaryLabelColor;
        _settingsCaption.textAlignment = NSTextAlignmentRight;
        [self addSubview:_settingsCaption];
        _detailHeader = [[UILabel alloc] init];
        _detailHeader.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        _detailHeader.attributedText = AutoACBoardEyebrowWithSymbol(@"info.circle", [AutoACT(@"  CHI TIẾT") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet], [UIColor colorWithRed:0.20 green:0.78 blue:0.95 alpha:1]);
        [self addSubview:_detailHeader];
        _detailHeaderCaption = [[UILabel alloc] init];
        _detailHeaderCaption.text = AutoACT(@"Tab đang chọn");
        _detailHeaderCaption.font = [UIFont systemFontOfSize:11];
        _detailHeaderCaption.textColor = UIColor.tertiaryLabelColor;
        _detailHeaderCaption.textAlignment = NSTextAlignmentRight;
        [self addSubview:_detailHeaderCaption];
        _settingsCard = [[UIView alloc] init];
        _settingsCard.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.05];
        _settingsCard.layer.borderWidth = 0.5;
        _settingsCard.layer.borderColor = [UIColor.labelColor colorWithAlphaComponent:0.12].CGColor;
        _settingsCard.layer.cornerRadius = 18;
        _settingsCard.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_settingsCard];

        _footer = [[UILabel alloc] init];
        _footer.numberOfLines = 0;
        _footer.font = [UIFont systemFontOfSize:11];
        _footer.textColor = UIColor.secondaryLabelColor;
        _footer.text = AutoACT(@"Nhấn giữ một tab rồi kéo để đổi thứ tự hoặc chuyển giữa hai dải. Chạm một tab để chọn, rồi ẩn/hiện hoặc đổi tên ở thẻ bên dưới. Thay đổi tab có hiệu lực sau khi mở lại app.");
        [self addSubview:_footer];

        [self selectDefault];
        [self buildSettings];
        [self rebuildAnimated:NO];
    }
    return self;
}

#pragma mark Dữ liệu

- (void)loadLists {
    NSMutableArray<NSString *> *active = [NSMutableArray array], *hidden = [NSMutableArray array];
    NSArray<NSString *> *extras = ACGExtraTabTokens();
    NSArray<NSString *> *nativeSeen = [kPrefs arrayForKey:@"ACG.Preference.Tabs.NativeSeen"];
    NSArray<NSString *> *nativeIDs = @[@"home", @"shorts", @"create", @"subscriptions", @"library"];
    BOOL migrate = nativeSeen.count && ![kPrefs boolForKey:@"ACG.Preference.Tabs.SyncMigrated"];
    for (NSDictionary *tab in ACGTabCatalog()) {
        id stored = ACGPreferenceObject(tab[@"key"]);
        BOOL notNative = nativeSeen.count && [nativeIDs containsObject:tab[@"id"]] && ![nativeSeen containsObject:tab[@"id"]];   // YouTube thật không có tab gốc này trên dock
        if (migrate && notNative) stored = @YES;   // một lần: mặc định cũ đã ghi "đang hiện" cho tab không tồn tại, chuyển sang ẩn cho khớp thanh tab thật
        BOOL defaultHidden = [extras containsObject:tab[@"id"]] || notNative || ([tab[@"id"] isEqualToString:@"subscriptions"] && gACGSubsNative < 0);   // YouTube mới không có Đăng ký trên dock: mặc định nằm ở danh sách ẩn
        BOOL isHidden = [stored respondsToSelector:@selector(boolValue)] ? [stored boolValue] : defaultHidden;
        ACGSetPreference(tab[@"key"], isHidden);
        [(isHidden ? hidden : active) addObject:tab[@"id"]];
    }
    if (migrate) [kPrefs setBool:YES forKey:@"ACG.Preference.Tabs.SyncMigrated"];
    NSArray *order = [kPrefs arrayForKey:@"ACG.Preference.Tabs.Order"];
    if (order.count != 0) {
        [active sortUsingComparator:^NSComparisonResult(NSString *left, NSString *right) {
            NSUInteger l = [order indexOfObject:left], r = [order indexOfObject:right];
            l = l == NSNotFound ? NSUIntegerMax : l;
            r = r == NSNotFound ? NSUIntegerMax : r;
            return l < r ? NSOrderedAscending : (l > r ? NSOrderedDescending : NSOrderedSame);
        }];
    }
    self.lists = [NSMutableArray arrayWithObjects:active, hidden, nil];
}

- (void)selectDefault {
    if (self.selectedIdent && ACGTabEntry(self.selectedIdent)) return;
    for (NSMutableArray<NSString *> *list in self.lists) if (list.count) { self.selectedIdent = list.firstObject; return; }
    self.selectedIdent = @"home";
}

- (void)persist {
    for (NSString *token in self.lists[0]) ACGSetPreference(ACGTabEntry(token)[@"key"], NO);
    for (NSString *token in self.lists[1]) ACGSetPreference(ACGTabEntry(token)[@"key"], YES);
    [kPrefs setObject:[self.lists[0] copy] forKey:@"ACG.Preference.Tabs.Order"];
    ACGRefreshPivotBarBackground();
    AutoACRestartHint();   // ẩn/hiện, thứ tự, tên tab chỉ áp dụng khi YouTube dựng lại thanh tab lúc mở app
    [self buildSettings];   // danh sách "Tab khi mở app" phụ thuộc tab đang ẩn
    [self setNeedsLayout];
}

// Đưa tập tab, thứ tự, tên riêng và tab khi mở app về như YouTube gốc (kiểu thanh tab, nhãn, màu giữ nguyên)
- (void)restoreYouTubeDefaults {
    NSArray<NSString *> *extras = ACGExtraTabTokens();
    {
        NSArray<NSString *> *ns = [kPrefs arrayForKey:@"ACG.Preference.Tabs.NativeSeen"];
        NSArray<NSString *> *nids = @[@"home", @"shorts", @"create", @"subscriptions", @"library"];
        for (NSDictionary *tab in ACGTabCatalog()) {
            BOOL notNative = ns.count && [nids containsObject:tab[@"id"]] && ![ns containsObject:tab[@"id"]];
            if ([extras containsObject:tab[@"id"]]) ACGSetPreference(tab[@"key"], YES);   // tab phụ do AutoAC thêm: ẩn
            else if (notNative || ([tab[@"id"] isEqualToString:@"subscriptions"] && gACGSubsNative < 0)) ACGSetPreference(tab[@"key"], YES);   // YouTube thật không có tab này trên dock
            else [kPrefs removeObjectForKey:tab[@"key"]];   // tab gốc: xoá hẳn tuỳ chỉnh, YouTube tự quyết như chưa cài tweak
        }
    }
    NSDictionary *oldNames = [kPrefs dictionaryForKey:@"ACG.Preference.Tabs.Names"];
    [kPrefs removeObjectForKey:@"ACG.Preference.Tabs.Order"];
    [kPrefs removeObjectForKey:@"ACG.Preference.Tabs.Names"];
    [kPrefs removeObjectForKey:@"ACG.Preference.Tabs.Startup"];
    // Công tắc "Hiện nhãn tab" là thiết lập hiển thị, không phải sắp xếp: GIỮ nguyên. Nhãn đang bật thì cập nhật nhãn + icon; đang tắt thì bỏ qua nhãn.
    BOOL labelsOn = !ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden");
    [kPrefs synchronize];
    [self loadLists];
    [self selectDefault];
    [self reloadChipsAnimated:YES];
    [self buildSettings];   // công tắc "Hiện nhãn tab" đọc lại từ khoá vừa xoá
    // Dải "Tab đang hiện" (demo) và dock thật phải theo trạng thái nhãn mới ngay, giống khi gạt công tắc nhãn
    for (AutoACOverlayChip *chip in self.chips.allValues) [chip setNeedsLayout];
    [self setNeedsLayout];
    ACGRefreshPivotBarBackground();
    if (labelsOn) ACGRevertLiveTabNames(oldNames);   // nhãn đang tắt: không đụng tới nhãn
    ACGRefreshPivotLabels();   // icon (kể cả tab phụ) và màu vẽ lại theo trạng thái mặc định
    AutoACRestartHint();
}

#pragma mark Cài đặt chung

- (UIView *)settingRowWithTitle:(NSString *)title detail:(NSString *)detail accessory:(UIView *)accessory tap:(SEL)tap {
    UIView *row = [[UIView alloc] init];
    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    t.textColor = UIColor.labelColor;
    t.adjustsFontSizeToFitWidth = YES;
    t.minimumScaleFactor = 0.8;
    t.tag = 101;
    UILabel *d = [[UILabel alloc] init];
    d.text = detail;
    d.font = [UIFont systemFontOfSize:12];
    d.textColor = UIColor.secondaryLabelColor;
    d.tag = 102;
    [row addSubview:t];
    [row addSubview:d];
    if (accessory) { accessory.tag = 103; [row addSubview:accessory]; }
    if (tap) [row addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:tap]];
    return row;
}

- (UISwitch *)switchForKey:(NSString *)key on:(BOOL)on {
    UISwitch *toggle = [UISwitch new];
    toggle.transform = CGAffineTransformMakeScale(kAutoACSwitchScale, kAutoACSwitchScale);
    toggle.onTintColor = UIColor.systemGreenColor;
    toggle.on = on;
    objc_setAssociatedObject(toggle, ACGTabSwitchKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    return toggle;
}

- (void)switchChanged:(UISwitch *)sender {
    NSString *key = objc_getAssociatedObject(sender, ACGTabSwitchKey);
    BOOL isLabelsKey = [key isEqualToString:@"ACG.Preference.Tabs.LabelsHidden"];
    ACGSetPreference(key, isLabelsKey ? !sender.isOn : sender.isOn);   // khoá nhãn lưu trạng thái ẨN nên công tắc đảo ngược
    if ([key isEqualToString:kGlassTopKey]) { ACGSetPreference(kGlassSheetKey, sender.isOn); ACGSetPreference(kGlassPlayerKey, sender.isOn); AutoACRestartHint(); }   // kiểu thanh tab đi theo công tắc này: cần mở lại app
    if ([key isEqualToString:@"ACG.Preference.Tabs.GlassMinimize"]) AutoACRestartHint();   // thu gọn: cần mở lại app để gắn hook cuộn
    [kPrefs synchronize];
    ACGRefreshPivotBarBackground();
    if (isLabelsKey) {
        ACGRefreshPivotLabels();
        for (AutoACOverlayChip *chip in self.chips.allValues) [chip setNeedsLayout];   // dải "Tab đang hiện" đổi theo: có / không nhãn như dock thật
        [self setNeedsLayout];   // chiều cao dải cũng đổi theo có / không nhãn
    }
}

- (void)buildSettings {
    for (UIView *row in self.settingRows) [row removeFromSuperview];
    [self.settingRows removeAllObjects];
    __weak ACGTabBoard *weakSelf = self;
    BOOL liquid = ACGLiquidGlassAvailable();

    // Thu gọn thanh tab (đổi xong cần mở lại app để gắn hook cuộn)
    [self.settingRows addObject:[self settingRowWithTitle:AutoACT(@"Bật thu gọn") detail:AutoACT(@"Thu nhỏ khi cuộn")
        accessory:[self switchForKey:@"ACG.Preference.Tabs.GlassMinimize" on:[ACGPreferenceObject(@"ACG.Preference.Tabs.GlassMinimize") boolValue]] tap:nil]];

    // Bật kính lỏng: một công tắc cho thanh tab, thanh trên, bảng chọn, trình phát và các nút overlay (tắt = Mặc định)
    // Luôn hiện hàng này khi máy có kính lỏng: ở chế độ an toàn kính bị tắt nên công tắc xám đi (trước đây cả hàng biến mất làm người dùng tưởng mất chức năng)
    if (NSClassFromString(@"UIGlassEffect") != Nil) {
        const BOOL lockedBySafeMode = !liquid;
        UIView *glassSwitch = [self switchForKey:kGlassTopKey on:!lockedBySafeMode && [kPrefs boolForKey:kGlassTopKey]];
        if (lockedBySafeMode) { glassSwitch.userInteractionEnabled = NO; glassSwitch.alpha = 0.45; }
        [self.settingRows addObject:[self settingRowWithTitle:AutoACT(@"Bật kính lỏng")
            detail:lockedBySafeMode ? AutoACT(@"Đang tắt do chế độ an toàn") : AutoACT(@"Thanh trên, bảng chọn, trình phát, nút overlay")
            accessory:glassSwitch tap:nil]];
    }

    // Nhãn tab
    [self.settingRows addObject:[self settingRowWithTitle:AutoACT(@"Hiện nhãn tab") detail:AutoACT(@"Hiện tên dưới icon")
        accessory:[self switchForKey:@"ACG.Preference.Tabs.LabelsHidden" on:![ACGPreferenceObject(@"ACG.Preference.Tabs.LabelsHidden") boolValue]] tap:nil]];

    // Kiểu màu tab: nút chọn màu đặt cạnh nút thuốc; nút thuốc thu hẹp lại để cả hàng cân đối
    NSArray<NSString *> *tintTitles = @[AutoACT(@"Tắt"), AutoACT(@"Chỉ chữ"), @"Icon-text"];
    UIView *tintPill = ACGValueMenu(tintTitles[ACGTintIndex()], tintTitles, ACGTintIndex(), ^(NSUInteger pick) {
        ACGSetPreferenceObject(@"ACG.Preference.Tabs.SelectedTint", @(pick));
        [weakSelf buildSettings];
        ACGRefreshPivotBarBackground();
    });
    UIView *tintBox = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 112, 28)];
    UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
    dot.frame = CGRectMake(0, 2, 24, 24);
    dot.backgroundColor = ACGTintSwatchColor();
    dot.layer.cornerRadius = 12.0;
    dot.layer.borderWidth = 2.0;
    dot.layer.borderColor = UIColor.secondaryLabelColor.CGColor;
    dot.accessibilityLabel = AutoACT(@"Kiểu màu tab");
    [dot addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { [weakSelf pickTintColor]; }]
  forControlEvents:UIControlEventTouchUpInside];
    tintPill.frame = CGRectMake(32, 0, 80, 28);
    tintPill.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [tintBox addSubview:dot];
    [tintBox addSubview:tintPill];
    [self.settingRows addObject:[self settingRowWithTitle:AutoACT(@"Kiểu màu tab") detail:AutoACT(@"Chế độ và màu tab đang chọn") accessory:tintBox tap:nil]];

    NSArray<NSString *> *startTitles = nil, *startValues = nil;
    ACGStartupDestinations(&startTitles, &startValues);
    NSUInteger startIndex = [startValues indexOfObject:ACGPreferenceObject(@"ACG.Preference.Tabs.Startup") ?: @""];
    NSUInteger startCur = (startIndex != NSNotFound && startIndex < startTitles.count) ? startIndex : 0;
    UIView *startPill = ACGValueMenu(startTitles[startCur], startTitles, startCur, ^(NSUInteger pick) {
        ACGSetPreferenceObject(@"ACG.Preference.Tabs.Startup", startValues[pick]);
        [weakSelf buildSettings];
        AutoACRestartHint();
    });
    [self.settingRows addObject:[self settingRowWithTitle:AutoACT(@"Mặc định mở") detail:AutoACT(@"Tab hiện khi mở app") accessory:startPill tap:nil]];

    for (UIView *row in self.settingRows) [self.settingsCard addSubview:row];
    [self setNeedsLayout];
}

- (void)pickTintColor {
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.title = AutoACT(@"Kiểu màu tab");
    picker.supportsAlpha = NO;
    picker.selectedColor = ACGTintSwatchColor();
    picker.delegate = self;
    [AutoACTopViewController() presentViewController:picker animated:YES completion:nil];
}

- (void)saveTintColor:(UIColor *)color {
    if (!color) return;
    ACGSetPreferenceObject(@"ACG.Preference.Tabs.SelectedTintColor", ACGTintHexFromColor(color));
    [self buildSettings];
    ACGRefreshPivotBarBackground();
}
- (void)colorPickerViewController:(UIColorPickerViewController *)viewController didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self saveTintColor:color];
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController { [self saveTintColor:viewController.selectedColor]; }

#pragma mark Bố cục

- (NSInteger)slotsInStrip:(NSInteger)s {
    if (self.frozenSlots) return self.frozenSlots[(NSUInteger)s].integerValue;
    return (NSInteger)self.lists[(NSUInteger)s].count;
}

// "Tab đang hiện" là một thanh dock đúng hình thanh tab YouTube: một hàng, bo tròn hai đầu, các tab dàn đều và tự co dãn khi thêm / bớt / đổi chỗ
// Cỡ thanh tab THẬT của app: chiều cao phần nội dung và bề rộng mỗi tab. Không đọc được thì dùng cỡ mặc định gần đúng
static const CGFloat kDockChipHeight = 45.0;   // icon 30 + tên 13 + khe 2
static CGFloat ACGDockStripHeight(void) {   // dải co theo nội dung: có nhãn = icon + nhãn (45) cách đều 12pt trên dưới; không nhãn = icon 30 cách đều 14pt
    return ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden") ? 58.0 : 69.0;
}
static CGFloat kDockPad = 3.5, gDockItemW = 72.0;   // kDockPad: lề trên/dưới để dải cao đúng bằng thanh tab thật
static void ACGRefreshDockMetrics(void) {
    UIWindow *window = AutoACKeyWindow();
    if (!window) return;
    NSMutableArray<UIView *> *bars = [NSMutableArray array];
    AutoACFindViews(window, @"YTFloatingPivotBarView", bars);   // iOS 26: thanh tab nổi
    AutoACFindViews(window, @"YTPivotBarView", bars);
    UIView *bar = nil;
    for (UIView *b in bars) if (CGRectGetHeight(b.bounds) > 30 && CGRectGetWidth(b.bounds) > 100 && !b.hidden) { bar = b; break; }
    if (!bar) return;
    CGFloat h = CGRectGetHeight(bar.bounds), inset = window.safeAreaInsets.bottom;
    if (h - inset >= 44) h -= inset;   // bỏ vùng an toàn phía dưới (thanh home), chỉ lấy phần nội dung của thanh tab
    h = MIN(MAX(h, 46.0), 68.0);
    kDockPad = (h - kDockChipHeight) / 2.0;
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    AutoACFindViews(bar, @"YTPivotBarItemView", items);
    CGFloat w = items.count ? CGRectGetWidth(items.firstObject.bounds) : 0;
    if (w >= 40 && w <= 120) gDockItemW = w;
}

- (CGRect)dockFrame:(NSInteger)slot slots:(NSInteger)n stripTop:(CGFloat)top chipWidth:(CGFloat)chipWidth {
    CGFloat width = CGRectGetWidth(self.bounds);
    // vòng icon (32pt) của tab đầu và tab cuối cách mép dải ~10pt; các tab ở giữa dàn đều (tối đa một ô dock thật mỗi tab)
    CGFloat edge = (ACGFeatureEnabled(@"ACG.Preference.Tabs.LabelsHidden") ? 11.0 : 14.0) + 16.0;   // có nhãn: dải cao hơn nên đầu bo cong lớn hơn, chừa thêm
    CGFloat pitch = n > 1 ? MIN((width - 2.0 * edge) / (CGFloat)(n - 1), gDockItemW) : 0;
    CGFloat first = width / 2.0 - pitch * (CGFloat)(n - 1) / 2.0;
    CGFloat w = MAX(MIN(chipWidth, n > 1 ? pitch - 2.0 : chipWidth), 30.0);
    return CGRectMake(first + (CGFloat)slot * pitch - w / 2.0, top + (ACGDockStripHeight() - kDockChipHeight) / 2.0, w, kDockChipHeight);
}

- (CGFloat)stripHeight:(NSInteger)s perRow:(NSInteger)perRow {
    if (s == 0) return ACGDockStripHeight();
    NSInteger rows = MAX(1, ((NSInteger)[self slotsInStrip:s] + perRow - 1) / perRow);
    return rows * kTabRowPitch - (kTabRowPitch - kTabChipHeight) + 2.0 * kTabStripPad;
}

static const CGFloat kTabSettingRow = 52.0;

// Thứ tự từ trên xuống: nhóm Liquid glass, hai dải tab (đang hiện / đang ẩn), thẻ chi tiết, chú thích
- (CGFloat)layoutFrames:(BOOL)apply {
    CGFloat width = CGRectGetWidth(self.bounds) > 0 ? CGRectGetWidth(self.bounds) : 320.0, y = 4;
    ACGRefreshDockMetrics();
    NSInteger perRow = 6;
    ACGTabMetrics(width, &perRow, NULL, NULL);

    // 1) Liquid glass
    if (apply) {
        self.settingsTitle.frame = CGRectMake(0, y, 200, 24);
        self.settingsCaption.frame = CGRectMake(width - 170, y, 170, 24);
        self.settingsCard.frame = CGRectMake(0, y + 28, width, self.settingRows.count * kTabSettingRow);
        for (NSUInteger i = 0; i < self.settingRows.count; i++) {
            UIView *row = self.settingRows[i];
            row.frame = CGRectMake(0, i * kTabSettingRow, width, kTabSettingRow);
            UIView *accessory = [row viewWithTag:103];
            CGFloat aw = 0;
            if (accessory) {
                BOOL isSwitch = [accessory isKindOfClass:UISwitch.class];
                CGSize switchSize = isSwitch ? accessory.intrinsicContentSize : CGSizeZero;   // iOS 26 vẽ công tắc rộng hơn 51pt: lấy cỡ thật để mép phải thẳng hàng với các nút chọn
                if (switchSize.width < 40 || switchSize.height < 20) switchSize = CGSizeMake(51, 31);
                CGSize size = isSwitch ? switchSize
                                       : CGSizeMake(MAX(CGRectGetWidth(accessory.bounds), 28), MAX(CGRectGetHeight(accessory.bounds), 28));
                CGFloat shown = isSwitch ? size.width * kAutoACSwitchScale : size.width;   // công tắc đã thu nhỏ: tính theo cỡ nhìn thấy
                accessory.bounds = CGRectMake(0, 0, size.width, size.height);
                accessory.center = CGPointMake(width - 16 - shown / 2, kTabSettingRow / 2);   // lề phải 16 = lề trái của chữ
                aw = shown;
            }
            CGFloat tw = MAX(width - 16 - aw - 32, 60);
            [row viewWithTag:101].frame = CGRectMake(16, 7, tw, 20);
            [row viewWithTag:102].frame = CGRectMake(16, 28, tw, 16);
            if (i > 0) {
                UIView *line = [row viewWithTag:104];
                if (!line) {
                    line = [[UIView alloc] init];
                    line.tag = 104;
                    line.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.10];
                    [row addSubview:line];
                }
                line.frame = CGRectMake(16, 0, width - 32, 0.5);
            }
        }
    }
    y += 28 + self.settingRows.count * kTabSettingRow + 16;

    // 2) Hai dải tab
    for (NSInteger s = 0; s < 2; s++) {
        CGFloat h = [self stripHeight:s perRow:perRow];
        if (apply) {
            NSArray *parts = self.headerParts[(NSUInteger)s];
            ((UIView *)parts[0]).frame = CGRectMake(0, y + 4, 20, 20);
            ((UIView *)parts[1]).frame = CGRectMake(26, y, 160, 28);
            ((UIView *)parts[2]).frame = CGRectMake(width - 150, y, 150, 28);
            UIView *strip = self.strips[(NSUInteger)s];
            strip.frame = CGRectMake(0, y + 30, width, h);
            strip.layer.cornerRadius = s == 0 ? h / 2.0 : 20.0;   // dock bo tròn hai đầu như thanh tab thật
            self.hints[(NSUInteger)s].frame = CGRectMake(0, 0, width, h);
        }
        y += 30 + h + 12;
    }

    // 3) Thẻ chi tiết: hàng 1 tên và trạng thái; hàng 2 hai nút kính cùng cỡ (Hiện/Ẩn và Đổi tên tab)
    CGFloat detailHeight = 106;
    if (apply) {
        self.detailHeader.frame = CGRectMake(0, y, 200, 24);
        self.detailHeaderCaption.frame = CGRectMake(width - 170, y, 170, 24);
    }
    y += 28;
    if (apply) {
        self.detail.frame = CGRectMake(0, y, width, detailHeight);
        self.detailDisc.frame = CGRectMake(14, 12, 36, 36);
        self.detailTitle.frame = CGRectMake(62, 11, MAX(width - 62 - 14, 40), 22);
        self.detailCaption.frame = CGRectMake(62, 33, MAX(width - 62 - 14, 40), 16);
        ACGLayoutPillRow(@[self.showButton, self.hideButton, self.renameButton], width, 62);
    }
    y += detailHeight + 14;

    // 4) Chú thích
    CGSize fit = [self.footer sizeThatFits:CGSizeMake(MAX(width - 4, 10), CGFLOAT_MAX)];
    if (apply) self.footer.frame = CGRectMake(2, y, MAX(width - 4, 10), ceil(fit.height));
    return y + ceil(fit.height) + 8;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat total = [self layoutFrames:YES];
    [self layoutChipsAnimated:NO];
    NSLayoutConstraint *c = self.heightConstraint;
    if (c && fabs(c.constant - total) > 0.5) {
        c.constant = total;
        dispatch_async(dispatch_get_main_queue(), ^{ [self.superview setNeedsLayout]; });
    }
}

- (CGPoint)slotOrigin:(NSInteger)slot strip:(NSInteger)s perRow:(NSInteger)perRow gap:(CGFloat)gap chipWidth:(CGFloat)chipWidth {
    CGFloat top = CGRectGetMinY(self.strips[(NSUInteger)s].frame) + kTabStripPad;
    NSInteger row = slot / perRow, col = slot % perRow;
    return CGPointMake(gTabSideMargin + col * (chipWidth + gap), top + row * kTabRowPitch);
}

- (void)placeChip:(AutoACOverlayChip *)chip frame:(CGRect)frame animated:(BOOL)animated {
    if (chip.tag == 0) { chip.frame = frame; chip.tag = 1; return; }
    if (CGRectEqualToRect(chip.frame, frame)) return;
    if (!animated) { chip.frame = frame; return; }
    [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ chip.frame = frame; } completion:nil];
}

- (void)layoutChipsAnimated:(BOOL)animated {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) return;
    NSInteger perRow = 6;
    CGFloat gap = 4, chipWidth = 48;
    ACGTabMetrics(width, &perRow, &gap, &chipWidth);
    NSString *dragKey = self.dragChip ? ACGTabKey([self boardStripOf:self.dragChip], self.dragChip.ident) : nil;
    for (NSInteger s = 0; s < 2; s++) {
        NSMutableArray<AutoACOverlayChip *> *items = [NSMutableArray array];
        for (NSString *ident in self.lists[(NSUInteger)s]) {
            NSString *key = ACGTabKey(s, ident);
            if ([key isEqualToString:dragKey]) continue;
            AutoACOverlayChip *chip = self.chips[key];
            if (chip) [items addObject:chip];
        }
        BOOL hasHole = self.dragChip != nil && self.holeStrip == s;
        self.hints[(NSUInteger)s].hidden = (items.count + (hasHole ? 1 : 0)) > 0;
        NSInteger slot = 0;
        NSInteger dockSlots = (NSInteger)items.count + (hasHole ? 1 : 0);
        for (NSInteger i = 0; i <= (NSInteger)items.count; i++) {
            if (hasHole && i == self.holeIndex) slot++;
            if (i == (NSInteger)items.count) break;
            CGRect frame;
            if (s == 0) {
                frame = [self dockFrame:slot slots:dockSlots stripTop:CGRectGetMinY(self.strips[0].frame) chipWidth:chipWidth];
            } else {
                CGPoint o = [self slotOrigin:slot strip:s perRow:perRow gap:gap chipWidth:chipWidth];
                frame = CGRectMake(o.x, o.y, chipWidth, kTabChipHeight);
            }
            slot++;
            [self placeChip:items[(NSUInteger)i] frame:frame animated:animated];
        }
    }
}

- (NSInteger)boardStripOf:(AutoACOverlayChip *)chip { return chip.strip == 0 ? 0 : 1; }   // nút dải hiện dùng màu dải 0, dải ẩn dùng màu dải 2

#pragma mark Dựng nút

- (void)reloadChipsAnimated:(BOOL)animated {
    for (AutoACOverlayChip *chip in self.chips.allValues) [chip removeFromSuperview];
    [self.chips removeAllObjects];
    [self rebuildAnimated:animated];
}

- (void)rebuildAnimated:(BOOL)animated {
    NSMutableSet<NSString *> *wanted = [NSMutableSet set];
    for (NSInteger s = 0; s < 2; s++) {
        for (NSString *ident in self.lists[(NSUInteger)s]) {
            NSString *key = ACGTabKey(s, ident);
            [wanted addObject:key];
            if (self.chips[key]) continue;
            NSDictionary *entry = ACGTabEntry(ident);
            if (!entry) continue;
            NSMutableDictionary *shown = [entry mutableCopy];
            shown[@"title"] = ACGTabDisplayName(entry);
            AutoACOverlayChip *chip = [[AutoACOverlayChip alloc] initWithEntry:shown strip:s == 0 ? 0 : 2];
            [chip useTabMode];
            UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handlePress:)];
            press.minimumPressDuration = 0.2;
            [chip addGestureRecognizer:press];
            [chip addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
            [self addSubview:chip];
            self.chips[key] = chip;
            if (animated) { chip.alpha = 0; [UIView animateWithDuration:0.2 animations:^{ chip.alpha = 1; }]; }
        }
    }
    for (NSString *key in self.chips.allKeys) {
        AutoACOverlayChip *chip = self.chips[key];
        if ([wanted containsObject:key] || chip == self.dragChip) continue;
        [self.chips removeObjectForKey:key];
        [UIView animateWithDuration:animated ? 0.18 : 0 animations:^{ chip.alpha = 0; } completion:^(BOOL finished) { [chip removeFromSuperview]; }];
    }
    [self setNeedsLayout];
    [self layoutIfNeeded];
    [self layoutChipsAnimated:animated];
    [self refreshPicked];
    [self refreshDetail];
}

- (void)refreshPicked {
    for (AutoACOverlayChip *chip in self.chips.allValues) chip.picked = [chip.ident isEqualToString:self.selectedIdent];
}

- (void)refreshDetail {
    NSDictionary *entry = ACGTabEntry(self.selectedIdent);
    self.detailTitle.text = entry ? ACGTabDisplayName(entry) : @"";
    BOOL shown = [self.lists[0] containsObject:self.selectedIdent];
    self.detailCaption.text = shown ? AutoACT(@"Đang hiện trên thanh tab") : AutoACT(@"Đang ẩn");
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium];
    self.detailIcon.image = entry ? [UIImage systemImageNamed:entry[@"symbol"] withConfiguration:cfg] : nil;
    self.detailDisc.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:shown ? 0.14 : 0.08];
    ACGChoicePillSetActive(self.showButton, entry != nil && shown);    // Hiện sáng xanh lá khi tab đang hiện
    ACGChoicePillSetActive(self.hideButton, entry != nil && !shown);   // Ẩn sáng cam khi tab đang ẩn
    [self setNeedsLayout];
}

#pragma mark Thao tác

- (void)select:(NSString *)ident {
    if (!ident || [ident isEqualToString:self.selectedIdent]) return;
    self.selectedIdent = ident;
    [self refreshPicked];
    [self refreshDetail];
}

- (void)handleTap:(UITapGestureRecognizer *)g {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self select:((AutoACOverlayChip *)g.view).ident];
}

// Hiện / Ẩn tab đang chọn bằng nút kính (tab chuyển xuống cuối dải kia)
- (void)applyVisibility:(BOOL)show {
    NSString *ident = self.selectedIdent;
    if (!ident) return;
    NSInteger from = show ? 1 : 0, to = show ? 0 : 1;
    if (![self.lists[(NSUInteger)from] containsObject:ident]) return;
    [self.lists[(NSUInteger)from] removeObject:ident];
    [self.lists[(NSUInteger)to] addObject:ident];
    [self persist];
    [self reloadChipsAnimated:YES];
}

- (void)renameTapped {
    NSDictionary *entry = ACGTabEntry(self.selectedIdent);
    if (!entry) return;
    NSString *token = entry[@"id"];
    NSDictionary *names = [kPrefs dictionaryForKey:@"ACG.Preference.Tabs.Names"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:AutoACT(@"Đổi tên")
        message:AutoACT(@"Để trống để dùng lại tên mặc định.") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = entry[@"title"];
        field.text = names[token];
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:AutoACT(@"Huỷ") style:UIAlertActionStyleCancel handler:nil]];
    __weak ACGTabBoard *weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:AutoACT(@"Lưu") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSMutableDictionary *updated = [names mutableCopy] ?: [NSMutableDictionary dictionary];
        NSString *value = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (value.length == 0) [updated removeObjectForKey:token]; else updated[token] = value;
        [kPrefs setObject:updated forKey:@"ACG.Preference.Tabs.Names"];
        [weakSelf reloadChipsAnimated:NO];
        AutoACRestartHint();
    }]];
    [AutoACTopViewController() presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)stripAtY:(CGFloat)y {
    NSInteger best = 0;
    CGFloat bestDistance = CGFLOAT_MAX;
    for (NSInteger s = 0; s < 2; s++) {
        CGRect frame = self.strips[(NSUInteger)s].frame;
        CGFloat distance = y < CGRectGetMinY(frame) ? CGRectGetMinY(frame) - y : (y > CGRectGetMaxY(frame) ? y - CGRectGetMaxY(frame) : 0);
        if (distance < bestDistance) { bestDistance = distance; best = s; }
    }
    return best;
}

// Vị trí chèn gần điểm chạm nhất, tính trên bố cục KHÔNG có chỗ trống (chỗ trống không làm các nút nhảy qua lại)
- (NSInteger)slotAtPoint:(CGPoint)p inStrip:(NSInteger)strip {
    NSString *dragKey = ACGTabKey([self boardStripOf:self.dragChip], self.dragChip.ident);
    NSInteger count = 0;
    for (NSString *ident in self.lists[(NSUInteger)strip]) if (![ACGTabKey(strip, ident) isEqualToString:dragKey]) count++;
    NSInteger perRow = 6;
    CGFloat gap = 4, chipWidth = 48;
    ACGTabMetrics(CGRectGetWidth(self.bounds), &perRow, &gap, &chipWidth);
    if (strip == 0) {   // dock dàn đều: vị trí chèn = số tab có tâm nằm bên trái ngón tay
        NSInteger index = 0;
        for (NSInteger i = 0; i < count; i++) {
            CGRect f = [self dockFrame:i slots:count stripTop:CGRectGetMinY(self.strips[0].frame) chipWidth:chipWidth];
            if (CGRectGetMidX(f) < p.x) index++;
        }
        return index;
    }
    NSInteger best = 0;
    CGFloat bestDistance = CGFLOAT_MAX;
    for (NSInteger i = 0; i <= count; i++) {
        CGPoint o = [self slotOrigin:i strip:strip perRow:perRow gap:gap chipWidth:chipWidth];
        CGFloat dx = p.x - (o.x + chipWidth / 2), dy = p.y - (o.y + kTabChipHeight / 2);
        CGFloat d = dx * dx + dy * dy;
        if (d < bestDistance) { bestDistance = d; best = i; }
    }
    return best;
}

- (void)highlightStrip:(NSInteger)target {
    [UIView animateWithDuration:0.15 animations:^{
        for (NSInteger s = 0; s < 2; s++) {
            UIColor *tint = ACGTabStripColor(s);
            BOOL on = s == target;
            self.strips[(NSUInteger)s].backgroundColor = [tint colorWithAlphaComponent:on ? 0.22 : 0.12];
            self.strips[(NSUInteger)s].layer.borderColor = [tint colorWithAlphaComponent:on ? 0.75 : 0.34].CGColor;
        }
    }];
}

- (void)handlePress:(UILongPressGestureRecognizer *)g {
    AutoACOverlayChip *chip = (AutoACOverlayChip *)g.view;
    CGPoint p = [g locationInView:self];
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            if (self.dragChip) return;
            [[UIImpactFeedbackGenerator new] impactOccurred];
            [self select:chip.ident];
            NSInteger origin = [self boardStripOf:chip];
            // giữ nguyên số ô mỗi dải trong lúc kéo: dải gốc đang có đủ chỗ, dải kia chừa thêm một ô cho nút được thả vào
            NSMutableArray<NSNumber *> *frozen = [NSMutableArray array];
            for (NSInteger s = 0; s < 2; s++) [frozen addObject:@((NSInteger)self.lists[(NSUInteger)s].count + (s == origin ? 0 : 1))];
            self.frozenSlots = frozen;
            self.dragChip = chip;
            self.grab = CGPointMake(p.x - chip.center.x, p.y - chip.center.y);
            self.holeStrip = origin;
            NSUInteger at = [self.lists[(NSUInteger)origin] indexOfObject:chip.ident];
            self.holeIndex = at == NSNotFound ? 0 : (NSInteger)at;
            self.scroll.scrollEnabled = NO;
            [self bringSubviewToFront:chip];
            chip.layer.shadowColor = UIColor.blackColor.CGColor;
            chip.layer.shadowOpacity = 0.35;
            chip.layer.shadowRadius = 8;
            chip.layer.shadowOffset = CGSizeMake(0, 4);
            [UIView animateWithDuration:0.18 animations:^{ chip.transform = CGAffineTransformMakeScale(1.14, 1.14); }];
            [self highlightStrip:self.holeStrip];
            [self setNeedsLayout];
            [self layoutIfNeeded];
            [self layoutChipsAnimated:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            if (chip != self.dragChip) return;
            chip.center = CGPointMake(p.x - self.grab.x, p.y - self.grab.y);
            NSInteger strip = [self stripAtY:p.y];
            NSInteger slot = [self slotAtPoint:p inStrip:strip];
            if (strip != self.holeStrip || slot != self.holeIndex) {
                self.holeStrip = strip;
                self.holeIndex = slot;
                [self highlightStrip:strip];
                [self layoutChipsAnimated:YES];
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
            [self finishDrag:YES];
            break;
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            [self finishDrag:NO];
            break;
        default:
            break;
    }
}

- (void)finishDrag:(BOOL)commit {
    AutoACOverlayChip *chip = self.dragChip;
    if (!chip) return;
    NSInteger from = [self boardStripOf:chip];
    NSString *ident = chip.ident;
    self.scroll.scrollEnabled = YES;
    [self highlightStrip:-1];
    CGPoint center = chip.center;
    chip.transform = CGAffineTransformIdentity;
    chip.center = center;
    chip.layer.shadowOpacity = 0;
    self.dragChip = nil;
    self.frozenSlots = nil;
    if (commit) {
        NSInteger to = self.holeStrip, index = self.holeIndex;
        [self.lists[(NSUInteger)from] removeObject:ident];
        NSMutableArray<NSString *> *dest = self.lists[(NSUInteger)to];
        [dest insertObject:ident atIndex:MIN((NSUInteger)MAX(index, 0), dest.count)];
        [self persist];
        [[UIImpactFeedbackGenerator new] impactOccurred];
        [self reloadChipsAnimated:NO];   // đổi dải thì đổi màu nút: dựng lại cho gọn
    } else {
        [self rebuildAnimated:YES];
    }
}

@end

static ACGTabBoard *gACGTabBoard;   // giữ bảng khi khung đang mở

void ACGPresentTabEditor(void) {
    UIWindow *window = AutoACKeyWindow();
    if (!window || gMenu) return;
    ACGTabBoard *board = [[ACGTabBoard alloc] initWithFrame:CGRectMake(0, 0, 320, 900)];
    gACGTabBoard = board;
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.delaysContentTouches = NO;
    scroll.alwaysBounceVertical = NO;
    board.scroll = scroll;
    board.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:board];
    UIView *holder = [[UIView alloc] init];
    holder.translatesAutoresizingMaskIntoConstraints = NO;
    [holder addSubview:scroll];
    NSLayoutConstraint *boardHeight = [board.heightAnchor constraintEqualToConstant:900];
    board.heightConstraint = boardHeight;
    NSLayoutConstraint *wish = [holder.heightAnchor constraintEqualToConstant:4000];   // muốn cao tối đa, khung tự giới hạn theo màn hình
    wish.priority = UILayoutPriorityDefaultLow;
    [NSLayoutConstraint activateConstraints:@[
        wish, boardHeight,
        [scroll.topAnchor constraintEqualToAnchor:holder.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:holder.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor constant:-16],
        [board.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [board.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [board.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [board.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [board.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
    ]];
    // Nút khôi phục: icon kính tròn bên phải đầu khung; hai chạm để tránh lỡ tay làm mất bố cục đã sắp
    AutoACShowPanel(AutoACT(@"Tuỳ chỉnh tab"), AutoACT(@"Thứ tự, ẩn hiện, Liquid Glass"), holder, window.safeAreaInsets.top + 12,
                    AutoACT(@"Khôi phục tab mặc định"), ^{
        static CFTimeInterval armedAt = 0;
        CFTimeInterval now = CACurrentMediaTime();
        if (armedAt > 0 && now - armedAt < 4.0) {
            armedAt = 0;
            [gACGTabBoard restoreYouTubeDefaults];
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            AutoACShowHub(@"arrow.counterclockwise", UIColor.systemGreenColor, AutoACT(@"Đã khôi phục tab mặc định"), nil, 2.0);
            return;
        }
        armedAt = now;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
        AutoACShowHub(@"arrow.counterclockwise", UIColor.systemOrangeColor, AutoACT(@"Chạm lần nữa để khôi phục tab"), AutoACT(@"Trong 4 giây"), 3.0);
    });
}

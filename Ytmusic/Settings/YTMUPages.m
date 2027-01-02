// Ba trang: Tải xuống, Quản lý bộ nhớ, Sắp xếp tab.
#import "Ytmusic.h"
#import "../Download/YTMUDownloader.h"
#import "../Download/YTMDownloads.h"

static NSDictionary *prefs(void) { return [NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"] ?: @{}; }

static void setPref(NSString *key, id value) {
    NSMutableDictionary *d = [prefs() mutableCopy];
    d[key] = value;
    [NSUserDefaults.standardUserDefaults setObject:d forKey:@"YTMUltimate"];
}

static BOOL prefOn(NSString *key, BOOL fallback) { return prefs()[key] ? [prefs()[key] boolValue] : fallback; }

static UITableViewCell *switchCell(NSString *title, NSString *key, BOOL fallback, id target, SEL action) {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.text = title;
    cell.textLabel.adjustsFontSizeToFitWidth = YES;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISwitch *sw = [UISwitch new];
    sw.on = prefOn(key, fallback);
    sw.accessibilityIdentifier = key;
    [sw addTarget:target action:action forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

#pragma mark - Tải xuống

@implementation YTMUDownloadSettings

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad { [super viewDidLoad]; self.title = LOC(@"DOWNLOADS"); }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? 3 : 1; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @[@"Nút tải trong trình phát", @"Nơi lưu", @"Đã tải"][s]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    return s == 1 ? @"Trong app: nhạc vào trang Tải xuống, ảnh bìa vào Ảnh." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    if (p.section == 0) {
        NSArray *rows = YTMUSorted(@[@{@"title": LOC(@"DOWNLOAD_AUDIO"), @"key": @"downloadAudio"},
                                     @{@"title": LOC(@"DOWNLOAD_COVER"), @"key": @"downloadCoverImage"},
                                     @{@"title": @"Sao chép liên kết", @"key": @"copyLink"}]);
        NSString *key = rows[p.row][@"key"];
        return switchCell(rows[p.row][@"title"], key, [key isEqualToString:@"copyLink"], self, @selector(toggle:));
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if (p.section == 1) {
        UISegmentedControl *where = [[UISegmentedControl alloc] initWithItems:@[@"Hỏi mỗi lần", @"Trong app", @"Tệp"]];
        where.selectedSegmentIndex = [prefs()[@"saveTo"] integerValue];
        [where addTarget:self action:@selector(whereChanged:) forControlEvents:UIControlEventValueChanged];
        where.frame = CGRectInset(cell.contentView.bounds, 12, 6);
        where.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:where];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text = @"Mở trang Tải xuống";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)toggle:(UISwitch *)sender { setPref(sender.accessibilityIdentifier, @(sender.isOn)); }
- (void)whereChanged:(UISegmentedControl *)sender { setPref(@"saveTo", @(sender.selectedSegmentIndex)); }

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    if (p.section != 2) return;
    YTMDownloads *page = [YTMDownloads new];
    page.title = LOC(@"DOWNLOADS");
    [self.navigationController pushViewController:page animated:YES];
}

@end

#pragma mark - Quản lý bộ nhớ

static unsigned long long folderSize(NSString *path) {
    unsigned long long total = 0;
    for (NSString *name in [NSFileManager.defaultManager enumeratorAtPath:path]) {
        NSDictionary *a = [NSFileManager.defaultManager attributesOfItemAtPath:[path stringByAppendingPathComponent:name] error:nil];
        if ([a.fileType isEqualToString:NSFileTypeRegular]) total += a.fileSize;
    }
    return total;
}

static NSString *directory(NSSearchPathDirectory d) {
    return NSSearchPathForDirectoriesInDomains(d, NSUserDomainMask, YES).firstObject;
}

// Chỉ xoá nội dung bên trong, giữ lại thư mục. Nhạc đã tải không nằm ở đây.
static void clearCache(void) {
    for (NSString *dir in @[directory(NSCachesDirectory), NSTemporaryDirectory()]) {
        for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil]) {
            [NSFileManager.defaultManager removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil];
        }
    }
}

__attribute__((constructor)) static void autoClear(void) {
    if (prefOn(@"autoClearCache", NO)) clearCache();
}

@implementation YTMUStorageController {
    NSArray<NSNumber *> *_sizes;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad { [super viewDidLoad]; self.title = @"Quản lý bộ nhớ"; [self measure]; }

+ (NSArray<NSString *> *)names { return @[@"Ứng dụng", @"Nhạc đã tải", @"Bộ nhớ đệm", @"Dữ liệu khác"]; }
+ (NSArray<UIColor *> *)colors { return @[UIColor.systemBlueColor, UIColor.systemRedColor, UIColor.systemOrangeColor, UIColor.systemGrayColor]; }

- (void)measure {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *docs = directory(NSDocumentDirectory), *music = [docs stringByAppendingPathComponent:@"Ytmusic"];
        unsigned long long app = folderSize(NSBundle.mainBundle.bundlePath), downloads = folderSize(music);
        unsigned long long library = folderSize(directory(NSLibraryDirectory)), caches = folderSize(directory(NSCachesDirectory));
        unsigned long long cache = caches + folderSize(NSTemporaryDirectory());
        unsigned long long other = (library > caches ? library - caches : 0) + folderSize(docs) - downloads;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_sizes = @[@(app), @(downloads), @(cache), @(other)];
            [self.tableView reloadData];
        });
    });
}

- (NSString *)text:(unsigned long long)size {
    return [NSByteCountFormatter stringFromByteCount:(long long)size countStyle:NSByteCountFormatterCountStyleFile];
}

- (unsigned long long)total {
    unsigned long long sum = 0;
    for (NSNumber *n in _sizes) sum += n.unsignedLongLongValue;
    return sum;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? 5 : 1; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? [NSString stringWithFormat:@"Đang dùng: %@", _sizes ? [self text:[self total]] : @"đang tính…"] : nil;
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    return s == 1 ? @"Tự xoá mỗi lần mở app. Nhạc đã tải được giữ lại." : nil;
}
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p {
    return p.section == 0 && p.row == 0 ? 36 : UITableViewAutomaticDimension;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    if (p.section == 1) return switchCell(@"Tự động xoá bộ nhớ đệm", @"autoClearCache", NO, self, @selector(toggle:));
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if (p.section == 2) {
        cell.textLabel.text = @"Xoá bộ nhớ đệm";
        cell.textLabel.textColor = UIColor.systemRedColor;
        cell.imageView.image = [UIImage systemImageNamed:@"trash"];
        cell.imageView.tintColor = UIColor.systemRedColor;
        return cell;
    }
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (p.row == 0) { // thanh biểu đồ
        UIStackView *bar = [[UIStackView alloc] initWithFrame:CGRectMake(16, 12, t.bounds.size.width - 72, 12)];
        bar.layer.cornerRadius = 6;
        bar.clipsToBounds = YES;
        unsigned long long total = [self total];
        CGFloat x = 0;
        for (NSUInteger i = 0; total && i < _sizes.count; i++) {
            CGFloat w = bar.bounds.size.width * _sizes[i].unsignedLongLongValue / total;
            UIView *part = [[UIView alloc] initWithFrame:CGRectMake(x, 0, w, 12)];
            part.backgroundColor = YTMUStorageController.colors[i];
            [bar addSubview:part];
            x += w;
        }
        [cell.contentView addSubview:bar];
        return cell;
    }
    NSInteger i = p.row - 1;
    cell.textLabel.text = YTMUStorageController.names[i];
    cell.detailTextLabel.text = _sizes ? [self text:_sizes[i].unsignedLongLongValue] : @"…";
    cell.imageView.image = [UIImage systemImageNamed:@"circle.fill"];
    cell.imageView.tintColor = YTMUStorageController.colors[i];
    return cell;
}

- (void)toggle:(UISwitch *)sender { setPref(sender.accessibilityIdentifier, @(sender.isOn)); }

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    if (p.section != 2) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        clearCache();
        dispatch_async(dispatch_get_main_queue(), ^{ [self measure]; });
    });
}

@end

#pragma mark - Sắp xếp tab

static NSString *hideKey(NSString *identifier) {
    return @{@"FEmusic_home": @"hideHomeTab", @"FEmusic_immersive": @"hideSamplesTab", @"FEmusic_explore": @"hideExploreTab",
             @"FEmusic_library_landing": @"hideLibraryTab", @"FEytmu_downloads": @"hideDownloadsTab"}[identifier];
}

static NSString *tabSymbol(NSString *identifier) {
    return @{@"FEmusic_home": @"house", @"FEmusic_immersive": @"play.square.stack", @"FEmusic_explore": @"magnifyingglass",
             @"FEmusic_library_landing": @"bookmark", @"FEytmu_downloads": @"arrow.down.square"}[identifier] ?: @"square";
}

@interface YTMUTabOrderController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@end

@implementation YTMUTabOrderController {
    NSMutableArray<NSDictionary *> *_shown, *_hidden;
    UICollectionView *_grid;
    UIView *_shownBox, *_hiddenBox, *_card;
    UILabel *_shownTitle, *_hiddenTitle, *_cardTitle, *_name, *_state, *_note;
    UIImageView *_icon;
    NSArray<UIButton *> *_buttons;
    NSString *_selected;
}

static UIView *box(void) {
    UIView *v = [UIView new];
    v.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    v.layer.cornerRadius = 28;
    v.userInteractionEnabled = NO;
    return v;
}

static UILabel *text(CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.textColor = color;
    l.adjustsFontSizeToFitWidth = YES;
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Sắp xếp tab";

    NSArray *known = [NSUserDefaults.standardUserDefaults arrayForKey:@"YTMUKnownTabs"] ?: @[];
    NSArray *defaults = @[@[@"FEmusic_home", @"Trang chủ"], @[@"FEmusic_immersive", @"Mẫu"], @[@"FEmusic_explore", @"Khám phá"],
                          @[@"FEmusic_library_landing", @"Thư viện"], @[@"FEytmu_downloads", @"Tải xuống"]];
    NSMutableArray *all = [NSMutableArray array];
    for (NSArray *d in defaults) {
        NSString *title = nil;
        for (NSDictionary *k in known) if ([k[@"id"] isEqualToString:d[0]]) title = k[@"title"];
        if (title || !known.count || prefOn(hideKey(d[0]), NO)) [all addObject:@{@"id": d[0], @"title": title ?: d[1]}];
    }
    NSArray *order = prefs()[@"tabOrder"] ?: @[];
    [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [@([order indexOfObject:a[@"id"]]) compare:@([order indexOfObject:b[@"id"]])];
    }];
    _shown = [NSMutableArray array];
    _hidden = [NSMutableArray array];
    for (NSDictionary *tab in all) [(prefOn(hideKey(tab[@"id"]), NO) ? _hidden : _shown) addObject:tab];
    _selected = _shown.firstObject[@"id"];

    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.minimumInteritemSpacing = layout.minimumLineSpacing = 0;
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.scrollEnabled = NO;
    _grid.dataSource = self;
    _grid.delegate = self;
    [_grid registerClass:UICollectionViewCell.class forCellWithReuseIdentifier:@"tab"];
    [_grid addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];

    _shownBox = box();
    _hiddenBox = box();
    _card = box();
    _card.userInteractionEnabled = YES;
    _shownTitle = text(13, UIFontWeightSemibold, UIColor.secondaryLabelColor);
    _shownTitle.text = @"TAB ĐANG HIỆN · trái sang phải";
    _hiddenTitle = text(13, UIFontWeightSemibold, UIColor.secondaryLabelColor);
    _hiddenTitle.text = @"TAB ĐANG ẨN";
    _cardTitle = text(13, UIFontWeightSemibold, UIColor.secondaryLabelColor);
    _cardTitle.text = @"CHI TIẾT · tab đang chọn";
    _note = text(13, UIFontWeightRegular, UIColor.secondaryLabelColor);
    _note.numberOfLines = 0;
    _note.text = @"Nhấn giữ một tab rồi kéo để đổi thứ tự. Chạm một tab để chọn, rồi ẩn/hiện hoặc đổi tên ở thẻ bên trên. Thay đổi có hiệu lực sau khi mở lại app.";
    for (UIView *v in @[_shownBox, _hiddenBox, _grid, _shownTitle, _hiddenTitle, _cardTitle, _card, _note]) [self.view addSubview:v];

    _icon = [UIImageView new];
    _icon.contentMode = UIViewContentModeCenter;
    _icon.tintColor = UIColor.labelColor;
    _icon.backgroundColor = UIColor.tertiarySystemFillColor;
    _icon.layer.cornerRadius = 14;
    _name = text(22, UIFontWeightBold, UIColor.labelColor);
    _state = text(14, UIFontWeightRegular, UIColor.secondaryLabelColor);
    for (UIView *v in @[_icon, _name, _state]) [_card addSubview:v];
    NSMutableArray *buttons = [NSMutableArray array];
    NSArray *titles = @[@"Hiện", @"Ẩn", @"Đổi tên"];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        b.layer.cornerRadius = 20;
        b.layer.borderWidth = 1;
        b.tag = i;
        [b addTarget:self action:@selector(act:) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:b];
        [buttons addObject:b];
    }
    _buttons = buttons;
}

- (NSString *)nameOf:(NSDictionary *)tab { return prefs()[@"tabNames"][tab[@"id"]] ?: tab[@"title"]; }
- (CGFloat)shownHeight { return 34 + 100; }
- (CGFloat)hiddenHeight { return 34 + MAX(1, (_hidden.count + 5) / 6) * 84 + 12; }
- (CGFloat)totalHeight { return 12 + [self shownHeight] + 12 + [self hiddenHeight] + 34 + 140 + 84; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width - 32, top = 12, hiddenTop = top + [self shownHeight] + 12;
    CGFloat cardTop = hiddenTop + [self hiddenHeight];
    _grid.frame = CGRectMake(16, top, w, cardTop - top);
    _shownTitle.frame = CGRectMake(20, top, w, 24);
    _shownBox.frame = CGRectMake(16, top + 30, w, 100);
    _hiddenTitle.frame = CGRectMake(20, hiddenTop, w, 24);
    _hiddenBox.frame = CGRectMake(16, hiddenTop + 30, w, [self hiddenHeight] - 38);
    _cardTitle.frame = CGRectMake(20, cardTop, w, 24);
    _card.frame = CGRectMake(16, cardTop + 30, w, 132);
    _note.frame = CGRectMake(20, cardTop + 166, w - 8, 72);
    _icon.frame = CGRectMake(16, 14, 52, 52);
    _name.frame = CGRectMake(82, 16, w - 98, 28);
    _state.frame = CGRectMake(82, 44, w - 98, 20);
    CGFloat each = (w - 48) / 3;
    for (NSUInteger i = 0; i < _buttons.count; i++) _buttons[i].frame = CGRectMake(12 + i * (each + 12), 78, each, 40);
    [_grid.collectionViewLayout invalidateLayout];
    [self updateCard];
}

- (void)updateCard {
    NSDictionary *tab = nil;
    for (NSDictionary *t in [_shown arrayByAddingObjectsFromArray:_hidden]) if ([t[@"id"] isEqualToString:_selected]) tab = t;
    BOOL hidden = tab && [_hidden containsObject:tab];
    _icon.image = [UIImage systemImageNamed:tabSymbol(tab[@"id"])];
    _name.text = tab ? [self nameOf:tab] : @"";
    _state.text = hidden ? @"Đang ẩn" : @"Đang hiện trên thanh tab";
    for (UIButton *b in _buttons) {
        BOOL active = (b.tag == 0 && !hidden) || (b.tag == 1 && hidden);
        UIColor *color = active ? UIColor.systemGreenColor : UIColor.systemBlueColor;
        [b setTitleColor:color forState:UIControlStateNormal];
        b.layer.borderColor = [color colorWithAlphaComponent:0.4].CGColor;
        b.backgroundColor = active ? [color colorWithAlphaComponent:0.18] : UIColor.clearColor;
    }
}

- (void)save {
    setPref(@"tabOrder", [[_shown arrayByAddingObjectsFromArray:_hidden] valueForKey:@"id"]);
    for (NSDictionary *tab in _shown) setPref(hideKey(tab[@"id"]), @NO);
    for (NSDictionary *tab in _hidden) setPref(hideKey(tab[@"id"]), @YES);
}

// Khi nằm ở đầu trang Thanh tab: chiều cao đổi theo số tab đang ẩn.
- (void)resizeHeader {
    UIView *view = self.view;
    UITableView *table = (UITableView *)view.superview;
    if (![table isKindOfClass:UITableView.class] || table.tableHeaderView != view) return;
    view.frame = CGRectMake(0, 0, table.bounds.size.width, [self totalHeight]);
    table.tableHeaderView = view;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self resizeHeader];
}

- (void)refresh {
    [self resizeHeader];
    [_grid reloadData];
    [self.view setNeedsLayout];
}

- (void)act:(UIButton *)sender {
    NSMutableArray *from = sender.tag == 0 ? _hidden : _shown, *to = sender.tag == 0 ? _shown : _hidden;
    NSDictionary *tab = nil;
    for (NSDictionary *t in [_shown arrayByAddingObjectsFromArray:_hidden]) if ([t[@"id"] isEqualToString:_selected]) tab = t;
    if (!tab) return;
    if (sender.tag == 2) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Đổi tên tab" message:@"Để trống để dùng tên gốc." preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = [self nameOf:tab]; }];
        [alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            NSMutableDictionary *names = [NSMutableDictionary dictionaryWithDictionary:prefs()[@"tabNames"] ?: @{}];
            NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (name.length && ![name isEqualToString:tab[@"title"]]) names[tab[@"id"]] = name;
            else [names removeObjectForKey:tab[@"id"]];
            setPref(@"tabNames", names);
            [self refresh];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (![from containsObject:tab] || (sender.tag == 1 && _shown.count < 2)) return; // giữ ít nhất một tab
    [to addObject:tab];
    [from removeObject:tab];
    [self save];
    [self refresh];
}

- (void)drag:(UILongPressGestureRecognizer *)g {
    CGPoint p = [g locationInView:_grid];
    if (g.state == UIGestureRecognizerStateBegan) {
        NSIndexPath *path = [_grid indexPathForItemAtPoint:p];
        if (path) [_grid beginInteractiveMovementForItemAtIndexPath:path];
    } else if (g.state == UIGestureRecognizerStateChanged) {
        [_grid updateInteractiveMovementTargetPosition:p];
    } else if (g.state == UIGestureRecognizerStateEnded) {
        [_grid endInteractiveMovement];
    } else {
        [_grid cancelInteractiveMovement];
    }
}

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)c { return 2; }
- (NSInteger)collectionView:(UICollectionView *)c numberOfItemsInSection:(NSInteger)s { return s == 0 ? _shown.count : _hidden.count; }

- (CGSize)collectionView:(UICollectionView *)c layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)p {
    return CGSizeMake(floor(c.bounds.size.width / (p.section == 0 ? MAX(_shown.count, 1) : 6)), 84);
}

- (UIEdgeInsets)collectionView:(UICollectionView *)c layout:(UICollectionViewLayout *)l insetForSectionAtIndex:(NSInteger)s {
    // Vùng trống khớp với hai khung nền.
    if (s == 0) return UIEdgeInsetsMake(38, 0, [self shownHeight] + 12 - 38 - 84, 0);
    return UIEdgeInsetsMake(36, 0, 0, 0);
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)c cellForItemAtIndexPath:(NSIndexPath *)p {
    UICollectionViewCell *cell = [c dequeueReusableCellWithReuseIdentifier:@"tab" forIndexPath:p];
    for (UIView *v in cell.contentView.subviews) [v removeFromSuperview];
    NSDictionary *tab = p.section == 0 ? _shown[p.item] : _hidden[p.item];
    CGFloat w = cell.bounds.size.width;
    BOOL chosen = [tab[@"id"] isEqualToString:_selected];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:tabSymbol(tab[@"id"])]];
    icon.frame = CGRectMake((w - 46) / 2, 4, 46, 46);
    icon.contentMode = UIViewContentModeCenter;
    icon.tintColor = chosen ? UIColor.systemGreenColor : p.section == 0 ? UIColor.labelColor : UIColor.secondaryLabelColor;
    icon.backgroundColor = UIColor.tertiarySystemFillColor;
    icon.layer.cornerRadius = 23;
    icon.layer.borderWidth = chosen ? 3 : 1;
    icon.layer.borderColor = (chosen ? UIColor.systemGreenColor : UIColor.separatorColor).CGColor;
    UILabel *label = text(12, UIFontWeightSemibold, UIColor.labelColor);
    label.frame = CGRectMake(2, 56, w - 4, 18);
    label.textAlignment = NSTextAlignmentCenter;
    label.text = [self nameOf:tab];
    [cell.contentView addSubview:icon];
    [cell.contentView addSubview:label];
    cell.isAccessibilityElement = YES;
    cell.accessibilityLabel = label.text;
    return cell;
}

- (BOOL)collectionView:(UICollectionView *)c canMoveItemAtIndexPath:(NSIndexPath *)p { return YES; }

- (NSIndexPath *)collectionView:(UICollectionView *)c targetIndexPathForMoveFromItemAtIndexPath:(NSIndexPath *)from toProposedIndexPath:(NSIndexPath *)to {
    return from.section == 0 && to.section == 1 && _shown.count < 2 ? from : to;
}

- (void)collectionView:(UICollectionView *)c moveItemAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSMutableArray *source = from.section == 0 ? _shown : _hidden, *target = to.section == 0 ? _shown : _hidden;
    NSDictionary *tab = source[from.item];
    [source removeObjectAtIndex:from.item];
    [target insertObject:tab atIndex:MIN((NSUInteger)to.item, target.count)];
    _selected = tab[@"id"];
    [self save];
    dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
}

- (void)collectionView:(UICollectionView *)c didSelectItemAtIndexPath:(NSIndexPath *)p {
    _selected = (p.section == 0 ? _shown : _hidden)[p.item][@"id"];
    [c reloadData];
    [self updateCard];
}

@end

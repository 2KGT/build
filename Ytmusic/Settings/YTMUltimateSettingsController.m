#import "Ytmusic.h"
#import "YTMUltimateSettingsController.h"
#import "KyicUpdate.h" // hệ thống build chép vào thư mục dự án

// Các trang cài đặt, xếp A-Z theo tên đang hiển thị.
static NSArray<NSDictionary *> *featurePages(void) {
    return YTMUSorted(@[
        @{@"title": LOC(@"DOWNLOADS"), @"image": @"arrow.down.circle", @"class": @"YTMUDownloadSettings"},
        @{@"title": @"Hiệu ứng phát", @"image": @"wand.and.stars", @"class": @"YTMUEffectsSettings"},
        @{@"title": LOC(@"PREMIUM_SETTINGS"), @"image": @"flame", @"class": @"PremiumSettingsController"},
        @{@"title": LOC(@"PLAYER_SETTINGS"), @"image": @"play.rectangle", @"class": @"PlayerSettingsController"},
        @{@"title": LOC(@"THEME_SETTINGS"), @"image": @"paintbrush", @"class": @"ThemeSettingsController"},
        @{@"title": LOC(@"NAVBAR_SETTINGS"), @"image": @"slider.horizontal.3", @"class": @"NavBarSettingsController"},
        @{@"title": LOC(@"TABBAR_SETTINGS"), @"image": @"dock.rectangle", @"class": @"OtherSettingsController"}
    ]);
}

@implementation YTMUltimateSettingsController {
    UITextView *_preview;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"xmark"] style:UIBarButtonItemStylePlain target:self action:@selector(closeButtonTapped:)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"] style:UIBarButtonItemStylePlain target:self action:@selector(applyButtonTapped:)];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];

    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithDictionary:[NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"]];
    if (!dict[@"YTMUltimateIsEnabled"]) {
        dict[@"YTMUltimateIsEnabled"] = @1;
        [NSUserDefaults.standardUserDefaults setObject:dict forKey:@"YTMUltimate"];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 5; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    const NSInteger rows[] = {1, 7, 1, 3, 1};
    return rows[section];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"", @"Tính năng", @"Bộ nhớ", @"Nhật ký", @"Cập nhật"][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return LOC(@"RESTART_FOOTER");
    if (section != 4) return nil;
    return [NSString stringWithFormat:@"YouTube Music v%@ · Ytmusic v%@", NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"], @(OS_STRINGIFY(TWEAK_VERSION))];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)p {
    return p.section == 3 && p.row == 1 ? 210 : UITableViewAutomaticDimension;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSString *title = nil, *image = nil;
    if (p.section == 0 || (p.section == 3 && p.row == 0)) {
        BOOL master = p.section == 0;
        title = master ? LOC(@"ENABLED") : @"Ghi nhật ký";
        image = master ? @"power" : @"record.circle";
        ABCSwitch *sw = [[NSClassFromString(@"ABCSwitch") alloc] init];
        sw.on = master ? [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"][@"YTMUltimateIsEnabled"] boolValue] : YTMULogEnabled();
        [sw addTarget:self action:master ? @selector(toggleMasterSwitch:) : @selector(toggleLog:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (p.section == 3 && p.row == 1) {
        return [self previewCell];
    } else {
        if (p.section == 1) {
            title = featurePages()[p.row][@"title"];
            image = featurePages()[p.row][@"image"];
        } else if (p.section == 2) {
            title = @"Quản lý bộ nhớ";
            image = @"internaldrive";
        } else if (p.section == 3) {
            title = @"Xem toàn bộ nhật ký";
            image = @"doc.text.magnifyingglass";
        } else {
            title = @"Kiểm tra cập nhật";
            image = @"arrow.triangle.2.circlepath";
        }
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.textLabel.text = title;
    cell.textLabel.adjustsFontSizeToFitWidth = YES;
    cell.imageView.image = [UIImage systemImageNamed:image];
    return cell;
}

// Khung xem nhanh: sao chép ở góc trái, xuất file ở góc phải.
- (UITableViewCell *)previewCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    CGFloat width = cell.contentView.bounds.size.width;

    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    [copy setImage:[UIImage systemImageNamed:@"doc.on.doc"] forState:UIControlStateNormal];
    copy.frame = CGRectMake(4, 2, 44, 36);
    copy.accessibilityLabel = @"Sao chép nhật ký";
    [copy addTarget:self action:@selector(copyLog:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *export = [UIButton buttonWithType:UIButtonTypeSystem];
    [export setImage:[UIImage systemImageNamed:@"square.and.arrow.up"] forState:UIControlStateNormal];
    export.frame = CGRectMake(width - 48, 2, 44, 36);
    export.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    export.accessibilityLabel = @"Xuất file nhật ký";
    [export addTarget:self action:@selector(exportLog:) forControlEvents:UIControlEventTouchUpInside];

    _preview = [[UITextView alloc] initWithFrame:CGRectMake(8, 40, width - 16, 162)];
    _preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _preview.editable = NO;
    _preview.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    _preview.textColor = UIColor.secondaryLabelColor;
    _preview.backgroundColor = UIColor.tertiarySystemFillColor;
    _preview.layer.cornerRadius = 8;
    _preview.text = YTMULogText();
    [_preview scrollRangeToVisible:NSMakeRange(_preview.text.length, 0)];

    for (UIView *v in @[copy, export, _preview]) [cell.contentView addSubview:v];
    return cell;
}

- (void)copyLog:(UIButton *)sender {
    UIPasteboard.generalPasteboard.string = [NSString stringWithContentsOfURL:YTMULogExport() encoding:NSUTF8StringEncoding error:nil];
    [sender setImage:[UIImage systemImageNamed:@"checkmark"] forState:UIControlStateNormal];
}

- (void)exportLog:(UIButton *)sender {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[YTMULogExport()] applicationActivities:nil];
    share.popoverPresentationController.sourceView = sender;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)p {
    [tableView deselectRowAtIndexPath:p animated:YES];
    UIViewController *next = nil;
    if (p.section == 1) next = [NSClassFromString(featurePages()[p.row][@"class"]) new];
    else if (p.section == 2) next = [YTMUStorageController new];
    else if (p.section == 3 && p.row == 2) next = [YTMULogController new];
    else if (p.section == 4) [self checkUpdate];
    if (next) [self.navigationController pushViewController:next animated:YES];
}

- (void)checkUpdate { KyicCheckUpdate(); }

- (NSString *)title { return @"Ytmusic"; }
- (void)closeButtonTapped:(id)sender { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)applyButtonTapped:(id)sender {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LOC(@"WARNING") message:LOC(@"APPLY_MESSAGE") preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"CANCEL") style:UIAlertActionStyleDefault handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"YES") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[UIApplication sharedApplication] performSelector:@selector(suspend)];
            [NSThread sleepForTimeInterval:1.0];
            exit(0);
        });
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)save:(NSString *)key value:(BOOL)value {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithDictionary:[NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"]];
    dict[key] = @(value);
    [NSUserDefaults.standardUserDefaults setObject:dict forKey:@"YTMUltimate"];
}
- (void)toggleMasterSwitch:(UISwitch *)sender { [self save:@"YTMUltimateIsEnabled" value:sender.isOn]; }
- (void)toggleLog:(UISwitch *)sender { [self save:@"logEnabled" value:sender.isOn]; }

@end

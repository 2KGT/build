// Màn phát mở rộng của Thư viện, hiệu ứng hình ảnh và trang "Hiệu ứng phát".
#import "Ytmusic.h"
#import "YTMUPlayer.h"

@interface YTMUPlayer (Bar)
+ (void)showBar;
@end

static NSDictionary *fx(void) { return [NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"] ?: @{}; }

static void setFx(NSString *key, id value) {
    NSMutableDictionary *d = [fx() mutableCopy];
    d[key] = value;
    [NSUserDefaults.standardUserDefaults setObject:d forKey:@"YTMUltimate"];
}

#pragma mark - Hiệu ứng

// 0 tắt, 1 đồi sóng, 2 cột nhạc, 3 tinh vân, 4 hào quang
@interface YTMUVisualizer : UIView
@end

@implementation YTMUVisualizer {
    CAShapeLayer *_shape;
    float _history[28];
    CGFloat _phase;
}

- (void)step {
    NSInteger style = [fx()[@"fxStyle"] integerValue];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, level = YTMUPlayer.level;
    if (!_shape) {
        _shape = [CAShapeLayer layer];
        [self.layer addSublayer:_shape];
    }
    UIColor *color = YTMUPlayer.accent;
    _shape.fillColor = [color colorWithAlphaComponent:0.35].CGColor;
    _shape.strokeColor = [color colorWithAlphaComponent:0.6].CGColor;
    _shape.lineWidth = 1;
    _phase += 0.03 + level * 0.08;
    memmove(_history, _history + 1, sizeof(float) * 27);
    _history[27] = level;
    UIBezierPath *path = [UIBezierPath bezierPath];
    if (style == 1) {
        for (int k = 0; k < 3; k++) {
            [path moveToPoint:CGPointMake(0, h)];
            for (CGFloat x = 0; x <= w + 8; x += 8) {
                CGFloat y = h * (0.62 + 0.1 * k) - sin(x / w * (5 + k) + _phase * (1 + 0.4 * k)) * (8 + level * h * 0.22);
                [path addLineToPoint:CGPointMake(x, y)];
            }
            [path addLineToPoint:CGPointMake(w, h)];
            [path closePath];
        }
    } else if (style == 2) {
        CGFloat each = w / 28;
        for (int i = 0; i < 28; i++) {
            CGFloat bar = 4 + _history[i] * h * 0.4 * (0.75 + 0.25 * sin(i * 1.7 + _phase * 3));
            [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(i * each + 2, h - bar, each - 4, bar) cornerRadius:3]];
        }
    } else if (style == 3) {
        for (int i = 0; i < 44; i++) {
            CGFloat angle = i * 2.4 + _phase * (0.2 + (i % 5) * 0.05), radius = w * (0.18 + (i % 11) * 0.035) * (1 + level * 0.35);
            CGFloat size = 3 + (i % 4) * 2 + level * 14;
            [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(w / 2 + cos(angle) * radius - size / 2, h * 0.34 + sin(angle) * radius - size / 2, size, size)]];
        }
    } else if (style == 4) {
        for (int k = 0; k < 3; k++) {
            CGFloat radius = w * (0.40 + k * 0.07) + level * (20 + k * 16);
            [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(w / 2 - radius, h * 0.34 - radius, radius * 2, radius * 2)]];
        }
        _shape.fillColor = [color colorWithAlphaComponent:0.12].CGColor;
    }
    _shape.path = path.CGPath;
}

@end

#pragma mark - Màn phát mở rộng

@implementation YTMUNowPlaying {
    UIImageView *_back, *_art;
    CAGradientLayer *_gradient;
    YTMUVisualizer *_effect;
    UILabel *_title, *_time, *_total;
    UISlider *_slider;
    UIButton *_play, *_shuffle, *_repeat, *_speed;
    CADisplayLink *_link;
    NSString *_shown;
}

- (UIButton *)button:(NSString *)symbol size:(CGFloat)size label:(NSString *)label action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size]] forState:UIControlStateNormal];
    b.tintColor = UIColor.labelColor;
    b.accessibilityLabel = label;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    CGFloat w = UIScreen.mainScreen.bounds.size.width, h = UIScreen.mainScreen.bounds.size.height;

    _gradient = [CAGradientLayer layer];
    _gradient.frame = self.view.bounds;
    [self.view.layer addSublayer:_gradient];
    _back = [[UIImageView alloc] initWithFrame:self.view.bounds];
    _back.contentMode = UIViewContentModeScaleAspectFill;
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    blur.frame = self.view.bounds;
    [_back addSubview:blur];
    [self.view addSubview:_back];
    _effect = [[YTMUVisualizer alloc] initWithFrame:self.view.bounds];
    _effect.userInteractionEnabled = NO;
    [self.view addSubview:_effect];

    [self button:@"chevron.down" size:18 label:@"Thu nhỏ" action:@selector(close)].frame = CGRectMake(12, 54, 44, 44);
    [self button:@"wand.and.stars" size:18 label:@"Hiệu ứng phát" action:@selector(effects)].frame = CGRectMake(w - 56, 54, 44, 44);

    CGFloat side = MIN(w - 64, h * 0.38);
    _art = [[UIImageView alloc] initWithFrame:CGRectMake((w - side) / 2, 118, side, side)];
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _art.clipsToBounds = YES;
    _art.layer.cornerRadius = 16;
    _art.tintColor = UIColor.secondaryLabelColor;
    _art.userInteractionEnabled = YES;
    for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
        UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
        swipe.direction = direction.unsignedIntegerValue;
        [_art addGestureRecognizer:swipe];
    }
    [self.view addSubview:_art];
    UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(close)];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [self.view addGestureRecognizer:down];

    CGFloat y = CGRectGetMaxY(_art.frame) + 24;
    _title = [[UILabel alloc] initWithFrame:CGRectMake(24, y, w - 96, 56)];
    _title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    _title.numberOfLines = 2;
    [self.view addSubview:_title];
    [self button:@"square.and.arrow.up" size:20 label:@"Chia sẻ tệp" action:@selector(share:)].frame = CGRectMake(w - 64, y + 6, 44, 44);

    _slider = [[UISlider alloc] initWithFrame:CGRectMake(24, y + 70, w - 48, 30)];
    [_slider addTarget:self action:@selector(slide) forControlEvents:UIControlEventValueChanged];
    _slider.accessibilityLabel = @"Vị trí phát";
    [self.view addSubview:_slider];
    _time = [[UILabel alloc] initWithFrame:CGRectMake(24, y + 100, 80, 18)];
    _total = [[UILabel alloc] initWithFrame:CGRectMake(w - 104, y + 100, 80, 18)];
    _total.textAlignment = NSTextAlignmentRight;
    for (UILabel *l in @[_time, _total]) {
        l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
        l.textColor = UIColor.secondaryLabelColor;
        [self.view addSubview:l];
    }

    CGFloat controls = y + 132, step = (w - 48) / 5;
    _shuffle = [self button:@"shuffle" size:20 label:@"Phát ngẫu nhiên" action:@selector(shuffle)];
    _shuffle.frame = CGRectMake(24, controls + 8, step, 56);
    [self button:@"backward.end.fill" size:28 label:@"Bài trước" action:@selector(previous)].frame = CGRectMake(24 + step, controls + 8, step, 56);
    _play = [self button:@"pause.circle.fill" size:62 label:@"Phát hoặc tạm dừng" action:@selector(toggle)];
    _play.frame = CGRectMake(24 + step * 2, controls, step, 72);
    [self button:@"forward.end.fill" size:28 label:@"Bài tiếp" action:@selector(next)].frame = CGRectMake(24 + step * 3, controls + 8, step, 56);
    _repeat = [self button:@"repeat.1" size:20 label:@"Lặp một bài" action:@selector(repeat)];
    _repeat.frame = CGRectMake(24 + step * 4, controls + 8, step, 56);

    // Theo cài đặt Trình phát
    if ([fx()[@"seekButtons"] boolValue]) {
        [self button:@"gobackward.10" size:24 label:@"Lùi 10 giây" action:@selector(back10)].frame = CGRectMake(w / 2 - 110, controls + 80, 60, 44);
        [self button:@"goforward.30" size:24 label:@"Tới 30 giây" action:@selector(forward30)].frame = CGRectMake(w / 2 + 50, controls + 80, 60, 44);
    }
    if ([fx()[@"playbackRateButton"] boolValue]) {
        _speed = [UIButton buttonWithType:UIButtonTypeSystem];
        _speed.frame = CGRectMake(w / 2 - 40, controls + 80, 80, 44);
        _speed.tintColor = UIColor.labelColor;
        [_speed addTarget:self action:@selector(faster) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:_speed];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _shown = nil;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(frame)];
    _link.preferredFramesPerSecond = 30;
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_link invalidate];
    _link = nil;
    if (!self.presentingViewController) [YTMUPlayer showBar];
}

static NSString *clock_(double t) { return [NSString stringWithFormat:@"%d:%02d", (int)t / 60, (int)t % 60]; }

- (void)apply {
    UIColor *accent = YTMUPlayer.accent;
    _art.image = YTMUPlayer.cover ?: [UIImage systemImageNamed:@"music.note"];
    _title.text = [YTMUPlayer.currentFile stringByDeletingPathExtension];
    BOOL cover = [fx()[@"fxBackdrop"] integerValue] == 0;
    _back.image = cover ? YTMUPlayer.cover : nil;
    _back.hidden = !cover || !YTMUPlayer.cover;
    _gradient.colors = @[(id)[accent colorWithAlphaComponent:0.55].CGColor, (id)UIColor.systemBackgroundColor.CGColor];
    [_gradient removeAllAnimations];
    if (![fx()[@"fxStatic"] boolValue]) { // nền lưu chuyển
        CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"startPoint"];
        move.fromValue = [NSValue valueWithCGPoint:CGPointMake(0, 0)];
        move.toValue = [NSValue valueWithCGPoint:CGPointMake(1, 0.2)];
        move.duration = 8;
        move.autoreverses = YES;
        move.repeatCount = HUGE_VALF;
        [_gradient addAnimation:move forKey:@"flow"];
    }
    _slider.minimumTrackTintColor = accent;
    _play.tintColor = [fx()[@"tintFromCover"] boolValue] ? accent : UIColor.labelColor;
}

- (void)frame {
    if (!YTMUPlayer.currentFile) { [self close]; return; }
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@|%@", YTMUPlayer.currentFile, fx()[@"fxBackdrop"], fx()[@"fxStatic"], fx()[@"tintFromCover"]];
    if (![key isEqualToString:_shown]) { _shown = key; [self apply]; }
    [_effect step];
    double duration = YTMUPlayer.duration;
    if (!_slider.tracking) _slider.value = duration > 0 ? YTMUPlayer.position / duration : 0;
    _time.text = clock_(YTMUPlayer.position);
    _total.text = clock_(duration);
    static NSInteger lastState = -1;
    NSInteger state = YTMUPlayer.isPlaying;
    if (state != lastState || !_play.tag) {
        lastState = state;
        _play.tag = 1;
        [_play setImage:[UIImage systemImageNamed:state ? @"pause.circle.fill" : @"play.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:62]] forState:UIControlStateNormal];
    }
    _shuffle.tintColor = YTMUPlayer.shuffle ? YTMUPlayer.accent : UIColor.secondaryLabelColor;
    _repeat.tintColor = YTMUPlayer.repeatOne ? YTMUPlayer.accent : UIColor.secondaryLabelColor;
    [_speed setTitle:[NSString stringWithFormat:@"%.2gx", YTMUPlayer.speed] forState:UIControlStateNormal];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:^{ [YTMUPlayer showBar]; }]; }
- (void)toggle { [YTMUPlayer toggle]; }
- (void)next { [YTMUPlayer next]; }
- (void)previous { [YTMUPlayer previous]; }
- (void)shuffle { [YTMUPlayer toggleShuffle]; }
- (void)repeat { [YTMUPlayer toggleRepeat]; }
- (void)faster { [YTMUPlayer cycleSpeed]; }
- (void)back10 { [YTMUPlayer seek:YTMUPlayer.position - 10]; }
- (void)forward30 { [YTMUPlayer seek:YTMUPlayer.position + 30]; }
- (void)slide { [YTMUPlayer seek:_slider.value * YTMUPlayer.duration]; }
- (void)swipe:(UISwipeGestureRecognizer *)g {
    if (g.direction == UISwipeGestureRecognizerDirectionLeft) [YTMUPlayer next];
    else [YTMUPlayer previous];
}

- (void)share:(UIButton *)sender {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSURL *file = [NSURL fileURLWithPath:[[docs stringByAppendingPathComponent:@"Ytmusic"] stringByAppendingPathComponent:YTMUPlayer.currentFile ?: @""]];
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
    sheet.popoverPresentationController.sourceView = sender;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)effects {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[YTMUEffectsSettings new]];
    [self presentViewController:nav animated:YES completion:nil];
}

@end

#pragma mark - Trang Hiệu ứng phát

@implementation YTMUEffectsSettings

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad { [super viewDidLoad]; self.title = @"Hiệu ứng phát"; }

- (NSArray<NSDictionary *> *)rows {
    return @[@{@"title": @"Kiểu hiệu ứng hình ảnh", @"key": @"fxStyle", @"items": @[@"Tắt", @"Đồi sóng", @"Cột nhạc", @"Tinh vân", @"Hào quang"]},
             @{@"title": @"Phía sau trình phát", @"key": @"fxBackdrop", @"items": @[@"Ảnh bìa", @"Màu"]},
             @{@"title": @"Nền", @"key": @"fxStatic", @"items": @[@"Lưu chuyển", @"Giữ tĩnh"]},
             @{@"title": @"Phản hồi cảm ứng theo nhạc", @"key": @"haptics", @"items": @[@"Tắt", @"Nhẹ", @"Vừa", @"Mạnh"]},
             @{@"title": @"Auto Mix", @"key": @"autoMix", @"note": @"Chuyển bài bằng cách hoà hai bài trong 6 giây cuối."},
             @{@"title": @"Phát theo màu trang", @"key": @"tintFromCover", @"note": @"Nút phát mang màu ảnh bìa. Khi tắt, dùng màu nhấn."}];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return [self rows].count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return 1; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return [self rows][s][@"items"] ? [self rows][s][@"title"] : nil; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == [self numberOfSectionsInTableView:t] - 1) return [[self rows][s][@"note"] stringByAppendingString:@"\n\nCác hiệu ứng áp dụng cho trình phát của trang Thư viện."];
    return [self rows][s][@"note"];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    NSDictionary *row = [self rows][p.section];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (row[@"items"]) {
        UISegmentedControl *c = [[UISegmentedControl alloc] initWithItems:row[@"items"]];
        c.selectedSegmentIndex = [fx()[row[@"key"]] integerValue];
        c.apportionsSegmentWidthsByContent = YES;
        c.tag = p.section;
        [c addTarget:self action:@selector(pick:) forControlEvents:UIControlEventValueChanged];
        c.frame = CGRectInset(cell.contentView.bounds, 8, 6);
        c.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:c];
    } else {
        cell.textLabel.text = row[@"title"];
        UISwitch *sw = [UISwitch new];
        sw.on = [fx()[row[@"key"]] boolValue];
        sw.tag = p.section;
        [sw addTarget:self action:@selector(flip:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    }
    return cell;
}

- (void)pick:(UISegmentedControl *)c { setFx([self rows][c.tag][@"key"], @(c.selectedSegmentIndex)); }
- (void)flip:(UISwitch *)s { setFx([self rows][s.tag][@"key"], @(s.isOn)); }

@end

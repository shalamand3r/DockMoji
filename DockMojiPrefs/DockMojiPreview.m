#import "DockMojiPreview.h"
#import "../DockMojiBar.h"

static const CGFloat DockMojiFieldHeight = 44, DockMojiGap = 12, DockMojiKeyboard = 106, DockMojiWords = 45;

@implementation DockMojiPreview {
    UIView *_field, *_keyboard, *_rows;
    UILabel *_text, *_missing;
    NSArray<UILabel *> *_keys, *_letters; // one of them is next to the emojis
    UIImageView *_globe, *_microphone;
    DockMojiSettings *_settings;
    DockMojiBar *_bar;
    NSMutableArray<NSString *> *_typed;
}

+ (CGFloat)height { return DockMojiFieldHeight + DockMojiGap + DockMojiKeyboard; }

static UIColor *DockMojiEither(CGFloat light, CGFloat dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) { return [UIColor colorWithWhite:traits.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light alpha:1]; }];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _typed = [NSMutableArray array];
    _field = [UIView new];
    _field.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    _field.layer.cornerRadius = DockMojiFieldHeight / 2;
    [self addSubview:_field];
    _text = [UILabel new];
    _text.font = [UIFont systemFontOfSize:22];
    _text.lineBreakMode = NSLineBreakByTruncatingHead;
    [_field addSubview:_text];

    _keyboard = [UIView new];
    _keyboard.backgroundColor = DockMojiEither(0.82, 0.17);
    _keyboard.layer.cornerRadius = 16;
    _keyboard.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_keyboard];
    _rows = [UIView new]; // the keys stay in the keyboard while they move the emojis may leave it
    _rows.clipsToBounds = YES;
    _rows.layer.cornerRadius = 16;
    _rows.layer.cornerCurve = kCACornerCurveContinuous;
    [_keyboard addSubview:_rows];
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *title in [@"123 space return Q W E R T Y U I O P" componentsSeparatedByString:@" "]) {
        UILabel *key = [UILabel new];
        key.text = title;
        key.font = [UIFont systemFontOfSize:title.length > 1 ? 16 : 22];
        key.textAlignment = NSTextAlignmentCenter;
        key.backgroundColor = keys.count == 1 || title.length == 1 ? DockMojiEither(1, 0.42) : DockMojiEither(0.69, 0.28);
        key.layer.cornerRadius = 5;
        key.clipsToBounds = YES;
        [_rows addSubview:key];
        [keys addObject:key];
    }
    _keys = [keys subarrayWithRange:NSMakeRange(0, 3)];
    _letters = [keys subarrayWithRange:NSMakeRange(3, 10)];
    UIImageSymbolConfiguration *look = [UIImageSymbolConfiguration configurationWithPointSize:23 weight:UIImageSymbolWeightRegular];
    _globe = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"globe" withConfiguration:look]];
    _microphone = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"mic" withConfiguration:look]];
    for (UIImageView *item in @[_globe, _microphone]) {
        item.tintColor = UIColor.secondaryLabelColor;
        [_rows addSubview:item];
    }

    Class barClass = NSClassFromString(@"DockMojiBar");
    if (barClass) {
        _bar = [[barClass alloc] initWithFrame:CGRectZero];
        _bar.stage = self;
        __weak DockMojiPreview *preview = self;
        _bar.typed = ^(NSString *emoji) { [preview type:emoji]; };
        _bar.spread = ^(BOOL spreads) { [preview push:spreads]; };
        [_keyboard addSubview:_bar];
    } else {
        _missing = [UILabel new];
        _missing.text = @"Respring to see the preview";
        _missing.font = [UIFont systemFontOfSize:13];
        _missing.textColor = UIColor.secondaryLabelColor;
        _missing.textAlignment = NSTextAlignmentCenter;
        [_keyboard addSubview:_missing];
    }
    [self showText];
    return self;
}

- (BOOL)isOnTop { return _settings.place == DockMojiPlaceSuggestions; }
- (BOOL)hidesButtons { return self.isOnTop || _settings.hidesButtons; }

- (void)push:(BOOL)away {
    [UIView animateWithDuration:away ? 0.28 : 0.45 delay:0 usingSpringWithDamping:away ? 1 : 0.72 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ [self placeButtonsAway:away]; } completion:nil];
}

- (void)placeButtonsAway:(BOOL)away {
    away = away || self.hidesButtons;
    _globe.transform = away ? CGAffineTransformMakeTranslation(-60, 0) : CGAffineTransformIdentity;
    _microphone.transform = away ? CGAffineTransformMakeTranslation(60, 0) : CGAffineTransformIdentity;
    _globe.alpha = _microphone.alpha = away ? 0 : 1;
}

- (void)type:(NSString *)emoji {
    [_typed addObject:emoji];
    if (_typed.count > 24) [_typed removeObjectAtIndex:0];
    [self showText];
}

- (void)showText {
    _text.text = _typed.count ? [_typed componentsJoinedByString:@""] : @"Tap, hold, or slide";
    _text.textColor = _typed.count ? UIColor.labelColor : UIColor.placeholderTextColor;
    _text.font = [UIFont systemFontOfSize:_typed.count ? 22 : 17];
}

- (void)showValues:(NSDictionary *)values {
    BOOL first = !_settings, wasOnTop = self.isOnTop, hid = self.hidesButtons;
    _settings = [[NSClassFromString(@"DockMojiSettings") alloc] initWithValues:values];
    void (^change)(void) = ^{
        self->_bar.settings = self->_settings;
        self->_bar.hidden = !self->_settings.enabled;
        [self->_bar refresh];
        [self placeBar];
    };
    BOOL moves = !first && self.window && _bar && (wasOnTop != self.isOnTop || hid != self.hidesButtons) && !UIAccessibilityIsReduceMotionEnabled();
    if (!moves) {
        change();
        [self placeButtonsAway:NO];
        [self setNeedsLayout];
        return;
    }
    [_bar travelWith:change];
    [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        [self placeKeys];
        [self placeButtonsAway:NO];
    } completion:nil];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    _bar.pickerStage = self.window;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    _field.frame = CGRectMake(0, 0, width, DockMojiFieldHeight);
    _text.frame = CGRectInset(_field.bounds, 16, 0);
    _keyboard.frame = CGRectMake(0, height - DockMojiKeyboard, width, DockMojiKeyboard);
    _rows.frame = _keyboard.bounds;
    _globe.center = CGPointMake(32, DockMojiKeyboard - 28);
    _microphone.center = CGPointMake(width - 32, DockMojiKeyboard - 28);
    _missing.frame = CGRectMake(62, DockMojiKeyboard - 28 - 22, width - 124, 44);
    [self placeKeys];
    [self placeBar];
}

- (void)placeKeys {
    BOOL top = self.isOnTop;
    CGFloat width = CGRectGetWidth(self.bounds), y = top ? DockMojiWords + 8 : 8, side = (width - 24) * 0.25, wide = (width - 12 - 9 * 6) / 10;
    _keys[0].frame = CGRectMake(6, y, side, 42);
    _keys[1].frame = CGRectMake(12 + side, y, width - 24 - side * 2, 42);
    _keys[2].frame = CGRectMake(width - 6 - side, y, side, 42);
    [_letters enumerateObjectsUsingBlock:^(UILabel *key, NSUInteger index, BOOL *stop) { key.frame = CGRectMake(6 + (wide + 6) * index, y, wide, 42); }];
    for (UILabel *key in _keys) key.alpha = top ? 0 : 1;
    for (UILabel *key in _letters) key.alpha = top ? 1 : 0;
}

- (void)placeBar {
    BOOL top = self.isOnTop;
    CGFloat start = self.hidesButtons ? 10 : 62, tall = top ? DockMojiWords : 44;
    _bar.frame = CGRectMake(start, top ? 0 : DockMojiKeyboard - 28 - tall / 2, CGRectGetWidth(self.bounds) - start * 2, tall);
    _bar.headroom = top ? 6 : 0;
}

@end

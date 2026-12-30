#import "DockMojiBar.h"
#import "DockMojiEmoji.h"
#import "DockMojiPlate.h"
#import "DockMojiTones.h"

static const NSTimeInterval DockMojiHoldTime = 0.35, DockMojiGrowTime = 0.13, DockMojiSwipeTime = 0.4, DockMojiSwipeStart = 0.25;
static const CGFloat DockMojiTall = 0.72; // of the height of the bar
static const CGFloat DockMojiBelow = 2; // as far as the grown dock goes below the bar when there are keys
static const CGFloat DockMojiNarrow = 36; // for the emojis on the side the rest is only there to touch

typedef NS_ENUM(NSInteger, DockMojiTouch) {
    DockMojiTouchNone,
    DockMojiTouchPresses,
    DockMojiTouchRepeats,
    DockMojiTouchPicks,
    DockMojiTouchOver, // the finger is still there but it already did what it wanted
};

@interface DockMojiKey : UIImageView
@property (nonatomic) NSString *emoji;
@property (nonatomic) CGPoint home;
@property (nonatomic, copy) void (^activated)(NSString *emoji);
@end

@implementation DockMojiKey
- (BOOL)isAccessibilityElement { return YES; }
- (NSString *)accessibilityLabel { return _emoji; }
- (UIAccessibilityTraits)accessibilityTraits { return UIAccessibilityTraitKeyboardKey; }
- (BOOL)accessibilityActivate {
    if (_activated) _activated(_emoji);
    return _activated != nil;
}
@end

@interface DockMojiBar () <UIGestureRecognizerDelegate>
@end

@implementation DockMojiBar {
    NSArray<NSString *> *_emojis;

    UIView *_inside;
    UIView *_row; // what the keys are in while it grows it is above everything else
    DockMojiPlate *_shelf;
    NSMutableArray<DockMojiKey *> *_keys;
    CGSize _laidOut;
    CGFloat _glyph, _pitch;

    DockMojiTouch _touch;
    DockMojiKey *_key;
    CGPoint _from;
    NSTimeInterval _since;
    NSTimer *_timer;
    DockMojiTones *_tones;
    BOOL _spreads; // the dock is big
    BOOL _moved, _swipes; // the first move decides if it is a swipe or if the dock gets used
    UILongPressGestureRecognizer *_finger;
    UIImpactFeedbackGenerator *_tap;
    UISelectionFeedbackGenerator *_tick;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _keys = [NSMutableArray array];
    _inside = [[UIView alloc] initWithFrame:self.bounds];
    _inside.userInteractionEnabled = NO;
    [self addSubview:_inside];
    _row = [UIView new];
    _row.userInteractionEnabled = NO; // touches are for the bar also while this is above it
    [_inside addSubview:_row];

    _finger = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(fingerMoved:)];
    _finger.minimumPressDuration = 0;
    _finger.allowableMovement = CGFLOAT_MAX;
    _finger.delegate = self;
    [self addGestureRecognizer:_finger];
    return self;
}

- (void)setSettings:(DockMojiSettings *)settings {
    if ([_settings isEqual:settings]) return;
    _settings = settings;
    _tap = settings.haptics ? [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] : nil;
    _tick = settings.haptics ? [UISelectionFeedbackGenerator new] : nil;
    _laidOut = CGSizeZero; // the same emojis may have to go somewhere else
    [self refresh];
}

- (void)setEdge:(DockMojiEdge)edge {
    if (_edge == edge) return;
    _edge = edge;
    _laidOut = CGSizeZero;
    [self setNeedsLayout];
}

- (CGFloat)along:(CGPoint)point { return _edge == DockMojiEdgeBottom ? point.x : point.y; }

- (CGFloat)inward:(CGPoint)point { return _edge == DockMojiEdgeBottom ? -point.y : _edge == DockMojiEdgeRight ? -point.x : point.x; }

- (void)refresh {
    if (_touch != DockMojiTouchNone) return;
    NSArray *emojis = _settings.source == DockMojiSourceFavorites ? DockMojiSplit(_settings.favorites) : nil;
    if (!emojis.count) emojis = DockMojiRecents();
    if ([emojis isEqualToArray:_emojis] && _keys.count) return [self setNeedsLayout];
    _emojis = emojis;
    _laidOut = CGSizeZero;
    [self setNeedsLayout];
}

#pragma mark - Layout

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGSizeEqualToSize(_laidOut, self.bounds.size) || !_emojis || CGRectIsEmpty(self.bounds)) return;
    [self letGo];
    [self settle:NO];
    _laidOut = self.bounds.size;
    [UIView performWithoutAnimation:^{ [self fill]; }]; // they would fly there while the keyboard opens
}

- (void)fill {
    [_keys makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [_keys removeAllObjects];
    BOOL stands = _edge != DockMojiEdgeBottom;
    CGFloat width = stands ? CGRectGetHeight(self.bounds) : CGRectGetWidth(self.bounds), height = stands ? DockMojiNarrow : CGRectGetHeight(self.bounds);
    NSArray<NSString *> *emojis = _emojis;

    CGFloat most = height * DockMojiTall, loose = 1.28;
    NSUInteger fits = MAX(1, round(width / (most * loose)));
    if (emojis.count < fits) fits = MAX(1, emojis.count);
    _pitch = MIN(width / fits, most * 2); // a few favorites spread out but stay together
    _glyph = floor(MIN(most, _pitch / loose));
    CGFloat side = _glyph * 1.26;
    emojis = [emojis subarrayWithRange:NSMakeRange(0, MIN(fits, emojis.count))];

    CGFloat indent = MAX(0, (width - emojis.count * _pitch) / 2); // a few sit in the middle
    _inside.frame = self.bounds;
    _row.frame = _inside.bounds;

    __weak DockMojiBar *bar = self;
    [emojis enumerateObjectsUsingBlock:^(NSString *emoji, NSUInteger index, BOOL *stop) {
        DockMojiKey *key = [[DockMojiKey alloc] initWithImage:DockMojiPicture(emoji, self->_glyph * 2)];
        key.emoji = emoji;
        key.bounds = CGRectMake(0, 0, side, side);
        key.activated = ^(NSString *typed) { [bar type:typed from:nil]; };
        CGFloat along = indent + self->_pitch * (index + 0.5);
        key.home = stands ? CGPointMake(CGRectGetMidX(self.bounds), along) : CGPointMake(along, height / 2);
        key.center = key.home;
        [self->_row addSubview:key];
        [self->_keys addObject:key];
    }];
    [self rest];
}

- (void)rest {
    for (DockMojiKey *key in _keys) {
        key.center = key.home;
        key.transform = CGAffineTransformIdentity;
        key.alpha = 1;
    }
}

- (DockMojiKey *)keyAt:(CGPoint)point {
    DockMojiKey *nearest = nil;
    CGFloat best = CGFLOAT_MAX;
    for (DockMojiKey *key in _keys) {
        CGFloat distance = fabs([self along:key.home] - [self along:point]);
        if (distance < best) { best = distance; nearest = key; }
    }
    return nearest;
}

#pragma mark - Growing

- (void)startGrowing {
    if (_spreads || _touch != DockMojiTouchPresses) return;
    _spreads = YES;
    _key = nil;
    [self lift];
    [self growAt:[self along:[_finger locationInView:self]]];
    if (_spread) _spread(YES);
}

- (void)lift {
    UIView *stage = self.stage;
    if (!stage || _row.superview != _inside) return;
    _row.frame = [_inside convertRect:_row.frame toView:stage];
    if (!_shelf) _shelf = [[DockMojiPlate alloc] initWithRadius:15];
    _shelf.alpha = 0;
    _shelf.frame = _row.bounds;
    [_row insertSubview:_shelf atIndex:0];
    [stage addSubview:_row];
    [_shelf matchKeyboardOn:stage];
}

- (void)settle:(BOOL)animated {
    if (_row.superview == _inside) return;
    void (^rest)(void) = ^{
        [self rest];
        self->_shelf.alpha = 0;
        self->_shelf.frame = self->_row.bounds;
    };
    void (^drop)(BOOL) = ^(BOOL finished) {
        if (self->_touch == DockMojiTouchPresses || self->_touch == DockMojiTouchRepeats) return; // touched again already
        self->_row.frame = self->_inside.bounds;
        [self->_inside addSubview:self->_row];
        [self->_shelf removeFromSuperview];
    };
    if (!animated) { rest(); drop(YES); return; }
    [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:rest completion:drop];
}

- (void)sink { // back into the bar while it is still big so that everything leaves together
    BOOL big = _row.superview != _inside;
    if (big) {
        _row.frame = _inside.bounds;
        [_inside addSubview:_row];
    }
    [self letGo];
    if (!big) return;
    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_shelf.alpha = 0;
        self->_shelf.frame = self->_row.bounds;
    } completion:^(BOOL finished) { if (self->_row.superview == self->_inside) [self->_shelf removeFromSuperview]; }];
}

- (void)growAt:(CGFloat)x {
    if (!_keys.count) return;
    BOOL stands = _edge != DockMojiEdgeBottom;
    CGFloat start = [self along:_keys.firstObject.home] - _pitch / 2, reach = _pitch * 2.6, most = 0.85;
    x = MAX(start, MIN(x, start + _pitch * _keys.count - 0.01));
    NSUInteger under = (NSUInteger)((x - start) / _pitch);
    NSMutableArray<NSNumber *> *waves = [NSMutableArray array], *scales = [NSMutableArray array];
    CGFloat before = 0, all = 0;
    for (DockMojiKey *key in _keys) {
        CGFloat wave = cos(MIN(fabs([self along:key.home] - x) / reach, 1) * M_PI_2);
        [waves addObject:@(most * wave * wave)];
    }
    CGFloat full = 0;
    for (NSUInteger index = 0; index < _keys.count; index++) {
        CGFloat wave = cos(MIN(fabs(index - (_keys.count - 1) / 2.0) * _pitch / reach, 1) * M_PI_2);
        full += most * wave * wave;
    }
    UIEdgeInsets safe = self.stage.window.safeAreaInsets; // not below the notch or the dynamic island
    CGFloat left = stands ? 12 : MAX(12, safe.left), right = stands ? 12 : MAX(12, safe.right);
    CGFloat screen = (stands ? CGRectGetHeight(self.stage.bounds) : CGRectGetWidth(self.stage.bounds)) - left - right, still = screen > 0 ? MAX(0.6, MIN(1, (screen * 0.95 / _pitch - full) / _keys.count)) : 1;
    for (NSUInteger index = 0; index < _keys.count; index++) {
        CGFloat scale = still + waves[index].doubleValue;
        [scales addObject:@(scale)];
        if (index < under) before += scale * _pitch;
        else if (index == under) before += scale * (x - start - _pitch * under);
        all += scale * _pitch;
    }
    CGFloat edge = x - before, first = left - [self along:_row.frame.origin];
    if (screen > 0) edge = MAX(first, MIN(edge, first + screen - all)); // at the ends it moves over a little to stay on the screen
    CGPoint home = _keys.firstObject.home;
    CGFloat half = _glyph * 0.63, away = _edge == DockMojiEdgeLeft ? 1 : -1; // from what they stand on
    CGFloat ground = (stands ? home.x : home.y) - away * half, middle = ground + away * half;
    CGRect shelf = CGRectMake(edge - 6, middle - half - 4, all + 12, half * 2 + 8);
    if (_headroom > 0 && !stands) {
        CGFloat small = _glyph * still; // the ones far away are in the middle of it
        shelf.origin.y = _headroom;
        shelf.size.height = CGRectGetHeight(self.bounds) + DockMojiBelow - _headroom;
        ground = CGRectGetMidY(shelf) + small / 2 + small * 0.13;
    }
    if (stands) shelf = CGRectMake(CGRectGetMinY(shelf), CGRectGetMinX(shelf), CGRectGetHeight(shelf), CGRectGetWidth(shelf));
    [UIView animateWithDuration:_key ? 0.12 : 0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
        CGFloat at = edge;
        for (NSUInteger index = 0; index < self->_keys.count; index++) {
            CGFloat scale = scales[index].doubleValue, wide = scale * self->_pitch;
            DockMojiKey *key = self->_keys[index];
            key.transform = CGAffineTransformMakeScale(scale, scale);
            CGFloat along = at + wide / 2, off = ground + away * (half * scale + (index == under ? 6 : 0));
            key.center = stands ? CGPointMake(off, along) : CGPointMake(along, off);
            at += wide;
        }
        self->_shelf.frame = shelf;
        self->_shelf.alpha = 1;
    } completion:nil];
    DockMojiKey *key = _keys[under];
    if (key == _key) return;
    if (_key) [_tick selectionChanged];
    _key = key;
    if (_touch == DockMojiTouchRepeats) _touch = DockMojiTouchPresses;
    [self waitFor:DockMojiHoldTime + 0.1];
}

#pragma mark - The finger

- (void)fingerMoved:(UILongPressGestureRecognizer *)finger {
    CGPoint at = [finger locationInView:self];
    switch (finger.state) {
        case UIGestureRecognizerStateBegan: [self fingerDown:at]; break;
        case UIGestureRecognizerStateChanged: [self fingerAt:at]; break;
        case UIGestureRecognizerStateEnded: [self fingerUp]; break;
        default: [self letGo]; _touch = DockMojiTouchNone;
    }
}

- (void)fingerDown:(CGPoint)at {
    _touch = DockMojiTouchPresses;
    _moved = _swipes = NO;
    _from = at;
    _since = NSProcessInfo.processInfo.systemUptime;
    [_tap prepare];
    [_tick prepare];
    _key = [self keyAt:at];
    if (!_key) { _touch = DockMojiTouchOver; return; }
    DockMojiKey *key = _key;
    [UIView animateWithDuration:0.1 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ key.transform = CGAffineTransformMakeScale(0.84, 0.84); } completion:nil];
    [self waitFor:DockMojiGrowTime];
}

- (void)fingerAt:(CGPoint)at {
    if (_touch == DockMojiTouchPicks) {
        if ([_tones pointAt:[self convertPoint:at toView:_tones.superview]]) [_tick selectionChanged];
        return;
    }
    if (_touch != DockMojiTouchPresses && _touch != DockMojiTouchRepeats) return;
    CGPoint moved = CGPointMake(at.x - _from.x, at.y - _from.y);
    CGFloat slides = [self along:moved], leaves = [self inward:moved];
    NSTimeInterval held = NSProcessInfo.processInfo.systemUptime - _since;
    if (!_moved && hypot(slides, leaves) > 6) {
        _moved = YES;
        _swipes = _passed && fabs(leaves) > fabs(slides) && held < DockMojiSwipeStart;
    }
    if (_swipes && _touch == DockMojiTouchPresses && fabs(leaves) > 16 && fabs(leaves) > fabs(slides) * 1.4 && held < DockMojiSwipeTime) {
        [self sink];
        [_tap impactOccurred];
        return _passed(leaves > 0);
    }
    if (_spreads) {
        if (leaves > 90) [self letGo]; // far away from it is how to change ones mind
        else [self growAt:[self along:at]];
        return;
    }
    if (_touch != DockMojiTouchPresses) return;
    if (!_passed && _edge == DockMojiEdgeBottom && leaves > 12 && leaves > fabs(slides)) return [self letGo]; // on the way home from the bar at the bottom
    if (fabs(slides) > 8) [self startGrowing];
}

- (void)fingerUp {
    DockMojiTouch touch = _touch;
    DockMojiKey *key = _key;
    BOOL grew = _spreads;
    NSString *picked = _tones.picked;
    [self letGo];
    _touch = DockMojiTouchNone;
    if (touch == DockMojiTouchPresses) [self type:key.emoji from:grew ? nil : key];
    if (touch == DockMojiTouchPicks) [self type:picked ?: key.emoji from:nil];
}

- (void)letGo {
    [_timer invalidate];
    _timer = nil;
    [_tones close];
    _tones = nil;
    if (_touch != DockMojiTouchNone) _touch = DockMojiTouchOver;
    _key = nil;
    if (_spreads) {
        _spreads = NO;
        if (_spread) _spread(NO);
    }
    if (_row.superview != _inside) return [self settle:YES];
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ [self rest]; } completion:nil];
}

- (void)type:(NSString *)emoji from:(DockMojiKey *)key {
    if (!emoji) return;
    [_tap impactOccurred];
    if (_typed) _typed(emoji);
    if (!key || _touch == DockMojiTouchRepeats) return;
    key.transform = CGAffineTransformMakeScale(1.28, 1.28);
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ key.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)willMoveToWindow:(UIWindow *)window {
    [super willMoveToWindow:window];
    if (window) return;
    [self letGo];
    [self settle:NO];
}

#pragma mark - Holding

- (void)waitFor:(NSTimeInterval)time {
    [_timer invalidate];
    __weak DockMojiBar *bar = self;
    _timer = [NSTimer timerWithTimeInterval:time repeats:NO block:^(NSTimer *timer) { [bar held]; }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)held {
    if (_touch != DockMojiTouchPresses || !_key) return;
    if (!_spreads) {
        BOOL swipes = _swipes && NSProcessInfo.processInfo.systemUptime - _since < DockMojiSwipeTime;
        return swipes ? [self waitFor:DockMojiGrowTime] : [self startGrowing];
    }
    if (_settings.hold == DockMojiHoldTones) return [self openTones];
    if (_settings.hold != DockMojiHoldRepeats) return;
    _touch = DockMojiTouchRepeats;
    [self repeatAfter:0.2];
}

- (UIView *)pickerStage { return _pickerStage ?: _stage; }

- (void)openTones {
    UIView *stage = self.pickerStage;
    NSArray *tones = stage ? DockMojiTonesOf(_key.emoji) : nil;
    if (!tones) return;
    CGPoint above = [_row convertPoint:_key.center toView:stage];
    above.y -= _glyph * 0.63 * 2.6 + 8;
    _touch = DockMojiTouchPicks;
    _tones = [[DockMojiTones alloc] initWithEmojis:tones above:above within:CGRectGetWidth(stage.bounds) size:_glyph];
    [stage addSubview:_tones];
    [_tones open];
    [_tap impactOccurred];
    [_tones pointAt:[_finger locationInView:stage]];
}

- (void)repeatAfter:(NSTimeInterval)time {
    [self type:_key.emoji from:_key];
    __weak DockMojiBar *bar = self;
    [_timer invalidate];
    _timer = [NSTimer timerWithTimeInterval:time repeats:NO block:^(NSTimer *timer) {
        DockMojiBar *still = bar;
        if (still && still->_touch == DockMojiTouchRepeats) [still repeatAfter:MAX(0.06, time * 0.9)]; // faster and faster
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

#pragma mark - Another place

- (void)travelWith:(void (^)(void))change {
    UIView *stage = self.stage;
    CALayer *seen = stage.layer.presentationLayer;
    NSMutableDictionary<NSString *, DockMojiKey *> *old = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSValue *> *from = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *clear = [NSMutableDictionary dictionary]; // it may be on its way already
    for (DockMojiKey *key in _keys) {
        CALayer *layer = key.layer.presentationLayer;
        CGRect frame = seen && layer ? [seen convertRect:layer.bounds fromLayer:layer] : [stage convertRect:key.bounds fromView:key];
        old[key.emoji] = key;
        from[key.emoji] = [NSValue valueWithCGRect:frame];
        clear[key.emoji] = @(layer ? layer.opacity : key.alpha);
    }
    [UIView performWithoutAnimation:^{
        change();
        [self setNeedsLayout];
        [self layoutIfNeeded];
        for (DockMojiKey *key in self->_keys) {
            [key.layer removeAllAnimations];
            CGRect frame = from[key.emoji].CGRectValue;
            BOOL was = from[key.emoji] != nil;
            CGFloat scale = was ? CGRectGetWidth(frame) / CGRectGetWidth(key.bounds) : 0.3;
            if (was) key.center = [self->_row convertPoint:CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame)) fromView:stage];
            key.transform = CGAffineTransformMakeScale(scale, scale);
            key.alpha = clear[key.emoji].doubleValue;
            [old removeObjectForKey:key.emoji];
        }
        [old enumerateKeysAndObjectsUsingBlock:^(NSString *emoji, DockMojiKey *key, BOOL *stop) {
            CGRect frame = from[emoji].CGRectValue;
            [key.layer removeAllAnimations];
            [stage addSubview:key];
            CGFloat scale = CGRectGetWidth(frame) / CGRectGetWidth(key.bounds);
            key.transform = CGAffineTransformMakeScale(scale, scale);
            key.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
            key.alpha = clear[emoji].doubleValue;
        }];
    }];
    [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ [self rest]; } completion:nil];
    NSArray<DockMojiKey *> *gone = old.allValues; // there is no room for them anymore
    [UIView animateWithDuration:0.18 animations:^{
        for (DockMojiKey *key in gone) {
            key.transform = CGAffineTransformMakeScale(0.3, 0.3);
            key.alpha = 0;
        }
    } completion:^(BOOL finished) { [gone makeObjectsPerformSelector:@selector(removeFromSuperview)]; }];
}

@end

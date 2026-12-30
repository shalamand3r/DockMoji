#import "DockMojiTones.h"
#import "DockMojiEmoji.h"
#import "DockMojiPlate.h"

static const CGFloat DockMojiToneHeight = 54, DockMojiToneMargin = 6;

@implementation DockMojiTones {
    NSArray<NSString *> *_emojis;
    NSMutableArray<UIImageView *> *_pictures;
    DockMojiPlate *_plate;
    UIView *_light;
    CGFloat _pitch, _start;
    NSInteger _picked;
}

- (instancetype)initWithEmojis:(NSArray<NSString *> *)emojis above:(CGPoint)point within:(CGFloat)width size:(CGFloat)size {
    CGFloat pitch = MIN(size * 1.6, (width - DockMojiToneMargin * 4) / emojis.count), wide = pitch * emojis.count + DockMojiToneMargin * 2;
    CGFloat left = MAX(DockMojiToneMargin, MIN(point.x - wide / 2, width - wide - DockMojiToneMargin));
    if (!(self = [super initWithFrame:CGRectMake(left, point.y - DockMojiToneHeight, wide, DockMojiToneHeight)])) return nil;
    _emojis = emojis;
    _pitch = pitch;
    _picked = -1;
    _start = NAN;
    self.userInteractionEnabled = NO;

    _plate = [[DockMojiPlate alloc] initWithRadius:16];
    _plate.frame = self.bounds;
    [self addSubview:_plate];

    _light = [[UIView alloc] initWithFrame:CGRectMake(0, DockMojiToneMargin, pitch, DockMojiToneHeight - DockMojiToneMargin * 2)];
    _light.backgroundColor = UIColor.systemBlueColor;
    _light.layer.cornerRadius = 11;
    _light.layer.cornerCurve = kCACornerCurveContinuous;
    _light.alpha = 0;
    [self addSubview:_light];

    _pictures = [NSMutableArray array];
    [emojis enumerateObjectsUsingBlock:^(NSString *emoji, NSUInteger index, BOOL *stop) {
        UIImageView *picture = [[UIImageView alloc] initWithImage:DockMojiPicture(emoji, size * 2)];
        picture.bounds = CGRectMake(0, 0, size * 1.26, size * 1.26);
        picture.center = [self placeOf:index];
        [self addSubview:picture];
        [self->_pictures addObject:picture];
    }];
    return self;
}

- (CGPoint)placeOf:(NSUInteger)index { return CGPointMake(DockMojiToneMargin + _pitch * (index + 0.5), DockMojiToneHeight / 2); }

- (void)open {
    [_plate matchKeyboardOn:self.superview];
    self.alpha = 0;
    self.transform = CGAffineTransformTranslate(CGAffineTransformMakeScale(0.7, 0.7), 0, 24);
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.alpha = 1;
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (BOOL)pointAt:(CGPoint)point {
    if (isnan(_start)) _start = point.x;
    if (_picked < 0 && fabs(point.x - _start) < 8 && point.y > CGRectGetMaxY(self.frame)) return NO;
    NSInteger nearest = MAX(0, MIN((NSInteger)floor((point.x - CGRectGetMinX(self.frame) - DockMojiToneMargin) / _pitch), (NSInteger)_emojis.count - 1));
    if (nearest == _picked) return NO;
    BOOL first = _picked < 0;
    _picked = nearest;
    CGPoint place = CGPointMake([self placeOf:nearest].x, _light.center.y);
    if (first) _light.center = place;
    [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_light.center = place;
        self->_light.alpha = 1;
    } completion:nil];
    return YES;
}

- (NSString *)picked { return _picked >= 0 ? _emojis[_picked] : nil; }

- (void)close {
    [UIView animateWithDuration:0.15 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ self.alpha = 0; } completion:^(BOOL finished) { [self removeFromSuperview]; }];
}

@end

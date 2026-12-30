#import "DockMojiPlate.h"

@interface UIKBBackdropView : UIVisualEffectView
- (instancetype)initWithFrame:(CGRect)frame style:(NSInteger)style;
- (void)transitionToStyle:(NSInteger)style;
@end

@interface UIKBInputBackdropView : UIView
@property (nonatomic, readonly) NSInteger style;
@end

@interface UIKBRenderConfig : NSObject
@property (nonatomic, readonly) NSInteger backdropStyle;
+ (instancetype)defaultConfig;
+ (instancetype)darkConfig;
@end

static UIKBInputBackdropView *DockMojiBackdropIn(UIView *view) {
    if ([view isKindOfClass:NSClassFromString(@"UIKBInputBackdropView")]) return (UIKBInputBackdropView *)view;
    for (UIView *child in view.subviews) {
        UIKBInputBackdropView *found = DockMojiBackdropIn(child);
        if (found) return found;
    }
    return nil;
}

@implementation DockMojiPlate {
    UIVisualEffectView *_backdrop;
    UIView *_shine; // without it it would be as good as invisible on the same material
    NSInteger _style;
}

- (instancetype)initWithRadius:(CGFloat)radius {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 100, 50)])) return nil;
    self.userInteractionEnabled = NO;
    self.layer.cornerRadius = radius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    Class backdrop = NSClassFromString(@"UIKBBackdropView");
    if ([backdrop instancesRespondToSelector:@selector(initWithFrame:style:)] && [backdrop instancesRespondToSelector:@selector(transitionToStyle:)]) {
        _backdrop = [[backdrop alloc] initWithFrame:self.bounds style:self.usualStyle];
    } else _backdrop = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    _shine = [UIView new];
    for (UIView *view in @[_backdrop, _shine]) {
        view.frame = self.bounds;
        view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:view];
    }
    return self;
}

- (void)setAlpha:(CGFloat)alpha { _backdrop.alpha = _shine.alpha = alpha; }

- (NSInteger)usualStyle {
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    Class config = NSClassFromString(@"UIKBRenderConfig");
    if (![config respondsToSelector:@selector(defaultConfig)] || ![config respondsToSelector:@selector(darkConfig)]) return dark ? 2030 : 2020;
    UIKBRenderConfig *look = dark ? [config darkConfig] : [config defaultConfig];
    return look.backdropStyle;
}

- (void)matchKeyboardOn:(UIView *)stage {
    UIKBInputBackdropView *keyboard = DockMojiBackdropIn(stage);
    NSInteger style = [keyboard respondsToSelector:@selector(style)] ? keyboard.style : 0;
    if (!style) style = self.usualStyle;
    BOOL dark = style == 2030;
    _shine.backgroundColor = [UIColor colorWithWhite:1 alpha:dark ? 0.18 : 0.5];
    if (style == _style || ![_backdrop respondsToSelector:@selector(transitionToStyle:)]) return;
    _style = style;
    [(UIKBBackdropView *)_backdrop transitionToStyle:style];
}

@end

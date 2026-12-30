#import <UIKit/UIKit.h>

@interface DockMojiTones : UIView
- (instancetype)initWithEmojis:(NSArray<NSString *> *)emojis above:(CGPoint)point within:(CGFloat)width size:(CGFloat)size;
- (void)open;
- (BOOL)pointAt:(CGPoint)point; // in its superview yes if that is another one than before
- (NSString *)picked;           // nil if there is none under the finger
- (void)close;
@end

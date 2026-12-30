#import <UIKit/UIKit.h>
#import "DockMojiSettings.h"

typedef NS_ENUM(NSInteger, DockMojiEdge) {
    DockMojiEdgeBottom, // one next to the other
    DockMojiEdgeLeft,   // smaller and one below the other
    DockMojiEdgeRight,
};

@interface DockMojiBar : UIView
@property (nonatomic) DockMojiEdge edge; // they grow away from it
@property (nonatomic) CGFloat headroom; // above the grown dock when there are keys right below the bar 0 if it has enough around it anyway
@property (nonatomic, copy) void (^typed)(NSString *emoji);
@property (nonatomic, copy) void (^passed)(BOOL up); // swiped up or down to see what is below the bar
@property (nonatomic, copy) void (^spread)(BOOL spreads); // the dock needs the place next to the bar or gives it back
@property (nonatomic, weak) UIView *stage;       // what grows out of the bar is drawn in here
@property (nonatomic, weak) UIView *pickerStage; // the same for the skin tones if they need more room above
@property (nonatomic) DockMojiSettings *settings;
- (void)travelWith:(void (^)(void))change; // every emoji goes from where it is to where it is after the change
- (void)refresh; // gets the emojis again only while nobody looks or they would jump around
@end

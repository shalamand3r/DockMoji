#import <UIKit/UIKit.h>

NSArray<NSString *> *DockMojiRecents(void);                   // the ones ios says are used the most
NSArray<NSString *> *DockMojiSplit(NSString *text);           // every emoji in a text once
NSArray<NSString *> *DockMojiTonesOf(NSString *emoji);        // without a tone first nil if it has none
UIImage *DockMojiPicture(NSString *emoji, CGFloat size);      // drawn larger so it can grow
void DockMojiType(NSString *emoji);                           // like a key that was pressed
BOOL DockMojiCanType(void);                                   // passwords take no emojis

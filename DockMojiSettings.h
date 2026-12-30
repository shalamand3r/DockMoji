#import <Foundation/Foundation.h>

#define DOCKMOJI_SETTINGS @"com.shalamand3r.dockmoji"
#define DOCKMOJI_CHANGED DOCKMOJI_SETTINGS @".changed" // settings tells every app

typedef NS_ENUM(NSInteger, DockMojiPlace) {
    DockMojiPlaceBottom,      // between the globe and the microphone
    DockMojiPlaceSuggestions, // on top of the suggestions
};

typedef NS_ENUM(NSInteger, DockMojiSource) {
    DockMojiSourceRecents,
    DockMojiSourceFavorites,
};

typedef NS_ENUM(NSInteger, DockMojiHold) {
    DockMojiHoldRepeats,
    DockMojiHoldTones,
    DockMojiHoldNothing,
};

@interface DockMojiSettings : NSObject
@property (nonatomic, readonly) BOOL enabled, haptics, wordsWhileTyping, hidesButtons;
@property (nonatomic, readonly) DockMojiPlace place;
@property (nonatomic, readonly) DockMojiSource source;
@property (nonatomic, readonly) DockMojiHold hold;
@property (nonatomic, readonly) NSString *favorites;

- (instancetype)initWithValues:(NSDictionary *)values;
+ (DockMojiSettings *)saved; // read again every time and equal if nothing changed
@end

#import "DockMojiSettings.h"

@implementation DockMojiSettings {
    NSDictionary *_values;
}

static NSInteger DockMojiChoice(NSDictionary *values, NSString *key, NSInteger last) {
    id value = values[key];
    NSInteger choice = [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
    return choice >= 0 && choice <= last ? choice : 0;
}

static BOOL DockMojiSwitch(NSDictionary *values, NSString *key, BOOL fallback) {
    id value = values[key];
    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : fallback;
}

- (instancetype)initWithValues:(NSDictionary *)values {
    if (!(self = [super init])) return nil;
    _values = [values copy] ?: @{};
    _enabled = DockMojiSwitch(_values, @"enabled", YES);
    _haptics = DockMojiSwitch(_values, @"haptics", YES);
    _wordsWhileTyping = DockMojiSwitch(_values, @"wordsWhileTyping", YES);
    _hidesButtons = DockMojiSwitch(_values, @"hidesButtons", NO);
    _place = DockMojiChoice(_values, @"place", DockMojiPlaceSuggestions);
    _source = DockMojiChoice(_values, @"source", DockMojiSourceFavorites);
    _hold = DockMojiChoice(_values, @"hold", DockMojiHoldNothing);
    id favorites = _values[@"favorites"];
    _favorites = [favorites isKindOfClass:NSString.class] ? favorites : @"";
    return self;
}

+ (NSDictionary *)savedValues {
#if TARGET_OS_SIMULATOR
    return [NSDictionary dictionaryWithContentsOfFile:NSProcessInfo.processInfo.environment[@"DOCKMOJI_SETTINGS"] ?: @""];
#else
    CFStringRef domain = (__bridge CFStringRef)DOCKMOJI_SETTINGS;
    CFPreferencesAppSynchronize(domain);
    NSDictionary *values = CFBridgingRelease(CFPreferencesCopyMultiple(NULL, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    if (values.count) return values;
    for (NSString *root in @[@"/var/jb/var/mobile/Library/Preferences", @"/var/mobile/Library/Preferences"]) {
        values = [NSDictionary dictionaryWithContentsOfFile:[root stringByAppendingPathComponent:DOCKMOJI_SETTINGS @".plist"]];
        if (values) return values;
    }
    return nil;
#endif
}

+ (DockMojiSettings *)saved { return [[self alloc] initWithValues:self.savedValues]; }

- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:DockMojiSettings.class] && [((DockMojiSettings *)other)->_values isEqualToDictionary:_values];
}

- (NSUInteger)hash { return _values.hash; }

@end

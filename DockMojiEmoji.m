#import "DockMojiEmoji.h"
#import <objc/message.h>

@interface UIKeyboardEmoji : NSObject
+ (instancetype)emojiWithString:(NSString *)string withVariantMask:(NSUInteger)mask;
- (NSString *)emojiString;
@end

@interface UIKeyboardEmojiPreferences : NSObject
+ (instancetype)sharedInstance;
- (void)readEmojiDefaults;
- (NSArray<UIKeyboardEmoji *> *)recents;
- (void)emojiUsed:(UIKeyboardEmoji *)emoji;
@end

@interface UIKeyboardTaskQueue : NSObject
- (void)addTask:(void (^)(id context))task;
@end

@interface UIKeyboardImpl : UIView
@property (nonatomic, readonly) UIKeyboardTaskQueue *taskQueue;
@property (nonatomic, readonly) id inputDelegate;
+ (instancetype)activeInstance;
- (void)addInputString:(NSString *)string withFlags:(NSUInteger)flags;
- (void)handleKeyWithString:(NSString *)string forKeyEvent:(id)event executionContext:(id)context;
@end

@interface NSObject (DockMojiField)
- (BOOL)requiresKeyEvents;
- (id<UITextInputTraits>)textInputTraits;
@end

static NSString *const DockMojiFirst = @"😂❤️😍🤣😊🙏💕😭😘👍😅👏😁🔥💔💖💙😢🤔😆🙄💪😉👌🤗💜😔😎😇🌹🤦🎉💞✌️✨🤷😱😌🌸🙌";

static const NSUInteger DockMojiFlags = 0xa; // what the emoji keyboard sends

static BOOL DockMojiIsEmoji(NSString *piece) { // © and 1 are only emojis with the invisible mark behind them
    static NSRegularExpression *emoji;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ emoji = [NSRegularExpression regularExpressionWithPattern:@"^(?:\\p{Emoji_Presentation}|[\\p{Emoji}&&[\\u2600-\\U0010FFFF]]|\\p{Emoji}\\uFE0F)(?!\\uFE0E)" options:0 error:nil]; });
    return [emoji firstMatchInString:piece options:0 range:NSMakeRange(0, piece.length)] != nil;
}

NSArray<NSString *> *DockMojiSplit(NSString *text) {
    NSMutableOrderedSet *emojis = [NSMutableOrderedSet orderedSet];
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *piece, NSRange range, NSRange enclosing, BOOL *stop) {
        if (piece.length && DockMojiIsEmoji(piece)) [emojis addObject:piece];
    }];
    return emojis.array;
}

NSArray<NSString *> *DockMojiRecents(void) {
    NSMutableOrderedSet *emojis = [NSMutableOrderedSet orderedSet];
    Class preferences = NSClassFromString(@"UIKeyboardEmojiPreferences");
    if ([preferences respondsToSelector:@selector(sharedInstance)]) {
        UIKeyboardEmojiPreferences *shared = [preferences sharedInstance];
        if ([shared respondsToSelector:@selector(readEmojiDefaults)]) [shared readEmojiDefaults];
        if ([shared respondsToSelector:@selector(recents)]) for (UIKeyboardEmoji *emoji in [shared recents]) {
            NSString *string = [emoji respondsToSelector:@selector(emojiString)] ? emoji.emojiString : nil;
            if (string.length) [emojis addObject:string]; // stickers have none
        }
    }
    [emojis addObjectsFromArray:DockMojiSplit(DockMojiFirst)];
    return [emojis.array subarrayWithRange:NSMakeRange(0, MIN(emojis.count, 40u))];
}

NSArray<NSString *> *DockMojiTonesOf(NSString *emoji) {
    Class tokenClass = NSClassFromString(@"EMFEmojiToken");
    SEL make = NSSelectorFromString(@"emojiTokenWithString:localeData:"), variants = NSSelectorFromString(@"_skinToneVariantStrings"), plain = NSSelectorFromString(@"copyWithoutModifiers");
    if (![tokenClass respondsToSelector:make]) return nil;
    id token = ((id (*)(id, SEL, id, id))objc_msgSend)(tokenClass, make, emoji, nil);
    if (![token respondsToSelector:variants] || ![token respondsToSelector:plain]) return nil;
    NSArray<NSString *> *tones = ((id (*)(id, SEL))objc_msgSend)(token, variants);
    if (![tones isKindOfClass:NSArray.class] || (tones.count != 5 && tones.count != 6)) return nil; // two people have 25
    NSMutableOrderedSet *all = [NSMutableOrderedSet orderedSet];
    id base = CFBridgingRelease(((void *(*)(id, SEL))objc_msgSend)(token, plain)); // copy… hands it over
    NSString *string = [base valueForKey:@"string"];
    if (string.length) [all addObject:string];
    [all addObjectsFromArray:[tones subarrayWithRange:NSMakeRange(tones.count - 5, 5)]];
    return all.array;
}

UIImage *DockMojiPicture(NSString *emoji, CGFloat size) {
    static NSCache<NSString *, UIImage *> *pictures;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pictures = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%@%.0f", emoji, size];
    UIImage *picture = [pictures objectForKey:key];
    if (picture) return picture;
    NSDictionary *look = @{ NSFontAttributeName: [UIFont systemFontOfSize:size] };
    CGSize text = [emoji sizeWithAttributes:look];
    CGFloat side = ceil(size * 1.26); // of an emoji in this font
    picture = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [emoji drawAtPoint:CGPointMake((side - text.width) / 2, (side - text.height) / 2) withAttributes:look];
    }];
    [pictures setObject:picture forKey:key];
    return picture;
}

static UIKeyboardImpl *DockMojiKeyboard(void) {
    Class keyboard = NSClassFromString(@"UIKeyboardImpl");
    return [keyboard respondsToSelector:@selector(activeInstance)] ? [keyboard activeInstance] : nil;
}

BOOL DockMojiCanType(void) {
    UIKeyboardImpl *keyboard = DockMojiKeyboard();
    id field = [keyboard respondsToSelector:@selector(inputDelegate)] ? keyboard.inputDelegate : nil;
    if ([field respondsToSelector:@selector(textInputTraits)]) field = [field textInputTraits]; // of a web page
    return ![field respondsToSelector:@selector(isSecureTextEntry)] || ![field isSecureTextEntry];
}

void DockMojiType(NSString *emoji) {
    UIKeyboardImpl *keyboard = DockMojiKeyboard();
    id field = [keyboard respondsToSelector:@selector(inputDelegate)] ? keyboard.inputDelegate : nil;
    if ([field respondsToSelector:@selector(requiresKeyEvents)] && [field requiresKeyEvents] && [keyboard respondsToSelector:@selector(taskQueue)] && [keyboard respondsToSelector:@selector(handleKeyWithString:forKeyEvent:executionContext:)]) {
        [keyboard.taskQueue addTask:^(id context) { [keyboard handleKeyWithString:emoji forKeyEvent:nil executionContext:context]; }]; // web pages only listen to keys
    } else if ([keyboard respondsToSelector:@selector(addInputString:withFlags:)]) [keyboard addInputString:emoji withFlags:DockMojiFlags];
    else return;
    Class emojiClass = NSClassFromString(@"UIKeyboardEmoji"), preferences = NSClassFromString(@"UIKeyboardEmojiPreferences");
    if (![emojiClass respondsToSelector:@selector(emojiWithString:withVariantMask:)] || ![preferences instancesRespondToSelector:@selector(emojiUsed:)]) return;
    [[preferences sharedInstance] emojiUsed:[emojiClass emojiWithString:emoji withVariantMask:0]];
}

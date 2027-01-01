#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import "DockMojiBar.h"
#import "DockMojiEmoji.h"

%config(generator=internal)

@interface UIKeyboardDockItem : NSObject
@property (nonatomic, readonly) UIView *view;
@end

@interface UIKeyboardDockView : UIView
@property (nonatomic) UIKeyboardDockItem *leftDockItem, *rightDockItem, *centerDockItem;
@end

@interface TIKeyboardCandidate : NSObject
@property (nonatomic, readonly) NSString *input, *candidate;
@end

@interface TIAutocorrectionList : NSObject
@property (nonatomic, readonly) TIKeyboardCandidate *autocorrection;
@property (nonatomic, readonly) BOOL containsAutofillCandidates, containsProactiveTriggers;
@end

@interface TUIPredictionView : UIView
- (void)dockMojiSwiped:(UISwipeGestureRecognizer *)swipe;
@end

static DockMojiSettings *DockMojiNow;
static NSHashTable<UIView *> *DockMojiPlaces; // the docks and suggestions there are
static const void *DockMojiBarKey = &DockMojiBarKey, *DockMojiSwipeKey = &DockMojiSwipeKey;
static BOOL DockMojiShowsWords, DockMojiNeedsWords; // instead of emojis because of a swipe or for the word that is being typed

static DockMojiBar *DockMojiBarIn(UIView *place) { return objc_getAssociatedObject(place, DockMojiBarKey); }

static UIView *DockMojiStageFor(UIView *place) {
    for (UIView *view = place.superview; view; view = view.superview) if ([NSStringFromClass(view.class) isEqualToString:@"UIInputSetHostView"]) return view;
    return place.superview;
}

static DockMojiBar *DockMojiPutBarIn(UIView *place, CGRect frame) {
    DockMojiBar *bar = DockMojiBarIn(place);
    if (!bar) {
        bar = [[DockMojiBar alloc] initWithFrame:frame];
        bar.typed = ^(NSString *emoji) { DockMojiType(emoji); };
        objc_setAssociatedObject(place, DockMojiBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (bar.superview != place) [place addSubview:bar];
    bar.stage = DockMojiStageFor(place);
    bar.settings = DockMojiNow;
    bar.frame = frame;
    bar.hidden = NO;
    return bar;
}

static DockMojiEdge DockMojiFreeEdge(UIView *view) {
    UIEdgeInsets safe = view.window.safeAreaInsets;
    if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad || MIN(safe.left, safe.right) < 30) return DockMojiEdgeBottom;
    switch (view.window.windowScene.interfaceOrientation) {
        case UIInterfaceOrientationLandscapeRight: return DockMojiEdgeRight; // the notch is on the left
        case UIInterfaceOrientationLandscapeLeft: return DockMojiEdgeLeft;
        default: return DockMojiEdgeBottom;
    }
}

static BOOL DockMojiHasRoomBelow(UIView *view) {
    if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad || view.window.safeAreaInsets.bottom < 1) return NO;
    return CGRectGetWidth(view.bounds) <= CGRectGetWidth(UIScreen.mainScreen.fixedCoordinateSpace.bounds) + 1; // it is wider in landscape
}

static BOOL DockMojiHasSuggestions(UIView *dock) { // number keyboards and the address bar in safari have none
    for (UIView *place in DockMojiPlaces) {
        if (![NSStringFromClass(place.class) isEqualToString:@"TUIPredictionView"] || !place.window || place.window != dock.window) continue;
        UIView *view = place;
        while (view && !view.hidden) view = view.superview;
        if (!view) return YES;
    }
    return NO;
}

static void DockMojiSuggestionsChange(UIView *words) {
    [DockMojiPlaces addObject:words];
    if (DockMojiNow.place == DockMojiPlaceSuggestions) for (UIView *place in DockMojiPlaces) if (place != words) [place setNeedsLayout];
}

#pragma mark - At the bottom

static void DockMojiShowItem(UIView *item, BOOL shows) {
    if (!item || item.userInteractionEnabled == shows) return;
    item.alpha = shows ? 1 : 0;
    item.userInteractionEnabled = shows;
}

static const CGFloat DockMojiLift = 6;

static void DockMojiPushItems(UIKeyboardDockView *dock, DockMojiEdge edge, BOOL away) {
    UIView *left = dock.leftDockItem.view, *right = dock.rightDockItem.view;
    CGFloat width = CGRectGetWidth(dock.bounds);
    void (^move)(void) = ^{
        for (UIView *item in @[left ?: NSNull.null, right ?: NSNull.null]) {
            if (![item isKindOfClass:UIView.class]) continue;
            CGFloat half = CGRectGetWidth(item.bounds) / 2 + 8, x = item.center.x;
            BOOL isLeft = x < width / 2;
            if (edge == DockMojiEdgeBottom) item.transform = CGAffineTransformMakeTranslation(!away ? 0 : isLeft ? -x - half : width - x + half, -DockMojiLift);
            else item.transform = CGAffineTransformMakeTranslation(0, away && isLeft == (edge == DockMojiEdgeLeft) ? CGRectGetHeight(dock.bounds) - item.center.y + CGRectGetHeight(item.bounds) / 2 : 0);
        }
    };
    [UIView animateWithDuration:away ? 0.28 : 0.45 delay:0 usingSpringWithDamping:away ? 1 : 0.72 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:move completion:nil];
}

static void DockMojiLayoutDockView(UIKeyboardDockView *dock) {
    [DockMojiPlaces addObject:dock];
    UIView *left = dock.leftDockItem.view, *right = dock.rightDockItem.view, *center = dock.centerDockItem.view;
    BOOL shows = DockMojiNow.enabled && DockMojiCanType() && (DockMojiNow.place == DockMojiPlaceBottom || !DockMojiHasSuggestions(dock)) && (DockMojiHasRoomBelow(dock) || DockMojiFreeEdge(dock) != DockMojiEdgeBottom);
    DockMojiEdge edge = DockMojiFreeEdge(dock);
    BOOL hides = shows && DockMojiNow.hidesButtons && DockMojiNow.place == DockMojiPlaceBottom; // there is no switch for it with the suggestions
    DockMojiShowItem(left, !hides);
    DockMojiShowItem(right, !hides);

    BOOL dictates = center && !center.hidden && center.superview == dock;
    if (!shows || dictates || !dock.window) { DockMojiBarIn(dock).hidden = YES; return; }

    __weak UIKeyboardDockView *place = dock;
    CGFloat width = CGRectGetWidth(dock.bounds);
    if (edge != DockMojiEdgeBottom) {
        CGFloat middle = edge == DockMojiEdgeLeft ? 42 : width - 42, bottom = CGRectGetHeight(dock.bounds) - 20;
        for (UIView *item in @[left ?: NSNull.null, right ?: NSNull.null]) {
            if (![item isKindOfClass:UIView.class] || item.superview != dock || item.hidden || CGRectIsEmpty(item.frame)) continue;
            if ((CGRectGetMidX(item.frame) < width / 2) != (edge == DockMojiEdgeLeft)) continue;
            middle = CGRectGetMidX(item.frame);
            if (!hides) bottom = CGRectGetMinY(item.frame) + 6;
        }
        if (bottom < 80) { DockMojiBarIn(dock).hidden = YES; return; }
        DockMojiBar *bar = DockMojiPutBarIn(dock, CGRectMake(middle - 32, 4, 64, bottom - 4));
        bar.edge = edge;
        bar.spread = ^(BOOL spreads) { if (place) DockMojiPushItems(place, edge, spreads); };
        return;
    }

    CGFloat start = 12, end = width - 12, middle = 0;
    for (UIView *item in @[left ?: NSNull.null, right ?: NSNull.null]) {
        if (![item isKindOfClass:UIView.class] || item.superview != dock || CGRectIsEmpty(item.frame)) continue;
        middle = CGRectGetMinY(item.frame) + 28; // of the globe
        if (item.hidden || hides) continue;
        if (CGRectGetMidX(item.frame) < width / 2) start = MAX(start, CGRectGetMaxX(item.frame) - 6);
        else end = MIN(end, CGRectGetMinX(item.frame) + 6);
    }
    if (!middle || end - start < 120) { DockMojiBarIn(dock).hidden = YES; return; }
    DockMojiBar *bar = DockMojiPutBarIn(dock, CGRectMake(start, middle - 22 - DockMojiLift, end - start, 44));
    bar.edge = edge;
    bar.spread = ^(BOOL spreads) { if (place) DockMojiPushItems(place, edge, spreads); };
}

%group Bottom

%hook UIKeyboardDockView

- (void)layoutSubviews {
    UIView *left = ((UIKeyboardDockView *)self).leftDockItem.view, *right = ((UIKeyboardDockView *)self).rightDockItem.view;
    CGAffineTransform leftPush = left ? left.transform : CGAffineTransformIdentity, rightPush = right ? right.transform : CGAffineTransformIdentity;
    left.transform = right.transform = CGAffineTransformIdentity;
    %orig;
    [UIView performWithoutAnimation:^{ DockMojiLayoutDockView((UIKeyboardDockView *)self); [DockMojiBarIn((UIView *)self) layoutIfNeeded]; }];
    DockMojiBar *bar = DockMojiBarIn((UIView *)self);
    if (!bar || bar.hidden) return;
    BOOL below = bar.edge == DockMojiEdgeBottom;
    left.transform = below ? CGAffineTransformMakeTranslation(leftPush.tx, -DockMojiLift) : CGAffineTransformMakeTranslation(0, MAX(0, leftPush.ty));
    right.transform = below ? CGAffineTransformMakeTranslation(rightPush.tx, -DockMojiLift) : CGAffineTransformMakeTranslation(0, MAX(0, rightPush.ty));
}

%end

%hook UISystemKeyboardDockController

- (void)updateDockItemsVisibility { // dictation starts or ends
    %orig;
    [((UIViewController *)self).viewIfLoaded setNeedsLayout];
}

%end

%end

#pragma mark - On top of the suggestions

static const NSTimeInterval DockMojiSwapTime = 0.28, DockMojiPause = 0.4, DockMojiOpening = 0.7;
static CFTimeInterval DockMojiOpened;
static BOOL DockMojiGoesUp; // like the finger
static BOOL DockMojiWaits; // for a pause in typing before the emojis come back

static void DockMojiSwap(UIView *view, BOOL comes, float from, CFTimeInterval begin) {
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @(from);
    fade.toValue = comes ? @1 : @0;
    CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    slide.additive = YES;
    CGFloat way = DockMojiGoesUp ? -14 : 14;
    slide.fromValue = @((comes ? -way : way) * (1 - from));
    slide.toValue = comes ? @0 : @(way);
    for (CABasicAnimation *part in @[fade, slide]) {
        if (part == slide && UIAccessibilityIsReduceMotionEnabled()) continue;
        part.duration = DockMojiSwapTime;
        part.beginTime = begin;
        part.fillMode = kCAFillModeBackwards;
        part.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.3 :0.1 :0.2 :1];
        [view.layer addAnimation:part forKey:part == fade ? @"dockMojiFade" : @"dockMojiSlide"];
    }
}

static void DockMojiLayoutSuggestions(TUIPredictionView *words) {
    [DockMojiPlaces addObject:words];
    BOOL uses = words.window && DockMojiNow.enabled && DockMojiCanType() && (DockMojiNow.place == DockMojiPlaceSuggestions || (!DockMojiHasRoomBelow(words) && DockMojiFreeEdge(words) == DockMojiEdgeBottom)), shows = uses && !DockMojiShowsWords && !DockMojiNeedsWords;
    NSArray<UISwipeGestureRecognizer *> *swipes = objc_getAssociatedObject(words, DockMojiSwipeKey);
    if (uses && !swipes) {
        swipes = @[[UISwipeGestureRecognizer new], [UISwipeGestureRecognizer new]];
        swipes[0].direction = UISwipeGestureRecognizerDirectionDown;
        swipes[1].direction = UISwipeGestureRecognizerDirectionUp;
        for (UISwipeGestureRecognizer *swipe in swipes) {
            [swipe addTarget:words action:@selector(dockMojiSwiped:)];
            [words addGestureRecognizer:swipe];
        }
        objc_setAssociatedObject(words, DockMojiSwipeKey, swipes, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UISwipeGestureRecognizer *swipe in swipes) swipe.enabled = uses && !shows;
    DockMojiBar *bar = DockMojiBarIn(words);
    BOOL changes = bar && bar.userInteractionEnabled != shows;
    if (uses) {
        [UIView performWithoutAnimation:^{
            DockMojiBar *put = DockMojiPutBarIn(words, CGRectInset(words.bounds, 6, 0));
            put.edge = DockMojiEdgeBottom;
            put.headroom = CGRectGetHeight(words.bounds) > 41 ? 6 : 4.4; // as much as there is below it which is less in landscape
            [words bringSubviewToFront:put];
            [put layoutIfNeeded];
        }];
        bar = DockMojiBarIn(words);
        __weak TUIPredictionView *place = words;
        bar.passed = ^(BOOL up) {
            DockMojiShowsWords = YES;
            DockMojiGoesUp = up;
            DockMojiOpened = 0; // a swipe always gets its animation
            [place setNeedsLayout];
        };
    } else bar.hidden = YES;
    bar.userInteractionEnabled = shows;

    CAAnimation *running = changes ? nil : [bar.layer animationForKey:@"dockMojiFade"];
    BOOL swaps = changes ? uses && CACurrentMediaTime() - DockMojiOpened > DockMojiOpening : running != nil; // while it opens everything is just there
    for (UIView *view in words.subviews) {
        BOOL comes = (view == bar) == shows;
        CALayer *seen = view.layer.presentationLayer;
        float from = changes && seen && [view.layer animationForKey:@"dockMojiFade"] ? seen.opacity : comes ? 0 : 1;
        [UIView performWithoutAnimation:^{ view.alpha = comes ? 1 : 0; }];
        if (swaps && (changes || ![view.layer animationForKey:@"dockMojiFade"])) DockMojiSwap(view, comes, from, running.beginTime);
    }
}

static BOOL DockMojiListNeedsWords(TIAutocorrectionList *list) {
    if ([list respondsToSelector:@selector(containsAutofillCandidates)] && list.containsAutofillCandidates) return YES;
    if ([list respondsToSelector:@selector(containsProactiveTriggers)] && list.containsProactiveTriggers) return YES;
    TIKeyboardCandidate *typed = [list respondsToSelector:@selector(autocorrection)] ? list.autocorrection : nil;
    if (![typed respondsToSelector:@selector(input)] || ![typed respondsToSelector:@selector(candidate)]) return NO;
    if (!typed.input.length || DockMojiSplit(typed.input).count) return NO; // an emoji counts as a word too
    return DockMojiNow.wordsWhileTyping || ![typed.input isEqualToString:typed.candidate];
}

%group Suggestions

%hook TUIPredictionView

- (void)layoutSubviews {
    %orig;
    DockMojiLayoutSuggestions((TUIPredictionView *)self);
}

- (void)didMoveToWindow {
    %orig;
    DockMojiSuggestionsChange((UIView *)self);
}

- (void)setHidden:(BOOL)hidden {
    BOOL changes = ((UIView *)self).hidden != hidden;
    %orig;
    if (changes) DockMojiSuggestionsChange((UIView *)self);
}

- (void)_didRecognizeTapGesture:(UIGestureRecognizer *)tap {
    DockMojiBar *bar = DockMojiBarIn((UIView *)self);
    if (bar && !bar.hidden && bar.userInteractionEnabled) return; // it would type the word behind the emoji
    %orig;
}

- (void)setAutocorrectionList:(TIAutocorrectionList *)list animated:(BOOL)animated {
    DockMojiBar *bar = DockMojiBarIn((UIView *)self);
    BOOL covers = bar && !bar.hidden && (bar.userInteractionEnabled || [bar.layer animationForKey:@"dockMojiFade"]);
    %orig(list, animated && !covers); // its own animation would get mixed up with the swap
    if (DockMojiListNeedsWords(list)) {
        DockMojiWaits = NO;
        if (DockMojiNeedsWords) return;
        DockMojiNeedsWords = YES;
        DockMojiGoesUp = NO;
        [(UIView *)self setNeedsLayout];
        return;
    }
    if (!DockMojiNeedsWords || DockMojiWaits) return;
    DockMojiWaits = YES;
    static NSUInteger pauses;
    NSUInteger pause = ++pauses;
    __weak UIView *place = (UIView *)self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, DockMojiPause * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (!DockMojiWaits || pause != pauses) return;
        DockMojiWaits = DockMojiNeedsWords = DockMojiGoesUp = NO;
        [place setNeedsLayout];
    });
}

%new
- (void)dockMojiSwiped:(UISwipeGestureRecognizer *)swipe {
    DockMojiShowsWords = DockMojiNeedsWords = DockMojiWaits = NO;
    DockMojiGoesUp = swipe.direction == UISwipeGestureRecognizerDirectionUp;
    DockMojiOpened = 0;
    [(UIView *)self setNeedsLayout];
}

%end

%end

#pragma mark -

static void DockMojiKeyboardComes(void) {
    DockMojiSettings *saved = DockMojiSettings.saved;
    if (![saved isEqual:DockMojiNow]) DockMojiNow = saved;
    for (UIView *place in DockMojiPlaces.allObjects) {
        [DockMojiBarIn(place) refresh];
        [place setNeedsLayout];
    }
}

static void DockMojiReload(void) {
    if (![DockMojiSettings.saved isEqual:DockMojiNow]) DockMojiKeyboardComes();
}

static void DockMojiSettingsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    DockMojiReload();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ DockMojiReload(); }); // the very first time ios saves the file and takes its time
}

%ctor {
    if (![NSBundle.mainBundle.bundlePath hasSuffix:@".app"] && ![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    DockMojiPlaces = [NSHashTable weakObjectsHashTable];
    DockMojiNow = DockMojiSettings.saved;
    [NSNotificationCenter.defaultCenter addObserverForName:UIKeyboardWillShowNotification object:nil queue:nil usingBlock:^(NSNotification *notification) {
        DockMojiOpened = CACurrentMediaTime();
        DockMojiKeyboardComes();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:@"UIApplicationDidChangeStatusBarOrientationNotification" object:nil queue:nil usingBlock:^(NSNotification *notification) {
        for (UIView *place in DockMojiPlaces.allObjects) [place setNeedsLayout];
    }];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, DockMojiSettingsChanged, (__bridge CFStringRef)DOCKMOJI_CHANGED, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    dlopen("/System/Library/PrivateFrameworks/TextInputUI.framework/TextInputUI", RTLD_LAZY); // ios 17 only loads it later
    if (NSClassFromString(@"UIKeyboardDockView")) %init(Bottom);
    if (NSClassFromString(@"TUIPredictionView")) %init(Suggestions);
}

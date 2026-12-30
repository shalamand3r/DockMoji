#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
#import <UIKit/UIKit.h>
#import "../DockMojiSettings.h"
#import "DockMojiPreview.h"
#import "GitHubRow.h"

static const CGFloat DockMojiHeaderHeight = 182;

@interface PSListController (DockMojiScrolling)
- (void)scrollViewDidScroll:(UIScrollView *)scrollView;
@end

@interface PSListController (DockMojiRows)
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath;
@end

@interface DockMojiPreviewCell : PSTableCell
@end

@implementation DockMojiPreviewCell
- (void)setBackgroundColor:(UIColor *)color { [super setBackgroundColor:UIColor.clearColor]; }
@end

@interface DockMojiRootListController : PSListController
@end

static UIColor *DockMojiAccentColor(void) {
    return [UIColor colorWithRed:235 / 255.0 green:169 / 255.0 blue:255 / 255.0 alpha:1]; // #eba9ff
}

static UIImage *DockMojiRowSymbol(NSString *name) {
    UIImageSymbolConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium];
    UIImage *symbol = name.length ? [UIImage systemImageNamed:name withConfiguration:configuration] : nil;
    if (!symbol) return nil;
    CGSize box = CGSizeMake(29, 29), size = symbol.size;
    CGFloat scale = MIN(1, MIN(box.width / size.width, box.height / size.height));
    size = CGSizeMake(size.width * scale, size.height * scale);
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:box] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [symbol drawInRect:CGRectMake((box.width - size.width) / 2, (box.height - size.height) / 2, size.width, size.height)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static void DockMojiSaveNow(void) {
    CFStringRef domain = (__bridge CFStringRef)DOCKMOJI_SETTINGS;
    CFPreferencesAppSynchronize(domain);
    NSDictionary *values = CFBridgingRelease(CFPreferencesCopyMultiple(NULL, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    for (NSString *home in @[@"/var/jb/var/mobile", NSHomeDirectory()]) {
        NSString *file = [home stringByAppendingPathComponent:@"Library/Preferences/" DOCKMOJI_SETTINGS @".plist"];
        if (values.count && [NSFileManager.defaultManager fileExistsAtPath:file]) [values writeToFile:file atomically:YES];
    }
}

@implementation DockMojiRootListController {
    NSArray *_all;             // also the rows that are hidden right now
    UIImageView *_icon;
    UILabel *_title;           // the big one on the page
    UILabel *_navigationTitle; // and the one that takes over in the navigation bar
    DockMojiPreview *_preview;
}

+ (NSUserDefaults *)settings { return [[NSUserDefaults alloc] initWithSuiteName:DOCKMOJI_SETTINGS]; }

- (NSArray *)specifiers {
    if (!_specifiers) {
        _all = [self loadSpecifiersFromPlistName:@"Root" target:self];
        for (PSSpecifier *row in _all) {
            UIImage *symbol = DockMojiRowSymbol([row propertyForKey:@"symbol"]);
            if (symbol) [row setProperty:symbol forKey:@"iconImage"];
        }
        _specifiers = [[self rowsThatMatter] mutableCopy];
    }
    return _specifiers;
}

#pragma mark - Rows that depend on others

+ (BOOL)hasRoomBelow {
    if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) return NO;
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in scene.windows) if (window.safeAreaInsets.bottom >= 1) return YES;
    }
    return NO;
}

- (BOOL)isOnSuggestions { return !DockMojiRootListController.hasRoomBelow || [DockMojiRootListController.settings integerForKey:@"place"] == DockMojiPlaceSuggestions; }

- (NSArray *)rowsThatMatter {
    BOOL room = DockMojiRootListController.hasRoomBelow, top = self.isOnSuggestions;
    NSInteger source = [DockMojiRootListController.settings integerForKey:@"source"];
    NSDictionary *shows = @{@"place": @(room), @"wordsWhileTyping": @(top), @"hidesButtons": @(!top), @"favorites": @(source != DockMojiSourceRecents)};
    NSDictionary *notes = @{
        @"placeGroup": top ? @"Words While Typing only shows the emojis between words. While you type one, you get suggestions and corrections. Swipe down to switch yourself." : @"Between the globe and the microphone. In landscape, it is a small Dock next to the keys, on the side without the notch or Dynamic Island.",
        @"sourceGroup": source == DockMojiSourceFavorites ? @"Only the emojis you type here, in the same order." : @"The same ones as on the emoji keyboard, in the same order.",
        @"detailsGroup": top ? @"" : @"Hiding the globe and the microphone makes room for more emojis.",
    };
    NSMutableArray *rows = [NSMutableArray array];
    for (PSSpecifier *row in _all) {
        NSString *name = [row propertyForKey:@"id"];
        if (notes[name]) [row setProperty:notes[name] forKey:@"footerText"];
        if (!room && [name isEqual:@"placeGroup"]) row.name = @"Suggestions";
        if (!shows[name] || [shows[name] boolValue]) [rows addObject:row];
    }
    return rows;
}

- (void)refreshRows {
    NSArray *before = [_specifiers copy], *after = [self rowsThatMatter];
    if ([before isEqualToArray:after]) return;
    for (PSSpecifier *row in before) if (![after containsObject:row]) [self removeSpecifier:row animated:YES];
    [after enumerateObjectsUsingBlock:^(PSSpecifier *row, NSUInteger index, BOOL *stop) {
        if (index && ![before containsObject:row]) [self insertSpecifier:row afterSpecifier:after[index - 1] animated:YES];
    }];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setUpHeader];
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag; // it saves the favorites too
    _preview = [[DockMojiPreview alloc] initWithFrame:CGRectMake(0, 0, 320, DockMojiPreview.height)];
    _preview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self refreshIcon];
    [self refreshPreview];

    _navigationTitle = [UILabel new];
    _navigationTitle.text = @"DockMoji";
    _navigationTitle.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _navigationTitle.alpha = 0;
    [_navigationTitle sizeToFit];
    UIView *place = [[UIView alloc] initWithFrame:_navigationTitle.bounds];
    [place addSubview:_navigationTitle];
    self.navigationItem.titleView = place;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [UISwitch appearanceWhenContainedInInstancesOfClasses:@[DockMojiRootListController.class]].onTintColor = DockMojiAccentColor();
    self.view.tintColor = DockMojiAccentColor();
    GitHubRowLoad(self);
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    [self refreshPreview];
    NSString *changed = [specifier propertyForKey:@"id"];
    if ([changed isEqual:@"place"] || [changed isEqual:@"source"]) {
        [self refreshRows];
        for (NSString *group in [changed isEqual:@"place"] ? @[@"placeGroup", @"detailsGroup"] : @[@"sourceGroup"]) [self reloadSpecifierID:group animated:NO];
    }
    DockMojiSaveNow();
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)DOCKMOJI_CHANGED, NULL, NULL, YES);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    PSSpecifier *row = [self specifierAtIndexPath:indexPath];
    if ([[row propertyForKey:@"id"] isEqual:@"preview"]) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.userInteractionEnabled = YES;
        cell.backgroundConfiguration = UIBackgroundConfiguration.clearConfiguration;
        _preview.frame = cell.contentView.bounds;
        [cell.contentView addSubview:_preview];
    }
    if ([row propertyForKey:@"symbol"]) cell.imageView.tintColor = DockMojiAccentColor();
    GitHubRowStyle(cell, row);
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([[[self specifierAtIndexPath:indexPath] propertyForKey:@"id"] isEqual:@"preview"]) return DockMojiPreview.height;
    return [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

#pragma mark - Header

- (void)setUpHeader {
    CGFloat width = CGRectGetWidth(self.table.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, DockMojiHeaderHeight)];

    _icon = [[UIImageView alloc] initWithFrame:CGRectMake((width - 100) / 2, 20, 100, 100)];
    _icon.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _icon.layer.cornerRadius = 22;
    _icon.layer.cornerCurve = kCACornerCurveContinuous;
    _icon.clipsToBounds = YES;
    [header addSubview:_icon];

    _title = [[UILabel alloc] initWithFrame:CGRectMake(0, 130, width, 40)];
    _title.text = @"DockMoji";
    _title.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
    _title.textAlignment = NSTextAlignmentCenter;
    _title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _title.accessibilityTraits |= UIAccessibilityTraitHeader;
    [header addSubview:_title];

    self.table.tableHeaderView = header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self followScrolling:self.table];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if ([PSListController instancesRespondToSelector:_cmd]) [super scrollViewDidScroll:scrollView];
    [self followScrolling:scrollView];
}

- (void)followScrolling:(UIScrollView *)scrollView {
    CGFloat top = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    CGFloat alpha = top >= CGRectGetMaxY(_title.frame) ? 1 : 0;
    if (_navigationTitle.alpha != alpha) [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ self->_navigationTitle.alpha = alpha; } completion:nil];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self refreshIcon];
}

- (void)refreshIcon {
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    _icon.image = [UIImage imageNamed:dark ? @"DockMojiIconDark" : @"DockMojiIconLight" inBundle:[NSBundle bundleForClass:self.class] compatibleWithTraitCollection:nil];
}

- (void)refreshPreview {
    NSUserDefaults *settings = DockMojiRootListController.settings;
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"enabled", @"place", @"source", @"favorites", @"hold", @"hidesButtons", @"haptics"]) values[key] = [settings objectForKey:key];
    if (!DockMojiRootListController.hasRoomBelow) values[@"place"] = @(DockMojiPlaceSuggestions);
    [_preview showValues:values];
}

#pragma mark - GitHub

- (void)openGithub {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/shalamand3r/DockMoji"] options:@{} completionHandler:nil];
}

@end

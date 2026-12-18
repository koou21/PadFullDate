#import "PFDPrefsRootListController.h"
#import <Preferences/PSSpecifier.h>
#import <CoreFoundation/CoreFoundation.h>
#import <spawn.h>
#import "PFDPreferences.h"
#import "PFDDateFormatter.h"

@interface PFDPreviewHeaderView : UIView
@property (nonatomic, strong) UIView *barView;
@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UILabel *batteryLabel;
@property (nonatomic, strong) UILabel *captionLabel;
@end

@implementation PFDPreviewHeaderView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;

        _barView = [[UIView alloc] initWithFrame:CGRectZero];
        _barView.backgroundColor = [UIColor colorWithRed:0.11f green:0.11f blue:0.12f alpha:1.0f];
        _barView.layer.cornerRadius = 12.0f;
        _barView.layer.masksToBounds = YES;
        [self addSubview:_barView];

        _dateLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _dateLabel.textColor = [UIColor whiteColor];
        _dateLabel.font = [UIFont boldSystemFontOfSize:13.0f];
        _dateLabel.adjustsFontSizeToFitWidth = YES;
        _dateLabel.minimumScaleFactor = 0.65f;
        _dateLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_barView addSubview:_dateLabel];

        _batteryLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _batteryLabel.textAlignment = NSTextAlignmentRight;
        _batteryLabel.textColor = [UIColor colorWithWhite:0.85f alpha:1.0f];
        _batteryLabel.font = [UIFont boldSystemFontOfSize:12.0f];
        _batteryLabel.text = @"100%";
        [_barView addSubview:_batteryLabel];

        _captionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _captionLabel.textColor = [UIColor colorWithRed:0.43f green:0.43f blue:0.45f alpha:1.0f];
        _captionLabel.font = [UIFont systemFontOfSize:12.0f];
        _captionLabel.textAlignment = NSTextAlignmentCenter;
        _captionLabel.numberOfLines = 2;
        [self addSubview:_captionLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = CGRectGetWidth(self.bounds);
    if (w <= 0.0f) {
        return;
    }

    CGFloat sideMargin = 16.0f;
    if ([self respondsToSelector:@selector(layoutMargins)]) {
        CGFloat lm = MAX(self.layoutMargins.left, self.layoutMargins.right);
        if (lm > sideMargin && (w - 2.0f * lm) >= 240.0f) {
            sideMargin = lm;
        }
    }

    CGFloat barWidth = MAX(180.0f, w - 2.0f * sideMargin);
    self.barView.frame = CGRectMake(sideMargin, 16.0f, barWidth, 46.0f);

    CGFloat innerPad = 14.0f;
    CGFloat batteryW = 44.0f;
    CGFloat gap = 10.0f;
    self.batteryLabel.frame = CGRectMake(barWidth - innerPad - batteryW, 0.0f, batteryW, 46.0f);
    self.dateLabel.frame = CGRectMake(innerPad, 0.0f, MAX(60.0f, barWidth - 2.0f * innerPad - batteryW - gap), 46.0f);
    self.captionLabel.frame = CGRectMake(sideMargin, 68.0f, barWidth, 28.0f);
}

@end

@interface PFDPrefsRootListController ()
@property (nonatomic, strong) PFDPreviewHeaderView *headerContainer;
@end

@implementation PFDPrefsRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *specs = [self loadSpecifiersFromPlistName:@"Root" target:self];

        // On iOS 12+, the modern iPad status bar layout is already native and Wi-Fi iPads
        // do not display the "iPad" carrier string, so hide the iOS 7-11-only layout section.
        NSString *sysVer = [[UIDevice currentDevice] systemVersion];
        if ([sysVer compare:@"12.0" options:NSNumericSearch] != NSOrderedAscending) {
            NSSet *legacyIDs = [NSSet setWithArray:@[
                @"LEGACY_LAYOUT_GROUP",
                @"MODERN_IPAD_LAYOUT_CELL",
                @"HIDE_CARRIER_TEXT_CELL"
            ]];
            NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:specs.count];
            for (PSSpecifier *spec in specs) {
                if (![legacyIDs containsObject:spec.identifier]) {
                    [filtered addObject:spec];
                }
            }
            specs = filtered;
        }

        _specifiers = specs;
    }
    return _specifiers;
}

- (UITableView *)_activeTableView {
    if ([self respondsToSelector:@selector(table)] && self.table) {
        return self.table;
    }
    if ([self respondsToSelector:@selector(tableView)] && self.tableView) {
        return self.tableView;
    }
    return nil;
}

- (NSString *)_localizedString:(NSString *)key fallback:(NSString *)fallback {
    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    return [bundle localizedStringForKey:key value:fallback table:@"Root"];
}

- (void)viewDidLoad {
    [super viewDidLoad];

    NSString *respringTitle = [self _localizedString:@"RESPRING_SHORT" fallback:@"Respring"];
    UIBarButtonItem *respringItem = [[UIBarButtonItem alloc] initWithTitle:respringTitle
                                                                     style:UIBarButtonItemStylePlain
                                                                    target:self
                                                                    action:@selector(respringDevice)];
    self.navigationItem.rightBarButtonItem = respringItem;

    [self _setupPreviewHeader];
    [self _updatePreview];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    CFPreferencesAppSynchronize((__bridge CFStringRef)kPFDPrefsDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kPFDPrefsChangedNotification,
                                         NULL,
                                         NULL,
                                         TRUE);
    [[PFDPreferences sharedPreferences] reload];
    [[PFDDateFormatter sharedFormatter] invalidateCache];
    [self _updatePreview];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UITableView *tv = [self _activeTableView];
    if (tv && self.headerContainer) {
        CGFloat tableW = CGRectGetWidth(tv.bounds);
        if (tableW > 0.0f && fabs(CGRectGetWidth(self.headerContainer.frame) - tableW) > 0.5f) {
            CGRect f = self.headerContainer.frame;
            f.size.width = tableW;
            self.headerContainer.frame = f;
            tv.tableHeaderView = self.headerContainer;
        }
        [self.headerContainer setNeedsLayout];
        [self.headerContainer layoutIfNeeded];
    }
}

- (void)_setupPreviewHeader {
    UITableView *tv = [self _activeTableView];
    CGFloat width = tv ? CGRectGetWidth(tv.bounds) : CGRectGetWidth(self.view.bounds);
    if (width <= 0.0f) {
        width = 320.0f;
    }

    PFDPreviewHeaderView *container = [[PFDPreviewHeaderView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, width, 108.0f)];
    container.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    container.captionLabel.text = [self _localizedString:@"PREVIEW_CAPTION" fallback:@"Live Status Bar Preview"];

    self.headerContainer = container;
    if (tv) {
        tv.tableHeaderView = container;
    }
}

- (void)_updatePreview {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    if (!prefs.enabled) {
        self.headerContainer.dateLabel.text = [self _localizedString:@"PREVIEW_DISABLED" fallback:@"PadFullDate Disabled"];
        self.headerContainer.dateLabel.alpha = 0.55f;
        return;
    }

    self.headerContainer.dateLabel.alpha = 1.0f;
    NSString *preview = [[PFDDateFormatter sharedFormatter] formattedPreviewTimeAndDateWithPreferences:prefs];
    self.headerContainer.dateLabel.text = preview;
}

#pragma mark - Preferences Read / Write

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length > 0) {
        CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                            (__bridge CFStringRef)kPFDPrefsDomain);
        if (value != NULL) {
            return CFBridgingRelease(value);
        }
    }
    return [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length > 0) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)value,
                                 (__bridge CFStringRef)kPFDPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kPFDPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kPFDPrefsChangedNotification,
                                             NULL,
                                             NULL,
                                             TRUE);
    }

    [[PFDPreferences sharedPreferences] reload];
    [[PFDDateFormatter sharedFormatter] invalidateCache];
    [self _updatePreview];
}

#pragma mark - Actions

- (void)respringDevice {
    pid_t pid = 0;
    if ([[NSFileManager defaultManager] isExecutableFileAtPath:@"/usr/bin/sbreload"]) {
        const char *args[] = { "sbreload", NULL };
        posix_spawn(&pid, "/usr/bin/sbreload", NULL, NULL, (char *const *)args, NULL);
    } else {
        const char *args[] = { "killall", "-9", "SpringBoard", NULL };
        posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
    }
}

- (void)_performReset {
    [[PFDPreferences sharedPreferences] resetToDefaults];
    [[PFDDateFormatter sharedFormatter] invalidateCache];
    [self reloadSpecifiers];
    [self _updatePreview];
}

- (void)resetPreferences {
    NSString *title = [self _localizedString:@"RESET_CONFIRM_TITLE" fallback:@"Reset Settings"];
    NSString *message = [self _localizedString:@"RESET_CONFIRM_MSG" fallback:@"Restore all PadFullDate settings to their defaults?"];
    NSString *cancelTitle = [self _localizedString:@"CANCEL" fallback:@"Cancel"];
    NSString *confirmTitle = [self _localizedString:@"RESET_ACTION" fallback:@"Reset"];

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wpartial-availability"
    if (NSClassFromString(@"UIAlertController") != Nil) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:cancelTitle style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:confirmTitle
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(UIAlertAction *action) {
                                                    [self _performReset];
                                                }]];
        [self presentViewController:alert animated:YES completion:nil];
    } else {
        // Fallback for iOS 7 where UIAlertController does not exist
        [self _performReset];
    }
#pragma clang diagnostic pop
}

@end

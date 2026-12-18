#import "PFDPrefsRootListController.h"
#import <Preferences/PSSpecifier.h>
#import <CoreFoundation/CoreFoundation.h>
#import <spawn.h>
#import "PFDPreferences.h"
#import "PFDDateFormatter.h"

@interface PFDPrefsRootListController ()
@property (nonatomic, strong) UILabel *previewDateLabel;
@property (nonatomic, strong) UILabel *previewCaptionLabel;
@property (nonatomic, strong) UIView *headerContainer;
@end

@implementation PFDPrefsRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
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
    [[PFDPreferences sharedPreferences] reload];
    [[PFDDateFormatter sharedFormatter] invalidateCache];
    [self _updatePreview];
}

- (void)_setupPreviewHeader {
    CGFloat width = CGRectGetWidth(self.view.bounds);
    if (width <= 0.0f) {
        width = 320.0f;
    }

    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, width, 112.0f)];
    container.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    container.backgroundColor = [UIColor clearColor];

    // Simulated modern iPad status bar pill
    UIView *barView = [[UIView alloc] initWithFrame:CGRectMake(16.0f, 18.0f, width - 32.0f, 46.0f)];
    barView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    barView.backgroundColor = [UIColor colorWithRed:0.11f green:0.11f blue:0.12f alpha:1.0f];
    barView.layer.cornerRadius = 12.0f;
    barView.layer.masksToBounds = YES;

    UILabel *dateLabel = [[UILabel alloc] initWithFrame:CGRectMake(14.0f, 0.0f, CGRectGetWidth(barView.bounds) - 76.0f, 46.0f)];
    dateLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    dateLabel.textColor = [UIColor whiteColor];
    dateLabel.font = [UIFont boldSystemFontOfSize:13.0f];
    dateLabel.adjustsFontSizeToFitWidth = YES;
    dateLabel.minimumScaleFactor = 0.7f;
    dateLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [barView addSubview:dateLabel];

    UILabel *batteryLabel = [[UILabel alloc] initWithFrame:CGRectMake(CGRectGetWidth(barView.bounds) - 58.0f, 0.0f, 44.0f, 46.0f)];
    batteryLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    batteryLabel.textAlignment = NSTextAlignmentRight;
    batteryLabel.textColor = [UIColor colorWithWhite:0.85f alpha:1.0f];
    batteryLabel.font = [UIFont boldSystemFontOfSize:12.0f];
    batteryLabel.text = @"100%";
    [barView addSubview:batteryLabel];

    UILabel *captionLabel = [[UILabel alloc] initWithFrame:CGRectMake(20.0f, 70.0f, width - 40.0f, 28.0f)];
    captionLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    captionLabel.textColor = [UIColor colorWithRed:0.43f green:0.43f blue:0.45f alpha:1.0f];
    captionLabel.font = [UIFont systemFontOfSize:12.0f];
    captionLabel.textAlignment = NSTextAlignmentCenter;
    captionLabel.numberOfLines = 2;
    captionLabel.text = [self _localizedString:@"PREVIEW_CAPTION" fallback:@"Live Status Bar Preview"];

    [container addSubview:barView];
    [container addSubview:captionLabel];

    self.headerContainer = container;
    self.previewDateLabel = dateLabel;
    self.previewCaptionLabel = captionLabel;

    if ([self respondsToSelector:@selector(table)]) {
        self.table.tableHeaderView = container;
    } else if ([self respondsToSelector:@selector(tableView)]) {
        self.tableView.tableHeaderView = container;
    }
}

- (void)_updatePreview {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    if (!prefs.enabled) {
        self.previewDateLabel.text = [self _localizedString:@"PREVIEW_DISABLED" fallback:@"PadFullDate Disabled"];
        self.previewDateLabel.alpha = 0.55f;
        return;
    }

    self.previewDateLabel.alpha = 1.0f;
    NSString *preview = [[PFDDateFormatter sharedFormatter] formattedPreviewTimeAndDateWithPreferences:prefs];
    self.previewDateLabel.text = preview;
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

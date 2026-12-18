#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../headers/StatusBarHeaders.h"
#import "PFDPreferences.h"
#import "PFDDateFormatter.h"

#pragma mark - ARC-Safe Runtime Ivar Helpers

static id PFDGetObjectIvar(id obj, const char *ivarName) {
    if (!obj || !ivarName) {
        return nil;
    }
    Ivar ivar = class_getInstanceVariable(object_getClass(obj), ivarName);
    if (!ivar) {
        return nil;
    }
    CFTypeRef *slot = (CFTypeRef *)((uint8_t *)(__bridge void *)obj + ivar_getOffset(ivar));
    return (__bridge id)(*slot);
}

static void PFDSetObjectIvar(id obj, const char *ivarName, id value) {
    if (!obj || !ivarName) {
        return;
    }
    Ivar ivar = class_getInstanceVariable(object_getClass(obj), ivarName);
    if (!ivar) {
        return;
    }
    CFTypeRef *slot = (CFTypeRef *)((uint8_t *)(__bridge void *)obj + ivar_getOffset(ivar));
    CFTypeRef oldRef = *slot;
    CFTypeRef newRef = value ? CFBridgingRetain(value) : NULL;
    *slot = newRef;
    if (oldRef != NULL) {
        CFRelease(oldRef);
    }
}

#pragma mark - Proxy NSDateFormatter for SpringBoard (iOS 12)

@interface PFDProxyDateFormatter : NSDateFormatter
@property (nonatomic, strong) NSDateFormatter *fallbackFormatter;
@end

@implementation PFDProxyDateFormatter

- (NSString *)stringFromDate:(NSDate *)date {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    if ([prefs isActiveForCurrentDevice]) {
        NSString *full = [[PFDDateFormatter sharedFormatter] formattedModernDateForDate:date preferences:prefs];
        if (full.length > 0) {
            static dispatch_once_t logOnce;
            dispatch_once(&logOnce, ^{
                NSLog(@"[PadFullDate] SBStatusBarStateAggregator formatted date -> %@", full);
            });
            return full;
        }
    }
    if (self.fallbackFormatter) {
        return [self.fallbackFormatter stringFromDate:date];
    }
    return [super stringFromDate:date];
}

- (NSString *)stringForObjectValue:(id)obj {
    if ([obj isKindOfClass:[NSDate class]]) {
        return [self stringFromDate:(NSDate *)obj];
    }
    if (self.fallbackFormatter) {
        return [self.fallbackFormatter stringForObjectValue:obj];
    }
    return [super stringForObjectValue:obj];
}

@end

static void PFDInstallProxyDateFormatterOnAggregator(id aggregator) {
    if (!aggregator) {
        return;
    }
    id current = PFDGetObjectIvar(aggregator, "_dateItemDateFormatter");
    if (!current || [current isKindOfClass:[PFDProxyDateFormatter class]]) {
        return;
    }
    if (![current isKindOfClass:[NSDateFormatter class]]) {
        return;
    }

    NSDateFormatter *orig = (NSDateFormatter *)current;
    PFDProxyDateFormatter *proxy = [[PFDProxyDateFormatter alloc] init];
    proxy.locale = orig.locale;
    proxy.calendar = orig.calendar;
    proxy.timeZone = orig.timeZone;
    proxy.dateFormat = orig.dateFormat;
    proxy.fallbackFormatter = orig;

    PFDSetObjectIvar(aggregator, "_dateItemDateFormatter", proxy);
}

#pragma mark - Runtime Registry & Refresh

static NSHashTable *gTrackedStatusBars = nil;
static BOOL gIsModerniOS12OrLater = NO;

static BOOL PFDSystemVersionAtLeast12(void) {
    NSString *version = [[UIDevice currentDevice] systemVersion];
    return ([version compare:@"12.0" options:NSNumericSearch] != NSOrderedAscending);
}

static void PFDRegisterStatusBar(id statusBar) {
    if (!statusBar) {
        return;
    }
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            PFDRegisterStatusBar(statusBar);
        });
        return;
    }
    if (!gTrackedStatusBars) {
        gTrackedStatusBars = [NSHashTable weakObjectsHashTable];
    }
    [gTrackedStatusBars addObject:statusBar];
}

static void PFDApplyFullDateToModernData(_UIStatusBarData *data) {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    if (![prefs isActiveForCurrentDevice] || !data) {
        return;
    }

    _UIStatusBarDataStringEntry *dateEntry = data.dateEntry;
    if (dateEntry && dateEntry.isEnabled) {
        NSString *fullDate = [[PFDDateFormatter sharedFormatter] formattedModernDateForDate:[NSDate date] preferences:prefs];
        if (fullDate.length > 0 && ![dateEntry.stringValue isEqualToString:fullDate]) {
            Class entryCls = %c(_UIStatusBarDataStringEntry);
            if ([entryCls respondsToSelector:@selector(entryWithStringValue:)]) {
                data.dateEntry = [entryCls entryWithStringValue:fullDate];
            } else {
                dateEntry.stringValue = fullDate;
            }
        }
    }
}

static void PFDRefreshAllStatusBars(void) {
    void (^refreshBlock)(void) = ^{
        [[PFDDateFormatter sharedFormatter] invalidateCache];

        Class aggClass = NSClassFromString(@"SBStatusBarStateAggregator");
        if (aggClass && [aggClass respondsToSelector:@selector(sharedInstance)]) {
            id agg = [aggClass sharedInstance];
            if (agg) {
                if (gIsModerniOS12OrLater) {
                    PFDInstallProxyDateFormatterOnAggregator(agg);
                    // Clear cached date string so _updateTimeItems always republishes to UIStatusBarServer
                    PFDSetObjectIvar(agg, "_dateItemTimeString", nil);
                }
                if ([agg respondsToSelector:@selector(_updateTimeItems)]) {
                    [agg _updateTimeItems];
                }
            }
        }

        if (gTrackedStatusBars) {
            NSArray *bars = [gTrackedStatusBars allObjects];
            for (id bar in bars) {
                if ([bar respondsToSelector:@selector(forceUpdateData:)]) {
                    [bar forceUpdateData:NO];
                }
                if (!gIsModerniOS12OrLater && [bar respondsToSelector:@selector(forceUpdate:)]) {
                    [bar forceUpdate:NO];
                }
            }
        }
    };

    if ([NSThread isMainThread]) {
        refreshBlock();
    } else {
        dispatch_async(dispatch_get_main_queue(), refreshBlock);
    }
}

#pragma mark - Legacy UIStatusBar Helpers (iOS 7 - 11)

static NSString *PFDGetTimeItemString(id obj) {
    id val = PFDGetObjectIvar(obj, "_timeString");
    if (!val) {
        val = PFDGetObjectIvar(obj, "_dateTimeString");
    }
    return [val isKindOfClass:[NSString class]] ? (NSString *)val : nil;
}

static void PFDSetTimeItemString(id obj, NSString *value) {
    NSString *copied = [value copy];
    if (class_getInstanceVariable(object_getClass(obj), "_timeString") != NULL) {
        PFDSetObjectIvar(obj, "_timeString", copied);
    } else if (class_getInstanceVariable(object_getClass(obj), "_dateTimeString") != NULL) {
        PFDSetObjectIvar(obj, "_dateTimeString", copied);
    }
}

static BOOL PFDShouldUseModernLegacyLayout(void) {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    return [prefs isActiveForCurrentDevice] && prefs.modernLegacyLayout;
}

static Class PFDViewClassForItemType(int type, UIUserInterfaceIdiom idiom) {
    NSMutableDictionary *tls = [NSThread currentThread].threadDictionary;
    static NSString * const kLookupKey = @"PFDInItemTypeLookup";
    if ([tls[kLookupKey] boolValue]) {
        return Nil;
    }
    tls[kLookupKey] = @YES;
    UIStatusBarItem *item = [%c(UIStatusBarItem) itemWithType:type idiom:idiom];
    Class cls = item ? [item viewClass] : Nil;
    [tls removeObjectForKey:kLookupKey];
    return cls;
}

static BOOL PFDIsClassNamed(Class cls, NSString *name) {
    if (!cls) {
        return NO;
    }
    Class target = NSClassFromString(name);
    return (target != Nil && (cls == target || [cls isSubclassOfClass:target]));
}

static BOOL PFDIsTimeViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarTimeItemView");
}

static BOOL PFDIsServiceViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarServiceItemView");
}

static BOOL PFDIsDataNetworkViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarDataNetworkItemView");
}

static BOOL PFDIsSignalStrengthViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarSignalStrengthItemView");
}

static BOOL PFDIsAirplaneModeViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarAirplaneModeItemView");
}

static BOOL PFDIsBatteryViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarBatteryItemView");
}

static BOOL PFDIsBatteryPercentViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarBatteryPercentItemView");
}

static BOOL PFDIsNotChargingViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarNotChargingItemView");
}

static BOOL PFDIsBreadcrumbViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarBreadcrumbItemView")
        || PFDIsClassNamed(cls, @"UIStatusBarSystemNavigationItemView")
        || PFDIsClassNamed(cls, @"UIStatusBarReturnToLastAppItemView");
}

static BOOL PFDIsActivityViewClass(Class cls) {
    return PFDIsClassNamed(cls, @"UIStatusBarActivityItemView");
}

static BOOL PFDShouldMoveToRightInModernLayout(Class cls) {
    return PFDIsDataNetworkViewClass(cls)
        || PFDIsSignalStrengthViewClass(cls)
        || PFDIsAirplaneModeViewClass(cls);
}

static NSComparisonResult PFDCompareInts(int a, int b) {
    if (a < b) return NSOrderedAscending;
    if (a > b) return NSOrderedDescending;
    return NSOrderedSame;
}

#pragma mark - iOS 12 SpringBoard Producer Hooks (SBStatusBarStateAggregator)

%group SpringBoardModern

%hook SBStatusBarStateAggregator

- (void)_resetTimeItemFormatter {
    %orig;
    PFDInstallProxyDateFormatterOnAggregator(self);
}

- (void)_updateTimeItems {
    PFDInstallProxyDateFormatterOnAggregator(self);
    %orig;
}

%end

%end

#pragma mark - iOS 12 Modern Status Bar Hooks (_UIStatusBar)

%group ModernStatusBar

%hook UIStatusBar_Modern

- (void)didMoveToWindow {
    %orig;
    if (self.window) {
        PFDRegisterStatusBar(self);
    }
}

- (_UIStatusBarData *)_dataFromLegacyData:(const void *)rawData {
    _UIStatusBarData *result = %orig;
    PFDApplyFullDateToModernData(result);
    return result;
}

%end

%hook _UIStatusBarDataConverter

+ (_UIStatusBarData *)convertData:(const void *)rawData fromReferenceData:(_UIStatusBarData *)referenceData {
    _UIStatusBarData *result = %orig;
    PFDApplyFullDateToModernData(result);
    return result;
}

%end

%hook _UIStatusBarTimeItem

- (id)applyUpdate:(_UIStatusBarItemUpdate *)update toDisplayItem:(_UIStatusBarDisplayItem *)displayItem {
    id ret = %orig;
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];

    if (![prefs isActiveForCurrentDevice] || !displayItem) {
        return ret;
    }

    id dateID = [%c(_UIStatusBarTimeItem) dateDisplayIdentifier];
    if (dateID && [displayItem.identifier isEqual:dateID]) {
        _UIStatusBarStringView *dateView = self.dateView;
        if (dateView && dateView.text.length > 0) {
            NSString *fullDate = [[PFDDateFormatter sharedFormatter] formattedModernDateForDate:[NSDate date] preferences:prefs];
            if (fullDate.length > 0 && ![dateView.text isEqualToString:fullDate]) {
                dateView.text = fullDate;
            }
        }
    }

    return ret;
}

%end

%end

#pragma mark - iOS 7 - 11 Legacy Status Bar Hooks (UIStatusBar)

%group LegacyStatusBar

%hook UIStatusBar

- (void)didMoveToWindow {
    %orig;
    if (self.window) {
        PFDRegisterStatusBar(self);
    }
}

%end

%hook UIStatusBarTimeItemView

- (BOOL)updateForNewData:(id)data actions:(int)actions {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    if (![prefs isActiveForCurrentDevice]) {
        return %orig;
    }

    NSString *previousText = [PFDGetTimeItemString(self) copy];
    BOOL origChanged = %orig;
    NSString *rawTime = PFDGetTimeItemString(self);

    if (rawTime.length == 0) {
        return origChanged;
    }

    NSString *combined = [[PFDDateFormatter sharedFormatter]
        formattedLegacyTimeAndDateWithRawTime:rawTime
                                         date:[NSDate date]
                                  preferences:prefs];

    if (combined.length > 0) {
        PFDSetTimeItemString(self, combined);
        if (previousText && [previousText isEqualToString:combined]) {
            return NO;
        }
        return YES;
    }

    return origChanged;
}

%end

%hook UIStatusBarItem

+ (BOOL)itemType:(int)type idiom:(UIUserInterfaceIdiom)idiom appearsInRegion:(int)region {
    if (PFDShouldUseModernLegacyLayout()) {
        Class cls = PFDViewClassForItemType(type, idiom);
        if (PFDIsTimeViewClass(cls)) {
            return (region == 0);
        }
        if (PFDShouldMoveToRightInModernLayout(cls)) {
            return (region == 1);
        }
    }
    return %orig;
}

+ (BOOL)itemType:(int)type idiom:(UIUserInterfaceIdiom)idiom canBeEnabledForData:(id)data style:(id)style {
    PFDPreferences *prefs = [PFDPreferences sharedPreferences];
    if ([prefs isActiveForCurrentDevice] && prefs.modernLegacyLayout && prefs.hideCarrierText) {
        Class cls = PFDViewClassForItemType(type, idiom);
        if (PFDIsServiceViewClass(cls)) {
            return NO;
        }
    }
    return %orig;
}

- (BOOL)appearsInRegion:(int)region {
    if (PFDShouldUseModernLegacyLayout()) {
        Class cls = self.viewClass;
        if (PFDIsTimeViewClass(cls)) {
            return (region == 0);
        }
        if (PFDShouldMoveToRightInModernLayout(cls)) {
            return (region == 1);
        }
    }
    return %orig;
}

- (BOOL)appearsOnLeft {
    if (PFDShouldUseModernLegacyLayout()) {
        Class cls = self.viewClass;
        if (PFDIsTimeViewClass(cls)) {
            return YES;
        }
        if (PFDShouldMoveToRightInModernLayout(cls)) {
            return NO;
        }
    }
    return %orig;
}

- (BOOL)appearsOnRight {
    if (PFDShouldUseModernLegacyLayout()) {
        Class cls = self.viewClass;
        if (PFDIsTimeViewClass(cls)) {
            return NO;
        }
        if (PFDShouldMoveToRightInModernLayout(cls)) {
            return YES;
        }
    }
    return %orig;
}

- (int)leftOrder {
    if (PFDShouldUseModernLegacyLayout()) {
        Class cls = self.viewClass;
        if (PFDIsTimeViewClass(cls)) {
            return 10;
        }
        if (PFDShouldMoveToRightInModernLayout(cls)) {
            return 0;
        }
        if (PFDIsBreadcrumbViewClass(cls)) {
            return 20;
        }
        if (PFDIsActivityViewClass(cls)) {
            return 30;
        }
        int orig = %orig;
        return (orig > 0) ? (orig + 100) : 0;
    }
    return %orig;
}

- (int)rightOrder {
    if (PFDShouldUseModernLegacyLayout()) {
        Class cls = self.viewClass;
        if (PFDIsTimeViewClass(cls)) {
            return 0;
        }
        if (PFDIsBatteryViewClass(cls)) {
            return 10;
        }
        if (PFDIsBatteryPercentViewClass(cls)) {
            return 20;
        }
        if (PFDIsNotChargingViewClass(cls)) {
            return 25;
        }
        if (PFDIsDataNetworkViewClass(cls)) {
            return 30;
        }
        if (PFDIsSignalStrengthViewClass(cls)) {
            return 40;
        }
        if (PFDIsAirplaneModeViewClass(cls)) {
            return 45;
        }
        int orig = %orig;
        return (orig > 0) ? (orig + 100) : 0;
    }
    return %orig;
}

- (int)centerOrder {
    if (PFDShouldUseModernLegacyLayout()) {
        if (PFDIsTimeViewClass(self.viewClass)) {
            return 0;
        }
    }
    return %orig;
}

- (NSComparisonResult)compareLeftOrder:(UIStatusBarItem *)other {
    if (PFDShouldUseModernLegacyLayout() && other) {
        return PFDCompareInts([self leftOrder], [other leftOrder]);
    }
    return %orig;
}

- (NSComparisonResult)compareRightOrder:(UIStatusBarItem *)other {
    if (PFDShouldUseModernLegacyLayout() && other) {
        return PFDCompareInts([self rightOrder], [other rightOrder]);
    }
    return %orig;
}

- (NSComparisonResult)compareCenterOrder:(UIStatusBarItem *)other {
    if (PFDShouldUseModernLegacyLayout() && other
        && [self respondsToSelector:@selector(centerOrder)]
        && [other respondsToSelector:@selector(centerOrder)]) {
        return PFDCompareInts([self centerOrder], [other centerOrder]);
    }
    return %orig;
}

%end

%end

#pragma mark - Constructor

%ctor {
    @autoreleasepool {
        [PFDPreferences sharedPreferences];
        [PFDDateFormatter sharedFormatter];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserverForName:kPFDPrefsDidReloadLocalNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
                        PFDRefreshAllStatusBars();
                    }];
        [nc addObserverForName:NSCurrentLocaleDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
                        PFDRefreshAllStatusBars();
                    }];
        [nc addObserverForName:NSSystemTimeZoneDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
                        PFDRefreshAllStatusBars();
                    }];
        [nc addObserverForName:UIApplicationSignificantTimeChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
                        PFDRefreshAllStatusBars();
                    }];

        gIsModerniOS12OrLater = PFDSystemVersionAtLeast12();

        if (gIsModerniOS12OrLater) {
            if (NSClassFromString(@"SBStatusBarStateAggregator") != Nil) {
                %init(SpringBoardModern);
            }
            if (NSClassFromString(@"_UIStatusBarDataConverter") != Nil || NSClassFromString(@"UIStatusBar_Modern") != Nil) {
                %init(ModernStatusBar);
            }
            NSLog(@"[PadFullDate] Initialized modern mode (iOS %@, SB=%d, Modern=%d, active=%d)",
                  [[UIDevice currentDevice] systemVersion],
                  NSClassFromString(@"SBStatusBarStateAggregator") != Nil,
                  NSClassFromString(@"UIStatusBar_Modern") != Nil,
                  [[PFDPreferences sharedPreferences] isActiveForCurrentDevice]);
        } else if (NSClassFromString(@"UIStatusBarTimeItemView") != Nil) {
            %init(LegacyStatusBar);
            NSLog(@"[PadFullDate] Initialized legacy mode (iOS %@, active=%d)",
                  [[UIDevice currentDevice] systemVersion],
                  [[PFDPreferences sharedPreferences] isActiveForCurrentDevice]);
        }
    }
}

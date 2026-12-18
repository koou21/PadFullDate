#import "PFDPreferences.h"
#import <CoreFoundation/CoreFoundation.h>
#import <UIKit/UIKit.h>

NSString * const kPFDPrefsDomain = @"com.koou21.padfulldate";
NSString * const kPFDPrefsChangedNotification = @"com.koou21.padfulldate/prefsChanged";
NSString * const kPFDPrefsDidReloadLocalNotification = @"PFDPrefsDidReloadLocalNotification";

static NSString * const kPFDPrefsPlistPath = @"/var/mobile/Library/Preferences/com.koou21.padfulldate.plist";

static void PFDPreferencesDarwinCallback(CFNotificationCenterRef center,
                                         void *observer,
                                         CFStringRef name,
                                         const void *object,
                                         CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[PFDPreferences sharedPreferences] reload];
        [[NSNotificationCenter defaultCenter] postNotificationName:kPFDPrefsDidReloadLocalNotification object:nil];
    });
}

@interface PFDPreferences ()
@property (nonatomic, assign, readwrite) BOOL enabled;
@property (nonatomic, assign, readwrite) BOOL showWeekday;
@property (nonatomic, assign, readwrite) BOOL showYear;
@property (nonatomic, assign, readwrite) BOOL stripCommas;
@property (nonatomic, assign, readwrite) PFDCapitalizationStyle capitalizationStyle;
@property (nonatomic, copy, readwrite) NSString *localeIdentifier;
@property (nonatomic, assign, readwrite) BOOL modernLegacyLayout;
@property (nonatomic, assign, readwrite) BOOL hideCarrierText;
@property (nonatomic, assign, readwrite) PFDLegacySeparatorStyle legacySeparatorStyle;
@property (nonatomic, assign, readwrite) BOOL enableOnNonPad;
@property (nonatomic, assign, readwrite) NSUInteger revision;
@end

@implementation PFDPreferences

+ (instancetype)sharedPreferences {
    static PFDPreferences *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[self alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        PFDPreferencesDarwinCallback,
                                        (__bridge CFStringRef)kPFDPrefsChangedNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }
    return self;
}

- (id)_objectForKey:(NSString *)key fallbackDict:(NSDictionary *)fallbackDict {
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)kPFDPrefsDomain);
    if (value != NULL) {
        return CFBridgingRelease(value);
    }
    return fallbackDict[key];
}

- (BOOL)_boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue fallbackDict:(NSDictionary *)fallbackDict {
    id val = [self _objectForKey:key fallbackDict:fallbackDict];
    if ([val respondsToSelector:@selector(boolValue)]) {
        return [val boolValue];
    }
    return defaultValue;
}

- (NSInteger)_integerForKey:(NSString *)key defaultValue:(NSInteger)defaultValue fallbackDict:(NSDictionary *)fallbackDict {
    id val = [self _objectForKey:key fallbackDict:fallbackDict];
    if ([val respondsToSelector:@selector(integerValue)]) {
        return [val integerValue];
    }
    return defaultValue;
}

- (NSString *)_stringForKey:(NSString *)key defaultValue:(NSString *)defaultValue fallbackDict:(NSDictionary *)fallbackDict {
    id val = [self _objectForKey:key fallbackDict:fallbackDict];
    if ([val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0) {
        return (NSString *)val;
    }
    return defaultValue;
}

- (void)reload {
    @synchronized (self) {
        CFPreferencesAppSynchronize((__bridge CFStringRef)kPFDPrefsDomain);

        // Optional plist fallback for older iOS 7 environments when cfprefsd has no cached entry
        NSDictionary *fallbackDict = [NSDictionary dictionaryWithContentsOfFile:kPFDPrefsPlistPath];

        self.enabled = [self _boolForKey:@"enabled" defaultValue:YES fallbackDict:fallbackDict];
        self.showWeekday = [self _boolForKey:@"showWeekday" defaultValue:YES fallbackDict:fallbackDict];
        self.showYear = [self _boolForKey:@"showYear" defaultValue:NO fallbackDict:fallbackDict];
        self.stripCommas = [self _boolForKey:@"stripCommas" defaultValue:YES fallbackDict:fallbackDict];

        NSInteger capRaw = [self _integerForKey:@"capitalizationStyle" defaultValue:PFDCapitalizationSentence fallbackDict:fallbackDict];
        if (capRaw < PFDCapitalizationSentence || capRaw > PFDCapitalizationNative) {
            capRaw = PFDCapitalizationSentence;
        }
        self.capitalizationStyle = (PFDCapitalizationStyle)capRaw;

        self.localeIdentifier = [self _stringForKey:@"localeIdentifier" defaultValue:@"system" fallbackDict:fallbackDict];

        self.modernLegacyLayout = [self _boolForKey:@"modernLegacyLayout" defaultValue:YES fallbackDict:fallbackDict];
        self.hideCarrierText = [self _boolForKey:@"hideCarrierText" defaultValue:YES fallbackDict:fallbackDict];

        NSInteger sepRaw = [self _integerForKey:@"legacySeparatorStyle" defaultValue:PFDLegacySeparatorDoubleSpace fallbackDict:fallbackDict];
        if (sepRaw < PFDLegacySeparatorDoubleSpace || sepRaw > PFDLegacySeparatorPipe) {
            sepRaw = PFDLegacySeparatorDoubleSpace;
        }
        self.legacySeparatorStyle = (PFDLegacySeparatorStyle)sepRaw;

        self.enableOnNonPad = [self _boolForKey:@"enableOnNonPad" defaultValue:NO fallbackDict:fallbackDict];
        self.revision += 1;
    }
}

- (void)resetToDefaults {
    CFStringRef domain = (__bridge CFStringRef)kPFDPrefsDomain;
    NSArray *keys = @[
        @"enabled",
        @"showWeekday",
        @"showYear",
        @"stripCommas",
        @"capitalizationStyle",
        @"localeIdentifier",
        @"modernLegacyLayout",
        @"hideCarrierText",
        @"legacySeparatorStyle",
        @"enableOnNonPad"
    ];
    for (NSString *key in keys) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, domain);
    }
    CFPreferencesAppSynchronize(domain);

    [[NSFileManager defaultManager] removeItemAtPath:kPFDPrefsPlistPath error:nil];

    [self reload];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kPFDPrefsChangedNotification,
                                         NULL,
                                         NULL,
                                         TRUE);
}

- (BOOL)isActiveForCurrentDevice {
    if (!self.enabled) {
        return NO;
    }
    if (self.enableOnNonPad) {
        return YES;
    }
    return ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad);
}

- (NSString *)legacySeparatorString {
    switch (self.legacySeparatorStyle) {
        case PFDLegacySeparatorSingleSpace:
            return @" ";
        case PFDLegacySeparatorMiddleDot:
            return @" \u00B7 ";
        case PFDLegacySeparatorEmDash:
            return @" \u2014 ";
        case PFDLegacySeparatorPipe:
            return @" | ";
        case PFDLegacySeparatorDoubleSpace:
        default:
            return @"  ";
    }
}

@end

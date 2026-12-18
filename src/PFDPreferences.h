#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString * const kPFDPrefsDomain;
FOUNDATION_EXPORT NSString * const kPFDPrefsChangedNotification;
FOUNDATION_EXPORT NSString * const kPFDPrefsDidReloadLocalNotification;

typedef NS_ENUM(NSInteger, PFDCapitalizationStyle) {
    PFDCapitalizationSentence = 0,     // e.g. "Sexta-feira 18 de dezembro", "Friday December 18"
    PFDCapitalizationWeekdayTitle = 1, // e.g. "Sexta-Feira 18 de dezembro", "Friday December 18"
    PFDCapitalizationTitle = 2,        // e.g. "Sexta-Feira 18 de Dezembro", "Friday December 18"
    PFDCapitalizationNative = 3        // System CLDR default casing
};

typedef NS_ENUM(NSInteger, PFDLegacySeparatorStyle) {
    PFDLegacySeparatorDoubleSpace = 0, // "  "
    PFDLegacySeparatorSingleSpace = 1, // " "
    PFDLegacySeparatorMiddleDot = 2,   // " · "
    PFDLegacySeparatorEmDash = 3,      // " — "
    PFDLegacySeparatorPipe = 4         // " | "
};

@interface PFDPreferences : NSObject

@property (nonatomic, assign, readonly) BOOL enabled;
@property (nonatomic, assign, readonly) BOOL showWeekday;
@property (nonatomic, assign, readonly) BOOL showYear;
@property (nonatomic, assign, readonly) BOOL stripCommas;
@property (nonatomic, assign, readonly) PFDCapitalizationStyle capitalizationStyle;
@property (nonatomic, copy, readonly) NSString *localeIdentifier;

// Legacy iOS 7-11 layout options
@property (nonatomic, assign, readonly) BOOL modernLegacyLayout;
@property (nonatomic, assign, readonly) BOOL hideCarrierText;
@property (nonatomic, assign, readonly) PFDLegacySeparatorStyle legacySeparatorStyle;

// Device filter override
@property (nonatomic, assign, readonly) BOOL enableOnNonPad;

// Monotonically incremented each time preferences reload
@property (nonatomic, assign, readonly) NSUInteger revision;

+ (instancetype)sharedPreferences;

- (void)reload;
- (void)resetToDefaults;

- (BOOL)isActiveForCurrentDevice;
- (NSString *)legacySeparatorString;

@end

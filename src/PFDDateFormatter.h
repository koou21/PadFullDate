#import <Foundation/Foundation.h>
#import "PFDPreferences.h"

@interface PFDDateFormatter : NSObject

+ (instancetype)sharedFormatter;

- (void)invalidateCache;

- (NSString *)formattedDateForDate:(NSDate *)date;
- (NSString *)formattedDateForDate:(NSDate *)date preferences:(PFDPreferences *)prefs;
- (NSString *)formattedModernDateForDate:(NSDate *)date preferences:(PFDPreferences *)prefs;

- (NSString *)formattedLegacyTimeAndDateWithRawTime:(NSString *)rawTime
                                               date:(NSDate *)date
                                        preferences:(PFDPreferences *)prefs;

- (NSString *)formattedPreviewTimeAndDateWithPreferences:(PFDPreferences *)prefs;

@end

#import "PFDDateFormatter.h"

@interface PFDDateFormatter ()
@property (nonatomic, strong) NSDateFormatter *cachedDateFormatter;
@property (nonatomic, strong) NSDateFormatter *cachedPreviewTimeFormatter;
@property (nonatomic, strong) NSLocale *cachedLocale;
@property (nonatomic, assign) NSUInteger cachedPrefsRevision;
@end

@implementation PFDDateFormatter

+ (instancetype)sharedFormatter {
    static PFDDateFormatter *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[self alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(invalidateCache) name:NSCurrentLocaleDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(invalidateCache) name:NSSystemTimeZoneDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(invalidateCache) name:kPFDPrefsDidReloadLocalNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)invalidateCache {
    @synchronized (self) {
        self.cachedDateFormatter = nil;
        self.cachedPreviewTimeFormatter = nil;
        self.cachedLocale = nil;
        self.cachedPrefsRevision = NSUIntegerMax;
    }
}

#pragma mark - Locale & Formatter Setup

- (NSLocale *)_resolvedLocaleForPreferences:(PFDPreferences *)prefs {
    NSString *overrideID = prefs.localeIdentifier;
    if (overrideID.length > 0 && ![overrideID isEqualToString:@"system"]) {
        NSLocale *custom = [NSLocale localeWithLocaleIdentifier:overrideID];
        if (custom) {
            return custom;
        }
    }
    return [NSLocale autoupdatingCurrentLocale];
}

- (NSString *)_templateForPreferences:(PFDPreferences *)prefs {
    NSMutableString *tmpl = [NSMutableString string];
    if (prefs.showYear) {
        [tmpl appendString:@"y"];
    }
    if (prefs.showWeekday) {
        [tmpl appendString:@"EEEE"];
    }
    [tmpl appendString:@"MMMMd"];
    return tmpl;
}

- (void)_ensureFormatterForPreferences:(PFDPreferences *)prefs {
    if (self.cachedDateFormatter && self.cachedPrefsRevision == prefs.revision) {
        return;
    }

    NSLocale *locale = [self _resolvedLocaleForPreferences:prefs];
    NSString *tmpl = [self _templateForPreferences:prefs];
    NSString *pattern = [NSDateFormatter dateFormatFromTemplate:tmpl options:0 locale:locale];
    if (pattern.length == 0) {
        pattern = prefs.showWeekday ? @"EEEE d MMMM" : @"d MMMM";
    }

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = locale;
    df.calendar = [locale objectForKey:NSLocaleCalendar] ?: [NSCalendar autoupdatingCurrentCalendar];
    df.timeZone = [NSTimeZone localTimeZone];
    df.dateFormat = pattern;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wpartial-availability"
    if ([df respondsToSelector:@selector(setFormattingContext:)]) {
        if (prefs.capitalizationStyle == PFDCapitalizationNative) {
            df.formattingContext = NSFormattingContextStandalone;
        } else {
            df.formattingContext = NSFormattingContextBeginningOfSentence;
        }
    }
#pragma clang diagnostic pop

    NSDateFormatter *tf = [[NSDateFormatter alloc] init];
    tf.locale = locale;
    tf.timeZone = [NSTimeZone localTimeZone];
    tf.dateStyle = NSDateFormatterNoStyle;
    tf.timeStyle = NSDateFormatterShortStyle;

    self.cachedLocale = locale;
    self.cachedDateFormatter = df;
    self.cachedPreviewTimeFormatter = tf;
    self.cachedPrefsRevision = prefs.revision;
}

#pragma mark - Post-Processing (Punctuation & Casing)

- (NSString *)_cleanPunctuation:(NSString *)input locale:(NSLocale *)locale showWeekday:(BOOL)showWeekday {
    if (input.length == 0) {
        return input;
    }

    NSMutableString *result = [input mutableCopy];

    // Remove separator commas across scripts: ASCII ',', Arabic '،', Fullwidth '，', Ideographic '、'
    NSArray *commas = @[ @",", @"\u060C", @"\uFF0C", @"\u3001" ];
    for (NSString *comma in commas) {
        [result replaceOccurrencesOfString:comma
                                withString:@""
                                   options:0
                                     range:NSMakeRange(0, result.length)];
    }

    // Replace opening parentheses around CJK weekdays with space, remove closing parentheses
    // e.g. "12月18日(金曜日)" -> "12月18日 金曜日"
    [result replaceOccurrencesOfString:@"(" withString:@" " options:0 range:NSMakeRange(0, result.length)];
    [result replaceOccurrencesOfString:@"\uFF08" withString:@" " options:0 range:NSMakeRange(0, result.length)];
    [result replaceOccurrencesOfString:@")" withString:@"" options:0 range:NSMakeRange(0, result.length)];
    [result replaceOccurrencesOfString:@"\uFF09" withString:@"" options:0 range:NSMakeRange(0, result.length)];

    // Add a clean visual space between day character "日" and CJK full weekday when ICU concatenates them
    if (showWeekday) {
        NSString *lang = [locale objectForKey:NSLocaleLanguageCode] ?: @"";
        if ([lang hasPrefix:@"ja"] || [lang hasPrefix:@"zh"]) {
            NSArray *cjkPrefixes = @[
                @"\u65E5\u6708\u66DC\u65E5", // 日月曜日
                @"\u65E5\u706B\u66DC\u65E5", // 日火曜日
                @"\u65E5\u6C34\u66DC\u65E5", // 日水曜日
                @"\u65E5\u6728\u66DC\u65E5", // 日木曜日
                @"\u65E5\u91D1\u66DC\u65E5", // 日金曜日
                @"\u65E5\u571F\u66DC\u65E5", // 日土曜日
                @"\u65E5\u65E5\u66DC\u65E5", // 日日曜日
                @"\u65E5\u661F\u671F",       // 日星期 (Chinese)
                @"\u65E5\u9031"              // 日週 (Traditional Chinese)
            ];
            for (NSString *seq in cjkPrefixes) {
                NSRange found = [result rangeOfString:seq];
                if (found.location != NSNotFound) {
                    [result insertString:@" " atIndex:found.location + 1];
                    break;
                }
            }
        }
    }

    // Collapse multiple consecutive spaces into one and trim
    while ([result rangeOfString:@"  "].location != NSNotFound) {
        [result replaceOccurrencesOfString:@"  "
                                withString:@" "
                                   options:0
                                     range:NSMakeRange(0, result.length)];
    }

    return [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)_capitalizeFirstGrapheme:(NSString *)str locale:(NSLocale *)locale {
    if (str.length == 0) {
        return str;
    }
    NSRange firstRange = [str rangeOfComposedCharacterSequenceAtIndex:0];
    NSString *first = [[str substringWithRange:firstRange] uppercaseStringWithLocale:locale];
    return [str stringByReplacingCharactersInRange:firstRange withString:first];
}

- (NSString *)_capitalizeHyphenatedToken:(NSString *)token locale:(NSLocale *)locale {
    if (token.length == 0) {
        return token;
    }
    NSArray *parts = [token componentsSeparatedByString:@"-"];
    NSMutableArray *capitalized = [NSMutableArray arrayWithCapacity:parts.count];
    for (NSString *part in parts) {
        [capitalized addObject:[self _capitalizeFirstGrapheme:part locale:locale]];
    }
    return [capitalized componentsJoinedByString:@"-"];
}

- (NSString *)_applyCapitalization:(NSString *)input
                             style:(PFDCapitalizationStyle)style
                            locale:(NSLocale *)locale {
    if (input.length == 0 || style == PFDCapitalizationNative) {
        return input;
    }

    if (style == PFDCapitalizationSentence) {
        return [self _capitalizeFirstGrapheme:input locale:locale];
    }

    if (style == PFDCapitalizationWeekdayTitle) {
        // Capitalizes the first token including hyphenated weekday words
        // e.g. "sexta-feira 18 de dezembro" -> "Sexta-Feira 18 de dezembro"
        NSRange firstSpace = [input rangeOfString:@" "];
        if (firstSpace.location == NSNotFound) {
            return [self _capitalizeHyphenatedToken:input locale:locale];
        }
        NSString *firstToken = [input substringToIndex:firstSpace.location];
        NSString *rest = [input substringFromIndex:firstSpace.location];
        return [[self _capitalizeHyphenatedToken:firstToken locale:locale] stringByAppendingString:rest];
    }

    // PFDCapitalizationTitle: capitalize words & hyphen parts while keeping date prepositions lowercase
    static NSSet *connectors = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        connectors = [NSSet setWithArray:@[
            @"de", @"del", @"da", @"do", @"dos", @"das",
            @"di", @"du", @"des", @"of", @"el", @"la", @"le",
            @"y", @"e", @"en", @"a", @"em", @"in", @"on",
            @"\u0432", @"\u0438" // Russian в, и
        ]];
    });

    NSArray *words = [input componentsSeparatedByString:@" "];
    NSMutableArray *outWords = [NSMutableArray arrayWithCapacity:words.count];
    for (NSUInteger i = 0; i < words.count; i++) {
        NSString *word = words[i];
        if (word.length == 0) {
            continue;
        }
        NSString *lower = [word lowercaseStringWithLocale:locale];
        if (i > 0 && [connectors containsObject:lower]) {
            [outWords addObject:word];
        } else {
            [outWords addObject:[self _capitalizeHyphenatedToken:word locale:locale]];
        }
    }
    return [outWords componentsJoinedByString:@" "];
}

#pragma mark - Public API

- (NSString *)formattedDateForDate:(NSDate *)date {
    return [self formattedDateForDate:date preferences:[PFDPreferences sharedPreferences]];
}

- (NSString *)formattedDateForDate:(NSDate *)date preferences:(PFDPreferences *)prefs {
    if (!date) {
        date = [NSDate date];
    }
    if (!prefs) {
        prefs = [PFDPreferences sharedPreferences];
    }

    NSString *raw = nil;
    NSLocale *locale = nil;
    @synchronized (self) {
        [self _ensureFormatterForPreferences:prefs];
        raw = [self.cachedDateFormatter stringFromDate:date];
        locale = self.cachedLocale;
    }

    if (raw.length == 0) {
        return @"";
    }

    NSString *processed = raw;
    if (prefs.stripCommas) {
        processed = [self _cleanPunctuation:processed locale:locale showWeekday:prefs.showWeekday];
    }

    processed = [self _applyCapitalization:processed style:prefs.capitalizationStyle locale:locale];
    return processed;
}

- (NSString *)formattedModernDateForDate:(NSDate *)date preferences:(PFDPreferences *)prefs {
    if (!prefs) {
        prefs = [PFDPreferences sharedPreferences];
    }
    NSString *fullDate = [self formattedDateForDate:date preferences:prefs];
    if (fullDate.length == 0) {
        return @"";
    }

    NSString *prefix = nil;
    switch (prefs.legacySeparatorStyle) {
        case PFDLegacySeparatorMiddleDot:
            prefix = @"\u00B7 ";
            break;
        case PFDLegacySeparatorEmDash:
            prefix = @"\u2014 ";
            break;
        case PFDLegacySeparatorPipe:
            prefix = @"| ";
            break;
        case PFDLegacySeparatorDoubleSpace:
        case PFDLegacySeparatorSingleSpace:
        default:
            return fullDate;
    }

    NSLocale *locale = [self _resolvedLocaleForPreferences:prefs];
    NSString *langCode = [locale objectForKey:NSLocaleLanguageCode] ?: @"";
    BOOL isRTL = ([NSLocale characterDirectionForLanguage:langCode] == NSLocaleLanguageDirectionRightToLeft);
    if (isRTL) {
        return [NSString stringWithFormat:@"\u200F%@%@", prefix, fullDate];
    }
    return [NSString stringWithFormat:@"%@%@", prefix, fullDate];
}

- (NSString *)formattedLegacyTimeAndDateWithRawTime:(NSString *)rawTime
                                               date:(NSDate *)date
                                        preferences:(PFDPreferences *)prefs {
    if (!prefs) {
        prefs = [PFDPreferences sharedPreferences];
    }
    NSString *fullDate = [self formattedDateForDate:date preferences:prefs];
    if (fullDate.length == 0) {
        return rawTime ?: @"";
    }
    if (rawTime.length == 0) {
        return fullDate;
    }

    NSString *sep = [prefs legacySeparatorString];
    NSLocale *locale = [self _resolvedLocaleForPreferences:prefs];
    NSString *langCode = [locale objectForKey:NSLocaleLanguageCode] ?: @"";
    BOOL isRTL = ([NSLocale characterDirectionForLanguage:langCode] == NSLocaleLanguageDirectionRightToLeft);

    if (isRTL) {
        // Leading Right-To-Left Mark ensures leading-edge time + date order in RTL locales (Arabic/Hebrew)
        return [NSString stringWithFormat:@"\u200F%@%@%@", rawTime, sep, fullDate];
    }

    return [NSString stringWithFormat:@"%@%@%@", rawTime, sep, fullDate];
}

- (NSString *)formattedPreviewTimeAndDateWithPreferences:(PFDPreferences *)prefs {
    if (!prefs) {
        prefs = [PFDPreferences sharedPreferences];
    }
    NSDate *now = [NSDate date];
    NSString *timeStr = nil;
    @synchronized (self) {
        [self _ensureFormatterForPreferences:prefs];
        timeStr = [self.cachedPreviewTimeFormatter stringFromDate:now];
    }
    return [self formattedLegacyTimeAndDateWithRawTime:timeStr date:now preferences:prefs];
}

@end

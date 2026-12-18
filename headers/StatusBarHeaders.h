#ifndef PFD_STATUS_BAR_HEADERS_H
#define PFD_STATUS_BAR_HEADERS_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#pragma mark - SpringBoard (iOS 7 - 12)

@interface SBStatusBarStateAggregator : NSObject
+ (instancetype)sharedInstance;
- (void)_resetTimeItemFormatter;
- (void)_updateTimeItems;
- (void)updateStatusBarItem:(int)item;
@end

#pragma mark - Legacy UIStatusBar (iOS 7 - 11)

@interface UIStatusBarItem : NSObject
@property (nonatomic, readonly) int type;
@property (nonatomic, readonly) Class viewClass;
@property (nonatomic, readonly) int priority;
@property (nonatomic, readonly) int leftOrder;
@property (nonatomic, readonly) int rightOrder;
@property (nonatomic, readonly) NSString *indicatorName;
+ (instancetype)itemWithType:(int)type idiom:(UIUserInterfaceIdiom)idiom;
+ (BOOL)itemType:(int)type idiom:(UIUserInterfaceIdiom)idiom appearsInRegion:(int)region;
+ (BOOL)itemType:(int)type idiom:(UIUserInterfaceIdiom)idiom canBeEnabledForData:(id)data style:(id)style;
- (BOOL)appearsInRegion:(int)region;
- (BOOL)appearsOnLeft;
- (BOOL)appearsOnRight;
- (int)centerOrder;
- (NSComparisonResult)compareLeftOrder:(UIStatusBarItem *)other;
- (NSComparisonResult)compareRightOrder:(UIStatusBarItem *)other;
- (NSComparisonResult)compareCenterOrder:(UIStatusBarItem *)other;
@end

@interface UIStatusBarItemView : UIView
@property (nonatomic, readonly) UIStatusBarItem *item;
- (BOOL)updateForNewData:(id)data actions:(int)actions;
- (CGFloat)updateContentsAndWidth;
@end

@interface UIStatusBarTimeItemView : UIStatusBarItemView
- (id)contentsImage;
- (BOOL)updateForNewData:(id)data actions:(int)actions;
@end

@interface UIStatusBarForegroundView : UIView
- (void)reflowItemViews:(BOOL)animated;
@end

@interface UIStatusBar : UIView
- (void)forceUpdate:(BOOL)animated;
- (void)forceUpdateData:(BOOL)animated;
@end

#pragma mark - Modern _UIStatusBar (iOS 12)

@interface _UIStatusBarDataEntry : NSObject <NSCopying>
@property (nonatomic, getter=isEnabled) BOOL enabled;
@end

@interface _UIStatusBarDataStringEntry : _UIStatusBarDataEntry
@property (nonatomic, copy) NSString *stringValue;
+ (instancetype)entryWithStringValue:(NSString *)stringValue;
@end

@interface _UIStatusBarData : NSObject <NSCopying>
@property (nonatomic, copy) _UIStatusBarDataStringEntry *dateEntry;
@property (nonatomic, copy) _UIStatusBarDataStringEntry *timeEntry;
@property (nonatomic, copy) _UIStatusBarDataStringEntry *shortTimeEntry;
@end

@interface _UIStatusBarDataConverter : NSObject
+ (_UIStatusBarData *)convertData:(const void *)rawData fromReferenceData:(_UIStatusBarData *)referenceData;
@end

@interface _UIStatusBarStringView : UILabel
@property (nonatomic, copy) NSString *originalText;
@end

@interface _UIStatusBarDisplayItem : NSObject
@property (nonatomic, readonly) id identifier;
@end

@interface _UIStatusBarItemUpdate : NSObject
@property (nonatomic, retain) _UIStatusBarData *data;
@end

@interface _UIStatusBarTimeItem : NSObject
@property (nonatomic, retain) _UIStatusBarStringView *dateView;
@property (nonatomic, retain) _UIStatusBarStringView *timeView;
@property (nonatomic, retain) _UIStatusBarStringView *shortTimeView;
+ (id)dateDisplayIdentifier;
- (id)applyUpdate:(_UIStatusBarItemUpdate *)update toDisplayItem:(_UIStatusBarDisplayItem *)displayItem;
@end

@interface _UIStatusBar : UIView
@property (nonatomic, readonly) _UIStatusBarData *currentData;
- (void)_updateWithData:(_UIStatusBarData *)data completionHandler:(id)completionHandler;
@end

@interface UIStatusBar_Modern : UIView
@property (nonatomic, retain) _UIStatusBar *statusBar;
- (_UIStatusBarData *)_dataFromLegacyData:(const void *)rawData;
- (void)forceUpdate:(BOOL)animated;
- (void)forceUpdateData:(BOOL)animated;
@end

#endif /* PFD_STATUS_BAR_HEADERS_H */

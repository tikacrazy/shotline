#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Floating, always-on-top, borderless pinned screenshot window.
@interface PinWindow : NSObject

+ (void)pinImage:(CGImageRef)image
           scale:(CGFloat)scale
        atScreen:(nullable NSScreen *)screen
   localCocoaRect:(NSRect)localRect
         onSave:(void (^)(CGImageRef image, CGFloat scale, NSScreen * _Nullable screen))onSave
          onOCR:(void (^)(CGImageRef image, NSScreen * _Nullable screen))onOCR;

+ (NSUInteger)pinnedCount;
+ (void)closeAll;

@end

NS_ASSUME_NONNULL_END

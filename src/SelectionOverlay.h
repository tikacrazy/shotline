#import <Cocoa/Cocoa.h>
#import "ScreenCapturer.h"

NS_ASSUME_NONNULL_BEGIN

/// Full-screen borderless overlay across all connected displays for dragging a selection rect.
@interface SelectionOverlay : NSObject

+ (void)showWithScreens:(NSArray<TLCapturedScreen *> *)screens
            previousApp:(nullable NSRunningApplication *)previousApp
             completion:(void (^)(TLCapturedScreen * _Nullable selectedScreen, NSRect localCocoaRect))completion;

+ (void)cancel;

@end

NS_ASSUME_NONNULL_END

#import <Cocoa/Cocoa.h>
#import "TextRecognizer.h"

NS_ASSUME_NONNULL_BEGIN

/// Nonactivating HUD panel shown briefly after OCR completes.
/// Clicking the HUD opens a small editable preview window.
@interface ResultHUD : NSObject

+ (instancetype)shared;

- (void)showResult:(SLResult *)result onScreen:(nullable NSScreen *)screen;
- (void)hide;

@end

NS_ASSUME_NONNULL_END

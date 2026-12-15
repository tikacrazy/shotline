#import <Cocoa/Cocoa.h>
#import "TextRecognizer.h"

NS_ASSUME_NONNULL_BEGIN

/// Nonactivating HUD panel shown briefly after OCR or saving a screenshot.
@interface ResultHUD : NSObject

+ (instancetype)shared;

- (void)showResult:(SLResult *)result onScreen:(nullable NSScreen *)screen;
- (void)showSavedFileURL:(NSURL *)fileURL onScreen:(nullable NSScreen *)screen;
- (void)hide;

@end

NS_ASSUME_NONNULL_END

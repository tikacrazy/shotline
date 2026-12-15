#import <Cocoa/Cocoa.h>
#import "ScreenCapturer.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SLCaptureMode) {
    SLCaptureModeShot = 0,       // Drag/click -> interactive EditorView on overlay
    SLCaptureModeText = 1,       // Drag -> immediate OCR
    SLCaptureModeFullScreen = 2, // Immediately open EditorView on the cursor's display
};

typedef NS_ENUM(NSInteger, SLOverlayAction) {
    SLOverlayActionCancel = 0,
    SLOverlayActionSelectRegion, // Used by SLCaptureModeText
    SLOverlayActionCopyImage,
    SLOverlayActionSaveImage,
    SLOverlayActionOCRImage,
    SLOverlayActionPinImage,
};

@interface SLOverlayOutcome : NSObject
@property (nonatomic, assign) SLOverlayAction action;
@property (nonatomic, strong, nullable) SLCapturedScreen *screen;
@property (nonatomic, assign) NSRect localCocoaRect;
@property (nonatomic, assign) CGImageRef image; // retained when action is Copy/Save/OCR/Pin
@property (nonatomic, assign) CGFloat scale;
@end

/// Full-screen borderless overlay across all connected displays.
@interface SelectionOverlay : NSObject

+ (void)showWithScreens:(NSArray<SLCapturedScreen *> *)screens
                   mode:(SLCaptureMode)mode
            previousApp:(nullable NSRunningApplication *)previousApp
             completion:(void (^)(SLOverlayOutcome *outcome))completion;

+ (void)cancel;

@end

NS_ASSUME_NONNULL_END

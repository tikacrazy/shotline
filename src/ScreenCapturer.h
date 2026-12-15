#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Captured snapshot of one display in pixel coordinates.
@interface SLCapturedScreen : NSObject
@property (nonatomic, strong) NSScreen *screen;
@property (nonatomic, assign) CGDirectDisplayID displayID;
@property (nonatomic, assign) CGImageRef image; // retained, released in dealloc
/// On-screen layer-0 window rects in this screen's local Cocoa coordinates, ordered front-to-back.
@property (nonatomic, copy) NSArray<NSValue *> *windowRects;
@end

@interface ScreenCapturer : NSObject

+ (BOOL)hasPermission;
+ (void)requestPermission;
+ (void)openScreenRecordingSettings;
+ (void)relaunchApp;

/// Captures every connected display via ScreenCaptureKit, excluding Shotline's own windows.
/// Images live only in memory and are never written to disk.
+ (void)captureAllScreensExcludingPID:(pid_t)pid
                           completion:(void (^)(NSArray<SLCapturedScreen *> * _Nullable screens, NSError * _Nullable error))completion;

/// Converts a selection rect in Cocoa screen-local points (bottom-left origin)
/// into CGImage pixel coordinates (top-left origin) for an image of `pixelSize`.
+ (CGRect)pixelRectFromCocoaRect:(NSRect)cocoaRect
                      screenSize:(NSSize)screenPointsSize
                       pixelSize:(CGSize)pixelSize;

/// Returns the topmost window rect containing `localPoint`, or NSZeroRect if none.
+ (NSRect)hitTestWindowRects:(NSArray<NSValue *> *)rects atPoint:(NSPoint)localPoint;

@end

NS_ASSUME_NONNULL_END

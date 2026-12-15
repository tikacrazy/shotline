#import <Cocoa/Cocoa.h>
#import "ScreenCapturer.h"

NS_ASSUME_NONNULL_BEGIN

/// Interactive screenshot editor view inside the overlay: adjustable frame, size badge,
/// and action toolbar. Annotations are layered on top in S3.
@interface EditorView : NSView

@property (nonatomic, strong) SLCapturedScreen *captured;
@property (nonatomic, assign) NSRect selectionRect; // Cocoa view coordinates (points)

@property (nonatomic, copy, nullable) void (^onCopy)(CGImageRef image, CGFloat scale, NSRect cocoaRect);
@property (nonatomic, copy, nullable) void (^onSave)(CGImageRef image, CGFloat scale, NSRect cocoaRect);
@property (nonatomic, copy, nullable) void (^onOCR)(CGImageRef rawImage, NSRect cocoaRect);
@property (nonatomic, copy, nullable) void (^onPin)(CGImageRef image, CGFloat scale, NSRect cocoaRect);
@property (nonatomic, copy, nullable) void (^onCancel)(void);

- (instancetype)initWithFrame:(NSRect)frameRect
              capturedScreen:(SLCapturedScreen *)captured
                selectionRect:(NSRect)selectionRect;

@end

NS_ASSUME_NONNULL_END

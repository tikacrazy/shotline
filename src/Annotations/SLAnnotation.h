#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Base class for all image annotations. Coordinates are in image pixels (bottom-left Quartz origin).
@interface SLAnnotation : NSObject
@property (nonatomic, strong) NSColor *color;
@property (nonatomic, assign) CGFloat lineWidth; // in image pixels

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage;
- (BOOL)hitTest:(CGPoint)imagePoint;
- (CGRect)bounds;
@end

@interface SLLineAnnotation : SLAnnotation
@property (nonatomic, assign) CGPoint startPoint;
@property (nonatomic, assign) CGPoint endPoint;
@end

@interface SLArrowAnnotation : SLLineAnnotation
@end

@interface SLRectAnnotation : SLAnnotation
@property (nonatomic, assign) CGRect rect;
@end

@interface SLPixelateAnnotation : SLAnnotation
@property (nonatomic, assign) CGRect rect;
@property (nonatomic, assign) CGFloat blockSize; // in image pixels (e.g. 12 * scale)
@end

/// Holds a cropped source CGImage, its annotations, and an NSUndoManager.
@interface SLAnnotationDocument : NSObject
@property (nonatomic, readonly) CGImageRef sourceImage;
@property (nonatomic, readonly) NSArray<SLAnnotation *> *annotations;
@property (nonatomic, readonly) NSUndoManager *undoManager;

- (instancetype)initWithSourceImage:(CGImageRef)sourceImage;
- (void)updateSourceImage:(CGImageRef)sourceImage offsetDelta:(CGPoint)delta;

- (void)addAnnotation:(SLAnnotation *)annotation;
- (void)removeAnnotation:(SLAnnotation *)annotation;
- (nullable SLAnnotation *)hitTest:(CGPoint)imagePoint;

/// Shared rendering routine used by both on-screen preview and final image export.
- (void)drawAnnotationsInContext:(CGContextRef)ctx;
- (nullable CGImageRef)renderedImage CF_RETURNS_RETAINED;
@end

NS_ASSUME_NONNULL_END

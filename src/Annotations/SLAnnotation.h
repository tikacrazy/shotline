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
- (void)translateBy:(CGPoint)delta;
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

/// Smooth blur. It keeps only one averaged color per block, like Pixelate, and draws those
/// colors as a soft gradient, so unlike a plain Gaussian blur it can't be sharpened back.
@interface SLBlurAnnotation : SLPixelateAnnotation
@end

@interface SLFreehandAnnotation : SLAnnotation
@property (nonatomic, readonly) NSArray<NSValue *> *points; // NSValue-wrapped CGPoint
- (void)addPoint:(CGPoint)point minDistance:(CGFloat)minDistance;
@end

@interface SLHighlightAnnotation : SLFreehandAnnotation
@end

@interface SLStepAnnotation : SLAnnotation
@property (nonatomic, assign) CGPoint center;
@property (nonatomic, assign) NSInteger number;
@property (nonatomic, assign) CGFloat radius; // in image pixels
@end

@interface SLTextAnnotation : SLAnnotation
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) CGPoint origin;    // top-left in image pixels (bottom-left Quartz origin)
@property (nonatomic, assign) CGFloat fontSize;  // in image pixels
@property (nonatomic, assign) CGFloat maxWidth;  // max wrapping width in image pixels (0 = unconstrained)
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
- (void)moveAnnotation:(SLAnnotation *)annotation byDelta:(CGPoint)delta;
- (void)replaceTextAnnotation:(SLTextAnnotation *)annotation
                     withText:(NSString *)newText
                       origin:(CGPoint)newOrigin
                     fontSize:(CGFloat)newFontSize
                        color:(NSColor *)newColor;

- (NSInteger)nextStepNumber;
- (nullable SLAnnotation *)hitTest:(CGPoint)imagePoint;

/// Shared rendering routine used by both on-screen preview and final image export.
- (void)drawAnnotationsInContext:(CGContextRef)ctx;
- (nullable CGImageRef)renderedImage CF_RETURNS_RETAINED;
@end

NS_ASSUME_NONNULL_END

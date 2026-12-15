#import "SLAnnotation.h"
#include <math.h>

static CGFloat DistancePointToSegment(CGPoint p, CGPoint a, CGPoint b) {
    CGFloat dx = b.x - a.x;
    CGFloat dy = b.y - a.y;
    CGFloat lenSq = dx * dx + dy * dy;
    if (lenSq < 1e-6) {
        return hypot(p.x - a.x, p.y - a.y);
    }
    CGFloat t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq;
    t = fmax(0.0, fmin(1.0, t));
    CGFloat px = a.x + t * dx;
    CGFloat py = a.y + t * dy;
    return hypot(p.x - px, p.y - py);
}

#pragma mark - SLAnnotation

@implementation SLAnnotation

- (instancetype)init {
    self = [super init];
    if (self) {
        _color = [NSColor systemRedColor];
        _lineWidth = 4.0;
    }
    return self;
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {}
- (BOOL)hitTest:(CGPoint)imagePoint { return NO; }
- (CGRect)bounds { return CGRectZero; }

@end

#pragma mark - SLLineAnnotation

@implementation SLLineAnnotation

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, self.color.CGColor);
    CGContextSetLineWidth(ctx, self.lineWidth);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextMoveToPoint(ctx, self.startPoint.x, self.startPoint.y);
    CGContextAddLineToPoint(ctx, self.endPoint.x, self.endPoint.y);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    CGFloat tol = fmax(12.0, self.lineWidth * 2.0);
    return DistancePointToSegment(imagePoint, self.startPoint, self.endPoint) <= tol;
}

- (CGRect)bounds {
    CGFloat minX = fmin(self.startPoint.x, self.endPoint.x);
    CGFloat minY = fmin(self.startPoint.y, self.endPoint.y);
    CGFloat maxX = fmax(self.startPoint.x, self.endPoint.x);
    CGFloat maxY = fmax(self.startPoint.y, self.endPoint.y);
    return CGRectInset(CGRectMake(minX, minY, maxX - minX, maxY - minY), -self.lineWidth, -self.lineWidth);
}

@end

#pragma mark - SLArrowAnnotation

@implementation SLArrowAnnotation

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    CGFloat dx = self.endPoint.x - self.startPoint.x;
    CGFloat dy = self.endPoint.y - self.startPoint.y;
    CGFloat len = hypot(dx, dy);
    if (len < 1.0) return;

    CGFloat headLen = fmin(len * 0.65, fmax(18.0, self.lineWidth * 4.2));
    CGFloat headWidth = headLen * 0.72;
    CGFloat ux = dx / len;
    CGFloat uy = dy / len;

    // Base of the arrowhead
    CGPoint base = CGPointMake(self.endPoint.x - ux * headLen, self.endPoint.y - uy * headLen);
    // Shaft stops slightly inside the head so there's no gap
    CGPoint shaftEnd = CGPointMake(self.endPoint.x - ux * (headLen * 0.7), self.endPoint.y - uy * (headLen * 0.7));

    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, self.color.CGColor);
    CGContextSetFillColorWithColor(ctx, self.color.CGColor);
    CGContextSetLineWidth(ctx, self.lineWidth);
    CGContextSetLineCap(ctx, kCGLineCapRound);

    CGContextMoveToPoint(ctx, self.startPoint.x, self.startPoint.y);
    CGContextAddLineToPoint(ctx, shaftEnd.x, shaftEnd.y);
    CGContextStrokePath(ctx);

    CGPoint left = CGPointMake(base.x - uy * (headWidth * 0.5), base.y + ux * (headWidth * 0.5));
    CGPoint right = CGPointMake(base.x + uy * (headWidth * 0.5), base.y - ux * (headWidth * 0.5));

    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, self.endPoint.x, self.endPoint.y);
    CGContextAddLineToPoint(ctx, left.x, left.y);
    CGContextAddLineToPoint(ctx, right.x, right.y);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);

    CGContextRestoreGState(ctx);
}

@end

#pragma mark - SLRectAnnotation

@implementation SLRectAnnotation

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    CGRect r = CGRectStandardize(self.rect);
    if (r.size.width < 1 || r.size.height < 1) return;
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, self.color.CGColor);
    CGContextSetLineWidth(ctx, self.lineWidth);
    CGContextSetLineJoin(ctx, kCGLineJoinMiter);
    CGContextStrokeRect(ctx, r);
    CGContextRestoreGState(ctx);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    CGRect r = CGRectStandardize(self.rect);
    CGFloat tol = fmax(12.0, self.lineWidth * 2.0);
    CGRect outer = CGRectInset(r, -tol, -tol);
    CGRect inner = CGRectInset(r, tol, tol);
    if (!CGRectContainsPoint(outer, imagePoint)) return NO;
    if (inner.size.width > 0 && inner.size.height > 0 && CGRectContainsPoint(inner, imagePoint)) return NO;
    return YES;
}

- (CGRect)bounds {
    return CGRectInset(CGRectStandardize(self.rect), -self.lineWidth, -self.lineWidth);
}

@end

#pragma mark - SLPixelateAnnotation

@implementation SLPixelateAnnotation

- (instancetype)init {
    self = [super init];
    if (self) {
        _blockSize = 12.0;
    }
    return self;
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    if (!sourceImage) return;
    size_t imgW = CGImageGetWidth(sourceImage);
    size_t imgH = CGImageGetHeight(sourceImage);
    CGRect imgBounds = CGRectMake(0, 0, (CGFloat)imgW, (CGFloat)imgH);
    CGRect target = CGRectIntersection(CGRectIntegral(CGRectStandardize(self.rect)), imgBounds);
    if (target.size.width < 1 || target.size.height < 1) return;

    size_t block = (size_t)fmax(4.0, round(self.blockSize));
    size_t tw = (size_t)target.size.width;
    size_t th = (size_t)target.size.height;

    // Render the source region into an RGBA8 buffer (bottom-up Quartz coordinates)
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    uint8_t *buf = calloc(tw * th * 4, 1);
    if (!buf) {
        CGColorSpaceRelease(cs);
        return;
    }
    CGContextRef tmp = CGBitmapContextCreate(buf, tw, th, 8, tw * 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!tmp) {
        free(buf);
        return;
    }

    // Draw sourceImage shifted so `target` maps to (0, 0, tw, th)
    CGContextDrawImage(tmp, CGRectMake(-target.origin.x, -target.origin.y, (CGFloat)imgW, (CGFloat)imgH), sourceImage);
    CGContextRelease(tmp);

    // Replace each block x block cell with its uniform average color (zero within-block variance)
    CGContextSaveGState(ctx);
    for (size_t by = 0; by < th; by += block) {
        size_t bh = (by + block <= th) ? block : (th - by);
        for (size_t bx = 0; bx < tw; bx += block) {
            size_t bw = (bx + block <= tw) ? block : (tw - bx);
            uint64_t sumR = 0, sumG = 0, sumB = 0, sumA = 0;
            size_t count = bw * bh;
            for (size_t y = by; y < by + bh; y++) {
                // CGBitmapContext data origin is top-left in memory (row 0 = top of target)
                size_t memY = (th - 1 - y);
                const uint8_t *row = buf + (memY * tw + bx) * 4;
                for (size_t x = 0; x < bw; x++) {
                    sumR += row[x * 4 + 0];
                    sumG += row[x * 4 + 1];
                    sumB += row[x * 4 + 2];
                    sumA += row[x * 4 + 3];
                }
            }
            CGFloat r = (CGFloat)(sumR / count) / 255.0;
            CGFloat g = (CGFloat)(sumG / count) / 255.0;
            CGFloat b = (CGFloat)(sumB / count) / 255.0;
            CGFloat a = (CGFloat)(sumA / count) / 255.0;
            CGContextSetRGBFillColor(ctx, r, g, b, a);
            CGContextFillRect(ctx, CGRectMake(target.origin.x + bx, target.origin.y + by, bw, bh));
        }
    }
    CGContextRestoreGState(ctx);
    free(buf);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    return CGRectContainsPoint(CGRectStandardize(self.rect), imagePoint);
}

- (CGRect)bounds {
    return CGRectStandardize(self.rect);
}

@end

#pragma mark - SLAnnotationDocument

@implementation SLAnnotationDocument {
    CGImageRef _sourceImage;
    NSMutableArray<SLAnnotation *> *_annotations;
    NSUndoManager *_undoManager;
}

- (instancetype)initWithSourceImage:(CGImageRef)sourceImage {
    self = [super init];
    if (self) {
        _sourceImage = sourceImage ? CGImageRetain(sourceImage) : NULL;
        _annotations = [NSMutableArray array];
        _undoManager = [[NSUndoManager alloc] init];
        _undoManager.groupsByEvent = NO;
    }
    return self;
}

- (void)dealloc {
    if (_sourceImage) CGImageRelease(_sourceImage);
}

- (CGImageRef)sourceImage {
    return _sourceImage;
}

- (NSArray<SLAnnotation *> *)annotations {
    return [_annotations copy];
}

- (void)updateSourceImage:(CGImageRef)sourceImage offsetDelta:(CGPoint)delta {
    if (_sourceImage != sourceImage) {
        if (_sourceImage) CGImageRelease(_sourceImage);
        _sourceImage = sourceImage ? CGImageRetain(sourceImage) : NULL;
    }
    if (delta.x != 0 || delta.y != 0) {
        for (SLAnnotation *ann in _annotations) {
            if ([ann isKindOfClass:[SLLineAnnotation class]]) {
                SLLineAnnotation *l = (SLLineAnnotation *)ann;
                l.startPoint = CGPointMake(l.startPoint.x + delta.x, l.startPoint.y + delta.y);
                l.endPoint = CGPointMake(l.endPoint.x + delta.x, l.endPoint.y + delta.y);
            } else if ([ann isKindOfClass:[SLRectAnnotation class]]) {
                SLRectAnnotation *r = (SLRectAnnotation *)ann;
                r.rect = CGRectOffset(r.rect, delta.x, delta.y);
            } else if ([ann isKindOfClass:[SLPixelateAnnotation class]]) {
                SLPixelateAnnotation *p = (SLPixelateAnnotation *)ann;
                p.rect = CGRectOffset(p.rect, delta.x, delta.y);
            }
        }
    }
}

- (void)addAnnotation:(SLAnnotation *)annotation {
    if (!annotation) return;
    [_undoManager beginUndoGrouping];
    [_annotations addObject:annotation];
    [[_undoManager prepareWithInvocationTarget:self] removeAnnotation:annotation];
    [_undoManager endUndoGrouping];
}

- (void)removeAnnotation:(SLAnnotation *)annotation {
    if (!annotation) return;
    NSUInteger idx = [_annotations indexOfObject:annotation];
    if (idx == NSNotFound) return;
    [_undoManager beginUndoGrouping];
    [_annotations removeObjectAtIndex:idx];
    [[_undoManager prepareWithInvocationTarget:self] insertAnnotation:annotation atIndex:idx];
    [_undoManager endUndoGrouping];
}

- (void)insertAnnotation:(SLAnnotation *)annotation atIndex:(NSUInteger)index {
    NSUInteger clamped = MIN(index, _annotations.count);
    [_undoManager beginUndoGrouping];
    [_annotations insertObject:annotation atIndex:clamped];
    [[_undoManager prepareWithInvocationTarget:self] removeAnnotation:annotation];
    [_undoManager endUndoGrouping];
}

- (nullable SLAnnotation *)hitTest:(CGPoint)imagePoint {
    for (NSInteger i = (NSInteger)_annotations.count - 1; i >= 0; i--) {
        if ([_annotations[i] hitTest:imagePoint]) {
            return _annotations[i];
        }
    }
    return nil;
}

- (void)drawAnnotationsInContext:(CGContextRef)ctx {
    for (SLAnnotation *ann in _annotations) {
        [ann drawInContext:ctx sourceImage:_sourceImage];
    }
}

- (nullable CGImageRef)renderedImage CF_RETURNS_RETAINED {
    if (!_sourceImage) return NULL;
    size_t w = CGImageGetWidth(_sourceImage);
    size_t h = CGImageGetHeight(_sourceImage);
    if (w == 0 || h == 0) return NULL;

    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return NULL;

    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), _sourceImage);
    [self drawAnnotationsInContext:ctx];
    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return out;
}

@end

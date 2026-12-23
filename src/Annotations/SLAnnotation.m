#import "SLAnnotation.h"
#import <CoreText/CoreText.h>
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
- (void)translateBy:(CGPoint)delta {}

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

- (void)translateBy:(CGPoint)delta {
    self.startPoint = CGPointMake(self.startPoint.x + delta.x, self.startPoint.y + delta.y);
    self.endPoint = CGPointMake(self.endPoint.x + delta.x, self.endPoint.y + delta.y);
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

    CGPoint base = CGPointMake(self.endPoint.x - ux * headLen, self.endPoint.y - uy * headLen);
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

- (void)translateBy:(CGPoint)delta {
    self.rect = CGRectOffset(self.rect, delta.x, delta.y);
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

/// The part of the annotation inside the image, in whole pixels.
- (CGRect)targetInImage:(CGImageRef)image {
    CGRect imgBounds = CGRectMake(0, 0, CGImageGetWidth(image), CGImageGetHeight(image));
    return CGRectIntersection(CGRectIntegral(CGRectStandardize(self.rect)), imgBounds);
}

- (size_t)blockPixels {
    return (size_t)fmax(4.0, round(self.blockSize));
}

/// Average RGBA of every block in `target`, row by row from the bottom left. Free the result.
- (nullable uint8_t *)copyBlockAveragesOfImage:(CGImageRef)image target:(CGRect)target
                                       columns:(size_t *)outCols rows:(size_t *)outRows {
    if (target.size.width < 1 || target.size.height < 1) return NULL;
    size_t block = [self blockPixels];
    size_t tw = (size_t)target.size.width, th = (size_t)target.size.height;
    size_t cols = (tw + block - 1) / block, rows = (th + block - 1) / block;

    uint8_t *buf = calloc(tw * th, 4);
    uint8_t *avg = calloc(cols * rows, 4);
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef tmp = (buf && avg) ? CGBitmapContextCreate(buf, tw, th, 8, tw * 4, cs,
                                                            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big) : NULL;
    CGColorSpaceRelease(cs);
    if (!tmp) {
        free(buf);
        free(avg);
        return NULL;
    }
    CGContextDrawImage(tmp, CGRectMake(-target.origin.x, -target.origin.y,
                                       CGImageGetWidth(image), CGImageGetHeight(image)), image);
    CGContextRelease(tmp);

    for (size_t r = 0; r < rows; r++) {
        size_t by = r * block, bh = MIN(block, th - by);
        for (size_t c = 0; c < cols; c++) {
            size_t bx = c * block, bw = MIN(block, tw - bx);
            uint64_t sum[4] = {0};
            for (size_t y = by; y < by + bh; y++) {
                const uint8_t *px = buf + ((th - 1 - y) * tw + bx) * 4; // bitmap rows go top-down
                for (size_t x = 0; x < bw * 4; x++) sum[x & 3] += px[x];
            }
            for (int k = 0; k < 4; k++) avg[(r * cols + c) * 4 + k] = (uint8_t)(sum[k] / (bw * bh));
        }
    }
    free(buf);
    *outCols = cols;
    *outRows = rows;
    return avg;
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    if (!sourceImage) return;
    CGRect target = [self targetInImage:sourceImage];
    size_t cols = 0, rows = 0, block = [self blockPixels];
    uint8_t *avg = [self copyBlockAveragesOfImage:sourceImage target:target columns:&cols rows:&rows];
    if (!avg) return;

    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, target);
    for (size_t r = 0; r < rows; r++) {
        for (size_t c = 0; c < cols; c++) {
            const uint8_t *p = avg + (r * cols + c) * 4;
            CGContextSetRGBFillColor(ctx, p[0] / 255.0, p[1] / 255.0, p[2] / 255.0, p[3] / 255.0);
            CGContextFillRect(ctx, CGRectMake(target.origin.x + c * block, target.origin.y + r * block, block, block));
        }
    }
    CGContextRestoreGState(ctx);
    free(avg);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    return CGRectContainsPoint(CGRectStandardize(self.rect), imagePoint);
}

- (CGRect)bounds {
    return CGRectStandardize(self.rect);
}

- (void)translateBy:(CGPoint)delta {
    self.rect = CGRectOffset(self.rect, delta.x, delta.y);
}

@end

#pragma mark - SLFreehandAnnotation

@implementation SLFreehandAnnotation {
    NSMutableArray<NSValue *> *_points;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _points = [NSMutableArray array];
    }
    return self;
}

- (NSArray<NSValue *> *)points {
    return [_points copy];
}

- (void)addPoint:(CGPoint)point minDistance:(CGFloat)minDistance {
    if (_points.count > 0 && minDistance > 0) {
        CGPoint last = _points.lastObject.pointValue;
        if (hypot(point.x - last.x, point.y - last.y) < minDistance) {
            return;
        }
    }
    [_points addObject:[NSValue valueWithPoint:point]];
}

- (void)buildPathInContext:(CGContextRef)ctx {
    NSUInteger n = _points.count;
    if (n == 0) return;

    CGPoint p0 = _points[0].pointValue;
    CGContextMoveToPoint(ctx, p0.x, p0.y);
    if (n == 1) {
        CGContextAddLineToPoint(ctx, p0.x + 0.1, p0.y + 0.1);
        return;
    }
    if (n == 2) {
        CGPoint p1 = _points[1].pointValue;
        CGContextAddLineToPoint(ctx, p1.x, p1.y);
        return;
    }
    for (NSUInteger i = 1; i < n - 1; i++) {
        CGPoint pi = _points[i].pointValue;
        CGPoint pnext = _points[i + 1].pointValue;
        CGPoint mid = CGPointMake(0.5 * (pi.x + pnext.x), 0.5 * (pi.y + pnext.y));
        CGContextAddQuadCurveToPoint(ctx, pi.x, pi.y, mid.x, mid.y);
    }
    CGPoint last = _points[n - 1].pointValue;
    CGContextAddLineToPoint(ctx, last.x, last.y);
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    if (_points.count == 0) return;
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, self.color.CGColor);
    CGContextSetLineWidth(ctx, self.lineWidth);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextBeginPath(ctx);
    [self buildPathInContext:ctx];
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    if (_points.count == 0) return NO;
    CGFloat tol = fmax(12.0, self.lineWidth * 1.5);
    if (_points.count == 1) {
        CGPoint p = _points[0].pointValue;
        return hypot(imagePoint.x - p.x, imagePoint.y - p.y) <= tol;
    }
    for (NSUInteger i = 0; i < _points.count - 1; i++) {
        if (DistancePointToSegment(imagePoint, _points[i].pointValue, _points[i + 1].pointValue) <= tol) {
            return YES;
        }
    }
    return NO;
}

- (CGRect)bounds {
    if (_points.count == 0) return CGRectZero;
    CGPoint p0 = _points[0].pointValue;
    CGFloat minX = p0.x, maxX = p0.x, minY = p0.y, maxY = p0.y;
    for (NSValue *v in _points) {
        CGPoint p = v.pointValue;
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
    }
    return CGRectInset(CGRectMake(minX, minY, maxX - minX, maxY - minY), -self.lineWidth, -self.lineWidth);
}

- (void)translateBy:(CGPoint)delta {
    for (NSUInteger i = 0; i < _points.count; i++) {
        CGPoint p = _points[i].pointValue;
        _points[i] = [NSValue valueWithPoint:CGPointMake(p.x + delta.x, p.y + delta.y)];
    }
}

@end

#pragma mark - SLHighlightAnnotation

@implementation SLHighlightAnnotation

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    if (self.points.count == 0) return;
    CGContextSaveGState(ctx);
    CGColorRef base = self.color.CGColor;
    CGColorRef semi = CGColorCreateCopyWithAlpha(base, 0.40);
    CGContextSetStrokeColorWithColor(ctx, semi ?: base);
    if (semi) CGColorRelease(semi);
    CGContextSetLineWidth(ctx, self.lineWidth * 4.0);
    CGContextSetLineCap(ctx, kCGLineCapSquare);
    CGContextSetLineJoin(ctx, kCGLineJoinBevel);
    CGContextSetBlendMode(ctx, kCGBlendModeMultiply);
    CGContextBeginPath(ctx);
    [self buildPathInContext:ctx];
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    NSArray<NSValue *> *pts = self.points;
    if (pts.count == 0) return NO;
    CGFloat tol = fmax(14.0, self.lineWidth * 2.2);
    if (pts.count == 1) {
        CGPoint p = pts[0].pointValue;
        return hypot(imagePoint.x - p.x, imagePoint.y - p.y) <= tol;
    }
    for (NSUInteger i = 0; i < pts.count - 1; i++) {
        if (DistancePointToSegment(imagePoint, pts[i].pointValue, pts[i + 1].pointValue) <= tol) {
            return YES;
        }
    }
    return NO;
}

- (CGRect)bounds {
    CGRect b = [super bounds];
    return CGRectInset(b, -self.lineWidth * 1.5, -self.lineWidth * 1.5);
}

@end

#pragma mark - SLStepAnnotation

@implementation SLStepAnnotation

- (instancetype)init {
    self = [super init];
    if (self) {
        _number = 1;
        _radius = 28.0;
    }
    return self;
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    CGFloat r = self.radius;
    CGRect circle = CGRectMake(self.center.x - r, self.center.y - r, r * 2.0, r * 2.0);

    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, self.color.CGColor);
    CGContextFillEllipseInRect(ctx, circle);

    // Pick white or black text based on perceived luminance of background color
    NSColor *srgb = [self.color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: self.color;
    CGFloat lum = 0.299 * srgb.redComponent + 0.587 * srgb.greenComponent + 0.114 * srgb.blueComponent;
    NSColor *textColor = (lum > 0.62) ? [NSColor blackColor] : [NSColor whiteColor];

    CGContextSetStrokeColorWithColor(ctx, (lum > 0.62 ? [NSColor colorWithWhite:0 alpha:0.25] : [NSColor colorWithWhite:1 alpha:0.35]).CGColor);
    CGContextSetLineWidth(ctx, fmax(1.5, r * 0.08));
    CGContextStrokeEllipseInRect(ctx, circle);

    NSString *label = [NSString stringWithFormat:@"%ld", (long)self.number];
    CTFontRef font = CTFontCreateWithName(CFSTR("SFProText-Bold"), r * 1.05, NULL);
    if (!font) font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, r * 1.05, NULL);
    NSDictionary *attrs = @{
        (__bridge NSString *)kCTFontAttributeName: (__bridge id)font,
        (__bridge NSString *)kCTForegroundColorAttributeName: (__bridge id)textColor.CGColor,
    };
    CFAttributedStringRef attrStr = CFAttributedStringCreate(kCFAllocatorDefault, (__bridge CFStringRef)label, (__bridge CFDictionaryRef)attrs);
    CTLineRef line = CTLineCreateWithAttributedString(attrStr);
    CGRect lineBounds = CTLineGetBoundsWithOptions(line, kCTLineBoundsUseOpticalBounds);

    CGFloat tx = self.center.x - CGRectGetMidX(lineBounds);
    CGFloat ty = self.center.y - CGRectGetMidY(lineBounds);
    CGContextSetTextPosition(ctx, tx, ty);
    CTLineDraw(line, ctx);

    CFRelease(line);
    CFRelease(attrStr);
    if (font) CFRelease(font);
    CGContextRestoreGState(ctx);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    return hypot(imagePoint.x - self.center.x, imagePoint.y - self.center.y) <= (self.radius + 6.0);
}

- (CGRect)bounds {
    CGFloat r = self.radius;
    return CGRectMake(self.center.x - r, self.center.y - r, r * 2.0, r * 2.0);
}

- (void)translateBy:(CGPoint)delta {
    self.center = CGPointMake(self.center.x + delta.x, self.center.y + delta.y);
}

@end

#pragma mark - SLTextAnnotation

@implementation SLTextAnnotation

- (instancetype)init {
    self = [super init];
    if (self) {
        _text = @"";
        _fontSize = 36.0;
        _maxWidth = 0;
    }
    return self;
}

- (CTFramesetterRef)newFramesetterWithStroke:(BOOL)isStroke strokeWidth:(CGFloat)strokeWidth CF_RETURNS_RETAINED {
    CTFontRef font = CTFontCreateWithName(CFSTR("HelveticaNeue-Bold"), self.fontSize, NULL);
    if (!font) font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, self.fontSize, NULL);

    NSColor *srgb = [self.color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: self.color;
    CGFloat lum = 0.299 * srgb.redComponent + 0.587 * srgb.greenComponent + 0.114 * srgb.blueComponent;
    NSColor *outlineColor = (lum < 0.35) ? [NSColor whiteColor] : [NSColor blackColor];

    NSMutableDictionary *attrs = [@{
        (__bridge NSString *)kCTFontAttributeName: (__bridge id)font,
        (__bridge NSString *)kCTForegroundColorAttributeName: (__bridge id)(isStroke ? outlineColor.CGColor : self.color.CGColor),
    } mutableCopy];
    if (isStroke) {
        attrs[(__bridge NSString *)kCTStrokeWidthAttributeName] = @(strokeWidth);
        attrs[(__bridge NSString *)kCTStrokeColorAttributeName] = (__bridge id)outlineColor.CGColor;
    }

    CFAttributedStringRef attrStr = CFAttributedStringCreate(kCFAllocatorDefault, (__bridge CFStringRef)(self.text ?: @""), (__bridge CFDictionaryRef)attrs);
    CTFramesetterRef fs = CTFramesetterCreateWithAttributedString(attrStr);
    CFRelease(attrStr);
    if (font) CFRelease(font);
    return fs;
}

- (CGSize)measuredTextSizeWithFramesetter:(CTFramesetterRef)fs {
    CGFloat limitW = (self.maxWidth > 20) ? self.maxWidth : 10000.0;
    CGSize sz = CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRangeMake(0, 0), NULL, CGSizeMake(limitW, 10000.0), NULL);
    return CGSizeMake(ceil(sz.width) + 6.0, ceil(sz.height) + 4.0);
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    if (self.text.length == 0) return;

    CTFramesetterRef strokeFS = [self newFramesetterWithStroke:YES strokeWidth:8.0];
    CTFramesetterRef fillFS = [self newFramesetterWithStroke:NO strokeWidth:0];
    CGSize sz = [self measuredTextSizeWithFramesetter:fillFS];

    // self.origin is top-left in Quartz coordinates -> frame box goes downward from origin.y
    CGRect box = CGRectMake(self.origin.x, self.origin.y - sz.height, sz.width, sz.height);
    CGPathRef path = CGPathCreateWithRect(box, NULL);

    CTFrameRef strokeFrame = CTFramesetterCreateFrame(strokeFS, CFRangeMake(0, 0), path, NULL);
    CTFrameRef fillFrame = CTFramesetterCreateFrame(fillFS, CFRangeMake(0, 0), path, NULL);

    CGContextSaveGState(ctx);
    CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
    CTFrameDraw(strokeFrame, ctx);
    CTFrameDraw(fillFrame, ctx);
    CGContextRestoreGState(ctx);

    CFRelease(strokeFrame);
    CFRelease(fillFrame);
    CGPathRelease(path);
    CFRelease(strokeFS);
    CFRelease(fillFS);
}

- (BOOL)hitTest:(CGPoint)imagePoint {
    return CGRectContainsPoint(CGRectInset([self bounds], -6, -6), imagePoint);
}

- (CGRect)bounds {
    if (self.text.length == 0) return CGRectMake(self.origin.x, self.origin.y - self.fontSize, 20, self.fontSize);
    CTFramesetterRef fs = [self newFramesetterWithStroke:NO strokeWidth:0];
    CGSize sz = [self measuredTextSizeWithFramesetter:fs];
    CFRelease(fs);
    return CGRectMake(self.origin.x, self.origin.y - sz.height, sz.width, sz.height);
}

- (void)translateBy:(CGPoint)delta {
    self.origin = CGPointMake(self.origin.x + delta.x, self.origin.y + delta.y);
}

@end

#pragma mark - SLBlurAnnotation

@implementation SLBlurAnnotation {
    // The view redraws on every mouse move, so keep the last result.
    CGImageRef _blurred, _cachedSource;
    CGRect _cachedTarget;
    CGFloat _cachedBlock;
}

- (void)dealloc {
    CGImageRelease(_blurred);
    CGImageRelease(_cachedSource);
}

/// The block averages, smoothed and with a one-block border that repeats the edges.
- (nullable CGImageRef)createBlurredGridOfImage:(CGImageRef)image target:(CGRect)target CF_RETURNS_RETAINED {
    size_t cols = 0, rows = 0;
    uint8_t *avg = [self copyBlockAveragesOfImage:image target:target columns:&cols rows:&rows];
    if (!avg) return NULL;

    size_t w = cols + 2, h = rows + 2;
    NSMutableData *out = [NSMutableData dataWithLength:w * h * 4];
    uint8_t *dst = out.mutableBytes;
    static const int kernel[3] = {1, 2, 1};
    for (size_t y = 0; y < h; y++) {
        for (size_t x = 0; x < w; x++) {
            int sum[4] = {0};
            for (int dy = -1; dy <= 1; dy++) {
                for (int dx = -1; dx <= 1; dx++) {
                    long c = MAX(0, MIN((long)cols - 1, (long)x - 1 + dx));
                    long r = MAX(0, MIN((long)rows - 1, (long)y - 1 + dy));
                    int weight = kernel[dx + 1] * kernel[dy + 1];
                    for (int k = 0; k < 4; k++) sum[k] += weight * avg[(r * (long)cols + c) * 4 + k];
                }
            }
            uint8_t *p = dst + ((h - 1 - y) * w + x) * 4;
            for (int k = 0; k < 4; k++) p[k] = (uint8_t)(sum[k] / 16);
        }
    }
    free(avg);

    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)out);
    CGImageRef grid = CGImageCreate(w, h, 8, 32, w * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big,
                                    provider, NULL, true, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(cs);
    return grid;
}

- (void)drawInContext:(CGContextRef)ctx sourceImage:(CGImageRef)sourceImage {
    if (!sourceImage) return;
    CGRect target = [self targetInImage:sourceImage];
    if (target.size.width < 1 || target.size.height < 1) return;

    if (!_blurred || _cachedSource != sourceImage || !CGRectEqualToRect(_cachedTarget, target) || _cachedBlock != self.blockSize) {
        CGImageRelease(_blurred);
        _blurred = [self createBlurredGridOfImage:sourceImage target:target];
        CGImageRetain(sourceImage);
        CGImageRelease(_cachedSource);
        _cachedSource = sourceImage;
        _cachedTarget = target;
        _cachedBlock = self.blockSize;
    }
    if (!_blurred) return;

    CGFloat block = [self blockPixels];
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, target);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(target.origin.x - block, target.origin.y - block,
                                       CGImageGetWidth(_blurred) * block, CGImageGetHeight(_blurred) * block), _blurred);
    CGContextRestoreGState(ctx);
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
            [ann translateBy:delta];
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

- (void)moveAnnotation:(SLAnnotation *)annotation byDelta:(CGPoint)delta {
    if (!annotation || (fabs(delta.x) < 0.01 && fabs(delta.y) < 0.01)) return;
    [_undoManager beginUndoGrouping];
    [annotation translateBy:delta];
    [[_undoManager prepareWithInvocationTarget:self] moveAnnotation:annotation byDelta:CGPointMake(-delta.x, -delta.y)];
    [_undoManager endUndoGrouping];
}

- (void)replaceTextAnnotation:(SLTextAnnotation *)annotation
                     withText:(NSString *)newText
                       origin:(CGPoint)newOrigin
                     fontSize:(CGFloat)newFontSize
                        color:(NSColor *)newColor {
    if (!annotation) return;
    NSString *oldText = [annotation.text copy];
    CGPoint oldOrigin = annotation.origin;
    CGFloat oldFontSize = annotation.fontSize;
    NSColor *oldColor = annotation.color;

    [_undoManager beginUndoGrouping];
    annotation.text = newText ?: @"";
    annotation.origin = newOrigin;
    annotation.fontSize = newFontSize;
    annotation.color = newColor;
    [[_undoManager prepareWithInvocationTarget:self] replaceTextAnnotation:annotation
                                                                   withText:oldText
                                                                     origin:oldOrigin
                                                                   fontSize:oldFontSize
                                                                      color:oldColor];
    [_undoManager endUndoGrouping];
}

- (NSInteger)nextStepNumber {
    NSInteger maxNum = 0;
    for (SLAnnotation *ann in _annotations) {
        if ([ann isKindOfClass:[SLStepAnnotation class]]) {
            NSInteger n = ((SLStepAnnotation *)ann).number;
            if (n > maxNum) maxNum = n;
        }
    }
    return maxNum + 1;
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

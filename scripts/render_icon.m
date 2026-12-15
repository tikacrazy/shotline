// Draws the 1024x1024 Shotline icon: a screenshot viewfinder frame with an annotation arrow inside,
// on the violet-indigo gradient (139,92,246 -> 67,56,202).
// Build and run: clang -fobjc-arc -framework Cocoa scripts/render_icon.m -o /tmp/render_icon && /tmp/render_icon docs/icon.png
// Then: scripts/make_icns.sh docs/icon.png
#import <Cocoa/Cocoa.h>

static NSColor *C(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [NSColor colorWithSRGBRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:a];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        const CGFloat S = 1024;
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:S pixelsHigh:S
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];

        // Rounded-square background
        NSBezierPath *body = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100, 100, 824, 824) xRadius:185 yRadius:185];
        NSShadow *sh = [NSShadow new];
        sh.shadowColor = [NSColor colorWithWhite:0 alpha:0.35];
        sh.shadowBlurRadius = 28;
        sh.shadowOffset = NSMakeSize(0, -12);
        [NSGraphicsContext saveGraphicsState];
        [sh set];
        [C(109, 40, 217, 1) setFill];
        [body fill];
        [NSGraphicsContext restoreGraphicsState];

        [[[NSGradient alloc] initWithStartingColor:C(139, 92, 246, 1) endingColor:C(67, 56, 202, 1)] drawInBezierPath:body angle:-60];
        [C(255, 255, 255, 0.14) setStroke];
        body.lineWidth = 3;
        [body stroke];

        [NSGraphicsContext saveGraphicsState];
        [body addClip];

        // Subtle captured region highlight
        NSRect region = NSMakeRect(240, 240, 544, 544);
        [C(255, 255, 255, 0.10) setFill];
        [[NSBezierPath bezierPathWithRoundedRect:region xRadius:44 yRadius:44] fill];

        NSShadow *fgShadow = [NSShadow new];
        fgShadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.25];
        fgShadow.shadowBlurRadius = 14;
        fgShadow.shadowOffset = NSMakeSize(0, -6);

        [NSGraphicsContext saveGraphicsState];
        [fgShadow set];
        [C(255, 255, 255, 0.96) setStroke];

        CGFloat left = 240, right = 784, bottom = 240, top = 784;
        CGFloat arm = 112;
        CGFloat r = 44;

        NSBezierPath *corners = [NSBezierPath bezierPath];
        corners.lineWidth = 42;
        corners.lineCapStyle = NSLineCapStyleRound;
        corners.lineJoinStyle = NSLineJoinStyleRound;

        // Top-left
        [corners moveToPoint:NSMakePoint(left, top - arm)];
        [corners lineToPoint:NSMakePoint(left, top - r)];
        [corners curveToPoint:NSMakePoint(left + r, top) controlPoint1:NSMakePoint(left, top) controlPoint2:NSMakePoint(left, top)];
        [corners lineToPoint:NSMakePoint(left + arm, top)];

        // Top-right
        [corners moveToPoint:NSMakePoint(right - arm, top)];
        [corners lineToPoint:NSMakePoint(right - r, top)];
        [corners curveToPoint:NSMakePoint(right, top - r) controlPoint1:NSMakePoint(right, top) controlPoint2:NSMakePoint(right, top)];
        [corners lineToPoint:NSMakePoint(right, top - arm)];

        // Bottom-right
        [corners moveToPoint:NSMakePoint(right, bottom + arm)];
        [corners lineToPoint:NSMakePoint(right, bottom + r)];
        [corners curveToPoint:NSMakePoint(right - r, bottom) controlPoint1:NSMakePoint(right, bottom) controlPoint2:NSMakePoint(right, bottom)];
        [corners lineToPoint:NSMakePoint(right - arm, bottom)];

        // Bottom-left
        [corners moveToPoint:NSMakePoint(left + arm, bottom)];
        [corners lineToPoint:NSMakePoint(left + r, bottom)];
        [corners curveToPoint:NSMakePoint(left, bottom + r) controlPoint1:NSMakePoint(left, bottom) controlPoint2:NSMakePoint(left, bottom)];
        [corners lineToPoint:NSMakePoint(left, bottom + arm)];

        [corners stroke];

        // Small annotation rectangle + diagonal arrow inside the viewfinder
        [C(255, 255, 255, 0.45) setStroke];
        NSBezierPath *miniRect = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(340, 340, 200, 140) xRadius:18 yRadius:18];
        miniRect.lineWidth = 22;
        [miniRect stroke];

        // Bold annotation arrow pointing from bottom-left toward top-right
        NSPoint start = NSMakePoint(390, 390);
        NSPoint end = NSMakePoint(668, 668);
        CGFloat dx = end.x - start.x;
        CGFloat dy = end.y - start.y;
        CGFloat len = hypot(dx, dy);
        CGFloat ux = dx / len, uy = dy / len;
        CGFloat headLen = 115, headW = 92;
        NSPoint base = NSMakePoint(end.x - ux * headLen, end.y - uy * headLen);
        NSPoint shaftEnd = NSMakePoint(end.x - ux * (headLen * 0.65), end.y - uy * (headLen * 0.65));

        [C(255, 255, 255, 0.98) setStroke];
        [C(255, 255, 255, 0.98) setFill];
        NSBezierPath *shaft = [NSBezierPath bezierPath];
        shaft.lineWidth = 36;
        shaft.lineCapStyle = NSLineCapStyleRound;
        [shaft moveToPoint:start];
        [shaft lineToPoint:shaftEnd];
        [shaft stroke];

        NSBezierPath *head = [NSBezierPath bezierPath];
        [head moveToPoint:end];
        [head lineToPoint:NSMakePoint(base.x - uy * (headW * 0.5), base.y + ux * (headW * 0.5))];
        [head lineToPoint:NSMakePoint(base.x + uy * (headW * 0.5), base.y - ux * (headW * 0.5))];
        [head closePath];
        [head fill];

        [NSGraphicsContext restoreGraphicsState];
        [NSGraphicsContext restoreGraphicsState];
        [NSGraphicsContext restoreGraphicsState];
        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:[NSString stringWithUTF8String:argc > 1 ? argv[1] : "icon.png"] atomically:YES];
    }
    return 0;
}

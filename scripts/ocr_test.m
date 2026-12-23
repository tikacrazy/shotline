#import <Cocoa/Cocoa.h>
#import <CoreImage/CoreImage.h>
#import "../src/TextRecognizer.h"
#import "../src/ScreenCapturer.h"
#import "../src/ImageExporter.h"
#import "../src/Annotations/SLAnnotation.h"
#import <ImageIO/ImageIO.h>

static CGImageRef RenderTextImage(NSString *text, NSFont *font, NSColor *fg, NSColor *bg, CGSize size) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:(NSInteger)size.width
                      pixelsHigh:(NSInteger)size.height
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];

    [bg setFill];
    NSRectFill(NSMakeRect(0, 0, size.width, size.height));

    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.lineSpacing = 4;
    NSDictionary *attrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: fg,
        NSParagraphStyleAttributeName: ps,
    };
    [text drawInRect:NSMakeRect(20, 20, size.width - 40, size.height - 40) withAttributes:attrs];

    [NSGraphicsContext restoreGraphicsState];
    return CGImageRetain([rep CGImage]);
}

static CGImageRef RenderQRImage(NSString *payload) {
    CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [filter setValue:[payload dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *ci = filter.outputImage;
    CIImage *scaled = [ci imageByApplyingTransform:CGAffineTransformMakeScale(8, 8)];

    // Put white quiet zone around QR code
    CGRect extent = scaled.extent;
    CGSize size = CGSizeMake(extent.size.width + 40, extent.size.height + 40);
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)size.width, (size_t)size.height, 8, (size_t)size.width * 4,
                                             cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));

    CIContext *ciCtx = [CIContext contextWithCGContext:ctx options:nil];
    [ciCtx drawImage:scaled inRect:CGRectMake(20, 20, extent.size.width, extent.size.height) fromRect:extent];
    CGImageRef cg = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return cg;
}

static SLResult *RunOCR(CGImageRef img, SLRecognizeOptions *opts) {
    __block SLResult *res = nil;
    __block BOOL done = NO;
    [TextRecognizer recognizeImage:img options:opts completion:^(SLResult *r) {
        res = r;
        done = YES;
    }];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10.0];
    while (!done && [[NSDate date] compare:deadline] == NSOrderedAscending) {
        [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
    return res;
}

static NSString *Normalize(NSString *s) {
    return [[s componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
            componentsJoinedByString:@" "];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSLog(@"Supported Vision languages: %@", [TextRecognizer supportedLanguageCodes]);

        int failures = 0;

        // 1. English
        {
            CGImageRef img = RenderTextImage(@"The quick brown fox jumps over the lazy dog.",
                                             [NSFont systemFontOfSize:22],
                                             [NSColor blackColor], [NSColor whiteColor],
                                             CGSizeMake(600, 120));
            SLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[English] -> %@", r.text);
            if (![r.text containsString:@"quick brown fox"]) {
                NSLog(@"FAIL: English OCR");
                failures++;
            }
        }

        // 2. Vietnamese with diacritics
        {
            SLRecognizeOptions *opts = [[SLRecognizeOptions alloc] init];
            opts.preferredLanguage = @"vi";
            CGImageRef img = RenderTextImage(@"Hôm nay trời đẹp quá, chúng ta đi dạo nhé.",
                                             [NSFont systemFontOfSize:24],
                                             [NSColor blackColor], [NSColor whiteColor],
                                             CGSizeMake(700, 120));
            SLResult *r = RunOCR(img, opts);
            CGImageRelease(img);
            NSLog(@"[Vietnamese] -> %@", r.text);
            if (![r.text containsString:@"Hôm nay"] || ![r.text containsString:@"trời"] || ![r.text containsString:@"nhé"]) {
                NSLog(@"FAIL: Vietnamese OCR");
                failures++;
            }
        }

        // 3. Multiline (keepLineBreaks = YES vs NO)
        {
            CGImageRef img = RenderTextImage(@"First line of text\nSecond line of text",
                                             [NSFont systemFontOfSize:22],
                                             [NSColor blackColor], [NSColor whiteColor],
                                             CGSizeMake(500, 140));
            SLRecognizeOptions *optsKeep = [[SLRecognizeOptions alloc] init];
            optsKeep.keepLineBreaks = YES;
            SLResult *r1 = RunOCR(img, optsKeep);

            SLRecognizeOptions *optsJoin = [[SLRecognizeOptions alloc] init];
            optsJoin.keepLineBreaks = NO;
            SLResult *r2 = RunOCR(img, optsJoin);
            CGImageRelease(img);
            NSLog(@"[Multiline keep=YES] -> %@", [r1.text stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"]);
            NSLog(@"[Multiline keep=NO]  -> %@", [r2.text stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"]);
            if (![r1.text containsString:@"\n"] || [r2.text containsString:@"\n"]) {
                NSLog(@"FAIL: Multiline joining");
                failures++;
            }
        }

        // 4. Small 11pt text
        {
            CGImageRef img = RenderTextImage(@"Small 11pt text sample",
                                             [NSFont systemFontOfSize:11],
                                             [NSColor blackColor], [NSColor whiteColor],
                                             CGSizeMake(300, 50));
            SLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[Small 11pt] -> %@", r.text);
            if (![Normalize(r.text).lowercaseString containsString:@"small"]) {
                NSLog(@"FAIL: Small 11pt OCR");
                failures++;
            }
        }

        // 5. White text on dark background
        {
            CGImageRef img = RenderTextImage(@"White text on dark",
                                             [NSFont systemFontOfSize:22],
                                             [NSColor whiteColor], [NSColor colorWithWhite:0.1 alpha:1.0],
                                             CGSizeMake(400, 100));
            SLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[White on dark] -> %@", r.text);
            if (![r.text.lowercaseString containsString:@"white text"]) {
                NSLog(@"FAIL: White on dark OCR");
                failures++;
            }
        }

        // 6. QR Code
        {
            CGImageRef img = RenderQRImage(@"https://tikacrazy.github.io/shotline");
            SLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[QR] -> %@", r.barcodes);
            if (![r.barcodes containsObject:@"https://tikacrazy.github.io/shotline"]) {
                NSLog(@"FAIL: QR code detection");
                failures++;
            }
        }

        // 7. Coordinate conversion tests (scale 1 and 2)
        {
            // Scale 1: 1920x1080 screen, top-left 200x100 rect in Cocoa is y = 980..1080
            CGRect r1 = [ScreenCapturer pixelRectFromCocoaRect:NSMakeRect(10, 980, 200, 100)
                                                    screenSize:NSMakeSize(1920, 1080)
                                                     pixelSize:CGSizeMake(1920, 1080)];
            if (!CGRectEqualToRect(r1, CGRectMake(10, 0, 200, 100))) {
                NSLog(@"FAIL: Scale 1 top-left coord conversion -> %@", NSStringFromRect(r1));
                failures++;
            }

            // Scale 2 (Retina): 1440x900 points -> 2880x1800 pixels, bottom-right 100x50 at (1340, 0)
            // In CGImage (top-left origin), y should be (900 - 50) * 2 = 1700, x = 2680, w = 200, h = 100
            CGRect r2 = [ScreenCapturer pixelRectFromCocoaRect:NSMakeRect(1340, 0, 100, 50)
                                                    screenSize:NSMakeSize(1440, 900)
                                                     pixelSize:CGSizeMake(2880, 1800)];
            if (!CGRectEqualToRect(r2, CGRectMake(2680, 1700, 200, 100))) {
                NSLog(@"FAIL: Scale 2 bottom-right coord conversion -> %@", NSStringFromRect(r2));
                failures++;
            }

            // Scale 2 center rect
            CGRect r3 = [ScreenCapturer pixelRectFromCocoaRect:NSMakeRect(100, 200, 300, 150)
                                                    screenSize:NSMakeSize(1440, 900)
                                                     pixelSize:CGSizeMake(2880, 1800)];
            if (!CGRectEqualToRect(r3, CGRectMake(200, 1100, 600, 300))) {
                NSLog(@"FAIL: Scale 2 center coord conversion -> %@", NSStringFromRect(r3));
                failures++;
            }
        }

        // 8. ImageExporter tests: filename, collision suffix, DPI 144, fallback dir
        {
            NSDate *d = [NSDate dateWithTimeIntervalSince1970:1765782202];
            NSString *fn = [ImageExporter filenameForDate:d extension:@"png"];
            if (![fn hasPrefix:@"Shotline "] || ![fn hasSuffix:@".png"]) {
                NSLog(@"FAIL: filename format -> %@", fn);
                failures++;
            }

            NSURL *tmpDir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]] isDirectory:YES];
            [[NSFileManager defaultManager] createDirectoryAtURL:tmpDir withIntermediateDirectories:YES attributes:nil error:nil];
            NSURL *u1 = [ImageExporter uniqueFileURLInDirectory:tmpDir baseDate:d extension:@"png"];
            [@"a" writeToURL:u1 atomically:YES encoding:NSUTF8StringEncoding error:nil];
            NSURL *u2 = [ImageExporter uniqueFileURLInDirectory:tmpDir baseDate:d extension:@"png"];
            if (![u2.lastPathComponent containsString:@" (2).png"]) {
                NSLog(@"FAIL: collision suffix -> %@", u2.lastPathComponent);
                failures++;
            }
            [[NSFileManager defaultManager] removeItemAtURL:tmpDir error:nil];

            // DPI 144 on scale 2 PNG
            CGImageRef img = RenderTextImage(@"DPI", [NSFont systemFontOfSize:20], [NSColor blackColor], [NSColor whiteColor], CGSizeMake(400, 300));
            NSData *png = [ImageExporter encodedDataForImage:img scale:2.0 format:@"png"];
            CGImageRelease(img);
            CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL);
            NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
            CFRelease(src);
            double dpiW = [props[(__bridge NSString *)kCGImagePropertyDPIWidth] doubleValue];
            if (fabs(dpiW - 144.0) > 0.5) {
                NSLog(@"FAIL: expected DPI 144, got %f", dpiW);
                failures++;
            }
        }

        // 9. Window hit-test (overlapping rects: topmost wins)
        {
            NSRect front = NSMakeRect(100, 100, 300, 200);
            NSRect back  = NSMakeRect(50, 50, 500, 400);
            NSArray *rects = @[
                [NSValue valueWithRect:front],
                [NSValue valueWithRect:back],
            ];
            NSRect hitOverlap = [ScreenCapturer hitTestWindowRects:rects atPoint:NSMakePoint(150, 150)];
            NSRect hitBackOnly = [ScreenCapturer hitTestWindowRects:rects atPoint:NSMakePoint(70, 70)];
            NSRect hitMiss = [ScreenCapturer hitTestWindowRects:rects atPoint:NSMakePoint(10, 10)];
            if (!NSEqualRects(hitOverlap, front) || !NSEqualRects(hitBackOnly, back) || !NSIsEmptyRect(hitMiss)) {
                NSLog(@"FAIL: Window hit-test");
                failures++;
            }
        }

        // 10. Annotation rendering + pixel check + undo/redo
        {
            // White background 400x300
            CGImageRef bg = RenderTextImage(@"", [NSFont systemFontOfSize:12], [NSColor blackColor], [NSColor whiteColor], CGSizeMake(400, 300));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:bg];
            CGImageRelease(bg);

            SLRectAnnotation *rectAnn = [[SLRectAnnotation alloc] init];
            rectAnn.color = [NSColor colorWithSRGBRed:1 green:0 blue:0 alpha:1];
            rectAnn.lineWidth = 4.0;
            rectAnn.rect = CGRectMake(50, 50, 200, 100);
            [doc addAnnotation:rectAnn];

            CGImageRef rendered = [doc renderedImage];
            if (CGImageGetWidth(rendered) != 400 || CGImageGetHeight(rendered) != 300) {
                NSLog(@"FAIL: renderedImage dimensions");
                failures++;
            }
            // Sample pixel on rect border (50, 100 in Quartz bottom-left -> row = 300 - 1 - 100 = 199, col = 50)
            // and center (150, 100 -> row = 199, col = 150)
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:rendered];
            NSColor *borderPx = [[rep colorAtX:50 y:199] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            NSColor *centerPx = [[rep colorAtX:150 y:199] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            CGImageRelease(rendered);

            if (borderPx.redComponent < 0.8 || borderPx.greenComponent > 0.2) {
                NSLog(@"FAIL: expected red border pixel, got %@", borderPx);
                failures++;
            }
            if (centerPx.redComponent < 0.9 || centerPx.greenComponent < 0.9 || centerPx.blueComponent < 0.9) {
                NSLog(@"FAIL: expected white center pixel, got %@", centerPx);
                failures++;
            }

            // Undo/Redo test: add 2 more (total 3), undo 2 -> 1, redo 1 -> 2
            SLRectAnnotation *a2 = [[SLRectAnnotation alloc] init];
            SLRectAnnotation *a3 = [[SLRectAnnotation alloc] init];
            [doc addAnnotation:a2];
            [doc addAnnotation:a3];
            if (doc.annotations.count != 3) { NSLog(@"FAIL: expected 3 annotations"); failures++; }
            [doc.undoManager undo];
            [doc.undoManager undo];
            if (doc.annotations.count != 1) { NSLog(@"FAIL: expected 1 annotation after 2 undos"); failures++; }
            [doc.undoManager redo];
            if (doc.annotations.count != 2) { NSLog(@"FAIL: expected 2 annotations after 1 redo"); failures++; }
        }

        // 11. Arrow endpoint pixel check
        {
            CGImageRef bg = RenderTextImage(@"", [NSFont systemFontOfSize:12], [NSColor blackColor], [NSColor whiteColor], CGSizeMake(200, 200));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:bg];
            CGImageRelease(bg);

            SLArrowAnnotation *arrow = [[SLArrowAnnotation alloc] init];
            arrow.color = [NSColor colorWithSRGBRed:0 green:0 blue:1 alpha:1];
            arrow.lineWidth = 6.0;
            arrow.startPoint = CGPointMake(20, 20);
            arrow.endPoint = CGPointMake(150, 150);
            [doc addAnnotation:arrow];

            CGImageRef rendered = [doc renderedImage];
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:rendered];
            // Pixel slightly inside tip (148, 148 in Quartz -> y = 200 - 1 - 148 = 51)
            NSColor *tipPx = [[rep colorAtX:148 y:51] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            CGImageRelease(rendered);
            if (tipPx.blueComponent < 0.8 || tipPx.redComponent > 0.2) {
                NSLog(@"FAIL: arrow tip pixel not blue -> %@", tipPx);
                failures++;
            }
        }

        // 12. Pixelate must destroy text & have ~0 within-block variance
        {
            CGImageRef secretImg = RenderTextImage(@"SECRET 4242 4242",
                                                   [NSFont systemFontOfSize:28],
                                                   [NSColor blackColor], [NSColor whiteColor],
                                                   CGSizeMake(440, 120));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:secretImg];
            CGImageRelease(secretImg);

            SLPixelateAnnotation *pix = [[SLPixelateAnnotation alloc] init];
            pix.rect = CGRectMake(0, 0, 440, 120);
            pix.blockSize = 14.0;
            [doc addAnnotation:pix];

            CGImageRef redacted = [doc renderedImage];
            SLResult *ocrAfter = RunOCR(redacted, nil);
            NSLog(@"[Redacted OCR] -> \"%@\"", ocrAfter.text);
            if ([ocrAfter.text containsString:@"4242"] || [ocrAfter.text.uppercaseString containsString:@"SECRET"]) {
                NSLog(@"FAIL: redacted text was still readable!");
                failures++;
            }

            // Check within-block color variance in first 14x14 block (top-left of image: x=0..13, y=0..13)
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:redacted];
            NSColor *c0 = [[rep colorAtX:2 y:2] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            NSColor *c1 = [[rep colorAtX:10 y:10] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            CGImageRelease(redacted);
            double diff = fabs(c0.redComponent - c1.redComponent) + fabs(c0.greenComponent - c1.greenComponent) + fabs(c0.blueComponent - c1.blueComponent);
            if (diff > 0.01) {
                NSLog(@"FAIL: pixelate block not uniform (diff=%f)", diff);
                failures++;
            }
        }

        // 12b. Blur must hide text, be smooth, and leave everything outside its rect alone
        {
            CGImageRef secretImg = RenderTextImage(@"SECRET 4242 4242", [NSFont systemFontOfSize:28],
                                                   [NSColor blackColor], [NSColor whiteColor], CGSizeMake(440, 120));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:secretImg];
            CGImageRelease(secretImg);
            CGImageRef before = [doc renderedImage];

            SLBlurAnnotation *blur = [[SLBlurAnnotation alloc] init];
            blur.rect = CGRectMake(0, 0, 440, 120);
            blur.blockSize = 12.0; // the weakest setting on a non-Retina display
            [doc addAnnotation:blur];
            CGImageRef blurred = [doc renderedImage];
            SLResult *ocr = RunOCR(blurred, nil);
            NSLog(@"[Blurred OCR] -> \"%@\"", ocr.text);
            if ([ocr.text containsString:@"42"] || [ocr.text.uppercaseString containsString:@"SECRET"]) {
                NSLog(@"FAIL: blurred text was still readable!");
                failures++;
            }
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:blurred];
            double maxStep = 0, minAlpha = 1;
            for (NSInteger x = 0; x < 440; x++) {
                NSColor *c = [rep colorAtX:x y:60];
                minAlpha = MIN(minAlpha, c.alphaComponent);
                if (x > 0) maxStep = MAX(maxStep, fabs(c.redComponent - [rep colorAtX:x - 1 y:60].redComponent));
            }
            if (maxStep > 0.08 || minAlpha < 0.99) {
                NSLog(@"FAIL: blur not smooth or not opaque (step=%f alpha=%f)", maxStep, minAlpha);
                failures++;
            }
            CGImageRelease(blurred);

            // Move it (also checks that the cached result is refreshed), then compare the pixels outside
            blur.rect = CGRectMake(100, 30, 101, 47);
            blurred = [doc renderedImage];
            NSBitmapImageRep *a = [[NSBitmapImageRep alloc] initWithCGImage:before];
            NSBitmapImageRep *b = [[NSBitmapImageRep alloc] initWithCGImage:blurred];
            NSInteger changedOutside = 0, changedInside = 0;
            for (NSInteger y = 0; y < 120; y++) {
                for (NSInteger x = 0; x < 440; x++) {
                    NSUInteger pa[5] = {0}, pb[5] = {0};
                    [a getPixel:pa atX:x y:y];
                    [b getPixel:pb atX:x y:y];
                    if (memcmp(pa, pb, sizeof(pa)) == 0) continue;
                    BOOL inside = x >= 100 && x < 201 && (119 - y) >= 30 && (119 - y) < 77;
                    if (inside) changedInside++; else changedOutside++;
                }
            }
            if (changedOutside != 0 || changedInside == 0) {
                NSLog(@"FAIL: blur changed %ld px outside, %ld inside", (long)changedOutside, (long)changedInside);
                failures++;
            }
            CGImageRelease(blurred);
            CGImageRelease(before);
        }

        // 12c. Copying returns right away, and the pasteboard still delivers both formats
        {
            CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef c = CGBitmapContextCreate(NULL, 3840, 2160, 8, 3840 * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
            CGColorSpaceRelease(cs);
            arc4random_buf(CGBitmapContextGetData(c), 3840 * 700 * 4); // noise is slow to compress
            CGContextSetRGBFillColor(c, 0.2, 0.4, 0.8, 1);
            CGContextFillRect(c, CGRectMake(0, 0, 3840, 1000));
            CGImageRef big = CGBitmapContextCreateImage(c);
            CGContextRelease(c);
            NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
            CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
            [ImageExporter copyImage:big scale:2 toPasteboard:pb];
            double copyMs = (CFAbsoluteTimeGetCurrent() - t) * 1000;
            NSBitmapImageRep *png = [NSBitmapImageRep imageRepWithData:[pb dataForType:NSPasteboardTypePNG] ?: [NSData data]];
            double readyMs = (CFAbsoluteTimeGetCurrent() - t) * 1000;
            NSBitmapImageRep *tiff = [NSBitmapImageRep imageRepWithData:[pb dataForType:NSPasteboardTypeTIFF] ?: [NSData data]];
            NSLog(@"[Copy 4K] returned after %.1f ms, PNG ready after %.0f ms", copyMs, readyMs);
            if (copyMs > 30 || png.pixelsWide != 3840 || png.size.width != 1920 || tiff.pixelsWide != 3840 || tiff.size.width != 1920) {
                NSLog(@"FAIL: copy (%.1f ms, png %ld/%.0f, tiff %ld/%.0f)", copyMs, (long)png.pixelsWide, png.size.width, (long)tiff.pixelsWide, tiff.size.width);
                failures++;
            }
            [pb releaseGlobally];
            CGImageRelease(big);
        }

        // 13. Freehand pen test (800x600 scale-2 image)
        {
            CGImageRef bg = RenderTextImage(@"", [NSFont systemFontOfSize:12], [NSColor blackColor], [NSColor whiteColor], CGSizeMake(800, 600));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:bg];
            CGImageRelease(bg);
            CGImageRef baseline = [doc renderedImage];

            SLFreehandAnnotation *pen = [[SLFreehandAnnotation alloc] init];
            pen.color = [NSColor colorWithSRGBRed:0 green:0.5 blue:1 alpha:1];
            pen.lineWidth = 8.0;
            [pen addPoint:CGPointMake(100, 300) minDistance:0];
            [pen addPoint:CGPointMake(300, 300) minDistance:1.5];
            [pen addPoint:CGPointMake(500, 300) minDistance:1.5];
            [doc addAnnotation:pen];

            CGImageRef rendered = [doc renderedImage];
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:rendered];
            // Point on stroke (300, 300 Quartz -> y = 600 - 1 - 300 = 299)
            NSColor *onPx = [[rep colorAtX:300 y:299] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            // Point far away (50, 50)
            NSColor *offPx = [[rep colorAtX:50 y:50] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            CGImageRelease(rendered);

            if (onPx.blueComponent < 0.8 || onPx.redComponent > 0.2) {
                NSLog(@"FAIL: freehand stroke pixel not blue -> %@", onPx);
                failures++;
            }
            if (offPx.redComponent < 0.9 || offPx.greenComponent < 0.9 || offPx.blueComponent < 0.9) {
                NSLog(@"FAIL: freehand background pixel changed -> %@", offPx);
                failures++;
            }

            // Undo must restore exact original pixels
            [doc.undoManager undo];
            CGImageRef undone = [doc renderedImage];
            NSData *origData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(baseline)));
            NSData *undoneData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(undone)));
            if (![origData isEqualToData:undoneData]) {
                NSLog(@"FAIL: freehand undo did not match original pixels");
                failures++;
            }
            CGImageRelease(undone);
            CGImageRelease(baseline);
        }

        // 14. Highlighter test (multiply blend keeps dark text readable)
        {
            CGImageRef bg = RenderTextImage(@"Highlight readable text",
                                            [NSFont systemFontOfSize:28],
                                            [NSColor blackColor], [NSColor whiteColor],
                                            CGSizeMake(500, 120));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:bg];
            CGImageRelease(bg);
            CGImageRef baseline = [doc renderedImage];

            SLHighlightAnnotation *hl = [[SLHighlightAnnotation alloc] init];
            hl.color = [NSColor colorWithSRGBRed:1 green:0.9 blue:0 alpha:1];
            hl.lineWidth = 8.0; // renders 32px wide
            [hl addPoint:CGPointMake(20, 65) minDistance:0];
            [hl addPoint:CGPointMake(460, 65) minDistance:1.5];
            [doc addAnnotation:hl];

            CGImageRef rendered = [doc renderedImage];
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:rendered];
            // Sample background pixel inside yellow highlight (e.g. top-right corner of highlight at x=450, y=55)
            NSColor *bgYellow = [[rep colorAtX:450 y:55] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            if (bgYellow.redComponent < 0.85 || bgYellow.greenComponent < 0.80 || bgYellow.blueComponent > 0.80) {
                NSLog(@"FAIL: highlight background not pale yellow -> %@", bgYellow);
                failures++;
            }

            // Find darkest pixel in text band to confirm text remains dark (< 0.3 luminance)
            double minLum = 1.0;
            for (NSInteger x = 30; x < 200; x += 2) {
                for (NSInteger y = 40; y < 80; y += 2) {
                    NSColor *c = [[rep colorAtX:x y:y] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
                    double lum = 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent;
                    if (lum < minLum) minLum = lum;
                }
            }
            if (minLum >= 0.3) {
                NSLog(@"FAIL: highlighted text not dark enough (minLum=%f)", minLum);
                failures++;
            }

            SLResult *ocr = RunOCR(rendered, nil);
            CGImageRelease(rendered);
            NSLog(@"[Highlighted OCR] -> %@", ocr.text);
            if (![ocr.text.lowercaseString containsString:@"readable"]) {
                NSLog(@"FAIL: highlighted text unreadable by OCR");
                failures++;
            }

            [doc.undoManager undo];
            CGImageRef undone = [doc renderedImage];
            NSData *origData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(baseline)));
            NSData *undoneData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(undone)));
            if (![origData isEqualToData:undoneData]) {
                NSLog(@"FAIL: highlight undo did not match original pixels");
                failures++;
            }
            CGImageRelease(undone);
            CGImageRelease(baseline);
        }

        // 15. Text annotation test ("Xin chào thế giới")
        {
            CGImageRef bg = RenderTextImage(@"", [NSFont systemFontOfSize:12], [NSColor blackColor], [NSColor whiteColor], CGSizeMake(600, 160));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:bg];
            CGImageRelease(bg);
            CGImageRef baseline = [doc renderedImage];

            SLTextAnnotation *ta = [[SLTextAnnotation alloc] init];
            ta.text = @"Xin chào thế giới";
            ta.origin = CGPointMake(40, 120);
            ta.fontSize = 44.0;
            ta.color = [NSColor systemRedColor];
            [doc addAnnotation:ta];

            CGImageRef rendered = [doc renderedImage];
            SLRecognizeOptions *opts = [[SLRecognizeOptions alloc] init];
            opts.preferredLanguage = @"vi";
            SLResult *ocr = RunOCR(rendered, opts);
            CGImageRelease(rendered);
            NSLog(@"[TextAnnotation OCR] -> %@", ocr.text);
            NSString *folded = [[ocr.text lowercaseString] stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil];
            if (![folded containsString:@"xin"] || ![folded containsString:@"chao"] || ![folded containsString:@"gioi"]) {
                NSLog(@"FAIL: TextAnnotation OCR missing words -> %@", ocr.text);
                failures++;
            }

            [doc.undoManager undo];
            CGImageRef undone = [doc renderedImage];
            NSData *origData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(baseline)));
            NSData *undoneData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(undone)));
            if (![origData isEqualToData:undoneData]) {
                NSLog(@"FAIL: text undo did not match original pixels");
                failures++;
            }
            CGImageRelease(undone);
            CGImageRelease(baseline);
        }

        // 16. Step number annotation test (1, 2, 3 -> delete 2 -> next is 4 -> undo delete -> 2 returns)
        {
            CGImageRef bg = RenderTextImage(@"", [NSFont systemFontOfSize:12], [NSColor blackColor], [NSColor whiteColor], CGSizeMake(300, 200));
            SLAnnotationDocument *doc = [[SLAnnotationDocument alloc] initWithSourceImage:bg];
            CGImageRelease(bg);
            CGImageRef baseline = [doc renderedImage];

            SLStepAnnotation *s1 = [[SLStepAnnotation alloc] init]; s1.number = [doc nextStepNumber]; s1.center = CGPointMake(50, 100); [doc addAnnotation:s1];
            SLStepAnnotation *s2 = [[SLStepAnnotation alloc] init]; s2.number = [doc nextStepNumber]; s2.center = CGPointMake(120, 100); [doc addAnnotation:s2];
            SLStepAnnotation *s3 = [[SLStepAnnotation alloc] init]; s3.number = [doc nextStepNumber]; s3.center = CGPointMake(190, 100); [doc addAnnotation:s3];
            [doc removeAnnotation:s2];
            NSInteger nextAfterDelete = [doc nextStepNumber];
            if (nextAfterDelete != 4) {
                NSLog(@"FAIL: expected nextStepNumber 4 after deleting 2, got %ld", (long)nextAfterDelete);
                failures++;
            }
            [doc.undoManager undo]; // undo delete -> s2 returns
            BOOL has2 = NO;
            for (SLAnnotation *a in doc.annotations) {
                if ([a isKindOfClass:[SLStepAnnotation class]] && ((SLStepAnnotation *)a).number == 2) has2 = YES;
            }
            if (!has2) {
                NSLog(@"FAIL: step 2 did not return after undo");
                failures++;
            }
            // Undo s3, s2, s1 -> matches original pixels
            [doc.undoManager undo];
            [doc.undoManager undo];
            [doc.undoManager undo];
            CGImageRef undone = [doc renderedImage];
            NSData *origData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(baseline)));
            NSData *undoneData = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(undone)));
            if (![origData isEqualToData:undoneData]) {
                NSLog(@"FAIL: step undo did not match original pixels");
                failures++;
            }
            CGImageRelease(undone);
            CGImageRelease(baseline);
        }

        if (failures > 0) {
            NSLog(@"❌ %d test(s) failed", failures);
            return 1;
        }
        NSLog(@"✅ All OCR tests passed");
        return 0;
    }
}

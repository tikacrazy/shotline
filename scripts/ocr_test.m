#import <Cocoa/Cocoa.h>
#import <CoreImage/CoreImage.h>
#import "../src/TextRecognizer.h"
#import "../src/ScreenCapturer.h"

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

static TLResult *RunOCR(CGImageRef img, TLRecognizeOptions *opts) {
    __block TLResult *res = nil;
    __block BOOL done = NO;
    [TextRecognizer recognizeImage:img options:opts completion:^(TLResult *r) {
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
            TLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[English] -> %@", r.text);
            if (![r.text containsString:@"quick brown fox"]) {
                NSLog(@"FAIL: English OCR");
                failures++;
            }
        }

        // 2. Vietnamese with diacritics
        {
            TLRecognizeOptions *opts = [[TLRecognizeOptions alloc] init];
            opts.preferredLanguage = @"vi";
            CGImageRef img = RenderTextImage(@"Hôm nay trời đẹp quá, chúng ta đi dạo nhé.",
                                             [NSFont systemFontOfSize:24],
                                             [NSColor blackColor], [NSColor whiteColor],
                                             CGSizeMake(700, 120));
            TLResult *r = RunOCR(img, opts);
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
            TLRecognizeOptions *optsKeep = [[TLRecognizeOptions alloc] init];
            optsKeep.keepLineBreaks = YES;
            TLResult *r1 = RunOCR(img, optsKeep);

            TLRecognizeOptions *optsJoin = [[TLRecognizeOptions alloc] init];
            optsJoin.keepLineBreaks = NO;
            TLResult *r2 = RunOCR(img, optsJoin);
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
            TLResult *r = RunOCR(img, nil);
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
            TLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[White on dark] -> %@", r.text);
            if (![r.text.lowercaseString containsString:@"white text"]) {
                NSLog(@"FAIL: White on dark OCR");
                failures++;
            }
        }

        // 6. QR Code
        {
            CGImageRef img = RenderQRImage(@"https://tikacrazy.github.io/textline");
            TLResult *r = RunOCR(img, nil);
            CGImageRelease(img);
            NSLog(@"[QR] -> %@", r.barcodes);
            if (![r.barcodes containsObject:@"https://tikacrazy.github.io/textline"]) {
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

        if (failures > 0) {
            NSLog(@"❌ %d test(s) failed", failures);
            return 1;
        }
        NSLog(@"✅ All OCR tests passed");
        return 0;
    }
}

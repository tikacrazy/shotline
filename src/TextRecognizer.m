#import "TextRecognizer.h"
#import "Prefs.h"
#import <Vision/Vision.h>

@implementation TLRecognizeOptions

- (instancetype)init {
    self = [super init];
    if (self) {
        _preferredLanguage = @"auto";
        _keepLineBreaks = YES;
        _usesLanguageCorrection = YES;
    }
    return self;
}

+ (instancetype)optionsFromDefaults {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    TLRecognizeOptions *opts = [[TLRecognizeOptions alloc] init];
    NSString *lang = [ud stringForKey:TextlinePreferredLanguageKey];
    if (lang.length > 0) opts.preferredLanguage = lang;
    if ([ud objectForKey:TextlineKeepLineBreaksKey]) {
        opts.keepLineBreaks = [ud boolForKey:TextlineKeepLineBreaksKey];
    }
    if ([ud objectForKey:TextlineLanguageCorrectionKey]) {
        opts.usesLanguageCorrection = [ud boolForKey:TextlineLanguageCorrectionKey];
    }
    return opts;
}

@end

@implementation TLResult

- (instancetype)init {
    self = [super init];
    if (self) {
        _text = @"";
        _barcodes = @[];
    }
    return self;
}

- (NSUInteger)characterCount {
    return self.text.length;
}

@end

@implementation TextRecognizer

+ (dispatch_queue_t)workQueue {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("io.github.tikacrazy.textline.ocr", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

+ (NSArray<NSString *> *)supportedLanguageCodes {
    static NSArray<NSString *> *cached;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        VNRecognizeTextRequest *req = [[VNRecognizeTextRequest alloc] init];
        req.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
        NSError *err = nil;
        NSArray<NSString *> *langs = [req supportedRecognitionLanguagesAndReturnError:&err];
        cached = langs ?: @[@"en-US"];
    });
    return cached;
}

+ (nullable NSString *)resolveLanguageCode:(NSString *)code inSupported:(NSArray<NSString *> *)supported {
    if (code.length == 0 || [code isEqualToString:@"auto"]) return nil;
    if ([supported containsObject:code]) return code;
    NSString *prefix = [[code componentsSeparatedByString:@"-"].firstObject lowercaseString];
    for (NSString *s in supported) {
        if ([[s lowercaseString] hasPrefix:[prefix stringByAppendingString:@"-"]] ||
            [[s lowercaseString] isEqualToString:prefix]) {
            return s;
        }
    }
    return nil;
}

/// Upscales tiny images (< 40 px tall) so Vision can read small text reliably.
+ (CGImageRef)upscaleIfNeeded:(CGImageRef)image CF_RETURNS_RETAINED {
    size_t w = CGImageGetWidth(image);
    size_t h = CGImageGetHeight(image);
    if (h == 0 || w == 0 || h >= 40) {
        return CGImageRetain(image);
    }
    size_t scale = (h < 20) ? 3 : 2;
    size_t nw = w * scale;
    size_t nh = h * scale;
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, nw, nh, 8, nw * 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return CGImageRetain(image);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, nw, nh), image);
    CGImageRef scaled = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return scaled ?: CGImageRetain(image);
}

+ (NSString *)assembleTextFromObservations:(NSArray<VNRecognizedTextObservation *> *)observations
                            keepLineBreaks:(BOOL)keepLineBreaks {
    if (observations.count == 0) return @"";

    // Vision boundingBox uses bottom-left origin in normalized [0,1] coordinates.
    // Sort top-to-bottom (higher midY first), then group into lines by vertical proximity.
    NSArray<VNRecognizedTextObservation *> *byY = [observations sortedArrayUsingComparator:^NSComparisonResult(VNRecognizedTextObservation *a, VNRecognizedTextObservation *b) {
        CGFloat ay = CGRectGetMidY(a.boundingBox);
        CGFloat by = CGRectGetMidY(b.boundingBox);
        if (ay > by) return NSOrderedAscending;
        if (ay < by) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    NSMutableArray<NSMutableArray<VNRecognizedTextObservation *> *> *lines = [NSMutableArray array];
    NSMutableArray<NSNumber *> *lineMidYs = [NSMutableArray array];
    NSMutableArray<NSNumber *> *lineHeights = [NSMutableArray array];

    for (VNRecognizedTextObservation *obs in byY) {
        CGRect box = obs.boundingBox;
        CGFloat midY = CGRectGetMidY(box);
        CGFloat h = MAX(box.size.height, 0.005);

        NSInteger matchIdx = NSNotFound;
        for (NSInteger i = (NSInteger)lines.count - 1; i >= 0; i--) {
            CGFloat refY = lineMidYs[i].doubleValue;
            CGFloat refH = lineHeights[i].doubleValue;
            CGFloat avgH = 0.5 * (h + refH);
            if (fabs(midY - refY) <= 0.5 * avgH) {
                matchIdx = i;
                break;
            }
        }
        if (matchIdx == NSNotFound) {
            [lines addObject:[NSMutableArray arrayWithObject:obs]];
            [lineMidYs addObject:@(midY)];
            [lineHeights addObject:@(h)];
        } else {
            NSMutableArray<VNRecognizedTextObservation *> *line = lines[matchIdx];
            [line addObject:obs];
            // Update running average midY and height
            CGFloat count = (CGFloat)line.count;
            lineMidYs[matchIdx] = @((lineMidYs[matchIdx].doubleValue * (count - 1.0) + midY) / count);
            lineHeights[matchIdx] = @((lineHeights[matchIdx].doubleValue * (count - 1.0) + h) / count);
        }
    }

    // Re-sort lines top-to-bottom by their average midY, and sort observations left-to-right within each line.
    NSMutableArray<NSNumber *> *indices = [NSMutableArray arrayWithCapacity:lines.count];
    for (NSUInteger i = 0; i < lines.count; i++) [indices addObject:@(i)];
    [indices sortUsingComparator:^NSComparisonResult(NSNumber *ia, NSNumber *ib) {
        CGFloat ay = lineMidYs[ia.unsignedIntegerValue].doubleValue;
        CGFloat by = lineMidYs[ib.unsignedIntegerValue].doubleValue;
        if (ay > by) return NSOrderedAscending;
        if (ay < by) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    NSMutableString *output = [NSMutableString string];
    CGFloat prevMidY = 0;
    CGFloat prevH = 0;
    BOOL hasPrev = NO;

    for (NSNumber *idxNum in indices) {
        NSUInteger idx = idxNum.unsignedIntegerValue;
        NSArray<VNRecognizedTextObservation *> *sortedLine = [lines[idx] sortedArrayUsingComparator:^NSComparisonResult(VNRecognizedTextObservation *a, VNRecognizedTextObservation *b) {
            CGFloat ax = CGRectGetMinX(a.boundingBox);
            CGFloat bx = CGRectGetMinX(b.boundingBox);
            if (ax < bx) return NSOrderedAscending;
            if (ax > bx) return NSOrderedDescending;
            return NSOrderedSame;
        }];

        NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithCapacity:sortedLine.count];
        for (VNRecognizedTextObservation *obs in sortedLine) {
            VNRecognizedText *top = [obs topCandidates:1].firstObject;
            NSString *str = [top.string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (str.length > 0) [parts addObject:str];
        }
        if (parts.count == 0) continue;

        NSString *lineText = [parts componentsJoinedByString:@" "];
        CGFloat curMidY = lineMidYs[idx].doubleValue;
        CGFloat curH = lineHeights[idx].doubleValue;

        if (hasPrev) {
            if (keepLineBreaks) {
                [output appendString:@"\n"];
            } else {
                CGFloat avgH = 0.5 * (prevH + curH);
                CGFloat gap = prevMidY - curMidY; // positive since prev is above cur
                if (gap > 1.5 * avgH) {
                    [output appendString:@"\n\n"];
                } else {
                    [output appendString:@" "];
                }
            }
        }
        [output appendString:lineText];
        prevMidY = curMidY;
        prevH = curH;
        hasPrev = YES;
    }

    return [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (void)recognizeImage:(CGImageRef)image
               options:(nullable TLRecognizeOptions *)options
            completion:(void (^)(TLResult *result))completion {
    if (!image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion([[TLResult alloc] init]);
        });
        return;
    }

    TLRecognizeOptions *opts = options ?: [TLRecognizeOptions optionsFromDefaults];
    CGImageRef retained = CGImageRetain(image);

    dispatch_async([self workQueue], ^{
        CGImageRef target = [self upscaleIfNeeded:retained];
        CGImageRelease(retained);

        VNRecognizeTextRequest *textReq = [[VNRecognizeTextRequest alloc] init];
        textReq.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
        textReq.usesLanguageCorrection = opts.usesLanguageCorrection;

        NSArray<NSString *> *supported = [self supportedLanguageCodes];
        NSString *preferred = [self resolveLanguageCode:opts.preferredLanguage inSupported:supported];
        if (preferred) {
            NSMutableArray<NSString *> *langs = [NSMutableArray arrayWithObject:preferred];
            NSString *en = [self resolveLanguageCode:@"en" inSupported:supported];
            if (en && ![en isEqualToString:preferred]) [langs addObject:en];
            textReq.recognitionLanguages = langs;
            textReq.automaticallyDetectsLanguage = NO;
        } else {
            textReq.automaticallyDetectsLanguage = YES;
        }

        VNDetectBarcodesRequest *barcodeReq = [[VNDetectBarcodesRequest alloc] init];

        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:target options:@{}];
        NSError *err = nil;
        [handler performRequests:@[textReq, barcodeReq] error:&err];
        CGImageRelease(target);

        TLResult *result = [[TLResult alloc] init];
        if (!err) {
            result.text = [self assembleTextFromObservations:textReq.results
                                              keepLineBreaks:opts.keepLineBreaks];

            NSMutableArray<NSString *> *codes = [NSMutableArray array];
            for (VNBarcodeObservation *b in barcodeReq.results) {
                NSString *payload = [b.payloadStringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (payload.length > 0 && ![codes containsObject:payload]) {
                    [codes addObject:payload];
                }
            }
            result.barcodes = codes;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(result);
        });
    });
}

@end

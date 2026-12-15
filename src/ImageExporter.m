#import "ImageExporter.h"
#import "Prefs.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@implementation ImageExporter

+ (BOOL)isWritableDirectory:(NSString *)path {
    if (path.length == 0) return NO;
    BOOL isDir = NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:path isDirectory:&isDir] || !isDir) return NO;
    return [fm isWritableFileAtPath:path];
}

+ (NSURL *)defaultSaveDirectory {
    CFPropertyListRef val = CFPreferencesCopyAppValue(CFSTR("location"), CFSTR("com.apple.screencapture"));
    NSString *loc = nil;
    if (val) {
        if (CFGetTypeID(val) == CFStringGetTypeID()) {
            loc = [(__bridge NSString *)val stringByExpandingTildeInPath];
        }
        CFRelease(val);
    }
    if ([self isWritableDirectory:loc]) {
        return [NSURL fileURLWithPath:loc isDirectory:YES];
    }
    NSString *desktop = [NSSearchPathForDirectoriesInDomains(NSDesktopDirectory, NSUserDomainMask, YES).firstObject
                         ?: [NSHomeDirectory() stringByAppendingPathComponent:@"Desktop"] stringByExpandingTildeInPath];
    return [NSURL fileURLWithPath:desktop isDirectory:YES];
}

+ (NSURL *)saveDirectory {
    NSString *custom = [[NSUserDefaults standardUserDefaults] stringForKey:ShotlineSaveDirectoryKey];
    if (custom.length > 0) {
        NSString *expanded = [custom stringByExpandingTildeInPath];
        if ([self isWritableDirectory:expanded]) {
            return [NSURL fileURLWithPath:expanded isDirectory:YES];
        }
    }
    return [self defaultSaveDirectory];
}

+ (NSString *)filenameForDate:(NSDate *)date extension:(NSString *)ext {
    static NSDateFormatter *fmt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.dateFormat = @"yyyy-MM-dd 'at' HH.mm.ss";
    });
    NSString *cleanExt = (ext.length > 0) ? ext.lowercaseString : @"png";
    return [NSString stringWithFormat:@"Shotline %@.%@", [fmt stringFromDate:date], cleanExt];
}

+ (NSURL *)uniqueFileURLInDirectory:(NSURL *)dir baseDate:(NSDate *)date extension:(NSString *)ext {
    NSString *cleanExt = (ext.length > 0) ? ext.lowercaseString : @"png";
    NSString *first = [self filenameForDate:date extension:cleanExt];
    NSString *stem = [first stringByDeletingPathExtension];
    NSFileManager *fm = [NSFileManager defaultManager];

    NSURL *candidate = [dir URLByAppendingPathComponent:first];
    if (![fm fileExistsAtPath:candidate.path]) return candidate;

    for (NSInteger i = 2; i < 10000; i++) {
        NSString *name = [NSString stringWithFormat:@"%@ (%ld).%@", stem, (long)i, cleanExt];
        candidate = [dir URLByAppendingPathComponent:name];
        if (![fm fileExistsAtPath:candidate.path]) return candidate;
    }
    return candidate;
}

+ (nullable NSData *)encodedDataForImage:(CGImageRef)image scale:(CGFloat)scale format:(NSString *)format {
    if (!image) return nil;
    CGFloat effectiveScale = (scale > 0) ? scale : 1.0;
    CGFloat dpi = 72.0 * effectiveScale;

    BOOL isJPEG = ([format.lowercaseString isEqualToString:@"jpg"] ||
                   [format.lowercaseString isEqualToString:@"jpeg"]);
    CFStringRef uti = (__bridge CFStringRef)(isJPEG ? UTTypeJPEG.identifier : UTTypePNG.identifier);

    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, uti, 1, NULL);
    if (!dest) return nil;

    NSMutableDictionary *props = [@{
        (__bridge NSString *)kCGImagePropertyDPIWidth: @(dpi),
        (__bridge NSString *)kCGImagePropertyDPIHeight: @(dpi),
    } mutableCopy];

    if (isJPEG) {
        props[(__bridge NSString *)kCGImageDestinationLossyCompressionQuality] = @0.9;
    } else {
        // PNG physical pixel dimensions (pixels per meter) for apps that read pHYs chunk
        double ppm = (dpi / 0.0254);
        props[(__bridge NSString *)kCGImagePropertyPNGDictionary] = @{
            (__bridge NSString *)kCGImagePropertyPNGXPixelsPerMeter: @(llround(ppm)),
            (__bridge NSString *)kCGImagePropertyPNGYPixelsPerMeter: @(llround(ppm)),
        };
    }

    CGImageDestinationAddImage(dest, image, (__bridge CFDictionaryRef)props);
    BOOL ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    return ok ? data : nil;
}

+ (void)copyImageToPasteboard:(CGImageRef)image scale:(CGFloat)scale {
    if (!image) return;
    NSData *pngData = [self encodedDataForImage:image scale:scale format:@"png"];
    CGFloat effectiveScale = (scale > 0) ? scale : 1.0;
    NSSize pointSize = NSMakeSize(CGImageGetWidth(image) / effectiveScale,
                                  CGImageGetHeight(image) / effectiveScale);
    NSImage *nsImg = [[NSImage alloc] initWithCGImage:image size:pointSize];
    NSData *tiffData = [nsImg TIFFRepresentation];

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    NSMutableArray<NSPasteboardType> *types = [NSMutableArray array];
    if (pngData) [types addObject:NSPasteboardTypePNG];
    if (tiffData) [types addObject:NSPasteboardTypeTIFF];
    [pb declareTypes:types owner:nil];
    if (pngData) [pb setData:pngData forType:NSPasteboardTypePNG];
    if (tiffData) [pb setData:tiffData forType:NSPasteboardTypeTIFF];
}

+ (BOOL)saveImage:(CGImageRef)image
            scale:(CGFloat)scale
            toURL:(NSURL *)url
           format:(NSString *)format
            error:(NSError * _Nullable * _Nullable)error {
    NSData *data = [self encodedDataForImage:image scale:scale format:format];
    if (!data) {
        if (error) {
            *error = [NSError errorWithDomain:@"ShotlineError" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Failed to encode image"}];
        }
        return NO;
    }
    return [data writeToURL:url options:NSDataWritingAtomic error:error];
}

@end

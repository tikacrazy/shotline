#import "ImageExporter.h"
#import "Prefs.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

/// Supplies a copied image to the pasteboard when an app asks for it.
@interface SLClipboardImage : NSObject <NSPasteboardItemDataProvider>
- (instancetype)initWithImage:(CGImageRef)image scale:(CGFloat)scale;
- (void)whenEncoded:(dispatch_block_t)block; // on the main queue
@end

@implementation SLClipboardImage {
    CGImageRef _image;
    CGFloat _scale;
    NSData *_png; // written once in the background; read only after _encoding finishes
    dispatch_group_t _encoding;
}

- (instancetype)initWithImage:(CGImageRef)image scale:(CGFloat)scale {
    self = [super init];
    if (self) {
        _image = CGImageRetain(image);
        _scale = (scale > 0) ? scale : 1.0;
        _encoding = dispatch_group_create();
        dispatch_group_async(_encoding, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            self->_png = [ImageExporter encodedDataForImage:self->_image scale:self->_scale format:@"png"];
        });
    }
    return self;
}

- (void)dealloc {
    CGImageRelease(_image);
}

- (void)whenEncoded:(dispatch_block_t)block {
    dispatch_group_notify(_encoding, dispatch_get_main_queue(), block);
}

- (void)pasteboard:(NSPasteboard *)pasteboard item:(NSPasteboardItem *)item provideDataForType:(NSPasteboardType)type {
    NSData *data = nil;
    if ([type isEqualToString:NSPasteboardTypePNG]) {
        dispatch_group_wait(_encoding, DISPATCH_TIME_FOREVER);
        data = _png;
    } else if ([type isEqualToString:NSPasteboardTypeTIFF]) {
        NSSize size = NSMakeSize(CGImageGetWidth(_image) / _scale, CGImageGetHeight(_image) / _scale);
        data = [[[NSImage alloc] initWithCGImage:_image size:size] TIFFRepresentation];
    }
    if (data) [item setData:data forType:type];
}

@end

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
    [self copyImage:image scale:scale toPasteboard:[NSPasteboard generalPasteboard]];
}

+ (void)copyImage:(CGImageRef)image scale:(CGFloat)scale toPasteboard:(NSPasteboard *)pb {
    if (!image) return;
    SLClipboardImage *provider = [[SLClipboardImage alloc] initWithImage:image scale:scale];
    NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
    [item setDataProvider:provider forTypes:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF]];
    [pb clearContents];
    if (![pb writeObjects:@[item]]) return;

    // Once encoded, hand the PNG to the pasteboard server, so it outlives Shotline.
    NSInteger change = pb.changeCount;
    [provider whenEncoded:^{
        if (pb.changeCount == change) [pb dataForType:NSPasteboardTypePNG];
    }];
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

#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface ImageExporter : NSObject

/// Reads `location` from `com.apple.screencapture`, falling back to ~/Desktop if missing or unwritable.
+ (NSURL *)defaultSaveDirectory;

/// User-selected save directory from defaults, or +defaultSaveDirectory.
+ (NSURL *)saveDirectory;

/// Builds a filename like "Shotline 2026-12-15 at 14.03.22.png".
+ (NSString *)filenameForDate:(NSDate *)date extension:(NSString *)ext;

/// Returns a non-colliding URL in `dir`, appending " (2)", " (3)", etc. if needed.
+ (NSURL *)uniqueFileURLInDirectory:(NSURL *)dir baseDate:(NSDate *)date extension:(NSString *)ext;

/// Encodes `image` as @"png" or @"jpg" (quality 0.9) with DPI = 72 * scale.
+ (nullable NSData *)encodedDataForImage:(CGImageRef)image scale:(CGFloat)scale format:(NSString *)format;

/// Puts PNG and TIFF representations of `image` on the general pasteboard and returns at once.
/// The PNG is compressed in the background; an app that pastes before it is ready waits for it.
+ (void)copyImageToPasteboard:(CGImageRef)image scale:(CGFloat)scale;
+ (void)copyImage:(CGImageRef)image scale:(CGFloat)scale toPasteboard:(NSPasteboard *)pb;

/// Saves encoded image to `url`.
+ (BOOL)saveImage:(CGImageRef)image
            scale:(CGFloat)scale
            toURL:(NSURL *)url
           format:(NSString *)format
            error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END

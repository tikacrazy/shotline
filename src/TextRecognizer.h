#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface TLRecognizeOptions : NSObject
/// @"auto" or a language code from +supportedLanguageCodes (e.g. @"vi-VN", @"en-US").
@property (nonatomic, copy) NSString *preferredLanguage;
@property (nonatomic, assign) BOOL keepLineBreaks;
@property (nonatomic, assign) BOOL usesLanguageCorrection;

+ (instancetype)optionsFromDefaults;
@end

@interface TLResult : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray<NSString *> *barcodes;
@property (nonatomic, readonly) NSUInteger characterCount;
@end

/// On-device OCR and barcode recognition using Apple Vision. No UI dependencies.
@interface TextRecognizer : NSObject

+ (NSArray<NSString *> *)supportedLanguageCodes;

/// Recognizes text and barcodes on a background queue; calls completion on the main thread.
/// Retains the CGImage for the duration of the call.
+ (void)recognizeImage:(CGImageRef)image
               options:(nullable TLRecognizeOptions *)options
            completion:(void (^)(TLResult *result))completion;

@end

NS_ASSUME_NONNULL_END

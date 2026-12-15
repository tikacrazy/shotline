#import "ScreenCapturer.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>

@implementation SLCapturedScreen

- (void)setImage:(CGImageRef)image {
    if (_image == image) return;
    if (_image) CGImageRelease(_image);
    _image = image ? CGImageRetain(image) : NULL;
}

- (void)dealloc {
    if (_image) CGImageRelease(_image);
}

@end

@implementation ScreenCapturer

+ (BOOL)hasPermission {
    return CGPreflightScreenCaptureAccess();
}

+ (void)requestPermission {
    CGRequestScreenCaptureAccess();
}

+ (void)openScreenRecordingSettings {
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

+ (void)relaunchApp {
    NSURL *bundleURL = [NSBundle mainBundle].bundleURL;
    NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
    cfg.createsNewApplicationInstance = YES;
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:bundleURL configuration:cfg completionHandler:^(NSRunningApplication *app, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSApp terminate:nil];
        });
    }];
}

+ (NSRect)hitTestWindowRects:(NSArray<NSValue *> *)rects atPoint:(NSPoint)localPoint {
    for (NSValue *v in rects) {
        NSRect r = v.rectValue;
        if (NSPointInRect(localPoint, r)) return r;
    }
    return NSZeroRect;
}

+ (NSArray<NSValue *> *)windowRectsForScreen:(NSScreen *)nsScreen
                                 fromWindows:(NSArray<SCWindow *> *)windows
                                excludingPID:(pid_t)pid {
    NSScreen *primary = [NSScreen screens].firstObject;
    CGFloat primaryH = primary ? primary.frame.size.height : nsScreen.frame.size.height;
    NSRect screenFrame = nsScreen.frame;
    NSRect localBounds = NSMakeRect(0, 0, screenFrame.size.width, screenFrame.size.height);

    NSMutableArray<NSValue *> *rects = [NSMutableArray array];
    for (SCWindow *w in windows) {
        if (!w.isOnScreen) continue;
        if (w.windowLayer != 0) continue;
        if (w.owningApplication.processID == pid) continue;
        CGRect qf = w.frame;
        if (qf.size.width < 30 || qf.size.height < 30) continue;

        // Convert Quartz global top-left coordinates to Cocoa global bottom-left, then to screen-local.
        CGFloat cocoaGlobalY = primaryH - (qf.origin.y + qf.size.height);
        NSRect local = NSMakeRect(qf.origin.x - screenFrame.origin.x,
                                  cocoaGlobalY - screenFrame.origin.y,
                                  qf.size.width,
                                  qf.size.height);
        NSRect clipped = NSIntersectionRect(local, localBounds);
        if (clipped.size.width >= 30 && clipped.size.height >= 30) {
            [rects addObject:[NSValue valueWithRect:clipped]];
        }
    }
    return rects;
}

+ (CGRect)pixelRectFromCocoaRect:(NSRect)cocoaRect
                      screenSize:(NSSize)screenPointsSize
                       pixelSize:(CGSize)pixelSize {
    if (screenPointsSize.width <= 0 || screenPointsSize.height <= 0 ||
        pixelSize.width <= 0 || pixelSize.height <= 0) {
        return CGRectZero;
    }
    CGFloat scaleX = pixelSize.width / screenPointsSize.width;
    CGFloat scaleY = pixelSize.height / screenPointsSize.height;

    CGFloat x = cocoaRect.origin.x * scaleX;
    // Cocoa origin is bottom-left; CGImage origin is top-left.
    CGFloat topCocoa = NSMaxY(cocoaRect);
    CGFloat y = (screenPointsSize.height - topCocoa) * scaleY;
    CGFloat w = cocoaRect.size.width * scaleX;
    CGFloat h = cocoaRect.size.height * scaleY;

    CGRect raw = CGRectIntegral(CGRectMake(x, y, w, h));
    CGRect bounds = CGRectMake(0, 0, pixelSize.width, pixelSize.height);
    return CGRectIntersection(raw, bounds);
}

+ (nullable NSScreen *)screenForDisplayID:(CGDirectDisplayID)displayID {
    for (NSScreen *s in [NSScreen screens]) {
        NSNumber *num = s.deviceDescription[@"NSScreenNumber"];
        if (num && (CGDirectDisplayID)num.unsignedIntValue == displayID) {
            return s;
        }
    }
    return nil;
}

+ (void)captureAllScreensExcludingPID:(pid_t)pid
                           completion:(void (^)(NSArray<SLCapturedScreen *> * _Nullable screens, NSError * _Nullable error))completion {
    [SCShareableContent getShareableContentExcludingDesktopWindows:NO
                                               onScreenWindowsOnly:YES
                                                 completionHandler:^(SCShareableContent * _Nullable content, NSError * _Nullable error) {
        if (error || !content) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, error);
            });
            return;
        }

        NSArray<SCWindow *> *allWindows = content.windows;
        NSMutableArray<SCWindow *> *ownWindows = [NSMutableArray array];
        for (SCWindow *w in allWindows) {
            if (w.owningApplication.processID == pid) {
                [ownWindows addObject:w];
            }
        }

        NSArray<SCDisplay *> *displays = content.displays;
        if (displays.count == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(@[], nil);
            });
            return;
        }

        dispatch_group_t group = dispatch_group_create();
        NSMutableArray<SLCapturedScreen *> *results = [NSMutableArray array];
        __block NSError *firstError = nil;
        NSLock *lock = [[NSLock alloc] init];

        for (SCDisplay *display in displays) {
            NSScreen *nsScreen = [self screenForDisplayID:display.displayID];
            if (!nsScreen) continue;

            CGFloat scale = nsScreen.backingScaleFactor > 0 ? nsScreen.backingScaleFactor : 1.0;
            size_t pixelW = (size_t)llround(nsScreen.frame.size.width * scale);
            size_t pixelH = (size_t)llround(nsScreen.frame.size.height * scale);

            SCContentFilter *filter = [[SCContentFilter alloc] initWithDisplay:display excludingWindows:ownWindows];
            SCStreamConfiguration *cfg = [[SCStreamConfiguration alloc] init];
            cfg.width = pixelW;
            cfg.height = pixelH;
            cfg.showsCursor = NO;
            cfg.capturesAudio = NO;

            dispatch_group_enter(group);
            [SCScreenshotManager captureImageWithFilter:filter
                                          configuration:cfg
                                      completionHandler:^(CGImageRef _Nullable sampleBuffer, NSError * _Nullable capErr) {
                if (sampleBuffer) {
                    SLCapturedScreen *cs = [[SLCapturedScreen alloc] init];
                    cs.screen = nsScreen;
                    cs.displayID = display.displayID;
                    cs.image = sampleBuffer;
                    cs.windowRects = [self windowRectsForScreen:nsScreen fromWindows:allWindows excludingPID:pid];
                    [lock lock];
                    [results addObject:cs];
                    [lock unlock];
                } else if (capErr) {
                    [lock lock];
                    if (!firstError) firstError = capErr;
                    [lock unlock];
                }
                dispatch_group_leave(group);
            }];
        }

        dispatch_group_notify(group, dispatch_get_main_queue(), ^{
            if (results.count == 0 && firstError) {
                if (completion) completion(nil, firstError);
            } else {
                if (completion) completion(results, nil);
            }
        });
    }];
}

@end

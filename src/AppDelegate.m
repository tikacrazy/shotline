#import "AppDelegate.h"
#import "HotkeyManager.h"
#import "ImageExporter.h"
#import "Localization.h"
#import "PinWindow.h"
#import "Prefs.h"
#import "ResultHUD.h"
#import "ScreenCapturer.h"
#import "SelectionOverlay.h"
#import "SettingsWindowController.h"
#import "TextRecognizer.h"
#import "UpdateChecker.h"
#import <Carbon/Carbon.h>
#import <PDFKit/PDFKit.h>
#import <ServiceManagement/ServiceManagement.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <os/log.h>

#define SLLog(fmt, ...) os_log(OS_LOG_DEFAULT, "%{public}s", [[NSString stringWithFormat:(fmt), ##__VA_ARGS__] UTF8String])

static NSString * const kDidSetupLoginKey = @"ShotlineDidSetupLoginItem";

@interface AppDelegate () <NSMenuDelegate> {
    NSStatusItem *_statusItem;
    NSMenu *_menu;
    UpdateChecker *_updateChecker;
    NSString *_lastResultText;
    BOOL _hasLastRegion;
    CGDirectDisplayID _lastDisplayID;
    NSRect _lastCocoaRect;
    BOOL _capturing;
}
@end

/// Starting playback can block for a while (Bluetooth speakers have to wake up), so never do it on the main thread.
static void PlayCaptureSound(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("io.github.tikacrazy.shotline.sound", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(queue, ^{ [[NSSound soundNamed:@"Tink"] play]; });
}

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    pid_t myPid = getpid();
    for (NSRunningApplication *other in [NSRunningApplication runningApplicationsWithBundleIdentifier:[NSBundle mainBundle].bundleIdentifier]) {
        if (other.processIdentifier != myPid && !other.isTerminated) { [NSApp terminate:nil]; return; }
    }

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud registerDefaults:@{
        ShotlineCheckForUpdatesKey: @YES,
        // ⇧⌘2 and ⌥⌘T: ⌃⌥S and ⌃⌥T (the first choices in the lists) are Taskline's shortcuts.
        ShotlineCaptureShortcutKey: @2,
        ShotlineShortcutKey: @2,
        ShotlinePlaySoundKey: @YES,
        ShotlineShowResultHUDKey: @YES,
        ShotlinePreferredLanguageKey: @"auto",
        ShotlineKeepLineBreaksKey: @YES,
        ShotlineLanguageCorrectionKey: @YES,
        ShotlineSaveFormatKey: @"png",
        ShotlineAskWhereToSaveKey: @NO,
        ShotlineCopyWhenSavingKey: @NO,
        ShotlineToolColorIndexKey: @0,
        ShotlineToolWidthIndexKey: @1,
    }];

    _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    _statusItem.autosaveName = @"shotline";
    NSImage *img = [NSImage imageWithSystemSymbolName:@"camera.viewfinder" accessibilityDescription:@"Shotline"];
    img.template = YES;
    _statusItem.button.image = img;
    _menu = [[NSMenu alloc] init];
    _menu.delegate = self;
    _statusItem.menu = _menu;
    _statusItem.button.toolTip = [NSString stringWithFormat:L(@"Shotline: screenshot (%@) or capture text (%@)"),
                                  ShotlineShortcutText(ShotlineCurrentCaptureShortcut()),
                                  ShotlineShortcutText(ShotlineCurrentShortcut())];

    [self setupLoginItemOnFirstRun];
    [self registerShortcuts];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(prefsChanged)
                                                 name:ShotlinePrefsDidChangeNotification object:nil];

    __weak AppDelegate *weakSelf = self;
    _updateChecker = [[UpdateChecker alloc] initWithRepository:@"tikacrazy/shotline" defaultsPrefix:@"Shotline"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        AppDelegate *s = weakSelf;
        if (s && [[NSUserDefaults standardUserDefaults] boolForKey:ShotlineCheckForUpdatesKey]) [s->_updateChecker checkInBackgroundIfDue];
    });
}

- (void)prefsChanged {
    [self registerShortcuts];
    _statusItem.button.toolTip = [NSString stringWithFormat:L(@"Shotline: screenshot (%@) or capture text (%@)"),
                                  ShotlineShortcutText(ShotlineCurrentCaptureShortcut()),
                                  ShotlineShortcutText(ShotlineCurrentShortcut())];
}

- (void)registerShortcuts {
    HotkeyManager *hk = [HotkeyManager shared];
    [hk unregisterAll];
    __weak AppDelegate *weakSelf = self;

    ShotlineShortcut cap = ShotlineCurrentCaptureShortcut();
    BOOL capOK = [hk registerKeyCode:cap.keyCode modifiers:cap.modifiers handler:^{ [weakSelf onCaptureScreenshot:nil]; }];
    if (!capOK) {
        SLLog(@"The screenshot shortcut %@ is taken by another app", ShotlineShortcutText(cap));
    }

    ShotlineShortcut s = ShotlineCurrentShortcut();
    BOOL textOK = [hk registerKeyCode:s.keyCode modifiers:s.modifiers handler:^{ [weakSelf onCaptureText:nil]; }];
    if (!textOK) {
        SLLog(@"The text shortcut %@ is taken by another app", ShotlineShortcutText(s));
    }

    SettingsWindowController *swc = [SettingsWindowController sharedController];
    swc.captureShortcutConflict = !capOK;
    swc.textShortcutConflict = !textOK;
    [swc refresh];

    NSEventModifierFlags repeatMods = NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift;
    [hk registerKeyCode:kVK_ANSI_T modifiers:repeatMods handler:^{ [weakSelf onCaptureLastRegion:nil]; }];
}

- (void)setupLoginItemOnFirstRun {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud boolForKey:kDidSetupLoginKey]) return;
    [ud setBool:YES forKey:kDidSetupLoginKey];
    if (SMAppService.mainAppService.status == SMAppServiceStatusNotRegistered) {
        [SMAppService.mainAppService registerAndReturnError:nil];
    }
}

#pragma mark - OCR & Result handling

- (void)processImage:(CGImageRef)image onScreen:(nullable NSScreen *)screen {
    if (!image) return;
    __weak AppDelegate *weakSelf = self;
    [TextRecognizer recognizeImage:image options:[SLRecognizeOptions optionsFromDefaults] completion:^(SLResult *result) {
        [weakSelf handleRecognitionResult:result onScreen:screen];
    }];
}

- (void)handleRecognitionResult:(SLResult *)result onScreen:(nullable NSScreen *)screen {
    NSString *toCopy = nil;
    if (result.text.length > 0) {
        toCopy = result.text;
    } else if (result.barcodes.count > 0) {
        toCopy = result.barcodes.firstObject;
    }

    if (toCopy.length > 0) {
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        [pb clearContents];
        // Intentionally do not set org.nspasteboard.ConcealedType so Clipline records it.
        [pb setString:toCopy forType:NSPasteboardTypeString];
        _lastResultText = toCopy;

        if ([[NSUserDefaults standardUserDefaults] boolForKey:ShotlinePlaySoundKey]) {
            PlayCaptureSound();
        }
    }

    if ([[NSUserDefaults standardUserDefaults] boolForKey:ShotlineShowResultHUDKey]) {
        [[ResultHUD shared] showResult:result onScreen:screen];
    }
}

- (nullable CGImageRef)cgImageFromPasteboard CF_RETURNS_RETAINED {
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSArray<Class> *classes = @[[NSImage class]];
    NSArray *objs = [pb readObjectsForClasses:classes options:@{}];
    NSImage *img = objs.firstObject;
    if (!img) return NULL;
    CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
    return cg ? CGImageRetain(cg) : NULL;
}

- (nullable CGImageRef)cgImageFromURL:(NSURL *)url CF_RETURNS_RETAINED {
    UTType *type = nil;
    [url getResourceValue:&type forKey:NSURLContentTypeKey error:nil];
    if (type && [type conformsToType:UTTypePDF]) {
        PDFDocument *doc = [[PDFDocument alloc] initWithURL:url];
        PDFPage *page = [doc pageAtIndex:0];
        if (!page) return NULL;
        NSRect bounds = [page boundsForBox:kPDFDisplayBoxMediaBox];
        if (bounds.size.width <= 0 || bounds.size.height <= 0) return NULL;
        CGFloat scale = 2.0;
        size_t w = (size_t)ceil(bounds.size.width * scale);
        size_t h = (size_t)ceil(bounds.size.height * scale);
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(cs);
        if (!ctx) return NULL;
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
        CGContextScaleCTM(ctx, scale, scale);
        [page drawWithBox:kPDFDisplayBoxMediaBox toContext:ctx];
        CGImageRef cg = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
        return cg;
    }

    NSImage *img = [[NSImage alloc] initWithContentsOfURL:url];
    if (!img) return NULL;
    CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
    return cg ? CGImageRetain(cg) : NULL;
}

#pragma mark - Actions

- (void)explainScreenRecordingPermission {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *a = [[NSAlert alloc] init];
    a.messageText = L(@"Allow Shotline to record your screen?");
    a.informativeText = L(@"Shotline needs Screen Recording access to capture the region you select. Captured images stay in memory and are never saved to disk or sent anywhere.\n\nIf you prefer not to grant this permission, you can still use \"Read Text from Copied Image\" from the menu.");
    [a addButtonWithTitle:L(@"Open Settings")];
    [a addButtonWithTitle:L(@"Read from Copied Image")];
    [a addButtonWithTitle:L(@"Not Now")];

    NSModalResponse r = [a runModal];
    if (r == NSAlertFirstButtonReturn) {
        [ScreenCapturer requestPermission];
        [ScreenCapturer openScreenRecordingSettings];
    } else if (r == NSAlertSecondButtonReturn) {
        [self onReadFromClipboard:nil];
    }
}

- (void)handleCaptureError:(NSError *)error {
    SLLog(@"Screen capture failed: %@", error.localizedDescription);
    if ([ScreenCapturer hasPermission]) {
        [SettingsWindowController sharedController].needsRelaunchForPermission = YES;
        [self onSettings:nil];
    } else {
        [self explainScreenRecordingPermission];
    }
}

- (void)cropAndRecognizeScreen:(SLCapturedScreen *)screen cocoaRect:(NSRect)localRect {
    if (!screen || !screen.image) return;
    CGSize pixelSize = CGSizeMake(CGImageGetWidth(screen.image), CGImageGetHeight(screen.image));
    CGRect pixelRect = [ScreenCapturer pixelRectFromCocoaRect:localRect
                                                    screenSize:screen.screen.frame.size
                                                     pixelSize:pixelSize];
    if (pixelRect.size.width < 1 || pixelRect.size.height < 1) return;

    CGImageRef cropped = CGImageCreateWithImageInRect(screen.image, pixelRect);
    if (!cropped) return;
    [self processImage:cropped onScreen:screen.screen];
    CGImageRelease(cropped);
}

- (void)saveCapturedImage:(CGImageRef)image scale:(CGFloat)scale onScreen:(nullable NSScreen *)screen {
    if (!image) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *fmt = [ud stringForKey:ShotlineSaveFormatKey] ?: @"png";
    NSString *ext = [fmt.lowercaseString isEqualToString:@"jpg"] ? @"jpg" : @"png";

    NSURL *targetURL = nil;
    if ([ud boolForKey:ShotlineAskWhereToSaveKey]) {
        NSSavePanel *panel = [NSSavePanel savePanel];
        panel.directoryURL = [ImageExporter saveDirectory];
        panel.nameFieldStringValue = [ImageExporter filenameForDate:[NSDate date] extension:ext];
        panel.allowedContentTypes = @[[ext isEqualToString:@"jpg"] ? UTTypeJPEG : UTTypePNG];
        [NSApp activateIgnoringOtherApps:YES];
        if ([panel runModal] != NSModalResponseOK || !panel.URL) return;
        targetURL = panel.URL;
    } else {
        targetURL = [ImageExporter uniqueFileURLInDirectory:[ImageExporter saveDirectory] baseDate:[NSDate date] extension:ext];
    }

    NSError *err = nil;
    if (![ImageExporter saveImage:image scale:scale toURL:targetURL format:ext error:&err]) {
        SLLog(@"Failed to save screenshot: %@", err.localizedDescription);
        return;
    }

    if ([ud boolForKey:ShotlineCopyWhenSavingKey]) {
        [ImageExporter copyImageToPasteboard:image scale:scale];
    }
    if ([ud boolForKey:ShotlinePlaySoundKey]) {
        PlayCaptureSound();
    }
    if ([ud boolForKey:ShotlineShowResultHUDKey]) {
        [[ResultHUD shared] showSavedFileURL:targetURL onScreen:screen];
    }
}

- (void)startCaptureWithMode:(SLCaptureMode)mode {
    if (_capturing) return;
    if (![ScreenCapturer hasPermission]) {
        [self explainScreenRecordingPermission];
        return;
    }

    _capturing = YES;
    NSRunningApplication *prevApp = [NSWorkspace sharedWorkspace].frontmostApplication;
    __weak AppDelegate *weakSelf = self;
    [ScreenCapturer captureAllScreensExcludingPID:getpid() completion:^(NSArray<SLCapturedScreen *> *screens, NSError *error) {
        AppDelegate *s = weakSelf;
        if (!s) return;
        if (error || screens.count == 0) {
            s->_capturing = NO;
            [s handleCaptureError:error];
            return;
        }
        [SelectionOverlay showWithScreens:screens mode:mode previousApp:prevApp completion:^(SLOverlayOutcome *outcome) {
            AppDelegate *inner = weakSelf;
            if (!inner) return;
            inner->_capturing = NO;
            switch (outcome.action) {
                case SLOverlayActionCancel:
                    break;
                case SLOverlayActionSelectRegion:
                    if (outcome.screen) {
                        inner->_hasLastRegion = YES;
                        inner->_lastDisplayID = outcome.screen.displayID;
                        inner->_lastCocoaRect = outcome.localCocoaRect;
                        [inner cropAndRecognizeScreen:outcome.screen cocoaRect:outcome.localCocoaRect];
                    }
                    break;
                case SLOverlayActionCopyImage:
                    if (outcome.image) {
                        [ImageExporter copyImageToPasteboard:outcome.image scale:outcome.scale];
                        if ([[NSUserDefaults standardUserDefaults] boolForKey:ShotlinePlaySoundKey]) {
                            PlayCaptureSound();
                        }
                    }
                    break;
                case SLOverlayActionSaveImage:
                    if (outcome.image) {
                        [inner saveCapturedImage:outcome.image scale:outcome.scale onScreen:outcome.screen.screen];
                    }
                    break;
                case SLOverlayActionOCRImage:
                    if (outcome.image) {
                        [inner processImage:outcome.image onScreen:outcome.screen.screen];
                    }
                    break;
                case SLOverlayActionPinImage:
                    if (outcome.image) {
                        [PinWindow pinImage:outcome.image
                                      scale:outcome.scale
                                   atScreen:outcome.screen.screen
                              localCocoaRect:outcome.localCocoaRect
                                     onSave:^(CGImageRef img, CGFloat sc, NSScreen *scr) {
                            [inner saveCapturedImage:img scale:sc onScreen:scr];
                        }
                                      onOCR:^(CGImageRef img, NSScreen *scr) {
                            [inner processImage:img onScreen:scr];
                        }];
                    }
                    break;
            }
        }];
    }];
}

- (void)onCaptureScreenshot:(id)sender {
    [self startCaptureWithMode:SLCaptureModeShot];
}

- (void)onCaptureFullScreen:(id)sender {
    [self startCaptureWithMode:SLCaptureModeFullScreen];
}

- (void)onCaptureDelayed3s:(id)sender {
    if (_capturing) return;
    if (![ScreenCapturer hasPermission]) {
        [self explainScreenRecordingPermission];
        return;
    }
    __weak AppDelegate *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf startCaptureWithMode:SLCaptureModeShot];
    });
}

- (void)onCaptureText:(id)sender {
    [self startCaptureWithMode:SLCaptureModeText];
}

- (nullable NSScreen *)screenWithDisplayID:(CGDirectDisplayID)displayID {
    for (NSScreen *scr in [NSScreen screens]) {
        NSNumber *num = scr.deviceDescription[@"NSScreenNumber"];
        if (num && (CGDirectDisplayID)num.unsignedIntValue == displayID) return scr;
    }
    return nil;
}

- (void)onCaptureLastRegion:(id)sender {
    if (_capturing) return;
    NSScreen *target = _hasLastRegion ? [self screenWithDisplayID:_lastDisplayID] : nil;
    if (!target || !NSContainsRect(NSMakeRect(0, 0, target.frame.size.width, target.frame.size.height), _lastCocoaRect)) {
        [self onCaptureText:sender];
        return;
    }
    if (![ScreenCapturer hasPermission]) {
        [self explainScreenRecordingPermission];
        return;
    }

    _capturing = YES;
    __weak AppDelegate *weakSelf = self;
    [ScreenCapturer captureAllScreensExcludingPID:getpid() completion:^(NSArray<SLCapturedScreen *> *screens, NSError *error) {
        AppDelegate *s = weakSelf;
        if (!s) return;
        s->_capturing = NO;
        if (error || screens.count == 0) {
            [s handleCaptureError:error];
            return;
        }
        SLCapturedScreen *match = nil;
        for (SLCapturedScreen *cs in screens) {
            if (cs.displayID == s->_lastDisplayID) { match = cs; break; }
        }
        if (!match) {
            [s onCaptureText:nil];
            return;
        }
        [s cropAndRecognizeScreen:match cocoaRect:s->_lastCocoaRect];
    }];
}

- (void)onReadFromClipboard:(id)sender {
    CGImageRef cg = [self cgImageFromPasteboard];
    if (!cg) {
        SLResult *empty = [[SLResult alloc] init];
        if ([[NSUserDefaults standardUserDefaults] boolForKey:ShotlineShowResultHUDKey]) {
            [[ResultHUD shared] showResult:empty onScreen:[NSScreen mainScreen]];
        }
        return;
    }
    [self processImage:cg onScreen:[NSScreen mainScreen]];
    CGImageRelease(cg);
}

- (void)onReadFromFile:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[UTTypePNG, UTTypeJPEG, UTTypeHEIC, UTTypeTIFF, UTTypePDF];
    panel.allowsMultipleSelection = NO;
    panel.canChooseDirectories = NO;
    [NSApp activateIgnoringOtherApps:YES];
    if ([panel runModal] == NSModalResponseOK && panel.URL) {
        CGImageRef cg = [self cgImageFromURL:panel.URL];
        if (cg) {
            [self processImage:cg onScreen:[NSScreen mainScreen]];
            CGImageRelease(cg);
        }
    }
}

- (void)onCopyLastResult:(id)sender {
    if (_lastResultText.length == 0) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:_lastResultText forType:NSPasteboardTypeString];
}

#pragma mark - Menu

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];

    ShotlineShortcut cap = ShotlineCurrentCaptureShortcut();
    NSMenuItem *shot = [[NSMenuItem alloc] initWithTitle:L(@"Capture Screenshot")
                                                  action:@selector(onCaptureScreenshot:)
                                           keyEquivalent:@""];
    shot.target = self;
    shot.toolTip = ShotlineShortcutText(cap);
    NSString *capKey = [[HotkeyManager displayStringForKeyCode:cap.keyCode modifiers:0] lowercaseString];
    if (capKey.length == 1) { shot.keyEquivalent = capKey; shot.keyEquivalentModifierMask = cap.modifiers; }
    [menu addItem:shot];

    ShotlineShortcut s = ShotlineCurrentShortcut();
    NSMenuItem *capture = [[NSMenuItem alloc] initWithTitle:L(@"Capture Text")
                                                     action:@selector(onCaptureText:)
                                              keyEquivalent:@""];
    capture.target = self;
    capture.toolTip = ShotlineShortcutText(s);
    NSString *key = [[HotkeyManager displayStringForKeyCode:s.keyCode modifiers:0] lowercaseString];
    if (key.length == 1) { capture.keyEquivalent = key; capture.keyEquivalentModifierMask = s.modifiers; }
    [menu addItem:capture];

    NSMenuItem *captureLast = [[NSMenuItem alloc] initWithTitle:L(@"Capture Last Region")
                                                         action:@selector(onCaptureLastRegion:)
                                                  keyEquivalent:@"t"];
    captureLast.keyEquivalentModifierMask = NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift;
    captureLast.target = self;
    [menu addItem:captureLast];

    NSMenuItem *fullScreen = [[NSMenuItem alloc] initWithTitle:L(@"Capture Full Screen")
                                                        action:@selector(onCaptureFullScreen:)
                                                 keyEquivalent:@""];
    fullScreen.target = self;
    [menu addItem:fullScreen];

    NSMenuItem *delayed = [[NSMenuItem alloc] initWithTitle:L(@"Capture After 3 Seconds")
                                                     action:@selector(onCaptureDelayed3s:)
                                              keyEquivalent:@""];
    delayed.target = self;
    [menu addItem:delayed];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *fromClip = [[NSMenuItem alloc] initWithTitle:L(@"Read Text from Copied Image")
                                                      action:@selector(onReadFromClipboard:)
                                               keyEquivalent:@""];
    fromClip.target = self;
    [menu addItem:fromClip];

    NSMenuItem *fromFile = [[NSMenuItem alloc] initWithTitle:L(@"Read Text from Image File…")
                                                      action:@selector(onReadFromFile:)
                                               keyEquivalent:@""];
    fromFile.target = self;
    [menu addItem:fromFile];

    [menu addItem:[NSMenuItem separatorItem]];

    if (_lastResultText.length > 0) {
        NSString *flat = [[_lastResultText componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
        if (flat.length > 44) flat = [[flat substringToIndex:42] stringByAppendingString:@"…"];
        NSMenuItem *last = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:L(@"Latest: %@"), flat]
                                                      action:@selector(onCopyLastResult:)
                                               keyEquivalent:@""];
        last.target = self;
        [menu addItem:last];
    }

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *openFolder = [[NSMenuItem alloc] initWithTitle:L(@"Open Screenshots Folder")
                                                        action:@selector(onOpenScreenshotsFolder:)
                                                 keyEquivalent:@""];
    openFolder.target = self;
    [menu addItem:openFolder];

    if ([PinWindow pinnedCount] > 0) {
        NSMenuItem *closePins = [[NSMenuItem alloc] initWithTitle:L(@"Close All Pinned Images")
                                                           action:@selector(onCloseAllPins:)
                                                    keyEquivalent:@""];
        closePins.target = self;
        [menu addItem:closePins];
    }

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *login = [[NSMenuItem alloc] initWithTitle:L(@"Launch at login") action:@selector(onToggleLaunchAtLogin:) keyEquivalent:@""];
    login.target = self;
    login.state = (SMAppService.mainAppService.status == SMAppServiceStatusEnabled) ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:login];

    NSMenuItem *settings = [[NSMenuItem alloc] initWithTitle:L(@"Settings…") action:@selector(onSettings:) keyEquivalent:@","];
    settings.target = self;
    [menu addItem:settings];

    NSMenuItem *updates = [[NSMenuItem alloc] initWithTitle:L(@"Check for Updates…") action:@selector(onCheckUpdates:) keyEquivalent:@""];
    updates.target = self;
    [menu addItem:updates];

    NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:L(@"About Shotline") action:@selector(onAbout:) keyEquivalent:@""];
    about.target = self;
    [menu addItem:about];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:L(@"Quit") action:@selector(terminate:) keyEquivalent:@"q"];
    [menu addItem:quit];
}

- (void)onOpenScreenshotsFolder:(id)sender {
    [[NSWorkspace sharedWorkspace] openURL:[ImageExporter saveDirectory]];
}

- (void)onCloseAllPins:(id)sender {
    [PinWindow closeAll];
}

- (void)onToggleLaunchAtLogin:(id)sender {
    NSError *err = nil;
    if (SMAppService.mainAppService.status == SMAppServiceStatusEnabled) {
        [SMAppService.mainAppService unregisterAndReturnError:&err];
    } else {
        [SMAppService.mainAppService registerAndReturnError:&err];
    }
}

- (void)onSettings:(id)sender {
    SettingsWindowController *swc = [SettingsWindowController sharedController];
    __weak AppDelegate *weakSelf = self;
    swc.onCheckForUpdates = ^{ [weakSelf onCheckUpdates:nil]; };
    [NSApp activateIgnoringOtherApps:YES];
    [swc showWindow:nil];
    [swc.window makeKeyAndOrderFront:nil];
}

- (void)onCheckUpdates:(id)sender {
    [_updateChecker checkNow];
}

- (void)onAbout:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp orderFrontStandardAboutPanel:nil];
}

@end

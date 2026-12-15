#import "SelectionOverlay.h"
#import "EditorView.h"

@implementation SLOverlayOutcome

- (void)setImage:(CGImageRef)image {
    if (_image == image) return;
    if (_image) CGImageRelease(_image);
    _image = image ? CGImageRetain(image) : NULL;
}

- (void)dealloc {
    if (_image) CGImageRelease(_image);
}

@end

@interface SLOverlayView : NSView
@property (nonatomic, strong) SLCapturedScreen *captured;
@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) NSPoint startPoint;
@property (nonatomic, assign) NSPoint currentPoint;
@property (nonatomic, assign) NSRect hoveredWindowRect;
@property (nonatomic, copy) void (^onFinish)(SLCapturedScreen *screen, NSRect rect);
@property (nonatomic, copy) void (^onCancel)(void);
@end

@implementation SLOverlayView {
    NSTrackingArea *_trackingArea;
}

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) [self removeTrackingArea:_trackingArea];
    _trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                 options:NSTrackingMouseMoved | NSTrackingActiveAlways | NSTrackingInVisibleRect
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:[NSCursor crosshairCursor]];
}

- (NSRect)selectionRect {
    if (!self.dragging) return NSZeroRect;
    CGFloat x = MIN(self.startPoint.x, self.currentPoint.x);
    CGFloat y = MIN(self.startPoint.y, self.currentPoint.y);
    CGFloat w = fabs(self.currentPoint.x - self.startPoint.x);
    CGFloat h = fabs(self.currentPoint.y - self.startPoint.y);
    return NSIntersectionRect(NSMakeRect(x, y, w, h), self.bounds);
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = [NSGraphicsContext currentContext].CGContext;
    if (!ctx || !self.captured.image) return;

    CGRect bounds = self.bounds;
    CGContextDrawImage(ctx, bounds, self.captured.image);

    CGContextSetFillColorWithColor(ctx, [[NSColor blackColor] colorWithAlphaComponent:0.35].CGColor);
    CGContextFillRect(ctx, bounds);

    NSRect sel = [self selectionRect];
    BOOL isHoverHighlight = NO;
    if (sel.size.width < 1 && !self.dragging && !NSIsEmptyRect(self.hoveredWindowRect)) {
        sel = self.hoveredWindowRect;
        isHoverHighlight = YES;
    }
    if (sel.size.width >= 1 && sel.size.height >= 1) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, sel);
        CGContextDrawImage(ctx, bounds, self.captured.image);
        CGContextRestoreGState(ctx);

        [[[NSColor blackColor] colorWithAlphaComponent:0.45] setStroke];
        NSBezierPath *outer = [NSBezierPath bezierPathWithRect:NSInsetRect(sel, -0.5, -0.5)];
        outer.lineWidth = 1.0;
        [outer stroke];

        [(isHoverHighlight ? [NSColor colorWithSRGBRed:0.23 green:0.51 blue:0.96 alpha:0.95] : [NSColor whiteColor]) setStroke];
        NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(sel, 0.5, 0.5)];
        border.lineWidth = isHoverHighlight ? 2.0 : 1.5;
        [border stroke];

        CGFloat scale = (bounds.size.width > 0 && self.captured.image)
            ? (CGFloat)CGImageGetWidth(self.captured.image) / bounds.size.width
            : 1.0;
        NSString *label = [NSString stringWithFormat:@"%ld × %ld",
                           (long)llround(sel.size.width * scale),
                           (long)llround(sel.size.height * scale)];
        NSDictionary *attrs = @{
            NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: [NSColor whiteColor],
        };
        NSSize textSize = [label sizeWithAttributes:attrs];
        CGFloat padX = 6, padY = 3;
        CGFloat badgeW = textSize.width + padX * 2;
        CGFloat badgeH = textSize.height + padY * 2;
        CGFloat badgeX = NSMaxX(sel) - badgeW;
        if (badgeX < 4) badgeX = NSMinX(sel);
        CGFloat badgeY = NSMinY(sel) - badgeH - 6;
        if (badgeY < 4) badgeY = NSMaxY(sel) + 6;
        if (badgeY + badgeH > NSMaxY(bounds) - 4) badgeY = NSMinY(sel) + 6;

        NSRect badgeRect = NSMakeRect(badgeX, badgeY, badgeW, badgeH);
        [[[NSColor blackColor] colorWithAlphaComponent:0.75] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:badgeRect xRadius:4 yRadius:4] fill];
        [label drawAtPoint:NSMakePoint(badgeX + padX, badgeY + padY) withAttributes:attrs];
    }
}

- (NSPoint)clampedLocalPoint:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    p.x = MAX(0, MIN(self.bounds.size.width, p.x));
    p.y = MAX(0, MIN(self.bounds.size.height, p.y));
    return p;
}

- (void)mouseMoved:(NSEvent *)event {
    if (self.dragging) return;
    NSPoint p = [self clampedLocalPoint:event];
    NSRect hit = [ScreenCapturer hitTestWindowRects:self.captured.windowRects atPoint:p];
    if (!NSEqualRects(hit, self.hoveredWindowRect)) {
        self.hoveredWindowRect = hit;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseDown:(NSEvent *)event {
    self.dragging = YES;
    self.startPoint = [self clampedLocalPoint:event];
    self.currentPoint = self.startPoint;
    [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.dragging) return;
    self.currentPoint = [self clampedLocalPoint:event];
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    if (!self.dragging) return;
    self.currentPoint = [self clampedLocalPoint:event];
    NSRect sel = [self selectionRect];
    self.dragging = NO;

    if (sel.size.width < 4.0 || sel.size.height < 4.0) {
        if (!NSIsEmptyRect(self.hoveredWindowRect)) {
            if (self.onFinish) self.onFinish(self.captured, self.hoveredWindowRect);
        } else {
            if (self.onCancel) self.onCancel();
        }
    } else {
        if (self.onFinish) self.onFinish(self.captured, sel);
    }
}

- (void)rightMouseDown:(NSEvent *)event {
    if (self.onCancel) self.onCancel();
}

- (void)keyDown:(NSEvent *)event {
    NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    if (event.keyCode == 53) {
        if (self.onCancel) self.onCancel();
        return;
    }
    if ((mods & NSEventModifierFlagCommand) && [event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"a"]) {
        if (self.onFinish) self.onFinish(self.captured, self.bounds);
    }
}

- (void)cancelOperation:(id)sender {
    if (self.onCancel) self.onCancel();
}

@end

@interface SLOverlayWindow : NSWindow
@end

@implementation SLOverlayWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
@end

@interface SelectionOverlay () {
    NSMutableArray<SLOverlayWindow *> *_windows;
    NSRunningApplication *_previousApp;
    void (^_completion)(SLOverlayOutcome *);
    id _escMonitor;
    SLCaptureMode _mode;
    BOOL _inEditor;
}
@end

@implementation SelectionOverlay

+ (instancetype)shared {
    static SelectionOverlay *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[SelectionOverlay alloc] init]; });
    return instance;
}

+ (void)showWithScreens:(NSArray<SLCapturedScreen *> *)screens
                   mode:(SLCaptureMode)mode
            previousApp:(nullable NSRunningApplication *)previousApp
             completion:(void (^)(SLOverlayOutcome *outcome))completion {
    [[self shared] startWithScreens:screens mode:mode previousApp:previousApp completion:completion];
}

+ (void)cancel {
    SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
    o.action = SLOverlayActionCancel;
    [[self shared] finishWithOutcome:o];
}

- (void)startWithScreens:(NSArray<SLCapturedScreen *> *)screens
                    mode:(SLCaptureMode)mode
             previousApp:(nullable NSRunningApplication *)previousApp
              completion:(void (^)(SLOverlayOutcome *))completion {
    [self closeSilently];

    if (screens.count == 0) {
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionCancel;
        if (completion) completion(o);
        return;
    }

    _mode = mode;
    _inEditor = NO;
    _previousApp = previousApp;
    _completion = [completion copy];
    _windows = [NSMutableArray arrayWithCapacity:screens.count];

    __weak SelectionOverlay *weakSelf = self;
    for (SLCapturedScreen *cs in screens) {
        SLOverlayWindow *win = [[SLOverlayWindow alloc] initWithContentRect:cs.screen.frame
                                                                  styleMask:NSWindowStyleMaskBorderless
                                                                    backing:NSBackingStoreBuffered
                                                                      defer:NO];
        win.level = NSScreenSaverWindowLevel;
        win.opaque = YES;
        win.hasShadow = NO;
        win.ignoresMouseEvents = NO;
        win.acceptsMouseMovedEvents = YES;
        win.releasedWhenClosed = NO;
        win.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                 NSWindowCollectionBehaviorFullScreenAuxiliary |
                                 NSWindowCollectionBehaviorStationary;

        SLOverlayView *view = [[SLOverlayView alloc] initWithFrame:NSMakeRect(0, 0, cs.screen.frame.size.width, cs.screen.frame.size.height)];
        view.captured = cs;
        view.onFinish = ^(SLCapturedScreen *screen, NSRect rect) {
            [weakSelf handleSelectionOnWindow:win screen:screen rect:rect];
        };
        view.onCancel = ^{
            SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
            o.action = SLOverlayActionCancel;
            [weakSelf finishWithOutcome:o];
        };

        win.contentView = view;
        [win setFrame:cs.screen.frame display:YES];
        [_windows addObject:win];
    }

    [NSApp activateIgnoringOtherApps:YES];
    SLOverlayWindow *keyCandidate = nil;
    NSPoint mouse = [NSEvent mouseLocation];
    for (SLOverlayWindow *win in _windows) {
        [win orderFrontRegardless];
        if (NSPointInRect(mouse, win.frame)) keyCandidate = win;
    }
    SLOverlayWindow *targetWin = keyCandidate ?: _windows.firstObject;
    [targetWin makeKeyAndOrderFront:nil];
    [targetWin makeFirstResponder:targetWin.contentView];

    if (_mode == SLCaptureModeFullScreen && [targetWin.contentView isKindOfClass:[SLOverlayView class]]) {
        SLOverlayView *ov = (SLOverlayView *)targetWin.contentView;
        [self handleSelectionOnWindow:targetWin screen:ov.captured rect:ov.bounds];
    }

    _escMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent * _Nullable(NSEvent * _Nonnull event) {
        if (event.keyCode == 53) {
            if ([[NSApp keyWindow].firstResponder isKindOfClass:[NSTextView class]]) {
                return event; // Let inline text editor commit instead of closing the overlay
            }
            SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
            o.action = SLOverlayActionCancel;
            [weakSelf finishWithOutcome:o];
            return nil;
        }
        return event;
    }];
}

- (void)handleSelectionOnWindow:(SLOverlayWindow *)win screen:(SLCapturedScreen *)screen rect:(NSRect)rect {
    if (_mode == SLCaptureModeText) {
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionSelectRegion;
        o.screen = screen;
        o.localCocoaRect = rect;
        [self finishWithOutcome:o];
        return;
    }

    if (_inEditor) return;
    _inEditor = YES;

    EditorView *editor = [[EditorView alloc] initWithFrame:win.contentView.bounds
                                            capturedScreen:screen
                                             selectionRect:rect];
    __weak SelectionOverlay *weakSelf = self;
    editor.onCopy = ^(CGImageRef image, CGFloat scale, NSRect cocoaRect) {
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionCopyImage;
        o.screen = screen;
        o.localCocoaRect = cocoaRect;
        o.image = image;
        o.scale = scale;
        [weakSelf finishWithOutcome:o];
    };
    editor.onSave = ^(CGImageRef image, CGFloat scale, NSRect cocoaRect) {
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionSaveImage;
        o.screen = screen;
        o.localCocoaRect = cocoaRect;
        o.image = image;
        o.scale = scale;
        [weakSelf finishWithOutcome:o];
    };
    editor.onOCR = ^(CGImageRef rawImage, NSRect cocoaRect) {
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionOCRImage;
        o.screen = screen;
        o.localCocoaRect = cocoaRect;
        o.image = rawImage;
        [weakSelf finishWithOutcome:o];
    };
    editor.onPin = ^(CGImageRef image, CGFloat scale, NSRect cocoaRect) {
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionPinImage;
        o.screen = screen;
        o.localCocoaRect = cocoaRect;
        o.image = image;
        o.scale = scale;
        [weakSelf finishWithOutcome:o];
    };
    editor.onCancel = ^{
        SLOverlayOutcome *o = [[SLOverlayOutcome alloc] init];
        o.action = SLOverlayActionCancel;
        [weakSelf finishWithOutcome:o];
    };

    win.contentView = editor;
    [win makeKeyAndOrderFront:nil];
    [win makeFirstResponder:editor];
}

- (void)closeSilently {
    if (_escMonitor) {
        [NSEvent removeMonitor:_escMonitor];
        _escMonitor = nil;
    }
    for (SLOverlayWindow *win in _windows) {
        [win orderOut:nil];
    }
    [_windows removeAllObjects];
    _inEditor = NO;
}

- (void)finishWithOutcome:(SLOverlayOutcome *)outcome {
    void (^cb)(SLOverlayOutcome *) = _completion;
    _completion = nil;
    NSRunningApplication *prev = _previousApp;
    _previousApp = nil;

    [self closeSilently];

    if (prev && !prev.isTerminated && prev.processIdentifier != getpid()) {
        [prev activateWithOptions:0];
    }

    if (cb) cb(outcome);
}

@end

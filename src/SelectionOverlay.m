#import "SelectionOverlay.h"

@class TLOverlayWindow;

@interface TLOverlayView : NSView
@property (nonatomic, strong) TLCapturedScreen *captured;
@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) NSPoint startPoint;
@property (nonatomic, assign) NSPoint currentPoint;
@property (nonatomic, copy) void (^onFinish)(TLCapturedScreen * _Nullable screen, NSRect rect);
@property (nonatomic, copy) void (^onCancel)(void);
@end

@implementation TLOverlayView

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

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
    // Draw frozen screen image
    CGContextDrawImage(ctx, bounds, self.captured.image);

    // Dim overlay (~35% black)
    CGContextSetFillColorWithColor(ctx, [[NSColor blackColor] colorWithAlphaComponent:0.35].CGColor);
    CGContextFillRect(ctx, bounds);

    NSRect sel = [self selectionRect];
    if (sel.size.width >= 1 && sel.size.height >= 1) {
        // Reveal original bright image inside selection
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, sel);
        CGContextDrawImage(ctx, bounds, self.captured.image);
        CGContextRestoreGState(ctx);

        // Crisp white border + subtle dark outer hairline for light backgrounds
        [[[NSColor blackColor] colorWithAlphaComponent:0.45] setStroke];
        NSBezierPath *outer = [NSBezierPath bezierPathWithRect:NSInsetRect(sel, -0.5, -0.5)];
        outer.lineWidth = 1.0;
        [outer stroke];

        [[NSColor whiteColor] setStroke];
        NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(sel, 0.5, 0.5)];
        border.lineWidth = 1.5;
        [border stroke];

        // Size badge (points)
        NSString *label = [NSString stringWithFormat:@"%d × %d", (int)llround(sel.size.width), (int)llround(sel.size.height)];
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
    // Cross-screen drag: keep selection within the screen where the drag started.
    p.x = MAX(0, MIN(self.bounds.size.width, p.x));
    p.y = MAX(0, MIN(self.bounds.size.height, p.y));
    return p;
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
        if (self.onCancel) self.onCancel();
    } else {
        if (self.onFinish) self.onFinish(self.captured, sel);
    }
}

- (void)rightMouseDown:(NSEvent *)event {
    if (self.onCancel) self.onCancel();
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 53) { // Escape
        if (self.onCancel) self.onCancel();
    }
}

- (void)cancelOperation:(id)sender {
    if (self.onCancel) self.onCancel();
}

@end

@interface TLOverlayWindow : NSWindow
@end

@implementation TLOverlayWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
@end

@interface SelectionOverlay () {
    NSMutableArray<TLOverlayWindow *> *_windows;
    NSRunningApplication *_previousApp;
    void (^_completion)(TLCapturedScreen * _Nullable, NSRect);
    id _escMonitor;
}
@end

@implementation SelectionOverlay

+ (instancetype)shared {
    static SelectionOverlay *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[SelectionOverlay alloc] init]; });
    return instance;
}

+ (void)showWithScreens:(NSArray<TLCapturedScreen *> *)screens
            previousApp:(nullable NSRunningApplication *)previousApp
             completion:(void (^)(TLCapturedScreen * _Nullable selectedScreen, NSRect localCocoaRect))completion {
    [[self shared] startWithScreens:screens previousApp:previousApp completion:completion];
}

+ (void)cancel {
    [[self shared] closeWithScreen:nil rect:NSZeroRect];
}

- (void)startWithScreens:(NSArray<TLCapturedScreen *> *)screens
             previousApp:(nullable NSRunningApplication *)previousApp
              completion:(void (^)(TLCapturedScreen * _Nullable, NSRect))completion {
    [self closeSilently];

    if (screens.count == 0) {
        if (completion) completion(nil, NSZeroRect);
        return;
    }

    _previousApp = previousApp;
    _completion = [completion copy];
    _windows = [NSMutableArray arrayWithCapacity:screens.count];

    __weak SelectionOverlay *weakSelf = self;
    for (TLCapturedScreen *cs in screens) {
        TLOverlayWindow *win = [[TLOverlayWindow alloc] initWithContentRect:cs.screen.frame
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

        TLOverlayView *view = [[TLOverlayView alloc] initWithFrame:NSMakeRect(0, 0, cs.screen.frame.size.width, cs.screen.frame.size.height)];
        view.captured = cs;
        view.onFinish = ^(TLCapturedScreen *screen, NSRect rect) {
            [weakSelf closeWithScreen:screen rect:rect];
        };
        view.onCancel = ^{
            [weakSelf closeWithScreen:nil rect:NSZeroRect];
        };

        win.contentView = view;
        [win setFrame:cs.screen.frame display:YES];
        [_windows addObject:win];
    }

    // Activate so Esc is delivered immediately, then order windows front.
    [NSApp activateIgnoringOtherApps:YES];
    TLOverlayWindow *keyCandidate = nil;
    NSPoint mouse = [NSEvent mouseLocation];
    for (TLOverlayWindow *win in _windows) {
        [win orderFrontRegardless];
        if (NSPointInRect(mouse, win.frame)) keyCandidate = win;
    }
    TLOverlayWindow *targetWin = keyCandidate ?: _windows.firstObject;
    [targetWin makeKeyAndOrderFront:nil];
    [targetWin makeFirstResponder:targetWin.contentView];

    _escMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent * _Nullable(NSEvent * _Nonnull event) {
        if (event.keyCode == 53) {
            [weakSelf closeWithScreen:nil rect:NSZeroRect];
            return nil;
        }
        return event;
    }];
}

- (void)closeSilently {
    if (_escMonitor) {
        [NSEvent removeMonitor:_escMonitor];
        _escMonitor = nil;
    }
    for (TLOverlayWindow *win in _windows) {
        [win orderOut:nil];
    }
    [_windows removeAllObjects];
}

- (void)closeWithScreen:(nullable TLCapturedScreen *)screen rect:(NSRect)rect {
    void (^cb)(TLCapturedScreen * _Nullable, NSRect) = _completion;
    _completion = nil;
    NSRunningApplication *prev = _previousApp;
    _previousApp = nil;

    [self closeSilently];

    if (prev && !prev.isTerminated && prev.processIdentifier != getpid()) {
        [prev activateWithOptions:0];
    }

    if (cb) cb(screen, rect);
}

@end

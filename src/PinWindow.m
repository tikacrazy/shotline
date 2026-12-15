#import "PinWindow.h"
#import "ImageExporter.h"
#import "Localization.h"

@interface SLPinPanel : NSPanel
@end

@implementation SLPinPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface SLPinContentView : NSView
@property (nonatomic, assign) CGImageRef image;
@property (nonatomic, assign) CGFloat scale;
@property (nonatomic, assign) CGFloat zoom; // 0.25 .. 4.0
@property (nonatomic, assign) NSSize basePointSize;
@property (nonatomic, copy) void (^onDoubleClick)(void);
@property (nonatomic, copy) void (^onZoomDelta)(CGFloat factor);
@property (nonatomic, copy) NSMenu * (^onContextMenu)(void);
@end

@implementation SLPinContentView {
    NSPoint _dragStartScreen;
    NSPoint _windowOriginStart;
}

- (void)setImage:(CGImageRef)image {
    if (_image == image) return;
    if (_image) CGImageRelease(_image);
    _image = image ? CGImageRetain(image) : NULL;
}

- (void)dealloc {
    if (_image) CGImageRelease(_image);
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = [NSGraphicsContext currentContext].CGContext;
    if (!ctx || !_image) return;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, self.bounds, _image);

    [[[NSColor whiteColor] colorWithAlphaComponent:0.28] setStroke];
    NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, 0.5, 0.5)];
    border.lineWidth = 1.0;
    [border stroke];
}

- (void)mouseDown:(NSEvent *)event {
    if (event.clickCount == 2) {
        if (self.onDoubleClick) self.onDoubleClick();
        return;
    }
    _dragStartScreen = [NSEvent mouseLocation];
    _windowOriginStart = self.window.frame.origin;
}

- (void)mouseDragged:(NSEvent *)event {
    NSPoint cur = [NSEvent mouseLocation];
    NSPoint newOrigin = NSMakePoint(_windowOriginStart.x + (cur.x - _dragStartScreen.x),
                                    _windowOriginStart.y + (cur.y - _dragStartScreen.y));
    [self.window setFrameOrigin:newOrigin];
}

- (void)scrollWheel:(NSEvent *)event {
    CGFloat delta = event.scrollingDeltaY;
    if (fabs(delta) < 0.01) return;
    CGFloat factor = 1.0 + delta * 0.01;
    factor = MAX(0.8, MIN(1.25, factor));
    if (self.onZoomDelta) self.onZoomDelta(factor);
}

- (void)magnifyWithEvent:(NSEvent *)event {
    CGFloat factor = 1.0 + event.magnification;
    if (self.onZoomDelta) self.onZoomDelta(factor);
}

- (NSMenu *)menuForEvent:(NSEvent *)event {
    return self.onContextMenu ? self.onContextMenu() : nil;
}

@end

@interface PinWindow ()
@property (nonatomic, strong) SLPinPanel *panel;
@property (nonatomic, strong) SLPinContentView *view;
@property (nonatomic, copy) void (^onSaveBlock)(CGImageRef, CGFloat, NSScreen *);
@property (nonatomic, copy) void (^onOCRBlock)(CGImageRef, NSScreen *);
@end

@implementation PinWindow

+ (NSMutableArray<PinWindow *> *)activePins {
    static NSMutableArray<PinWindow *> *pins;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pins = [NSMutableArray array]; });
    return pins;
}

+ (NSUInteger)pinnedCount {
    return [self activePins].count;
}

+ (void)closeAll {
    NSArray<PinWindow *> *copy = [[self activePins] copy];
    for (PinWindow *pw in copy) {
        [pw close];
    }
}

+ (void)pinImage:(CGImageRef)image
           scale:(CGFloat)scale
        atScreen:(nullable NSScreen *)screen
   localCocoaRect:(NSRect)localRect
          onSave:(void (^)(CGImageRef image, CGFloat scale, NSScreen * _Nullable screen))onSave
           onOCR:(void (^)(CGImageRef image, NSScreen * _Nullable screen))onOCR {
    if (!image) return;
    CGFloat effectiveScale = (scale > 0) ? scale : 1.0;
    NSSize basePt = NSMakeSize(CGImageGetWidth(image) / effectiveScale,
                               CGImageGetHeight(image) / effectiveScale);
    if (basePt.width < 4 || basePt.height < 4) return;

    NSScreen *scr = screen ?: [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSRect globalRect = NSMakeRect(scr.frame.origin.x + localRect.origin.x,
                                   scr.frame.origin.y + localRect.origin.y,
                                   basePt.width,
                                   basePt.height);

    PinWindow *pw = [[PinWindow alloc] init];
    pw.onSaveBlock = onSave;
    pw.onOCRBlock = onOCR;

    SLPinPanel *panel = [[SLPinPanel alloc] initWithContentRect:globalRect
                                                      styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                                        backing:NSBackingStoreBuffered
                                                          defer:NO];
    panel.level = NSFloatingWindowLevel;
    panel.opaque = NO;
    panel.backgroundColor = [NSColor clearColor];
    panel.hasShadow = YES;
    panel.hidesOnDeactivate = NO;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

    SLPinContentView *view = [[SLPinContentView alloc] initWithFrame:NSMakeRect(0, 0, basePt.width, basePt.height)];
    view.image = image;
    view.scale = effectiveScale;
    view.zoom = 1.0;
    view.basePointSize = basePt;

    __weak PinWindow *weakPW = pw;
    view.onDoubleClick = ^{ [weakPW close]; };
    view.onZoomDelta = ^(CGFloat factor) { [weakPW applyZoomFactor:factor]; };
    view.onContextMenu = ^NSMenu *{ return [weakPW buildContextMenu]; };

    panel.contentView = view;
    pw.panel = panel;
    pw.view = view;

    [[self activePins] addObject:pw];
    [panel orderFrontRegardless];
}

- (void)applyZoomFactor:(CGFloat)factor {
    CGFloat nextZoom = MAX(0.25, MIN(4.0, _view.zoom * factor));
    if (fabs(nextZoom - _view.zoom) < 0.001) return;
    _view.zoom = nextZoom;

    NSRect cur = _panel.frame;
    CGFloat newW = round(_view.basePointSize.width * nextZoom);
    CGFloat newH = round(_view.basePointSize.height * nextZoom);
    CGFloat cx = NSMidX(cur);
    CGFloat cy = NSMidY(cur);
    NSRect next = NSMakeRect(round(cx - newW * 0.5), round(cy - newH * 0.5), newW, newH);
    [_panel setFrame:next display:YES];
    [_view setFrameSize:NSMakeSize(newW, newH)];
    [_view setNeedsDisplay:YES];
}

- (NSMenu *)buildContextMenu {
    NSMenu *m = [[NSMenu alloc] init];

    NSMenuItem *copy = [[NSMenuItem alloc] initWithTitle:L(@"Copy") action:@selector(onMenuCopy:) keyEquivalent:@""];
    copy.target = self;
    [m addItem:copy];

    NSMenuItem *save = [[NSMenuItem alloc] initWithTitle:L(@"Save…") action:@selector(onMenuSave:) keyEquivalent:@""];
    save.target = self;
    [m addItem:save];

    NSMenuItem *ocr = [[NSMenuItem alloc] initWithTitle:L(@"Capture Text") action:@selector(onMenuOCR:) keyEquivalent:@""];
    ocr.target = self;
    [m addItem:ocr];

    [m addItem:[NSMenuItem separatorItem]];

    NSMenuItem *opRoot = [[NSMenuItem alloc] initWithTitle:L(@"Opacity") action:nil keyEquivalent:@""];
    NSMenu *opSub = [[NSMenu alloc] init];
    CGFloat curAlpha = _panel.alphaValue;
    for (NSNumber *pct in @[@100, @75, @50]) {
        CGFloat val = pct.doubleValue / 100.0;
        NSMenuItem *oi = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"%ld%%", (long)pct.integerValue]
                                                    action:@selector(onMenuOpacity:)
                                             keyEquivalent:@""];
        oi.target = self;
        oi.tag = pct.integerValue;
        oi.state = (fabs(curAlpha - val) < 0.05) ? NSControlStateValueOn : NSControlStateValueOff;
        [opSub addItem:oi];
    }
    opRoot.submenu = opSub;
    [m addItem:opRoot];

    [m addItem:[NSMenuItem separatorItem]];

    NSMenuItem *closeItem = [[NSMenuItem alloc] initWithTitle:L(@"Close") action:@selector(onMenuClose:) keyEquivalent:@""];
    closeItem.target = self;
    [m addItem:closeItem];

    NSMenuItem *closeAll = [[NSMenuItem alloc] initWithTitle:L(@"Close All Pinned Images") action:@selector(onMenuCloseAll:) keyEquivalent:@""];
    closeAll.target = self;
    [m addItem:closeAll];

    return m;
}

- (void)onMenuCopy:(id)sender {
    [ImageExporter copyImageToPasteboard:_view.image scale:_view.scale];
}

- (void)onMenuSave:(id)sender {
    if (self.onSaveBlock) self.onSaveBlock(_view.image, _view.scale, _panel.screen);
}

- (void)onMenuOCR:(id)sender {
    if (self.onOCRBlock) self.onOCRBlock(_view.image, _panel.screen);
}

- (void)onMenuOpacity:(NSMenuItem *)sender {
    _panel.alphaValue = MAX(0.2, MIN(1.0, sender.tag / 100.0));
}

- (void)onMenuClose:(id)sender {
    [self close];
}

- (void)onMenuCloseAll:(id)sender {
    [PinWindow closeAll];
}

- (void)close {
    [_panel orderOut:nil];
    _panel = nil;
    [[PinWindow activePins] removeObject:self];
}

@end

#import "ResultHUD.h"
#import "Localization.h"

@interface SLHUDView : NSVisualEffectView
@property (nonatomic, copy) void (^onMouseEntered)(void);
@property (nonatomic, copy) void (^onMouseExited)(void);
@property (nonatomic, copy) void (^onClick)(void);
@end

@implementation SLHUDView {
    NSTrackingArea *_tracking;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_tracking) [self removeTrackingArea:_tracking];
    _tracking = [[NSTrackingArea alloc] initWithRect:self.bounds
                                             options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect
                                               owner:self
                                            userInfo:nil];
    [self addTrackingArea:_tracking];
}

- (void)mouseEntered:(NSEvent *)event {
    if (self.onMouseEntered) self.onMouseEntered();
}

- (void)mouseExited:(NSEvent *)event {
    if (self.onMouseExited) self.onMouseExited();
}

- (void)mouseUp:(NSEvent *)event {
    if (self.onClick) self.onClick();
}

@end

@interface SLHUDPanel : NSPanel
@end

@implementation SLHUDPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface ResultHUD () <NSWindowDelegate> {
    SLHUDPanel *_panel;
    NSTimer *_dismissTimer;
    BOOL _hovering;
    SLResult *_currentResult;
    NSURL *_savedFileURL;
    NSWindow *_editorWindow;
    NSTextView *_editorTextView;
}
@end

@implementation ResultHUD

+ (instancetype)shared {
    static ResultHUD *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[ResultHUD alloc] init]; });
    return instance;
}

- (void)hide {
    [_dismissTimer invalidate];
    _dismissTimer = nil;
    [_panel orderOut:nil];
}

- (void)scheduleDismiss {
    [_dismissTimer invalidate];
    _dismissTimer = nil;
    if (_hovering) return;
    __weak ResultHUD *weakSelf = self;
    _dismissTimer = [NSTimer scheduledTimerWithTimeInterval:2.6 repeats:NO block:^(NSTimer * _Nonnull timer) {
        [weakSelf hide];
    }];
}

+ (BOOL)isWebURL:(NSString *)str {
    NSURL *url = [NSURL URLWithString:str];
    if (!url || !url.scheme) return NO;
    NSString *scheme = url.scheme.lowercaseString;
    return ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) && url.host.length > 0;
}

- (void)showSavedFileURL:(NSURL *)fileURL onScreen:(nullable NSScreen *)screen {
    _currentResult = nil;
    _savedFileURL = fileURL;
    [_dismissTimer invalidate];
    _dismissTimer = nil;
    _hovering = NO;

    [self ensurePanel];
    SLHUDView *bg = [self makeBackgroundView];
    _panel.contentView = bg;

    NSStackView *stack = [self makeStackInView:bg];

    NSTextField *titleLabel = [NSTextField labelWithString:L(@"Screenshot saved")];
    titleLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    titleLabel.textColor = [NSColor labelColor];
    [stack addArrangedSubview:titleLabel];

    NSTextField *previewLabel = [NSTextField wrappingLabelWithString:fileURL.lastPathComponent ?: @""];
    previewLabel.font = [NSFont systemFontOfSize:12];
    previewLabel.textColor = [NSColor secondaryLabelColor];
    previewLabel.maximumNumberOfLines = 1;
    previewLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [previewLabel.widthAnchor constraintLessThanOrEqualToConstant:292].active = YES;
    [stack addArrangedSubview:previewLabel];

    NSButton *btn = [NSButton buttonWithTitle:L(@"Open in Finder") target:self action:@selector(onOpenInFinder:)];
    btn.controlSize = NSControlSizeSmall;
    btn.bezelStyle = NSBezelStyleRounded;
    [stack addArrangedSubview:btn];

    [self presentView:bg onScreen:screen];
}

- (void)onOpenInFinder:(id)sender {
    if (_savedFileURL) {
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[_savedFileURL]];
    }
    [self hide];
}

- (void)ensurePanel {
    if (_panel) return;
    _panel = [[SLHUDPanel alloc] initWithContentRect:NSMakeRect(0, 0, 320, 84)
                                           styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    _panel.level = NSFloatingWindowLevel;
    _panel.opaque = NO;
    _panel.backgroundColor = [NSColor clearColor];
    _panel.hasShadow = YES;
    _panel.hidesOnDeactivate = NO;
    _panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
}

- (SLHUDView *)makeBackgroundView {
    SLHUDView *bg = [[SLHUDView alloc] initWithFrame:NSMakeRect(0, 0, 320, 84)];
    __weak ResultHUD *weakSelf = self;
    bg.onMouseEntered = ^{
        ResultHUD *s = weakSelf;
        if (!s) return;
        s->_hovering = YES;
        [s->_dismissTimer invalidate];
        s->_dismissTimer = nil;
    };
    bg.onMouseExited = ^{
        ResultHUD *s = weakSelf;
        if (!s) return;
        s->_hovering = NO;
        [s scheduleDismiss];
    };
    bg.onClick = ^{
        ResultHUD *s = weakSelf;
        if (!s) return;
        if (s->_savedFileURL) [s onOpenInFinder:nil];
        else [s openEditorWindow];
    };
    bg.material = NSVisualEffectMaterialPopover;
    bg.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    bg.state = NSVisualEffectStateActive;
    bg.wantsLayer = YES;
    bg.layer.cornerRadius = 12;
    bg.layer.masksToBounds = YES;
    bg.layer.borderWidth = 0.5;
    bg.layer.borderColor = [[NSColor separatorColor] colorWithAlphaComponent:0.4].CGColor;
    return bg;
}

- (NSStackView *)makeStackInView:(NSView *)bg {
    NSStackView *stack = [[NSStackView alloc] init];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 4;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [bg addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:bg.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:bg.bottomAnchor constant:-12],
        [stack.leadingAnchor constraintEqualToAnchor:bg.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:bg.trailingAnchor constant:-14],
        [bg.widthAnchor constraintEqualToConstant:320],
    ]];
    return stack;
}

- (void)presentView:(NSView *)bg onScreen:(nullable NSScreen *)screen {
    [bg layoutSubtreeIfNeeded];
    NSSize fit = bg.fittingSize;
    NSScreen *targetScreen = screen ?: [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSRect visible = targetScreen.visibleFrame;
    CGFloat w = MAX(320, fit.width);
    CGFloat h = fit.height;
    CGFloat x = NSMaxX(visible) - w - 16;
    CGFloat y = NSMaxY(visible) - h - 16;

    [_panel setFrame:NSMakeRect(x, y, w, h) display:YES];
    [_panel orderFrontRegardless];
    [self scheduleDismiss];
}

- (void)showResult:(SLResult *)result onScreen:(nullable NSScreen *)screen {
    _currentResult = result;
    _savedFileURL = nil;
    [_dismissTimer invalidate];
    _dismissTimer = nil;
    _hovering = NO;

    [self ensurePanel];
    SLHUDView *bg = [self makeBackgroundView];
    _panel.contentView = bg;

    BOOL hasText = result.text.length > 0;
    BOOL hasBarcode = result.barcodes.count > 0;
    NSString *firstBarcode = result.barcodes.firstObject;

    NSString *title = nil;
    NSString *preview = nil;
    NSString *actionTitle = nil;
    SEL actionSel = nil;

    if (hasText) {
        title = [NSString stringWithFormat:L(@"Copied %lu characters"), (unsigned long)result.characterCount];
        preview = result.text;
        if (hasBarcode) {
            actionTitle = L(@"Copy QR Code");
            actionSel = @selector(onCopyBarcode:);
        }
    } else if (hasBarcode) {
        title = L(@"Copied QR code");
        preview = firstBarcode;
        if ([ResultHUD isWebURL:firstBarcode]) {
            actionTitle = L(@"Open Link");
            actionSel = @selector(onOpenLink:);
        }
    } else {
        title = L(@"No text found");
    }

    NSStackView *stack = [self makeStackInView:bg];

    NSTextField *titleLabel = [NSTextField labelWithString:title];
    titleLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    titleLabel.textColor = [NSColor labelColor];
    [stack addArrangedSubview:titleLabel];

    if (preview.length > 0) {
        NSTextField *previewLabel = [NSTextField wrappingLabelWithString:preview];
        previewLabel.font = [NSFont systemFontOfSize:12];
        previewLabel.textColor = [NSColor secondaryLabelColor];
        previewLabel.maximumNumberOfLines = 2;
        previewLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [previewLabel.widthAnchor constraintLessThanOrEqualToConstant:292].active = YES;
        [stack addArrangedSubview:previewLabel];
    }

    if (actionTitle && actionSel) {
        NSButton *btn = [NSButton buttonWithTitle:actionTitle target:self action:actionSel];
        btn.controlSize = NSControlSizeSmall;
        btn.bezelStyle = NSBezelStyleRounded;
        [stack addArrangedSubview:btn];
    }

    [self presentView:bg onScreen:screen];
}

- (void)onCopyBarcode:(id)sender {
    NSString *code = _currentResult.barcodes.firstObject;
    if (code.length == 0) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:code forType:NSPasteboardTypeString];
    [self hide];
}

- (void)onOpenLink:(id)sender {
    NSString *code = _currentResult.barcodes.firstObject;
    NSURL *url = code.length > 0 ? [NSURL URLWithString:code] : nil;
    if (url) {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
    [self hide];
}

- (void)openEditorWindow {
    NSString *content = _currentResult.text.length > 0 ? _currentResult.text : _currentResult.barcodes.firstObject;
    if (content.length == 0) return;

    [self hide];

    if (!_editorWindow) {
        _editorWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 440, 260)
                                                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        _editorWindow.title = L(@"Captured Text");
        _editorWindow.releasedWhenClosed = NO;
        _editorWindow.minSize = NSMakeSize(300, 180);

        NSView *cv = _editorWindow.contentView;
        NSScrollView *scroll = [[NSScrollView alloc] init];
        scroll.hasVerticalScroller = YES;
        scroll.borderType = NSBezelBorder;
        scroll.translatesAutoresizingMaskIntoConstraints = NO;

        _editorTextView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 180)];
        _editorTextView.font = [NSFont systemFontOfSize:13];
        _editorTextView.richText = NO;
        _editorTextView.automaticQuoteSubstitutionEnabled = NO;
        _editorTextView.automaticDashSubstitutionEnabled = NO;
        scroll.documentView = _editorTextView;
        [cv addSubview:scroll];

        NSButton *copyBtn = [NSButton buttonWithTitle:L(@"Copy") target:self action:@selector(onCopyEdited:)];
        copyBtn.keyEquivalent = @"\r";
        copyBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [cv addSubview:copyBtn];

        [NSLayoutConstraint activateConstraints:@[
            [scroll.topAnchor constraintEqualToAnchor:cv.topAnchor constant:12],
            [scroll.leadingAnchor constraintEqualToAnchor:cv.leadingAnchor constant:12],
            [scroll.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor constant:-12],
            [scroll.bottomAnchor constraintEqualToAnchor:copyBtn.topAnchor constant:-10],
            [copyBtn.trailingAnchor constraintEqualToAnchor:cv.trailingAnchor constant:-12],
            [copyBtn.bottomAnchor constraintEqualToAnchor:cv.bottomAnchor constant:-12],
        ]];
        [_editorWindow center];
    }

    _editorTextView.string = content;
    [NSApp activateIgnoringOtherApps:YES];
    [_editorWindow makeKeyAndOrderFront:nil];
}

- (void)onCopyEdited:(id)sender {
    NSString *text = _editorTextView.string ?: @"";
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:text forType:NSPasteboardTypeString];
    [_editorWindow orderOut:nil];
}

@end

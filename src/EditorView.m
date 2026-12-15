#import "EditorView.h"
#import "EditorToolbar.h"

typedef NS_ENUM(NSInteger, SLDragHandle) {
    SLDragHandleNone = 0,
    SLDragHandleMove,
    SLDragHandleTopLeft,
    SLDragHandleTop,
    SLDragHandleTopRight,
    SLDragHandleRight,
    SLDragHandleBottomRight,
    SLDragHandleBottom,
    SLDragHandleBottomLeft,
    SLDragHandleLeft,
};

@implementation EditorView {
    EditorToolbar *_toolbar;
    SLDragHandle _activeHandle;
    NSPoint _dragStartPoint;
    NSRect _dragStartRect;
}

- (instancetype)initWithFrame:(NSRect)frameRect
              capturedScreen:(SLCapturedScreen *)captured
                selectionRect:(NSRect)selectionRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _captured = captured;
        _selectionRect = NSIntersectionRect(selectionRect, self.bounds);

        _toolbar = [[EditorToolbar alloc] initWithFrame:NSZeroRect];
        __weak EditorView *weakSelf = self;
        _toolbar.onCopy = ^{ [weakSelf triggerCopy]; };
        _toolbar.onSave = ^{ [weakSelf triggerSave]; };
        _toolbar.onOCR = ^{ [weakSelf triggerOCR]; };
        _toolbar.onPin = ^{ [weakSelf triggerPin]; };
        _toolbar.onClose = ^{ if (weakSelf.onCancel) weakSelf.onCancel(); };
        [self addSubview:_toolbar];
        [_toolbar positionRelativeToSelection:_selectionRect inBounds:self.bounds];
    }
    return self;
}

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (CGFloat)displayScale {
    if (self.bounds.size.width <= 0 || !_captured.image) return 1.0;
    return (CGFloat)CGImageGetWidth(_captured.image) / self.bounds.size.width;
}

- (nullable CGImageRef)croppedRawImage CF_RETURNS_RETAINED {
    if (!_captured.image) return NULL;
    CGSize pixelSize = CGSizeMake(CGImageGetWidth(_captured.image), CGImageGetHeight(_captured.image));
    CGRect pixelRect = [ScreenCapturer pixelRectFromCocoaRect:_selectionRect
                                                    screenSize:self.bounds.size
                                                     pixelSize:pixelSize];
    if (pixelRect.size.width < 1 || pixelRect.size.height < 1) return NULL;
    return CGImageCreateWithImageInRect(_captured.image, pixelRect);
}

- (void)triggerCopy {
    CGImageRef img = [self croppedRawImage];
    if (!img) return;
    if (self.onCopy) self.onCopy(img, [self displayScale], _selectionRect);
    CGImageRelease(img);
}

- (void)triggerSave {
    CGImageRef img = [self croppedRawImage];
    if (!img) return;
    if (self.onSave) self.onSave(img, [self displayScale], _selectionRect);
    CGImageRelease(img);
}

- (void)triggerOCR {
    CGImageRef img = [self croppedRawImage];
    if (!img) return;
    if (self.onOCR) self.onOCR(img, _selectionRect);
    CGImageRelease(img);
}

- (void)triggerPin {
    CGImageRef img = [self croppedRawImage];
    if (!img) return;
    if (self.onPin) self.onPin(img, [self displayScale], _selectionRect);
    CGImageRelease(img);
}

#pragma mark - Drawing

- (NSArray<NSValue *> *)handlePointsForRect:(NSRect)r {
    return @[
        [NSValue valueWithPoint:NSMakePoint(NSMinX(r), NSMaxY(r))], // TL
        [NSValue valueWithPoint:NSMakePoint(NSMidX(r), NSMaxY(r))], // T
        [NSValue valueWithPoint:NSMakePoint(NSMaxX(r), NSMaxY(r))], // TR
        [NSValue valueWithPoint:NSMakePoint(NSMaxX(r), NSMidY(r))], // R
        [NSValue valueWithPoint:NSMakePoint(NSMaxX(r), NSMinY(r))], // BR
        [NSValue valueWithPoint:NSMakePoint(NSMidX(r), NSMinY(r))], // B
        [NSValue valueWithPoint:NSMakePoint(NSMinX(r), NSMinY(r))], // BL
        [NSValue valueWithPoint:NSMakePoint(NSMinX(r), NSMidY(r))], // L
    ];
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = [NSGraphicsContext currentContext].CGContext;
    if (!ctx || !_captured.image) return;

    CGRect bounds = self.bounds;
    CGContextDrawImage(ctx, bounds, _captured.image);

    // Dim everything outside selection
    CGContextSetFillColorWithColor(ctx, [[NSColor blackColor] colorWithAlphaComponent:0.42].CGColor);
    CGContextFillRect(ctx, bounds);

    NSRect sel = _selectionRect;
    if (sel.size.width >= 1 && sel.size.height >= 1) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, sel);
        CGContextDrawImage(ctx, bounds, _captured.image);
        CGContextRestoreGState(ctx);

        // Selection border
        [[[NSColor blackColor] colorWithAlphaComponent:0.45] setStroke];
        NSBezierPath *outer = [NSBezierPath bezierPathWithRect:NSInsetRect(sel, -0.5, -0.5)];
        outer.lineWidth = 1.0;
        [outer stroke];

        [[NSColor whiteColor] setStroke];
        NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(sel, 0.5, 0.5)];
        border.lineWidth = 1.5;
        [border stroke];

        // 8 resize handles
        for (NSValue *v in [self handlePointsForRect:sel]) {
            NSPoint p = v.pointValue;
            NSRect hr = NSMakeRect(p.x - 4, p.y - 4, 8, 8);
            [[NSColor whiteColor] setFill];
            NSBezierPath *dot = [NSBezierPath bezierPathWithOvalInRect:hr];
            [dot fill];
            [[[NSColor blackColor] colorWithAlphaComponent:0.55] setStroke];
            dot.lineWidth = 1.0;
            [dot stroke];
        }

        // Real-pixel size badge
        CGFloat scale = [self displayScale];
        NSInteger pw = (NSInteger)llround(sel.size.width * scale);
        NSInteger ph = (NSInteger)llround(sel.size.height * scale);
        NSString *label = [NSString stringWithFormat:@"%ld × %ld", (long)pw, (long)ph];
        NSDictionary *attrs = @{
            NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: [NSColor whiteColor],
        };
        NSSize textSize = [label sizeWithAttributes:attrs];
        CGFloat padX = 6, padY = 3;
        CGFloat badgeW = textSize.width + padX * 2;
        CGFloat badgeH = textSize.height + padY * 2;
        CGFloat badgeX = NSMinX(sel);
        CGFloat badgeY = NSMaxY(sel) + 6;
        if (badgeY + badgeH > NSMaxY(bounds) - 4) {
            badgeY = NSMinY(sel) + 6;
        }
        NSRect badgeRect = NSMakeRect(badgeX, badgeY, badgeW, badgeH);
        [[[NSColor blackColor] colorWithAlphaComponent:0.75] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:badgeRect xRadius:4 yRadius:4] fill];
        [label drawAtPoint:NSMakePoint(badgeX + padX, badgeY + padY) withAttributes:attrs];
    }
}

#pragma mark - Mouse & Keyboard

- (SLDragHandle)handleAtPoint:(NSPoint)p {
    NSArray<NSValue *> *pts = [self handlePointsForRect:_selectionRect];
    SLDragHandle map[] = {
        SLDragHandleTopLeft, SLDragHandleTop, SLDragHandleTopRight, SLDragHandleRight,
        SLDragHandleBottomRight, SLDragHandleBottom, SLDragHandleBottomLeft, SLDragHandleLeft,
    };
    for (NSUInteger i = 0; i < pts.count; i++) {
        NSPoint hp = pts[i].pointValue;
        if (fabs(p.x - hp.x) <= 8 && fabs(p.y - hp.y) <= 8) {
            return map[i];
        }
    }
    if (NSPointInRect(p, _selectionRect)) return SLDragHandleMove;
    return SLDragHandleNone;
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    if (event.clickCount == 2 && NSPointInRect(p, _selectionRect)) {
        [self triggerCopy];
        return;
    }
    _activeHandle = [self handleAtPoint:p];
    _dragStartPoint = p;
    _dragStartRect = _selectionRect;
}

- (void)mouseDragged:(NSEvent *)event {
    if (_activeHandle == SLDragHandleNone) return;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    p.x = MAX(0, MIN(self.bounds.size.width, p.x));
    p.y = MAX(0, MIN(self.bounds.size.height, p.y));
    CGFloat dx = p.x - _dragStartPoint.x;
    CGFloat dy = p.y - _dragStartPoint.y;

    NSRect r = _dragStartRect;
    const CGFloat minSize = 16;

    if (_activeHandle == SLDragHandleMove) {
        r.origin.x = MAX(0, MIN(self.bounds.size.width - r.size.width, r.origin.x + dx));
        r.origin.y = MAX(0, MIN(self.bounds.size.height - r.size.height, r.origin.y + dy));
    } else {
        CGFloat minX = NSMinX(r), maxX = NSMaxX(r);
        CGFloat minY = NSMinY(r), maxY = NSMaxY(r);

        if (_activeHandle == SLDragHandleTopLeft || _activeHandle == SLDragHandleLeft || _activeHandle == SLDragHandleBottomLeft) {
            minX = MIN(maxX - minSize, MAX(0, minX + dx));
        }
        if (_activeHandle == SLDragHandleTopRight || _activeHandle == SLDragHandleRight || _activeHandle == SLDragHandleBottomRight) {
            maxX = MAX(minX + minSize, MIN(self.bounds.size.width, maxX + dx));
        }
        if (_activeHandle == SLDragHandleBottomLeft || _activeHandle == SLDragHandleBottom || _activeHandle == SLDragHandleBottomRight) {
            minY = MIN(maxY - minSize, MAX(0, minY + dy));
        }
        if (_activeHandle == SLDragHandleTopLeft || _activeHandle == SLDragHandleTop || _activeHandle == SLDragHandleTopRight) {
            maxY = MAX(minY + minSize, MIN(self.bounds.size.height, maxY + dy));
        }
        r = NSMakeRect(minX, minY, maxX - minX, maxY - minY);
    }

    _selectionRect = r;
    [_toolbar positionRelativeToSelection:_selectionRect inBounds:self.bounds];
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    _activeHandle = SLDragHandleNone;
}

- (void)keyDown:(NSEvent *)event {
    NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    NSString *chars = event.charactersIgnoringModifiers.lowercaseString;

    if (event.keyCode == 53) { // Esc
        if (self.onCancel) self.onCancel();
        return;
    }
    if (event.keyCode == 36 || event.keyCode == 76) { // Return / Enter
        [self triggerCopy];
        return;
    }
    if (mods & NSEventModifierFlagCommand) {
        if ([chars isEqualToString:@"c"]) { [self triggerCopy]; return; }
        if ([chars isEqualToString:@"s"]) { [self triggerSave]; return; }
        if ([chars isEqualToString:@"t"]) { [self triggerOCR]; return; }
        if ([chars isEqualToString:@"p"]) { [self triggerPin]; return; }
    }

    // Arrow keys nudge the frame by 1 pt (10 pt with Shift)
    CGFloat step = (mods & NSEventModifierFlagShift) ? 10.0 : 1.0;
    NSRect r = _selectionRect;
    BOOL nudged = YES;
    switch (event.keyCode) {
        case 123: r.origin.x = MAX(0, r.origin.x - step); break; // Left
        case 124: r.origin.x = MIN(self.bounds.size.width - r.size.width, r.origin.x + step); break; // Right
        case 125: r.origin.y = MAX(0, r.origin.y - step); break; // Down
        case 126: r.origin.y = MIN(self.bounds.size.height - r.size.height, r.origin.y + step); break; // Up
        default: nudged = NO; break;
    }
    if (nudged) {
        _selectionRect = r;
        [_toolbar positionRelativeToSelection:_selectionRect inBounds:self.bounds];
        [self setNeedsDisplay:YES];
    }
}

@end

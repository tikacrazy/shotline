#import "EditorView.h"
#import "EditorToolbar.h"
#import "Annotations/SLAnnotation.h"
#include <math.h>

typedef NS_ENUM(NSInteger, SLDragHandle) {
    SLDragHandleNone = 0,
    SLDragHandleDraw,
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
    EditorDrawToolbar *_drawToolbar;
    SLAnnotationDocument *_doc;
    SLAnnotation *_inProgressAnnotation;
    SLAnnotation *_selectedAnnotation;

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

        CGImageRef raw = [self croppedRawImage];
        _doc = [[SLAnnotationDocument alloc] initWithSourceImage:raw];
        if (raw) CGImageRelease(raw);

        _toolbar = [[EditorToolbar alloc] initWithFrame:NSZeroRect];
        _drawToolbar = [[EditorDrawToolbar alloc] initWithFrame:NSZeroRect];

        __weak EditorView *weakSelf = self;
        _toolbar.onCopy = ^{ [weakSelf triggerCopy]; };
        _toolbar.onSave = ^{ [weakSelf triggerSave]; };
        _toolbar.onOCR = ^{ [weakSelf triggerOCR]; };
        _toolbar.onPin = ^{ [weakSelf triggerPin]; };
        _toolbar.onClose = ^{ if (weakSelf.onCancel) weakSelf.onCancel(); };

        _drawToolbar.onUndo = ^{ [weakSelf performUndo]; };
        _drawToolbar.onRedo = ^{ [weakSelf performRedo]; };

        [self addSubview:_toolbar];
        [self addSubview:_drawToolbar];
        [self layoutToolbars];
        [self refreshUndoButtons];
    }
    return self;
}

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)layoutToolbars {
    [_toolbar positionRelativeToSelection:_selectionRect inBounds:self.bounds];
    [_drawToolbar positionRelativeToSelection:_selectionRect inBounds:self.bounds];
}

- (void)refreshUndoButtons {
    [_drawToolbar setUndoEnabled:_doc.undoManager.canUndo redoEnabled:_doc.undoManager.canRedo];
}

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

- (CGPoint)imagePointFromViewPoint:(NSPoint)viewPoint {
    CGFloat scale = [self displayScale];
    return CGPointMake((viewPoint.x - _selectionRect.origin.x) * scale,
                       (viewPoint.y - _selectionRect.origin.y) * scale);
}

- (void)triggerCopy {
    CGImageRef img = [_doc renderedImage];
    if (!img) return;
    if (self.onCopy) self.onCopy(img, [self displayScale], _selectionRect);
    CGImageRelease(img);
}

- (void)triggerSave {
    CGImageRef img = [_doc renderedImage];
    if (!img) return;
    if (self.onSave) self.onSave(img, [self displayScale], _selectionRect);
    CGImageRelease(img);
}

- (void)triggerOCR {
    CGImageRef raw = _doc.sourceImage;
    if (!raw) return;
    if (self.onOCR) self.onOCR(raw, _selectionRect);
}

- (void)triggerPin {
    CGImageRef img = [_doc renderedImage];
    if (!img) return;
    if (self.onPin) self.onPin(img, [self displayScale], _selectionRect);
    CGImageRelease(img);
}

- (void)performUndo {
    if (_doc.undoManager.canUndo) {
        [_doc.undoManager undo];
        _selectedAnnotation = nil;
        [self refreshUndoButtons];
        [self setNeedsDisplay:YES];
    }
}

- (void)performRedo {
    if (_doc.undoManager.canRedo) {
        [_doc.undoManager redo];
        _selectedAnnotation = nil;
        [self refreshUndoButtons];
        [self setNeedsDisplay:YES];
    }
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

    CGContextSetFillColorWithColor(ctx, [[NSColor blackColor] colorWithAlphaComponent:0.42].CGColor);
    CGContextFillRect(ctx, bounds);

    NSRect sel = _selectionRect;
    CGFloat scale = [self displayScale];
    if (sel.size.width >= 1 && sel.size.height >= 1) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, sel);
        CGContextDrawImage(ctx, bounds, _captured.image);

        // Render annotations using the exact same drawing routine as final export
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, sel.origin.x, sel.origin.y);
        CGContextScaleCTM(ctx, 1.0 / scale, 1.0 / scale);
        [_doc drawAnnotationsInContext:ctx];
        if (_inProgressAnnotation) {
            [_inProgressAnnotation drawInContext:ctx sourceImage:_doc.sourceImage];
        }
        if (_selectedAnnotation) {
            CGRect ab = [_selectedAnnotation bounds];
            CGContextSaveGState(ctx);
            CGFloat dash[] = {6.0 * scale, 4.0 * scale};
            CGContextSetStrokeColorWithColor(ctx, [NSColor whiteColor].CGColor);
            CGContextSetLineWidth(ctx, 1.5 * scale);
            CGContextSetLineDash(ctx, 0, dash, 2);
            CGContextStrokeRect(ctx, ab);
            CGContextRestoreGState(ctx);
        }
        CGContextRestoreGState(ctx);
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
    if (NSPointInRect(p, _selectionRect)) return SLDragHandleDraw;
    return SLDragHandleNone;
}

- (SLAnnotation *)makeAnnotationFromPoint:(NSPoint)p1 toPoint:(NSPoint)p2 modifiers:(NSEventModifierFlags)mods {
    CGFloat scale = [self displayScale];
    CGPoint a = [self imagePointFromViewPoint:p1];
    CGPoint b = [self imagePointFromViewPoint:p2];
    BOOL shift = (mods & NSEventModifierFlagShift) != 0;

    SLDrawTool tool = _drawToolbar.selectedTool;
    NSColor *color = [_drawToolbar currentColor];
    CGFloat lw = [_drawToolbar currentPointWidth] * scale;

    if (tool == SLDrawToolLine || tool == SLDrawToolArrow) {
        if (shift && tool == SLDrawToolLine) {
            CGFloat dx = b.x - a.x;
            CGFloat dy = b.y - a.y;
            CGFloat len = hypot(dx, dy);
            if (len > 0) {
                CGFloat angle = atan2(dy, dx);
                CGFloat snapped = round(angle / (M_PI_4)) * M_PI_4;
                b = CGPointMake(a.x + cos(snapped) * len, a.y + sin(snapped) * len);
            }
        }
        SLLineAnnotation *ann = (tool == SLDrawToolArrow) ? [[SLArrowAnnotation alloc] init] : [[SLLineAnnotation alloc] init];
        ann.color = color;
        ann.lineWidth = lw;
        ann.startPoint = a;
        ann.endPoint = b;
        return ann;
    }

    if (shift && tool == SLDrawToolRect) {
        CGFloat dx = b.x - a.x;
        CGFloat dy = b.y - a.y;
        CGFloat side = fmax(fabs(dx), fabs(dy));
        b = CGPointMake(a.x + (dx >= 0 ? side : -side), a.y + (dy >= 0 ? side : -side));
    }

    CGRect r = CGRectStandardize(CGRectMake(a.x, a.y, b.x - a.x, b.y - a.y));
    if (tool == SLDrawToolPixelate) {
        SLPixelateAnnotation *pix = [[SLPixelateAnnotation alloc] init];
        pix.rect = r;
        pix.blockSize = 12.0 * scale;
        return pix;
    }

    SLRectAnnotation *rectAnn = [[SLRectAnnotation alloc] init];
    rectAnn.color = color;
    rectAnn.lineWidth = lw;
    rectAnn.rect = r;
    return rectAnn;
}

- (void)syncDocumentToNewSelectionRect:(NSRect)newRect oldRect:(NSRect)oldRect {
    CGFloat scale = [self displayScale];
    CGPoint delta = CGPointMake((oldRect.origin.x - newRect.origin.x) * scale,
                                (oldRect.origin.y - newRect.origin.y) * scale);
    CGImageRef raw = [self croppedRawImage];
    if (raw) {
        [_doc updateSourceImage:raw offsetDelta:delta];
        CGImageRelease(raw);
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    _activeHandle = [self handleAtPoint:p];
    _dragStartPoint = p;
    _dragStartRect = _selectionRect;

    if (event.clickCount == 2 && _activeHandle == SLDragHandleDraw) {
        [self triggerCopy];
        return;
    }

    if (_activeHandle == SLDragHandleDraw) {
        _inProgressAnnotation = nil;
    }
}

- (void)mouseDragged:(NSEvent *)event {
    if (_activeHandle == SLDragHandleNone) return;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    p.x = MAX(0, MIN(self.bounds.size.width, p.x));
    p.y = MAX(0, MIN(self.bounds.size.height, p.y));

    if (_activeHandle == SLDragHandleDraw) {
        p.x = MAX(NSMinX(_selectionRect), MIN(NSMaxX(_selectionRect), p.x));
        p.y = MAX(NSMinY(_selectionRect), MIN(NSMaxY(_selectionRect), p.y));
        if (hypot(p.x - _dragStartPoint.x, p.y - _dragStartPoint.y) >= 3.0) {
            _selectedAnnotation = nil;
            _inProgressAnnotation = [self makeAnnotationFromPoint:_dragStartPoint toPoint:p modifiers:event.modifierFlags];
            [self setNeedsDisplay:YES];
        }
        return;
    }

    CGFloat dx = p.x - _dragStartPoint.x;
    CGFloat dy = p.y - _dragStartPoint.y;
    NSRect r = _dragStartRect;
    const CGFloat minSize = 16;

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
    NSRect oldRect = _selectionRect;
    _selectionRect = NSMakeRect(minX, minY, maxX - minX, maxY - minY);
    [self syncDocumentToNewSelectionRect:_selectionRect oldRect:oldRect];
    [self layoutToolbars];
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    if (_activeHandle == SLDragHandleDraw) {
        if (_inProgressAnnotation) {
            [_doc addAnnotation:_inProgressAnnotation];
            _inProgressAnnotation = nil;
            [self refreshUndoButtons];
            [self setNeedsDisplay:YES];
        } else {
            NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
            _selectedAnnotation = [_doc hitTest:[self imagePointFromViewPoint:p]];
            [self setNeedsDisplay:YES];
        }
    }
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
    if ((event.keyCode == 51 || event.keyCode == 117) && _selectedAnnotation) { // Delete / Forward Delete
        [_doc removeAnnotation:_selectedAnnotation];
        _selectedAnnotation = nil;
        [self refreshUndoButtons];
        [self setNeedsDisplay:YES];
        return;
    }
    if (mods & NSEventModifierFlagCommand) {
        if ([chars isEqualToString:@"z"]) {
            if (mods & NSEventModifierFlagShift) [self performRedo];
            else [self performUndo];
            return;
        }
        if ([chars isEqualToString:@"c"]) { [self triggerCopy]; return; }
        if ([chars isEqualToString:@"s"]) { [self triggerSave]; return; }
        if ([chars isEqualToString:@"t"]) { [self triggerOCR]; return; }
        if ([chars isEqualToString:@"p"]) { [self triggerPin]; return; }
    } else if (!(mods & (NSEventModifierFlagControl | NSEventModifierFlagOption))) {
        if ([chars isEqualToString:@"a"]) { _drawToolbar.selectedTool = SLDrawToolArrow; return; }
        if ([chars isEqualToString:@"l"]) { _drawToolbar.selectedTool = SLDrawToolLine; return; }
        if ([chars isEqualToString:@"r"]) { _drawToolbar.selectedTool = SLDrawToolRect; return; }
        if ([chars isEqualToString:@"b"]) { _drawToolbar.selectedTool = SLDrawToolPixelate; return; }
    }

    CGFloat step = (mods & NSEventModifierFlagShift) ? 10.0 : 1.0;
    NSRect oldRect = _selectionRect;
    NSRect r = _selectionRect;
    BOOL nudged = YES;
    switch (event.keyCode) {
        case 123: r.origin.x = MAX(0, r.origin.x - step); break;
        case 124: r.origin.x = MIN(self.bounds.size.width - r.size.width, r.origin.x + step); break;
        case 125: r.origin.y = MAX(0, r.origin.y - step); break;
        case 126: r.origin.y = MIN(self.bounds.size.height - r.size.height, r.origin.y + step); break;
        default: nudged = NO; break;
    }
    if (nudged) {
        _selectionRect = r;
        [self syncDocumentToNewSelectionRect:_selectionRect oldRect:oldRect];
        [self layoutToolbars];
        [self setNeedsDisplay:YES];
    }
}

@end

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SLDrawTool) {
    SLDrawToolArrow = 0,
    SLDrawToolLine,
    SLDrawToolRect,
    SLDrawToolPixelate,
    SLDrawToolBlur,
    SLDrawToolFreehand,
    SLDrawToolHighlight,
    SLDrawToolText,
    SLDrawToolStep,
};

/// Horizontal action bar placed below (or above) the selection in EditorView.
@interface EditorToolbar : NSVisualEffectView

@property (nonatomic, copy, nullable) void (^onCopy)(void);
@property (nonatomic, copy, nullable) void (^onSave)(void);
@property (nonatomic, copy, nullable) void (^onOCR)(void);
@property (nonatomic, copy, nullable) void (^onPin)(void);
@property (nonatomic, copy, nullable) void (^onClose)(void);

- (void)positionRelativeToSelection:(NSRect)selectionRect inBounds:(NSRect)bounds;

@end

/// Vertical drawing tool palette placed beside the selection in EditorView.
@interface EditorDrawToolbar : NSVisualEffectView

@property (nonatomic, assign) SLDrawTool selectedTool;
@property (nonatomic, assign) NSInteger colorIndex; // 0..5
@property (nonatomic, assign) NSInteger widthIndex; // 0..2

@property (nonatomic, copy, nullable) void (^onToolChanged)(SLDrawTool tool);
@property (nonatomic, copy, nullable) void (^onColorChanged)(NSColor *color);
@property (nonatomic, copy, nullable) void (^onWidthChanged)(CGFloat pointWidth);
@property (nonatomic, copy, nullable) void (^onUndo)(void);
@property (nonatomic, copy, nullable) void (^onRedo)(void);

+ (NSArray<NSColor *> *)paletteColors;
- (NSColor *)currentColor;
- (CGFloat)currentPointWidth;
- (CGFloat)currentFontPointSize;
- (CGFloat)currentBlurPointSize;

- (void)setUndoEnabled:(BOOL)undoEnabled redoEnabled:(BOOL)redoEnabled;
- (void)positionRelativeToSelection:(NSRect)selectionRect inBounds:(NSRect)bounds;

@end

NS_ASSUME_NONNULL_END

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Horizontal action bar placed below (or above) the selection in EditorView.
@interface EditorToolbar : NSVisualEffectView

@property (nonatomic, copy, nullable) void (^onCopy)(void);
@property (nonatomic, copy, nullable) void (^onSave)(void);
@property (nonatomic, copy, nullable) void (^onOCR)(void);
@property (nonatomic, copy, nullable) void (^onPin)(void);
@property (nonatomic, copy, nullable) void (^onClose)(void);

/// Positions the toolbar cleanly near `selectionRect` while staying inside `bounds`.
- (void)positionRelativeToSelection:(NSRect)selectionRect inBounds:(NSRect)bounds;

@end

NS_ASSUME_NONNULL_END

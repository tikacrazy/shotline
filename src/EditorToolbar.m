#import "EditorToolbar.h"
#import "Localization.h"
#import "Prefs.h"

@implementation EditorToolbar

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.material = NSVisualEffectMaterialHUDWindow;
        self.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        self.state = NSVisualEffectStateActive;
        self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
        self.wantsLayer = YES;
        self.layer.cornerRadius = 10;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [NSColor colorWithWhite:1 alpha:0.18].CGColor;
        [self buildButtons];
    }
    return self;
}

- (NSButton *)buttonWithSymbol:(NSString *)symbol title:(NSString *)title tooltip:(NSString *)tooltip action:(SEL)action {
    NSButton *btn = [NSButton buttonWithTitle:title target:self action:action];
    btn.bezelStyle = NSBezelStyleAccessoryBarAction;
    btn.bordered = NO;
    btn.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:title];
    btn.imagePosition = NSImageLeading;
    btn.contentTintColor = [NSColor whiteColor];
    btn.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    btn.toolTip = tooltip;
    return btn;
}

- (void)buildButtons {
    NSStackView *stack = [[NSStackView alloc] init];
    stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    stack.alignment = NSLayoutAttributeCenterY;
    stack.spacing = 4;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];

    NSButton *copyBtn = [self buttonWithSymbol:@"doc.on.doc"
                                         title:L(@"Copy")
                                       tooltip:[NSString stringWithFormat:@"%@ (⌘C / ↩)", L(@"Copy")]
                                        action:@selector(doCopy:)];
    NSButton *saveBtn = [self buttonWithSymbol:@"square.and.arrow.down"
                                         title:L(@"Save")
                                       tooltip:[NSString stringWithFormat:@"%@ (⌘S)", L(@"Save")]
                                        action:@selector(doSave:)];
    NSButton *ocrBtn = [self buttonWithSymbol:@"text.viewfinder"
                                        title:L(@"Text")
                                      tooltip:[NSString stringWithFormat:@"%@ (⌘T)", L(@"Capture Text")]
                                       action:@selector(doOCR:)];
    NSButton *pinBtn = [self buttonWithSymbol:@"pin"
                                        title:L(@"Pin")
                                      tooltip:[NSString stringWithFormat:@"%@ (⌘P)", L(@"Pin")]
                                       action:@selector(doPin:)];
    NSButton *closeBtn = [self buttonWithSymbol:@"xmark"
                                          title:@""
                                        tooltip:[NSString stringWithFormat:@"%@ (esc)", L(@"Close")]
                                         action:@selector(doClose:)];
    closeBtn.imagePosition = NSImageOnly;

    [stack addArrangedSubview:copyBtn];
    [stack addArrangedSubview:saveBtn];
    [stack addArrangedSubview:ocrBtn];
    [stack addArrangedSubview:pinBtn];
    [stack addArrangedSubview:closeBtn];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:5],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-5],
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:8],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-8],
    ]];

    [self layoutSubtreeIfNeeded];
    [self setFrameSize:self.fittingSize];
}

- (void)positionRelativeToSelection:(NSRect)selectionRect inBounds:(NSRect)bounds {
    NSSize sz = self.fittingSize;
    CGFloat margin = 8;
    CGFloat x = NSMaxX(selectionRect) - sz.width;
    if (x < margin) x = NSMinX(selectionRect);
    x = MAX(margin, MIN(bounds.size.width - sz.width - margin, x));

    CGFloat y = NSMinY(selectionRect) - sz.height - margin;
    if (y < margin) {
        CGFloat aboveY = NSMaxY(selectionRect) + margin;
        if (aboveY + sz.height <= bounds.size.height - margin) {
            y = aboveY;
        } else {
            y = MAX(margin, NSMinY(selectionRect) + margin);
        }
    }
    y = MAX(margin, MIN(bounds.size.height - sz.height - margin, y));
    [self setFrame:NSMakeRect(round(x), round(y), sz.width, sz.height)];
}

- (void)doCopy:(id)sender { if (self.onCopy) self.onCopy(); }
- (void)doSave:(id)sender { if (self.onSave) self.onSave(); }
- (void)doOCR:(id)sender { if (self.onOCR) self.onOCR(); }
- (void)doPin:(id)sender { if (self.onPin) self.onPin(); }
- (void)doClose:(id)sender { if (self.onClose) self.onClose(); }

@end

#pragma mark - EditorDrawToolbar

@implementation EditorDrawToolbar {
    NSMutableArray<NSButton *> *_toolButtons;
    NSMutableArray<NSButton *> *_colorButtons;
    NSMutableArray<NSButton *> *_widthButtons;
    NSButton *_undoBtn;
    NSButton *_redoBtn;
}

+ (NSArray<NSColor *> *)paletteColors {
    return @[
        [NSColor systemRedColor],
        [NSColor systemOrangeColor],
        [NSColor systemYellowColor],
        [NSColor systemGreenColor],
        [NSColor systemBlueColor],
        [NSColor whiteColor],
    ];
}

+ (NSArray<NSNumber *> *)pointWidths {
    return @[@2.0, @4.0, @7.0];
}

+ (NSArray<NSNumber *> *)fontPointSizes {
    return @[@15.0, @20.0, @28.0];
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.material = NSVisualEffectMaterialHUDWindow;
        self.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        self.state = NSVisualEffectStateActive;
        self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
        self.wantsLayer = YES;
        self.layer.cornerRadius = 10;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [NSColor colorWithWhite:1 alpha:0.18].CGColor;

        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        _selectedTool = SLDrawToolArrow;
        _colorIndex = MAX(0, MIN(5, [ud integerForKey:ShotlineToolColorIndexKey]));
        _widthIndex = MAX(0, MIN(2, [ud integerForKey:ShotlineToolWidthIndexKey]));
        [self buildUI];
        [self refreshSelectionStates];
    }
    return self;
}

- (NSColor *)currentColor {
    NSArray<NSColor *> *colors = [EditorDrawToolbar paletteColors];
    return colors[(NSUInteger)MAX(0, MIN((NSInteger)colors.count - 1, _colorIndex))];
}

- (CGFloat)currentPointWidth {
    NSArray<NSNumber *> *widths = [EditorDrawToolbar pointWidths];
    return widths[(NSUInteger)MAX(0, MIN((NSInteger)widths.count - 1, _widthIndex))].doubleValue;
}

- (CGFloat)currentFontPointSize {
    NSArray<NSNumber *> *sizes = [EditorDrawToolbar fontPointSizes];
    return sizes[(NSUInteger)MAX(0, MIN((NSInteger)sizes.count - 1, _widthIndex))].doubleValue;
}

/// The three size dots set how strong the blur is.
- (CGFloat)currentBlurPointSize {
    const CGFloat sizes[] = {12.0, 18.0, 26.0};
    return sizes[MAX(0, MIN(2, _widthIndex))];
}

- (NSButton *)iconButton:(NSString *)symbol tooltip:(NSString *)tooltip tag:(NSInteger)tag action:(SEL)action {
    NSButton *b = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tooltip]
                                     target:self
                                     action:action];
    b.bordered = NO;
    b.tag = tag;
    b.toolTip = tooltip;
    b.wantsLayer = YES;
    b.layer.cornerRadius = 6;
    [b.widthAnchor constraintEqualToConstant:28].active = YES;
    [b.heightAnchor constraintEqualToConstant:28].active = YES;
    return b;
}

- (NSStackView *)twoColumnRowWithLeft:(NSView *)left right:(NSView *)right spacing:(CGFloat)spacing {
    NSStackView *row = [NSStackView stackViewWithViews:@[left, right]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = spacing;
    return row;
}

- (void)buildUI {
    _toolButtons = [NSMutableArray array];
    _colorButtons = [NSMutableArray array];
    _widthButtons = [NSMutableArray array];

    NSStackView *stack = [[NSStackView alloc] init];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeCenterX;
    stack.spacing = 4;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];

    NSArray *tools = @[
        @[@"arrow.up.right",        [NSString stringWithFormat:@"%@ (A)", L(@"Arrow")]],
        @[@"line.diagonal",         [NSString stringWithFormat:@"%@ (L)", L(@"Line")]],
        @[@"rectangle",             [NSString stringWithFormat:@"%@ (R)", L(@"Rectangle")]],
        @[@"checkerboard.rectangle",[NSString stringWithFormat:@"%@ (B)", L(@"Pixelate")]],
        @[@"drop.halffull",         [NSString stringWithFormat:@"%@ (U)", L(@"Blur")]],
        @[@"pencil.tip",            [NSString stringWithFormat:@"%@ (P)", L(@"Pen")]],
        @[@"highlighter",           [NSString stringWithFormat:@"%@ (M)", L(@"Highlighter")]],
        @[@"textformat",            [NSString stringWithFormat:@"%@ (T)", L(@"Text Tool")]],
        @[@"1.circle",              [NSString stringWithFormat:@"%@ (N)", L(@"Step Number")]],
    ];
    for (NSInteger i = 0; i < (NSInteger)tools.count; i += 2) {
        NSButton *b1 = [self iconButton:tools[i][0] tooltip:tools[i][1] tag:i action:@selector(pickTool:)];
        [_toolButtons addObject:b1];
        NSView *right;
        if (i + 1 < (NSInteger)tools.count) {
            NSButton *b2 = [self iconButton:tools[i + 1][0] tooltip:tools[i + 1][1] tag:i + 1 action:@selector(pickTool:)];
            [_toolButtons addObject:b2];
            right = b2;
        } else { // odd number of tools: keep the last one in the left column
            right = [[NSView alloc] init];
            [right.widthAnchor constraintEqualToConstant:28].active = YES;
            [right.heightAnchor constraintEqualToConstant:28].active = YES;
        }
        [stack addArrangedSubview:[self twoColumnRowWithLeft:b1 right:right spacing:4]];
    }

    NSBox *sep1 = [[NSBox alloc] init];
    sep1.boxType = NSBoxSeparator;
    [sep1.widthAnchor constraintEqualToConstant:52].active = YES;
    [stack addArrangedSubview:sep1];

    // 6 color dots in 2 columns x 3 rows
    NSArray<NSColor *> *colors = [EditorDrawToolbar paletteColors];
    for (NSInteger i = 0; i < (NSInteger)colors.count; i += 2) {
        NSMutableArray<NSButton *> *pair = [NSMutableArray array];
        for (NSInteger j = 0; j < 2; j++) {
            NSInteger idx = i + j;
            NSButton *cb = [NSButton buttonWithTitle:@"" target:self action:@selector(pickColor:)];
            cb.bordered = NO;
            cb.tag = idx;
            cb.wantsLayer = YES;
            cb.layer.cornerRadius = 9;
            cb.layer.backgroundColor = colors[idx].CGColor;
            cb.layer.borderColor = [NSColor whiteColor].CGColor;
            [cb.widthAnchor constraintEqualToConstant:18].active = YES;
            [cb.heightAnchor constraintEqualToConstant:18].active = YES;
            [_colorButtons addObject:cb];
            [pair addObject:cb];
        }
        [stack addArrangedSubview:[self twoColumnRowWithLeft:pair[0] right:pair[1] spacing:8]];
    }

    NSBox *sep2 = [[NSBox alloc] init];
    sep2.boxType = NSBoxSeparator;
    [sep2.widthAnchor constraintEqualToConstant:52].active = YES;
    [stack addArrangedSubview:sep2];

    // 3 stroke widths in one compact horizontal row
    NSArray<NSNumber *> *dots = @[@4.0, @7.0, @10.0];
    NSMutableArray<NSView *> *wViews = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)dots.count; i++) {
        NSButton *wb = [NSButton buttonWithTitle:@"" target:self action:@selector(pickWidth:)];
        wb.bordered = NO;
        wb.tag = i;
        wb.wantsLayer = YES;
        wb.layer.cornerRadius = 5;
        [wb.widthAnchor constraintEqualToConstant:18].active = YES;
        [wb.heightAnchor constraintEqualToConstant:20].active = YES;

        CGFloat d = dots[i].doubleValue;
        NSImage *dotImg = [NSImage imageWithSize:NSMakeSize(14, 14) flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
            [[NSColor whiteColor] setFill];
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect((14 - d) / 2.0, (14 - d) / 2.0, d, d)] fill];
            return YES;
        }];
        wb.image = dotImg;
        [_widthButtons addObject:wb];
        [wViews addObject:wb];
    }
    NSStackView *wRow = [NSStackView stackViewWithViews:wViews];
    wRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    wRow.spacing = 2;
    [stack addArrangedSubview:wRow];

    NSBox *sep3 = [[NSBox alloc] init];
    sep3.boxType = NSBoxSeparator;
    [sep3.widthAnchor constraintEqualToConstant:52].active = YES;
    [stack addArrangedSubview:sep3];

    _undoBtn = [self iconButton:@"arrow.uturn.backward" tooltip:[NSString stringWithFormat:@"%@ (⌘Z)", L(@"Undo")] tag:0 action:@selector(doUndo:)];
    _redoBtn = [self iconButton:@"arrow.uturn.forward" tooltip:[NSString stringWithFormat:@"%@ (⇧⌘Z)", L(@"Redo")] tag:0 action:@selector(doRedo:)];
    [stack addArrangedSubview:[self twoColumnRowWithLeft:_undoBtn right:_redoBtn spacing:4]];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6],
    ]];

    [self layoutSubtreeIfNeeded];
    [self setFrameSize:self.fittingSize];
}

- (void)refreshSelectionStates {
    for (NSButton *b in _toolButtons) {
        BOOL sel = (b.tag == _selectedTool);
        b.layer.backgroundColor = sel ? [NSColor colorWithSRGBRed:0.23 green:0.51 blue:0.96 alpha:1.0].CGColor : [NSColor clearColor].CGColor;
        b.contentTintColor = [NSColor whiteColor];
    }
    for (NSButton *b in _colorButtons) {
        BOOL sel = (b.tag == _colorIndex);
        b.layer.borderWidth = sel ? 2.5 : 0.8;
        b.layer.borderColor = sel ? [NSColor whiteColor].CGColor : [NSColor colorWithWhite:1 alpha:0.35].CGColor;
    }
    for (NSButton *b in _widthButtons) {
        BOOL sel = (b.tag == _widthIndex);
        b.layer.backgroundColor = sel ? [NSColor colorWithWhite:1 alpha:0.22].CGColor : [NSColor clearColor].CGColor;
    }
}

- (void)setSelectedTool:(SLDrawTool)selectedTool {
    _selectedTool = selectedTool;
    [self refreshSelectionStates];
}

- (void)setUndoEnabled:(BOOL)undoEnabled redoEnabled:(BOOL)redoEnabled {
    _undoBtn.enabled = undoEnabled;
    _redoBtn.enabled = redoEnabled;
}

- (void)pickTool:(NSButton *)sender {
    _selectedTool = (SLDrawTool)sender.tag;
    [self refreshSelectionStates];
    if (self.onToolChanged) self.onToolChanged(_selectedTool);
}

- (void)pickColor:(NSButton *)sender {
    _colorIndex = sender.tag;
    [[NSUserDefaults standardUserDefaults] setInteger:_colorIndex forKey:ShotlineToolColorIndexKey];
    [self refreshSelectionStates];
    if (self.onColorChanged) self.onColorChanged([self currentColor]);
}

- (void)pickWidth:(NSButton *)sender {
    _widthIndex = sender.tag;
    [[NSUserDefaults standardUserDefaults] setInteger:_widthIndex forKey:ShotlineToolWidthIndexKey];
    [self refreshSelectionStates];
    if (self.onWidthChanged) self.onWidthChanged([self currentPointWidth]);
}

- (void)doUndo:(id)sender { if (self.onUndo) self.onUndo(); }
- (void)doRedo:(id)sender { if (self.onRedo) self.onRedo(); }

- (void)positionRelativeToSelection:(NSRect)selectionRect inBounds:(NSRect)bounds {
    NSSize sz = self.fittingSize;
    CGFloat margin = 8;

    CGFloat x = NSMaxX(selectionRect) + margin;
    if (x + sz.width > bounds.size.width - margin) {
        CGFloat leftX = NSMinX(selectionRect) - sz.width - margin;
        if (leftX >= margin) {
            x = leftX;
        } else {
            x = MAX(margin, NSMaxX(selectionRect) - sz.width - margin);
        }
    }
    x = MAX(margin, MIN(bounds.size.width - sz.width - margin, x));

    CGFloat y = NSMaxY(selectionRect) - sz.height;
    y = MAX(margin, MIN(bounds.size.height - sz.height - margin, y));
    [self setFrame:NSMakeRect(round(x), round(y), sz.width, sz.height)];
}

@end

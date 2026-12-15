#import "EditorToolbar.h"
#import "Localization.h"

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
    NSSize fit = self.fittingSize;
    [self setFrameSize:fit];
}

- (void)positionRelativeToSelection:(NSRect)selectionRect inBounds:(NSRect)bounds {
    NSSize sz = self.fittingSize;
    CGFloat margin = 8;
    CGFloat x = NSMaxX(selectionRect) - sz.width;
    if (x < margin) x = NSMinX(selectionRect);
    x = MAX(margin, MIN(bounds.size.width - sz.width - margin, x));

    // Prefer below selection; if near bottom edge, place above; otherwise inside bottom.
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

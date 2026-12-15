#import "SettingsWindowController.h"
#import "SettingsKit.h"
#import "AppLanguage.h"
#import "ImageExporter.h"
#import "Localization.h"
#import "Prefs.h"
#import "ScreenCapturer.h"
#import "TextRecognizer.h"
#import <ServiceManagement/ServiceManagement.h>

@interface SettingsWindowController () <NSWindowDelegate>
@end

@implementation SettingsWindowController {
    NSSwitch *_launchAtLogin;
    NSSwitch *_checkUpdates;

    NSPopUpButton *_captureShortcut;
    NSTextField *_captureShortcutSubtitle;
    NSPopUpButton *_textShortcut;
    NSTextField *_textShortcutSubtitle;

    NSTextField *_saveFolderSubtitle;
    NSPopUpButton *_saveFormat;
    NSSwitch *_askWhereToSave;
    NSSwitch *_copyWhenSaving;

    NSSwitch *_playSound;
    NSSwitch *_showHUD;

    NSPopUpButton *_preferredLanguage;
    NSSwitch *_keepLineBreaks;
    NSSwitch *_languageCorrection;

    NSTextField *_accessStatus;
    NSButton *_accessButton;
    NSButton *_relaunchButton;
    BOOL _hadPermissionAtLaunch;
}

+ (instancetype)sharedController {
    static SettingsWindowController *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[SettingsWindowController alloc] init]; });
    return instance;
}

- (instancetype)init {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 540, 620)
                                                   styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    window.title = L(@"Shotline Settings");
    window.titlebarAppearsTransparent = YES;
    window.titleVisibility = NSWindowTitleHidden;
    window.movableByWindowBackground = YES;
    window.releasedWhenClosed = NO;
    self = [super initWithWindow:window];
    if (self) {
        _hadPermissionAtLaunch = [ScreenCapturer hasPermission];
        window.delegate = self;
        [self buildUI];
    }
    return self;
}

- (NSTextField *)subtitleLabelIn:(NSView *)row {
    for (NSView *sub in row.subviews) {
        if ([sub isKindOfClass:[NSStackView class]]) {
            NSArray *arranged = ((NSStackView *)sub).arrangedSubviews;
            if (arranged.count > 1 && [arranged[1] isKindOfClass:[NSTextField class]]) {
                return (NSTextField *)arranged[1];
            }
        }
    }
    return nil;
}

- (void)buildUI {
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    _launchAtLogin = [SettingsKit switchWithTarget:self action:@selector(toggleLogin:)];
    _checkUpdates = [SettingsKit switchWithTarget:self action:@selector(toggleUpdates:)];
    NSButton *checkNow = [NSButton buttonWithTitle:L(@"Check Now") target:self action:@selector(checkNow:)];

    // Shortcuts
    _captureShortcut = [NSPopUpButton new];
    for (NSValue *v in ShotlineCaptureShortcuts()) {
        ShotlineShortcut s;
        [v getValue:&s];
        [_captureShortcut addItemWithTitle:ShotlineShortcutText(s)];
    }
    _captureShortcut.target = self;
    _captureShortcut.action = @selector(chooseCaptureShortcut:);
    NSView *capRow = [SettingsKit rowWithTitle:L(@"Capture screenshot") subtitle:@" " control:_captureShortcut];
    _captureShortcutSubtitle = [self subtitleLabelIn:capRow];

    _textShortcut = [NSPopUpButton new];
    for (NSValue *v in ShotlineShortcuts()) {
        ShotlineShortcut s;
        [v getValue:&s];
        [_textShortcut addItemWithTitle:ShotlineShortcutText(s)];
    }
    _textShortcut.target = self;
    _textShortcut.action = @selector(chooseTextShortcut:);
    NSView *textRow = [SettingsKit rowWithTitle:L(@"Capture text") subtitle:@" " control:_textShortcut];
    _textShortcutSubtitle = [self subtitleLabelIn:textRow];

    // Save
    NSButton *chooseFolder = [NSButton buttonWithTitle:L(@"Choose…") target:self action:@selector(chooseSaveFolder:)];
    NSView *folderRow = [SettingsKit rowWithTitle:L(@"Save folder") subtitle:@" " control:chooseFolder];
    _saveFolderSubtitle = [self subtitleLabelIn:folderRow];

    _saveFormat = [NSPopUpButton new];
    [_saveFormat addItemWithTitle:@"PNG"];
    _saveFormat.lastItem.representedObject = @"png";
    [_saveFormat addItemWithTitle:@"JPEG"];
    _saveFormat.lastItem.representedObject = @"jpg";
    _saveFormat.target = self;
    _saveFormat.action = @selector(chooseSaveFormat:);

    _askWhereToSave = [SettingsKit switchWithTarget:self action:@selector(toggleAskWhere:)];
    _copyWhenSaving = [SettingsKit switchWithTarget:self action:@selector(toggleCopyWhenSaving:)];

    // Capture
    _playSound = [SettingsKit switchWithTarget:self action:@selector(togglePlaySound:)];
    _showHUD = [SettingsKit switchWithTarget:self action:@selector(toggleShowHUD:)];

    // Recognition
    _preferredLanguage = [NSPopUpButton new];
    [_preferredLanguage addItemWithTitle:L(@"Automatic")];
    _preferredLanguage.lastItem.representedObject = @"auto";
    NSLocale *locale = [NSLocale currentLocale];
    for (NSString *code in [TextRecognizer supportedLanguageCodes]) {
        NSString *name = [locale localizedStringForLocaleIdentifier:code];
        NSString *title = name.length > 0 ? [NSString stringWithFormat:@"%@ (%@)", [name capitalizedStringWithLocale:locale], code] : code;
        [_preferredLanguage addItemWithTitle:title];
        _preferredLanguage.lastItem.representedObject = code;
    }
    _preferredLanguage.target = self;
    _preferredLanguage.action = @selector(choosePreferredLanguage:);

    _keepLineBreaks = [SettingsKit switchWithTarget:self action:@selector(toggleKeepLineBreaks:)];
    _languageCorrection = [SettingsKit switchWithTarget:self action:@selector(toggleLanguageCorrection:)];

    // Permissions
    _accessButton = [NSButton buttonWithTitle:L(@"Open Settings") target:self action:@selector(openAccess:)];
    _relaunchButton = [NSButton buttonWithTitle:L(@"Quit & Reopen") target:self action:@selector(relaunch:)];
    NSStackView *accessControls = [NSStackView stackViewWithViews:@[_relaunchButton, _accessButton]];
    accessControls.spacing = 6;
    NSView *accessRow = [SettingsKit rowWithTitle:L(@"Screen Recording access") subtitle:@" " control:accessControls];
    _accessStatus = [self subtitleLabelIn:accessRow];

    NSArray<NSView *> *views = @[
        [SettingsKit headerWithTitle:@"Shotline" subtitle:L(@"Screenshots and text capture for your Mac")],

        [SettingsKit sectionTitle:L(@"General") symbol:@"gearshape.fill" color:[NSColor systemGrayColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Language") subtitle:nil control:[AppLanguage popUpButton]],
            [SettingsKit rowWithTitle:L(@"Launch at login") subtitle:nil control:_launchAtLogin],
            [SettingsKit rowWithTitle:L(@"Check for updates automatically") subtitle:nil control:_checkUpdates],
            [SettingsKit rowWithTitle:[NSString stringWithFormat:L(@"Version %@"), version] subtitle:nil control:checkNow],
        ]],

        [SettingsKit sectionTitle:L(@"Shortcuts") symbol:@"command" color:[NSColor systemPurpleColor]],
        [SettingsKit cardWithRows:@[
            capRow,
            textRow,
        ]],

        [SettingsKit sectionTitle:L(@"Save") symbol:@"folder.fill" color:[NSColor systemTealColor]],
        [SettingsKit cardWithRows:@[
            folderRow,
            [SettingsKit rowWithTitle:L(@"Format") subtitle:nil control:_saveFormat],
            [SettingsKit rowWithTitle:L(@"Ask where to save each time") subtitle:nil control:_askWhereToSave],
            [SettingsKit rowWithTitle:L(@"Copy to clipboard when saving") subtitle:nil control:_copyWhenSaving],
        ]],

        [SettingsKit sectionTitle:L(@"Capture") symbol:@"camera.viewfinder" color:[NSColor systemIndigoColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Play sound on capture") subtitle:nil control:_playSound],
            [SettingsKit rowWithTitle:L(@"Show result notification") subtitle:L(@"Displays a small preview at the top right.") control:_showHUD],
        ]],

        [SettingsKit sectionTitle:L(@"Text Recognition") symbol:@"text.viewfinder" color:[NSColor systemBlueColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Preferred language") subtitle:L(@"Automatic detects the language for each capture.") control:_preferredLanguage],
            [SettingsKit rowWithTitle:L(@"Keep line breaks") subtitle:L(@"Off: joins lines into paragraphs.") control:_keepLineBreaks],
            [SettingsKit rowWithTitle:L(@"Automatic spelling correction") subtitle:nil control:_languageCorrection],
        ]],

        [SettingsKit sectionTitle:L(@"Permissions") symbol:@"hand.raised.fill" color:[NSColor systemOrangeColor]],
        [SettingsKit cardWithRows:@[
            accessRow,
        ]],

        [SettingsKit sectionTitle:L(@"Privacy") symbol:@"lock.fill" color:[NSColor systemGreenColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"No uploads. Everything stays on your Mac.")
                             subtitle:L(@"Images are kept only in memory and are written to disk only when you click Save.")
                              control:nil],
        ]],

        [SettingsKit sectionTitle:L(@"How to Use") symbol:@"keyboard" color:[NSColor systemPinkColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Capture screenshot (region or click window)") subtitle:nil control:[SettingsKit keycaps:@[@"⌃", @"⌥", @"S"]]],
            [SettingsKit rowWithTitle:L(@"Capture text directly") subtitle:nil control:[SettingsKit keycaps:@[@"⌃", @"⌥", @"T"]]],
            [SettingsKit rowWithTitle:L(@"Capture the last text region again") subtitle:nil control:[SettingsKit keycaps:@[@"⌃", @"⌥", @"⇧", @"T"]]],
            [SettingsKit rowWithTitle:L(@"Select the entire screen") subtitle:nil control:[SettingsKit keycaps:@[@"⌘", @"A"]]],
            [SettingsKit rowWithTitle:L(@"Drawing tools: Arrow, Line, Rectangle, Pixelate") subtitle:nil control:[SettingsKit keycaps:@[@"A", @"L", @"R", @"B"]]],
            [SettingsKit rowWithTitle:L(@"More tools: Pen, Highlighter, Text, Step Number") subtitle:nil control:[SettingsKit keycaps:@[@"P", @"M", @"T", @"N"]]],
            [SettingsKit rowWithTitle:L(@"Undo / Redo") subtitle:nil control:[SettingsKit keycaps:@[@"⌘", @"Z"]]],
            [SettingsKit rowWithTitle:L(@"Cancel") subtitle:nil control:[SettingsKit keycaps:@[@"Esc"]]],
        ]],
    ];

    NSStackView *form = [SettingsKit formWithViews:views width:540];
    [SettingsKit installForm:form inWindow:self.window];
    [self refresh];
}

- (void)windowDidBecomeKey:(NSNotification *)note {
    [self refresh];
}

- (void)changed {
    [[NSNotificationCenter defaultCenter] postNotificationName:ShotlinePrefsDidChangeNotification object:nil];
}

- (void)refresh {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    _launchAtLogin.state = (SMAppService.mainAppService.status == SMAppServiceStatusEnabled) ? NSControlStateValueOn : NSControlStateValueOff;
    _checkUpdates.state = [ud boolForKey:ShotlineCheckForUpdatesKey] ? NSControlStateValueOn : NSControlStateValueOff;

    NSInteger capIdx = [ud integerForKey:ShotlineCaptureShortcutKey];
    if (capIdx < 0 || capIdx >= _captureShortcut.numberOfItems) capIdx = 0;
    [_captureShortcut selectItemAtIndex:capIdx];
    if (self.captureShortcutConflict) {
        _captureShortcutSubtitle.stringValue = L(@"This shortcut is used by another app.");
        _captureShortcutSubtitle.textColor = [NSColor systemOrangeColor];
    } else {
        _captureShortcutSubtitle.stringValue = L(@"Works in every app.");
        _captureShortcutSubtitle.textColor = [NSColor secondaryLabelColor];
    }

    NSInteger textIdx = [ud integerForKey:ShotlineShortcutKey];
    if (textIdx < 0 || textIdx >= _textShortcut.numberOfItems) textIdx = 0;
    [_textShortcut selectItemAtIndex:textIdx];
    if (self.textShortcutConflict) {
        _textShortcutSubtitle.stringValue = L(@"This shortcut is used by another app.");
        _textShortcutSubtitle.textColor = [NSColor systemOrangeColor];
    } else {
        _textShortcutSubtitle.stringValue = L(@"Works in every app.");
        _textShortcutSubtitle.textColor = [NSColor secondaryLabelColor];
    }

    _saveFolderSubtitle.stringValue = [[ImageExporter saveDirectory].path stringByAbbreviatingWithTildeInPath];
    NSString *fmt = [ud stringForKey:ShotlineSaveFormatKey] ?: @"png";
    [_saveFormat selectItemAtIndex:([fmt.lowercaseString isEqualToString:@"jpg"] ? 1 : 0)];
    _askWhereToSave.state = [ud boolForKey:ShotlineAskWhereToSaveKey] ? NSControlStateValueOn : NSControlStateValueOff;
    _copyWhenSaving.state = [ud boolForKey:ShotlineCopyWhenSavingKey] ? NSControlStateValueOn : NSControlStateValueOff;

    _playSound.state = [ud boolForKey:ShotlinePlaySoundKey] ? NSControlStateValueOn : NSControlStateValueOff;
    _showHUD.state = [ud boolForKey:ShotlineShowResultHUDKey] ? NSControlStateValueOn : NSControlStateValueOff;

    NSString *prefLang = [ud stringForKey:ShotlinePreferredLanguageKey] ?: @"auto";
    NSInteger langIdx = 0;
    for (NSInteger i = 0; i < _preferredLanguage.numberOfItems; i++) {
        NSString *rep = [_preferredLanguage itemAtIndex:i].representedObject;
        if ([rep isEqualToString:prefLang]) { langIdx = i; break; }
    }
    [_preferredLanguage selectItemAtIndex:langIdx];

    _keepLineBreaks.state = [ud boolForKey:ShotlineKeepLineBreaksKey] ? NSControlStateValueOn : NSControlStateValueOff;
    _languageCorrection.state = [ud boolForKey:ShotlineLanguageCorrectionKey] ? NSControlStateValueOn : NSControlStateValueOff;

    BOOL granted = [ScreenCapturer hasPermission];
    BOOL showRelaunch = self.needsRelaunchForPermission || (granted && !_hadPermissionAtLaunch);
    _relaunchButton.hidden = !showRelaunch;
    _accessButton.hidden = granted && !showRelaunch;
    if (showRelaunch) {
        _accessStatus.stringValue = L(@"Allowed. Quit and reopen Shotline to start capturing.");
        _accessStatus.textColor = [NSColor systemOrangeColor];
    } else if (granted) {
        _accessStatus.stringValue = L(@"Allowed");
        _accessStatus.textColor = [NSColor systemGreenColor];
    } else {
        _accessStatus.stringValue = L(@"Needed for capturing regions of your screen.");
        _accessStatus.textColor = [NSColor secondaryLabelColor];
    }
}

- (void)toggleLogin:(NSSwitch *)sender {
    NSError *err = nil;
    if (sender.state == NSControlStateValueOn) {
        [SMAppService.mainAppService registerAndReturnError:&err];
    } else {
        [SMAppService.mainAppService unregisterAndReturnError:&err];
    }
    [self refresh];
}

- (void)toggleUpdates:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlineCheckForUpdatesKey];
    [self changed];
}

- (void)chooseCaptureShortcut:(NSPopUpButton *)sender {
    [[NSUserDefaults standardUserDefaults] setInteger:sender.indexOfSelectedItem forKey:ShotlineCaptureShortcutKey];
    [self changed];
}

- (void)chooseTextShortcut:(NSPopUpButton *)sender {
    [[NSUserDefaults standardUserDefaults] setInteger:sender.indexOfSelectedItem forKey:ShotlineShortcutKey];
    [self changed];
}

- (void)chooseSaveFolder:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.directoryURL = [ImageExporter saveDirectory];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result == NSModalResponseOK && panel.URL) {
            [[NSUserDefaults standardUserDefaults] setObject:panel.URL.path forKey:ShotlineSaveDirectoryKey];
            [self refresh];
        }
    }];
}

- (void)chooseSaveFormat:(NSPopUpButton *)sender {
    NSString *fmt = sender.selectedItem.representedObject ?: @"png";
    [[NSUserDefaults standardUserDefaults] setObject:fmt forKey:ShotlineSaveFormatKey];
    [self changed];
}

- (void)toggleAskWhere:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlineAskWhereToSaveKey];
    [self changed];
}

- (void)toggleCopyWhenSaving:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlineCopyWhenSavingKey];
    [self changed];
}

- (void)togglePlaySound:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlinePlaySoundKey];
    [self changed];
}

- (void)toggleShowHUD:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlineShowResultHUDKey];
    [self changed];
}

- (void)choosePreferredLanguage:(NSPopUpButton *)sender {
    NSString *code = sender.selectedItem.representedObject ?: @"auto";
    [[NSUserDefaults standardUserDefaults] setObject:code forKey:ShotlinePreferredLanguageKey];
    [self changed];
}

- (void)toggleKeepLineBreaks:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlineKeepLineBreaksKey];
    [self changed];
}

- (void)toggleLanguageCorrection:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:ShotlineLanguageCorrectionKey];
    [self changed];
}

- (void)openAccess:(id)sender {
    [ScreenCapturer requestPermission];
    [ScreenCapturer openScreenRecordingSettings];
}

- (void)relaunch:(id)sender {
    [ScreenCapturer relaunchApp];
}

- (void)checkNow:(id)sender {
    if (self.onCheckForUpdates) self.onCheckForUpdates();
}

@end

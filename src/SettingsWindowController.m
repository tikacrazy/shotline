#import "SettingsWindowController.h"
#import "SettingsKit.h"
#import "AppLanguage.h"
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
    NSPopUpButton *_shortcut;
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
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 540, 560)
                                                   styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    window.title = L(@"Textline Settings");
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

    _shortcut = [NSPopUpButton new];
    for (NSValue *v in TextlineShortcuts()) {
        TextlineShortcut s;
        [v getValue:&s];
        [_shortcut addItemWithTitle:TextlineShortcutText(s)];
    }
    _shortcut.target = self;
    _shortcut.action = @selector(chooseShortcut:);

    _playSound = [SettingsKit switchWithTarget:self action:@selector(togglePlaySound:)];
    _showHUD = [SettingsKit switchWithTarget:self action:@selector(toggleShowHUD:)];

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

    _accessButton = [NSButton buttonWithTitle:L(@"Open Settings") target:self action:@selector(openAccess:)];
    _relaunchButton = [NSButton buttonWithTitle:L(@"Quit & Reopen") target:self action:@selector(relaunch:)];
    NSStackView *accessControls = [NSStackView stackViewWithViews:@[_relaunchButton, _accessButton]];
    accessControls.spacing = 6;
    NSView *accessRow = [SettingsKit rowWithTitle:L(@"Screen Recording access") subtitle:@" " control:accessControls];
    _accessStatus = [self subtitleLabelIn:accessRow];

    TextlineShortcut current = TextlineCurrentShortcut();
    NSString *shortcutText = TextlineShortcutText(current);
    (void)shortcutText;

    NSArray<NSView *> *views = @[
        [SettingsKit headerWithTitle:@"Textline" subtitle:L(@"Capture text from anywhere on screen")],

        [SettingsKit sectionTitle:L(@"General") symbol:@"gearshape.fill" color:[NSColor systemGrayColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Language") subtitle:nil control:[AppLanguage popUpButton]],
            [SettingsKit rowWithTitle:L(@"Launch at login") subtitle:nil control:_launchAtLogin],
            [SettingsKit rowWithTitle:L(@"Check for updates automatically") subtitle:nil control:_checkUpdates],
            [SettingsKit rowWithTitle:[NSString stringWithFormat:L(@"Version %@"), version] subtitle:nil control:checkNow],
        ]],

        [SettingsKit sectionTitle:L(@"Capture") symbol:@"viewfinder" color:[NSColor systemPurpleColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Capture text shortcut") subtitle:L(@"Works in every app.") control:_shortcut],
            [SettingsKit rowWithTitle:L(@"Play sound on capture") subtitle:nil control:_playSound],
            [SettingsKit rowWithTitle:L(@"Show result notification") subtitle:L(@"Displays a small preview at the top right.") control:_showHUD],
        ]],

        [SettingsKit sectionTitle:L(@"Recognition") symbol:@"text.viewfinder" color:[NSColor systemBlueColor]],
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
            [SettingsKit rowWithTitle:L(@"Everything stays on your Mac.")
                             subtitle:L(@"Captured images are kept only in memory during recognition, never written to disk, and never sent anywhere.")
                              control:nil],
        ]],

        [SettingsKit sectionTitle:L(@"How to Use") symbol:@"keyboard" color:[NSColor systemIndigoColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Capture a region of the screen") subtitle:nil control:[SettingsKit keycaps:@[@"⌃", @"⌥", @"T"]]],
            [SettingsKit rowWithTitle:L(@"Capture the last region again") subtitle:nil control:[SettingsKit keycaps:@[@"⌃", @"⌥", @"⇧", @"T"]]],
            [SettingsKit rowWithTitle:L(@"Cancel selection") subtitle:nil control:[SettingsKit keycaps:@[@"Esc"]]],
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
    [[NSNotificationCenter defaultCenter] postNotificationName:TextlinePrefsDidChangeNotification object:nil];
}

- (void)refresh {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    _launchAtLogin.state = (SMAppService.mainAppService.status == SMAppServiceStatusEnabled) ? NSControlStateValueOn : NSControlStateValueOff;
    _checkUpdates.state = [ud boolForKey:TextlineCheckForUpdatesKey] ? NSControlStateValueOn : NSControlStateValueOff;

    NSInteger shortcutIdx = [ud integerForKey:TextlineShortcutKey];
    if (shortcutIdx < 0 || shortcutIdx >= _shortcut.numberOfItems) shortcutIdx = 0;
    [_shortcut selectItemAtIndex:shortcutIdx];

    _playSound.state = [ud boolForKey:TextlinePlaySoundKey] ? NSControlStateValueOn : NSControlStateValueOff;
    _showHUD.state = [ud boolForKey:TextlineShowResultHUDKey] ? NSControlStateValueOn : NSControlStateValueOff;

    NSString *prefLang = [ud stringForKey:TextlinePreferredLanguageKey] ?: @"auto";
    NSInteger langIdx = 0;
    for (NSInteger i = 0; i < _preferredLanguage.numberOfItems; i++) {
        NSString *rep = [_preferredLanguage itemAtIndex:i].representedObject;
        if ([rep isEqualToString:prefLang]) { langIdx = i; break; }
    }
    [_preferredLanguage selectItemAtIndex:langIdx];

    _keepLineBreaks.state = [ud boolForKey:TextlineKeepLineBreaksKey] ? NSControlStateValueOn : NSControlStateValueOff;
    _languageCorrection.state = [ud boolForKey:TextlineLanguageCorrectionKey] ? NSControlStateValueOn : NSControlStateValueOff;

    BOOL granted = [ScreenCapturer hasPermission];
    BOOL showRelaunch = self.needsRelaunchForPermission || (granted && !_hadPermissionAtLaunch);
    _relaunchButton.hidden = !showRelaunch;
    _accessButton.hidden = granted && !showRelaunch;
    if (showRelaunch) {
        _accessStatus.stringValue = L(@"Allowed. Quit and reopen Textline to start capturing.");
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
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:TextlineCheckForUpdatesKey];
    [self changed];
}

- (void)chooseShortcut:(NSPopUpButton *)sender {
    [[NSUserDefaults standardUserDefaults] setInteger:sender.indexOfSelectedItem forKey:TextlineShortcutKey];
    [self changed];
}

- (void)togglePlaySound:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:TextlinePlaySoundKey];
    [self changed];
}

- (void)toggleShowHUD:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:TextlineShowResultHUDKey];
    [self changed];
}

- (void)choosePreferredLanguage:(NSPopUpButton *)sender {
    NSString *code = sender.selectedItem.representedObject ?: @"auto";
    [[NSUserDefaults standardUserDefaults] setObject:code forKey:TextlinePreferredLanguageKey];
    [self changed];
}

- (void)toggleKeepLineBreaks:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:TextlineKeepLineBreaksKey];
    [self changed];
}

- (void)toggleLanguageCorrection:(NSSwitch *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:TextlineLanguageCorrectionKey];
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

#import "SettingsWindowController.h"
#import "SettingsKit.h"
#import "AppLanguage.h"
#import "Localization.h"
#import "Prefs.h"
#import "ScreenCapturer.h"
#import <ServiceManagement/ServiceManagement.h>

@interface SettingsWindowController () <NSWindowDelegate>
@end

@implementation SettingsWindowController {
    NSSwitch *_launchAtLogin;
    NSSwitch *_checkUpdates;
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
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 540, 480)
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

    _accessButton = [NSButton buttonWithTitle:L(@"Open Settings") target:self action:@selector(openAccess:)];
    _relaunchButton = [NSButton buttonWithTitle:L(@"Quit & Reopen") target:self action:@selector(relaunch:)];
    NSStackView *accessControls = [NSStackView stackViewWithViews:@[_relaunchButton, _accessButton]];
    accessControls.spacing = 6;
    NSView *accessRow = [SettingsKit rowWithTitle:L(@"Screen Recording access") subtitle:@" " control:accessControls];
    _accessStatus = [self subtitleLabelIn:accessRow];

    NSArray<NSView *> *views = @[
        [SettingsKit headerWithTitle:@"Textline" subtitle:L(@"Capture text from anywhere on screen")],
        [SettingsKit sectionTitle:L(@"General") symbol:@"gearshape.fill" color:[NSColor systemGrayColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Language") subtitle:nil control:[AppLanguage popUpButton]],
            [SettingsKit rowWithTitle:L(@"Launch at login") subtitle:nil control:_launchAtLogin],
            [SettingsKit rowWithTitle:L(@"Check for updates automatically") subtitle:nil control:_checkUpdates],
            [SettingsKit rowWithTitle:[NSString stringWithFormat:L(@"Version %@"), version] subtitle:nil control:checkNow],
        ]],
        [SettingsKit sectionTitle:L(@"Permissions") symbol:@"hand.raised.fill" color:[NSColor systemOrangeColor]],
        [SettingsKit cardWithRows:@[
            accessRow,
        ]],
    ];

    NSStackView *form = [SettingsKit formWithViews:views width:540];
    [SettingsKit installForm:form inWindow:self.window];
    [self refresh];
}

- (void)windowDidBecomeKey:(NSNotification *)note {
    [self refresh];
}

- (void)refresh {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    _launchAtLogin.state = (SMAppService.mainAppService.status == SMAppServiceStatusEnabled) ? NSControlStateValueOn : NSControlStateValueOff;
    _checkUpdates.state = [ud boolForKey:TextlineCheckForUpdatesKey] ? NSControlStateValueOn : NSControlStateValueOff;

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
    [[NSNotificationCenter defaultCenter] postNotificationName:TextlinePrefsDidChangeNotification object:nil];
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

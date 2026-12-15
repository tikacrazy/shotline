#import "SettingsWindowController.h"
#import "SettingsKit.h"
#import "AppLanguage.h"
#import "Localization.h"
#import "Prefs.h"
#import <ServiceManagement/ServiceManagement.h>

@interface SettingsWindowController () <NSWindowDelegate>
@end

@implementation SettingsWindowController {
    NSSwitch *_launchAtLogin;
    NSSwitch *_checkUpdates;
}

+ (instancetype)sharedController {
    static SettingsWindowController *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[SettingsWindowController alloc] init]; });
    return instance;
}

- (instancetype)init {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 540, 420)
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
        window.delegate = self;
        [self buildUI];
    }
    return self;
}

- (void)buildUI {
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    _launchAtLogin = [SettingsKit switchWithTarget:self action:@selector(toggleLogin:)];
    _checkUpdates = [SettingsKit switchWithTarget:self action:@selector(toggleUpdates:)];
    NSButton *checkNow = [NSButton buttonWithTitle:L(@"Check Now") target:self action:@selector(checkNow:)];

    NSArray<NSView *> *views = @[
        [SettingsKit headerWithTitle:@"Textline" subtitle:L(@"Capture text from anywhere on screen")],
        [SettingsKit sectionTitle:L(@"General") symbol:@"gearshape.fill" color:[NSColor systemGrayColor]],
        [SettingsKit cardWithRows:@[
            [SettingsKit rowWithTitle:L(@"Language") subtitle:nil control:[AppLanguage popUpButton]],
            [SettingsKit rowWithTitle:L(@"Launch at login") subtitle:nil control:_launchAtLogin],
            [SettingsKit rowWithTitle:L(@"Check for updates automatically") subtitle:nil control:_checkUpdates],
            [SettingsKit rowWithTitle:[NSString stringWithFormat:L(@"Version %@"), version] subtitle:nil control:checkNow],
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

- (void)checkNow:(id)sender {
    if (self.onCheckForUpdates) self.onCheckForUpdates();
}

@end

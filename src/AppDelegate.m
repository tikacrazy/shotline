#import "AppDelegate.h"
#import "HotkeyManager.h"
#import "Localization.h"
#import "Prefs.h"
#import "SettingsWindowController.h"
#import "UpdateChecker.h"
#import <ServiceManagement/ServiceManagement.h>
#import <os/log.h>

#define TLLog(fmt, ...) os_log(OS_LOG_DEFAULT, "%{public}s", [[NSString stringWithFormat:(fmt), ##__VA_ARGS__] UTF8String])

static NSString * const kDidSetupLoginKey = @"TextlineDidSetupLoginItem";

@interface AppDelegate () <NSMenuDelegate> {
    NSStatusItem *_statusItem;
    NSMenu *_menu;
    UpdateChecker *_updateChecker;
}
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    pid_t myPid = getpid();
    for (NSRunningApplication *other in [NSRunningApplication runningApplicationsWithBundleIdentifier:[NSBundle mainBundle].bundleIdentifier]) {
        if (other.processIdentifier != myPid && !other.isTerminated) { [NSApp terminate:nil]; return; }
    }

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud registerDefaults:@{
        TextlineCheckForUpdatesKey: @YES,
        TextlineShortcutKey: @0,
        TextlinePlaySoundKey: @YES,
        TextlineShowResultHUDKey: @YES,
        TextlinePreferredLanguageKey: @"auto",
        TextlineKeepLineBreaksKey: @YES,
        TextlineLanguageCorrectionKey: @YES,
    }];

    _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    _statusItem.autosaveName = @"textline";
    NSImage *img = [NSImage imageWithSystemSymbolName:@"text.viewfinder" accessibilityDescription:@"Textline"];
    img.template = YES;
    _statusItem.button.image = img;
    _menu = [[NSMenu alloc] init];
    _menu.delegate = self;
    _statusItem.menu = _menu;
    _statusItem.button.toolTip = [NSString stringWithFormat:L(@"Textline: capture text (%@)"), TextlineShortcutText(TextlineCurrentShortcut())];

    [self setupLoginItemOnFirstRun];

    __weak AppDelegate *weakSelf = self;
    _updateChecker = [[UpdateChecker alloc] initWithRepository:@"tikacrazy/textline" defaultsPrefix:@"Textline"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        AppDelegate *s = weakSelf;
        if (s && [[NSUserDefaults standardUserDefaults] boolForKey:TextlineCheckForUpdatesKey]) [s->_updateChecker checkInBackgroundIfDue];
    });
}

- (void)setupLoginItemOnFirstRun {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud boolForKey:kDidSetupLoginKey]) return;
    [ud setBool:YES forKey:kDidSetupLoginKey];
    if (SMAppService.mainAppService.status == SMAppServiceStatusNotRegistered) {
        [SMAppService.mainAppService registerAndReturnError:nil];
    }
}

#pragma mark - Menu

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];

    NSMenuItem *settings = [[NSMenuItem alloc] initWithTitle:L(@"Settings…") action:@selector(onSettings:) keyEquivalent:@","];
    settings.target = self;
    [menu addItem:settings];

    NSMenuItem *updates = [[NSMenuItem alloc] initWithTitle:L(@"Check for Updates…") action:@selector(onCheckUpdates:) keyEquivalent:@""];
    updates.target = self;
    [menu addItem:updates];

    NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:L(@"About Textline") action:@selector(onAbout:) keyEquivalent:@""];
    about.target = self;
    [menu addItem:about];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:L(@"Quit") action:@selector(terminate:) keyEquivalent:@"q"];
    [menu addItem:quit];
}

- (void)onSettings:(id)sender {
    SettingsWindowController *swc = [SettingsWindowController sharedController];
    __weak AppDelegate *weakSelf = self;
    swc.onCheckForUpdates = ^{ [weakSelf onCheckUpdates:nil]; };
    [NSApp activateIgnoringOtherApps:YES];
    [swc showWindow:nil];
    [swc.window makeKeyAndOrderFront:nil];
}

- (void)onCheckUpdates:(id)sender {
    [_updateChecker checkNow];
}

- (void)onAbout:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp orderFrontStandardAboutPanel:nil];
}

@end

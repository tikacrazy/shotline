#import "Prefs.h"
#import "HotkeyManager.h"
#import <Carbon/Carbon.h>

NSString * const ShotlineCheckForUpdatesKey    = @"ShotlineCheckForUpdatesAutomatically";
NSString * const ShotlineShortcutKey           = @"ShotlineShortcut";
NSString * const ShotlinePlaySoundKey          = @"ShotlinePlaySound";
NSString * const ShotlineShowResultHUDKey      = @"ShotlineShowResultHUD";
NSString * const ShotlinePreferredLanguageKey  = @"ShotlinePreferredLanguage";
NSString * const ShotlineKeepLineBreaksKey     = @"ShotlineKeepLineBreaks";
NSString * const ShotlineLanguageCorrectionKey = @"ShotlineLanguageCorrection";
NSString * const ShotlinePrefsDidChangeNotification = @"ShotlinePrefsDidChange";

static NSValue *Box(UInt32 key, NSEventModifierFlags mods) {
    ShotlineShortcut s = { key, mods };
    return [NSValue valueWithBytes:&s objCType:@encode(ShotlineShortcut)];
}

NSArray<NSValue *> *ShotlineShortcuts(void) {
    // ⌃⌥T first: matches ⌃⌥V (Clipline) and ⌃⌥M (Menuline).
    return @[
        Box(kVK_ANSI_T, NSEventModifierFlagControl | NSEventModifierFlagOption),
        Box(kVK_ANSI_2, NSEventModifierFlagShift | NSEventModifierFlagCommand),
        Box(kVK_ANSI_T, NSEventModifierFlagOption | NSEventModifierFlagCommand),
        Box(kVK_ANSI_T, NSEventModifierFlagControl | NSEventModifierFlagCommand),
        Box(kVK_ANSI_T, NSEventModifierFlagShift | NSEventModifierFlagCommand),
    ];
}

ShotlineShortcut ShotlineCurrentShortcut(void) {
    NSArray<NSValue *> *all = ShotlineShortcuts();
    NSInteger i = [[NSUserDefaults standardUserDefaults] integerForKey:ShotlineShortcutKey];
    if (i < 0 || i >= (NSInteger)all.count) i = 0;
    ShotlineShortcut s;
    [all[i] getValue:&s];
    return s;
}

NSString *ShotlineShortcutText(ShotlineShortcut s) {
    return [HotkeyManager displayStringForKeyCode:s.keyCode modifiers:s.modifiers];
}

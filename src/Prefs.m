#import "Prefs.h"
#import "HotkeyManager.h"
#import <Carbon/Carbon.h>

NSString * const TextlineCheckForUpdatesKey    = @"TextlineCheckForUpdatesAutomatically";
NSString * const TextlineShortcutKey           = @"TextlineShortcut";
NSString * const TextlinePlaySoundKey          = @"TextlinePlaySound";
NSString * const TextlineShowResultHUDKey      = @"TextlineShowResultHUD";
NSString * const TextlinePreferredLanguageKey  = @"TextlinePreferredLanguage";
NSString * const TextlineKeepLineBreaksKey     = @"TextlineKeepLineBreaks";
NSString * const TextlineLanguageCorrectionKey = @"TextlineLanguageCorrection";
NSString * const TextlinePrefsDidChangeNotification = @"TextlinePrefsDidChange";

static NSValue *Box(UInt32 key, NSEventModifierFlags mods) {
    TextlineShortcut s = { key, mods };
    return [NSValue valueWithBytes:&s objCType:@encode(TextlineShortcut)];
}

NSArray<NSValue *> *TextlineShortcuts(void) {
    // ⌃⌥T first: matches ⌃⌥V (Clipline) and ⌃⌥M (Menuline).
    return @[
        Box(kVK_ANSI_T, NSEventModifierFlagControl | NSEventModifierFlagOption),
        Box(kVK_ANSI_2, NSEventModifierFlagShift | NSEventModifierFlagCommand),
        Box(kVK_ANSI_T, NSEventModifierFlagOption | NSEventModifierFlagCommand),
        Box(kVK_ANSI_T, NSEventModifierFlagControl | NSEventModifierFlagCommand),
        Box(kVK_ANSI_T, NSEventModifierFlagShift | NSEventModifierFlagCommand),
    ];
}

TextlineShortcut TextlineCurrentShortcut(void) {
    NSArray<NSValue *> *all = TextlineShortcuts();
    NSInteger i = [[NSUserDefaults standardUserDefaults] integerForKey:TextlineShortcutKey];
    if (i < 0 || i >= (NSInteger)all.count) i = 0;
    TextlineShortcut s;
    [all[i] getValue:&s];
    return s;
}

NSString *TextlineShortcutText(TextlineShortcut s) {
    return [HotkeyManager displayStringForKeyCode:s.keyCode modifiers:s.modifiers];
}

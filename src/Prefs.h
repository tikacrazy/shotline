#import <Cocoa/Cocoa.h>

extern NSString * const ShotlineCheckForUpdatesKey;   // BOOL
extern NSString * const ShotlineShortcutKey;          // index into ShotlineShortcuts()
extern NSString * const ShotlinePlaySoundKey;         // BOOL
extern NSString * const ShotlineShowResultHUDKey;     // BOOL
extern NSString * const ShotlinePreferredLanguageKey; // NSString: @"auto" or BCP-47 code
extern NSString * const ShotlineKeepLineBreaksKey;    // BOOL
extern NSString * const ShotlineLanguageCorrectionKey;// BOOL
extern NSString * const ShotlinePrefsDidChangeNotification;

/// A global shortcut that starts screen capture.
typedef struct {
    UInt32 keyCode;
    NSEventModifierFlags modifiers;
} ShotlineShortcut;

/// The shortcuts to choose from. The first (⌃⌥T) is the default.
NSArray<NSValue *> *ShotlineShortcuts(void);
ShotlineShortcut ShotlineCurrentShortcut(void);
NSString *ShotlineShortcutText(ShotlineShortcut s);

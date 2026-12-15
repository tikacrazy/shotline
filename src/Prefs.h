#import <Cocoa/Cocoa.h>

extern NSString * const TextlineCheckForUpdatesKey;   // BOOL
extern NSString * const TextlineShortcutKey;          // index into TextlineShortcuts()
extern NSString * const TextlinePlaySoundKey;         // BOOL
extern NSString * const TextlineShowResultHUDKey;     // BOOL
extern NSString * const TextlinePreferredLanguageKey; // NSString: @"auto" or BCP-47 code
extern NSString * const TextlineKeepLineBreaksKey;    // BOOL
extern NSString * const TextlineLanguageCorrectionKey;// BOOL
extern NSString * const TextlinePrefsDidChangeNotification;

/// A global shortcut that starts screen capture.
typedef struct {
    UInt32 keyCode;
    NSEventModifierFlags modifiers;
} TextlineShortcut;

/// The shortcuts to choose from. The first (⌃⌥T) is the default.
NSArray<NSValue *> *TextlineShortcuts(void);
TextlineShortcut TextlineCurrentShortcut(void);
NSString *TextlineShortcutText(TextlineShortcut s);

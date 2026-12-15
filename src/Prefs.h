#import <Cocoa/Cocoa.h>

extern NSString * const ShotlineCheckForUpdatesKey;   // BOOL
extern NSString * const ShotlineCaptureShortcutKey;   // index into ShotlineCaptureShortcuts()
extern NSString * const ShotlineShortcutKey;          // index into ShotlineShortcuts() (text OCR)
extern NSString * const ShotlinePlaySoundKey;         // BOOL
extern NSString * const ShotlineShowResultHUDKey;     // BOOL
extern NSString * const ShotlinePreferredLanguageKey; // NSString: @"auto" or BCP-47 code
extern NSString * const ShotlineKeepLineBreaksKey;    // BOOL
extern NSString * const ShotlineLanguageCorrectionKey;// BOOL

extern NSString * const ShotlineSaveDirectoryKey;     // NSString path (nil = macOS screencapture / Desktop)
extern NSString * const ShotlineSaveFormatKey;        // @"png" or @"jpg"
extern NSString * const ShotlineAskWhereToSaveKey;    // BOOL
extern NSString * const ShotlineCopyWhenSavingKey;    // BOOL

extern NSString * const ShotlineToolColorIndexKey;    // NSInteger 0..5
extern NSString * const ShotlineToolWidthIndexKey;    // NSInteger 0..2

extern NSString * const ShotlinePrefsDidChangeNotification;

/// A global shortcut.
typedef struct {
    UInt32 keyCode;
    NSEventModifierFlags modifiers;
} ShotlineShortcut;

/// Capture (screenshot + editor) shortcuts. The first (⌃⌥S) is the default.
NSArray<NSValue *> *ShotlineCaptureShortcuts(void);
ShotlineShortcut ShotlineCurrentCaptureShortcut(void);

/// Text OCR shortcuts. The first (⌃⌥T) is the default.
NSArray<NSValue *> *ShotlineShortcuts(void);
ShotlineShortcut ShotlineCurrentShortcut(void);

NSString *ShotlineShortcutText(ShotlineShortcut s);

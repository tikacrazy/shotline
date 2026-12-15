#import <Cocoa/Cocoa.h>

/// The Shotline Settings window.
@interface SettingsWindowController : NSWindowController

+ (instancetype)sharedController;

@property (nonatomic, copy) void (^onCheckForUpdates)(void);
@property (nonatomic, assign) BOOL needsRelaunchForPermission;
@property (nonatomic, assign) BOOL captureShortcutConflict;
@property (nonatomic, assign) BOOL textShortcutConflict;

- (void)refresh;
@end

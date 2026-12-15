#import <Cocoa/Cocoa.h>

/// The Textline Settings window.
@interface SettingsWindowController : NSWindowController

+ (instancetype)sharedController;

@property (nonatomic, copy) void (^onCheckForUpdates)(void);
@property (nonatomic, assign) BOOL needsRelaunchForPermission;

- (void)refresh;
@end

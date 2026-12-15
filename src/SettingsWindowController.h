#import <Cocoa/Cocoa.h>

/// The Textline Settings window.
@interface SettingsWindowController : NSWindowController

+ (instancetype)sharedController;

@property (nonatomic, copy) void (^onCheckForUpdates)(void);

- (void)refresh;
@end

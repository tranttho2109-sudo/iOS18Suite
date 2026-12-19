// iOS18SuiteRootListController — Unified iOS 18 Suite Settings Controller for iOS 6
// Target: iOS 6.0+ (armv7) | ARC | Zero Obj-C literals

#import <UIKit/UIKit.h>

@interface PSSpecifier : NSObject
- (id)propertyForKey:(NSString *)key;
@end

@interface PSViewController : UIViewController
@end

@interface PSListController : PSViewController {
    NSArray *_specifiers;
}
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (id)readPreferenceValue:(PSSpecifier *)specifier;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
@end

static NSString *const kIOS18SuitePrefsPath = @"/var/mobile/Library/Preferences/com.solidglass.ios18suite.plist";

@interface iOS18SuiteRootListController : PSListController <UIAlertViewDelegate>
@end

@implementation iOS18SuiteRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) return [super readPreferenceValue:specifier];
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kIOS18SuitePrefsPath];
    id val = [dict objectForKey:key];
    if (val) return val;
    return [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key) {
        NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:kIOS18SuitePrefsPath];
        if (!dict) dict = [NSMutableDictionary dictionary];
        if (value) {
            [dict setObject:value forKey:key];
        } else {
            [dict removeObjectForKey:key];
        }
        [dict writeToFile:kIOS18SuitePrefsPath atomically:YES];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.solidglass.ios18suite/prefsChanged"),
                                             NULL,
                                             NULL,
                                             true);
    }
    [super setPreferenceValue:value specifier:specifier];
}

- (void)testReboundNotification {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.solidglass.ios18suite/testRebound"),
                                         NULL,
                                         NULL,
                                         true);
}

- (void)respringDevice {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"Respring SpringBoard?"
                                                 message:@"\u00c1p d\u1ee5ng c\u00e1c c\u00f4ng t\u1eafc b\u1eadt/t\u1eaft m\u1edbi trong iOS18Suite."
                                                delegate:self
                                       cancelButtonTitle:@"H\u1ee7y"
                                       otherButtonTitles:@"Respring", nil];
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == 1) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.solidglass.ios18suite/respring"),
                                             NULL,
                                             NULL,
                                             true);
    }
}

@end

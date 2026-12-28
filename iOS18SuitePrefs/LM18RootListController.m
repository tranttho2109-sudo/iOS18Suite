// LockMusic18Prefs - Native iOS 6 Settings PreferenceBundle with Live Color Preview
// Target: iOS 6.0+ (armv7) | ARC | Zero Obj-C literals

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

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
- (void)reloadSpecifiers;
- (UITableView *)table;
@end

static NSString *const kLM18PrefsPath = @"/var/mobile/Library/Preferences/com.solidglass.lockmusic18.plist";

static UIColor *LM18PrefsColorFromHex(NSString *hex) {
    if (!hex || ![hex isKindOfClass:[NSString class]]) return nil;
    NSString *s = [[hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length == 3) {
        NSString *r = [s substringWithRange:NSMakeRange(0, 1)];
        NSString *g = [s substringWithRange:NSMakeRange(1, 1)];
        NSString *b = [s substringWithRange:NSMakeRange(2, 1)];
        s = [NSString stringWithFormat:@"%@%@%@%@%@%@", r, r, g, g, b, b];
    }
    if (s.length != 6) return nil;
    unsigned int rgb = 0;
    NSScanner *sc = [NSScanner scannerWithString:s];
    if (![sc scanHexInt:&rgb]) return nil;
    return [UIColor colorWithRed:((CGFloat)((rgb >> 16) & 0xFF) / 255.0f)
                           green:((CGFloat)((rgb >> 8) & 0xFF) / 255.0f)
                            blue:((CGFloat)(rgb & 0xFF) / 255.0f)
                           alpha:1.0f];
}

static void LM18PrefsNotifySpringBoard(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.solidglass.lockmusic18/prefsChanged"),
                                         NULL,
                                         NULL,
                                         true);
}

@interface LM18RootListController : PSListController
@property (nonatomic, strong) UIView *previewHeader;
@property (nonatomic, strong) UIView *previewCard;
@property (nonatomic, strong) UILabel *previewDateLabel;
@property (nonatomic, strong) UIImageView *previewTimeView;
@property (nonatomic, strong) UILabel *previewWidgetLabel;
@property (nonatomic, strong) UILabel *previewMetaLabel;
- (void)updateLivePreview;
@end

@implementation LM18RootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"LockMusic18" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setupPreviewHeader];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self setupPreviewHeader];
    [self updateLivePreview];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutPreviewHeaderFrame];
}

- (void)layoutPreviewHeaderFrame {
    if (!self.previewHeader || !self.previewCard) return;
    UITableView *tv = [self respondsToSelector:@selector(table)] ? [self table] : nil;
    CGFloat w = (tv && tv.bounds.size.width >= 200.0f) ? tv.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    self.previewHeader.frame = CGRectMake(0.0f, 0.0f, w, 134.0f);
    // Exact 9pt side margins matching iOS 6 grouped UITableView cells!
    self.previewCard.frame = CGRectMake(9.0f, 10.0f, w - 18.0f, 118.0f);
    CGFloat cw = self.previewCard.bounds.size.width;
    self.previewDateLabel.frame = CGRectMake(10.0f, 9.0f, cw - 20.0f, 18.0f);
    self.previewTimeView.transform = CGAffineTransformIdentity;
    self.previewTimeView.frame = CGRectMake(10.0f, 25.0f, cw - 20.0f, 46.0f);
    self.previewWidgetLabel.frame = CGRectMake(10.0f, 74.0f, cw - 20.0f, 17.0f);
    self.previewMetaLabel.frame = CGRectMake(10.0f, 95.0f, cw - 20.0f, 15.0f);
}

- (void)setupPreviewHeader {
    UITableView *tv = [self respondsToSelector:@selector(table)] ? [self table] : nil;
    if (!tv) return;
    if (!self.previewHeader) {
        CGFloat w = [UIScreen mainScreen].bounds.size.width;
        UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, 134.0f)];
        wrap.backgroundColor = [UIColor clearColor];

        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(9.0f, 10.0f, w - 18.0f, 118.0f)];
        card.backgroundColor = [UIColor colorWithRed:0.12f green:0.14f blue:0.19f alpha:1.0f];
        card.layer.cornerRadius = 14.0f;
        card.layer.borderWidth = 0.5f;
        card.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.20f].CGColor;
        card.clipsToBounds = YES;
        [wrap addSubview:card];
        self.previewCard = card;

        self.previewDateLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.previewDateLabel.backgroundColor = [UIColor clearColor];
        self.previewDateLabel.textAlignment = NSTextAlignmentCenter;
        self.previewDateLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:13.0f];
        if (!self.previewDateLabel.font) self.previewDateLabel.font = [UIFont boldSystemFontOfSize:13.0f];
        self.previewDateLabel.text = @"Th\u1ee9 Hai, 7 th\u00e1ng 12";
        [card addSubview:self.previewDateLabel];

        self.previewTimeView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.previewTimeView.backgroundColor = [UIColor clearColor];
        self.previewTimeView.contentMode = UIViewContentModeCenter;
        [card addSubview:self.previewTimeView];

        self.previewWidgetLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.previewWidgetLabel.backgroundColor = [UIColor clearColor];
        self.previewWidgetLabel.textAlignment = NSTextAlignmentCenter;
        self.previewWidgetLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:12.5f];
        if (!self.previewWidgetLabel.font) self.previewWidgetLabel.font = [UIFont boldSystemFontOfSize:12.5f];
        self.previewWidgetLabel.text = @"79%   \u2022   T2   \u2022   28\u00b0";
        [card addSubview:self.previewWidgetLabel];

        self.previewMetaLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.previewMetaLabel.backgroundColor = [UIColor clearColor];
        self.previewMetaLabel.textAlignment = NSTextAlignmentCenter;
        self.previewMetaLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.55f];
        self.previewMetaLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:10.5f];
        if (!self.previewMetaLabel.font) self.previewMetaLabel.font = [UIFont systemFontOfSize:10.5f];
        [card addSubview:self.previewMetaLabel];

        self.previewHeader = wrap;
    }
    [self layoutPreviewHeaderFrame];
    if (tv.tableHeaderView != self.previewHeader) {
        tv.tableHeaderView = self.previewHeader;
    }
}

- (NSMutableDictionary *)loadPrefsDict {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kLM18PrefsPath];
    return d ? [d mutableCopy] : [NSMutableDictionary dictionary];
}

- (void)updateLivePreview {
    NSDictionary *prefs = [self loadPrefsDict];

    NSString *clkPreset = [prefs objectForKey:@"clockColorPreset"];
    NSString *clkHex = [prefs objectForKey:@"clockCustomHex"];
    UIColor *clkColor = nil;
    if ([clkPreset isKindOfClass:[NSString class]] && [clkPreset isEqualToString:@"custom"]) {
        clkColor = LM18PrefsColorFromHex(clkHex);
    } else if ([clkPreset isKindOfClass:[NSString class]] && clkPreset.length > 0) {
        clkColor = LM18PrefsColorFromHex(clkPreset);
    }
    if (!clkColor) clkColor = [UIColor whiteColor];

    id alphaObj = [prefs objectForKey:@"clockAlpha"];
    CGFloat alpha = [alphaObj isKindOfClass:[NSNumber class]] ? [(NSNumber *)alphaObj floatValue] : 0.97f;
    alpha = MAX(0.50f, MIN(1.0f, alpha));

    id plumpObj = [prefs objectForKey:@"clockPlumpness"];
    CGFloat plump = [plumpObj isKindOfClass:[NSNumber class]] ? [(NSNumber *)plumpObj floatValue] : 0.0f;
    plump = MAX(0.0f, MIN(1.0f, plump));

    NSString *widPreset = [prefs objectForKey:@"widgetColorPreset"];
    NSString *widHex = [prefs objectForKey:@"widgetCustomHex"];
    UIColor *widColor = nil;
    if (![widPreset isKindOfClass:[NSString class]] || widPreset.length == 0 || [widPreset isEqualToString:@"sync"]) {
        widColor = clkColor;
    } else if ([widPreset isEqualToString:@"custom"]) {
        widColor = LM18PrefsColorFromHex(widHex);
    } else {
        widColor = LM18PrefsColorFromHex(widPreset);
    }
    if (!widColor) widColor = clkColor;

    self.previewDateLabel.textColor = [clkColor colorWithAlphaComponent:alpha * 0.96f];
    self.previewWidgetLabel.textColor = widColor;
    NSString *rightStyle = [prefs objectForKey:@"rightWidgetStyle"];
    BOOL useCircles = ([rightStyle isKindOfClass:[NSString class]] && [rightStyle isEqualToString:@"twoCircles"]);
    self.previewWidgetLabel.text = useCircles
        ? @"79%   \u2022   T2   \u2022   28\u00b0"
        : @"79%   \u2022   22\u00b0 C\u00f3 m\u00e2y  C:22\u00b0 T:18\u00b0";
    self.previewMetaLabel.text = [NSString stringWithFormat:@"\u0110\u1ed9 r\u00f5: %d%%   \u2022   \u0110\u1ed9 ph\u00ecnh: %d%%",
                                  (int)lroundf((float)(alpha * 100.0f)),
                                  (int)lroundf((float)(plump * 100.0f))];

    UIFont *pf = [UIFont fontWithName:@"AvenirNext-DemiBold" size:42.0f];
    if (!pf) pf = [UIFont boldSystemFontOfSize:42.0f];
    NSString *sample = @"11:41";
    CGSize tSz = [sample sizeWithFont:pf];
    CGSize imgSz = CGSizeMake(ceilf((float)tSz.width) + 20.0f, 46.0f);
    UIGraphicsBeginImageContextWithOptions(imgSz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGPoint pt = CGPointMake((imgSz.width - tSz.width) * 0.5f, (imgSz.height - tSz.height) * 0.5f);
    CGContextBeginTransparencyLayer(ctx, NULL);
    UIColor *opaque = [clkColor colorWithAlphaComponent:1.0f];
    [opaque setFill];
    [opaque setStroke];
    if (plump > 0.01f) {
        CGContextSetLineWidth(ctx, plump * 3.0f);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetTextDrawingMode(ctx, kCGTextFillStroke);
        [sample drawAtPoint:pt withFont:pf];
    } else {
        CGContextSetTextDrawingMode(ctx, kCGTextFill);
        [sample drawAtPoint:pt withFont:pf];
    }
    CGContextEndTransparencyLayer(ctx);
    UIImage *previewImg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    self.previewTimeView.transform = CGAffineTransformIdentity;
    self.previewTimeView.image = previewImg;
    self.previewTimeView.alpha = alpha;
    if (plump > 0.01f) {
        self.previewTimeView.transform = CGAffineTransformMakeScale(1.0f + plump * 0.07f, 1.0f);
    }
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length > 0) {
        NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kLM18PrefsPath];
        id val = [prefs objectForKey:key];
        if (val != nil) return val;
    }
    return [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length > 0) {
        NSMutableDictionary *prefs = [self loadPrefsDict];
        if (value) {
            [prefs setObject:value forKey:key];
        } else {
            [prefs removeObjectForKey:key];
        }
        [prefs writeToFile:kLM18PrefsPath atomically:YES];
    }
    [self updateLivePreview];
    LM18PrefsNotifySpringBoard();
}

- (void)resetDefaults {
    NSMutableDictionary *prefs = [NSMutableDictionary dictionary];
    [prefs setObject:@"#FFFFFF" forKey:@"clockColorPreset"];
    [prefs setObject:@"#FFFFFF" forKey:@"clockCustomHex"];
    [prefs setObject:[NSNumber numberWithFloat:0.97f] forKey:@"clockAlpha"];
    [prefs setObject:[NSNumber numberWithFloat:0.0f] forKey:@"clockPlumpness"];
    [prefs setObject:@"sync" forKey:@"widgetColorPreset"];
    [prefs setObject:@"#FFFFFF" forKey:@"widgetCustomHex"];
    [prefs setObject:@"weatherRect" forKey:@"rightWidgetStyle"];
    [prefs setObject:@"ios18Grid" forKey:@"controlCenterStyle"];
    [prefs writeToFile:kLM18PrefsPath atomically:YES];

    [self reloadSpecifiers];
    [self updateLivePreview];
    LM18PrefsNotifySpringBoard();
}

@end

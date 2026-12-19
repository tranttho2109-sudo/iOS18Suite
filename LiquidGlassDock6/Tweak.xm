#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <stdlib.h>

// ============================================================================
// LiquidGlassDock6 v1.0.1 — 60 FPS Optimized Floating Liquid Glass Dock (iOS 6)
// Uses shadowPath + GPU rasterization + loop-safe layoutSubviews for iPhone 4S.
// ============================================================================

static const NSInteger kLiquidDockTag = 262626;

@interface LiquidGlassDockBGView : UIView
@property (nonatomic, strong) CAGradientLayer *glassGradient;
@property (nonatomic, strong) CALayer *innerRimLayer;
@property (nonatomic, assign) CGRect lastBounds;
@end

@implementation LiquidGlassDockBGView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.tag = kLiquidDockTag;
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.lastBounds = CGRectZero;

        // Ambient shadow (shadowPath set in layoutSubviews -> zero offscreen lag!)
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.26f;
        self.layer.shadowRadius = 8.0f;
        self.layer.shadowOffset = CGSizeMake(0.0f, 3.0f);

        // Frosted translucent Liquid Glass capsule
        self.glassGradient = [CAGradientLayer layer];
        self.glassGradient.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithRed:0.97f green:0.98f blue:1.00f alpha:0.38f].CGColor,
            (id)[UIColor colorWithRed:0.92f green:0.94f blue:0.98f alpha:0.27f].CGColor,
            (id)[UIColor colorWithRed:0.96f green:0.97f blue:1.00f alpha:0.36f].CGColor,
            nil];
        self.glassGradient.locations = [NSArray arrayWithObjects:
            [NSNumber numberWithFloat:0.0f],
            [NSNumber numberWithFloat:0.5f],
            [NSNumber numberWithFloat:1.0f],
            nil];
        self.glassGradient.masksToBounds = YES;
        self.glassGradient.borderColor = [UIColor colorWithWhite:1.0f alpha:0.55f].CGColor;
        self.glassGradient.borderWidth = 1.0f;
        [self.layer addSublayer:self.glassGradient];

        // Inner luminous glass refraction rim
        self.innerRimLayer = [CALayer layer];
        self.innerRimLayer.backgroundColor = [UIColor clearColor].CGColor;
        self.innerRimLayer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.24f].CGColor;
        self.innerRimLayer.borderWidth = 1.0f;
        [self.layer addSublayer:self.innerRimLayer];

        // Rasterize once into GPU texture -> solid 60 FPS on iPhone 4S A5!
        self.layer.shouldRasterize = YES;
        self.layer.rasterizationScale = [UIScreen mainScreen].scale;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGRectEqualToRect(self.lastBounds, self.bounds)) return;
    self.lastBounds = self.bounds;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat radius = 24.0f;
    self.glassGradient.frame = self.bounds;
    self.glassGradient.cornerRadius = radius;
    self.innerRimLayer.frame = CGRectInset(self.bounds, 1.0f, 1.0f);
    self.innerRimLayer.cornerRadius = radius - 1.0f;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:radius].CGPath;
    [CATransaction commit];
}

@end

@interface SBDockIconListView : UIView
@end

%group LGDHooks

%hook SBDockIconListView

- (void)layoutSubviews {
    %orig;
    if (self.clipsToBounds) {
        self.clipsToBounds = NO;
    }

    // Hide any stock SBDockBG UIImageView sibling once
    if (self.superview) {
        for (UIView *sib in self.superview.subviews) {
            if (sib != self && [sib isKindOfClass:[UIImageView class]] && sib.alpha > 0.01f) {
                sib.alpha = 0.0f;
            }
        }
    }

    LiquidGlassDockBGView *bg = (LiquidGlassDockBGView *)[self viewWithTag:kLiquidDockTag];
    if (!bg) {
        bg = [[LiquidGlassDockBGView alloc] initWithFrame:CGRectZero];
        [self insertSubview:bg atIndex:0];
    }

    // Exact pixel-measured vertical centering around the 4 dock icons:
    // topY = +2.0pt -> 17px top gap, 17px bottom gap, 24px floating gap above bottom edge!
    CGRect b = self.bounds;
    CGFloat padX = 6.0f;
    CGFloat pillH = 76.0f;
    CGFloat topY = 2.0f;
    CGRect target = CGRectMake(padX, topY, b.size.width - padX * 2.0f, pillH);

    // Strictly guarded updates -> zero layoutSubviews recursion!
    if (!CGRectEqualToRect(bg.frame, target)) {
        bg.frame = target;
    }
    if (self.subviews.count > 0 && [self.subviews objectAtIndex:0] != bg) {
        [self sendSubviewToBack:bg];
    }
}

%end

%end

static BOOL IOS18SuiteModuleEnabled(NSString *key) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.solidglass.ios18suite.plist"];
    if (![d isKindOfClass:[NSDictionary class]]) return YES;
    id v = [d objectForKey:key];
    return (v && [v respondsToSelector:@selector(boolValue)]) ? [v boolValue] : YES;
}

static void IOS18SuiteRespringCB(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    exit(0);
}

%ctor {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    IOS18SuiteRespringCB,
                                    CFSTR("com.solidglass.ios18suite/respring"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    if (IOS18SuiteModuleEnabled(@"enableDock")) {
        %init(LGDHooks);
    }
}

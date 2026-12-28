// Volume18 v1.0.0 — Authentic iOS 18 Side Volume Bar & Silent/Ring Pill for iOS 6 (armv7 / iPhone 4S)
// - Physically anchored next to the hardware +/- buttons -> works seamlessly in Portrait, Landscape,
//   fullscreen videos/movies (YouTube/Safari/Videos), games, Home Screen, and Lock Screen!
// - 3-stage iOS 18 morph: Medium pill (24pt) -> Slim bar (9pt) -> Expanded interactive slider (32pt on touch)
// - Smart orientation-aware speaker/headphones/bell icon rotation + elastic bounce at 0% and 100%
// - Sleek iOS 18 top floating pill for the physical Mute/Ring switch (auto-rotates in Landscape!)
// - Zero conflicts with LockMusic18 Control Center volume slider
// - Target: iOS 6.0+ | ARC | Zero Obj-C literals | Zero iOS 7+ APIs

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <math.h>

// ============================================================================
// Private iOS 6 SpringBoard & Celestial Declarations
// ============================================================================
@interface SBHUDView : UIView
- (float)progress;
- (NSString *)title;
- (NSString *)subtitle;
@end

@interface SBVolumeHUDView : SBHUDView
- (int)mode;
- (BOOL)headphonesPresent;
@end

@interface SBRingerHUDView : SBVolumeHUDView
- (BOOL)isSilent;
@end

@interface SBHUDController : NSObject
+ (id)sharedHUDController;
- (void)presentHUDView:(id)view;
- (void)presentHUDView:(id)view autoDismissWithDelay:(NSTimeInterval)delay;
- (void)hideHUDView;
@end

@interface VolumeControl : NSObject
+ (id)sharedVolumeControl;
- (void)increaseVolume;
- (void)decreaseVolume;
- (float)getMediaVolume;
- (void)setMediaVolume:(float)vol;
- (float)volumeStepUp;
- (float)volumeStepDown;
- (BOOL)headphonesPresent;
@end

@interface AVSystemController : NSObject
+ (id)sharedAVSystemController;
- (BOOL)getVolume:(float *)volume forCategory:(NSString *)category;
- (BOOL)setVolumeTo:(float)volume forCategory:(NSString *)category;
- (BOOL)getActiveCategoryVolume:(float *)volume andName:(NSString **)name;
@end

@interface V18SpringBoardStub : UIApplication
- (id)_accessibilityFrontMostApplication;
@end

@interface V18SBApplicationStub : NSObject
- (NSString *)displayIdentifier;
@end

static BOOL gV18MusicNowPlayingVisible = NO;

// ============================================================================
// Helpers: Localization, Active Orientation, System Volume Read/Write
// ============================================================================
static BOOL V18IsVietnamese(void) {
    NSArray *langs = [NSLocale preferredLanguages];
    if (langs && langs.count > 0) {
        NSString *first = [langs objectAtIndex:0];
        if ([first isKindOfClass:[NSString class]] && [first hasPrefix:@"vi"]) return YES;
    }
    return NO;
}

static UIInterfaceOrientation V18CurrentInterfaceOrientation(void) {
    UIApplication *app = [UIApplication sharedApplication];
    SEL activeSel = NSSelectorFromString(@"activeInterfaceOrientation");
    if (app && [app respondsToSelector:activeSel]) {
        int ori = ((int (*)(id, SEL))objc_msgSend)(app, activeSel);
        if (ori >= UIInterfaceOrientationPortrait && ori <= UIInterfaceOrientationLandscapeRight) {
            if (ori != UIInterfaceOrientationPortrait) return (UIInterfaceOrientation)ori;
        }
    }
    SEL frontSel = NSSelectorFromString(@"_accessibilityFrontMostApplication");
    if (app && [app respondsToSelector:frontSel]) {
        id frontApp = ((id (*)(id, SEL))objc_msgSend)(app, frontSel);
        SEL sbOriSel = NSSelectorFromString(@"statusBarOrientation");
        if (frontApp && [frontApp respondsToSelector:sbOriSel]) {
            int ori = ((int (*)(id, SEL))objc_msgSend)(frontApp, sbOriSel);
            if (ori >= UIInterfaceOrientationPortrait && ori <= UIInterfaceOrientationLandscapeRight) {
                return (UIInterfaceOrientation)ori;
            }
        }
    }
    return UIInterfaceOrientationPortrait;
}

static CGFloat V18RotationAngleForOrientation(UIInterfaceOrientation ori) {
    if (ori == UIInterfaceOrientationLandscapeRight) return (CGFloat)M_PI_2;
    if (ori == UIInterfaceOrientationLandscapeLeft)  return (CGFloat)(-M_PI_2);
    if (ori == UIInterfaceOrientationPortraitUpsideDown) return (CGFloat)M_PI;
    return 0.0f;
}

static BOOL V18ReadActiveSystemVolume(float *outVol, BOOL *outIsRinger) {
    static BOOL triedCelestial = NO;
    if (!triedCelestial) {
        triedCelestial = YES;
        dlopen("/System/Library/PrivateFrameworks/Celestial.framework/Celestial", RTLD_LAZY);
    }
    Class avCls = NSClassFromString(@"AVSystemController");
    if (avCls && [avCls respondsToSelector:@selector(sharedAVSystemController)]) {
        AVSystemController *av = [avCls sharedAVSystemController];
        if (av && [av respondsToSelector:@selector(getActiveCategoryVolume:andName:)]) {
            float v = 0.0f;
            NSString *cat = nil;
            if ([av getActiveCategoryVolume:&v andName:&cat]) {
                if (outVol) *outVol = MAX(0.0f, MIN(1.0f, v));
                if (outIsRinger) {
                    *outIsRinger = (cat && [cat rangeOfString:@"Ring" options:NSCaseInsensitiveSearch].location != NSNotFound);
                }
                return YES;
            }
        }
        if (av && [av respondsToSelector:@selector(getVolume:forCategory:)]) {
            float v = 0.0f;
            if ([av getVolume:&v forCategory:@"Audio/Video"]) {
                if (outVol) *outVol = MAX(0.0f, MIN(1.0f, v));
                if (outIsRinger) *outIsRinger = NO;
                return YES;
            }
        }
    }
    Class vcCls = NSClassFromString(@"VolumeControl");
    if (vcCls && [vcCls respondsToSelector:@selector(sharedVolumeControl)]) {
        VolumeControl *vc = [vcCls sharedVolumeControl];
        if (vc && [vc respondsToSelector:@selector(getMediaVolume)]) {
            if (outVol) *outVol = MAX(0.0f, MIN(1.0f, [vc getMediaVolume]));
            if (outIsRinger) *outIsRinger = NO;
            return YES;
        }
    }
    return NO;
}

static void V18WriteSystemVolume(float vol, BOOL isRinger) {
    float clamped = MAX(0.0f, MIN(1.0f, vol));
    Class avCls = NSClassFromString(@"AVSystemController");
    if (avCls && [avCls respondsToSelector:@selector(sharedAVSystemController)]) {
        AVSystemController *av = [avCls sharedAVSystemController];
        if (av && [av respondsToSelector:@selector(setVolumeTo:forCategory:)]) {
            NSString *cat = isRinger ? @"Ringtone" : @"Audio/Video";
            if ([av setVolumeTo:clamped forCategory:cat]) return;
        }
    }
    Class vcCls = NSClassFromString(@"VolumeControl");
    if (vcCls && [vcCls respondsToSelector:@selector(sharedVolumeControl)]) {
        VolumeControl *vc = [vcCls sharedVolumeControl];
        if (vc && [vc respondsToSelector:@selector(setMediaVolume:)]) {
            [vc setMediaVolume:clamped];
        }
    }
}

// ============================================================================
// Crisp Retina @2x Vector Icons (Dynamic Speaker Waves, Headphones, Bell)
// ============================================================================
static UIImage *V18SpeakerIcon(float volume, BOOL isRinger, BOOL headphones, UIColor *tint) {
    UIColor *col = tint ? tint : [UIColor whiteColor];
    CGSize sz = CGSizeMake(18.0f, 18.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [col setFill];
    [col setStroke];

    if (isRinger) {
        // Crisp Bell icon (with slash if volume <= 0.01)
        CGContextMoveToPoint(ctx, 9.0f, 2.6f);
        CGContextAddCurveToPoint(ctx, 5.6f, 2.6f, 4.6f, 5.6f, 4.6f, 8.8f);
        CGContextAddLineToPoint(ctx, 3.3f, 12.6f);
        CGContextAddLineToPoint(ctx, 14.7f, 12.6f);
        CGContextAddLineToPoint(ctx, 13.4f, 8.8f);
        CGContextAddCurveToPoint(ctx, 13.4f, 5.6f, 12.4f, 2.6f, 9.0f, 2.6f);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(7.4f, 13.4f, 3.2f, 2.4f)] fill];
        if (volume <= 0.01f) {
            CGContextSetLineWidth(ctx, 1.7f);
            CGContextSetLineCap(ctx, kCGLineCapRound);
            CGContextMoveToPoint(ctx, 3.0f, 3.0f);
            CGContextAddLineToPoint(ctx, 15.0f, 15.0f);
            CGContextStrokePath(ctx);
        }
    } else if (headphones) {
        // Crisp Headphones icon
        CGContextSetLineWidth(ctx, 1.8f);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextAddArc(ctx, 9.0f, 9.2f, 5.6f, (CGFloat)M_PI, 0.0f, 0);
        CGContextStrokePath(ctx);
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.4f, 9.0f, 2.9f, 5.6f) cornerRadius:1.4f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(12.7f, 9.0f, 2.9f, 5.6f) cornerRadius:1.4f] fill];
    } else {
        // Speaker cone
        CGContextMoveToPoint(ctx, 2.2f, 6.8f);
        CGContextAddLineToPoint(ctx, 5.2f, 6.8f);
        CGContextAddLineToPoint(ctx, 8.8f, 3.8f);
        CGContextAddLineToPoint(ctx, 8.8f, 14.2f);
        CGContextAddLineToPoint(ctx, 5.2f, 11.2f);
        CGContextAddLineToPoint(ctx, 2.2f, 11.2f);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);

        CGContextSetLineWidth(ctx, 1.45f);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        if (volume <= 0.01f) {
            // Muted X
            CGContextMoveToPoint(ctx, 11.2f, 6.8f);
            CGContextAddLineToPoint(ctx, 15.6f, 11.2f);
            CGContextMoveToPoint(ctx, 15.6f, 6.8f);
            CGContextAddLineToPoint(ctx, 11.2f, 11.2f);
            CGContextStrokePath(ctx);
        } else {
            if (volume > 0.01f) {
                CGContextAddArc(ctx, 9.4f, 9.0f, 2.6f, (CGFloat)(-M_PI * 0.28), (CGFloat)(M_PI * 0.28), 0);
                CGContextStrokePath(ctx);
            }
            if (volume >= 0.34f) {
                CGContextAddArc(ctx, 9.4f, 9.0f, 4.9f, (CGFloat)(-M_PI * 0.31), (CGFloat)(M_PI * 0.31), 0);
                CGContextStrokePath(ctx);
            }
            if (volume >= 0.68f) {
                CGContextAddArc(ctx, 9.4f, 9.0f, 7.1f, (CGFloat)(-M_PI * 0.33), (CGFloat)(M_PI * 0.33), 0);
                CGContextStrokePath(ctx);
            }
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *V18MuteBellIcon(BOOL silent) {
    CGSize sz = CGSizeMake(20.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIColor *col = silent ? [UIColor colorWithRed:1.0f green:0.27f blue:0.23f alpha:1.0f] : [UIColor whiteColor];
    [col setFill];
    [col setStroke];

    CGContextMoveToPoint(ctx, 10.0f, 2.8f);
    CGContextAddCurveToPoint(ctx, 6.4f, 2.8f, 5.2f, 6.0f, 5.2f, 9.6f);
    CGContextAddLineToPoint(ctx, 3.6f, 13.8f);
    CGContextAddLineToPoint(ctx, 16.4f, 13.8f);
    CGContextAddLineToPoint(ctx, 14.8f, 9.6f);
    CGContextAddCurveToPoint(ctx, 14.8f, 6.0f, 13.6f, 2.8f, 10.0f, 2.8f);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.1f, 14.8f, 3.8f, 2.6f)] fill];

    if (silent) {
        CGContextSetLineWidth(ctx, 2.0f);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextMoveToPoint(ctx, 3.2f, 3.2f);
        CGContextAddLineToPoint(ctx, 16.8f, 16.8f);
        CGContextStrokePath(ctx);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

// ============================================================================
// Pass-Through Floating Overlay Window (Only Intercepts Touches on the Pill!)
// ============================================================================
@interface V18PassThroughWindow : UIWindow
@property (nonatomic, weak) UIView *interactivePill;
@property (nonatomic, assign) BOOL pillVisible;
@end

@implementation V18PassThroughWindow

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (!self.pillVisible || !self.interactivePill || self.interactivePill.hidden || self.interactivePill.alpha < 0.05f) {
        return NO;
    }
    CGPoint localPt = [self.interactivePill convertPoint:point fromView:self];
    CGRect hitRect = CGRectInset(self.interactivePill.bounds, -12.0f, -12.0f);
    return CGRectContainsPoint(hitRect, localPt);
}

@end

// ============================================================================
// Volume18 HUD Manager (Side Volume Bar + Top Mute/Ring Pill)
// ============================================================================
typedef enum {
    V18PillStageHidden   = 0,
    V18PillStageMedium   = 1, // 24pt wide with icon
    V18PillStageSlim     = 2, // 9pt ultra-thin iOS 18 bar
    V18PillStageExpanded = 3  // 32pt interactive thumb slider
} V18PillStage;

@interface V18HUDManager : NSObject
@property (nonatomic, strong) V18PassThroughWindow *hudWindow;

// Side Volume Bar views
@property (nonatomic, strong) UIView *pillShadow;
@property (nonatomic, strong) UIView *pillContainer;
@property (nonatomic, strong) UIView *pillFill;
@property (nonatomic, strong) UIImageView *iconView;

// Top Silent/Ring Pill views
@property (nonatomic, strong) UIView *mutePill;
@property (nonatomic, strong) UIImageView *muteIcon;
@property (nonatomic, strong) UILabel *muteTitle;
@property (nonatomic, strong) UILabel *muteSub;

// State
@property (nonatomic, assign) V18PillStage stage;
@property (nonatomic, assign) UIInterfaceOrientation activeOrientation;
@property (nonatomic, assign) float currentVolume;
@property (nonatomic, assign) BOOL isRingerMode;
@property (nonatomic, assign) BOOL headphonesPresent;
@property (nonatomic, assign) BOOL isDragging;
@property (nonatomic, assign) BOOL isWritingFromDrag;
@property (nonatomic, assign) NSUInteger volumeEventGen;
@property (nonatomic, assign) NSUInteger muteEventGen;
@property (nonatomic, assign) NSInteger pressCountWhileVisible;
@property (nonatomic, assign) CFAbsoluteTime lastSBHUDTime;
@property (nonatomic, assign) CFAbsoluteTime morphingUntil;

+ (V18HUDManager *)shared;
- (void)showVolume:(float)vol isRinger:(BOOL)isRinger headphones:(BOOL)hp fromSBHUD:(BOOL)fromSBHUD;
- (void)showMuteSwitchSilent:(BOOL)silent;
- (void)hideWindowIfIdle;
@end

@implementation V18HUDManager

+ (V18HUDManager *)shared {
    static V18HUDManager *inst = nil;
    if (!inst) {
        inst = [[V18HUDManager alloc] init];
    }
    return inst;
}

- (void)ensureWindow {
    if (self.hudWindow) return;
    CGRect sb = [UIScreen mainScreen].bounds;
    V18PassThroughWindow *win = [[V18PassThroughWindow alloc] initWithFrame:sb];
    // Above Status Bar, Alerts, Lock Screen, Fullscreen Videos & Games!
    win.windowLevel = 2250.0f;
    win.backgroundColor = [UIColor clearColor];
    win.opaque = NO;
    win.hidden = YES;

    // 1. Side Volume Pill (Hardware-anchored next to +/- buttons: x=10, y=88..220)
    self.pillShadow = [[UIView alloc] initWithFrame:CGRectMake(-32.0f, 88.0f, 24.0f, 132.0f)];
    self.pillShadow.backgroundColor = [UIColor clearColor];
    self.pillShadow.layer.shadowColor = [UIColor blackColor].CGColor;
    self.pillShadow.layer.shadowOpacity = 0.34f;
    self.pillShadow.layer.shadowRadius = 10.0f;
    self.pillShadow.layer.shadowOffset = CGSizeMake(0.0f, 3.0f);
    self.pillShadow.alpha = 0.0f;
    self.pillShadow.hidden = YES;
    [win addSubview:self.pillShadow];

    self.pillContainer = [[UIView alloc] initWithFrame:self.pillShadow.bounds];
    self.pillContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.pillContainer.backgroundColor = [UIColor colorWithRed:0.14f green:0.15f blue:0.18f alpha:0.78f];
    self.pillContainer.layer.cornerRadius = 12.0f;
    self.pillContainer.layer.borderWidth = 0.5f;
    self.pillContainer.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.24f].CGColor;
    self.pillContainer.clipsToBounds = YES;
    [self.pillShadow addSubview:self.pillContainer];

    self.pillFill = [[UIView alloc] initWithFrame:CGRectZero];
    self.pillFill.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.96f];
    self.pillFill.userInteractionEnabled = NO;
    [self.pillContainer addSubview:self.pillFill];

    self.iconView = [[UIImageView alloc] initWithFrame:CGRectMake(3.0f, 108.0f, 18.0f, 18.0f)];
    self.iconView.contentMode = UIViewContentModeCenter;
    self.iconView.userInteractionEnabled = NO;
    [self.pillContainer addSubview:self.iconView];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPillPan:)];
    pan.minimumNumberOfTouches = 1;
    pan.maximumNumberOfTouches = 1;
    [self.pillShadow addGestureRecognizer:pan];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onPillTap:)];
    [self.pillShadow addGestureRecognizer:tap];

    // 2. Top Silent/Ring Pill (iOS 18 floating dynamic pill)
    self.mutePill = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 176.0f, 44.0f)];
    self.mutePill.backgroundColor = [UIColor colorWithRed:0.12f green:0.13f blue:0.16f alpha:0.92f];
    self.mutePill.layer.cornerRadius = 22.0f;
    self.mutePill.layer.borderWidth = 0.5f;
    self.mutePill.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.22f].CGColor;
    self.mutePill.layer.shadowColor = [UIColor blackColor].CGColor;
    self.mutePill.layer.shadowOpacity = 0.35f;
    self.mutePill.layer.shadowRadius = 10.0f;
    self.mutePill.layer.shadowOffset = CGSizeMake(0.0f, 4.0f);
    self.mutePill.alpha = 0.0f;
    self.mutePill.hidden = YES;
    self.mutePill.userInteractionEnabled = NO;
    [win addSubview:self.mutePill];

    self.muteIcon = [[UIImageView alloc] initWithFrame:CGRectMake(14.0f, 12.0f, 20.0f, 20.0f)];
    self.muteIcon.contentMode = UIViewContentModeCenter;
    [self.mutePill addSubview:self.muteIcon];

    self.muteTitle = [[UILabel alloc] initWithFrame:CGRectMake(34.0f, 6.0f, 108.0f, 17.0f)];
    self.muteTitle.backgroundColor = [UIColor clearColor];
    self.muteTitle.textColor = [UIColor whiteColor];
    self.muteTitle.textAlignment = NSTextAlignmentCenter;
    self.muteTitle.adjustsFontSizeToFitWidth = YES;
    self.muteTitle.minimumScaleFactor = 0.85f;
    self.muteTitle.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:12.5f];
    if (!self.muteTitle.font) self.muteTitle.font = [UIFont boldSystemFontOfSize:12.5f];
    [self.mutePill addSubview:self.muteTitle];

    self.muteSub = [[UILabel alloc] initWithFrame:CGRectMake(34.0f, 22.0f, 108.0f, 15.0f)];
    self.muteSub.backgroundColor = [UIColor clearColor];
    self.muteSub.textColor = [UIColor colorWithWhite:1.0f alpha:0.65f];
    self.muteSub.textAlignment = NSTextAlignmentCenter;
    self.muteSub.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:11.0f];
    if (!self.muteSub.font) self.muteSub.font = [UIFont systemFontOfSize:11.0f];
    [self.mutePill addSubview:self.muteSub];

    win.interactivePill = self.pillShadow;
    self.hudWindow = win;
}

- (BOOL)isLandscapeOrientation:(UIInterfaceOrientation)ori {
    return (ori == UIInterfaceOrientationLandscapeLeft || ori == UIInterfaceOrientationLandscapeRight);
}

- (CGRect)pillBoundsForStage:(V18PillStage)stage orientation:(UIInterfaceOrientation)ori {
    BOOL landscape = [self isLandscapeOrientation:ori];
    CGFloat thick = 24.0f;
    CGFloat len = landscape ? 156.0f : 132.0f;
    if (stage == V18PillStageExpanded) {
        thick = 32.0f;
        len = landscape ? 168.0f : 140.0f;
    } else if (stage == V18PillStageSlim) {
        thick = 9.0f;
    } else if (stage == V18PillStageHidden) {
        thick = 22.0f;
    }
    return landscape ? CGRectMake(0.0f, 0.0f, len, thick) : CGRectMake(0.0f, 0.0f, thick, len);
}

- (CGPoint)pillCenterForStage:(V18PillStage)stage orientation:(UIInterfaceOrientation)ori {
    CGRect sb = self.hudWindow.bounds;
    CGRect b = [self pillBoundsForStage:stage orientation:ori];
    if (ori == UIInterfaceOrientationLandscapeRight) {
        // Home on right -> viewer's TOP-CENTER is (x = W - margin, y = H/2)
        CGFloat thick = b.size.height;
        CGFloat cx = (stage == V18PillStageHidden) ? (sb.size.width + 26.0f) : (sb.size.width - 14.0f - thick * 0.5f);
        return CGPointMake(cx, sb.size.height * 0.5f);
    }
    if (ori == UIInterfaceOrientationLandscapeLeft) {
        // Home on left -> viewer's TOP-CENTER is (x = margin, y = H/2)
        CGFloat thick = b.size.height;
        CGFloat cx = (stage == V18PillStageHidden) ? -26.0f : (14.0f + thick * 0.5f);
        return CGPointMake(cx, sb.size.height * 0.5f);
    }
    if (ori == UIInterfaceOrientationPortraitUpsideDown) {
        CGFloat thick = b.size.width;
        CGFloat cx = (stage == V18PillStageHidden) ? (sb.size.width + 26.0f) : (sb.size.width - 10.0f - thick * 0.5f);
        return CGPointMake(cx, sb.size.height - 154.0f);
    }
    // Portrait -> vertical pill on LEFT edge right beside hardware +/- buttons
    CGFloat thick = b.size.width;
    CGFloat cx = (stage == V18PillStageHidden) ? -26.0f : ((stage == V18PillStageSlim ? 9.0f : 10.0f) + thick * 0.5f);
    return CGPointMake(cx, 88.0f + 66.0f);
}

static CAMediaTimingFunction *V18GentleCurve(BOOL isExit) {
    return isExit
        ? [CAMediaTimingFunction functionWithControlPoints:0.42f :0.0f :0.28f :1.0f]
        : [CAMediaTimingFunction functionWithControlPoints:0.25f :0.78f :0.28f :1.0f];
}

static void V18GentleAnimate(NSTimeInterval duration, BOOL isExit, void (^animations)(void), void (^completion)(BOOL finished)) {
    [CATransaction begin];
    [CATransaction setAnimationTimingFunction:V18GentleCurve(isExit)];
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:(UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction)
                     animations:animations
                     completion:completion];
    [CATransaction commit];
}

- (void)applyPillGeometryForStage:(V18PillStage)stage volume:(float)vol orientation:(UIInterfaceOrientation)ori animDuration:(NSTimeInterval)animDur {
    CGRect b = [self pillBoundsForStage:stage orientation:ori];
    CGPoint ctr = [self pillCenterForStage:stage orientation:ori];
    CGFloat angle = V18RotationAngleForOrientation(ori);

    self.pillShadow.bounds = b;
    self.pillShadow.center = ctr;
    self.pillShadow.transform = CGAffineTransformMakeRotation(angle);
    self.pillContainer.frame = b;

    BOOL landscape = [self isLandscapeOrientation:ori];
    CGFloat w = b.size.width;
    CGFloat h = b.size.height;
    float clamped = MAX(0.0f, MIN(1.0f, vol));
    CGFloat iconSide = 18.0f;
    BOOL overWhite = NO;

    if (landscape) {
        // Horizontal fill: LEFT (0%) -> RIGHT (100%), speaker icon cleanly on left end!
        CGFloat fillW = floorf((float)(w * clamped));
        self.pillFill.frame = CGRectMake(0.0f, 0.0f, fillW, h);
        CGFloat iconX = 6.0f;
        self.iconView.bounds = CGRectMake(0.0f, 0.0f, iconSide, iconSide);
        self.iconView.center = CGPointMake(iconX + iconSide * 0.5f, h * 0.5f);
        overWhite = (fillW >= (iconX + iconSide * 0.55f));
    } else {
        // Vertical fill: BOTTOM (0%) -> TOP (100%), speaker icon cleanly at bottom!
        CGFloat fillH = floorf((float)(h * clamped));
        self.pillFill.frame = CGRectMake(0.0f, h - fillH, w, fillH);
        CGFloat iconY = h - iconSide - 6.0f;
        self.iconView.bounds = CGRectMake(0.0f, 0.0f, iconSide, iconSide);
        self.iconView.center = CGPointMake(w * 0.5f, iconY + iconSide * 0.5f);
        overWhite = (fillH >= (h - iconY - iconSide * 0.45f));
    }

    UIColor *ink = overWhite ? [UIColor colorWithWhite:0.12f alpha:0.92f] : [UIColor colorWithWhite:1.0f alpha:0.92f];
    self.iconView.image = V18SpeakerIcon(clamped, self.isRingerMode, self.headphonesPresent, ink);
    self.iconView.transform = CGAffineTransformIdentity; // Already rotated with pillShadow!
    self.iconView.alpha = (stage == V18PillStageSlim) ? 0.0f : 1.0f;

    // On iOS 6, cornerRadius & shadowPath snap instantly inside UIView animateWithDuration unless animated explicitly!
    CGFloat newRad = MIN(w, h) * 0.5f;
    CALayer *presContainer = (CALayer *)[self.pillContainer.layer presentationLayer];
    CGFloat oldRad = presContainer ? presContainer.cornerRadius : self.pillContainer.layer.cornerRadius;
    CGPathRef newPath = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:newRad].CGPath;
    CALayer *presShadow = (CALayer *)[self.pillShadow.layer presentationLayer];
    CGPathRef oldPath = (presShadow && presShadow.shadowPath) ? presShadow.shadowPath : self.pillShadow.layer.shadowPath;

    if (animDur > 0.01 && fabsf((float)(newRad - oldRad)) > 0.25f) {
        CAMediaTimingFunction *curve = V18GentleCurve(NO);
        CABasicAnimation *radAnim = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
        radAnim.fromValue = [NSNumber numberWithFloat:(float)oldRad];
        radAnim.toValue = [NSNumber numberWithFloat:(float)newRad];
        radAnim.duration = animDur;
        radAnim.timingFunction = curve;
        [self.pillContainer.layer addAnimation:radAnim forKey:@"v18CornerRadius"];

        if (oldPath) {
            CABasicAnimation *pathAnim = [CABasicAnimation animationWithKeyPath:@"shadowPath"];
            pathAnim.fromValue = (__bridge id)oldPath;
            pathAnim.toValue = (__bridge id)newPath;
            pathAnim.duration = animDur;
            pathAnim.timingFunction = curve;
            [self.pillShadow.layer addAnimation:pathAnim forKey:@"v18ShadowPath"];
        }
    }
    self.pillContainer.layer.cornerRadius = newRad;
    self.pillShadow.layer.shadowPath = newPath;
}

- (void)hideWindowIfIdle {
    if (self.stage == V18PillStageHidden && (self.mutePill.hidden || self.mutePill.alpha < 0.02f)) {
        self.hudWindow.pillVisible = NO;
        self.hudWindow.hidden = YES;
    }
}

- (void)triggerEdgeBounceHigh:(BOOL)high {
    UIInterfaceOrientation ori = self.activeOrientation;
    BOOL landscape = [self isLandscapeOrientation:ori];
    CGFloat angle = V18RotationAngleForOrientation(ori);
    CGAffineTransform base = CGAffineTransformMakeRotation(angle);
    CGAffineTransform stretch = landscape
        ? CGAffineTransformConcat(CGAffineTransformMakeScale(1.045f, 0.94f), CGAffineTransformMakeTranslation(high ? 3.5f : -3.5f, 0.0f))
        : CGAffineTransformConcat(CGAffineTransformMakeScale(0.94f, 1.045f), CGAffineTransformMakeTranslation(0.0f, high ? -3.5f : 3.5f));
    CGAffineTransform bounced = CGAffineTransformConcat(stretch, base);

    [UIView animateWithDuration:0.09 delay:0.0 options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState) animations:^{
        self.pillShadow.transform = bounced;
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.18 delay:0.0 options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState) animations:^{
            self.pillShadow.transform = base;
        } completion:nil];
    }];
}

- (void)scheduleSlimAndDismiss {
    self.volumeEventGen += 1;
    NSUInteger myGen = self.volumeEventGen;

    // Slim down slowly & smoothly into iconic 9pt iOS 18 bar after 0.85s if not dragging
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.85 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.volumeEventGen != myGen || self.isDragging || self.stage == V18PillStageHidden) return;
        if (self.stage == V18PillStageSlim) return;
        self.stage = V18PillStageSlim;
        V18GentleAnimate(0.54, NO, ^{
            [self applyPillGeometryForStage:V18PillStageSlim volume:self.currentVolume orientation:self.activeOrientation animDuration:0.54];
        }, nil);
    });

    // Glide smoothly back off screen edge after 2.05s idle
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.volumeEventGen != myGen || self.isDragging || self.stage == V18PillStageHidden) return;
        self.stage = V18PillStageHidden;
        self.pressCountWhileVisible = 0;
        self.hudWindow.pillVisible = NO;
        V18GentleAnimate(0.40, YES, ^{
            self.pillShadow.center = [self pillCenterForStage:V18PillStageHidden orientation:self.activeOrientation];
            self.pillShadow.alpha = 0.0f;
        }, ^(BOOL finished) {
            if (self.volumeEventGen != myGen) return;
            self.pillShadow.hidden = YES;
            [self hideWindowIfIdle];
        });
    });
}

- (void)showVolume:(float)vol isRinger:(BOOL)isRinger headphones:(BOOL)hp fromSBHUD:(BOOL)fromSBHUD {
    if (self.isWritingFromDrag) return;
    if (fromSBHUD) self.lastSBHUDTime = CFAbsoluteTimeGetCurrent();

    [self ensureWindow];
    UIInterfaceOrientation ori = V18CurrentInterfaceOrientation();
    BOOL oriChanged = (self.stage != V18PillStageHidden && ori != self.activeOrientation);
    self.activeOrientation = ori;

    float clamped = MAX(0.0f, MIN(1.0f, vol));
    BOOL wasHidden = (self.stage == V18PillStageHidden || self.pillShadow.hidden || oriChanged);
    BOOL atTopEdge = (!wasHidden && clamped >= 0.995f && self.currentVolume >= 0.995f);
    BOOL atBotEdge = (!wasHidden && clamped <= 0.005f && self.currentVolume <= 0.005f);

    self.currentVolume = clamped;
    self.isRingerMode = isRinger;
    self.headphonesPresent = hp;

    if (self.hudWindow.hidden) self.hudWindow.hidden = NO;
    self.hudWindow.pillVisible = YES;
    self.pillShadow.hidden = NO;

    if (wasHidden) {
        self.pressCountWhileVisible = 1;
        self.stage = V18PillStageMedium;
        [self applyPillGeometryForStage:V18PillStageHidden volume:clamped orientation:ori animDuration:0.0];
        CGFloat angle = V18RotationAngleForOrientation(ori);
        self.pillShadow.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.94f, 0.94f),
                                                            CGAffineTransformMakeRotation(angle));
        self.pillShadow.alpha = 0.0f;

        V18GentleAnimate(0.38, NO, ^{
            [self applyPillGeometryForStage:V18PillStageMedium volume:clamped orientation:ori animDuration:0.38];
            self.pillShadow.alpha = 1.0f;
        }, nil);
    } else {
        self.pressCountWhileVisible += 1;
        V18PillStage prevStage = self.stage;
        V18PillStage targetStage = self.isDragging ? V18PillStageExpanded : ((self.pressCountWhileVisible >= 2) ? V18PillStageSlim : self.stage);
        self.stage = targetStage;
        // Use a slow, velvety 0.54s morph when shrinking from Medium -> Slim; keep remaining morph pace if user keeps pressing!
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        NSTimeInterval dur = 0.22;
        if (prevStage != targetStage) {
            dur = 0.54;
            self.morphingUntil = now + dur;
        } else if (now < self.morphingUntil) {
            dur = MAX(0.22, self.morphingUntil - now);
        }
        V18GentleAnimate(dur, NO, ^{
            [self applyPillGeometryForStage:targetStage volume:clamped orientation:ori animDuration:dur];
            self.pillShadow.alpha = 1.0f;
        }, nil);

        if (atTopEdge) [self triggerEdgeBounceHigh:YES];
        else if (atBotEdge) [self triggerEdgeBounceHigh:NO];
    }

    if (!self.isDragging) {
        [self scheduleSlimAndDismiss];
    }
}

#pragma mark - Interactive Touch & Drag on the Volume Pill (Portrait & Landscape!)

- (void)applyTouchPointToVolume:(CGPoint)ptInPill animDuration:(NSTimeInterval)animDur {
    CGRect b = self.pillShadow.bounds;
    float frac = 0.5f;
    if ([self isLandscapeOrientation:self.activeOrientation]) {
        CGFloat w = MAX(40.0f, b.size.width);
        frac = (float)(ptInPill.x / w);
    } else {
        CGFloat h = MAX(40.0f, b.size.height);
        frac = 1.0f - (float)(ptInPill.y / h);
    }
    frac = MAX(0.0f, MIN(1.0f, frac));
    self.currentVolume = frac;
    [self applyPillGeometryForStage:V18PillStageExpanded volume:frac orientation:self.activeOrientation animDuration:animDur];

    self.isWritingFromDrag = YES;
    V18WriteSystemVolume(frac, self.isRingerMode);
    self.isWritingFromDrag = NO;
}

- (void)onPillTap:(UITapGestureRecognizer *)tap {
    if (self.stage == V18PillStageHidden) return;
    self.stage = V18PillStageExpanded;
    CGPoint pt = [tap locationInView:self.pillShadow];
    V18GentleAnimate(0.36, NO, ^{
        [self applyTouchPointToVolume:pt animDuration:0.36];
    }, nil);
    [self scheduleSlimAndDismiss];
}

- (void)onPillPan:(UIPanGestureRecognizer *)pan {
    CGPoint pt = [pan locationInView:self.pillShadow];
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.isDragging = YES;
        self.volumeEventGen += 1;
        self.stage = V18PillStageExpanded;
        self.morphingUntil = CFAbsoluteTimeGetCurrent() + 0.36;
        V18GentleAnimate(0.36, NO, ^{
            [self applyTouchPointToVolume:pt animDuration:0.36];
        }, nil);
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        [self applyTouchPointToVolume:pt animDuration:0.0];
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed) {
        self.isDragging = NO;
        [self scheduleSlimAndDismiss];
    }
}

#pragma mark - iOS 18 Silent / Ring Top Floating Pill (Auto-Rotates in Landscape!)

- (void)showMuteSwitchSilent:(BOOL)silent {
    [self ensureWindow];
    self.muteEventGen += 1;
    NSUInteger myGen = self.muteEventGen;

    BOOL vi = V18IsVietnamese();
    self.muteIcon.image = V18MuteBellIcon(silent);
    self.muteTitle.text = vi ? @"Ch\u1ebf \u0111\u1ed9 im l\u1eb7ng" : @"Silent Mode";
    self.muteSub.text   = vi ? (silent ? @"B\u1eadt" : @"T\u1eaft") : (silent ? @"On" : @"Off");
    self.muteSub.textColor = silent
        ? [UIColor colorWithRed:1.0f green:0.32f blue:0.28f alpha:0.95f]
        : [UIColor colorWithWhite:1.0f alpha:0.72f];

    UIInterfaceOrientation ori = V18CurrentInterfaceOrientation();
    CGFloat angle = V18RotationAngleForOrientation(ori);
    CGRect sb = self.hudWindow.bounds;
    CGPoint restCenter = CGPointMake(sb.size.width * 0.5f, 44.0f);
    CGPoint offCenter  = CGPointMake(sb.size.width * 0.5f, -30.0f);

    if (ori == UIInterfaceOrientationLandscapeRight) {
        restCenter = CGPointMake(sb.size.width - 36.0f, sb.size.height * 0.5f);
        offCenter  = CGPointMake(sb.size.width + 32.0f, sb.size.height * 0.5f);
    } else if (ori == UIInterfaceOrientationLandscapeLeft) {
        restCenter = CGPointMake(36.0f, sb.size.height * 0.5f);
        offCenter  = CGPointMake(-32.0f, sb.size.height * 0.5f);
    } else if (ori == UIInterfaceOrientationPortraitUpsideDown) {
        restCenter = CGPointMake(sb.size.width * 0.5f, sb.size.height - 44.0f);
        offCenter  = CGPointMake(sb.size.width * 0.5f, sb.size.height + 30.0f);
    }

    if (self.hudWindow.hidden) self.hudWindow.hidden = NO;
    self.mutePill.hidden = NO;
    self.mutePill.transform = CGAffineTransformMakeRotation(angle);
    self.mutePill.center = offCenter;
    self.mutePill.alpha = 0.0f;

    V18GentleAnimate(0.38, NO, ^{
        self.mutePill.center = restCenter;
        self.mutePill.alpha = 1.0f;
    }, ^(BOOL finished) {
        // Subtle iOS 18 bell jiggle when toggling Silent/Ring
        if (self.muteEventGen != myGen) return;
        CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
        shake.values = [NSArray arrayWithObjects:
            [NSNumber numberWithFloat:0.0f],
            [NSNumber numberWithFloat:-0.26f],
            [NSNumber numberWithFloat:0.22f],
            [NSNumber numberWithFloat:-0.14f],
            [NSNumber numberWithFloat:0.08f],
            [NSNumber numberWithFloat:0.0f],
            nil];
        shake.duration = 0.38;
        [self.muteIcon.layer addAnimation:shake forKey:@"v18BellShake"];
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.95 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.muteEventGen != myGen) return;
        V18GentleAnimate(0.36, YES, ^{
            self.mutePill.center = offCenter;
            self.mutePill.alpha = 0.0f;
        }, ^(BOOL finished) {
            if (self.muteEventGen != myGen) return;
            self.mutePill.hidden = YES;
            [self hideWindowIfIdle];
        });
    });
}

@end

// ============================================================================
// SpringBoard Hooks: Intercept Stock Giant Square Volume/Ringer HUD Everywhere
// ============================================================================
static BOOL V18IsControlCenterOpen(void) {
    Class lcCls = NSClassFromString(@"LM18LockController");
    if (!lcCls) return NO;
    SEL sharedSel = NSSelectorFromString(@"sharedController");
    SEL ccSel = NSSelectorFromString(@"controlCenter");
    SEL winSel = NSSelectorFromString(@"window");
    if (![lcCls respondsToSelector:sharedSel]) return NO;
    id lc = ((id (*)(id, SEL))objc_msgSend)(lcCls, sharedSel);
    if (!lc || ![lc respondsToSelector:ccSel]) return NO;
    id cc = ((id (*)(id, SEL))objc_msgSend)(lc, ccSel);
    if (!cc || ![cc respondsToSelector:winSel]) return NO;
    UIWindow *w = ((id (*)(id, SEL))objc_msgSend)(cc, winSel);
    return (w && !w.hidden && w.alpha > 0.05f);
}

static BOOL V18IsMusicNowPlayingOpen(void) {
    if (!gV18MusicNowPlayingVisible) return NO;
    UIApplication *app = [UIApplication sharedApplication];
    if (app && [app respondsToSelector:@selector(_accessibilityFrontMostApplication)]) {
        id front = [(V18SpringBoardStub *)app _accessibilityFrontMostApplication];
        if (front && [front respondsToSelector:@selector(displayIdentifier)]) {
            NSString *bid = [(V18SBApplicationStub *)front displayIdentifier];
            return ([bid isKindOfClass:[NSString class]] && [bid isEqualToString:@"com.apple.mobileipod"]);
        }
        return NO;
    }
    return NO;
}

static void V18MusicNowPlayingChangedCB(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!name) return;
    BOOL show = (CFStringCompare(name, CFSTR("com.music18.nowplaying.show"), 0) == kCFCompareEqualTo);
    dispatch_async(dispatch_get_main_queue(), ^{
        gV18MusicNowPlayingVisible = show;
        if (show) {
            V18HUDManager *mgr = [V18HUDManager shared];
            if (mgr.stage != V18PillStageHidden && mgr.hudWindow && !mgr.hudWindow.hidden) {
                mgr.volumeEventGen += 1;
                mgr.stage = V18PillStageHidden;
                mgr.pressCountWhileVisible = 0;
                mgr.hudWindow.pillVisible = NO;
                mgr.pillShadow.alpha = 0.0f;
                mgr.pillShadow.hidden = YES;
                [mgr hideWindowIfIdle];
            }
        }
    });
}

static BOOL V18HandleStockHUDView(id view) {
    if (!view) return NO;
    Class volCls = NSClassFromString(@"SBVolumeHUDView");
    Class ringCls = NSClassFromString(@"SBRingerHUDView");

    if (ringCls && [view isKindOfClass:ringCls]) {
        SBRingerHUDView *rv = (SBRingerHUDView *)view;
        BOOL silent = [rv respondsToSelector:@selector(isSilent)] ? [rv isSilent] : NO;
        [[V18HUDManager shared] showMuteSwitchSilent:silent];
        return YES;
    }

    if (volCls && [view isKindOfClass:volCls]) {
        if (V18IsControlCenterOpen() || V18IsMusicNowPlayingOpen()) return YES;
        SBVolumeHUDView *vv = (SBVolumeHUDView *)view;
        float prog = [vv respondsToSelector:@selector(progress)] ? [vv progress] : 0.5f;
        int mode = [vv respondsToSelector:@selector(mode)] ? [vv mode] : 0;
        BOOL hp = [vv respondsToSelector:@selector(headphonesPresent)] ? [vv headphonesPresent] : NO;
        [[V18HUDManager shared] showVolume:prog isRinger:(mode == 1) headphones:hp fromSBHUD:YES];
        return YES;
    }
    return NO;
}

%group V18Hooks

%hook SBHUDController

- (void)presentHUDView:(id)view {
    if (V18HandleStockHUDView(view)) return;
    %orig;
}

- (void)presentHUDView:(id)view autoDismissWithDelay:(NSTimeInterval)delay {
    if (V18HandleStockHUDView(view)) return;
    %orig;
}

%end

// Fallback for fullscreen video players (YouTube / Safari HTML5 / MPMoviePlayerController)
// whose hidden MPVolumeView suppresses SBHUDController when hardware +/- is pressed!
%hook VolumeControl

- (void)increaseVolume {
    %orig;
    if (V18IsControlCenterOpen() || V18IsMusicNowPlayingOpen()) return;
    V18HUDManager *mgr = [V18HUDManager shared];
    if (mgr.isWritingFromDrag) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - mgr.lastSBHUDTime > 0.08) {
        float vol = mgr.currentVolume;
        BOOL isRinger = NO;
        if (V18ReadActiveSystemVolume(&vol, &isRinger)) {
            BOOL hp = [self respondsToSelector:@selector(headphonesPresent)] ? [self headphonesPresent] : NO;
            [mgr showVolume:vol isRinger:isRinger headphones:hp fromSBHUD:NO];
        }
    }
}

- (void)decreaseVolume {
    %orig;
    if (V18IsControlCenterOpen() || V18IsMusicNowPlayingOpen()) return;
    V18HUDManager *mgr = [V18HUDManager shared];
    if (mgr.isWritingFromDrag) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - mgr.lastSBHUDTime > 0.08) {
        float vol = mgr.currentVolume;
        BOOL isRinger = NO;
        if (V18ReadActiveSystemVolume(&vol, &isRinger)) {
            BOOL hp = [self respondsToSelector:@selector(headphonesPresent)] ? [self headphonesPresent] : NO;
            [mgr showVolume:vol isRinger:isRinger headphones:hp fromSBHUD:NO];
        }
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

%ctor {
    if (!IOS18SuiteModuleEnabled(@"enableVolume")) return;
    %init(V18Hooks);
    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(darwin, NULL, V18MusicNowPlayingChangedCB,
                                    CFSTR("com.music18.nowplaying.show"), NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(darwin, NULL, V18MusicNowPlayingChangedCB,
                                    CFSTR("com.music18.nowplaying.hide"), NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
}

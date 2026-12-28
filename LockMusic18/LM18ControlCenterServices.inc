typedef NS_ENUM(NSInteger, LM18Control) {
    LM18ControlWiFi,
    LM18ControlBluetooth,
    LM18ControlAirplane,
    LM18ControlCellular,
    LM18ControlRotation,
    LM18ControlSilent,
    LM18ControlDoNotDisturb,
    LM18ControlFlashlight,
    LM18ControlAlarm,
    LM18ControlCalculator,
    LM18ControlCamera,
    LM18ControlRespring,
    LM18ControlPower
};

@interface SBWiFiManager : NSObject
+ (id)sharedInstance;
- (BOOL)wiFiEnabled;
- (void)setWiFiEnabled:(BOOL)enabled;
@end

@interface BluetoothManager : NSObject
+ (id)sharedInstance;
- (BOOL)powered;
- (void)setPowered:(BOOL)powered;
- (void)setEnabled:(BOOL)enabled;
@end

@interface SBAirplaneModeController : NSObject
+ (id)sharedInstance;
- (BOOL)isInAirplaneMode;
- (void)setInAirplaneMode:(BOOL)enabled;
@end

@interface SBTelephonyManager : NSObject
+ (id)sharedTelephonyManager;
- (BOOL)isInAirplaneMode;
- (void)setIsInAirplaneMode:(BOOL)enabled;
@end

@interface SBOrientationLockManager : NSObject
+ (id)sharedInstance;
- (BOOL)isUserLocked;
- (BOOL)isLocked;
- (void)lock:(UIInterfaceOrientation)orientation;
- (void)unlock;
@end

@interface BBSettingsGateway : NSObject
- (id)initWithQueue:(dispatch_queue_t)queue;
- (void)setActiveBehaviorOverrideTypesChangeHandler:(void (^)(int types))handler;
- (void)setBehaviorOverrideStatusChangeHandler:(void (^)(int status))handler;
- (void)setBehaviorOverrideStatus:(int)status;
@end

@interface SBBulletinSystemStateAdapter : NSObject
+ (id)sharedInstanceIfExists;
- (void)_activeBehaviorOverrideTypesChanged:(int)types;
@end

@interface SpringBoard (LM18ControlCenterPower)
- (void)relaunchSpringBoard;
- (void)powerDown;
@end

@interface SBBrightnessController : NSObject
+ (id)sharedBrightnessController;
- (void)_setBrightnessLevel:(float)level showHUD:(BOOL)showHUD;
- (void)setBrightnessLevel:(float)level;
@end

@interface LM18V18HUDManagerProxy : NSObject
+ (id)shared;
- (void)showMuteSwitchSilent:(BOOL)silent;
@end

@interface LM18SBRingerHUDViewProxy : UIView
- (void)setSilent:(BOOL)silent;
@end

@interface LM18SBHUDControllerProxy : NSObject
+ (id)sharedHUDController;
- (void)presentHUDView:(id)view autoDismissWithDelay:(double)delay;
- (void)presentHUDView:(id)view;
@end

@interface LM18ControlCenterServices : NSObject
@property (nonatomic, strong) BBSettingsGateway *quietModeGateway;
@property (nonatomic, assign) NSInteger quietModeState;
@property (nonatomic, assign) CFTypeRef brightnessTransaction;
- (void)prepare;
- (NSInteger)stateForControl:(LM18Control)control;
- (void)setState:(BOOL)enabled forControl:(LM18Control)control;
- (float)currentSystemBrightness;
- (void)setSystemBrightness:(float)level commit:(BOOL)commit;
- (void)endBrightnessAdjustment;
@end

static Boolean (*LM18CellularDataEnabled)(void);
static void (*LM18SetCellularDataEnabled)(Boolean enabled);
static CFTypeRef (*LM18BKSBrightnessTransactionCreate)(CFAllocatorRef allocator);
static void (*LM18BKSBrightnessSet)(float level, int unknown);
static float (*LM18BKSBrightnessGetCurrent)(void);
static void (*LM18GSSetBacklightLevel)(float level);

static SBWiFiManager *LM18WiFiManager(void) {
    Class cls = NSClassFromString(@"SBWiFiManager");
    return [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
}

static BluetoothManager *LM18BluetoothManager(void) {
    Class cls = NSClassFromString(@"BluetoothManager");
    return [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
}

static SBAirplaneModeController *LM18AirplaneController(void) {
    Class cls = NSClassFromString(@"SBAirplaneModeController");
    return [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
}

static SBTelephonyManager *LM18TelephonyManager(void) {
    Class cls = NSClassFromString(@"SBTelephonyManager");
    return [cls respondsToSelector:@selector(sharedTelephonyManager)] ? [cls sharedTelephonyManager] : nil;
}

static SBOrientationLockManager *LM18OrientationManager(void) {
    Class cls = NSClassFromString(@"SBOrientationLockManager");
    return [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
}

@implementation LM18ControlCenterServices

- (id)init {
    self = [super init];
    if (self) {
        self.quietModeState = -1;
        self.brightnessTransaction = NULL;
    }
    return self;
}

- (void)dealloc {
    [self endBrightnessAdjustment];
}

- (void)prepare {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (!NSClassFromString(@"BluetoothManager")) {
            dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
        }
        void *telephony = dlopen("/System/Library/Frameworks/CoreTelephony.framework/CoreTelephony", RTLD_LAZY);
        void *symbols = telephony ? telephony : RTLD_DEFAULT;
        LM18CellularDataEnabled = (Boolean (*)(void))dlsym(symbols, "CTCellularDataPlanGetIsEnabled");
        LM18SetCellularDataEnabled = (void (*)(Boolean))dlsym(symbols, "CTCellularDataPlanSetIsEnabled");

        void *bks = dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices", RTLD_LAZY);
        void *bksSym = bks ? bks : RTLD_DEFAULT;
        LM18BKSBrightnessTransactionCreate = (CFTypeRef (*)(CFAllocatorRef))dlsym(bksSym, "BKSDisplayBrightnessTransactionCreate");
        LM18BKSBrightnessSet = (void (*)(float, int))dlsym(bksSym, "BKSDisplayBrightnessSet");
        LM18BKSBrightnessGetCurrent = (float (*)(void))dlsym(bksSym, "BKSDisplayBrightnessGetCurrent");

        void *gs = dlopen("/System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices", RTLD_LAZY);
        void *gsSym = gs ? gs : RTLD_DEFAULT;
        LM18GSSetBacklightLevel = (void (*)(float))dlsym(gsSym, "GSEventSetBacklightLevel");
    });

    if (self.quietModeGateway) return;
    Class cls = NSClassFromString(@"BBSettingsGateway");
    if (![cls instancesRespondToSelector:@selector(setBehaviorOverrideStatus:)]
        || ![cls instancesRespondToSelector:@selector(setActiveBehaviorOverrideTypesChangeHandler:)]) return;

    BBSettingsGateway *gateway = [cls instancesRespondToSelector:@selector(initWithQueue:)]
        ? [[cls alloc] initWithQueue:dispatch_get_main_queue()] : [[cls alloc] init];
    self.quietModeGateway = gateway;
    __weak LM18ControlCenterServices *weakSelf = self;
    [gateway setActiveBehaviorOverrideTypesChangeHandler:^(int types) {
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.quietModeState = (types & 1) != 0;
        });
    }];
    if ([gateway respondsToSelector:@selector(setBehaviorOverrideStatusChangeHandler:)]) {
        [gateway setBehaviorOverrideStatusChangeHandler:^(int status) {
            if (status == 1 || status == 2) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    weakSelf.quietModeState = status == 1;
                });
            }
        }];
    }
}

- (NSInteger)stateForControl:(LM18Control)control {
    switch (control) {
        case LM18ControlWiFi: {
            SBWiFiManager *manager = LM18WiFiManager();
            if (![manager respondsToSelector:@selector(wiFiEnabled)]
                || ![manager respondsToSelector:@selector(setWiFiEnabled:)]) return -1;
            return [manager wiFiEnabled];
        }
        case LM18ControlBluetooth: {
            BluetoothManager *manager = LM18BluetoothManager();
            if (![manager respondsToSelector:@selector(powered)]
                || ![manager respondsToSelector:@selector(setPowered:)]) return -1;
            return [manager powered];
        }
        case LM18ControlAirplane: {
            SBAirplaneModeController *airplane = LM18AirplaneController();
            if ([airplane respondsToSelector:@selector(isInAirplaneMode)]
                && [airplane respondsToSelector:@selector(setInAirplaneMode:)]) return [airplane isInAirplaneMode];
            SBTelephonyManager *telephony = LM18TelephonyManager();
            if ([telephony respondsToSelector:@selector(isInAirplaneMode)]
                && [telephony respondsToSelector:@selector(setIsInAirplaneMode:)]) return [telephony isInAirplaneMode];
            return -1;
        }
        case LM18ControlCellular:
            return LM18CellularDataEnabled && LM18SetCellularDataEnabled ? LM18CellularDataEnabled() : -1;
        case LM18ControlRotation: {
            SBOrientationLockManager *manager = LM18OrientationManager();
            if (![manager respondsToSelector:@selector(lock:)] || ![manager respondsToSelector:@selector(unlock)]) return -1;
            if ([manager respondsToSelector:@selector(isUserLocked)]) return [manager isUserLocked];
            if ([manager respondsToSelector:@selector(isLocked)]) return [manager isLocked];
            return -1;
        }
        case LM18ControlSilent: {
            Class mcCls = NSClassFromString(@"SBMediaController");
            SBMediaController *mc = [mcCls respondsToSelector:@selector(sharedInstance)] ? [mcCls sharedInstance] : nil;
            if (![mc respondsToSelector:@selector(isRingerMuted)] || ![mc respondsToSelector:@selector(setRingerMuted:)]) return -1;
            return [mc isRingerMuted] ? 1 : 0;
        }
        case LM18ControlDoNotDisturb: {
            if (self.quietModeState >= 0) return self.quietModeState;
            Class cls = NSClassFromString(@"SBBulletinSystemStateAdapter");
            if (![cls respondsToSelector:@selector(sharedInstanceIfExists)]) return -1;
            @try {
                id adapter = [cls sharedInstanceIfExists];
                id types = [adapter valueForKey:@"activeBehaviorOverrideTypes"];
                if ([types isKindOfClass:[NSNumber class]]) return ([types intValue] & 1) != 0;
            } @catch (NSException *exception) {
            }
            return -1;
        }
        default:
            return -1;
    }
}

- (void)setState:(BOOL)enabled forControl:(LM18Control)control {
    switch (control) {
        case LM18ControlWiFi:
            [LM18WiFiManager() setWiFiEnabled:enabled];
            break;
        case LM18ControlBluetooth: {
            BluetoothManager *manager = LM18BluetoothManager();
            [manager setPowered:enabled];
            if ([manager respondsToSelector:@selector(setEnabled:)]) [manager setEnabled:enabled];
            break;
        }
        case LM18ControlAirplane: {
            SBAirplaneModeController *airplane = LM18AirplaneController();
            if ([airplane respondsToSelector:@selector(setInAirplaneMode:)]) [airplane setInAirplaneMode:enabled];
            else [LM18TelephonyManager() setIsInAirplaneMode:enabled];
            break;
        }
        case LM18ControlCellular:
            if (LM18SetCellularDataEnabled) LM18SetCellularDataEnabled(enabled);
            break;
        case LM18ControlRotation: {
            SBOrientationLockManager *manager = LM18OrientationManager();
            if (enabled) [manager lock:UIInterfaceOrientationPortrait];
            else [manager unlock];
            break;
        }
        case LM18ControlSilent: {
            Class mcCls = NSClassFromString(@"SBMediaController");
            SBMediaController *mc = [mcCls respondsToSelector:@selector(sharedInstance)] ? [mcCls sharedInstance] : nil;
            if ([mc respondsToSelector:@selector(setRingerMuted:)]) {
                [mc setRingerMuted:enabled];
            }
            Class v18Cls = NSClassFromString(@"V18HUDManager");
            id v18Mgr = [v18Cls respondsToSelector:@selector(shared)] ? [v18Cls shared] : nil;
            if (v18Mgr && [v18Mgr respondsToSelector:@selector(showMuteSwitchSilent:)]) {
                [(LM18V18HUDManagerProxy *)v18Mgr showMuteSwitchSilent:enabled];
            } else {
                Class ringerHUDCls = NSClassFromString(@"SBRingerHUDView");
                Class hudCtrlCls = NSClassFromString(@"SBHUDController");
                id hudCtrl = [hudCtrlCls respondsToSelector:@selector(sharedHUDController)]
                    ? [hudCtrlCls sharedHUDController] : nil;
                if (ringerHUDCls && hudCtrl) {
                    id hud = [[ringerHUDCls alloc] init];
                    if ([hud respondsToSelector:@selector(setSilent:)]) {
                        [(LM18SBRingerHUDViewProxy *)hud setSilent:enabled];
                    }
                    if ([hudCtrl respondsToSelector:@selector(presentHUDView:autoDismissWithDelay:)]) {
                        [(LM18SBHUDControllerProxy *)hudCtrl presentHUDView:hud autoDismissWithDelay:1.5];
                    } else if ([hudCtrl respondsToSelector:@selector(presentHUDView:)]) {
                        [(LM18SBHUDControllerProxy *)hudCtrl presentHUDView:hud];
                    }
                }
            }
            break;
        }
        case LM18ControlDoNotDisturb: {
            if (!self.quietModeGateway) return;
            [self.quietModeGateway setBehaviorOverrideStatus:(enabled ? 1 : 2)];
            self.quietModeState = enabled;
            Class cls = NSClassFromString(@"SBBulletinSystemStateAdapter");
            if ([cls respondsToSelector:@selector(sharedInstanceIfExists)]) {
                SBBulletinSystemStateAdapter *adapter = [cls sharedInstanceIfExists];
                if ([adapter respondsToSelector:@selector(_activeBehaviorOverrideTypesChanged:)]) {
                    [adapter _activeBehaviorOverrideTypesChanged:(enabled ? 1 : 0)];
                }
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:@"SBQuietModeStatusChangedNotification" object:nil];
            break;
        }
        default:
            break;
    }
}

- (float)currentSystemBrightness {
    [self prepare];
    float level = LM18BKSBrightnessGetCurrent ? LM18BKSBrightnessGetCurrent() : (float)[UIScreen mainScreen].brightness;
    return MAX(0.0f, MIN(1.0f, level));
}

- (void)setSystemBrightness:(float)level commit:(BOOL)commit {
    [self prepare];
    float clamped = MAX(0.0f, MIN(1.0f, level));
    if (LM18BKSBrightnessSet) {
        if (!commit && !self.brightnessTransaction && LM18BKSBrightnessTransactionCreate) {
            self.brightnessTransaction = LM18BKSBrightnessTransactionCreate(kCFAllocatorDefault);
        }
        // Pass 1 so BackBoard commits the user brightness permanently (survives lock/wake!)
        LM18BKSBrightnessSet(clamped, 1);
    } else {
        Class sbBrightCls = NSClassFromString(@"SBBrightnessController");
        SBBrightnessController *bc = [sbBrightCls respondsToSelector:@selector(sharedBrightnessController)]
            ? [sbBrightCls sharedBrightnessController] : nil;
        if ([bc respondsToSelector:@selector(_setBrightnessLevel:showHUD:)]) {
            [bc _setBrightnessLevel:clamped showHUD:NO];
        } else if ([bc respondsToSelector:@selector(setBrightnessLevel:)]) {
            [bc setBrightnessLevel:clamped];
        } else if (LM18GSSetBacklightLevel) {
            LM18GSSetBacklightLevel(clamped);
        } else {
            [UIScreen mainScreen].brightness = clamped;
        }
    }
    if (commit) {
        CFNumberRef num = CFNumberCreate(kCFAllocatorDefault, kCFNumberFloatType, &clamped);
        if (num) {
            CFPreferencesSetAppValue(CFSTR("SBBacklightLevel2"), num, CFSTR("com.apple.springboard"));
            CFPreferencesAppSynchronize(CFSTR("com.apple.springboard"));
            CFRelease(num);
        }
        [self endBrightnessAdjustment];
    }
}

- (void)endBrightnessAdjustment {
    if (self.brightnessTransaction) {
        CFRelease(self.brightnessTransaction);
        self.brightnessTransaction = NULL;
    }
}

@end

static const char kLM18OpenAlarmNotification[] = "com.solidglass.lockmusic18.open-alarm";

static uint64_t LM18AlarmRequestTime(void) {
    return (uint64_t)time(NULL);
}

static BOOL LM18PostAlarmRequest(void) {
    static int token = -1;
    if (token < 0 && notify_register_check(kLM18OpenAlarmNotification, &token) != NOTIFY_STATUS_OK) return NO;
    if (notify_set_state(token, LM18AlarmRequestTime()) != NOTIFY_STATUS_OK) return NO;
    return notify_post(kLM18OpenAlarmNotification) == NOTIFY_STATUS_OK;
}

static UITabBarController *LM18FindClockTabs(UIViewController *controller) {
    if ([controller isKindOfClass:[UITabBarController class]]) return (UITabBarController *)controller;
    for (UIViewController *child in controller.childViewControllers) {
        UITabBarController *tabs = LM18FindClockTabs(child);
        if (tabs) return tabs;
    }
    return nil;
}

static void LM18SelectAlarmTab(int token, NSUInteger attempts) {
    UIApplication *app = [UIApplication sharedApplication];
    if (app.applicationState != UIApplicationStateActive) return;
    uint64_t requested = 0;
    uint64_t now = LM18AlarmRequestTime();
    if (notify_get_state(token, &requested) != NOTIFY_STATUS_OK || requested == 0 || requested > now || now - requested > 15) return;

    UITabBarController *tabs = LM18FindClockTabs(app.keyWindow.rootViewController);
    if (!tabs) {
        for (UIWindow *window in app.windows) {
            tabs = LM18FindClockTabs(window.rootViewController);
            if (tabs) break;
        }
    }
    if (tabs.viewControllers.count > 1) {
        // iPhone Clock puts Alarm immediately after World Clock.
        tabs.selectedIndex = 1;
        notify_set_state(token, 0);
        return;
    }
    if (attempts > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            LM18SelectAlarmTab(token, attempts - 1);
        });
    }
}

static void LM18InstallClockAlarmShortcut(void) {
    int token = -1;
    uint32_t result = notify_register_dispatch(kLM18OpenAlarmNotification, &token, dispatch_get_main_queue(), ^(int receivedToken) {
        LM18SelectAlarmTab(receivedToken, 8);
    });
    if (result != NOTIFY_STATUS_OK) return;
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                                                        queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        LM18SelectAlarmTab(token, 8);
    }];
    dispatch_async(dispatch_get_main_queue(), ^{
        LM18SelectAlarmTab(token, 8);
    });
}

// LockMusic18 v2.0.1 - High-Performance Full iOS 18 Lock Screen for iOS 6
// Target: iOS 6.0+ (armv7 / iPhone 4S & 5) | ARC | SpringBoard with a Clock alarm shortcut bridge
// Fixes in v2.0.1:
// - Completely hides stock iOS 6 SBAwayDateView dark box & duplicate clock
// - 60fps SGX543 optimization (zero layer shadowRadius on text, lazy wallpaper blur only when music plays,
//   single lockContentContainer GPU transform, removed global UIScrollView hook)
// - Silent iPhone X-18 curtain slide-up unlock animation (no old iOS 6 click sound!)
// - Working Camera button via native launchApplicationWithIdentifier:@"com.apple.camera"
// - Authentic iOS 18 layout matching reference (floating borderless Battery widget + well-spaced Weather circles)

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreText/CoreText.h>
#import <Accelerate/Accelerate.h>
#import <MediaPlayer/MediaPlayer.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <math.h>
#import <notify.h>
#import <time.h>

// ============================================================================
// Private SpringBoard, Weather.framework & MediaRemote Declarations
// ============================================================================
@interface SBApplication : NSObject
- (NSString *)displayIdentifier;
- (NSString *)displayName;
- (BOOL)isRunning;
@end

@interface SBApplicationController : NSObject
+ (id)sharedInstance;
- (SBApplication *)applicationWithDisplayIdentifier:(NSString *)bundleID;
@end

@interface SBUIController : NSObject
+ (id)sharedInstance;
- (UIView *)wallpaperView;
- (UIView *)contentView;
- (void)activateApplicationAnimated:(id)app;
- (int)curvedBatteryCapacityAsPercentage;
- (int)batteryCapacityAsPercentage;
- (BOOL)isBatteryCharging;
- (BOOL)isOnAC;
- (BOOL)shouldShowNotificationCenterTabControlOnFirstSwipe;
- (BOOL)isShowingNotificationCenterTabControl;
- (void)_hideNotificationCenterTabControl;
@end

@interface SBWallpaperView : UIImageView
- (id)initWithOrientation:(int)orientation variant:(int)variant;
@end

@interface SpringBoard : UIApplication
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
- (UIInterfaceOrientation)activeInterfaceOrientation;
@end

struct __GSEvent;

@interface SBMediaController : NSObject
+ (id)sharedInstance;
- (BOOL)isRingerMuted;
- (void)setRingerMuted:(BOOL)muted;
- (BOOL)isPlaying;
- (BOOL)hasTrack;
- (BOOL)togglePlayPause;
- (BOOL)play;
- (BOOL)pause;
- (BOOL)changeTrack:(int)direction;
- (NSString *)nowPlayingTitle;
- (NSString *)nowPlayingArtist;
- (NSString *)nowPlayingAlbum;
- (id)artwork;
- (id)nowPlayingArtwork;
- (SBApplication *)nowPlayingApplication;
- (NSDictionary *)_nowPlayingInfo;
- (void)setNowPlayingInfo:(id)info;
- (void)_nowPlayingInfoChanged;
- (void)_nowPlayingAppIsPlayingDidChange;
- (float)volume;
- (void)setVolume:(float)volume;
- (BOOL)suppressHUD;
- (void)setSuppressHUD:(BOOL)suppressHUD;
@end

@interface SBAwayView : UIView
- (UIView *)lockBar;
- (UIView *)controlsView;
- (void)setShowingMediaControls:(BOOL)showing;
- (BOOL)showingMediaControls;
- (void)showNowPlayingArt:(BOOL)show;
- (void)updateNowPlayingArt;
- (BOOL)shouldShowChargingView;
- (void)showChargingView;
- (void)updateChargingView;
- (void)setShowingChargingView:(BOOL)showing;
- (void)lockBarUnlocked:(id)lockBar;
- (id)bulletinView;
- (id)bulletinController;
- (void)showBulletinView;
@end

@interface TPBottomLockBar : UIView
- (void)unlock;
@end

@interface SBAwayLockBar : TPBottomLockBar
- (void)unlock;
@end

@interface SBAwayDateView : UIView
- (void)setTitle:(NSString *)title;
@end

@interface SBNowPlayingArtView : UIView
- (void)setAlbumArtImage:(UIImage *)image maxSize:(CGSize)maxSize;
@end

@interface SBAwayChargingView : UIView
- (void)addChargingView;
@end

@interface SBBatteryChargingView : UIView
@end

@interface SBAwayBulletinListView : UIView
@end

@interface UIStatusBar : UIView
- (id)initWithFrame:(CGRect)frame showForegroundView:(BOOL)showForegroundView;
- (void)requestStyle:(UIStatusBarStyle)style animated:(BOOL)animated;
- (void)forceUpdateData:(BOOL)force;
@end

@interface UIStatusBarBackgroundView : UIView
@end

@interface UIStatusBarItemView : UIView
- (id)contentsImageForStyle:(int)style;
- (CGFloat)updateContentsAndWidth;
- (CGFloat)extraLeftPadding;
- (CGFloat)extraRightPadding;
- (BOOL)updateForNewData:(id)data actions:(int)actions;
@end

@interface UIStatusBarBatteryItemView : UIStatusBarItemView
- (BOOL)_needsAccessoryImage;
@end

@interface UIStatusBarTimeItemView : UIStatusBarItemView
@end

@interface SBAwayBulletinListController : NSObject
- (id)unlockActionContext;
- (void)observer:(id)observer addBulletin:(id)bulletin forFeed:(unsigned)feed;
- (void)observer:(id)observer removeBulletin:(id)bulletin;
- (void)observer:(id)observer modifyBulletin:(id)bulletin;
@end

@interface LM18BulletinItemStub : NSObject
- (id)activeBulletin;
- (NSArray *)bulletins;
- (id)actionContext;
@end

@interface LM18BulletinStub : NSObject
- (NSString *)sectionID;
- (NSString *)section;
- (NSString *)bulletinID;
- (NSString *)recordID;
- (NSString *)publisherBulletinID;
- (NSString *)title;
- (NSString *)subtitle;
- (NSString *)message;
- (NSDate *)date;
- (NSDate *)recencyDate;
- (NSDate *)lastInterruptDate;
- (id)defaultAction;
- (id)alternateAction;
- (id)snoozeAction;
- (NSArray *)buttons;
- (id)responseForDefaultAction;
- (id)responseForAcknowledgeAction;
- (id)responseForSnoozeAction;
- (id)responseForAlternateAction;
- (id)responseForButtonActionAtIndex:(NSUInteger)index;
@end

@interface SBBulletinListController : NSObject
+ (id)sharedInstance;
+ (id)sharedInstanceIfExists;
- (BOOL)listViewIsActive;
- (void)observer:(id)observer addBulletin:(id)bulletin forFeed:(unsigned)feed;
- (void)observer:(id)observer removeBulletin:(id)bulletin;
- (void)observer:(id)observer modifyBulletin:(id)bulletin;
@end

@interface SBBulletinBannerController : NSObject
- (void)_queueBulletin:(id)bulletin;
@end

@interface UIImage (LM18AppIconPrivate)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

@interface LM18SBIconStub : NSObject
- (UIImage *)getIconImage:(int)format;
@end

@interface LM18SBIconModelStub : NSObject
- (id)applicationIconForDisplayIdentifier:(NSString *)displayIdentifier;
@end

@interface LM18SBIconControllerStub : NSObject
+ (id)sharedInstance;
- (id)model;
@end

@interface LM18SBApplicationDisplayStub : NSObject
- (NSString *)displayName;
@end

@interface LM18BBObserverStub : NSObject
- (void)clearBulletins:(NSSet *)bulletins inSection:(NSString *)sectionID;
- (void)sendResponse:(id)response;
@end

@interface LM18AlertItemStub : NSObject
- (UIAlertView *)alertSheet;
- (id)bulletin;
- (id)application;
- (void)performUnlockAction;
- (void)dismiss:(int)reason;
@end

@interface LM18BulletinSoundControllerStub : NSObject
+ (id)sharedInstance;
+ (id)sharedInstanceIfExists;
- (void)killSoundForBulletin:(id)bulletin;
- (void)killSounds;
@end

@interface SBAlertItemsController : NSObject
+ (id)sharedInstance;
+ (id)sharedInstanceIfExists;
- (void)activateAlertItem:(id)item;
- (void)deactivateAlertItem:(id)item;
- (void)deactivateAlertItem:(id)item reason:(int)reason;
@end

@interface SBAwayController : NSObject
+ (id)sharedAwayController;
+ (id)sharedAwayControllerIfExists;
- (SBAwayView *)awayView;
- (BOOL)isLocked;
- (BOOL)isDimmed;
- (id)unlockActionContext;
- (void)lock;
- (void)frontLocked:(BOOL)locked animate:(BOOL)animate automatically:(BOOL)automatically;
- (void)undimScreen;
- (void)undimScreenWithDuration:(float)duration;
- (void)dimScreen:(BOOL)dim;
- (void)restartDimTimer:(float)duration;
- (void)unlockWithSound:(BOOL)sound;
- (void)unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock;
- (void)unlockWithSound:(BOOL)sound alertDisplay:(id)alert;
- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock;
- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock unlockType:(int)type;
- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock unlockSource:(int)source;
- (void)attemptUnlock;
- (void)setUnlockActionContext:(id)ctx;
- (void)_finishedUnlockAttemptWithStatus:(BOOL)status;
- (void)enableLockScreenBundleWithName:(NSString *)name activationContext:(id)ctx;
- (void)activatePluginWithName:(NSString *)name;
- (void)activateCamera;
- (void)_activateCamera;
- (BOOL)isDeviceLockedOrBlocked;
- (BOOL)isPasswordProtected;
@end

// Dynamic Weather.framework interfaces
@interface LM18WeatherDayForecast : NSObject
- (NSString *)high;
- (NSString *)low;
@end

@interface LM18WeatherCity : NSObject
- (NSString *)name;
- (NSString *)temperature;
- (int)conditionCode;
- (NSArray *)dayForecasts;
- (void)setAutoUpdate:(BOOL)autoUpdate;
- (void)update;
@end

@interface LM18WeatherPreferences : NSObject
+ (id)sharedPreferences;
- (LM18WeatherCity *)localWeatherCity;
- (NSArray *)loadSavedCities;
- (LM18WeatherCity *)loadSavedCityAtIndex:(int)index;
@end

static BOOL gLM18SuppressUnlockSound = NO;

typedef void (*LM18MRSetElapsedTimeFn)(double elapsedTime);
typedef void (*LM18MRRegisterNotifsFn)(dispatch_queue_t queue);
typedef void (*LM18MRGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(CFDictionaryRef info));
typedef void (*LM18MRGetIsPlayingFn)(dispatch_queue_t queue, void (^completion)(Boolean isPlaying));

static NSDictionary *gLM18MRNowPlayingInfo = nil;
static NSDictionary *gLM18SBHookNowPlayingInfo = nil;
static BOOL gLM18MRIsPlaying = NO;
static CFAbsoluteTime gLM18MRReceivedAt = 0.0;
static CFAbsoluteTime gLM18MRLastSyncAt = 0.0;
static UIImage *gLM18CapturedStockArtwork = nil;
static NSString *gLM18CapturedArtworkTrackSig = nil;
static NSString *gLM18TrackTimeSnapSig = nil;
static double gLM18TrackTimeSnapBase = 0.0;
static CFAbsoluteTime gLM18TrackTimeSnapAt = 0.0;

static void *LM18MediaRemoteHandle(void) {
    static BOOL opened = NO;
    static void *handle = NULL;
    if (!opened) {
        opened = YES;
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    }
    return handle;
}

static NSString *LM18MRSymbolString(const char *symbolName, NSString *fallback) {
    void *handle = LM18MediaRemoteHandle();
    if (handle && symbolName) {
        CFStringRef *symPtr = (CFStringRef *)dlsym(handle, symbolName);
        if (symPtr && *symPtr) {
            NSString *val = (__bridge NSString *)(*symPtr);
            if ([val isKindOfClass:[NSString class]] && val.length > 0) return val;
        }
    }
    return fallback;
}

static id LM18InfoObjectForKeys(NSDictionary *info, NSArray *keys, NSString *fuzzyToken, NSString *excludeToken) {
    if (!info || info.count == 0) return nil;
    for (NSString *k in keys) {
        if (!k || k.length == 0) continue;
        id val = [info objectForKey:k];
        if (val) return val;
    }
    if (fuzzyToken.length > 0) {
        NSString *needle = [fuzzyToken lowercaseString];
        NSString *excl = excludeToken.length > 0 ? [excludeToken lowercaseString] : nil;
        for (id rawKey in info) {
            if (![rawKey isKindOfClass:[NSString class]]) continue;
            NSString *lk = [(NSString *)rawKey lowercaseString];
            if ([lk rangeOfString:needle].location != NSNotFound) {
                if (excl && [lk rangeOfString:excl].location != NSNotFound) continue;
                id val = [info objectForKey:rawKey];
                if (val) return val;
            }
        }
    }
    return nil;
}

static double LM18DoubleFromObject(id obj, BOOL *validOut) {
    if (validOut) *validOut = NO;
    if (!obj) return 0.0;
    if ([obj isKindOfClass:[NSNumber class]]) {
        double v = [(NSNumber *)obj doubleValue];
        if (isfinite(v)) {
            if (validOut) *validOut = YES;
            return v;
        }
    } else if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = [(NSString *)obj stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (s.length > 0) {
            double v = [s doubleValue];
            if (isfinite(v)) {
                if (validOut) *validOut = YES;
                return v;
            }
        }
    }
    return 0.0;
}

static void LM18MergeNowPlayingDict(NSMutableDictionary *dest, NSDictionary *src) {
    if (!dest || !src || src.count == 0) return;
    for (id key in src) {
        id val = [src objectForKey:key];
        if (!val || [val isKindOfClass:[NSNull class]]) continue;
        if ([val isKindOfClass:[NSString class]] && [(NSString *)val length] == 0) continue;
        if ([val isKindOfClass:[NSData class]] && [(NSData *)val length] == 0) continue;
        if ([val isKindOfClass:[NSNumber class]] && fabs([(NSNumber *)val doubleValue]) < 0.0001) {
            id existing = [dest objectForKey:key];
            if ([existing isKindOfClass:[NSNumber class]] && fabs([(NSNumber *)existing doubleValue]) > 0.0001) {
                continue;
            }
        }
        [dest setObject:val forKey:key];
    }
}

static void LM18TryMediaRemoteSetElapsedTime(double seconds) {
    static BOOL resolved = NO;
    static LM18MRSetElapsedTimeFn fn = NULL;
    if (!resolved) {
        resolved = YES;
        void *handle = LM18MediaRemoteHandle();
        if (handle) fn = (LM18MRSetElapsedTimeFn)dlsym(handle, "MRMediaRemoteSetElapsedTime");
    }
    if (fn) fn(seconds);
}

static void LM18RegisterMediaRemoteNotifications(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    void *handle = LM18MediaRemoteHandle();
    if (!handle) return;
    LM18MRRegisterNotifsFn regFn = (LM18MRRegisterNotifsFn)dlsym(handle, "MRMediaRemoteRegisterForNowPlayingNotifications");
    if (regFn) regFn(dispatch_get_main_queue());
}

static void LM18RequestMediaRemoteSync(BOOL force, void (^onUpdated)(void)) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!force && (now - gLM18MRLastSyncAt) < 0.35) return;
    gLM18MRLastSyncAt = now;

    void *handle = LM18MediaRemoteHandle();
    if (!handle) return;
    static BOOL resolved = NO;
    static LM18MRGetNowPlayingInfoFn getInfoFn = NULL;
    static LM18MRGetIsPlayingFn getPlayFn = NULL;
    if (!resolved) {
        resolved = YES;
        getInfoFn = (LM18MRGetNowPlayingInfoFn)dlsym(handle, "MRMediaRemoteGetNowPlayingInfo");
        getPlayFn = (LM18MRGetIsPlayingFn)dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    }
    if (getInfoFn) {
        getInfoFn(dispatch_get_main_queue(), ^(CFDictionaryRef cfInfo) {
            NSDictionary *dict = cfInfo ? [NSDictionary dictionaryWithDictionary:(__bridge NSDictionary *)cfInfo] : nil;
            gLM18MRNowPlayingInfo = (dict && dict.count > 0) ? dict : nil;
            gLM18MRReceivedAt = CFAbsoluteTimeGetCurrent();
            if (onUpdated) onUpdated();
        });
    }
    if (getPlayFn) {
        getPlayFn(dispatch_get_main_queue(), ^(Boolean playing) {
            BOOL nextVal = (playing != 0);
            BOOL changed = (nextVal != gLM18MRIsPlaying);
            gLM18MRIsPlaying = nextVal;
            if (changed && onUpdated) onUpdated();
        });
    }
}

// ============================================================================
// Fluid Animation Curves & Helpers
// ============================================================================
static void LM18FluidAnimate(NSTimeInterval duration,
                             void (^animations)(void),
                             void (^completion)(BOOL finished)) {
    [CATransaction begin];
    [CATransaction setAnimationTimingFunction:
        [CAMediaTimingFunction functionWithControlPoints:0.20f :0.96f :0.30f :1.0f]];
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:animations
                     completion:completion];
    [CATransaction commit];
}

static void LM18SmoothAnimate(NSTimeInterval duration,
                              void (^animations)(void),
                              void (^completion)(BOOL finished)) {
    [CATransaction begin];
    [CATransaction setAnimationTimingFunction:
        [CAMediaTimingFunction functionWithControlPoints:0.25f :0.90f :0.35f :1.0f]];
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:animations
                     completion:completion];
    [CATransaction commit];
}

static void LM18GentleUnlockAnimate(NSTimeInterval duration,
                                    void (^animations)(void),
                                    void (^completion)(BOOL finished)) {
    [CATransaction begin];
    [CATransaction setAnimationTimingFunction:
        [CAMediaTimingFunction functionWithControlPoints:0.25f :0.46f :0.45f :0.96f]];
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:animations
                     completion:completion];
    [CATransaction commit];
}

static BOOL LM18IsVietnamese(void) {
    static int cached = -1;
    if (cached == -1) {
        NSArray *langs = [NSLocale preferredLanguages];
        NSString *first = (langs.count > 0) ? [langs objectAtIndex:0] : @"en";
        cached = [first hasPrefix:@"vi"] ? 1 : 0;
    }
    return (cached == 1);
}

static void LM18RestartLockScreenDimTimer(void) {
    Class acCls = NSClassFromString(@"SBAwayController");
    if (acCls && [acCls respondsToSelector:@selector(sharedAwayControllerIfExists)]) {
        SBAwayController *ac = [acCls sharedAwayControllerIfExists];
        if (ac && [ac respondsToSelector:@selector(restartDimTimer:)]) {
            [ac restartDimTimer:10.0f];
        }
    }
}

static NSString *LM18FormatTime(double seconds, BOOL negative) {
    if (!isfinite(seconds) || seconds < 0.0) seconds = 0.0;
    NSInteger total = (NSInteger)floor(seconds + 0.5);
    NSInteger mins = total / 60;
    NSInteger secs = total % 60;
    if (mins >= 60) {
        NSInteger hrs = mins / 60;
        mins = mins % 60;
        return [NSString stringWithFormat:@"%s%ld:%02ld:%02ld",
                negative ? "-" : "", (long)hrs, (long)mins, (long)secs];
    }
    return [NSString stringWithFormat:@"%s%ld:%02ld",
            negative ? "-" : "", (long)mins, (long)secs];
}

// ============================================================================
// Weather.framework + com.apple.weather.plist Live Reader (WeatherX compatible)
// ============================================================================
static LM18WeatherCity *gLM18TrackedCity = nil;
static CFAbsoluteTime gLM18LastWeatherUpdateReq = 0.0;

static NSInteger LM18NormalizeCelsius(NSInteger raw) {
    if (raw > 55) {
        return (NSInteger)lround(((double)raw - 32.0) * 5.0 / 9.0);
    }
    return raw;
}

static BOOL LM18ExtractFromCityDict(NSDictionary *dict, NSString **outTemp, NSString **outHigh, NSString **outLow, int *outCondCode) {
    if (![dict isKindOfClass:[NSDictionary class]]) return NO;
    id rawTempObj = [dict objectForKey:@"Temperature"];
    if (!rawTempObj) rawTempObj = [dict objectForKey:@"temperature"];
    if (!rawTempObj) rawTempObj = [dict objectForKey:@"temp"];

    NSString *rawTemp = nil;
    if ([rawTempObj isKindOfClass:[NSString class]]) {
        rawTemp = (NSString *)rawTempObj;
    } else if ([rawTempObj isKindOfClass:[NSNumber class]]) {
        rawTemp = [(NSNumber *)rawTempObj stringValue];
    }
    if (rawTemp.length == 0) return NO;

    NSInteger tInt = [rawTemp integerValue];
    if (tInt == 0 && ![rawTemp hasPrefix:@"0"]) return NO;
    tInt = LM18NormalizeCelsius(tInt);
    if (outTemp) *outTemp = [NSString stringWithFormat:@"%ld\u00b0", (long)tInt];

    int code = 26;
    id codeObj = [dict objectForKey:@"ConditionCode"];
    if (!codeObj) codeObj = [dict objectForKey:@"conditionCode"];
    if (!codeObj) codeObj = [dict objectForKey:@"BigIcon"];
    if (!codeObj) codeObj = [dict objectForKey:@"Icon"];
    if ([codeObj respondsToSelector:@selector(intValue)]) {
        code = [codeObj intValue];
    }
    if (outCondCode) *outCondCode = code;

    NSString *hiStr = nil;
    NSString *loStr = nil;
    id daysObj = [dict objectForKey:@"DayForecasts"];
    if (!daysObj) daysObj = [dict objectForKey:@"dayForecasts"];
    if ([daysObj isKindOfClass:[NSArray class]] && [(NSArray *)daysObj count] > 0) {
        id first = [(NSArray *)daysObj objectAtIndex:0];
        if ([first isKindOfClass:[NSDictionary class]]) {
            NSDictionary *fd = (NSDictionary *)first;
            id hObj = [fd objectForKey:@"High"];
            if (!hObj) hObj = [fd objectForKey:@"high"];
            id lObj = [fd objectForKey:@"Low"];
            if (!lObj) lObj = [fd objectForKey:@"low"];
            if (hObj && [hObj respondsToSelector:@selector(integerValue)]) {
                hiStr = [NSString stringWithFormat:@"%ld\u00b0", (long)LM18NormalizeCelsius([hObj integerValue])];
            }
            if (lObj && [lObj respondsToSelector:@selector(integerValue)]) {
                loStr = [NSString stringWithFormat:@"%ld\u00b0", (long)LM18NormalizeCelsius([lObj integerValue])];
            }
        }
    }
    if (outHigh) *outHigh = hiStr;
    if (outLow) *outLow = loStr;
    return YES;
}

static BOOL LM18ExtractFromCityObj(LM18WeatherCity *city, NSString **outTemp, NSString **outHigh, NSString **outLow, int *outCondCode) {
    if (!city) return NO;
    NSString *rawTemp = nil;
    @try {
        if ([city respondsToSelector:@selector(temperature)]) {
            id t = [city temperature];
            if ([t isKindOfClass:[NSString class]]) rawTemp = (NSString *)t;
            else if ([t isKindOfClass:[NSNumber class]]) rawTemp = [(NSNumber *)t stringValue];
        }
        if (rawTemp.length == 0) {
            id t = [city valueForKey:@"_temperature"];
            if ([t isKindOfClass:[NSString class]]) rawTemp = (NSString *)t;
            else if ([t isKindOfClass:[NSNumber class]]) rawTemp = [(NSNumber *)t stringValue];
        }
    } @catch (NSException *e) {
    }
    if (rawTemp.length == 0) return NO;

    NSInteger tempInt = [rawTemp integerValue];
    if (tempInt == 0 && ![rawTemp hasPrefix:@"0"]) return NO;
    tempInt = LM18NormalizeCelsius(tempInt);
    if (outTemp) *outTemp = [NSString stringWithFormat:@"%ld\u00b0", (long)tempInt];

    int code = 26;
    @try {
        if ([city respondsToSelector:@selector(conditionCode)]) {
            code = [city conditionCode];
        }
    } @catch (NSException *e) {
    }
    if (outCondCode) *outCondCode = code;

    NSString *hiStr = nil;
    NSString *loStr = nil;
    @try {
        if ([city respondsToSelector:@selector(dayForecasts)]) {
            NSArray *days = [city dayForecasts];
            if (days && days.count > 0) {
                LM18WeatherDayForecast *today = [days objectAtIndex:0];
                if ([today respondsToSelector:@selector(high)]) {
                    NSString *h = [today high];
                    if (h.length > 0) hiStr = [NSString stringWithFormat:@"%ld\u00b0", (long)LM18NormalizeCelsius([h integerValue])];
                }
                if ([today respondsToSelector:@selector(low)]) {
                    NSString *l = [today low];
                    if (l.length > 0) loStr = [NSString stringWithFormat:@"%ld\u00b0", (long)LM18NormalizeCelsius([l integerValue])];
                }
            }
        }
    } @catch (NSException *e) {
    }
    if (outHigh) *outHigh = hiStr;
    if (outLow) *outLow = loStr;
    return YES;
}

static int LM18YahooCodeFromWMO(int wmo, BOOL isNight) {
    if (wmo == 0) return isNight ? 31 : 32;
    if (wmo == 1 || wmo == 2) return isNight ? 29 : 30;
    if (wmo == 3) return 26;
    if (wmo == 45 || wmo == 48) return 20;
    if (wmo >= 51 && wmo <= 57) return 9;
    if (wmo == 61 || wmo == 66) return 11;
    if (wmo == 63 || wmo == 65 || wmo == 67) return 12;
    if ((wmo >= 71 && wmo <= 77) || wmo == 85 || wmo == 86) return 16;
    if (wmo >= 80 && wmo <= 82) return 40;
    if (wmo >= 95 && wmo <= 99) return 4;
    return isNight ? 29 : 30;
}

static NSInteger LM18ParseIsoHHMM(NSString *iso) {
    if (![iso isKindOfClass:[NSString class]] || iso.length < 16) return -1;
    NSInteger hh = [[iso substringWithRange:NSMakeRange(11, 2)] integerValue];
    NSInteger mm = [[iso substringWithRange:NSMakeRange(14, 2)] integerValue];
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return -1;
    return hh * 100 + mm;
}

static BOOL gLM18OpenMeteoInFlight = NO;
static CFAbsoluteTime gLM18OpenMeteoLastTry = 0.0;

static void LM18RefreshOpenMeteoSharedCacheIfNeeded(NSDictionary *existing) {
    NSTimeInterval nowEpoch = [[NSDate date] timeIntervalSince1970];
    double updatedAt = ([existing isKindOfClass:[NSDictionary class]] && [[existing objectForKey:@"updatedAt"] isKindOfClass:[NSNumber class]])
        ? [[existing objectForKey:@"updatedAt"] doubleValue] : 0.0;
    if (existing && (nowEpoch - updatedAt) < 900.0) return;
    CFAbsoluteTime monoNow = CFAbsoluteTimeGetCurrent();
    if (gLM18OpenMeteoInFlight || (monoNow - gLM18OpenMeteoLastTry) < 60.0) return;
    gLM18OpenMeteoInFlight = YES;
    gLM18OpenMeteoLastTry = monoNow;

    double lat = 21.0285;
    double lon = 105.8542;
    NSString *cityName = LM18IsVietnamese() ? @"H\u00e0 N\u1ed9i" : @"Hanoi";
    BOOL isLocal = NO;
    BOOL useCelsius = YES;
    if ([existing isKindOfClass:[NSDictionary class]]) {
        NSNumber *laN = [existing objectForKey:@"lat"];
        NSNumber *loN = [existing objectForKey:@"lon"];
        if ([laN isKindOfClass:[NSNumber class]] && [loN isKindOfClass:[NSNumber class]]) {
            double la = [laN doubleValue], lo = [loN doubleValue];
            if (fabs(la) > 0.01 || fabs(lo) > 0.01) { lat = la; lon = lo; }
        }
        NSString *cn = [existing objectForKey:@"cityName"];
        if ([cn isKindOfClass:[NSString class]] && cn.length > 0) cityName = [cn copy];
        id locObj = [existing objectForKey:@"isLocal"];
        if ([locObj respondsToSelector:@selector(boolValue)]) isLocal = [locObj boolValue];
        id celObj = [existing objectForKey:@"useCelsius"];
        if ([celObj respondsToSelector:@selector(boolValue)]) useCelsius = [celObj boolValue];
    }

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0), ^{
        NSString *urlStr = [NSString stringWithFormat:
            @"http://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f"
            @"&current=temperature_2m,weather_code,is_day"
            @"&hourly=temperature_2m,weather_code,is_day"
            @"&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset"
            @"&forecast_days=2&timezone=auto", lat, lon];
        NSURL *url = [NSURL URLWithString:urlStr];
        NSDictionary *payload = nil;
        if (url) {
            NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                               cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                           timeoutInterval:8.0];
            NSData *data = [NSURLConnection sendSynchronousRequest:req returningResponse:nil error:nil];
            if (data && data.length > 30) {
                id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([json isKindOfClass:[NSDictionary class]]) {
                    NSDictionary *root = (NSDictionary *)json;
                    NSDictionary *cur = [root objectForKey:@"current"];
                    if ([cur isKindOfClass:[NSDictionary class]]) {
                        NSNumber *tN = [cur objectForKey:@"temperature_2m"];
                        NSNumber *wN = [cur objectForKey:@"weather_code"];
                        NSNumber *dN = [cur objectForKey:@"is_day"];
                        if ([tN isKindOfClass:[NSNumber class]]) {
                            NSInteger tempC = (NSInteger)lround([tN doubleValue]);
                            BOOL isNight = ([dN isKindOfClass:[NSNumber class]] && [dN integerValue] == 0);
                            int curWmo = [wN isKindOfClass:[NSNumber class]] ? [wN intValue] : 2;
                            int condCode = LM18YahooCodeFromWMO(curWmo, isNight);
                            NSInteger highC = tempC + 3;
                            NSInteger lowC = tempC - 3;
                            NSInteger srHHMM = 615;
                            NSInteger ssHHMM = 1800;

                            NSDictionary *daily = [root objectForKey:@"daily"];
                            if ([daily isKindOfClass:[NSDictionary class]]) {
                                NSArray *maxs = [daily objectForKey:@"temperature_2m_max"];
                                NSArray *mins = [daily objectForKey:@"temperature_2m_min"];
                                NSArray *srs  = [daily objectForKey:@"sunrise"];
                                NSArray *sss  = [daily objectForKey:@"sunset"];
                                if ([maxs isKindOfClass:[NSArray class]] && maxs.count > 0 && [[maxs objectAtIndex:0] isKindOfClass:[NSNumber class]]) {
                                    highC = MAX(tempC, (NSInteger)lround([[maxs objectAtIndex:0] doubleValue]));
                                }
                                if ([mins isKindOfClass:[NSArray class]] && mins.count > 0 && [[mins objectAtIndex:0] isKindOfClass:[NSNumber class]]) {
                                    lowC = MIN(tempC, (NSInteger)lround([[mins objectAtIndex:0] doubleValue]));
                                }
                                if ([srs isKindOfClass:[NSArray class]] && srs.count > 0) {
                                    NSInteger sr = LM18ParseIsoHHMM([srs objectAtIndex:0]);
                                    if (sr >= 0) srHHMM = sr;
                                }
                                if ([sss isKindOfClass:[NSArray class]] && sss.count > 0) {
                                    NSInteger ss = LM18ParseIsoHHMM([sss objectAtIndex:0]);
                                    if (ss >= 0) ssHHMM = ss;
                                }
                            }

                            NSMutableArray *slotsOut = [NSMutableArray array];
                            NSDictionary *hourly = [root objectForKey:@"hourly"];
                            if ([hourly isKindOfClass:[NSDictionary class]]) {
                                NSArray *hTimes = [hourly objectForKey:@"time"];
                                NSArray *hTemps = [hourly objectForKey:@"temperature_2m"];
                                NSArray *hCodes = [hourly objectForKey:@"weather_code"];
                                NSArray *hDays  = [hourly objectForKey:@"is_day"];
                                if ([hTimes isKindOfClass:[NSArray class]] && [hTemps isKindOfClass:[NSArray class]]) {
                                    NSString *curIso = [[cur objectForKey:@"time"] isKindOfClass:[NSString class]] ? [cur objectForKey:@"time"] : nil;
                                    NSUInteger startIdx = 0;
                                    NSInteger curH = 12;
                                    NSInteger curMin = 720;
                                    if (curIso && curIso.length >= 16) {
                                        NSString *pfx = [curIso substringToIndex:13];
                                        curH = [[curIso substringWithRange:NSMakeRange(11, 2)] integerValue];
                                        curMin = curH * 60 + [[curIso substringWithRange:NSMakeRange(14, 2)] integerValue];
                                        for (NSUInteger i = 0; i < hTimes.count; i++) {
                                            NSString *ts = [hTimes objectAtIndex:i];
                                            if ([ts isKindOfClass:[NSString class]] && [ts hasPrefix:pfx]) { startIdx = i; break; }
                                        }
                                    }
                                    NSInteger srH = srHHMM / 100, ssH = ssHHMM / 100;
                                    NSInteger srMin = srH * 60 + (srHHMM % 100);
                                    NSInteger ssMin = ssH * 60 + (ssHHMM % 100);
                                    BOOL insSR = NO, insSS = NO;
                                    NSInteger prevH = curH;
                                    NSUInteger totalH = MIN(hTimes.count, hTemps.count);
                                    for (NSUInteger step = 1; step <= 8 && (startIdx + step) < totalH && slotsOut.count < 6; step++) {
                                        NSUInteger idx = startIdx + step;
                                        NSString *ts = [hTimes objectAtIndex:idx];
                                        NSInteger hh = (curH + (NSInteger)step) % 24;
                                        if ([ts isKindOfClass:[NSString class]] && ts.length >= 13) {
                                            hh = [[ts substringWithRange:NSMakeRange(11, 2)] integerValue];
                                        }
                                        if (!insSS && prevH == ssH && (step > 1 || ssMin > curMin) && slotsOut.count < 6) {
                                            insSS = YES;
                                            NSString *ssLbl = [NSString stringWithFormat:@"%02ld:%02ld", (long)(ssHHMM / 100), (long)(ssHHMM % 100)];
                                            [slotsOut addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                                [NSNumber numberWithInteger:-1], @"hour24",
                                                ssLbl, @"label",
                                                [NSNumber numberWithInteger:tempC], @"tempC",
                                                [NSNumber numberWithInt:condCode], @"condCode",
                                                [NSNumber numberWithBool:NO], @"isSunrise",
                                                [NSNumber numberWithBool:YES], @"isSunset",
                                                nil]];
                                            if (slotsOut.count >= 6) break;
                                        }
                                        if (!insSR && prevH == srH && (step > 1 || srMin > curMin) && slotsOut.count < 6) {
                                            insSR = YES;
                                            NSString *srLbl = [NSString stringWithFormat:@"%02ld:%02ld", (long)(srHHMM / 100), (long)(srHHMM % 100)];
                                            [slotsOut addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                                [NSNumber numberWithInteger:-1], @"hour24",
                                                srLbl, @"label",
                                                [NSNumber numberWithInteger:tempC], @"tempC",
                                                [NSNumber numberWithInt:condCode], @"condCode",
                                                [NSNumber numberWithBool:YES], @"isSunrise",
                                                [NSNumber numberWithBool:NO], @"isSunset",
                                                nil]];
                                            if (slotsOut.count >= 6) break;
                                        }
                                        NSNumber *htN = [hTemps objectAtIndex:idx];
                                        NSInteger htC = [htN isKindOfClass:[NSNumber class]] ? (NSInteger)lround([htN doubleValue]) : tempC;
                                        BOOL hNight = ([hDays isKindOfClass:[NSArray class]] && idx < hDays.count && [[hDays objectAtIndex:idx] isKindOfClass:[NSNumber class]])
                                            ? ([[hDays objectAtIndex:idx] integerValue] == 0) : isNight;
                                        int hwmo = ([hCodes isKindOfClass:[NSArray class]] && idx < hCodes.count && [[hCodes objectAtIndex:idx] isKindOfClass:[NSNumber class]])
                                            ? [[hCodes objectAtIndex:idx] intValue] : curWmo;
                                        [slotsOut addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                            [NSNumber numberWithInteger:hh], @"hour24",
                                            [NSString stringWithFormat:@"%02ld", (long)hh], @"label",
                                            [NSNumber numberWithInteger:htC], @"tempC",
                                            [NSNumber numberWithInt:LM18YahooCodeFromWMO(hwmo, hNight)], @"condCode",
                                            [NSNumber numberWithBool:NO], @"isSunrise",
                                            [NSNumber numberWithBool:NO], @"isSunset",
                                            nil]];
                                        prevH = hh;
                                    }
                                }
                            }

                            payload = [NSDictionary dictionaryWithObjectsAndKeys:
                                cityName, @"cityName",
                                [NSNumber numberWithBool:isLocal], @"isLocal",
                                [NSNumber numberWithDouble:lat], @"lat",
                                [NSNumber numberWithDouble:lon], @"lon",
                                [NSNumber numberWithBool:useCelsius], @"useCelsius",
                                [NSNumber numberWithInteger:tempC], @"tempC",
                                [NSNumber numberWithInteger:highC], @"highC",
                                [NSNumber numberWithInteger:lowC], @"lowC",
                                [NSNumber numberWithInt:condCode], @"condCode",
                                [NSNumber numberWithBool:isNight], @"isNight",
                                [NSNumber numberWithInteger:srHHMM], @"sunriseHHMM",
                                [NSNumber numberWithInteger:ssHHMM], @"sunsetHHMM",
                                [NSNumber numberWithDouble:[[NSDate date] timeIntervalSince1970]], @"updatedAt",
                                slotsOut, @"hourlySlots",
                                nil];
                        }
                    }
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            gLM18OpenMeteoInFlight = NO;
            if (payload) {
                [payload writeToFile:@"/var/mobile/Library/Preferences/com.solidglass.weather18.live.plist" atomically:YES];
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                     CFSTR("com.solidglass.weather18.updated"),
                                                     NULL, NULL, true);
            }
        });
    });
}

static BOOL LM18ReadWeatherData(NSString **outTemp, NSString **outHigh, NSString **outLow, int *outCondCode) {
    // 0. Priority 1: Shared Weather18 Open-Meteo live cache (100% synced with Weather18 app, works without Weather & Stocks!)
    NSDictionary *w18 = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.solidglass.weather18.live.plist"];
    LM18RefreshOpenMeteoSharedCacheIfNeeded(w18);
    if ([w18 isKindOfClass:[NSDictionary class]]) {
        NSNumber *tN = [w18 objectForKey:@"tempC"];
        if ([tN isKindOfClass:[NSNumber class]]) {
            BOOL useC = YES;
            id cObj = [w18 objectForKey:@"useCelsius"];
            if ([cObj respondsToSelector:@selector(boolValue)]) useC = [cObj boolValue];
            NSInteger tVal = [tN integerValue];
            if (!useC) tVal = (NSInteger)lround((double)tVal * 9.0 / 5.0 + 32.0);
            if (outTemp) *outTemp = [NSString stringWithFormat:@"%ld\u00b0", (long)tVal];

            NSNumber *ccN = [w18 objectForKey:@"condCode"];
            if (outCondCode) *outCondCode = [ccN isKindOfClass:[NSNumber class]] ? [ccN intValue] : 30;

            NSNumber *hiN = [w18 objectForKey:@"highC"];
            NSNumber *loN = [w18 objectForKey:@"lowC"];
            if ([hiN isKindOfClass:[NSNumber class]] && [loN isKindOfClass:[NSNumber class]]) {
                NSInteger hVal = [hiN integerValue];
                NSInteger lVal = [loN integerValue];
                if (!useC) {
                    hVal = (NSInteger)lround((double)hVal * 9.0 / 5.0 + 32.0);
                    lVal = (NSInteger)lround((double)lVal * 9.0 / 5.0 + 32.0);
                }
                if (outHigh) *outHigh = [NSString stringWithFormat:@"%ld\u00b0", (long)hVal];
                if (outLow)  *outLow  = [NSString stringWithFormat:@"%ld\u00b0", (long)lVal];
            }
            return YES;
        }
    }

    static BOOL triedDlopen = NO;
    if (!triedDlopen) {
        triedDlopen = YES;
        dlopen("/System/Library/PrivateFrameworks/Weather.framework/Weather", RTLD_LAZY);
    }

    // 1. Ensure tracked Weather.framework City exists & refresh periodically (triggers WeatherX!)
    Class prefsCls = NSClassFromString(@"WeatherPreferences");
    if (prefsCls && [prefsCls respondsToSelector:@selector(sharedPreferences)]) {
        @try {
            LM18WeatherPreferences *prefs = [prefsCls sharedPreferences];
            if (prefs && !gLM18TrackedCity) {
                LM18WeatherCity *c = nil;
                if ([prefs respondsToSelector:@selector(localWeatherCity)]) {
                    c = [prefs localWeatherCity];
                }
                if (!c && [prefs respondsToSelector:@selector(loadSavedCities)]) {
                    NSArray *cities = [prefs loadSavedCities];
                    if (cities && cities.count > 0) c = [cities objectAtIndex:0];
                }
                if (!c && [prefs respondsToSelector:@selector(loadSavedCityAtIndex:)]) {
                    c = [prefs loadSavedCityAtIndex:0];
                }
                gLM18TrackedCity = c;
            }
            CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
            if (gLM18TrackedCity && (now - gLM18LastWeatherUpdateReq > 900.0)) {
                gLM18LastWeatherUpdateReq = now;
                if ([gLM18TrackedCity respondsToSelector:@selector(setAutoUpdate:)]) {
                    [gLM18TrackedCity setAutoUpdate:YES];
                }
                if ([gLM18TrackedCity respondsToSelector:@selector(update)]) {
                    [gLM18TrackedCity update];
                }
            }
            if (gLM18TrackedCity && LM18ExtractFromCityObj(gLM18TrackedCity, outTemp, outHigh, outLow, outCondCode)) {
                return YES;
            }
            if (prefs && [prefs respondsToSelector:@selector(loadSavedCities)]) {
                NSArray *cities = [prefs loadSavedCities];
                for (id c in cities) {
                    if (LM18ExtractFromCityObj((LM18WeatherCity *)c, outTemp, outHigh, outLow, outCondCode)) {
                        gLM18TrackedCity = (LM18WeatherCity *)c;
                        return YES;
                    }
                }
            }
        } @catch (NSException *e) {
        }
    }

    // 2. Fallback: direct disk read from com.apple.weather.plist (instant right after Respring!)
    @try {
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.apple.weather.plist"];
        if (plist) {
            id localW = [plist objectForKey:@"LocalWeather"];
            if ([localW isKindOfClass:[NSDictionary class]]) {
                if (LM18ExtractFromCityDict((NSDictionary *)localW, outTemp, outHigh, outLow, outCondCode)) {
                    return YES;
                }
            }
            id cities = [plist objectForKey:@"Cities"];
            if ([cities isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray *)cities) {
                    if ([item isKindOfClass:[NSDictionary class]]) {
                        if (LM18ExtractFromCityDict((NSDictionary *)item, outTemp, outHigh, outLow, outCondCode)) {
                            return YES;
                        }
                    }
                }
            }
        }
    } @catch (NSException *e) {
    }

    return NO;
}

// ============================================================================
// Ultra-Fast 2-Pass Opaque vImage Frosted Blur (2.5ms on iPhone 4S)
// ============================================================================
static UIImage *LM18BlurBuffer(void *inBuf, void *outBuf, size_t width, size_t height, size_t bytesPerRow, uint32_t kernel) {
    vImage_Buffer src = { inBuf, height, width, bytesPerRow };
    vImage_Buffer dst = { outBuf, height, width, bytesPerRow };

    vImage_Error err = vImageBoxConvolve_ARGB8888(&src, &dst, NULL, 0, 0, kernel, kernel, NULL, kvImageEdgeExtend);
    if (err == kvImageNoError) {
        err = vImageBoxConvolve_ARGB8888(&dst, &src, NULL, 0, 0, kernel, kernel, NULL, kvImageEdgeExtend);
    }

    UIImage *result = nil;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (cs) {
        CGContextRef outCtx = CGBitmapContextCreate(inBuf, width, height, 8, bytesPerRow, cs,
                                                    kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
        if (outCtx) {
            CGImageRef imgRef = CGBitmapContextCreateImage(outCtx);
            if (imgRef) {
                result = [UIImage imageWithCGImage:imgRef];
                CGImageRelease(imgRef);
            }
            CGContextRelease(outCtx);
        }
        CGColorSpaceRelease(cs);
    }
    return result;
}

static UIImage *LM18BlurredImageFromImage(UIImage *image, CGSize targetAspect) {
    if (!image) return nil;
    CGFloat aspect = (targetAspect.width > 1.0f) ? (targetAspect.height / targetAspect.width) : 1.5f;
    size_t width = 56;
    size_t height = (size_t)MAX(56.0f, floorf((float)(56.0f * aspect)));
    size_t bytesPerRow = width * 4;
    size_t bufSize = bytesPerRow * height;

    void *inBuf = calloc(1, bufSize);
    void *outBuf = malloc(bufSize);
    if (!inBuf || !outBuf) {
        if (inBuf) free(inBuf);
        if (outBuf) free(outBuf);
        return nil;
    }

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(inBuf, width, height, 8, bytesPerRow, cs,
                                             kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
    if (!ctx) {
        if (cs) CGColorSpaceRelease(cs);
        free(inBuf);
        free(outBuf);
        return nil;
    }

    CGContextSetRGBFillColor(ctx, 0.08f, 0.08f, 0.11f, 1.0f);
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
    CGContextSetInterpolationQuality(ctx, kCGInterpolationLow);

    CGSize imgSz = image.size;
    CGFloat drawW = (CGFloat)width;
    CGFloat drawH = (CGFloat)height;
    CGFloat drawX = 0.0f;
    CGFloat drawY = 0.0f;
    if (imgSz.width > 0.0f && imgSz.height > 0.0f) {
        CGFloat scale = MAX((CGFloat)width / imgSz.width, (CGFloat)height / imgSz.height);
        drawW = imgSz.width * scale;
        drawH = imgSz.height * scale;
        drawX = ((CGFloat)width - drawW) * 0.5f;
        drawY = ((CGFloat)height - drawH) * 0.5f;
    }
    CGContextDrawImage(ctx, CGRectMake(drawX, drawY, drawW, drawH), image.CGImage);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);

    UIImage *res = LM18BlurBuffer(inBuf, outBuf, width, height, bytesPerRow, 13);
    free(inBuf);
    free(outBuf);
    return res;
}

static UIImage *LM18BlurredLockWallpaper(SBAwayView *awayView, UIView *hideContainer, UIView *hideExpanded, UIView *hideBulletin) {
    UIView *sourceView = awayView ? (awayView.window ? awayView.window : awayView) : nil;
    if (!sourceView) return nil;
    CGSize srcSize = sourceView.bounds.size;
    if (srcSize.width < 100.0f || srcSize.height < 100.0f) return nil;

    BOOL prevC = hideContainer ? hideContainer.hidden : YES;
    BOOL prevE = hideExpanded ? hideExpanded.hidden : YES;
    BOOL prevB = hideBulletin ? hideBulletin.hidden : YES;
    if (hideContainer) hideContainer.hidden = YES;
    if (hideExpanded) hideExpanded.hidden = YES;
    if (hideBulletin) hideBulletin.hidden = YES;

    size_t width = 56;
    size_t height = (size_t)MAX(56.0f, floorf((float)(56.0f * (srcSize.height / srcSize.width))));
    size_t bytesPerRow = width * 4;
    size_t bufSize = bytesPerRow * height;

    void *inBuf = calloc(1, bufSize);
    void *outBuf = malloc(bufSize);
    UIImage *res = nil;

    if (inBuf && outBuf) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        if (cs) {
            CGContextRef ctx = CGBitmapContextCreate(inBuf, width, height, 8, bytesPerRow, cs,
                                                     kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
            if (ctx) {
                CGContextSetRGBFillColor(ctx, 0.08f, 0.09f, 0.12f, 1.0f);
                CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
                CGContextTranslateCTM(ctx, 0.0f, (CGFloat)height);
                CGContextScaleCTM(ctx, (CGFloat)width / srcSize.width, -((CGFloat)height / srcSize.height));
                [sourceView.layer renderInContext:ctx];
                CGContextRelease(ctx);
                res = LM18BlurBuffer(inBuf, outBuf, width, height, bytesPerRow, 13);
            }
            CGColorSpaceRelease(cs);
        }
    }

    if (inBuf) free(inBuf);
    if (outBuf) free(outBuf);

    if (hideContainer) hideContainer.hidden = prevC;
    if (hideExpanded) hideExpanded.hidden = prevE;
    if (hideBulletin) hideBulletin.hidden = prevB;
    return res;
}

static UIColor *LM18AverageColorFromImage(UIImage *image) {
    if (!image || !image.CGImage) return [UIColor colorWithWhite:0.12f alpha:1.0f];
    unsigned char rgba[4] = { 24, 24, 30, 255 };
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (!cs) return [UIColor colorWithWhite:0.12f alpha:1.0f];
    CGContextRef ctx = CGBitmapContextCreate(rgba, 1, 1, 8, 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    if (ctx) {
        CGContextSetInterpolationQuality(ctx, kCGInterpolationLow);
        CGContextDrawImage(ctx, CGRectMake(0.0f, 0.0f, 1.0f, 1.0f), image.CGImage);
        CGContextRelease(ctx);
    }
    CGColorSpaceRelease(cs);
    return [UIColor colorWithRed:((CGFloat)rgba[0] / 255.0f)
                           green:((CGFloat)rgba[1] / 255.0f)
                            blue:((CGFloat)rgba[2] / 255.0f)
                           alpha:1.0f];
}

// ============================================================================
// Live User Theme Preferences (/var/mobile/Library/Preferences/com.solidglass.lockmusic18.plist)
// ============================================================================
static UIColor *gLM18ClockColor = nil;
static UIColor *gLM18WidgetColor = nil;
static CGFloat gLM18ClockAlpha = 0.97f;
static CGFloat gLM18ClockPlumpness = 0.0f;
static BOOL gLM18UseCircleWidgets = NO;
static BOOL gLM18UseGridControlCenter = YES;

static UIColor *LM18ColorFromHexString(NSString *hex) {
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
    CGFloat r = (CGFloat)((rgb >> 16) & 0xFF) / 255.0f;
    CGFloat g = (CGFloat)((rgb >> 8) & 0xFF) / 255.0f;
    CGFloat b = (CGFloat)(rgb & 0xFF) / 255.0f;
    return [UIColor colorWithRed:r green:g blue:b alpha:1.0f];
}

static void LM18ReloadUserPreferences(void) {
    NSString *plistPath = @"/var/mobile/Library/Preferences/com.solidglass.lockmusic18.plist";
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:plistPath];

    NSString *clockPreset = [prefs objectForKey:@"clockColorPreset"];
    NSString *clockHex = [prefs objectForKey:@"clockCustomHex"];
    UIColor *clkColor = nil;
    if ([clockPreset isKindOfClass:[NSString class]] && [clockPreset isEqualToString:@"custom"]) {
        clkColor = LM18ColorFromHexString(clockHex);
    } else if ([clockPreset isKindOfClass:[NSString class]] && clockPreset.length > 0) {
        clkColor = LM18ColorFromHexString(clockPreset);
    }
    gLM18ClockColor = clkColor ? clkColor : [UIColor whiteColor];

    id alphaObj = [prefs objectForKey:@"clockAlpha"];
    if ([alphaObj isKindOfClass:[NSNumber class]]) {
        gLM18ClockAlpha = MAX(0.50f, MIN(1.0f, [(NSNumber *)alphaObj floatValue]));
    } else {
        gLM18ClockAlpha = 0.97f;
    }

    id plumpObj = [prefs objectForKey:@"clockPlumpness"];
    if ([plumpObj isKindOfClass:[NSNumber class]]) {
        gLM18ClockPlumpness = MAX(0.0f, MIN(1.0f, [(NSNumber *)plumpObj floatValue]));
    } else {
        gLM18ClockPlumpness = 0.0f;
    }

    NSString *widPreset = [prefs objectForKey:@"widgetColorPreset"];
    NSString *widHex = [prefs objectForKey:@"widgetCustomHex"];
    UIColor *widColor = nil;
    if (![widPreset isKindOfClass:[NSString class]] || widPreset.length == 0 || [widPreset isEqualToString:@"sync"]) {
        widColor = gLM18ClockColor;
    } else if ([widPreset isEqualToString:@"custom"]) {
        widColor = LM18ColorFromHexString(widHex);
    } else {
        widColor = LM18ColorFromHexString(widPreset);
    }
    gLM18WidgetColor = widColor ? widColor : gLM18ClockColor;

    NSString *rightStyle = [prefs objectForKey:@"rightWidgetStyle"];
    gLM18UseCircleWidgets = ([rightStyle isKindOfClass:[NSString class]] && [rightStyle isEqualToString:@"twoCircles"]);

    NSString *ccStyle = [prefs objectForKey:@"controlCenterStyle"];
    gLM18UseGridControlCenter = !([ccStyle isKindOfClass:[NSString class]] && [ccStyle isEqualToString:@"classic"]);
}

static BOOL LM18ShouldUseCircleWidgets(void) {
    if (!gLM18ClockColor) LM18ReloadUserPreferences();
    return gLM18UseCircleWidgets;
}

static BOOL LM18ShouldUseGridControlCenter(void) {
    if (!gLM18ClockColor) LM18ReloadUserPreferences();
    return gLM18UseGridControlCenter;
}

static BOOL LM18UseBottomEdgeControlCenter(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.solidglass.ios18suite.plist"];
    if (![d isKindOfClass:[NSDictionary class]]) return NO;
    id sw = [d objectForKey:@"enableSwitcher"];
    BOOL swOn = (sw && [sw respondsToSelector:@selector(boolValue)]) ? [sw boolValue] : YES;
    return !swOn;
}

static UIColor *LM18CurrentClockColor(CGFloat alphaMult) {
    if (!gLM18ClockColor) LM18ReloadUserPreferences();
    return [gLM18ClockColor colorWithAlphaComponent:MAX(0.15f, MIN(1.0f, gLM18ClockAlpha * alphaMult))];
}

static UIColor *LM18CurrentWidgetColor(CGFloat alphaMult) {
    if (!gLM18WidgetColor) LM18ReloadUserPreferences();
    return [gLM18WidgetColor colorWithAlphaComponent:MAX(0.15f, MIN(1.0f, alphaMult))];
}

// ============================================================================
// Crisp Retina @2x CoreGraphics Vector Icons
// ============================================================================
static UIImage *LM18PadlockIconImageWithColor(UIColor *tint) {
    UIColor *c = tint ? tint : [UIColor whiteColor];
    CGSize sz = CGSizeMake(14.0f, 17.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [c setFill];
    [c setStroke];

    CGContextSetLineWidth(ctx, 1.85f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGMutablePathRef sh = CGPathCreateMutable();
    CGPathMoveToPoint(sh, NULL, 4.0f, 8.2f);
    CGPathAddLineToPoint(sh, NULL, 4.0f, 5.2f);
    CGPathAddArc(sh, NULL, 7.0f, 5.2f, 3.0f, (CGFloat)M_PI, 0.0f, false);
    CGPathAddLineToPoint(sh, NULL, 10.0f, 8.2f);
    CGContextAddPath(ctx, sh);
    CGContextStrokePath(ctx);
    CGPathRelease(sh);

    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.0f, 7.6f, 10.0f, 8.0f) cornerRadius:2.0f] fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18PadlockIconImage(void) {
    static UIImage *img = nil;
    if (!img) {
        img = LM18PadlockIconImageWithColor([UIColor whiteColor]);
    }
    return img;
}

static UIImage *LM18FlashlightIconImage(UIColor *tint) {
    CGSize sz = CGSizeMake(22.0f, 24.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [tint setFill];

    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(6.5f, 3.0f, 9.0f, 3.2f) cornerRadius:1.0f] fill];
    CGMutablePathRef neck = CGPathCreateMutable();
    CGPathMoveToPoint(neck, NULL, 6.8f, 6.8f);
    CGPathAddLineToPoint(neck, NULL, 15.2f, 6.8f);
    CGPathAddLineToPoint(neck, NULL, 13.6f, 9.8f);
    CGPathAddLineToPoint(neck, NULL, 8.4f, 9.8f);
    CGPathCloseSubpath(neck);
    CGContextAddPath(ctx, neck);
    CGContextFillPath(ctx);
    CGPathRelease(neck);
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(8.4f, 9.4f, 5.2f, 11.4f) cornerRadius:1.5f] fill];
    CGContextSetBlendMode(ctx, kCGBlendModeClear);
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(10.1f, 12.2f, 1.8f, 3.6f) cornerRadius:0.9f] fill];

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18CameraIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(24.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor whiteColor] setFill];

    CGMutablePathRef top = CGPathCreateMutable();
    CGPathMoveToPoint(top, NULL, 8.0f, 5.2f);
    CGPathAddLineToPoint(top, NULL, 9.6f, 2.8f);
    CGPathAddLineToPoint(top, NULL, 14.4f, 2.8f);
    CGPathAddLineToPoint(top, NULL, 16.0f, 5.2f);
    CGPathCloseSubpath(top);
    CGContextAddPath(ctx, top);
    CGContextFillPath(ctx);
    CGPathRelease(top);

    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.5f, 5.0f, 19.0f, 12.5f) cornerRadius:2.6f] fill];
    CGContextSetBlendMode(ctx, kCGBlendModeClear);
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.2f, 7.4f, 7.6f, 7.6f)] fill];
    CGContextSetBlendMode(ctx, kCGBlendModeNormal);
    [[UIColor whiteColor] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.7f, 8.9f, 4.6f, 4.6f)] fill];

    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18BatteryBoltIconImage(BOOL charging) {
    UIColor *tint = LM18CurrentWidgetColor(1.0f);
    CGSize sz = CGSizeMake(16.0f, 12.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [tint setStroke];
    [tint setFill];

    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.0f, 2.0f, 11.5f, 8.0f) cornerRadius:2.0f];
    body.lineWidth = 1.2f;
    [body stroke];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(13.2f, 4.3f, 1.6f, 3.4f) cornerRadius:0.7f] fill];

    if (charging) {
        [[UIColor colorWithRed:0.25f green:0.86f blue:0.44f alpha:1.0f] setFill];
        CGMutablePathRef bolt = CGPathCreateMutable();
        CGPathMoveToPoint(bolt, NULL, 7.6f, 3.0f);
        CGPathAddLineToPoint(bolt, NULL, 4.8f, 6.2f);
        CGPathAddLineToPoint(bolt, NULL, 6.8f, 6.2f);
        CGPathAddLineToPoint(bolt, NULL, 6.0f, 9.2f);
        CGPathAddLineToPoint(bolt, NULL, 9.0f, 5.7f);
        CGPathAddLineToPoint(bolt, NULL, 7.0f, 5.7f);
        CGPathCloseSubpath(bolt);
        CGContextAddPath(ctx, bolt);
        CGContextFillPath(ctx);
        CGPathRelease(bolt);
    } else {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.6f, 3.5f, 7.2f, 5.0f) cornerRadius:1.0f] fill];
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18WeatherIconForCode(int code) {
    UIColor *tint = LM18CurrentWidgetColor(1.0f);
    CGSize sz = CGSizeMake(18.0f, 15.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [tint setFill];
    [tint setStroke];

    BOOL isRain = ((code >= 5 && code <= 18) || code == 35 || (code >= 37 && code <= 47));
    BOOL isSunny = (code == 32 || code == 34 || code == 36);
    BOOL isNight = (code == 31 || code == 33 || code == 29);

    if (isSunny) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(5.0f, 3.5f, 8.0f, 8.0f)] fill];
        CGContextSetLineWidth(ctx, 1.3f);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        for (int i = 0; i < 8; i++) {
            double a = (double)i * (M_PI / 4.0);
            CGContextMoveToPoint(ctx, 9.0f + (CGFloat)(5.3 * cos(a)), 7.5f + (CGFloat)(5.3 * sin(a)));
            CGContextAddLineToPoint(ctx, 9.0f + (CGFloat)(6.8 * cos(a)), 7.5f + (CGFloat)(6.8 * sin(a)));
        }
        CGContextStrokePath(ctx);
    } else if (isNight) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(4.0f, 2.0f, 10.0f, 10.0f)] fill];
        CGContextSetBlendMode(ctx, kCGBlendModeClear);
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(7.2f, 1.0f, 9.0f, 9.0f)] fill];
    } else {
        CGFloat cy = isRain ? 0.0f : 1.8f;
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(5.5f, 2.0f + cy, 6.5f, 6.5f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(2.8f, 4.4f + cy, 5.2f, 5.2f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.5f, 4.6f + cy, 5.2f, 5.0f)] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4.2f, 5.6f + cy, 9.2f, 4.0f) cornerRadius:2.0f] fill];
        if (isRain) {
            CGContextSetLineWidth(ctx, 1.25f);
            CGContextSetLineCap(ctx, kCGLineCapRound);
            CGFloat xs[3] = { 5.8f, 9.0f, 12.2f };
            for (int i = 0; i < 3; i++) {
                CGContextMoveToPoint(ctx, xs[i], 11.2f);
                CGContextAddLineToPoint(ctx, xs[i] - 0.8f, 13.8f);
            }
            CGContextStrokePath(ctx);
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static NSString *LM18WeatherConditionTextForCode(int code) {
    BOOL vi = LM18IsVietnamese();
    if (code >= 0 && code <= 2) return vi ? @"B\u00e3o" : @"Storm";
    if (code == 3 || code == 4 || (code >= 37 && code <= 39) || code == 45 || code == 47) {
        return vi ? @"C\u00f3 gi\u00f4ng" : @"Thunderstorms";
    }
    if ((code >= 5 && code <= 7) || (code >= 13 && code <= 18) || code == 35 || (code >= 41 && code <= 43) || code == 46) {
        return vi ? @"C\u00f3 tuy\u1ebft" : @"Snow";
    }
    if (code == 8 || code == 9) return vi ? @"M\u01b0a ph\u00f9n" : @"Drizzle";
    if ((code >= 10 && code <= 12) || code == 40) return vi ? @"C\u00f3 m\u01b0a" : @"Rain";
    if (code == 19) return vi ? @"C\u00f3 b\u1ee5i" : @"Dust";
    if (code >= 20 && code <= 22) return vi ? @"S\u01b0\u01a1ng m\u00f9" : @"Foggy";
    if (code == 23 || code == 24) return vi ? @"C\u00f3 gi\u00f3" : @"Windy";
    if (code == 25) return vi ? @"Tr\u1eddi l\u1ea1nh" : @"Cold";
    if (code == 26) return vi ? @"Nhi\u1ec1u m\u00e2y" : @"Cloudy";
    if (code == 27 || code == 28 || code == 29 || code == 30 || code == 44) {
        return vi ? @"C\u00f3 m\u00e2y" : @"Partly Cloudy";
    }
    if (code == 31 || code == 33) return vi ? @"Tr\u1eddi quang" : @"Clear";
    if (code == 32 || code == 34) return vi ? @"Tr\u1eddi n\u1eafng" : @"Sunny";
    if (code == 36) return vi ? @"Tr\u1eddi n\u00f3ng" : @"Hot";
    return vi ? @"C\u00f3 m\u00e2y" : @"Cloudy";
}

static UIImage *LM18PlayIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(24.0f, 26.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 2.4f);

    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 4.5f, 3.0f);
    CGPathAddLineToPoint(path, NULL, 21.0f, 13.0f);
    CGPathAddLineToPoint(path, NULL, 4.5f, 23.0f);
    CGPathCloseSubpath(path);
    CGContextAddPath(ctx, path);
    CGContextDrawPath(ctx, kCGPathFillStroke);
    CGPathRelease(path);

    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18PauseIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(24.0f, 26.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    [[UIColor whiteColor] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.5f, 2.5f, 6.2f, 21.0f) cornerRadius:2.2f] fill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(14.3f, 2.5f, 6.2f, 21.0f) cornerRadius:2.2f] fill];
    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18DoubleTriangleIcon(BOOL forward) {
    CGSize sz = CGSizeMake(30.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 2.0f);

    if (forward) {
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, 3.0f, 3.0f);
        CGPathAddLineToPoint(p1, NULL, 14.5f, 10.0f);
        CGPathAddLineToPoint(p1, NULL, 3.0f, 17.0f);
        CGPathCloseSubpath(p1);
        CGContextAddPath(ctx, p1);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, 15.5f, 3.0f);
        CGPathAddLineToPoint(p2, NULL, 27.0f, 10.0f);
        CGPathAddLineToPoint(p2, NULL, 15.5f, 17.0f);
        CGPathCloseSubpath(p2);
        CGContextAddPath(ctx, p2);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p2);
    } else {
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, 14.5f, 3.0f);
        CGPathAddLineToPoint(p1, NULL, 3.0f, 10.0f);
        CGPathAddLineToPoint(p1, NULL, 14.5f, 17.0f);
        CGPathCloseSubpath(p1);
        CGContextAddPath(ctx, p1);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, 27.0f, 3.0f);
        CGPathAddLineToPoint(p2, NULL, 15.5f, 10.0f);
        CGPathAddLineToPoint(p2, NULL, 27.0f, 17.0f);
        CGPathCloseSubpath(p2);
        CGContextAddPath(ctx, p2);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p2);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18PrevIconImage(void) {
    static UIImage *img = nil;
    if (!img) img = LM18DoubleTriangleIcon(NO);
    return img;
}

static UIImage *LM18NextIconImage(void) {
    static UIImage *img = nil;
    if (!img) img = LM18DoubleTriangleIcon(YES);
    return img;
}

static UIImage *LM18AirPlayIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(22.0f, 22.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetLineCap(ctx, kCGLineCapRound);

    CGPoint center = CGPointMake(11.0f, 11.2f);
    CGFloat startA = (CGFloat)(M_PI * 0.72);
    CGFloat endA   = (CGFloat)(M_PI * 2.28);

    CGFloat radii[3] = { 8.4f, 5.6f, 2.8f };
    for (int i = 0; i < 3; i++) {
        CGContextSetLineWidth(ctx, 1.45f);
        CGContextAddArc(ctx, center.x, center.y, radii[i], startA, endA, 0);
        CGContextStrokePath(ctx);
    }
    CGContextFillEllipseInRect(ctx, CGRectMake(center.x - 1.1f, center.y - 1.1f, 2.2f, 2.2f));

    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.0f);
    CGMutablePathRef tri = CGPathCreateMutable();
    CGPathMoveToPoint(tri, NULL, 11.0f, 13.8f);
    CGPathAddLineToPoint(tri, NULL, 15.2f, 19.2f);
    CGPathAddLineToPoint(tri, NULL, 6.8f, 19.2f);
    CGPathCloseSubpath(tri);
    CGContextAddPath(ctx, tri);
    CGContextDrawPath(ctx, kCGPathFillStroke);
    CGPathRelease(tri);

    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18SpeakerIconImage(BOOL loud) {
    CGSize sz = CGSizeMake(18.0f, 16.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineCap(ctx, kCGLineCapRound);

    CGMutablePathRef spk = CGPathCreateMutable();
    CGPathMoveToPoint(spk, NULL, 2.0f, 6.0f);
    CGPathAddLineToPoint(spk, NULL, 5.2f, 6.0f);
    CGPathAddLineToPoint(spk, NULL, 9.0f, 2.8f);
    CGPathAddLineToPoint(spk, NULL, 9.0f, 13.2f);
    CGPathAddLineToPoint(spk, NULL, 5.2f, 10.0f);
    CGPathAddLineToPoint(spk, NULL, 2.0f, 10.0f);
    CGPathCloseSubpath(spk);
    CGContextAddPath(ctx, spk);
    CGContextFillPath(ctx);
    CGPathRelease(spk);

    if (loud) {
        CGContextSetLineWidth(ctx, 1.35f);
        CGContextAddArc(ctx, 9.5f, 8.0f, 3.2f, (CGFloat)(-M_PI * 0.32), (CGFloat)(M_PI * 0.32), 0);
        CGContextStrokePath(ctx);
        CGContextAddArc(ctx, 9.5f, 8.0f, 5.8f, (CGFloat)(-M_PI * 0.36), (CGFloat)(M_PI * 0.36), 0);
        CGContextStrokePath(ctx);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18PlaceholderArtworkImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(96.0f, 96.0f);
    UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[8] = { 0.24f, 0.25f, 0.30f, 1.0f, 0.12f, 0.13f, 0.17f, 1.0f };
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    [[UIColor colorWithWhite:1.0f alpha:0.65f] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(25.0f, 59.0f, 16.0f, 12.0f)] fill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(51.0f, 54.0f, 16.0f, 12.0f)] fill];
    [[UIBezierPath bezierPathWithRect:CGRectMake(38.0f, 27.0f, 3.5f, 36.0f)] fill];
    [[UIBezierPath bezierPathWithRect:CGRectMake(64.0f, 22.0f, 3.5f, 36.0f)] fill];

    CGMutablePathRef beam = CGPathCreateMutable();
    CGPathMoveToPoint(beam, NULL, 38.0f, 27.0f);
    CGPathAddLineToPoint(beam, NULL, 67.5f, 21.5f);
    CGPathAddLineToPoint(beam, NULL, 67.5f, 29.0f);
    CGPathAddLineToPoint(beam, NULL, 38.0f, 34.5f);
    CGPathCloseSubpath(beam);
    CGContextAddPath(ctx, beam);
    CGContextFillPath(ctx);
    CGPathRelease(beam);

    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

// ============================================================================
// Interactive Modern iOS Pill Slider
// ============================================================================
@interface LM18PillSlider : UIControl
@property (nonatomic, assign) float value;
@property (nonatomic, assign) BOOL isDragging;
@property (nonatomic, assign) BOOL dragOnly;
@property (nonatomic, assign) BOOL didDrag;
@property (nonatomic, assign) CGFloat dragStartX;
@property (nonatomic, assign) float dragStartValue;
@property (nonatomic, strong) UIView *trackView;
@property (nonatomic, strong) UIView *fillView;
- (void)setValue:(float)value animated:(BOOL)animated;
@end

@implementation LM18PillSlider

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = YES;
        self.clipsToBounds = NO;

        self.trackView = [[UIView alloc] initWithFrame:CGRectZero];
        self.trackView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.24f];
        self.trackView.clipsToBounds = YES;
        self.trackView.userInteractionEnabled = NO;
        [self addSubview:self.trackView];

        self.fillView = [[UIView alloc] initWithFrame:CGRectZero];
        self.fillView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
        self.fillView.userInteractionEnabled = NO;
        [self.trackView addSubview:self.fillView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateBarGeometry];
}

- (void)updateBarGeometry {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat barH = self.isDragging ? 8.5f : 5.5f;
    CGFloat barY = floorf((float)((h - barH) * 0.5f));
    self.trackView.frame = CGRectMake(0.0f, barY, w, barH);
    self.trackView.layer.cornerRadius = barH * 0.5f;

    CGFloat clamped = MAX(0.0f, MIN(1.0f, self.value));
    self.fillView.frame = CGRectMake(0.0f, 0.0f, w * clamped, barH);
    self.fillView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:(self.isDragging ? 0.96f : 0.78f)];
}

- (void)setValue:(float)value {
    [self setValue:value animated:NO];
}

- (void)setValue:(float)value animated:(BOOL)animated {
    _value = MAX(0.0f, MIN(1.0f, value));
    if (animated) {
        [UIView animateWithDuration:0.12 animations:^{
            [self updateBarGeometry];
        }];
    } else {
        [self updateBarGeometry];
    }
}

- (void)updateValueFromTouch:(UITouch *)touch {
    CGFloat w = MAX(1.0f, self.bounds.size.width);
    CGPoint pt = [touch locationInView:self];
    _value = MAX(0.0f, MIN(1.0f, (float)(pt.x / w)));
    [self updateBarGeometry];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    LM18RestartLockScreenDimTimer();
    self.didDrag = NO;
    if (self.dragOnly) {
        self.dragStartX = touch ? [touch locationInView:self].x : 0.0f;
        self.dragStartValue = _value;
        return YES;
    }
    self.isDragging = YES;
    [UIView animateWithDuration:0.14 animations:^{
        [self updateBarGeometry];
    }];
    [self updateValueFromTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (self.dragOnly) {
        if (!touch) return YES;
        CGFloat curX = [touch locationInView:self].x;
        CGFloat dx = curX - self.dragStartX;
        if (!self.didDrag) {
            if (fabsf((float)dx) < 4.0f) return YES;
            self.didDrag = YES;
            self.isDragging = YES;
            [UIView animateWithDuration:0.14 animations:^{
                [self updateBarGeometry];
            }];
        }
        CGFloat w = MAX(1.0f, self.bounds.size.width);
        _value = MAX(0.0f, MIN(1.0f, self.dragStartValue + (float)(dx / w)));
        [self updateBarGeometry];
        [self sendActionsForControlEvents:UIControlEventValueChanged];
        return YES;
    }
    [self updateValueFromTouch:touch];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    LM18RestartLockScreenDimTimer();
    if (self.dragOnly) {
        if (self.didDrag && touch) {
            CGFloat w = MAX(1.0f, self.bounds.size.width);
            CGFloat dx = [touch locationInView:self].x - self.dragStartX;
            _value = MAX(0.0f, MIN(1.0f, self.dragStartValue + (float)(dx / w)));
            [self updateBarGeometry];
        }
        self.isDragging = NO;
        [UIView animateWithDuration:0.18 animations:^{
            [self updateBarGeometry];
        }];
        return;
    }
    if (touch) [self updateValueFromTouch:touch];
    self.isDragging = NO;
    [UIView animateWithDuration:0.18 animations:^{
        [self updateBarGeometry];
    }];
    // Note: UIControl dispatches UIControlEventTouchUpInside / TouchUpOutside natively right after this returns!
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    if (self.dragOnly && self.didDrag) {
        _value = self.dragStartValue;
        [self sendActionsForControlEvents:UIControlEventValueChanged];
    }
    self.didDrag = NO;
    self.isDragging = NO;
    [UIView animateWithDuration:0.18 animations:^{
        [self updateBarGeometry];
    }];
}

@end

// ============================================================================
// 6-Bar Live Animated Audio Waveform
// ============================================================================
@interface LM18WaveformView : UIView
@property (nonatomic, strong) NSMutableArray *bars;
@property (nonatomic, strong) NSTimer *animTimer;
@property (nonatomic, assign) BOOL animating;
@property (nonatomic, assign) NSUInteger tick;
- (void)setAnimating:(BOOL)animating;
@end

@implementation LM18WaveformView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.bars = [NSMutableArray arrayWithCapacity:6];
        for (int i = 0; i < 6; i++) {
            UIView *bar = [[UIView alloc] initWithFrame:CGRectZero];
            bar.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.60f];
            bar.layer.cornerRadius = 1.0f;
            [self addSubview:bar];
            [self.bars addObject:bar];
        }
        [self applyStaticHeightsAnimated:NO];
    }
    return self;
}

- (void)dealloc {
    [self.animTimer invalidate];
    self.animTimer = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.animating) [self applyStaticHeightsAnimated:NO];
}

- (void)applyHeights:(const CGFloat *)fracs animated:(BOOL)animated {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat barW = 2.0f;
    CGFloat gap = 2.0f;
    CGFloat totalW = 6.0f * barW + 5.0f * gap;
    CGFloat startX = floorf((float)((w - totalW) * 0.5f));

    void (^apply)(void) = ^{
        for (NSUInteger i = 0; i < self.bars.count && i < 6; i++) {
            UIView *bar = [self.bars objectAtIndex:i];
            CGFloat bh = MAX(3.0f, floorf((float)(h * fracs[i])));
            CGFloat by = floorf((float)((h - bh) * 0.5f));
            bar.frame = CGRectMake(startX + (CGFloat)i * (barW + gap), by, barW, bh);
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.18
                              delay:0.0
                            options:(UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState)
                         animations:apply
                         completion:nil];
    } else {
        apply();
    }
}

- (void)applyStaticHeightsAnimated:(BOOL)animated {
    static const CGFloat rest[6] = { 0.26f, 0.48f, 0.72f, 0.54f, 0.36f, 0.24f };
    [self applyHeights:rest animated:animated];
}

- (void)onTick {
    self.tick = self.tick + 1;
    static const CGFloat envelope[6] = { 0.55f, 0.85f, 1.00f, 0.92f, 0.78f, 0.50f };
    CGFloat h[6];
    for (int i = 0; i < 6; i++) {
        double phase = (double)self.tick * (0.95 + (double)i * 0.37) + (double)i * 1.4;
        CGFloat wave = 0.30f + 0.70f * (CGFloat)(0.5 + 0.5 * sin(phase));
        h[i] = MAX(0.22f, MIN(1.0f, wave * envelope[i]));
    }
    [self applyHeights:h animated:YES];
}

- (void)setAnimating:(BOOL)animating {
    if (_animating == animating && (!animating || (self.animTimer && [self.animTimer isValid]))) return;
    _animating = animating;
    if (animating) {
        [self.animTimer invalidate];
        self.animTimer = [NSTimer timerWithTimeInterval:0.20
                                                 target:self
                                               selector:@selector(onTick)
                                               userInfo:nil
                                                repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:self.animTimer forMode:NSRunLoopCommonModes];
        [self onTick];
    } else {
        [self.animTimer invalidate];
        self.animTimer = nil;
        [self applyStaticHeightsAnimated:YES];
    }
}

@end

// ============================================================================
// Fast 60fps iOS 18 Lock Screen Header (Zero Offscreen Layer Shadows!)
// ============================================================================
@interface LM18ClockHeaderView : UIView
@property (nonatomic, strong) UIImageView *padlockView;
@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UIImageView *h0View;
@property (nonatomic, strong) UIImageView *h1View;
@property (nonatomic, strong) UIImageView *m0View;
@property (nonatomic, strong) UIImageView *m1View;
@property (nonatomic, copy) NSString *h0Text;
@property (nonatomic, copy) NSString *h1Text;
@property (nonatomic, copy) NSString *m0Text;
@property (nonatomic, copy) NSString *m1Text;
@property (nonatomic, strong) UIView *colonTopDot;
@property (nonatomic, strong) UIView *colonBotDot;
- (void)updateClockAndDate;
- (void)applyThemeColors;
@end

static NSString *LM18LoadCustomClockFontName(void) {
    static BOOL triedLoad = NO;
    static NSString *cachedPSName = nil;
    if (triedLoad) return cachedPSName;
    triedLoad = YES;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *appSupDir = @"/Library/Application Support/LockMusic18";
    NSString *chosenPath = nil;

    // 1. Check /Library/Application Support/LockMusic18/ (preferred & .deb layout path)
    NSArray *preferredNames = [NSArray arrayWithObjects:
        @"LockClock.otf", @"LockClock.ttf",
        @"SFSoftTime.otf", @"SFSoftTime.ttf",
        @"SF-Pro-Rounded-Semibold.otf", @"SF-Pro-Rounded-Bold.otf",
        @"SF-Pro-Display-Bold.otf", @"SF-Pro-Display-Semibold.otf", nil];
    for (NSString *name in preferredNames) {
        NSString *p = [appSupDir stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:p]) {
            chosenPath = p;
            break;
        }
    }
    if (!chosenPath) {
        NSArray *items = [fm contentsOfDirectoryAtPath:appSupDir error:nil];
        for (NSString *name in items) {
            NSString *low = [name lowercaseString];
            if ([low hasSuffix:@".otf"] || [low hasSuffix:@".ttf"]) {
                chosenPath = [appSupDir stringByAppendingPathComponent:name];
                break;
            }
        }
    }

    // 2. Also check /var/mobile/Documents/LockClock.(otf|ttf) for quick iFile/3uTools drop-in!
    if (!chosenPath) {
        NSArray *docPaths = [NSArray arrayWithObjects:
            @"/var/mobile/Documents/LockClock.otf",
            @"/var/mobile/Documents/LockClock.ttf", nil];
        for (NSString *p in docPaths) {
            if ([fm fileExistsAtPath:p]) {
                chosenPath = p;
                break;
            }
        }
    }

    if (!chosenPath) return nil;

    NSData *fontData = [NSData dataWithContentsOfFile:chosenPath options:NSDataReadingMappedIfSafe error:nil];
    if (!fontData || fontData.length < 128) return nil;

    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)fontData);
    if (!provider) return nil;
    CGFontRef cgFont = CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    if (!cgFont) return nil;

    CFErrorRef err = NULL;
    CTFontManagerRegisterGraphicsFont(cgFont, &err);
    if (err) CFRelease(err);

    CFStringRef psRef = CGFontCopyPostScriptName(cgFont);
    CGFontRelease(cgFont);
    if (psRef) {
        cachedPSName = [(__bridge_transfer NSString *)psRef copy];
    }
    return cachedPSName;
}

@implementation LM18ClockHeaderView

- (UIFont *)clockDigitFontForSize:(CGFloat)size {
    // 1. Prefer user-supplied SF Pro Soft / SF Pro Rounded / SF Pro Display static font!
    NSString *customName = LM18LoadCustomClockFontName();
    if (customName.length > 0) {
        UIFont *cf = [UIFont fontWithName:customName size:size];
        if (cf) return cf;
    }
    // 2. Fallback: AvenirNext-DemiBold (built into iOS 6)
    UIFont *f = [UIFont fontWithName:@"AvenirNext-DemiBold" size:size];
    if (!f) f = [UIFont fontWithName:@"HelveticaNeue-Medium" size:size];
    if (!f) f = [UIFont boldSystemFontOfSize:size];
    return f;
}

- (UIImageView *)makeDigitImageView {
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
    iv.backgroundColor = [UIColor clearColor];
    iv.contentMode = UIViewContentModeCenter;
    iv.userInteractionEnabled = NO;
    return iv;
}

- (UIImage *)renderFlatSolidDigit:(NSString *)digit font:(UIFont *)font solidColor:(UIColor *)solidColor plumpness:(CGFloat)plumpness boxHeight:(CGFloat)boxH {
    NSString *s = (digit.length > 0) ? digit : @"0";
    CGSize tSz = [s sizeWithFont:font];
    CGFloat imgW = ceilf((float)tSz.width) + 20.0f;
    CGFloat imgH = MAX(boxH, ceilf((float)tSz.height) + 12.0f);
    CGSize sz = CGSizeMake(imgW, imgH);

    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGPoint drawPt = CGPointMake((imgW - tSz.width) * 0.5f, (imgH - tSz.height) * 0.5f);

    // Flatten stroke + fill inside a single opaque transparency layer -> 100% solid flat color, ZERO inner outline!
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0f, 1.0f), 1.5f, [UIColor colorWithWhite:0.0f alpha:0.24f].CGColor);
    CGContextBeginTransparencyLayer(ctx, NULL);
    UIColor *opaqueColor = [solidColor colorWithAlphaComponent:1.0f];
    [opaqueColor setFill];
    [opaqueColor setStroke];
    if (plumpness > 0.01f) {
        CGContextSetLineWidth(ctx, plumpness * 5.2f);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetTextDrawingMode(ctx, kCGTextFillStroke);
        [s drawAtPoint:drawPt withFont:font];
    } else {
        CGContextSetTextDrawingMode(ctx, kCGTextFill);
        [s drawAtPoint:drawPt withFont:font];
    }
    CGContextEndTransparencyLayer(ctx);

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;

        self.padlockView = [[UIImageView alloc] initWithImage:LM18PadlockIconImage()];
        self.padlockView.contentMode = UIViewContentModeCenter;
        [self addSubview:self.padlockView];

        UIColor *textShadow = [UIColor colorWithWhite:0.0f alpha:0.24f];

        self.dateLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.dateLabel.backgroundColor = [UIColor clearColor];
        self.dateLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.96f];
        self.dateLabel.shadowColor = textShadow;
        self.dateLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.dateLabel.textAlignment = NSTextAlignmentCenter;
        self.dateLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:15.5f];
        if (!self.dateLabel.font) self.dateLabel.font = [UIFont boldSystemFontOfSize:15.5f];
        [self addSubview:self.dateLabel];

        self.h0View = [self makeDigitImageView];
        self.h1View = [self makeDigitImageView];
        self.m0View = [self makeDigitImageView];
        self.m1View = [self makeDigitImageView];
        [self addSubview:self.h0View];
        [self addSubview:self.h1View];
        [self addSubview:self.m0View];
        [self addSubview:self.m1View];

        // Crisp circular iOS 18 colon dots (tightly centered like real iOS 18)
        self.colonTopDot = [[UIView alloc] initWithFrame:CGRectZero];
        self.colonTopDot.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.96f];
        [self addSubview:self.colonTopDot];

        self.colonBotDot = [[UIView alloc] initWithFrame:CGRectZero];
        self.colonBotDot.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.96f];
        [self addSubview:self.colonBotDot];

        [self applyThemeColors];
        [self updateClockAndDate];
    }
    return self;
}

- (CGFloat)opticalWidthForDigit:(NSString *)d font:(UIFont *)font {
    if (d.length == 0) return 0.0f;
    CGFloat rawW = [d sizeWithFont:font].width;
    BOOL hasCustomFont = (LM18LoadCustomClockFontName().length > 0);
    CGFloat trim = hasCustomFont
        ? ([d isEqualToString:@"1"] ? 7.0f : 3.0f)
        : ([d isEqualToString:@"1"] ? 11.0f : 5.5f);
    CGFloat plumpExtra = gLM18ClockPlumpness * 6.5f;
    return MAX(20.0f, rawW - trim + plumpExtra);
}

- (void)layoutClockDigits {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    if (w < 60.0f) return;
    BOOL tall = (h >= 136.0f);

    CGFloat fontSize = tall ? 86.0f : 78.0f;
    UIFont *tf = [self clockDigitFontForSize:fontSize];
    if (!gLM18ClockColor) LM18ReloadUserPreferences();
    UIColor *solidColor = gLM18ClockColor ? gLM18ClockColor : [UIColor whiteColor];

    CGFloat clockY = tall ? 63.0f : 57.0f;
    CGFloat clockH = tall ? 88.0f : 78.0f;

    NSString *d0 = (self.h0Text.length > 0) ? self.h0Text : @"0";
    NSString *d1 = (self.h1Text.length > 0) ? self.h1Text : @"0";
    NSString *d2 = (self.m0Text.length > 0) ? self.m0Text : @"0";
    NSString *d3 = (self.m1Text.length > 0) ? self.m1Text : @"0";

    UIImage *img0 = [self renderFlatSolidDigit:d0 font:tf solidColor:solidColor plumpness:gLM18ClockPlumpness boxHeight:clockH];
    UIImage *img1 = [self renderFlatSolidDigit:d1 font:tf solidColor:solidColor plumpness:gLM18ClockPlumpness boxHeight:clockH];
    UIImage *img2 = [self renderFlatSolidDigit:d2 font:tf solidColor:solidColor plumpness:gLM18ClockPlumpness boxHeight:clockH];
    UIImage *img3 = [self renderFlatSolidDigit:d3 font:tf solidColor:solidColor plumpness:gLM18ClockPlumpness boxHeight:clockH];

    self.h0View.image = img0;
    self.h1View.image = img1;
    self.m0View.image = img2;
    self.m1View.image = img3;
    self.h0View.alpha = gLM18ClockAlpha;
    self.h1View.alpha = gLM18ClockAlpha;
    self.m0View.alpha = gLM18ClockAlpha;
    self.m1View.alpha = gLM18ClockAlpha;

    CGFloat w0 = [self opticalWidthForDigit:d0 font:tf];
    CGFloat w1 = [self opticalWidthForDigit:d1 font:tf];
    CGFloat w2 = [self opticalWidthForDigit:d2 font:tf];
    CGFloat w3 = [self opticalWidthForDigit:d3 font:tf];

    CGFloat colonGap = (tall ? 15.0f : 13.5f) + gLM18ClockPlumpness * 3.5f;
    CGFloat totalW = w0 + w1 + colonGap + w2 + w3;
    CGFloat curX = floorf((float)((w - totalW) * 0.5f));

    CGFloat scaleX = 1.0f + gLM18ClockPlumpness * 0.07f;
    CGAffineTransform plumpTf = (gLM18ClockPlumpness > 0.01f) ? CGAffineTransformMakeScale(scaleX, 1.0f) : CGAffineTransformIdentity;

    CGFloat midClockY = clockY + clockH * 0.5f;

    self.h0View.transform = CGAffineTransformIdentity;
    self.h0View.frame = CGRectMake(curX + (w0 - img0.size.width) * 0.5f, midClockY - img0.size.height * 0.5f, img0.size.width, img0.size.height);
    self.h0View.transform = plumpTf;
    curX += w0;

    self.h1View.transform = CGAffineTransformIdentity;
    self.h1View.frame = CGRectMake(curX + (w1 - img1.size.width) * 0.5f, midClockY - img1.size.height * 0.5f, img1.size.width, img1.size.height);
    self.h1View.transform = plumpTf;
    curX += w1;

    CGFloat colonCenterX = curX + colonGap * 0.5f;
    curX += colonGap;

    self.m0View.transform = CGAffineTransformIdentity;
    self.m0View.frame = CGRectMake(curX + (w2 - img2.size.width) * 0.5f, midClockY - img2.size.height * 0.5f, img2.size.width, img2.size.height);
    self.m0View.transform = plumpTf;
    curX += w2;

    self.m1View.transform = CGAffineTransformIdentity;
    self.m1View.frame = CGRectMake(curX + (w3 - img3.size.width) * 0.5f, midClockY - img3.size.height * 0.5f, img3.size.width, img3.size.height);
    self.m1View.transform = plumpTf;

    CGFloat dotD = (tall ? 8.2f : 7.6f) + gLM18ClockPlumpness * 2.2f;
    CGFloat midY = clockY + clockH * 0.5f - 2.0f;
    CGFloat dotOffset = tall ? 12.0f : 11.0f;
    self.colonTopDot.frame = CGRectMake(colonCenterX - dotD * 0.5f, midY - dotOffset - dotD * 0.5f, dotD, dotD);
    self.colonTopDot.layer.cornerRadius = dotD * 0.5f;
    self.colonBotDot.frame = CGRectMake(colonCenterX - dotD * 0.5f, midY + dotOffset - dotD * 0.5f, dotD, dotD);
    self.colonBotDot.layer.cornerRadius = dotD * 0.5f;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    BOOL tall = (h >= 136.0f);
    self.padlockView.frame = CGRectMake((w - 18.0f) * 0.5f, 0.0f, 18.0f, 17.0f);
    self.dateLabel.frame = CGRectMake(12.0f, tall ? 37.0f : 34.0f, w - 24.0f, 19.0f);
    [self layoutClockDigits];
}

- (void)applyThemeColors {
    UIColor *clkColor = LM18CurrentClockColor(1.0f);
    UIColor *dateColor = LM18CurrentClockColor(0.96f);
    // Keep padlock icon crisp default white per user preference
    self.dateLabel.textColor = dateColor;
    self.colonTopDot.backgroundColor = clkColor;
    self.colonBotDot.backgroundColor = clkColor;
    [self layoutClockDigits];
}

- (void)updateClockAndDate {
    NSDate *now = [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:(NSHourCalendarUnit | NSMinuteCalendarUnit | NSWeekdayCalendarUnit | NSDayCalendarUnit | NSMonthCalendarUnit) fromDate:now];

    NSInteger hr = c.hour;
    NSInteger mn = c.minute;
    NSString *sH0 = [NSString stringWithFormat:@"%ld", (long)(hr / 10)];
    NSString *sH1 = [NSString stringWithFormat:@"%ld", (long)(hr % 10)];
    NSString *sM0 = [NSString stringWithFormat:@"%ld", (long)(mn / 10)];
    NSString *sM1 = [NSString stringWithFormat:@"%ld", (long)(mn % 10)];

    BOOL digitsChanged = (![sH0 isEqualToString:self.h0Text] ||
                          ![sH1 isEqualToString:self.h1Text] ||
                          ![sM0 isEqualToString:self.m0Text] ||
                          ![sM1 isEqualToString:self.m1Text]);
    if (digitsChanged) {
        self.h0Text = sH0;
        self.h1Text = sH1;
        self.m0Text = sM0;
        self.m1Text = sM1;
        [self layoutClockDigits];
    }

    if (LM18IsVietnamese()) {
        NSArray *days = [NSArray arrayWithObjects:@"Ch\u1ee7 Nh\u1eadt", @"Th\u1ee9 Hai", @"Th\u1ee9 Ba", @"Th\u1ee9 T\u01b0", @"Th\u1ee9 N\u0103m", @"Th\u1ee9 S\u00e1u", @"Th\u1ee9 B\u1ea3y", nil];
        NSInteger wd = c.weekday - 1;
        NSString *wdStr = (wd >= 0 && wd < (NSInteger)days.count) ? [days objectAtIndex:(NSUInteger)wd] : @"";
        NSString *dateStr = [NSString stringWithFormat:@"%@, %ld th\u00e1ng %ld", wdStr, (long)c.day, (long)c.month];
        if (![dateStr isEqualToString:self.dateLabel.text]) {
            self.dateLabel.text = dateStr;
        }
    } else {
        static NSDateFormatter *enDF = nil;
        if (!enDF) {
            enDF = [[NSDateFormatter alloc] init];
            [enDF setDateFormat:@"EEEE, d MMMM"];
        }
        NSString *dateStr = [enDF stringFromDate:now];
        if (![dateStr isEqualToString:self.dateLabel.text]) {
            self.dateLabel.text = dateStr;
        }
    }
}

@end

// ============================================================================
// Authentic iOS 18 Widgets Row (Borderless Battery + Spaced Circular Badges)
// ============================================================================
@interface LM18WidgetsRowView : UIView
@property (nonatomic, strong) UIView *batteryBlock;
@property (nonatomic, strong) UIImageView *batteryIcon;
@property (nonatomic, strong) UILabel *batteryPctLabel;
@property (nonatomic, strong) UILabel *batterySubLabel;
@property (nonatomic, strong) UIView *batteryTrack;
@property (nonatomic, strong) UIView *batteryFill;
@property (nonatomic, strong) UIView *weatherCircle;
@property (nonatomic, strong) UIImageView *weatherIcon;
@property (nonatomic, strong) UILabel *weatherTempLabel;
@property (nonatomic, strong) UIView *hiLoCircle;
@property (nonatomic, strong) UILabel *hiLoTopLabel;
@property (nonatomic, strong) UILabel *hiLoBotLabel;
@property (nonatomic, strong) UIView *weatherRectBlock;
@property (nonatomic, strong) UIImageView *rectWeatherIcon;
@property (nonatomic, strong) UILabel *rectTempLabel;
@property (nonatomic, strong) UILabel *rectCondLabel;
@property (nonatomic, strong) UILabel *rectHiLoLabel;
- (void)refreshWidgets;
- (void)applyThemeColors;
@end

static __weak LM18WidgetsRowView *gLM18ActiveWidgetsRow = nil;

static void LM18Weather18UpdatedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LM18WidgetsRowView *row = gLM18ActiveWidgetsRow;
        if (row) {
            [row refreshWidgets];
        }
    });
}

@implementation LM18WidgetsRowView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;

        UIColor *textShadow = [UIColor colorWithWhite:0.0f alpha:0.25f];
        UIColor *circFill = [UIColor colorWithRed:0.08f green:0.08f blue:0.11f alpha:0.36f];

        // Widget 1: Borderless floating Battery widget (exact match to iOS 18 Messi screenshot!)
        self.batteryBlock = [[UIView alloc] initWithFrame:CGRectZero];
        self.batteryBlock.backgroundColor = [UIColor clearColor];
        [self addSubview:self.batteryBlock];

        self.batteryIcon = [[UIImageView alloc] initWithImage:LM18BatteryBoltIconImage(NO)];
        self.batteryIcon.contentMode = UIViewContentModeCenter;
        [self.batteryBlock addSubview:self.batteryIcon];

        self.batteryPctLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.batteryPctLabel.backgroundColor = [UIColor clearColor];
        self.batteryPctLabel.textColor = [UIColor whiteColor];
        self.batteryPctLabel.shadowColor = textShadow;
        self.batteryPctLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.batteryPctLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:14.0f];
        if (!self.batteryPctLabel.font) self.batteryPctLabel.font = [UIFont boldSystemFontOfSize:14.0f];
        [self.batteryBlock addSubview:self.batteryPctLabel];

        self.batterySubLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.batterySubLabel.backgroundColor = [UIColor clearColor];
        self.batterySubLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.92f];
        self.batterySubLabel.shadowColor = textShadow;
        self.batterySubLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.batterySubLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:12.0f];
        if (!self.batterySubLabel.font) self.batterySubLabel.font = [UIFont systemFontOfSize:12.0f];
        [self.batteryBlock addSubview:self.batterySubLabel];

        self.batteryTrack = [[UIView alloc] initWithFrame:CGRectZero];
        self.batteryTrack.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.28f];
        self.batteryTrack.layer.cornerRadius = 2.25f;
        self.batteryTrack.clipsToBounds = YES;
        [self.batteryBlock addSubview:self.batteryTrack];

        self.batteryFill = [[UIView alloc] initWithFrame:CGRectZero];
        self.batteryFill.backgroundColor = [UIColor whiteColor];
        [self.batteryTrack addSubview:self.batteryFill];

        // Widget 2: Larger circular translucent Weather / Day badge (52x52pt)
        self.weatherCircle = [[UIView alloc] initWithFrame:CGRectZero];
        self.weatherCircle.backgroundColor = circFill;
        self.weatherCircle.layer.cornerRadius = 26.0f;
        [self addSubview:self.weatherCircle];

        self.weatherIcon = [[UIImageView alloc] initWithImage:LM18WeatherIconForCode(26)];
        self.weatherIcon.contentMode = UIViewContentModeScaleAspectFit;
        [self.weatherCircle addSubview:self.weatherIcon];

        self.weatherTempLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.weatherTempLabel.backgroundColor = [UIColor clearColor];
        self.weatherTempLabel.textColor = [UIColor whiteColor];
        self.weatherTempLabel.textAlignment = NSTextAlignmentCenter;
        self.weatherTempLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:12.5f];
        if (!self.weatherTempLabel.font) self.weatherTempLabel.font = [UIFont boldSystemFontOfSize:12.5f];
        [self.weatherCircle addSubview:self.weatherTempLabel];

        // Widget 3: Larger circular translucent Temperature + High/Low badge (52x52pt)
        self.hiLoCircle = [[UIView alloc] initWithFrame:CGRectZero];
        self.hiLoCircle.backgroundColor = circFill;
        self.hiLoCircle.layer.cornerRadius = 26.0f;
        [self addSubview:self.hiLoCircle];

        self.hiLoTopLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.hiLoTopLabel.backgroundColor = [UIColor clearColor];
        self.hiLoTopLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.98f];
        self.hiLoTopLabel.textAlignment = NSTextAlignmentCenter;
        self.hiLoTopLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:16.5f];
        if (!self.hiLoTopLabel.font) self.hiLoTopLabel.font = [UIFont boldSystemFontOfSize:16.5f];
        [self.hiLoCircle addSubview:self.hiLoTopLabel];

        self.hiLoBotLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.hiLoBotLabel.backgroundColor = [UIColor clearColor];
        self.hiLoBotLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.hiLoBotLabel.textAlignment = NSTextAlignmentCenter;
        self.hiLoBotLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:9.5f];
        if (!self.hiLoBotLabel.font) self.hiLoBotLabel.font = [UIFont systemFontOfSize:9.5f];
        [self.hiLoCircle addSubview:self.hiLoBotLabel];

        // Widget 2/3 Alt (Default): Borderless rectangular iOS 18 Weather block (Icon + Temp / Condition / C:.. T:..)
        self.weatherRectBlock = [[UIView alloc] initWithFrame:CGRectZero];
        self.weatherRectBlock.backgroundColor = [UIColor clearColor];
        [self addSubview:self.weatherRectBlock];

        self.rectWeatherIcon = [[UIImageView alloc] initWithImage:LM18WeatherIconForCode(26)];
        self.rectWeatherIcon.contentMode = UIViewContentModeScaleAspectFit;
        [self.weatherRectBlock addSubview:self.rectWeatherIcon];

        self.rectTempLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.rectTempLabel.backgroundColor = [UIColor clearColor];
        self.rectTempLabel.textColor = [UIColor whiteColor];
        self.rectTempLabel.shadowColor = textShadow;
        self.rectTempLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.rectTempLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:14.0f];
        if (!self.rectTempLabel.font) self.rectTempLabel.font = [UIFont boldSystemFontOfSize:14.0f];
        [self.weatherRectBlock addSubview:self.rectTempLabel];

        self.rectCondLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.rectCondLabel.backgroundColor = [UIColor clearColor];
        self.rectCondLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.95f];
        self.rectCondLabel.shadowColor = textShadow;
        self.rectCondLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.rectCondLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:12.0f];
        if (!self.rectCondLabel.font) self.rectCondLabel.font = [UIFont systemFontOfSize:12.0f];
        self.rectCondLabel.adjustsFontSizeToFitWidth = YES;
        self.rectCondLabel.minimumScaleFactor = 0.80f;
        [self.weatherRectBlock addSubview:self.rectCondLabel];

        self.rectHiLoLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.rectHiLoLabel.backgroundColor = [UIColor clearColor];
        self.rectHiLoLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
        self.rectHiLoLabel.shadowColor = textShadow;
        self.rectHiLoLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.rectHiLoLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:11.5f];
        if (!self.rectHiLoLabel.font) self.rectHiLoLabel.font = [UIFont systemFontOfSize:11.5f];
        self.rectHiLoLabel.adjustsFontSizeToFitWidth = YES;
        self.rectHiLoLabel.minimumScaleFactor = 0.80f;
        [self.weatherRectBlock addSubview:self.rectHiLoLabel];

        [self refreshWidgets];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat sidePad = 16.0f;
    CGFloat batW = 124.0f;
    CGFloat circD = 52.0f;
    CGFloat circGap = 20.0f;

    self.batteryBlock.frame = CGRectMake(sidePad, 3.0f, batW, 46.0f);
    self.batteryIcon.frame = CGRectMake(0.0f, 3.0f, 16.0f, 12.0f);
    self.batteryPctLabel.frame = CGRectMake(21.0f, 0.5f, batW - 21.0f, 17.0f);
    self.batterySubLabel.frame = CGRectMake(0.0f, 19.0f, batW, 15.0f);
    self.batteryTrack.frame = CGRectMake(0.0f, 39.0f, batW, 4.5f);

    CGFloat rightCircX = w - sidePad - circD;
    CGFloat leftCircX = rightCircX - circGap - circD;

    self.weatherCircle.frame = CGRectMake(leftCircX, 0.0f, circD, circD);
    self.weatherCircle.layer.cornerRadius = circD * 0.5f;
    self.weatherIcon.frame = CGRectMake((circD - 22.0f) * 0.5f, 8.0f, 22.0f, 17.0f);
    self.weatherTempLabel.frame = CGRectMake(2.0f, 28.0f, circD - 4.0f, 16.0f);

    self.hiLoCircle.frame = CGRectMake(rightCircX, 0.0f, circD, circD);
    self.hiLoCircle.layer.cornerRadius = circD * 0.5f;
    self.hiLoTopLabel.frame = CGRectMake(2.0f, 9.0f, circD - 4.0f, 20.0f);
    self.hiLoBotLabel.frame = CGRectMake(2.0f, 30.0f, circD - 4.0f, 13.0f);

    CGFloat rectW = 132.0f;
    CGFloat rectX = w - sidePad - rectW;
    self.weatherRectBlock.frame = CGRectMake(rectX, 3.0f, rectW, 48.0f);
    self.rectWeatherIcon.frame = CGRectMake(0.0f, 1.5f, 18.0f, 15.0f);
    self.rectTempLabel.frame = CGRectMake(22.0f, 0.5f, rectW - 22.0f, 17.0f);
    self.rectCondLabel.frame = CGRectMake(0.0f, 18.5f, rectW, 15.0f);
    self.rectHiLoLabel.frame = CGRectMake(0.0f, 34.0f, rectW, 14.0f);

    BOOL useCircles = LM18ShouldUseCircleWidgets();
    self.weatherCircle.hidden = !useCircles;
    self.hiLoCircle.hidden = !useCircles;
    self.weatherRectBlock.hidden = useCircles;

    [self updateBatteryBarFill];
}

- (int)exactBatteryPercentageCharging:(BOOL *)outCharging {
    int pct = -1;
    BOOL charging = NO;
    Class uiCls = NSClassFromString(@"SBUIController");
    if (uiCls && [uiCls respondsToSelector:@selector(sharedInstance)]) {
        SBUIController *uic = [uiCls sharedInstance];
        if (uic) {
            // Prefer raw hardware battery capacity percentage (true mAh remaining)
            if ([uic respondsToSelector:@selector(batteryCapacityAsPercentage)]) {
                int p = [uic batteryCapacityAsPercentage];
                if (p >= 0 && p <= 100) pct = p;
            }
            if (pct < 0 && [uic respondsToSelector:@selector(curvedBatteryCapacityAsPercentage)]) {
                int p = [uic curvedBatteryCapacityAsPercentage];
                if (p >= 0 && p <= 100) pct = p;
            }
            if ([uic respondsToSelector:@selector(isBatteryCharging)]) {
                charging = [uic isBatteryCharging];
            } else if ([uic respondsToSelector:@selector(isOnAC)]) {
                charging = [uic isOnAC];
            }
        }
    }
    UIDevice *dev = [UIDevice currentDevice];
    dev.batteryMonitoringEnabled = YES;
    if (pct < 0) {
        float lvl = dev.batteryLevel;
        pct = (lvl >= 0.0f) ? (int)lroundf(lvl * 100.0f) : 100;
    }
    if (!charging) {
        charging = (dev.batteryState == UIDeviceBatteryStateCharging || dev.batteryState == UIDeviceBatteryStateFull);
    }
    if (outCharging) *outCharging = charging;
    return MAX(0, MIN(100, pct));
}

- (void)applyThemeColors {
    self.batteryPctLabel.textColor = LM18CurrentWidgetColor(1.0f);
    self.batterySubLabel.textColor = LM18CurrentWidgetColor(0.92f);
    self.weatherTempLabel.textColor = LM18CurrentWidgetColor(1.0f);
    self.hiLoTopLabel.textColor = LM18CurrentWidgetColor(0.98f);
    self.hiLoBotLabel.textColor = LM18CurrentWidgetColor(0.80f);
    self.rectTempLabel.textColor = LM18CurrentWidgetColor(1.0f);
    self.rectCondLabel.textColor = LM18CurrentWidgetColor(0.95f);
    self.rectHiLoLabel.textColor = LM18CurrentWidgetColor(0.88f);
}

- (void)updateBatteryBarFill {
    BOOL charging = NO;
    int pct = [self exactBatteryPercentageCharging:&charging];
    float lvl = MAX(0.05f, MIN(1.0f, (float)pct / 100.0f));
    self.batteryFill.frame = CGRectMake(0.0f, 0.0f, self.batteryTrack.bounds.size.width * lvl, self.batteryTrack.bounds.size.height);
    self.batteryFill.backgroundColor = charging ? [UIColor colorWithRed:0.25f green:0.86f blue:0.44f alpha:1.0f] : LM18CurrentWidgetColor(1.0f);
}

- (void)refreshWidgets {
    [self applyThemeColors];
    BOOL charging = NO;
    int pct = [self exactBatteryPercentageCharging:&charging];

    self.batteryIcon.image = LM18BatteryBoltIconImage(charging);
    self.batteryPctLabel.text = [NSString stringWithFormat:@"%d%%", pct];
    if (charging) {
        self.batterySubLabel.text = LM18IsVietnamese() ? @"\u0110ang s\u1ea1c" : @"Charging";
    } else {
        NSString *devName = [UIDevice currentDevice].name;
        self.batterySubLabel.text = (devName.length > 0) ? devName : @"iPhone";
    }
    [self updateBatteryBarFill];

    gLM18ActiveWidgetsRow = self;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:(NSWeekdayCalendarUnit | NSDayCalendarUnit | NSMonthCalendarUnit) fromDate:[NSDate date]];
    NSArray *shortDays = LM18IsVietnamese()
        ? [NSArray arrayWithObjects:@"CN", @"T2", @"T3", @"T4", @"T5", @"T6", @"T7", nil]
        : [NSArray arrayWithObjects:@"SUN", @"MON", @"TUE", @"WED", @"THU", @"FRI", @"SAT", nil];
    NSInteger wd = c.weekday - 1;
    NSString *wdShort = (wd >= 0 && wd < (NSInteger)shortDays.count) ? [shortDays objectAtIndex:(NSUInteger)wd] : @"";

    NSString *tempStr = nil;
    NSString *hiStr = nil;
    NSString *loStr = nil;
    int condCode = 26;
    BOOL gotWeather = LM18ReadWeatherData(&tempStr, &hiStr, &loStr, &condCode);

    BOOL useCircles = LM18ShouldUseCircleWidgets();
    self.weatherCircle.hidden = !useCircles;
    self.hiLoCircle.hidden = !useCircles;
    self.weatherRectBlock.hidden = useCircles;

    // Circle 1: Live Weather Icon + Day of Week (matches reference "TH 4" + cloud/rain icon!)
    UIImage *wIcon = LM18WeatherIconForCode(condCode);
    self.weatherIcon.hidden = NO;
    self.weatherIcon.image = wIcon;
    self.weatherTempLabel.text = wdShort;
    self.rectWeatherIcon.image = wIcon;

    // Circle 2 + Borderless Weather Block: Live Temperature + Condition + High/Low!
    if (gotWeather && tempStr.length > 0) {
        self.hiLoTopLabel.text = tempStr;
        self.rectTempLabel.text = tempStr;
        self.rectCondLabel.text = LM18WeatherConditionTextForCode(condCode);
        if (hiStr.length > 0 && loStr.length > 0) {
            self.hiLoBotLabel.text = [NSString stringWithFormat:@"%@/%@", hiStr, loStr];
            self.rectHiLoLabel.text = LM18IsVietnamese()
                ? [NSString stringWithFormat:@"C:%@ T:%@", hiStr, loStr]
                : [NSString stringWithFormat:@"H:%@ L:%@", hiStr, loStr];
        } else {
            self.hiLoBotLabel.text = @"\u00b0C";
            self.rectHiLoLabel.text = LM18IsVietnamese() ? @"C:--\u00b0 T:--\u00b0" : @"H:--\u00b0 L:--\u00b0";
        }
    } else {
        self.hiLoTopLabel.text = @"--\u00b0";
        self.hiLoBotLabel.text = @"\u00b0C";
        self.rectTempLabel.text = @"--\u00b0";
        self.rectCondLabel.text = LM18IsVietnamese() ? @"Th\u1eddi ti\u1ebft" : @"Weather";
        self.rectHiLoLabel.text = LM18IsVietnamese() ? @"C:--\u00b0 T:--\u00b0" : @"H:--\u00b0 L:--\u00b0";
        // Retry briefly in case Weather.framework just triggered an async WeatherX update
        __weak LM18WidgetsRowView *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            LM18WidgetsRowView *ss = weakSelf;
            if (!ss) return;
            NSString *t2 = nil;
            NSString *h2 = nil;
            NSString *l2 = nil;
            int cc2 = 26;
            if (LM18ReadWeatherData(&t2, &h2, &l2, &cc2) && t2.length > 0) {
                UIImage *wIcon2 = LM18WeatherIconForCode(cc2);
                ss.weatherIcon.image = wIcon2;
                ss.rectWeatherIcon.image = wIcon2;
                ss.hiLoTopLabel.text = t2;
                ss.rectTempLabel.text = t2;
                ss.rectCondLabel.text = LM18WeatherConditionTextForCode(cc2);
                ss.hiLoBotLabel.text = (h2.length > 0 && l2.length > 0)
                    ? [NSString stringWithFormat:@"%@/%@", h2, l2]
                    : @"\u00b0C";
                ss.rectHiLoLabel.text = (h2.length > 0 && l2.length > 0)
                    ? (LM18IsVietnamese()
                        ? [NSString stringWithFormat:@"C:%@ T:%@", h2, l2]
                        : [NSString stringWithFormat:@"H:%@ L:%@", h2, l2])
                    : (LM18IsVietnamese() ? @"C:--\u00b0 T:--\u00b0" : @"H:--\u00b0 L:--\u00b0");
            }
        });
    }
}

@end

// ============================================================================
// Modern Frosted Glass Lock Screen Now Playing Card View
// ============================================================================
@class LM18NowPlayingCardView;

@protocol LM18NowPlayingCardDelegate <NSObject>
- (void)cardDidTapArtwork:(LM18NowPlayingCardView *)card;
- (void)cardDidTapPrev:(LM18NowPlayingCardView *)card;
- (void)cardDidTapPlayPause:(LM18NowPlayingCardView *)card;
- (void)cardDidTapNext:(LM18NowPlayingCardView *)card;
- (void)card:(LM18NowPlayingCardView *)card didSeekToFraction:(float)fraction;
- (void)card:(LM18NowPlayingCardView *)card didChangeVolume:(float)volume;
- (float)cardCurrentSystemVolume:(LM18NowPlayingCardView *)card;
@end

@interface LM18NowPlayingCardView : UIView
@property (nonatomic, weak) id<LM18NowPlayingCardDelegate> delegate;
@property (nonatomic, strong) UIView *glassView;
@property (nonatomic, strong) UIImageView *backdropImageView;
@property (nonatomic, strong) UIView *artTintView;
@property (nonatomic, strong) UIView *darkVeilView;
@property (nonatomic, strong) UIButton *artworkButton;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) LM18WaveformView *waveformView;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;
@property (nonatomic, strong) LM18PillSlider *scrubber;
@property (nonatomic, strong) UIView *transportContainer;
@property (nonatomic, strong) UIButton *prevButton;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UIButton *airPlayButton;
@property (nonatomic, strong) UIView *volumeContainer;
@property (nonatomic, strong) UIImageView *volLowIcon;
@property (nonatomic, strong) UIImageView *volHighIcon;
@property (nonatomic, strong) LM18PillSlider *volumeSlider;
@property (nonatomic, strong) UIButton *volDoneButton;
@property (nonatomic, strong) MPVolumeView *hiddenRouteVolumeView;
@property (nonatomic, strong) NSTimer *volumeAutoHideTimer;
@property (nonatomic, assign) BOOL showingVolumeBar;
@property (nonatomic, assign) BOOL expandedMode;
@property (nonatomic, assign) double trackDuration;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) CFAbsoluteTime seekGraceUntil;
- (void)updateBackdropImage:(UIImage *)blurredWallpaper screenBounds:(CGRect)screenBounds;
- (void)updateTitle:(NSString *)title artist:(NSString *)artist artwork:(UIImage *)artwork;
- (void)updateIsPlaying:(BOOL)playing waveformAllowed:(BOOL)waveformAllowed;
- (void)updateElapsed:(double)elapsed duration:(double)duration;
- (void)setExpandedMode:(BOOL)expanded animated:(BOOL)animated;
- (void)hideVolumeBarAnimated:(BOOL)animated;
@end

@implementation LM18NowPlayingCardView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.28f;
        self.layer.shadowRadius = 12.0f;
        self.layer.shadowOffset = CGSizeMake(0.0f, 5.0f);

        self.glassView = [[UIView alloc] initWithFrame:self.bounds];
        self.glassView.backgroundColor = [UIColor colorWithRed:0.10f green:0.10f blue:0.13f alpha:0.62f];
        self.glassView.clipsToBounds = YES;
        self.glassView.layer.cornerRadius = 22.0f;
        self.glassView.layer.borderWidth = 0.5f;
        self.glassView.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.20f].CGColor;
        [self addSubview:self.glassView];

        self.backdropImageView = [[UIImageView alloc] initWithFrame:self.bounds];
        self.backdropImageView.contentMode = UIViewContentModeScaleAspectFill;
        self.backdropImageView.userInteractionEnabled = NO;
        [self.glassView addSubview:self.backdropImageView];

        self.artTintView = [[UIView alloc] initWithFrame:self.bounds];
        self.artTintView.backgroundColor = [UIColor clearColor];
        self.artTintView.alpha = 0.16f;
        self.artTintView.userInteractionEnabled = NO;
        [self.glassView addSubview:self.artTintView];

        self.darkVeilView = [[UIView alloc] initWithFrame:self.bounds];
        self.darkVeilView.backgroundColor = [UIColor colorWithRed:0.06f green:0.06f blue:0.08f alpha:0.48f];
        self.darkVeilView.userInteractionEnabled = NO;
        [self.glassView addSubview:self.darkVeilView];

        self.artworkButton = [UIButton buttonWithType:UIButtonTypeCustom];
        self.artworkButton.clipsToBounds = YES;
        self.artworkButton.layer.cornerRadius = 9.0f;
        self.artworkButton.layer.borderWidth = 0.5f;
        self.artworkButton.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.18f].CGColor;
        self.artworkButton.imageView.contentMode = UIViewContentModeScaleAspectFill;
        [self.artworkButton setImage:LM18PlaceholderArtworkImage() forState:UIControlStateNormal];
        [self.artworkButton addTarget:self action:@selector(onButtonDown:) forControlEvents:UIControlEventTouchDown];
        [self.artworkButton addTarget:self action:@selector(onButtonUp:) forControlEvents:(UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
        [self.artworkButton addTarget:self action:@selector(onArtworkTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.glassView addSubview:self.artworkButton];

        self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLabel.backgroundColor = [UIColor clearColor];
        self.titleLabel.textColor = [UIColor whiteColor];
        self.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:14.5f];
        if (!self.titleLabel.font) self.titleLabel.font = [UIFont boldSystemFontOfSize:14.5f];
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.titleLabel.text = @"Not Playing";
        [self.glassView addSubview:self.titleLabel];

        self.artistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.artistLabel.backgroundColor = [UIColor clearColor];
        self.artistLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.68f];
        self.artistLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:13.0f];
        if (!self.artistLabel.font) self.artistLabel.font = [UIFont systemFontOfSize:13.0f];
        self.artistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.artistLabel.text = @"";
        [self.glassView addSubview:self.artistLabel];

        self.waveformView = [[LM18WaveformView alloc] initWithFrame:CGRectZero];
        [self.glassView addSubview:self.waveformView];

        UIFont *timeFont = [UIFont fontWithName:@"HelveticaNeue-Medium" size:10.5f];
        if (!timeFont) timeFont = [UIFont boldSystemFontOfSize:10.5f];

        self.elapsedLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.elapsedLabel.backgroundColor = [UIColor clearColor];
        self.elapsedLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.62f];
        self.elapsedLabel.font = timeFont;
        self.elapsedLabel.textAlignment = NSTextAlignmentLeft;
        self.elapsedLabel.text = @"0:00";
        [self.glassView addSubview:self.elapsedLabel];

        self.remainingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.remainingLabel.backgroundColor = [UIColor clearColor];
        self.remainingLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.62f];
        self.remainingLabel.font = timeFont;
        self.remainingLabel.textAlignment = NSTextAlignmentRight;
        self.remainingLabel.text = @"-0:00";
        [self.glassView addSubview:self.remainingLabel];

        self.scrubber = [[LM18PillSlider alloc] initWithFrame:CGRectZero];
        self.scrubber.dragOnly = YES;
        [self.scrubber addTarget:self action:@selector(onScrubberChanged:) forControlEvents:UIControlEventValueChanged];
        [self.scrubber addTarget:self action:@selector(onScrubberReleased:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside)];
        [self.glassView addSubview:self.scrubber];

        self.transportContainer = [[UIView alloc] initWithFrame:CGRectZero];
        self.transportContainer.backgroundColor = [UIColor clearColor];
        [self.glassView addSubview:self.transportContainer];

        self.prevButton = [self makeControlButtonWithImage:LM18PrevIconImage() alpha:0.78f action:@selector(onPrevTapped:)];
        [self.transportContainer addSubview:self.prevButton];

        self.playPauseButton = [self makeControlButtonWithImage:LM18PlayIconImage() alpha:1.0f action:@selector(onPlayPauseTapped:)];
        [self.transportContainer addSubview:self.playPauseButton];

        self.nextButton = [self makeControlButtonWithImage:LM18NextIconImage() alpha:0.95f action:@selector(onNextTapped:)];
        [self.transportContainer addSubview:self.nextButton];

        self.airPlayButton = [self makeControlButtonWithImage:LM18AirPlayIconImage() alpha:0.72f action:@selector(onAirPlayTapped:)];
        [self.transportContainer addSubview:self.airPlayButton];

        self.hiddenRouteVolumeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(-200.0f, -200.0f, 40.0f, 40.0f)];
        self.hiddenRouteVolumeView.showsVolumeSlider = NO;
        self.hiddenRouteVolumeView.showsRouteButton = YES;
        self.hiddenRouteVolumeView.alpha = 0.01f;
        [self.glassView addSubview:self.hiddenRouteVolumeView];

        self.volumeContainer = [[UIView alloc] initWithFrame:CGRectZero];
        self.volumeContainer.backgroundColor = [UIColor clearColor];
        self.volumeContainer.alpha = 0.0f;
        self.volumeContainer.hidden = YES;
        [self.glassView addSubview:self.volumeContainer];

        self.volLowIcon = [[UIImageView alloc] initWithImage:LM18SpeakerIconImage(NO)];
        self.volLowIcon.contentMode = UIViewContentModeCenter;
        self.volLowIcon.alpha = 0.65f;
        [self.volumeContainer addSubview:self.volLowIcon];

        self.volHighIcon = [[UIImageView alloc] initWithImage:LM18SpeakerIconImage(YES)];
        self.volHighIcon.contentMode = UIViewContentModeCenter;
        self.volHighIcon.alpha = 0.85f;
        [self.volumeContainer addSubview:self.volHighIcon];

        self.volumeSlider = [[LM18PillSlider alloc] initWithFrame:CGRectZero];
        [self.volumeSlider addTarget:self action:@selector(onVolumeSliderChanged:) forControlEvents:UIControlEventValueChanged];
        [self.volumeSlider addTarget:self action:@selector(onVolumeSliderReleased:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
        [self.volumeContainer addSubview:self.volumeSlider];

        self.volDoneButton = [self makeControlButtonWithImage:LM18AirPlayIconImage() alpha:1.0f action:@selector(onAirPlayTapped:)];
        [self.volumeContainer addSubview:self.volDoneButton];
    }
    return self;
}

- (void)dealloc {
    [self.volumeAutoHideTimer invalidate];
    self.volumeAutoHideTimer = nil;
}

- (UIButton *)makeControlButtonWithImage:(UIImage *)image alpha:(CGFloat)alpha action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.backgroundColor = [UIColor clearColor];
    btn.alpha = alpha;
    btn.showsTouchWhenHighlighted = NO;
    btn.adjustsImageWhenHighlighted = NO;
    [btn setImage:image forState:UIControlStateNormal];
    [btn addTarget:self action:@selector(onButtonDown:) forControlEvents:UIControlEventTouchDown];
    [btn addTarget:self action:@selector(onButtonUp:) forControlEvents:(UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    self.glassView.frame = self.bounds;
    self.artTintView.frame = self.bounds;
    self.darkVeilView.frame = self.bounds;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:22.0f].CGPath;

    CGFloat waveW = 24.0f;
    self.waveformView.frame = CGRectMake(w - 14.0f - waveW, self.expandedMode ? 24.0f : 27.0f, waveW, 18.0f);

    if (CGAffineTransformIsIdentity(self.artworkButton.transform)) {
        self.artworkButton.frame = CGRectMake(14.0f, 14.0f, 46.0f, 46.0f);
    }

    if (self.expandedMode) {
        CGFloat sidePad = 44.0f;
        CGFloat textW = MAX(60.0f, w - sidePad * 2.0f);
        self.titleLabel.textAlignment = NSTextAlignmentCenter;
        self.artistLabel.textAlignment = NSTextAlignmentCenter;
        self.titleLabel.frame = CGRectMake(sidePad, 16.0f, textW, 20.0f);
        self.artistLabel.frame = CGRectMake(sidePad, 36.0f, textW, 18.0f);
    } else {
        CGFloat textX = 70.0f;
        CGFloat textW = MAX(40.0f, (w - 14.0f - waveW - 8.0f) - textX);
        self.titleLabel.textAlignment = NSTextAlignmentLeft;
        self.artistLabel.textAlignment = NSTextAlignmentLeft;
        self.titleLabel.frame = CGRectMake(textX, 17.0f, textW, 20.0f);
        self.artistLabel.frame = CGRectMake(textX, 37.0f, textW, 18.0f);
    }

    CGFloat scrubY = 68.0f;
    self.elapsedLabel.frame = CGRectMake(14.0f, scrubY + 6.0f, 36.0f, 14.0f);
    self.remainingLabel.frame = CGRectMake(w - 14.0f - 40.0f, scrubY + 6.0f, 40.0f, 14.0f);
    self.scrubber.frame = CGRectMake(54.0f, scrubY, MAX(60.0f, w - 112.0f), 26.0f);

    CGFloat ctrlY = 96.0f;
    CGFloat ctrlH = MAX(38.0f, h - ctrlY - 6.0f);
    self.transportContainer.frame = CGRectMake(0.0f, ctrlY, w, ctrlH);
    self.volumeContainer.frame = CGRectMake(0.0f, ctrlY, w, ctrlH);

    CGFloat midX = w * 0.5f;
    self.prevButton.frame      = CGRectMake(midX - 64.0f - 24.0f, 0.0f, 48.0f, ctrlH);
    self.playPauseButton.frame = CGRectMake(midX - 24.0f,         0.0f, 48.0f, ctrlH);
    self.nextButton.frame      = CGRectMake(midX + 64.0f - 24.0f, 0.0f, 48.0f, ctrlH);
    self.airPlayButton.frame   = CGRectMake(w - 10.0f - 36.0f,    0.0f, 36.0f, ctrlH);

    self.volLowIcon.frame    = CGRectMake(14.0f, (ctrlH - 18.0f) * 0.5f, 18.0f, 18.0f);
    self.volDoneButton.frame = CGRectMake(w - 10.0f - 36.0f, 0.0f, 36.0f, ctrlH);
    self.volHighIcon.frame   = CGRectMake(w - 10.0f - 36.0f - 24.0f, (ctrlH - 18.0f) * 0.5f, 18.0f, 18.0f);
    CGFloat volSliderX = 38.0f;
    CGFloat volSliderW = MAX(60.0f, (self.volHighIcon.frame.origin.x - 8.0f) - volSliderX);
    self.volumeSlider.frame = CGRectMake(volSliderX, (ctrlH - 26.0f) * 0.5f, volSliderW, 26.0f);
}

- (void)setExpandedMode:(BOOL)expanded animated:(BOOL)animated {
    self.expandedMode = expanded;
    self.artworkButton.userInteractionEnabled = !expanded;
    void (^apply)(void) = ^{
        self.artworkButton.alpha = expanded ? 0.0f : 1.0f;
        self.artworkButton.transform = expanded ? CGAffineTransformMakeScale(0.55f, 0.55f) : CGAffineTransformIdentity;
        [self setNeedsLayout];
        [self layoutIfNeeded];
    };
    if (!animated) {
        apply();
        return;
    }
    LM18SmoothAnimate(expanded ? 0.46 : 0.42, apply, nil);
}

- (void)updateBackdropImage:(UIImage *)blurredWallpaper screenBounds:(CGRect)screenBounds {
    self.backdropImageView.image = blurredWallpaper;
    self.backdropImageView.frame = CGRectMake(-self.frame.origin.x,
                                              -self.frame.origin.y,
                                              screenBounds.size.width,
                                              screenBounds.size.height);
}

- (void)updateTitle:(NSString *)title artist:(NSString *)artist artwork:(UIImage *)artwork {
    self.titleLabel.text = (title.length > 0) ? title : @"Not Playing";
    self.artistLabel.text = (artist.length > 0) ? artist : @"";
    UIImage *finalArt = artwork ? artwork : LM18PlaceholderArtworkImage();
    [self.artworkButton setImage:finalArt forState:UIControlStateNormal];
    if (artwork) {
        self.artTintView.backgroundColor = LM18AverageColorFromImage(artwork);
        self.artTintView.alpha = 0.18f;
    } else {
        self.artTintView.backgroundColor = [UIColor clearColor];
        self.artTintView.alpha = 0.0f;
    }
}

- (void)updateIsPlaying:(BOOL)playing waveformAllowed:(BOOL)waveformAllowed {
    self.isPlaying = playing;
    [self.playPauseButton setImage:(playing ? LM18PauseIconImage() : LM18PlayIconImage())
                          forState:UIControlStateNormal];
    [self.waveformView setAnimating:(playing && waveformAllowed)];
}

- (void)updateElapsed:(double)elapsed duration:(double)duration {
    if (!isfinite(duration) || duration < 0.0) duration = 0.0;
    if (!isfinite(elapsed) || elapsed < 0.0) elapsed = 0.0;
    if (duration > 0.0 && elapsed > duration) elapsed = duration;
    self.trackDuration = duration;

    if (!self.scrubber.isDragging && CFAbsoluteTimeGetCurrent() >= self.seekGraceUntil) {
        float frac = (duration > 0.5) ? (float)(elapsed / duration) : 0.0f;
        [self.scrubber setValue:frac animated:NO];
        self.elapsedLabel.text = LM18FormatTime(elapsed, NO);
        self.remainingLabel.text = (duration > 0.5)
            ? LM18FormatTime(MAX(0.0, duration - elapsed), YES)
            : @"--:--";
    }
}

- (void)onButtonDown:(UIButton *)btn {
    LM18RestartLockScreenDimTimer();
    [UIView animateWithDuration:0.08 animations:^{
        btn.transform = CGAffineTransformMakeScale(0.86f, 0.86f);
    }];
}

- (void)onButtonUp:(UIButton *)btn {
    LM18FluidAnimate(0.22, ^{
        btn.transform = CGAffineTransformIdentity;
    }, nil);
}

- (void)onArtworkTapped:(UIButton *)btn {
    [self onButtonUp:btn];
    if (self.delegate) [self.delegate cardDidTapArtwork:self];
}

- (void)onPrevTapped:(UIButton *)btn {
    [self onButtonUp:btn];
    if (self.delegate) [self.delegate cardDidTapPrev:self];
}

- (void)onPlayPauseTapped:(UIButton *)btn {
    [self onButtonUp:btn];
    if (self.delegate) [self.delegate cardDidTapPlayPause:self];
}

- (void)onNextTapped:(UIButton *)btn {
    [self onButtonUp:btn];
    if (self.delegate) [self.delegate cardDidTapNext:self];
}

- (void)onScrubberChanged:(LM18PillSlider *)slider {
    if (self.trackDuration > 0.5) {
        double target = (double)slider.value * self.trackDuration;
        self.elapsedLabel.text = LM18FormatTime(target, NO);
        self.remainingLabel.text = LM18FormatTime(MAX(0.0, self.trackDuration - target), YES);
    }
}

- (void)onScrubberReleased:(LM18PillSlider *)slider {
    if (slider.dragOnly && !slider.didDrag) return;
    self.seekGraceUntil = CFAbsoluteTimeGetCurrent() + 0.55;
    if (self.delegate) [self.delegate card:self didSeekToFraction:slider.value];
}

- (BOOL)tryOpenNativeAirPlaySheet {
    for (UIView *sub in self.hiddenRouteVolumeView.subviews) {
        if ([sub isKindOfClass:[UIButton class]] && !sub.hidden && sub.alpha > 0.01f) {
            [(UIButton *)sub sendActionsForControlEvents:UIControlEventTouchUpInside];
            return YES;
        }
    }
    return NO;
}

- (void)scheduleVolumeAutoHide {
    [self.volumeAutoHideTimer invalidate];
    self.volumeAutoHideTimer = [NSTimer scheduledTimerWithTimeInterval:3.5
                                                                target:self
                                                              selector:@selector(onVolumeAutoHideFired)
                                                              userInfo:nil
                                                               repeats:NO];
}

- (void)onVolumeAutoHideFired {
    if (!self.volumeSlider.isDragging) {
        [self hideVolumeBarAnimated:YES];
    } else {
        [self scheduleVolumeAutoHide];
    }
}

- (void)hideVolumeBarAnimated:(BOOL)animated {
    [self.volumeAutoHideTimer invalidate];
    self.volumeAutoHideTimer = nil;
    if (!self.showingVolumeBar) return;
    self.showingVolumeBar = NO;
    self.transportContainer.hidden = NO;
    if (!animated) {
        self.transportContainer.alpha = 1.0f;
        self.volumeContainer.alpha = 0.0f;
        self.volumeContainer.hidden = YES;
        return;
    }
    LM18FluidAnimate(0.24, ^{
        self.transportContainer.alpha = 1.0f;
        self.volumeContainer.alpha = 0.0f;
    }, ^(BOOL finished) {
        if (!self.showingVolumeBar) self.volumeContainer.hidden = YES;
    });
}

- (void)onAirPlayTapped:(UIButton *)btn {
    [self onButtonUp:btn];
    if (!self.showingVolumeBar && [self tryOpenNativeAirPlaySheet]) return;
    if (self.showingVolumeBar) {
        [self hideVolumeBarAnimated:YES];
    } else {
        self.showingVolumeBar = YES;
        float curVol = self.delegate ? [self.delegate cardCurrentSystemVolume:self] : 0.5f;
        [self.volumeSlider setValue:curVol animated:NO];
        self.volumeContainer.hidden = NO;
        self.volumeContainer.alpha = 0.0f;
        LM18FluidAnimate(0.24, ^{
            self.transportContainer.alpha = 0.0f;
            self.volumeContainer.alpha = 1.0f;
        }, ^(BOOL finished) {
            if (self.showingVolumeBar) self.transportContainer.hidden = YES;
        });
        [self scheduleVolumeAutoHide];
    }
}

- (void)onVolumeSliderChanged:(LM18PillSlider *)slider {
    [self scheduleVolumeAutoHide];
    if (self.delegate) [self.delegate card:self didChangeVolume:slider.value];
}

- (void)onVolumeSliderReleased:(LM18PillSlider *)slider {
    [self scheduleVolumeAutoHide];
    if (self.delegate) [self.delegate card:self didChangeVolume:slider.value];
}

@end

// ============================================================================
// Pass-through Container View (Single GPU Layer Transform for 60fps Unlock!)
// ============================================================================
@interface LM18PassThroughContainer : UIView
@end

@implementation LM18PassThroughContainer
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    return (v == self) ? nil : v;
}
@end

@interface LM18NotificationCenterWindow : UIWindow
@end

@implementation LM18NotificationCenterWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit || self.hidden || !self.userInteractionEnabled) return hit;
    return CGRectContainsPoint(self.bounds, point) ? self : nil;
}

@end

// ============================================================================
// Full iOS 18 Lock Screen Coordinator (Singleton in SpringBoard)
// ============================================================================
// Pure iOS 18 Notification Center Card Cell (60fps, Zero Stock iOS 6 Quirks!)
// ============================================================================
@class LM18NotifCardCell;

@protocol LM18NotifCardCellDelegate <NSObject>
- (void)notifCardCellDidTap:(LM18NotifCardCell *)cell;
- (void)notifCardCellDidRequestDelete:(LM18NotifCardCell *)cell;
@end

@interface LM18NotifCardCell : UITableViewCell <UIGestureRecognizerDelegate>
@property (nonatomic, weak) id<LM18NotifCardCellDelegate> cellDelegate;
@property (nonatomic, strong) NSDictionary *notificationEntry;
@property (nonatomic, strong) UIView *cardContainer;
@property (nonatomic, strong) UIImageView *appIconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *bodyLabel;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UIView *delPill;
@property (nonatomic, strong) UILabel *delLabel;
@property (nonatomic, strong) UIPanGestureRecognizer *swipePan;
@property (nonatomic, strong) UITapGestureRecognizer *tapGR;
@property (nonatomic, assign) BOOL isSliding;
- (void)configureWithTitle:(NSString *)title body:(NSString *)body timeText:(NSString *)timeText icon:(UIImage *)icon;
- (void)resetSlideVisuals;
@end

@implementation LM18NotifCardCell

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.clipsToBounds = YES;

        // Red iOS 18 "Xóa" pill (expands strictly in the 6pt gap to the RIGHT of the sliding card!)
        self.delPill = [[UIView alloc] initWithFrame:CGRectZero];
        self.delPill.backgroundColor = [UIColor colorWithRed:1.0f green:0.23f blue:0.19f alpha:0.94f];
        self.delPill.layer.cornerRadius = 19.0f;
        self.delPill.clipsToBounds = YES;
        self.delPill.alpha = 0.0f;
        self.delPill.hidden = YES;
        self.delPill.userInteractionEnabled = NO;
        [self.contentView addSubview:self.delPill];

        self.delLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.delLabel.backgroundColor = [UIColor clearColor];
        self.delLabel.textColor = [UIColor whiteColor];
        self.delLabel.textAlignment = NSTextAlignmentCenter;
        self.delLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:13.5f];
        if (!self.delLabel.font) self.delLabel.font = [UIFont boldSystemFontOfSize:13.5f];
        self.delLabel.text = LM18IsVietnamese() ? @"X\u00f3a" : @"Clear";
        [self.delPill addSubview:self.delLabel];

        // Plump frosted glass card container (holds icon + title + body + timestamp as 1 solid unit!)
        self.cardContainer = [[UIView alloc] initWithFrame:CGRectZero];
        self.cardContainer.backgroundColor = [UIColor colorWithRed:0.09f green:0.09f blue:0.12f alpha:0.72f];
        self.cardContainer.layer.cornerRadius = 19.0f;
        self.cardContainer.layer.borderWidth = 0.5f;
        self.cardContainer.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.22f].CGColor;
        self.cardContainer.clipsToBounds = YES;
        [self.contentView addSubview:self.cardContainer];

        self.appIconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.appIconView.contentMode = UIViewContentModeScaleAspectFill;
        self.appIconView.layer.cornerRadius = 8.0f;
        self.appIconView.clipsToBounds = YES;
        [self.cardContainer addSubview:self.appIconView];

        self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLabel.backgroundColor = [UIColor clearColor];
        self.titleLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.98f];
        self.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:14.5f];
        if (!self.titleLabel.font) self.titleLabel.font = [UIFont boldSystemFontOfSize:14.5f];
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.cardContainer addSubview:self.titleLabel];

        self.bodyLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.bodyLabel.backgroundColor = [UIColor clearColor];
        self.bodyLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
        self.bodyLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:13.0f];
        if (!self.bodyLabel.font) self.bodyLabel.font = [UIFont systemFontOfSize:13.0f];
        self.bodyLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.cardContainer addSubview:self.bodyLabel];

        self.timeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.timeLabel.backgroundColor = [UIColor clearColor];
        self.timeLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.74f];
        self.timeLabel.textAlignment = NSTextAlignmentRight;
        self.timeLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:12.0f];
        if (!self.timeLabel.font) self.timeLabel.font = [UIFont systemFontOfSize:12.0f];
        [self.cardContainer addSubview:self.timeLabel];

        self.swipePan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipePan:)];
        self.swipePan.delegate = self;
        self.swipePan.cancelsTouchesInView = YES;
        [self.contentView addGestureRecognizer:self.swipePan];

        self.tapGR = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onTap:)];
        self.tapGR.delegate = self;
        self.tapGR.cancelsTouchesInView = NO;
        [self.tapGR requireGestureRecognizerToFail:self.swipePan];
        [self.contentView addGestureRecognizer:self.tapGR];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.notificationEntry = nil;
    self.isSliding = NO;
    [self resetSlideVisuals];
}

- (void)resetSlideVisuals {
    self.cardContainer.transform = CGAffineTransformIdentity;
    self.cardContainer.alpha = 1.0f;
    self.alpha = 1.0f;
    self.delPill.hidden = YES;
    self.delPill.alpha = 0.0f;
}

- (void)configureWithTitle:(NSString *)title body:(NSString *)body timeText:(NSString *)timeText icon:(UIImage *)icon {
    self.titleLabel.text = (title.length > 0) ? title : @"";
    self.bodyLabel.text = (body.length > 0) ? body : @"";
    self.bodyLabel.hidden = (body.length == 0);
    self.timeLabel.text = (timeText.length > 0) ? timeText : @"";
    self.appIconView.image = icon;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.isSliding) return;
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    CGFloat cardH = MAX(52.0f, h - 8.0f);
    CGFloat cardW = MAX(100.0f, w - 20.0f);
    self.cardContainer.frame = CGRectMake(10.0f, 4.0f, cardW, cardH);

    CGFloat iconD = 32.0f;
    CGFloat iconY = floorf((float)((cardH - iconD) * 0.5f));
    self.appIconView.frame = CGRectMake(12.0f, iconY, iconD, iconD);

    CGFloat timeW = 76.0f;
    CGFloat textX = 54.0f;
    BOOL hasBody = (self.bodyLabel.text.length > 0);
    if (hasBody) {
        CGFloat groupTop = floorf((float)((cardH - 36.0f) * 0.5f));
        self.titleLabel.frame = CGRectMake(textX, groupTop, MAX(40.0f, cardW - textX - timeW - 14.0f), 18.0f);
        self.timeLabel.frame = CGRectMake(cardW - 12.0f - timeW, groupTop + 1.0f, timeW, 16.0f);
        self.bodyLabel.frame = CGRectMake(textX, groupTop + 19.0f, MAX(40.0f, cardW - textX - 12.0f), 17.0f);
    } else {
        CGFloat midY = floorf((float)((cardH - 18.0f) * 0.5f));
        self.titleLabel.frame = CGRectMake(textX, midY, MAX(40.0f, cardW - textX - timeW - 14.0f), 18.0f);
        self.timeLabel.frame = CGRectMake(cardW - 12.0f - timeW, midY + 1.0f, timeW, 16.0f);
        self.bodyLabel.frame = CGRectZero;
    }

    self.delPill.frame = CGRectMake(w - 10.0f, 4.0f, 0.0f, cardH);
    self.delLabel.frame = self.delPill.bounds;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gr {
    if (gr == self.swipePan) {
        CGPoint vel = [self.swipePan velocityInView:self.contentView];
        return (vel.x < -12.0f && fabsf((float)vel.x) > fabsf((float)vel.y) * 1.35f);
    }
    return YES;
}

- (void)applySlideX:(CGFloat)dx {
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    CGFloat cardH = MAX(52.0f, h - 8.0f);
    self.cardContainer.transform = (fabsf((float)dx) > 0.5f)
        ? CGAffineTransformMakeTranslation(dx, 0.0f) : CGAffineTransformIdentity;

    CGFloat gap = MAX(0.0f, -dx);
    CGFloat pillW = MAX(0.0f, gap - 6.0f);
    CGFloat pillX = (w - 10.0f) - pillW;
    self.delPill.frame = CGRectMake(pillX, 4.0f, pillW, cardH);
    self.delLabel.frame = self.delPill.bounds;
    self.delLabel.alpha = MAX(0.0f, MIN(1.0f, (pillW - 26.0f) / 28.0f));
    self.delPill.alpha = MAX(0.0f, MIN(1.0f, (pillW - 4.0f) / 18.0f));
    self.delPill.hidden = (pillW <= 4.0f);
}

- (void)onTap:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateEnded) return;
    NSDictionary *entry = self.notificationEntry;
    LM18RestartLockScreenDimTimer();
    [UIView animateWithDuration:0.08 animations:^{
        self.cardContainer.transform = CGAffineTransformMakeScale(0.97f, 0.97f);
    } completion:^(BOOL finished) {
        self.cardContainer.transform = CGAffineTransformIdentity;
        if (entry && self.notificationEntry == entry) [self.cellDelegate notifCardCellDidTap:self];
    }];
}

- (void)onSwipePan:(UIPanGestureRecognizer *)pan {
    CGPoint tr = [pan translationInView:self.contentView];
    CGPoint vel = [pan velocityInView:self.contentView];
    CGFloat w = MAX(280.0f, self.contentView.bounds.size.width);

    if (pan.state == UIGestureRecognizerStateBegan) {
        LM18RestartLockScreenDimTimer();
        self.isSliding = YES;
        return;
    }
    if (pan.state == UIGestureRecognizerStateChanged) {
        self.isSliding = YES;
        [self applySlideX:MIN(0.0f, tr.x)];
        return;
    }
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGFloat dx = MIN(0.0f, tr.x);
        BOOL shouldDelete = (pan.state == UIGestureRecognizerStateEnded) &&
                            (dx <= -84.0f || (vel.x <= -500.0f && dx <= -38.0f));
        if (shouldDelete) {
            NSDictionary *entry = self.notificationEntry;
            self.isSliding = YES;
            LM18GentleUnlockAnimate(0.48, ^{
                [self applySlideX:-w];
                self.alpha = 0.0f;
            }, ^(BOOL finished) {
                self.isSliding = NO;
                if (entry && self.notificationEntry == entry && self.cellDelegate) {
                    [self.cellDelegate notifCardCellDidRequestDelete:self];
                } else {
                    [self resetSlideVisuals];
                }
            });
        } else {
            self.isSliding = YES;
            LM18GentleUnlockAnimate(0.42, ^{
                [self applySlideX:0.0f];
            }, ^(BOOL finished) {
                self.isSliding = NO;
            });
        }
    }
}

@end

// ============================================================================
// Full iOS 18 Lock Screen Coordinator (Singleton in SpringBoard)
// ============================================================================
@class LM18ControlCenter;

@protocol LM18ControlCenterDelegate <LM18NowPlayingCardDelegate>
- (void)refreshNowPlayingAnimated:(BOOL)animated;
- (void)seekToFraction:(float)fraction duration:(double)duration;
- (void)setTorchEnabled:(BOOL)enabled;
- (void)openClockAlarm;
- (void)openCalculator;
- (void)openCamera;
- (void)setControlCenterVolume:(float)volume;
@end

@interface LM18LockController : NSObject <LM18ControlCenterDelegate, UIGestureRecognizerDelegate, UITableViewDataSource, UITableViewDelegate, LM18NotifCardCellDelegate>
@property (nonatomic, weak) SBAwayView *awayView;
@property (nonatomic, strong) LM18ControlCenter *controlCenter;
// Single lightweight container for 60fps swipe-up curtain animation
@property (nonatomic, strong) LM18PassThroughContainer *lockContainer;
@property (nonatomic, strong) UITableView *notifTableView;
@property (nonatomic, strong) UIWindow *notificationCenterWindow;
@property (nonatomic, strong) UIView *notificationCenterRotContainer;
@property (nonatomic, assign) UIInterfaceOrientation notificationCenterOrientation;
@property (nonatomic, strong) UITableView *notificationCenterTable;
@property (nonatomic, copy) NSArray *notificationCenterEntries;
@property (nonatomic, strong) NSMutableDictionary *preparedNotificationCenterCells;
@property (nonatomic, assign) BOOL notificationCenterNeedsReload;
@property (nonatomic, strong) UIImage *notificationCenterWallpaper;
@property (nonatomic, strong) LM18ClockHeaderView *notificationCenterClock;
@property (nonatomic, strong) LM18WidgetsRowView *notificationCenterWidgets;
@property (nonatomic, strong) LM18NowPlayingCardView *notificationCenterCard;
@property (nonatomic, copy) NSString *notificationCenterTrackKey;
@property (nonatomic, strong) NSTimer *notificationCenterTimer;
@property (nonatomic, strong) UILabel *notificationCenterTitle;
@property (nonatomic, strong) UILabel *notificationCenterEmptyLabel;
@property (nonatomic, strong) UIButton *notificationCenterClearButton;
@property (nonatomic, strong) UIPanGestureRecognizer *notificationCenterDismissPan;
@property (nonatomic, assign) BOOL notificationCenterOpening;
@property (nonatomic, assign) BOOL notificationCenterClosing;
@property (nonatomic, strong) LM18ClockHeaderView *clockHeaderView;
@property (nonatomic, strong) LM18WidgetsRowView *widgetsRowView;
@property (nonatomic, strong) LM18NowPlayingCardView *cardView;
@property (nonatomic, strong) LM18PassThroughContainer *notifHeaderBar;
@property (nonatomic, strong) UILabel *notifHeaderLabel;
@property (nonatomic, strong) UIButton *notifClearButton;
@property (nonatomic, assign) CGFloat notifScrollOffset;
@property (nonatomic, assign) CGFloat notifRestOffsetY;
@property (nonatomic, assign) BOOL isNotifScrollRasterized;
@property (nonatomic, strong) NSTimer *notifScrollIdleTimer;
@property (nonatomic, strong) UIButton *flashlightButton;
@property (nonatomic, strong) UIButton *cameraButton;
@property (nonatomic, strong) UIView *homeBarPill;
@property (nonatomic, strong) UIPanGestureRecognizer *unlockPan;
// Expanded Album Art overlay
@property (nonatomic, strong) UIView *expandedOverlay;
@property (nonatomic, strong) UIImageView *expandedBackdropView;
@property (nonatomic, strong) UIView *expandedDimView;
@property (nonatomic, strong) UIView *expandedArtShadow;
@property (nonatomic, strong) UIImageView *expandedArtView;
// State
@property (nonatomic, assign) BOOL isExpanded;
@property (nonatomic, assign) BOOL isScreenAwake;
@property (nonatomic, assign) NSUInteger screenStateEpoch;
@property (nonatomic, assign) BOOL isAdjustingLayout;
@property (nonatomic, assign) BOOL isCurtainUnlocking;
@property (nonatomic, assign) BOOL torchIsOn;
@property (nonatomic, assign) BOOL passcodeActive;
@property (nonatomic, assign) BOOL cardVisible;
@property (nonatomic, assign) BOOL forceShowCard;
@property (nonatomic, assign) BOOL notificationsActive;
@property (nonatomic, assign) CFAbsoluteTime unlockSuppressUntil;
@property (nonatomic, assign) CFAbsoluteTime trackChangeGraceUntil;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic, strong) NSTimer *clockTimer;
@property (nonatomic, strong) NSTimer *pendingHideTimer;
@property (nonatomic, strong) UIImage *cachedWallpaperBlur;
@property (nonatomic, copy) NSString *lastTrackKey;
@property (nonatomic, copy) NSString *currentTrackTitle;
@property (nonatomic, strong) UIImage *cachedArtwork;
@property (nonatomic, strong) UIImage *cachedArtBlur;
@property (nonatomic, copy) NSString *pendingLaunchBundleID;
@property (nonatomic, assign) BOOL observersRegistered;
// iOS 18 Full-Screen Lock Screen Alarm / Timer Overlay
@property (nonatomic, strong) UIWindow *alarmWindow;
@property (nonatomic, strong) UIImageView *alarmBackdropView;
@property (nonatomic, strong) UIView *alarmDimView;
@property (nonatomic, strong) UIImageView *alarmIconView;
@property (nonatomic, strong) UILabel *alarmTimeLabel;
@property (nonatomic, strong) UILabel *alarmTitleLabel;
@property (nonatomic, strong) UIButton *alarmSnoozeButton;
@property (nonatomic, strong) UIButton *alarmStopButton;
@property (nonatomic, strong) NSTimer *alarmClockTimer;
@property (nonatomic, assign) BOOL alarmActive;
@property (nonatomic, assign) BOOL alarmCanSnooze;
@property (nonatomic, assign) NSInteger alarmSnoozeButtonIndex;
@property (nonatomic, assign) NSInteger alarmStopButtonIndex;
@property (nonatomic, strong) id activeAlarmAlertItem;
@property (nonatomic, strong) id activeAlarmBulletin;
@property (nonatomic, strong) id activeAlarmObserver;
@property (nonatomic, copy) NSString *activeAlarmBulletinID;
+ (LM18LockController *)sharedController;
- (void)handleAlarmBulletinAdded:(id)bulletin observer:(id)observer;
- (void)handleAlarmBulletinRemoved:(id)bulletin;
- (void)handleAlarmAlertItemActivated:(id)item;
- (void)handleAlarmAlertItemDeactivated:(id)item;
- (void)dismissAlarmOverlayAnimated:(BOOL)animated;
- (BOOL)isUnlockSuppressed;
- (void)attachToAwayView:(SBAwayView *)awayView;
- (void)layoutForAwayView:(SBAwayView *)awayView;
- (void)handleScreenWake;
- (void)handleScreenDim;
- (void)handleUnlockStarting;
- (void)handleUnlockCancelled;
- (void)handleUnlocked;
- (void)handleDoubleTapHomeOnLockScreen;
- (void)handleNotificationsDataChanged:(BOOL)isNewIncoming;
- (void)handleNewNotificationOrAlert;
- (void)refreshNowPlayingAnimated:(BOOL)animated;
- (void)hideStockClutterInAwayView:(SBAwayView *)awayView;
- (BOOL)isStockClutterView:(UIView *)view;
- (BOOL)isPasscodeView:(UIView *)view;
- (void)reloadThemePreferences;
- (void)syncClockAndWidgetsNow;
- (void)clearAllNotifications;
- (void)setNotifScrollPerformanceMode:(BOOL)active;
- (void)trackNotificationCenterRevealAtDistance:(CGFloat)distance;
- (void)finishNotificationCenterRevealAtDistance:(CGFloat)distance velocity:(CGFloat)velocity;
- (void)closeNotificationCenterAnimated:(BOOL)animated;
- (void)reloadNotificationCenter;
- (void)scheduleNotificationCenterPreparation;
- (BOOL)notificationCenterIsMoving;
- (CGRect)targetCardFrameForBounds:(CGRect)bounds hasNotifs:(BOOL)hasNotifs expanded:(BOOL)expanded;
@end

static __weak SBAwayBulletinListController *gLM18BulletinListController = nil;
static __weak SBBulletinListController *gLM18NCController = nil;
static NSMutableArray *gLM18UnreadNotifs = nil;
static NSCache *gLM18AppIconCache = nil;
static NSString *const kLM18NotificationCellReuseID = @"LM18NotifCardCell";
static const CGFloat kLM18NotificationRowHeight = 66.0f;
static BOOL gLM18BootstrappedFromNC = NO;
static BOOL gLM18OpeningNotification = NO;

static SBBulletinListController *LM18SystemBulletinList(void) {
    SBBulletinListController *list = gLM18NCController;
    if (list) return list;
    Class cls = NSClassFromString(@"SBBulletinListController");
    if ([cls respondsToSelector:@selector(sharedInstanceIfExists)]) {
        list = [cls sharedInstanceIfExists];
    }
    if (!list && [cls respondsToSelector:@selector(sharedInstance)]) {
        list = [cls sharedInstance];
    }
    return list;
}

static BOOL LM18IsSpringBoardUnlocked(void) {
    Class cls = NSClassFromString(@"SBAwayController");
    if (![cls respondsToSelector:@selector(sharedAwayControllerIfExists)]) return NO;
    SBAwayController *away = [cls sharedAwayControllerIfExists];
    return !away || ([away respondsToSelector:@selector(isLocked)] && ![away isLocked]);
}

static UIInterfaceOrientation LM18CurrentOrientation(void) {
    SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
    UIInterfaceOrientation orientation = [sb respondsToSelector:@selector(activeInterfaceOrientation)]
        ? [sb activeInterfaceOrientation] : sb.statusBarOrientation;
    if (orientation == 0) orientation = sb.statusBarOrientation;
    if (orientation == 0) orientation = UIInterfaceOrientationPortrait;
    return orientation;
}

static BOOL LM18IsLandscapeOrientation(UIInterfaceOrientation orientation) {
    return (orientation == UIInterfaceOrientationLandscapeLeft || orientation == UIInterfaceOrientationLandscapeRight);
}

static CGFloat LM18RotationAngleForOrientation(UIInterfaceOrientation orientation) {
    if (orientation == UIInterfaceOrientationLandscapeRight) return (CGFloat)(M_PI * 0.5);
    if (orientation == UIInterfaceOrientationLandscapeLeft)  return (CGFloat)(-M_PI * 0.5);
    if (orientation == UIInterfaceOrientationPortraitUpsideDown) return (CGFloat)M_PI;
    return 0.0f;
}

static CGSize LM18OrientedScreenSize(UIInterfaceOrientation orientation) {
    CGSize s = [UIScreen mainScreen].bounds.size;
    return LM18IsLandscapeOrientation(orientation) ? CGSizeMake(s.height, s.width) : s;
}

static BOOL LM18CanShowNotificationCenter(void) {
    if (!LM18IsSpringBoardUnlocked()) return NO;
    UIInterfaceOrientation orientation = LM18CurrentOrientation();
    return (orientation == UIInterfaceOrientationPortrait || LM18IsLandscapeOrientation(orientation));
}

static UIImage *LM18LockWallpaperImage(void) {
    Class cls = NSClassFromString(@"SBWallpaperView");
    if ([cls instancesRespondToSelector:@selector(initWithOrientation:variant:)]) {
        SBWallpaperView *wallpaper = [[cls alloc] initWithOrientation:UIImageOrientationUp variant:0];
        if (wallpaper.image) return wallpaper.image;
    }
    return [UIImage imageWithContentsOfFile:@"/var/mobile/Library/SpringBoard/LockBackgroundThumbnail.jpg"];
}

static CGRect LM18ClockHeaderFrame(CGRect bounds) {
    BOOL tall = bounds.size.height >= 520.0f;
    return CGRectMake(0.0f, tall ? 4.0f : 2.0f, bounds.size.width, tall ? 152.0f : 132.0f);
}

static CGRect LM18WidgetsFrame(CGRect bounds) {
    CGFloat top = bounds.size.height >= 520.0f ? 158.0f : 134.0f;
    return CGRectMake(0.0f, top, bounds.size.width, 52.0f);
}

static CGRect LM18HomeBarFrame(CGRect bounds) {
    return CGRectMake(floorf((bounds.size.width - 114.0f) * 0.5f), bounds.size.height - 12.0f, 114.0f, 4.0f);
}

static CGFloat LM18NotificationTopY(CGRect bounds, BOOL hasCard) {
    CGFloat widgetsBottom = CGRectGetMaxY(LM18WidgetsFrame(bounds));
    return widgetsBottom + (hasCard ? 172.0f : 32.0f);
}

static UIImage *LM18ClearXIconImage(void);

typedef NS_ENUM(NSUInteger, LM18NotificationSwipeRoute) {
    LM18NotificationSwipeStock,
    LM18NotificationSwipeReveal,
    LM18NotificationSwipeControlCenter,
    LM18NotificationSwipeControlCenterDismiss,
    LM18NotificationSwipeIgnore
};

static LM18NotificationSwipeRoute gLM18NotificationSwipeRoute = LM18NotificationSwipeStock;
static CGFloat gLM18NotificationCenterStartY = 0.0f;
static BOOL gLM18NotificationCenterVisible = NO;

static BOOL LM18ShouldFinishNotificationCenterSwipe(CGFloat distance, CGFloat velocity, CGFloat height) {
    if (height <= 0.0f || distance <= 0.0f || velocity <= -400.0f) return NO;
    return distance >= height * 0.18f || (distance >= 18.0f && velocity >= 450.0f);
}

static NSTimeInterval LM18NotificationCenterSettleDuration(CGFloat distance, CGFloat height) {
    CGFloat fraction = MIN(1.0f, fabsf(distance) / MAX(1.0f, height));
    return 0.24 + 0.28 * fraction;
}

static UIStatusBar *LM18MakeNotificationCenterStatusBar(CGFloat width) {
    Class cls = NSClassFromString(@"UIStatusBar");
    if (![cls instancesRespondToSelector:@selector(initWithFrame:showForegroundView:)]) return nil;

    CGRect frame = CGRectMake(0.0f, 0.0f, width, 20.0f);
    UIStatusBar *statusBar = [[cls alloc] initWithFrame:frame showForegroundView:YES];
    statusBar.userInteractionEnabled = NO;
    statusBar.backgroundColor = [UIColor clearColor];
    if ([statusBar respondsToSelector:@selector(requestStyle:animated:)]) {
        [statusBar requestStyle:UIStatusBarStyleBlackTranslucent animated:NO];
    }
    statusBar.frame = frame;
    return statusBar;
}

#import "LM18ControlCenter.inc"

static NSString *LM18BulletinKey(id b) {
    if (!b) return nil;
    @try {
        if ([b respondsToSelector:@selector(bulletinID)]) {
            NSString *bid = [(LM18BulletinStub *)b bulletinID];
            if ([bid isKindOfClass:[NSString class]] && bid.length > 0) return bid;
        }
        if ([b respondsToSelector:@selector(recordID)]) {
            NSString *rid = [(LM18BulletinStub *)b recordID];
            if ([rid isKindOfClass:[NSString class]] && rid.length > 0) return rid;
        }
        if ([b respondsToSelector:@selector(publisherBulletinID)]) {
            NSString *pid = [(LM18BulletinStub *)b publisherBulletinID];
            if ([pid isKindOfClass:[NSString class]] && pid.length > 0) return pid;
        }
    } @catch (NSException *e) {
    }
    return [NSString stringWithFormat:@"%p", b];
}

static NSString *LM18BulletinSectionID(id b) {
    if (!b) return nil;
    NSString *secID = nil;
    @try {
        if ([b respondsToSelector:@selector(sectionID)]) secID = [(LM18BulletinStub *)b sectionID];
        if (secID.length == 0 && [b respondsToSelector:@selector(section)]) secID = [(LM18BulletinStub *)b section];
    } @catch (NSException *e) {
    }
    return ([secID isKindOfClass:[NSString class]] && secID.length > 0) ? secID : nil;
}

static BOOL LM18IsRealUserBulletin(id b) {
    if (!b) return NO;
    NSString *secID = LM18BulletinSectionID(b);
    if (secID.length == 0) return NO;
    if ([secID rangeOfString:@"WeeApp" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [secID rangeOfString:@"weathernotifications" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [secID rangeOfString:@"ShareWidget" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [secID rangeOfString:@"SocialWidget" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [secID isEqualToString:@"com.apple.stocks"]) {
        return NO;
    }
    NSString *t = nil;
    NSString *m = nil;
    NSString *st = nil;
    @try {
        if ([b respondsToSelector:@selector(title)]) t = [(LM18BulletinStub *)b title];
        if ([b respondsToSelector:@selector(message)]) m = [(LM18BulletinStub *)b message];
        if ([b respondsToSelector:@selector(subtitle)]) st = [(LM18BulletinStub *)b subtitle];
    } @catch (NSException *e) {
    }
    return (t.length > 0 || m.length > 0 || st.length > 0);
}

static NSString *LM18AppDisplayNameForSectionID(NSString *secID) {
    if (secID.length == 0) return @"";
    @try {
        Class appCtrlCls = NSClassFromString(@"SBApplicationController");
        if (appCtrlCls && [appCtrlCls respondsToSelector:@selector(sharedInstance)]) {
            id app = [[appCtrlCls sharedInstance] applicationWithDisplayIdentifier:secID];
            if (app && [app respondsToSelector:@selector(displayName)]) {
                NSString *dn = [(LM18SBApplicationDisplayStub *)app displayName];
                if ([dn isKindOfClass:[NSString class]] && dn.length > 0) return dn;
            }
        }
    } @catch (NSException *e) {
    }
    NSArray *parts = [secID componentsSeparatedByString:@"."];
    NSString *last = (parts.count > 0) ? [parts lastObject] : secID;
    return [last capitalizedString];
}

static UIImage *LM18FallbackBadgeIcon(NSString *label) {
    CGSize sz = CGSizeMake(32.0f, 32.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, 32.0f, 32.0f) cornerRadius:8.0f];
    [[UIColor colorWithRed:0.24f green:0.52f blue:0.96f alpha:1.0f] setFill];
    [bp fill];
    NSString *ch = (label.length > 0) ? [[label substringToIndex:1] uppercaseString] : @"!";
    UIFont *f = [UIFont boldSystemFontOfSize:17.0f];
    CGSize ts = [ch sizeWithFont:f];
    [[UIColor whiteColor] setFill];
    [ch drawAtPoint:CGPointMake(floorf((float)((32.0f - ts.width) * 0.5f)), floorf((float)((32.0f - ts.height) * 0.5f))) withFont:f];
    (void)ctx;
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LM18AppIconForSectionID(NSString *secID, NSString *fallbackName) {
    if (secID.length == 0) return LM18FallbackBadgeIcon(fallbackName);
    if (!gLM18AppIconCache) {
        gLM18AppIconCache = [[NSCache alloc] init];
        gLM18AppIconCache.countLimit = 40;
    }
    UIImage *cached = [gLM18AppIconCache objectForKey:secID];
    if (cached) return cached;

    UIImage *icon = nil;
    @try {
        if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
            icon = [UIImage _applicationIconImageForBundleIdentifier:secID format:0 scale:[UIScreen mainScreen].scale];
        }
    } @catch (NSException *e) {
    }
    if (!icon) {
        @try {
            Class icCls = NSClassFromString(@"SBIconController");
            if (icCls && [icCls respondsToSelector:@selector(sharedInstance)]) {
                id ic = [icCls sharedInstance];
                id model = (ic && [ic respondsToSelector:@selector(model)]) ? [(LM18SBIconControllerStub *)ic model] : nil;
                id sbIcon = (model && [model respondsToSelector:@selector(applicationIconForDisplayIdentifier:)])
                    ? [(LM18SBIconModelStub *)model applicationIconForDisplayIdentifier:secID] : nil;
                if (sbIcon && [sbIcon respondsToSelector:@selector(getIconImage:)]) {
                    icon = [(LM18SBIconStub *)sbIcon getIconImage:2];
                    if (!icon) icon = [(LM18SBIconStub *)sbIcon getIconImage:1];
                }
            }
        } @catch (NSException *e) {
        }
    }
    if (icon && icon.size.width > 0.0f && icon.size.height > 0.0f) {
        CGSize size = CGSizeMake(32.0f, 32.0f);
        CGFloat scale = MAX(size.width / icon.size.width, size.height / icon.size.height);
        CGFloat width = icon.size.width * scale;
        CGFloat height = icon.size.height * scale;
        CGRect rect = CGRectMake((size.width - width) * 0.5f, (size.height - height) * 0.5f, width, height);
        UIGraphicsBeginImageContextWithOptions(size, NO, 0.0f);
        [icon drawInRect:rect];
        UIImage *preparedIcon = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (preparedIcon) icon = preparedIcon;
    } else {
        icon = LM18FallbackBadgeIcon(fallbackName.length > 0 ? fallbackName : secID);
    }
    if (icon) {
        [gLM18AppIconCache setObject:icon forKey:secID];
    }
    return icon;
}

static NSString *LM18RelativeTimeString(NSDate *date) {
    if (!date) return LM18IsVietnamese() ? @"b\u00e2y gi\u1edd" : @"now";
    NSTimeInterval dt = [[NSDate date] timeIntervalSinceDate:date];
    if (dt < 60.0) {
        return LM18IsVietnamese() ? @"b\u00e2y gi\u1edd" : @"now";
    }
    if (dt < 3600.0) {
        int mins = (int)(dt / 60.0);
        return LM18IsVietnamese()
            ? [NSString stringWithFormat:@"%d ph\u00fat tr\u01b0\u1edbc", mins]
            : [NSString stringWithFormat:@"%dm ago", mins];
    }
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *nowC = [cal components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:[NSDate date]];
    NSDateComponents *dC = [cal components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit | NSHourCalendarUnit | NSMinuteCalendarUnit) fromDate:date];
    if (nowC.year == dC.year && nowC.month == dC.month && nowC.day == dC.day) {
        return [NSString stringWithFormat:@"%02d:%02d", (int)dC.hour, (int)dC.minute];
    }
    if (dt < 172800.0) {
        return LM18IsVietnamese() ? @"H\u00f4m qua" : @"Yesterday";
    }
    return [NSString stringWithFormat:@"%02d/%02d", (int)dC.day, (int)dC.month];
}

static NSDate *LM18DateFromBulletin(id b) {
    NSDate *d = nil;
    @try {
        if ([b respondsToSelector:@selector(date)]) {
            id obj = [(LM18BulletinStub *)b date];
            if ([obj isKindOfClass:[NSDate class]]) d = (NSDate *)obj;
        }
        if (!d && [b respondsToSelector:@selector(recencyDate)]) {
            id obj = [(LM18BulletinStub *)b recencyDate];
            if ([obj isKindOfClass:[NSDate class]]) d = (NSDate *)obj;
        }
        if (!d && [b respondsToSelector:@selector(lastInterruptDate)]) {
            id obj = [(LM18BulletinStub *)b lastInterruptDate];
            if ([obj isKindOfClass:[NSDate class]]) d = (NSDate *)obj;
        }
    } @catch (NSException *e) {
    }
    return d ? d : [NSDate date];
}

static NSUInteger LM18IndexOfUnreadNotification(NSString *key) {
    for (NSUInteger index = 0; index < gLM18UnreadNotifs.count; index++) {
        NSDictionary *entry = [gLM18UnreadNotifs objectAtIndex:index];
        if ([[entry objectForKey:@"key"] isEqualToString:key]) return index;
    }
    return NSNotFound;
}

static BOOL LM18UpsertUnreadBulletin(id b, BOOL insertAtTop) {
    if (!LM18IsRealUserBulletin(b)) return NO;
    NSString *key = LM18BulletinKey(b);
    NSString *secID = LM18BulletinSectionID(b);
    if (key.length == 0 || secID.length == 0) return NO;
    if (!gLM18UnreadNotifs) gLM18UnreadNotifs = [[NSMutableArray alloc] init];

    NSString *rawTitle = nil;
    NSString *rawSub = nil;
    NSString *rawMsg = nil;
    @try {
        if ([b respondsToSelector:@selector(title)]) rawTitle = [(LM18BulletinStub *)b title];
        if ([b respondsToSelector:@selector(subtitle)]) rawSub = [(LM18BulletinStub *)b subtitle];
        if ([b respondsToSelector:@selector(message)]) rawMsg = [(LM18BulletinStub *)b message];
    } @catch (NSException *e) {
    }
    NSString *appName = LM18AppDisplayNameForSectionID(secID);
    NSString *headline = (rawTitle.length > 0) ? rawTitle : appName;
    NSString *body = @"";
    if (rawSub.length > 0 && rawMsg.length > 0) {
        body = [NSString stringWithFormat:@"%@: %@", rawSub, rawMsg];
    } else if (rawMsg.length > 0) {
        body = rawMsg;
    } else if (rawSub.length > 0) {
        body = rawSub;
    }
    NSDate *date = LM18DateFromBulletin(b);

    NSDictionary *entry = [NSDictionary dictionaryWithObjectsAndKeys:
                           key, @"key",
                           secID, @"sectionID",
                           headline ? headline : @"", @"title",
                           body ? body : @"", @"body",
                           date, @"date",
                           b, @"bulletin",
                           nil];

    NSUInteger index = LM18IndexOfUnreadNotification(key);
    if (index != NSNotFound) {
        [gLM18UnreadNotifs replaceObjectAtIndex:index withObject:entry];
        return NO;
    }
    if (insertAtTop) {
        [gLM18UnreadNotifs insertObject:entry atIndex:0];
    } else {
        [gLM18UnreadNotifs addObject:entry];
    }
    while (gLM18UnreadNotifs.count > 40) {
        [gLM18UnreadNotifs removeLastObject];
    }
    return YES;
}

static BOOL LM18RemoveUnreadBulletinObj(id b) {
    if (!b || !gLM18UnreadNotifs || gLM18UnreadNotifs.count == 0) return NO;
    NSString *key = LM18BulletinKey(b);
    BOOL removed = NO;
    for (NSInteger i = (NSInteger)gLM18UnreadNotifs.count - 1; i >= 0; i--) {
        NSDictionary *entry = [gLM18UnreadNotifs objectAtIndex:(NSUInteger)i];
        if ([entry objectForKey:@"bulletin"] == b || (key.length > 0 && [[entry objectForKey:@"key"] isEqualToString:key])) {
            [gLM18UnreadNotifs removeObjectAtIndex:(NSUInteger)i];
            removed = YES;
        }
    }
    return removed;
}

static void LM18ClearBulletinFromSystemObservers(id b, NSString *secID) {
    if (!b || secID.length == 0) return;
    NSSet *bSet = [NSSet setWithObject:b];

    // 1. Clear via Notification Center's BBObserver (syncs with Notification Center & SpringBoard!)
    SBBulletinListController *nc = LM18SystemBulletinList();
    if (nc) {
        @try {
            id obs = [nc valueForKey:@"_observer"];
            if (obs && [obs respondsToSelector:@selector(clearBulletins:inSection:)]) {
                [(LM18BBObserverStub *)obs clearBulletins:bSet inSection:secID];
            }
        } @catch (NSException *e) {
        }
    }

    // 2. Also clear via AwayBulletinListController's BBObserver if alive
    SBAwayBulletinListController *ablc = gLM18BulletinListController;
    if (ablc) {
        @try {
            id obs = [ablc valueForKey:@"_observer"];
            if (obs && [obs respondsToSelector:@selector(clearBulletins:inSection:)]) {
                [(LM18BBObserverStub *)obs clearBulletins:bSet inSection:secID];
            }
        } @catch (NSException *e) {
        }
    }
}

static void LM18BootstrapUnreadFromNotificationCenter(void) {
    if (gLM18BootstrappedFromNC) return;
    SBBulletinListController *nc = LM18SystemBulletinList();
    if (!nc) return;
    gLM18NCController = nc;

    NSArray *sections = nil;
    for (NSString *key in [NSArray arrayWithObjects:@"_listSections", @"_sections", nil]) {
        @try {
            id value = [nc valueForKey:key];
            if ([value isKindOfClass:[NSArray class]]) {
                sections = value;
                break;
            }
        } @catch (NSException *e) {
        }
    }
    if (!sections) return;
    gLM18BootstrappedFromNC = YES;
    for (id section in sections) {
        @try {
            id bulletins = [section respondsToSelector:@selector(bulletins)]
                ? [(LM18BulletinItemStub *)section bulletins] : [section valueForKey:@"_bulletins"];
            if ([bulletins isKindOfClass:[NSArray class]]) {
                for (id bulletin in (NSArray *)bulletins) LM18UpsertUnreadBulletin(bulletin, NO);
            }
        } @catch (NSException *e) {
        }
    }
}

static void LM18DarwinPrefsChangedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[LM18LockController sharedController] reloadThemePreferences];
    });
}

static int gLM18AppTopEdgeSide = 0;
static CFTimeInterval gLM18AppTopEdgeTime = 0.0;

static BOOL gLM18ForceReboundSound = YES;
static BOOL gLM18EnableFloatingBanner = YES;
static BOOL gLM18SuiteSoundPrefLoaded = NO;

static void LM18ReloadSuiteSoundPreference(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.solidglass.ios18suite.plist"];
    id v = d ? [d objectForKey:@"forceReboundSound"] : nil;
    gLM18ForceReboundSound = v ? [v boolValue] : YES;
    id bv = d ? [d objectForKey:@"enableFloatingBanner"] : nil;
    gLM18EnableFloatingBanner = bv ? [bv boolValue] : YES;
    gLM18SuiteSoundPrefLoaded = YES;
}

static BOOL LM18ShouldForceReboundSound(void) {
    if (!gLM18SuiteSoundPrefLoaded) LM18ReloadSuiteSoundPreference();
    return gLM18ForceReboundSound;
}

static BOOL LM18ShouldUseFloatingBanner(void) {
    if (!gLM18SuiteSoundPrefLoaded) LM18ReloadSuiteSoundPreference();
    return gLM18EnableFloatingBanner;
}

@interface LM18FloatingBannerController : NSObject
+ (LM18FloatingBannerController *)sharedBanner;
- (void)showBulletin:(id)bulletin;
- (void)showTestBannerPreview;
- (void)dismissAnimated:(BOOL)animated;
@end

static CFTimeInterval gLM18LastReboundPlayTime = 0.0;

static void LM18PlayReboundAlertSound(BOOL bypassRateLimit) {
    CFTimeInterval now = CACurrentMediaTime();
    if (!bypassRateLimit && (now - gLM18LastReboundPlayTime) < 0.35) {
        return;
    }
    gLM18LastReboundPlayTime = now;

    // Play native iOS 6 alert sound 1007 (/System/Library/Audio/UISounds/sms-received1.caf),
    // which iOS18Suite's postinst replaces with iOS 18 Rebound (and restores on uninstall).
    // Automatically respects hardware Mute switch, Ringer volume, Vibration, Lock Screen & Music mixing!
    AudioServicesPlayAlertSound((SystemSoundID)1007);
}

static void LM18SuitePrefsChangedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LM18ReloadSuiteSoundPreference();
    });
}

static void LM18TestReboundCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LM18PlayReboundAlertSound(YES);
        [[LM18FloatingBannerController sharedBanner] showTestBannerPreview];
    });
}

static void LM18TopEdgeSwipeCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!name) return;
    if (CFStringCompare(name, CFSTR("com.lockmusic18.topRightSwipe"), 0) == kCFCompareEqualTo) {
        gLM18AppTopEdgeSide = 1;
        gLM18AppTopEdgeTime = CACurrentMediaTime();
    } else if (CFStringCompare(name, CFSTR("com.lockmusic18.topLeftSwipe"), 0) == kCFCompareEqualTo) {
        gLM18AppTopEdgeSide = -1;
        gLM18AppTopEdgeTime = CACurrentMediaTime();
    } else if (CFStringCompare(name, CFSTR("com.lockmusic18.bottomCCOpen"), 0) == kCFCompareEqualTo) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!LM18UseBottomEdgeControlCenter() || !LM18CanShowNotificationCenter()) return;
            LM18LockController *ctrl = [LM18LockController sharedController];
            if ([ctrl.controlCenter isVisible]) return;
            [[LM18FloatingBannerController sharedBanner] dismissAnimated:NO];
            [ctrl closeNotificationCenterAnimated:NO];
            [ctrl.controlCenter openAnimated];
        });
    }
}

static UIImage *LM18ControlCenterToggleIconImage(void) {
    static UIImage *cached = nil;
    if (cached) return cached;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(16.0f, 16.0f), NO, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor colorWithWhite:1.0f alpha:0.94f] setStroke];
    [[UIColor colorWithWhite:1.0f alpha:0.94f] setFill];
    // Top switch track + right knob
    UIBezierPath *topTrack = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.5f, 2.2f, 13.0f, 5.2f) cornerRadius:2.6f];
    topTrack.lineWidth = 1.2f;
    [topTrack stroke];
    CGContextFillEllipseInRect(ctx, CGRectMake(10.0f, 3.3f, 3.0f, 3.0f));
    // Bottom switch track + left knob
    UIBezierPath *botTrack = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.5f, 8.8f, 13.0f, 5.2f) cornerRadius:2.6f];
    botTrack.lineWidth = 1.2f;
    [botTrack stroke];
    CGContextFillEllipseInRect(ctx, CGRectMake(3.0f, 9.9f, 3.0f, 3.0f));
    cached = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return cached;
}

static void P18AttachAndActivateOverlayIfNeeded(UIView *lv);

@implementation LM18LockController

+ (LM18LockController *)sharedController {
    static LM18LockController *shared = nil;
    if (!shared) {
        shared = [[LM18LockController alloc] init];
    }
    return shared;
}

- (id)init {
    self = [super init];
    if (self) {
        self.isScreenAwake = YES;
        self.controlCenter = [[LM18ControlCenter alloc] init];
        self.controlCenter.delegate = self;
        [self registerObserversIfNeeded];
        [self scheduleNotificationCenterPreparation];
        [self.controlCenter schedulePreparation];
    }
    return self;
}

- (void)registerObserversIfNeeded {
    if (self.observersRegistered) return;
    self.observersRegistered = YES;
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(onMediaNotification:) name:@"SBMediaNowPlayingChangedNotification" object:nil];
    [nc addObserver:self selector:@selector(onMediaNotification:) name:@"SBMediaNowPlayingAppChangedNotification" object:nil];
    [nc addObserver:self selector:@selector(onMediaNotification:) name:@"SBMediaNowPlayingPlaybackStateChangedNotification" object:nil];
    NSString *mrInfoNotif = LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoDidChangeNotification", @"kMRMediaRemoteNowPlayingInfoDidChangeNotification");
    NSString *mrPlayNotif = LM18MRSymbolString("kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification");
    NSString *mrAppNotif  = LM18MRSymbolString("kMRMediaRemoteNowPlayingApplicationDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification");
    [nc addObserver:self selector:@selector(onMediaNotification:) name:mrInfoNotif object:nil];
    [nc addObserver:self selector:@selector(onMediaNotification:) name:mrPlayNotif object:nil];
    [nc addObserver:self selector:@selector(onMediaNotification:) name:mrAppNotif object:nil];
    if (![mrInfoNotif isEqualToString:@"kMRMediaRemoteNowPlayingInfoDidChangeNotification"]) {
        [nc addObserver:self selector:@selector(onMediaNotification:) name:@"kMRMediaRemoteNowPlayingInfoDidChangeNotification" object:nil];
    }
    [nc addObserver:self selector:@selector(onMediaNotification:) name:MPMusicPlayerControllerNowPlayingItemDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onMediaNotification:) name:MPMusicPlayerControllerPlaybackStateDidChangeNotification object:nil];
    LM18RegisterMediaRemoteNotifications();
    [nc addObserver:self selector:@selector(onBatteryOrTimeNotification:) name:UIDeviceBatteryLevelDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onBatteryOrTimeNotification:) name:UIDeviceBatteryStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onBatteryOrTimeNotification:) name:UIApplicationSignificantTimeChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onNotificationCenterMemoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    [nc addObserver:self selector:@selector(onPasscodeDismissedNotification:) name:@"LM18PasscodeDismissedNotification" object:nil];

    LM18ReloadUserPreferences();
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    LM18DarwinPrefsChangedCallback,
                                    CFSTR("com.solidglass.lockmusic18/prefsChanged"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    LM18TopEdgeSwipeCallback,
                                    CFSTR("com.lockmusic18.topRightSwipe"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    LM18TopEdgeSwipeCallback,
                                    CFSTR("com.lockmusic18.topLeftSwipe"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    LM18TopEdgeSwipeCallback,
                                    CFSTR("com.lockmusic18.bottomCCOpen"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    static int sBottomCCGestureToken = -1;
    if (sBottomCCGestureToken < 0) {
        notify_register_dispatch("com.lockmusic18.bottomCCGesture",
                                 &sBottomCCGestureToken,
                                 dispatch_get_main_queue(),
                                 ^(int tok) {
            uint64_t state = 0;
            if (notify_get_state(tok, &state) != NOTIFY_STATUS_OK) return;
            uint8_t phase = (uint8_t)((state >> 60) & 0xFu);
            int16_t dHalf = (int16_t)((state >> 44) & 0xFFFFu);
            int16_t vRaw  = (int16_t)((state >> 28) & 0xFFFFu);
            CGFloat dist = (CGFloat)dHalf * 0.5f;
            CGFloat vel  = (CGFloat)vRaw;
            if (!LM18UseBottomEdgeControlCenter() || !LM18CanShowNotificationCenter()) return;
            LM18LockController *ctrl = [LM18LockController sharedController];
            if (phase == 1) {
                if ([ctrl.controlCenter isVisible]) return;
                [[LM18FloatingBannerController sharedBanner] dismissAnimated:NO];
                [ctrl closeNotificationCenterAnimated:NO];
                [ctrl.controlCenter prepareReveal];
                [ctrl.controlCenter trackRevealAtDistance:MAX(1.0f, dist)];
            } else if (phase == 2) {
                [ctrl.controlCenter trackRevealAtDistance:MAX(0.0f, dist)];
            } else if (phase == 3) {
                [ctrl.controlCenter finishRevealAtDistance:MAX(0.0f, dist) velocity:vel];
            } else if (phase == 4) {
                [ctrl.controlCenter cancelReveal];
            }
        });
    }

    static int sBlankedScreenToken = -1;
    if (sBlankedScreenToken < 0) {
        notify_register_dispatch("com.apple.springboard.hasBlankedScreen",
                                 &sBlankedScreenToken,
                                 dispatch_get_main_queue(),
                                 ^(int tok) {
            uint64_t blanked = 0;
            if (notify_get_state(tok, &blanked) != NOTIFY_STATUS_OK) return;
            LM18LockController *ctrl = [LM18LockController sharedController];
            if (blanked != 0) {
                if (ctrl.isScreenAwake) {
                    [ctrl handleScreenDim];
                }
            } else {
                if ([ctrl isUnlockSuppressed]) return;
                Class awayCls = NSClassFromString(@"SBAwayController");
                SBAwayController *ac = (awayCls && [awayCls respondsToSelector:@selector(sharedAwayControllerIfExists)])
                    ? [awayCls sharedAwayControllerIfExists] : nil;
                if (!ac) return;
                if ([ac respondsToSelector:@selector(isLocked)] && ![ac isLocked]) return;
                BOOL needsResume = !ctrl.isScreenAwake || !ctrl.clockTimer
                    || (ctrl.cardVisible && ctrl.cardView.isPlaying
                        && (!ctrl.progressTimer || !ctrl.cardView.waveformView.animating));
                if (needsResume) {
                    [ctrl handleScreenWake];
                    SBAwayView *av = [ac respondsToSelector:@selector(awayView)] ? [ac awayView] : nil;
                    if (av && ctrl.awayView != av) {
                        [ctrl attachToAwayView:av];
                    }
                }
            }
        });
    }

    [UIDevice currentDevice].batteryMonitoringEnabled = YES;
    @try {
        [[MPMusicPlayerController iPodMusicPlayer] beginGeneratingPlaybackNotifications];
    } @catch (NSException *e) {
    }
}

- (void)onMediaNotification:(NSNotification *)note {
    LM18RequestMediaRemoteSync(NO, ^{
        [[LM18LockController sharedController] refreshNowPlayingAnimated:NO];
    });
    [self refreshNowPlayingAnimated:YES];
}

- (void)onBatteryOrTimeNotification:(NSNotification *)note {
    [self.clockHeaderView updateClockAndDate];
    [self.widgetsRowView refreshWidgets];
    [self.notificationCenterClock updateClockAndDate];
    [self.notificationCenterWidgets refreshWidgets];
}

- (void)onPasscodeDismissedNotification:(NSNotification *)note {
    [self handleUnlockCancelled];
}

- (void)reloadThemePreferences {
    LM18ReloadUserPreferences();
    [self.clockHeaderView applyThemeColors];
    [self.widgetsRowView refreshWidgets];
    [self.notificationCenterClock applyThemeColors];
    [self.notificationCenterWidgets refreshWidgets];
    [self.controlCenter handlePreferencesChanged];
}

- (void)syncClockAndWidgetsNow {
    [self.clockHeaderView updateClockAndDate];
    static CFAbsoluteTime lastWidSync = 0.0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - lastWidSync >= 2.0) {
        lastWidSync = now;
        [self.widgetsRowView refreshWidgets];
        [self refreshNotificationTimestamps];
    }
}

- (BOOL)isUnlockSuppressed {
    return (CFAbsoluteTimeGetCurrent() < self.unlockSuppressUntil);
}

#pragma mark - Stock View Classification & Hiding

- (BOOL)isPasscodeView:(UIView *)view {
    if (!view) return NO;
    NSString *cls = NSStringFromClass([view class]);
    if (!cls || [cls hasPrefix:@"LM18"] || [cls hasPrefix:@"P18"]) return NO;
    return ([cls rangeOfString:@"DeviceLockView" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"PasscodeLockView" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"PasscodeView" options:NSCaseInsensitiveSearch].location != NSNotFound);
}

- (BOOL)isStockClutterView:(UIView *)view {
    if (!view) return NO;
    NSString *cls = NSStringFromClass([view class]);
    if (!cls || [cls hasPrefix:@"LM18"]) return NO;
    if ([cls rangeOfString:@"AwayDateView" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"TPLCDView" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"TopBar" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"LockBar" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"NowPlayingArt" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"AlbumArt" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"ChargingView" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"BatteryCharging" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([cls rangeOfString:@"BulletinList" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}

- (void)hideStockClutterInAwayView:(SBAwayView *)awayView {
    if (!awayView) return;

    NSArray *keys = [NSArray arrayWithObjects:@"_awayDateView", @"_dateView", @"_topBar", @"_lockBar", @"_nowPlayingArtView", @"_albumArtView", @"_chargingView", @"_bulletinView", nil];
    for (NSString *k in keys) {
        @try {
            id obj = [awayView valueForKey:k];
            if ([obj isKindOfClass:[UIView class]]) {
                UIView *v = (UIView *)obj;
                v.alpha = 0.0f;
                v.hidden = YES;
                v.userInteractionEnabled = NO;
            }
        } @catch (NSException *e) {
        }
    }

    BOOL foundVisiblePasscode = NO;
    for (UIView *sub in awayView.subviews) {
        if (sub == self.lockContainer || sub == self.expandedOverlay) continue;
        if ([self isPasscodeView:sub]) {
            if (!sub.hidden && sub.alpha > 0.05f) foundVisiblePasscode = YES;
        } else if ([self isStockClutterView:sub]) {
            sub.hidden = YES;
            sub.alpha = 0.0f;
            sub.userInteractionEnabled = NO;
        }
    }
    if (foundVisiblePasscode != self.passcodeActive) {
        self.passcodeActive = foundVisiblePasscode;
        [self updateOwnViewsVisibility];
    }
}

- (void)updateOwnViewsVisibility {
    BOOL hideAll = (self.passcodeActive || ([self isUnlockSuppressed] && !self.isCurtainUnlocking));
    self.lockContainer.hidden = hideAll;
    if (hideAll) {
        self.cardView.hidden = YES;
        self.expandedOverlay.hidden = YES;
        self.notifHeaderBar.hidden = YES;
        self.notifTableView.hidden = YES;
    } else {
        self.cardView.hidden = !self.cardVisible;
        self.expandedOverlay.hidden = !self.isExpanded;
        self.widgetsRowView.alpha = self.isExpanded ? 0.0f : 1.0f;
        self.notifHeaderBar.hidden = (!self.notificationsActive || self.isExpanded);
        self.notifTableView.hidden = (!self.notificationsActive || self.isExpanded);
        self.notifTableView.userInteractionEnabled = (self.notificationsActive && !self.isExpanded);
    }
}

#pragma mark - Pure iOS 18 Notification Center Engine (Powered by SBBulletinListController)

- (BOOL)hasVisibleNotificationsInAwayView:(SBAwayView *)awayView {
    (void)awayView;
    return (gLM18UnreadNotifs != nil && gLM18UnreadNotifs.count > 0);
}

- (CGFloat)notificationRestTopYForBounds:(CGRect)bounds {
    BOOL hasCard = self.cardVisible && !self.isExpanded && ![self isUnlockSuppressed];
    return LM18NotificationTopY(bounds, hasCard);
}

- (CGRect)bulletinZoneRectForBounds:(CGRect)bounds {
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    CGFloat bottomButtonsTop = h - 74.0f;
    CGFloat topY = 22.0f;
    CGFloat availH = MAX(140.0f, bottomButtonsTop - topY);
    return CGRectMake(0.0f, topY, w, floorf((float)availH));
}

- (void)refreshNotificationTimestampsInTable:(UITableView *)tableView entries:(NSArray *)entries {
    if (!tableView || tableView.hidden) return;
    NSArray *visible = [tableView indexPathsForVisibleRows];
    for (NSIndexPath *ip in visible) {
        if (ip.row >= 0 && ip.row < (NSInteger)entries.count) {
            NSDictionary *entry = [entries objectAtIndex:(NSUInteger)ip.row];
            LM18NotifCardCell *cell = (LM18NotifCardCell *)[tableView cellForRowAtIndexPath:ip];
            if ([cell isKindOfClass:[LM18NotifCardCell class]] && !cell.isSliding) {
                cell.timeLabel.text = LM18RelativeTimeString([entry objectForKey:@"date"]);
            }
        }
    }
}

- (void)refreshNotificationTimestamps {
    [self refreshNotificationTimestampsInTable:self.notifTableView entries:gLM18UnreadNotifs];
}

- (void)setNotifScrollPerformanceMode:(BOOL)active {
    if (active) {
        if (!self.isNotifScrollRasterized) {
            self.isNotifScrollRasterized = YES;
            [self.cardView.waveformView setAnimating:NO];
            CGFloat sc = [UIScreen mainScreen].scale;
            if (self.cardView) {
                self.cardView.layer.rasterizationScale = sc;
                self.cardView.layer.shouldRasterize = YES;
            }
            if (self.clockHeaderView) {
                self.clockHeaderView.layer.rasterizationScale = sc;
                self.clockHeaderView.layer.shouldRasterize = YES;
            }
            if (self.widgetsRowView) {
                self.widgetsRowView.layer.rasterizationScale = sc;
                self.widgetsRowView.layer.shouldRasterize = YES;
            }
        }
        [self.notifScrollIdleTimer invalidate];
        self.notifScrollIdleTimer = [NSTimer scheduledTimerWithTimeInterval:0.22
                                                                     target:self
                                                                   selector:@selector(onNotifScrollIdleTimerFired)
                                                                   userInfo:nil
                                                                    repeats:NO];
    } else {
        [self.notifScrollIdleTimer invalidate];
        self.notifScrollIdleTimer = nil;
        if (self.isNotifScrollRasterized) {
            self.isNotifScrollRasterized = NO;
            if (self.cardView) self.cardView.layer.shouldRasterize = NO;
            if (self.clockHeaderView) self.clockHeaderView.layer.shouldRasterize = NO;
            if (self.widgetsRowView) self.widgetsRowView.layer.shouldRasterize = NO;
            if (self.cardVisible && self.isScreenAwake && self.cardView && self.cardView.isPlaying &&
                !self.cardView.hidden && self.cardView.alpha > 0.15f && !self.isExpanded) {
                [self.cardView.waveformView setAnimating:YES];
            }
        }
    }
}

- (void)onNotifScrollIdleTimerFired {
    self.notifScrollIdleTimer = nil;
    UITableView *tv = self.notifTableView;
    if (tv && (tv.isTracking || tv.isDragging || tv.isDecelerating)) {
        self.notifScrollIdleTimer = [NSTimer scheduledTimerWithTimeInterval:0.20
                                                                     target:self
                                                                   selector:@selector(onNotifScrollIdleTimerFired)
                                                                   userInfo:nil
                                                                    repeats:NO];
        return;
    }
    [self setNotifScrollPerformanceMode:NO];
}

- (void)applyNotificationScrollOffset:(CGFloat)scrollDelta {
    if (!self.lockContainer || self.isExpanded || self.passcodeActive || self.isCurtainUnlocking) return;
    if (!CGAffineTransformIsIdentity(self.lockContainer.transform)) return;

    CGFloat dy = MAX(0.0f, MIN(420.0f, scrollDelta));
    self.notifScrollOffset = dy;
    CGAffineTransform shift = (dy > 0.5f) ? CGAffineTransformMakeTranslation(0.0f, -dy) : CGAffineTransformIdentity;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    self.clockHeaderView.transform = shift;
    self.clockHeaderView.alpha = (dy <= 10.0f) ? 1.0f : MAX(0.0f, MIN(1.0f, 1.0f - (dy - 10.0f) / 95.0f));

    self.widgetsRowView.transform = shift;
    self.widgetsRowView.alpha = self.isExpanded ? 0.0f : ((dy <= 45.0f) ? 1.0f : MAX(0.0f, MIN(1.0f, 1.0f - (dy - 45.0f) / 90.0f)));

    if (self.cardVisible && !self.cardView.hidden) {
        self.cardView.transform = shift;
        CGFloat cardAlpha = (dy <= 175.0f) ? 1.0f : MAX(0.0f, MIN(1.0f, 1.0f - (dy - 175.0f) / 115.0f));
        self.cardView.alpha = cardAlpha;
        self.cardView.userInteractionEnabled = (cardAlpha > 0.25f);
    }

    if (self.notifHeaderBar && !self.notifHeaderBar.hidden) {
        self.notifHeaderBar.transform = shift;
        CGFloat curY = self.notifHeaderBar.frame.origin.y;
        CGFloat hdrAlpha = (curY >= 24.0f) ? 1.0f : MAX(0.0f, MIN(1.0f, (curY - 4.0f) / 20.0f));
        self.notifHeaderBar.alpha = hdrAlpha;
        self.notifHeaderBar.userInteractionEnabled = (hdrAlpha > 0.25f);
    }

    [CATransaction commit];
}

- (void)resetNotificationScrollAnimated:(BOOL)animated {
    self.notifScrollOffset = 0.0f;
    [self setNotifScrollPerformanceMode:NO];
    void (^applyReset)(void) = ^{
        self.clockHeaderView.transform = CGAffineTransformIdentity;
        self.clockHeaderView.alpha = 1.0f;
        self.widgetsRowView.transform = CGAffineTransformIdentity;
        self.widgetsRowView.alpha = self.isExpanded ? 0.0f : 1.0f;
        if (self.cardVisible) {
            self.cardView.transform = CGAffineTransformIdentity;
            self.cardView.alpha = 1.0f;
            self.cardView.userInteractionEnabled = YES;
        }
        if (self.notifHeaderBar) {
            self.notifHeaderBar.transform = CGAffineTransformIdentity;
            self.notifHeaderBar.alpha = 1.0f;
            self.notifHeaderBar.userInteractionEnabled = YES;
        }
    };
    if (animated) {
        LM18FluidAnimate(0.28, applyReset, nil);
    } else {
        applyReset();
    }
    if (self.notifTableView) {
        CGFloat targetY = self.notifRestOffsetY;
        if (fabsf((float)(self.notifTableView.contentOffset.y - targetY)) > 1.0f) {
            [self.notifTableView setContentOffset:CGPointMake(0.0f, targetY) animated:animated];
        }
    }
}

#pragma mark - UITableViewDataSource / UITableViewDelegate / UIScrollViewDelegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSArray *entries = tableView == self.notificationCenterTable ? self.notificationCenterEntries : gLM18UnreadNotifs;
    return (NSInteger)entries.count;
}

- (void)configureNotificationCell:(LM18NotifCardCell *)cell entry:(NSDictionary *)entry cachedIconOnly:(BOOL)cachedIconOnly {
    cell.notificationEntry = entry;
    NSString *sectionID = [entry objectForKey:@"sectionID"];
    NSString *title = [entry objectForKey:@"title"];
    UIImage *icon = nil;
    if (cachedIconOnly) {
        icon = [gLM18AppIconCache objectForKey:sectionID];
        if (!icon) self.notificationCenterNeedsReload = YES;
    } else {
        icon = LM18AppIconForSectionID(sectionID, title);
    }
    [cell configureWithTitle:title body:[entry objectForKey:@"body"]
                     timeText:LM18RelativeTimeString([entry objectForKey:@"date"]) icon:icon];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL fromCenter = tableView == self.notificationCenterTable;
    NSArray *entries = fromCenter ? self.notificationCenterEntries : gLM18UnreadNotifs;
    NSDictionary *entry = indexPath.row >= 0 && indexPath.row < (NSInteger)entries.count
        ? [entries objectAtIndex:(NSUInteger)indexPath.row] : nil;

    if (fromCenter && entry) {
        NSString *key = [entry objectForKey:@"key"];
        LM18NotifCardCell *prepared = [self.preparedNotificationCenterCells objectForKey:key];
        if (prepared) {
            [self.preparedNotificationCenterCells removeObjectForKey:key];
            if (prepared.notificationEntry == entry) return prepared;
        }
    }

    LM18NotifCardCell *cell = (LM18NotifCardCell *)[tableView dequeueReusableCellWithIdentifier:kLM18NotificationCellReuseID];
    if (!cell) cell = [[LM18NotifCardCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kLM18NotificationCellReuseID];
    cell.cellDelegate = self;
    BOOL cachedIconOnly = fromCenter && (self.notificationCenterOpening || [self notificationCenterIsMoving]);
    if (entry) [self configureNotificationCell:cell entry:entry cachedIconOnly:cachedIconOnly];
    return cell;
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    if (scrollView != self.notifTableView) return;
    LM18RestartLockScreenDimTimer();
    [self setNotifScrollPerformanceMode:YES];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.notifTableView) return;
    if (self.isAdjustingLayout) return;
    CGFloat dy = MAX(0.0f, scrollView.contentOffset.y - self.notifRestOffsetY);
    [self applyNotificationScrollOffset:dy];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView != self.notifTableView) return;
    if (!decelerate) {
        [self setNotifScrollPerformanceMode:NO];
    }
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView != self.notifTableView) return;
    [self setNotifScrollPerformanceMode:NO];
}

- (void)handleNotificationsDataChanged:(BOOL)isNewIncoming {
    if ([self notificationCenterIsMoving]) {
        self.notificationCenterNeedsReload = YES;
        return;
    }
    if (isNewIncoming && self.isExpanded) {
        [self setExpanded:NO animated:YES];
    }
    if (self.notifTableView) {
        [self.notifTableView reloadData];
    }
    [self reloadNotificationCenter];
    if (self.awayView && ![self isUnlockSuppressed]) {
        if (isNewIncoming) {
            [self resetNotificationScrollAnimated:NO];
        }
        [self layoutForAwayView:self.awayView];
    }
}

- (void)handleNewNotificationOrAlert {
    [self handleNotificationsDataChanged:YES];
}

#pragma mark - Notification Center

- (BOOL)notificationCenterIsMoving {
    UIWindow *window = self.notificationCenterWindow;
    if (!window || window.hidden) return NO;
    UIGestureRecognizerState state = self.notificationCenterDismissPan.state;
    return !self.notificationCenterTable.superview.userInteractionEnabled
        || state == UIGestureRecognizerStateBegan || state == UIGestureRecognizerStateChanged;
}

- (void)scheduleNotificationCenterPreparation {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(prepareNotificationCenterCells:) object:nil];
    if (self.notificationCenterWindow) return;
    [self performSelector:@selector(prepareNotificationCenterCells:) withObject:nil afterDelay:0.12
                  inModes:[NSArray arrayWithObject:NSDefaultRunLoopMode]];
}

- (void)prepareNotificationCenterCells:(id)unused {
    if (self.notificationCenterWindow || gLM18NotificationSwipeRoute == LM18NotificationSwipeReveal
        || !LM18CanShowNotificationCenter()) return;
    LM18BootstrapUnreadFromNotificationCenter();

    CGRect bounds = [UIScreen mainScreen].bounds;
    CGFloat listHeight = MAX(0.0f, bounds.size.height - 44.0f - LM18NotificationTopY(bounds, NO));
    NSUInteger count = MIN(gLM18UnreadNotifs.count, (NSUInteger)ceilf(listHeight / kLM18NotificationRowHeight));
    NSMutableDictionary *prepared = [NSMutableDictionary dictionaryWithCapacity:count];
    for (NSUInteger index = 0; index < count; index++) {
        @autoreleasepool {
            NSDictionary *entry = [gLM18UnreadNotifs objectAtIndex:index];
            NSString *key = [entry objectForKey:@"key"];
            LM18NotifCardCell *cell = [self.preparedNotificationCenterCells objectForKey:key];
            if (!cell || cell.notificationEntry != entry) {
                cell = [[LM18NotifCardCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kLM18NotificationCellReuseID];
                cell.cellDelegate = self;
                cell.frame = CGRectMake(0.0f, 0.0f, bounds.size.width, kLM18NotificationRowHeight);
                [self configureNotificationCell:cell entry:entry cachedIconOnly:NO];
                [cell layoutIfNeeded];
            }
            [prepared setObject:cell forKey:key];
        }
    }
    self.preparedNotificationCenterCells = prepared;
}

- (void)onNotificationCenterMemoryWarning:(NSNotification *)note {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(prepareNotificationCenterCells:) object:nil];
    self.preparedNotificationCenterCells = nil;
    [gLM18AppIconCache removeAllObjects];
    [self.controlCenter discardPreparedInterface];
}

static UILabel *LM18MakeNotificationTitleLabel(void) {
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectZero];
    title.backgroundColor = [UIColor clearColor];
    title.textColor = [UIColor colorWithWhite:1.0f alpha:0.96f];
    title.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.28f];
    title.shadowOffset = CGSizeMake(0.0f, 1.0f);
    title.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:16.5f];
    if (!title.font) title.font = [UIFont boldSystemFontOfSize:16.5f];
    title.text = LM18IsVietnamese() ? @"Trung t\u00e2m th\u00f4ng b\u00e1o" : @"Notification Center";
    title.userInteractionEnabled = NO;
    return title;
}

static UIButton *LM18MakeNotificationClearButton(id target, SEL action) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.backgroundColor = [UIColor colorWithRed:0.08f green:0.08f blue:0.11f alpha:0.46f];
    button.layer.cornerRadius = 13.0f;
    button.showsTouchWhenHighlighted = NO;
    button.accessibilityLabel = LM18IsVietnamese() ? @"X\u00f3a h\u1ebft" : @"Clear All";
    [button setImage:LM18ClearXIconImage() forState:UIControlStateNormal];
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)layoutNotificationCenter {
    if (!self.notificationCenterWindow || !self.notificationCenterRotContainer) return;

    CGRect bounds = self.notificationCenterRotContainer.bounds;
    CGFloat width = bounds.size.width;
    CGFloat height = bounds.size.height;
    BOOL landscape = LM18IsLandscapeOrientation(self.notificationCenterOrientation);
    BOOL hasNotifications = self.notificationCenterEntries.count > 0;
    LM18NowPlayingCardView *card = self.notificationCenterCard;
    BOOL hasCard = card && !card.hidden;

    if (landscape) {
        CGFloat leftW = 216.0f;
        CGFloat rightX = leftW + 14.0f;
        CGFloat rightW = MAX(180.0f, width - rightX - 12.0f);

        self.notificationCenterClock.transform = CGAffineTransformIdentity;
        self.notificationCenterClock.bounds = CGRectMake(0.0f, 0.0f, 300.0f, 132.0f);
        self.notificationCenterClock.center = CGPointMake(leftW * 0.5f + 6.0f, hasCard ? 54.0f : 96.0f);
        self.notificationCenterClock.transform = CGAffineTransformMakeScale(0.68f, 0.68f);

        self.notificationCenterWidgets.transform = CGAffineTransformIdentity;
        self.notificationCenterWidgets.bounds = CGRectMake(0.0f, 0.0f, 300.0f, 52.0f);
        self.notificationCenterWidgets.center = CGPointMake(leftW * 0.5f + 6.0f, hasCard ? 122.0f : 170.0f);
        self.notificationCenterWidgets.transform = CGAffineTransformMakeScale(0.70f, 0.70f);

        if (hasCard) {
            card.transform = CGAffineTransformIdentity;
            card.bounds = CGRectMake(0.0f, 0.0f, 292.0f, 142.0f);
            card.center = CGPointMake(leftW * 0.5f + 6.0f, 214.0f);
            card.transform = CGAffineTransformMakeScale(0.72f, 0.72f);
            [card updateBackdropImage:card.backdropImageView.image screenBounds:bounds];
        }

        CGFloat headerY = 26.0f;
        self.notificationCenterTitle.frame = CGRectMake(rightX, headerY + 1.0f, rightW - 68.0f, 24.0f);
        self.notificationCenterClearButton.frame = CGRectMake(rightX + rightW - 62.0f, headerY, 26.0f, 26.0f);
        self.notificationCenterTable.frame = CGRectMake(rightX - 6.0f, headerY + 30.0f, rightW + 12.0f, MAX(0.0f, height - 38.0f - (headerY + 30.0f)));
        self.notificationCenterEmptyLabel.frame = CGRectMake(rightX, floorf((height - 26.0f) * 0.5f) - 10.0f, rightW, 26.0f);
        self.notificationCenterEmptyLabel.hidden = hasNotifications;
        self.notificationCenterTable.hidden = !hasNotifications;
        self.notificationCenterTitle.hidden = !hasNotifications;
        self.notificationCenterClearButton.hidden = !hasNotifications;
        if (hasCard) [self.notificationCenterTable.superview insertSubview:card aboveSubview:self.notificationCenterTable];
        return;
    }

    self.notificationCenterClock.transform = CGAffineTransformIdentity;
    self.notificationCenterClock.frame = LM18ClockHeaderFrame(bounds);
    self.notificationCenterWidgets.transform = CGAffineTransformIdentity;
    self.notificationCenterWidgets.frame = LM18WidgetsFrame(bounds);

    CGFloat contentTop = CGRectGetMaxY(self.notificationCenterWidgets.frame) + 12.0f;
    if (hasCard) {
        card.transform = CGAffineTransformIdentity;
        card.frame = [self targetCardFrameForBounds:bounds hasNotifs:hasNotifications expanded:NO];
        [card updateBackdropImage:card.backdropImageView.image screenBounds:bounds];
    }
    CGFloat listY = LM18NotificationTopY(bounds, hasCard);
    CGFloat headerY = listY - 27.0f;
    self.notificationCenterTitle.frame = CGRectMake(14.0f, headerY + 1.0f, width - 62.0f, 24.0f);
    self.notificationCenterClearButton.frame = CGRectMake(width - 40.0f, headerY, 26.0f, 26.0f);
    self.notificationCenterTable.frame = CGRectMake(0.0f, listY, width, MAX(0.0f, height - 44.0f - listY));
    self.notificationCenterEmptyLabel.frame = CGRectMake(14.0f, contentTop, width - 28.0f, 26.0f);
    self.notificationCenterEmptyLabel.hidden = hasNotifications;
    self.notificationCenterTable.hidden = !hasNotifications;
    self.notificationCenterTitle.hidden = !hasNotifications;
    self.notificationCenterClearButton.hidden = !hasNotifications;
    if (hasCard) [self.notificationCenterTable.superview insertSubview:card aboveSubview:self.notificationCenterTable];
}

- (void)reloadNotificationCenter {
    if (!self.notificationCenterTable) {
        [self scheduleNotificationCenterPreparation];
        return;
    }
    if ([self notificationCenterIsMoving]) {
        self.notificationCenterNeedsReload = YES;
        return;
    }
    self.notificationCenterNeedsReload = NO;
    self.notificationCenterEntries = [gLM18UnreadNotifs copy];
    [self layoutNotificationCenter];
    [self.notificationCenterTable reloadData];
}

- (void)beginNotificationCenterReveal {
    if (self.notificationCenterWindow || !LM18CanShowNotificationCenter()) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(prepareNotificationCenterCells:) object:nil];
    self.notificationCenterEntries = [gLM18UnreadNotifs copy];

    UIInterfaceOrientation ori = LM18CurrentOrientation();
    CGRect screenBounds = [UIScreen mainScreen].bounds;
    CGSize oriented = LM18OrientedScreenSize(ori);
    CGRect bounds = CGRectMake(0.0f, 0.0f, oriented.width, oriented.height);
    CGFloat width = bounds.size.width;
    CGFloat height = bounds.size.height;
    BOOL vietnamese = LM18IsVietnamese();

    UIWindow *window = [[LM18NotificationCenterWindow alloc] initWithFrame:screenBounds];
    // Switcher6 places its home bar and switcher at levels 1050 and 1060.
    window.windowLevel = UIWindowLevelStatusBar + 70.0f;
    window.opaque = NO;
    window.backgroundColor = [UIColor clearColor];
    window.clipsToBounds = YES;

    UIView *rotContainer = [[UIView alloc] initWithFrame:bounds];
    rotContainer.bounds = bounds;
    rotContainer.center = CGPointMake(screenBounds.size.width * 0.5f, screenBounds.size.height * 0.5f);
    rotContainer.transform = CGAffineTransformMakeRotation(LM18RotationAngleForOrientation(ori));
    rotContainer.backgroundColor = [UIColor clearColor];
    rotContainer.clipsToBounds = YES;
    [window addSubview:rotContainer];

    UIView *panel = [[UIView alloc] initWithFrame:bounds];
    panel.opaque = YES;
    panel.backgroundColor = [UIColor colorWithRed:0.08f green:0.09f blue:0.13f alpha:1.0f];
    panel.userInteractionEnabled = NO;
    [rotContainer addSubview:panel];

    UIImage *image = LM18LockWallpaperImage();
    UIImageView *wallpaper = [[UIImageView alloc] initWithFrame:panel.bounds];
    wallpaper.image = image;
    wallpaper.contentMode = UIViewContentModeScaleAspectFill;
    wallpaper.clipsToBounds = YES;
    [panel addSubview:wallpaper];

    if (LM18IsLandscapeOrientation(ori)) {
        UIView *shade = [[UIView alloc] initWithFrame:panel.bounds];
        shade.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.34f];
        shade.userInteractionEnabled = NO;
        [panel addSubview:shade];
    }

    LM18ClockHeaderView *clock = [[LM18ClockHeaderView alloc] initWithFrame:LM18ClockHeaderFrame(panel.bounds)];
    clock.padlockView.hidden = YES;
    [panel addSubview:clock];

    LM18WidgetsRowView *widgets = [[LM18WidgetsRowView alloc] initWithFrame:LM18WidgetsFrame(panel.bounds)];
    [panel addSubview:widgets];

    UILabel *title = LM18MakeNotificationTitleLabel();
    [panel addSubview:title];

    UIButton *clear = LM18MakeNotificationClearButton(self, @selector(onNotificationCenterClearTapped));
    [panel addSubview:clear];

    UITableView *table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    table.backgroundColor = [UIColor clearColor];
    table.opaque = NO;
    table.rowHeight = kLM18NotificationRowHeight;
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    table.showsVerticalScrollIndicator = NO;
    table.dataSource = self;
    table.delegate = self;
    [panel addSubview:table];

    UILabel *empty = [[UILabel alloc] initWithFrame:CGRectZero];
    empty.backgroundColor = [UIColor clearColor];
    empty.textColor = LM18CurrentClockColor(0.90f);
    empty.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.28f];
    empty.shadowOffset = CGSizeMake(0.0f, 1.0f);
    empty.textAlignment = NSTextAlignmentCenter;
    empty.font = [UIFont systemFontOfSize:16.0f];
    empty.text = vietnamese ? @"Kh\u00f4ng c\u00f3 th\u00f4ng b\u00e1o" : @"No Notifications";
    [panel addSubview:empty];

    CGFloat closeH = LM18IsLandscapeOrientation(ori) ? 38.0f : 44.0f;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    close.frame = CGRectMake(0.0f, height - closeH, width, closeH);
    close.accessibilityLabel = vietnamese ? @"\u0110\u00f3ng" : @"Close";
    [close addTarget:self action:@selector(onNotificationCenterClose) forControlEvents:UIControlEventTouchUpInside];
    CGRect barFrame = CGRectOffset(LM18HomeBarFrame(panel.bounds), 0.0f, -CGRectGetMinY(close.frame));
    UIView *bar = [[UIView alloc] initWithFrame:barFrame];
    bar.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
    bar.layer.cornerRadius = 2.0f;
    bar.userInteractionEnabled = NO;
    [close addSubview:bar];
    UIPanGestureRecognizer *dismissPan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                               action:@selector(onNotificationCenterDismissPan:)];
    dismissPan.maximumNumberOfTouches = 1;
    dismissPan.delegate = self;
    [close addGestureRecognizer:dismissPan];
    [panel addSubview:close];

    if (LM18IsLandscapeOrientation(ori)) {
        UIButton *ccBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        ccBtn.frame = CGRectMake(width - 40.0f, 25.0f, 28.0f, 28.0f);
        ccBtn.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.22f];
        ccBtn.layer.cornerRadius = 14.0f;
        ccBtn.layer.borderWidth = 0.5f;
        ccBtn.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.28f].CGColor;
        [ccBtn setImage:LM18ControlCenterToggleIconImage() forState:UIControlStateNormal];
        ccBtn.accessibilityLabel = vietnamese ? @"Trung t\u00e2m \u0111i\u1ec1u khi\u1ec3n" : @"Control Center";
        [ccBtn addTarget:self action:@selector(onOpenControlCenterFromNC) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:ccBtn];
    }

    UIStatusBar *statusBar = LM18MakeNotificationCenterStatusBar(width);
    if (statusBar) [panel addSubview:statusBar];

    self.notificationCenterWindow = window;
    self.notificationCenterRotContainer = rotContainer;
    self.notificationCenterOrientation = ori;
    self.notificationCenterTable = table;
    self.notificationCenterWallpaper = image;
    self.notificationCenterClock = clock;
    self.notificationCenterWidgets = widgets;
    self.notificationCenterTitle = title;
    self.notificationCenterEmptyLabel = empty;
    self.notificationCenterClearButton = clear;
    self.notificationCenterDismissPan = dismissPan;
    self.notificationCenterOpening = YES;
    [self refreshNowPlayingAnimated:NO];
    [self reloadNotificationCenter];

    panel.transform = CGAffineTransformMakeTranslation(0.0f, -height);
    __atomic_store_n(&gLM18NotificationCenterVisible, YES, __ATOMIC_RELAXED);
    window.hidden = NO;
    if ([statusBar respondsToSelector:@selector(forceUpdateData:)]) [statusBar forceUpdateData:YES];
}

- (void)setNotificationCenterOffset:(CGFloat)offset {
    CGFloat height = self.notificationCenterRotContainer ? self.notificationCenterRotContainer.bounds.size.height : self.notificationCenterWindow.bounds.size.height;
    UIView *panel = self.notificationCenterTable.superview;
    panel.transform = CGAffineTransformMakeTranslation(0.0f, MAX(-height, MIN(0.0f, offset)));
}

- (void)trackNotificationCenterRevealAtDistance:(CGFloat)distance {
    if (!self.notificationCenterWindow && distance > 0.0f) [self beginNotificationCenterReveal];
    if (!self.notificationCenterOpening || self.notificationCenterClosing) return;

    CGFloat height = self.notificationCenterRotContainer ? self.notificationCenterRotContainer.bounds.size.height : self.notificationCenterWindow.bounds.size.height;
    [self setNotificationCenterOffset:distance - height];
}

- (void)settleNotificationCenterOpen {
    UIWindow *window = self.notificationCenterWindow;
    if (!window || self.notificationCenterClosing) return;
    self.notificationCenterOpening = NO;

    UIView *panel = self.notificationCenterTable.superview;
    panel.userInteractionEnabled = NO;
    void (^complete)(BOOL) = ^(BOOL finished) {
        if (self.notificationCenterWindow != window || self.notificationCenterClosing) return;
        panel.userInteractionEnabled = YES;
        if (!gLM18BootstrappedFromNC) {
            LM18BootstrapUnreadFromNotificationCenter();
            if (gLM18UnreadNotifs.count > 0 && ![self.notificationCenterEntries isEqualToArray:gLM18UnreadNotifs]) {
                self.notificationCenterNeedsReload = YES;
            }
        }
        if (self.notificationCenterNeedsReload) [self reloadNotificationCenter];
        [self refreshNotificationTimestampsInTable:self.notificationCenterTable entries:self.notificationCenterEntries];
        [self refreshNowPlayingAnimated:NO];
        [self.notificationCenterCard.waveformView setAnimating:self.notificationCenterCard.isPlaying];
        if (!self.notificationCenterTimer) {
            self.notificationCenterTimer = [NSTimer timerWithTimeInterval:1.0 target:self
                                                                 selector:@selector(onNotificationCenterTick:)
                                                                 userInfo:nil repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.notificationCenterTimer forMode:NSRunLoopCommonModes];
        }
    };
    CGFloat distance = fabsf(panel.transform.ty);
    if (distance <= 0.5f) {
        panel.transform = CGAffineTransformIdentity;
        complete(YES);
        return;
    }
    CGFloat settleH = self.notificationCenterRotContainer ? self.notificationCenterRotContainer.bounds.size.height : window.bounds.size.height;
    NSTimeInterval duration = LM18NotificationCenterSettleDuration(distance, settleH);
    LM18SmoothAnimate(duration, ^{
        panel.transform = CGAffineTransformIdentity;
    }, complete);
}

- (void)finishNotificationCenterRevealAtDistance:(CGFloat)distance velocity:(CGFloat)velocity {
    if (self.notificationCenterWindow && !self.notificationCenterOpening) return;
    CGFloat height = self.notificationCenterRotContainer
        ? self.notificationCenterRotContainer.bounds.size.height
        : LM18OrientedScreenSize(LM18CurrentOrientation()).height;
    BOOL shouldOpen = LM18ShouldFinishNotificationCenterSwipe(distance, velocity, height)
        && LM18CanShowNotificationCenter();
    if (!shouldOpen && !self.notificationCenterOpening) {
        [self scheduleNotificationCenterPreparation];
        return;
    }

    [self trackNotificationCenterRevealAtDistance:distance];
    if (shouldOpen) {
        [self settleNotificationCenterOpen];
    } else {
        [self closeNotificationCenterAnimated:YES];
    }
}

- (void)onOpenControlCenterFromNC {
    [self closeNotificationCenterAnimated:NO];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.controlCenter openAnimated];
    });
}

- (void)closeNotificationCenterAnimated:(BOOL)animated {
    UIWindow *window = self.notificationCenterWindow;
    if (!window || (animated && self.notificationCenterClosing)) return;
    if (gLM18NotificationSwipeRoute == LM18NotificationSwipeReveal) {
        gLM18NotificationSwipeRoute = LM18NotificationSwipeIgnore;
    }
    self.notificationCenterClosing = YES;
    self.notificationCenterOpening = NO;
    UIView *panel = self.notificationCenterTable.superview;
    panel.userInteractionEnabled = NO;
    [self.notificationCenterTimer invalidate];
    self.notificationCenterTimer = nil;
    [self.notificationCenterCard.waveformView setAnimating:NO];
    [self.notificationCenterCard hideVolumeBarAnimated:NO];

    CGFloat height = self.notificationCenterRotContainer ? self.notificationCenterRotContainer.bounds.size.height : window.bounds.size.height;
    if (animated && height + panel.transform.ty > 0.5f) {
        NSTimeInterval duration = LM18NotificationCenterSettleDuration(height + panel.transform.ty, height);
        LM18SmoothAnimate(duration, ^{
            panel.transform = CGAffineTransformMakeTranslation(0.0f, -height);
        }, ^(BOOL finished) {
            if (self.notificationCenterWindow == window) [self closeNotificationCenterAnimated:NO];
        });
        return;
    }

    window.hidden = YES;
    __atomic_store_n(&gLM18NotificationCenterVisible, NO, __ATOMIC_RELAXED);
    self.notificationCenterWindow = nil;
    self.notificationCenterRotContainer = nil;
    self.notificationCenterTable = nil;
    self.notificationCenterEntries = nil;
    self.notificationCenterNeedsReload = NO;
    self.notificationCenterWallpaper = nil;
    self.notificationCenterClock = nil;
    self.notificationCenterWidgets = nil;
    self.notificationCenterCard = nil;
    self.notificationCenterTrackKey = nil;
    self.notificationCenterTitle = nil;
    self.notificationCenterEmptyLabel = nil;
    self.notificationCenterClearButton = nil;
    self.notificationCenterDismissPan = nil;
    self.notificationCenterClosing = NO;
    [self scheduleNotificationCenterPreparation];
}

- (void)onNotificationCenterTick:(NSTimer *)timer {
    if ([self notificationCenterIsMoving]) return;
    [self.notificationCenterClock updateClockAndDate];
    if (self.notificationCenterCard && !self.notificationCenterCard.hidden) [self refreshNowPlayingAnimated:NO];
}

- (void)onNotificationCenterClose {
    [self closeNotificationCenterAnimated:YES];
}

- (void)onNotificationCenterDismissPan:(UIPanGestureRecognizer *)pan {
    UIWindow *window = self.notificationCenterWindow;
    UIView *coordView = self.notificationCenterRotContainer ? self.notificationCenterRotContainer : window;
    if (!window || !coordView || self.notificationCenterOpening || self.notificationCenterClosing) return;

    CGFloat offset = [pan translationInView:coordView].y;
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            [self.notificationCenterCard.waveformView setAnimating:NO];
            [self setNotificationCenterOffset:offset];
            break;
        case UIGestureRecognizerStateChanged:
            [self setNotificationCenterOffset:offset];
            break;
        case UIGestureRecognizerStateEnded: {
            [self setNotificationCenterOffset:offset];
            CGFloat velocity = -[pan velocityInView:coordView].y;
            if (LM18ShouldFinishNotificationCenterSwipe(-offset, velocity, coordView.bounds.size.height)) {
                [self closeNotificationCenterAnimated:YES];
            } else {
                [self settleNotificationCenterOpen];
            }
            break;
        }
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            [self settleNotificationCenterOpen];
            break;
        default:
            break;
    }
}

- (void)onNotificationCenterClearTapped {
    NSArray *entries = [gLM18UnreadNotifs copy];
    [gLM18UnreadNotifs removeAllObjects];
    [self handleNotificationsDataChanged:NO];
    for (NSDictionary *entry in entries) {
        LM18ClearBulletinFromSystemObservers([entry objectForKey:@"bulletin"], [entry objectForKey:@"sectionID"]);
    }
}

#pragma mark - View Creation, Layout & Z-Order (60fps Single Container)

static UIImage *LM18ClearXIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(12.0f, 12.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor colorWithWhite:1.0f alpha:0.92f] setStroke];
    CGContextSetLineWidth(ctx, 1.8f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextMoveToPoint(ctx, 2.5f, 2.5f);
    CGContextAddLineToPoint(ctx, 9.5f, 9.5f);
    CGContextMoveToPoint(ctx, 9.5f, 2.5f);
    CGContextAddLineToPoint(ctx, 2.5f, 9.5f);
    CGContextStrokePath(ctx);
    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (UIButton *)makeBottomCircleButtonWithImage:(UIImage *)img holdAction:(SEL)holdAction {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.backgroundColor = [UIColor colorWithRed:0.08f green:0.08f blue:0.11f alpha:0.44f];
    btn.layer.cornerRadius = 21.0f;
    btn.showsTouchWhenHighlighted = NO;
    btn.adjustsImageWhenHighlighted = NO;
    [btn setImage:img forState:UIControlStateNormal];
    [btn addTarget:self action:@selector(onCircleBtnDown:) forControlEvents:UIControlEventTouchDown];
    [btn addTarget:self action:@selector(onCircleBtnUp:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:holdAction];
    lp.minimumPressDuration = 0.30;
    lp.allowableMovement = 20.0f;
    lp.cancelsTouchesInView = NO;
    [btn addGestureRecognizer:lp];
    return btn;
}

- (void)ensureViewsInAwayView:(SBAwayView *)awayView {
    if (!awayView) return;
    if (self.awayView != awayView) {
        [self.lockContainer removeFromSuperview];
        [self.expandedOverlay removeFromSuperview];
        if (self.unlockPan && self.unlockPan.view) {
            [self.unlockPan.view removeGestureRecognizer:self.unlockPan];
        }
        self.awayView = awayView;
        self.isExpanded = NO;
    }

    CGRect sb = awayView.bounds;
    if (sb.size.width < 100.0f) sb = [UIScreen mainScreen].bounds;

    if (!self.expandedOverlay) {
        self.expandedOverlay = [[UIView alloc] initWithFrame:sb];
        self.expandedOverlay.backgroundColor = [UIColor clearColor];
        self.expandedOverlay.alpha = 0.0f;
        self.expandedOverlay.hidden = YES;

        self.expandedBackdropView = [[UIImageView alloc] initWithFrame:sb];
        self.expandedBackdropView.contentMode = UIViewContentModeScaleAspectFill;
        self.expandedBackdropView.userInteractionEnabled = NO;
        [self.expandedOverlay addSubview:self.expandedBackdropView];

        self.expandedDimView = [[UIView alloc] initWithFrame:sb];
        self.expandedDimView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.32f];
        self.expandedDimView.userInteractionEnabled = NO;
        [self.expandedOverlay addSubview:self.expandedDimView];

        self.expandedArtShadow = [[UIView alloc] initWithFrame:CGRectZero];
        self.expandedArtShadow.backgroundColor = [UIColor clearColor];
        self.expandedArtShadow.layer.shadowColor = [UIColor blackColor].CGColor;
        self.expandedArtShadow.layer.shadowOpacity = 0.42f;
        self.expandedArtShadow.layer.shadowRadius = 16.0f;
        self.expandedArtShadow.layer.shadowOffset = CGSizeMake(0.0f, 8.0f);
        [self.expandedOverlay addSubview:self.expandedArtShadow];

        self.expandedArtView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.expandedArtView.contentMode = UIViewContentModeScaleAspectFill;
        self.expandedArtView.clipsToBounds = YES;
        self.expandedArtView.layer.cornerRadius = 16.0f;
        self.expandedArtView.layer.borderWidth = 0.5f;
        self.expandedArtView.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.20f].CGColor;
        [self.expandedArtShadow addSubview:self.expandedArtView];

        UITapGestureRecognizer *collapseTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onExpandedOverlayTapped)];
        [self.expandedOverlay addGestureRecognizer:collapseTap];
    }

    if (!self.lockContainer) {
        self.lockContainer = [[LM18PassThroughContainer alloc] initWithFrame:sb];
        self.lockContainer.backgroundColor = [UIColor clearColor];

        // Pure iOS 18 scrollable Notification Center table (index 0 inside lockContainer so cardView,
        // notifClearButton, flashlight & camera ALWAYS receive touches on top, and everything glides up as 1 GPU layer!)
        self.notifTableView = [[UITableView alloc] initWithFrame:[self bulletinZoneRectForBounds:sb] style:UITableViewStylePlain];
        self.notifTableView.backgroundColor = [UIColor clearColor];
        self.notifTableView.opaque = NO;
        self.notifTableView.rowHeight = kLM18NotificationRowHeight;
        self.notifTableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        self.notifTableView.showsVerticalScrollIndicator = NO;
        self.notifTableView.showsHorizontalScrollIndicator = NO;
        self.notifTableView.alwaysBounceVertical = YES;
        self.notifTableView.clipsToBounds = YES;
        self.notifTableView.dataSource = self;
        self.notifTableView.delegate = self;
        self.notifTableView.hidden = YES;
        [self.lockContainer addSubview:self.notifTableView];

        self.clockHeaderView = [[LM18ClockHeaderView alloc] initWithFrame:CGRectMake(0.0f, 24.0f, sb.size.width, 106.0f)];
        [self.lockContainer addSubview:self.clockHeaderView];

        self.widgetsRowView = [[LM18WidgetsRowView alloc] initWithFrame:CGRectMake(0.0f, 136.0f, sb.size.width, 44.0f)];
        [self.lockContainer addSubview:self.widgetsRowView];

        self.cardView = [[LM18NowPlayingCardView alloc] initWithFrame:CGRectMake(10.0f, 258.0f, sb.size.width - 20.0f, 142.0f)];
        self.cardView.delegate = self;
        self.cardView.alpha = 0.0f;
        self.cardView.hidden = YES;
        [self.lockContainer addSubview:self.cardView];

        // iOS 18 Notification Center Header ("Trung tâm thông báo" + circular Clear All X button)
        self.notifHeaderBar = [[LM18PassThroughContainer alloc] initWithFrame:CGRectMake(0.0f, 200.0f, sb.size.width, 28.0f)];
        self.notifHeaderBar.backgroundColor = [UIColor clearColor];
        self.notifHeaderBar.hidden = YES;
        [self.lockContainer addSubview:self.notifHeaderBar];

        self.notifHeaderLabel = LM18MakeNotificationTitleLabel();
        [self.notifHeaderBar addSubview:self.notifHeaderLabel];

        self.notifClearButton = LM18MakeNotificationClearButton(self, @selector(onClearAllNotificationsTapped));
        [self.notifHeaderBar addSubview:self.notifClearButton];

        self.flashlightButton = [self makeBottomCircleButtonWithImage:LM18FlashlightIconImage([UIColor whiteColor]) holdAction:@selector(onFlashlightHeld:)];
        [self.lockContainer addSubview:self.flashlightButton];

        self.cameraButton = [self makeBottomCircleButtonWithImage:LM18CameraIconImage() holdAction:@selector(onCameraHeld:)];
        [self.lockContainer addSubview:self.cameraButton];

        self.homeBarPill = [[UIView alloc] initWithFrame:CGRectZero];
        self.homeBarPill.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
        self.homeBarPill.layer.cornerRadius = 2.0f;
        self.homeBarPill.userInteractionEnabled = NO;
        [self.lockContainer addSubview:self.homeBarPill];
    }

    if (self.expandedOverlay.superview != awayView) [awayView addSubview:self.expandedOverlay];
    if (self.lockContainer.superview != awayView) [awayView addSubview:self.lockContainer];

    if (!self.unlockPan) {
        self.unlockPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onUnlockPan:)];
        self.unlockPan.delegate = self;
        self.unlockPan.cancelsTouchesInView = NO;
    }
    if (self.unlockPan.view != awayView) {
        [awayView addGestureRecognizer:self.unlockPan];
    }
}

- (UIView *)statusBarViewForUnlockAnim {
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return nil;
    @try {
        id sb = [app valueForKey:@"_statusBar"];
        if ([sb isKindOfClass:[UIView class]]) return (UIView *)sb;
    } @catch (NSException *e) {
    }
    @try {
        id sbw = [app valueForKey:@"_statusBarWindow"];
        if ([sbw isKindOfClass:[UIView class]]) return (UIView *)sbw;
    } @catch (NSException *e) {
    }
    return nil;
}

- (void)resetStatusBarTransformAnimated:(BOOL)animated {
    UIView *sbv = [self statusBarViewForUnlockAnim];
    if (!sbv) return;
    if (!animated) {
        sbv.transform = CGAffineTransformIdentity;
        sbv.alpha = 1.0f;
        return;
    }
    sbv.transform = CGAffineTransformIdentity;
    sbv.alpha = 0.0f;
    [UIView animateWithDuration:0.26
                          delay:0.0
                        options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:^{
        sbv.alpha = 1.0f;
    } completion:nil];
}

- (void)resetNotificationViewsTransforms {
    if (self.notifTableView) {
        self.notifTableView.transform = CGAffineTransformIdentity;
        self.notifTableView.alpha = self.isExpanded ? 0.0f : 1.0f;
        self.notifTableView.userInteractionEnabled = (self.notificationsActive && !self.isExpanded);
    }
    [self resetStatusBarTransformAnimated:NO];
}

- (CGRect)targetCardFrameForBounds:(CGRect)bounds hasNotifs:(BOOL)hasNotifs expanded:(BOOL)expanded {
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    BOOL tall = (h >= 520.0f);
    CGFloat widgetsY = tall ? 158.0f : 134.0f;
    CGFloat widgetsH = 52.0f;
    CGFloat btnD = 42.0f;
    CGFloat btnY = h - btnD - 32.0f;
    CGFloat cardH = 142.0f;
    CGFloat cardW = w - 20.0f;
    CGFloat cardX = 10.0f;
    CGFloat lowCardY = floorf((float)(btnY - 14.0f - cardH));
    CGFloat cardY = lowCardY;
    if (hasNotifs && !expanded) {
        cardY = floorf((float)(widgetsY + widgetsH + 2.0f));
    }
    return CGRectMake(cardX, cardY, cardW, cardH);
}

- (void)ensureProperZOrderInAwayView:(SBAwayView *)awayView {
    if (!awayView) return;
    NSArray *subs = awayView.subviews;

    if (self.lockContainer && self.lockContainer.superview == awayView &&
        self.expandedOverlay && self.expandedOverlay.superview == awayView) {
        NSUInteger lockIdx = [subs indexOfObject:self.lockContainer];
        NSUInteger expIdx = [subs indexOfObject:self.expandedOverlay];
        if (lockIdx != NSNotFound && expIdx != NSNotFound && lockIdx < expIdx) {
            [awayView insertSubview:self.lockContainer aboveSubview:self.expandedOverlay];
            subs = awayView.subviews;
        }
    }

    for (UIView *sub in subs) {
        if ([self isPasscodeView:sub] && sub != [subs lastObject]) {
            [awayView bringSubviewToFront:sub];
            break;
        }
    }
}

- (void)attachToAwayView:(SBAwayView *)awayView {
    if (!awayView) return;
    gLM18OpeningNotification = NO;
    self.pendingLaunchBundleID = nil;
    self.unlockSuppressUntil = 0.0;
    self.isCurtainUnlocking = NO;
    self.passcodeActive = NO;
    LM18BootstrapUnreadFromNotificationCenter();
    [self ensureViewsInAwayView:awayView];
    self.lockContainer.transform = CGAffineTransformIdentity;
    self.lockContainer.alpha = 1.0f;
    self.cardView.userInteractionEnabled = YES;
    self.widgetsRowView.alpha = self.isExpanded ? 0.0f : 1.0f;
    self.homeBarPill.transform = CGAffineTransformIdentity;
    if (self.expandedOverlay) {
        self.expandedOverlay.transform = CGAffineTransformIdentity;
        self.expandedArtShadow.transform = CGAffineTransformIdentity;
        self.expandedArtShadow.alpha = 1.0f;
        self.expandedBackdropView.alpha = 1.0f;
        self.expandedDimView.alpha = 1.0f;
    }
    if (self.notifTableView) {
        [self.notifTableView reloadData];
    }
    [self resetNotificationViewsTransforms];
    [self resetNotificationScrollAnimated:NO];
    [self hideStockClutterInAwayView:awayView];
    [self layoutForAwayView:awayView];
    [self updateOwnViewsVisibility];
    [self refreshNotificationTimestamps];
    [self.clockHeaderView updateClockAndDate];
    [self.widgetsRowView refreshWidgets];
    [self refreshNowPlayingAnimated:NO];
    [self startClockTimer];
}

- (void)layoutForAwayView:(SBAwayView *)awayView {
    if (!awayView || !self.lockContainer || self.isAdjustingLayout) return;
    self.isAdjustingLayout = YES;

    CGRect bounds = awayView.bounds;
    if (bounds.size.width < 100.0f || bounds.size.height < 100.0f) {
        bounds = [UIScreen mainScreen].bounds;
    }
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    if (CGAffineTransformIsIdentity(self.lockContainer.transform)) {
        self.lockContainer.frame = bounds;
    }

    // 1. Header (Top-edge Padlock + Date + Vertically Centered iOS 18 Clock)
    CGRect clockFrame = LM18ClockHeaderFrame(bounds);
    if (CGAffineTransformIsIdentity(self.clockHeaderView.transform)) {
        self.clockHeaderView.frame = clockFrame;
    }

    // 2. Widgets Row (Clock sits dead-center between Date & Widgets, 52pt circles!)
    if (CGAffineTransformIsIdentity(self.widgetsRowView.transform)) {
        self.widgetsRowView.frame = LM18WidgetsFrame(bounds);
    }

    // 3. Bottom Controls (Balanced iOS 18 Flashlight + Camera + Home Bar proportions)
    CGFloat btnD = 42.0f;
    CGFloat btnInsetX = 42.0f;
    CGFloat btnY = h - btnD - 32.0f;
    if (CGAffineTransformIsIdentity(self.flashlightButton.transform)) {
        self.flashlightButton.frame = CGRectMake(btnInsetX, btnY, btnD, btnD);
        self.flashlightButton.layer.cornerRadius = btnD * 0.5f;
    }
    if (CGAffineTransformIsIdentity(self.cameraButton.transform)) {
        self.cameraButton.frame = CGRectMake(w - btnInsetX - btnD, btnY, btnD, btnD);
        self.cameraButton.layer.cornerRadius = btnD * 0.5f;
    }

    if (CGAffineTransformIsIdentity(self.homeBarPill.transform)) {
        self.homeBarPill.frame = LM18HomeBarFrame(bounds);
    }

    // 4. Music Card
    BOOL hasNotifs = [self hasVisibleNotificationsInAwayView:awayView];
    BOOL notifStateChanged = (hasNotifs != self.notificationsActive);
    self.notificationsActive = hasNotifs;

    CGFloat cardH = 142.0f;
    CGFloat lowCardY = floorf((float)(btnY - 14.0f - cardH));
    CGRect targetCardFrame = [self targetCardFrameForBounds:bounds hasNotifs:hasNotifs expanded:self.isExpanded];
    UIImage *cardBg = (self.isExpanded && self.cachedArtBlur) ? self.cachedArtBlur : self.cachedWallpaperBlur;
    if (CGAffineTransformIsIdentity(self.cardView.transform)) {
        if (notifStateChanged && self.cardVisible && !self.cardView.hidden) {
            LM18GentleUnlockAnimate(0.44, ^{
                self.cardView.frame = targetCardFrame;
                if (cardBg) [self.cardView updateBackdropImage:cardBg screenBounds:bounds];
            }, nil);
        } else {
            if (!CGRectEqualToRect(self.cardView.frame, targetCardFrame)) {
                self.cardView.frame = targetCardFrame;
            }
            if (cardBg) [self.cardView updateBackdropImage:cardBg screenBounds:bounds];
        }
    } else if (cardBg) {
        [self.cardView updateBackdropImage:cardBg screenBounds:bounds];
    }

    // 5. Expanded Album Art overlay geometry
    if (self.expandedOverlay) {
        if (CGAffineTransformIsIdentity(self.expandedOverlay.transform)) {
            self.expandedOverlay.frame = bounds;
            self.expandedBackdropView.frame = bounds;
            self.expandedDimView.frame = bounds;
        }

        BOOL tall = h >= 520.0f;
        CGFloat artTopMin = CGRectGetMaxY(clockFrame) + (tall ? 4.0f : -10.0f);
        CGFloat spaceBetween = MAX(80.0f, lowCardY - artTopMin);
        CGFloat padV = tall ? 14.0f : 12.0f;
        CGFloat availH = MAX(86.0f, spaceBetween - padV * 2.0f);
        CGFloat artSide = floorf((float)MIN(w - 76.0f, availH));
        artSide = MAX(86.0f, MIN(220.0f, artSide));
        CGFloat artX = floorf((float)((w - artSide) * 0.5f));
        CGFloat artY = floorf((float)(artTopMin + (spaceBetween - artSide) * 0.5f));
        if (CGAffineTransformIsIdentity(self.expandedArtShadow.transform)) {
            self.expandedArtShadow.frame = CGRectMake(artX, artY, artSide, artSide);
            self.expandedArtView.frame = self.expandedArtShadow.bounds;
            self.expandedArtShadow.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.expandedArtShadow.bounds cornerRadius:16.0f].CGPath;
        }
    }

    // 6. Position Pure iOS 18 Notification Center Table & Header Bar cleanly inside lockContainer
    CGFloat restTopY = [self notificationRestTopYForBounds:bounds];
    if (self.notifHeaderBar) {
        self.notifHeaderBar.hidden = (!hasNotifs || self.isExpanded || self.passcodeActive || [self isUnlockSuppressed]);
        if (CGAffineTransformIsIdentity(self.notifHeaderBar.transform)) {
            self.notifHeaderBar.frame = CGRectMake(0.0f, restTopY - 27.0f, w, 26.0f);
            self.notifHeaderLabel.frame = CGRectMake(14.0f, 1.0f, w - 62.0f, 24.0f);
            self.notifClearButton.frame = CGRectMake(w - 14.0f - 26.0f, 0.0f, 26.0f, 26.0f);
        }
    }
    if (self.notifTableView) {
        BOOL hideNotifTable = (!hasNotifs || self.isExpanded || self.passcodeActive || [self isUnlockSuppressed]);
        self.notifTableView.hidden = hideNotifTable;
        self.notifTableView.userInteractionEnabled = (!hideNotifTable && !self.isExpanded);
        if (!hideNotifTable) {
            CGRect targetTV = [self bulletinZoneRectForBounds:bounds];
            if (CGAffineTransformIsIdentity(self.notifTableView.transform)) {
                if (fabsf((float)(self.notifTableView.frame.origin.y - targetTV.origin.y)) > 1.0f ||
                    fabsf((float)(self.notifTableView.frame.size.height - targetTV.size.height)) > 1.0f ||
                    fabsf((float)(self.notifTableView.frame.size.width - targetTV.size.width)) > 1.0f) {
                    self.notifTableView.frame = targetTV;
                }
            }
            CGFloat desiredInsetTop = MAX(0.0f, restTopY - targetTV.origin.y);
            CGFloat desiredInsetBot = 240.0f;
            self.notifRestOffsetY = -desiredInsetTop;
            UIEdgeInsets curInset = self.notifTableView.contentInset;
            if (fabsf((float)(curInset.top - desiredInsetTop)) > 1.0f ||
                fabsf((float)(curInset.bottom - desiredInsetBot)) > 1.0f) {
                BOOL wasAtRest = (self.notifScrollOffset <= 4.0f);
                self.notifTableView.contentInset = UIEdgeInsetsMake(desiredInsetTop, 0.0f, desiredInsetBot, 0.0f);
                if (wasAtRest) {
                    self.notifTableView.contentOffset = CGPointMake(0.0f, -desiredInsetTop);
                }
            }
        } else if (!hasNotifs && self.notifScrollOffset > 0.5f) {
            [self resetNotificationScrollAnimated:YES];
        }
    }

    // 7. Enforce clean Z-order: Expanded Art Overlay < Lock Container < Passcode
    [self ensureProperZOrderInAwayView:awayView];

    self.isAdjustingLayout = NO;
}

- (void)captureWallpaperBackdropIfNeeded:(BOOL)force {
    if (!self.awayView) return;
    if (!force && self.cachedWallpaperBlur) return;

    [self hideStockClutterInAwayView:self.awayView];
    UIImage *blur = LM18BlurredLockWallpaper(self.awayView, self.lockContainer, self.expandedOverlay, nil);
    if (blur) {
        self.cachedWallpaperBlur = blur;
        CGRect sb = self.awayView.bounds;
        if (sb.size.width < 100.0f) sb = [UIScreen mainScreen].bounds;
        if (!self.isExpanded) {
            [self.cardView updateBackdropImage:blur screenBounds:sb];
        }
    }
}

#pragma mark - Modern Silent Swipe-Up Curtain Unlock + Flashlight + Camera

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != self.unlockPan) return YES;
    if (self.passcodeActive || [self isUnlockSuppressed]) return NO;

    UIView *hit = touch.view;
    if (hit && ([hit isKindOfClass:[UIControl class]] || [hit isDescendantOfView:self.cardView] ||
                hit == self.flashlightButton || hit == self.cameraButton)) {
        return NO;
    }

    CGPoint pt = [touch locationInView:self.awayView];
    CGFloat h = self.awayView ? self.awayView.bounds.size.height : [UIScreen mainScreen].bounds.size.height;
    // Don't hijack taps right around Flashlight/Camera buttons
    if (CGRectContainsPoint(CGRectInset(self.flashlightButton.frame, -8.0f, -8.0f), pt)) return NO;
    if (CGRectContainsPoint(CGRectInset(self.cameraButton.frame, -8.0f, -8.0f), pt)) return NO;
    // Authentic iPhone X-18 unlock: ONLY swipe up from the bottom Home Bar zone!
    return (pt.y >= h - 66.0f);
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.notificationCenterDismissPan) {
        UIView *coordView = self.notificationCenterRotContainer ? self.notificationCenterRotContainer : self.notificationCenterWindow;
        CGPoint velocity = [self.notificationCenterDismissPan velocityInView:coordView];
        return velocity.y < 0.0f && -velocity.y >= fabsf(velocity.x);
    }
    if (gestureRecognizer != self.unlockPan) return YES;
    CGPoint vel = [self.unlockPan velocityInView:self.awayView];
    return (vel.y < -15.0f && fabsf((float)vel.y) >= fabsf((float)vel.x) * 0.8f);
}

- (BOOL)isPasscodeEnabledOnDevice {
    Class acCls = NSClassFromString(@"SBAwayController");
    if (acCls && [acCls respondsToSelector:@selector(sharedAwayControllerIfExists)]) {
        SBAwayController *ac = [acCls sharedAwayControllerIfExists];
        if (ac) {
            if ([ac respondsToSelector:@selector(isPasswordProtected)] && [ac isPasswordProtected]) return YES;
            if ([ac respondsToSelector:@selector(isDeviceLockedOrBlocked)] && [ac isDeviceLockedOrBlocked]) return YES;
        }
    }
    return NO;
}

- (void)performSilentNativeUnlock {
    gLM18SuppressUnlockSound = YES;
    Class acCls = NSClassFromString(@"SBAwayController");
    SBAwayController *ac = (acCls && [acCls respondsToSelector:@selector(sharedAwayControllerIfExists)])
        ? [acCls sharedAwayControllerIfExists] : nil;

    // On normal Home-Bar unlock, clear iOS 6's stock "Slide to View" unlockActionContext
    // so unlocking never auto-launches Discord/Messages when a notification is sitting on Lock Screen!
    if (!gLM18OpeningNotification && ac && [ac respondsToSelector:@selector(setUnlockActionContext:)]) {
        [ac setUnlockActionContext:nil];
    }

    if ([self isPasscodeEnabledOnDevice]) {
        // Respect Passcode security cleanly
        if (ac && [ac respondsToSelector:@selector(attemptUnlock)]) {
            [ac attemptUnlock];
        } else if (self.awayView && [self.awayView respondsToSelector:@selector(lockBar)]) {
            UIView *lb = [self.awayView lockBar];
            if (lb && [lb respondsToSelector:@selector(unlock)]) {
                [(SBAwayLockBar *)lb unlock];
            }
        }
    } else if (ac) {
        // No passcode: unlock completely silently (no iOS 6 mechanical click sound!)
        if ([ac respondsToSelector:@selector(unlockWithSound:)]) {
            [ac unlockWithSound:NO];
        } else if ([ac respondsToSelector:@selector(_unlockWithSound:isAutoUnlock:)]) {
            [ac _unlockWithSound:NO isAutoUnlock:NO];
        } else if ([ac respondsToSelector:@selector(attemptUnlock)]) {
            [ac attemptUnlock];
        }
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.50 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gLM18SuppressUnlockSound = NO;
    });
}

- (void)onUnlockPan:(UIPanGestureRecognizer *)pan {
    if (!self.awayView || self.passcodeActive || [self isUnlockSuppressed]) return;
    CGPoint tr = [pan translationInView:self.awayView];
    CGPoint vel = [pan velocityInView:self.awayView];
    CGFloat h = MAX(320.0f, self.awayView.bounds.size.height);

    if (pan.state == UIGestureRecognizerStateBegan) {
        gLM18OpeningNotification = NO;
        LM18RestartLockScreenDimTimer();
        return;
    }

    if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = MAX(0.0f, -tr.y);
        CGFloat progress = MIN(1.0f, dy / (h * 0.66f));
        CGAffineTransform lift = CGAffineTransformMakeTranslation(0.0f, -dy * 0.82f);
        CGFloat fadeAlpha = MAX(0.40f, 1.0f - progress * 0.45f);

        self.lockContainer.transform = lift;
        self.lockContainer.alpha = fadeAlpha;
        if (self.isExpanded) {
            // Keep full-screen blurred backdrop pinned & gently fading (no hard horizontal cutoff!),
            // while the big album cover slides up in exact 1:1 lockstep with the Music Card & Clock!
            self.expandedArtShadow.transform = lift;
            self.expandedArtShadow.alpha = fadeAlpha;
            CGFloat bgAlpha = MAX(0.35f, 1.0f - progress * 0.55f);
            self.expandedBackdropView.alpha = bgAlpha;
            self.expandedDimView.alpha = bgAlpha;
        }
        // Top Status Bar glides up in lockstep with lockContainer (which already carries Clock + Widgets + Music + Notifications!)
        UIView *sbv = [self statusBarViewForUnlockAnim];
        if (sbv) {
            sbv.transform = lift;
            sbv.alpha = fadeAlpha;
        }
        self.homeBarPill.transform = CGAffineTransformMakeScale(1.08f, 1.0f);
        return;
    }

    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGFloat dy = MAX(0.0f, -tr.y);
        UIView *sbv = [self statusBarViewForUnlockAnim];
        // Require a clear higher swipe up (125pt, or purposeful fast flick >= 75pt)
        BOOL shouldUnlock = (pan.state == UIGestureRecognizerStateEnded) &&
                            (dy >= 125.0f || (vel.y <= -680.0f && dy >= 75.0f));
        if (shouldUnlock) {
            BOOL hasPasscode = [self isPasscodeEnabledOnDevice];
            self.isCurtainUnlocking = YES;
            self.unlockSuppressUntil = CFAbsoluteTimeGetCurrent() + (hasPasscode ? 0.90 : 1.45);
            self.isScreenAwake = NO;
            [self stopClockTimer];
            [self updateProgressTimerRunning:NO];
            [self.cardView.waveformView setAnimating:NO];

            // Even, velvety-slow unlock glide (0.58s without passcode; crisp 0.36s into Passcode keypad)
            NSTimeInterval glideDur = hasPasscode ? 0.36 : 0.58;
            LM18GentleUnlockAnimate(glideDur, ^{
                CGAffineTransform offTop = CGAffineTransformMakeTranslation(0.0f, -h * 1.04f);
                self.lockContainer.transform = offTop;
                self.lockContainer.alpha = 0.0f;
                if (self.isExpanded) {
                    self.expandedArtShadow.transform = offTop;
                    self.expandedArtShadow.alpha = 0.0f;
                    self.expandedBackdropView.alpha = 0.0f;
                    self.expandedDimView.alpha = 0.0f;
                }
                if (sbv) {
                    sbv.transform = CGAffineTransformMakeTranslation(0.0f, -64.0f);
                    sbv.alpha = 0.0f;
                }
            }, ^(BOOL finished) {
                if (!self.isCurtainUnlocking) return;
                self.isCurtainUnlocking = NO;
                self.lockContainer.hidden = YES;
                self.notifHeaderBar.hidden = YES;
                self.notifTableView.hidden = YES;
                [self resetNotificationScrollAnimated:NO];
                self.lockContainer.transform = CGAffineTransformIdentity;
                self.lockContainer.alpha = 1.0f;
                self.expandedOverlay.hidden = YES;
                self.expandedOverlay.transform = CGAffineTransformIdentity;
                self.expandedOverlay.alpha = 0.0f;
                self.expandedArtShadow.transform = CGAffineTransformIdentity;
                self.expandedArtShadow.alpha = 1.0f;
                self.expandedBackdropView.alpha = 1.0f;
                self.expandedDimView.alpha = 1.0f;
                self.widgetsRowView.alpha = 1.0f;
                self.isExpanded = NO;
                [self.cardView setExpandedMode:NO animated:NO];
                // Fade Status Bar smoothly back in at top of Home Screen / Passcode!
                [self resetNotificationViewsTransforms];
                [self resetStatusBarTransformAnimated:YES];
            });

            // Sync native unlock smoothly with the curtain glide
            double unlockDelay = hasPasscode ? 0.12 : 0.34;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(unlockDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self performSilentNativeUnlock];
            });
        } else {
            LM18GentleUnlockAnimate(0.46, ^{
                self.lockContainer.transform = CGAffineTransformIdentity;
                self.lockContainer.alpha = 1.0f;
                self.homeBarPill.transform = CGAffineTransformIdentity;
                if (self.isExpanded) {
                    self.expandedArtShadow.transform = CGAffineTransformIdentity;
                    self.expandedArtShadow.alpha = 1.0f;
                    self.expandedBackdropView.alpha = 1.0f;
                    self.expandedDimView.alpha = 1.0f;
                }
                if (sbv) {
                    sbv.transform = CGAffineTransformIdentity;
                    sbv.alpha = 1.0f;
                }
            }, nil);
        }
    }
}

- (void)onCircleBtnDown:(UIButton *)btn {
    LM18RestartLockScreenDimTimer();
    // Signature iPhone Haptic-Touch swell while pressing & holding!
    [UIView animateWithDuration:0.26
                          delay:0.0
                        options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:^{
        btn.transform = CGAffineTransformMakeScale(1.22f, 1.22f);
    } completion:nil];
}

- (void)onCircleBtnUp:(UIButton *)btn {
    LM18FluidAnimate(0.24, ^{
        btn.transform = CGAffineTransformIdentity;
    }, nil);
}

- (void)popCircleButtonFeedback:(UIButton *)btn {
    [UIView animateWithDuration:0.08
                          delay:0.0
                        options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState)
                     animations:^{
        btn.transform = CGAffineTransformMakeScale(1.30f, 1.30f);
    } completion:^(BOOL finished) {
        LM18FluidAnimate(0.24, ^{
            btn.transform = CGAffineTransformIdentity;
        }, nil);
    }];
}

- (void)setTorchEnabled:(BOOL)enabled {
    @try {
        AVCaptureDevice *device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
        if (device && [device hasTorch]) {
            NSError *err = nil;
            if ([device lockForConfiguration:&err]) {
                [device setTorchMode:(enabled ? AVCaptureTorchModeOn : AVCaptureTorchModeOff)];
                [device unlockForConfiguration];
                self.torchIsOn = enabled;
            }
        }
    } @catch (NSException *e) {
        self.torchIsOn = NO;
    }

    [UIView animateWithDuration:0.18 animations:^{
        if (self.torchIsOn) {
            self.flashlightButton.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.92f];
            [self.flashlightButton setImage:LM18FlashlightIconImage([UIColor colorWithWhite:0.10f alpha:1.0f]) forState:UIControlStateNormal];
        } else {
            self.flashlightButton.backgroundColor = [UIColor colorWithRed:0.08f green:0.08f blue:0.11f alpha:0.44f];
            [self.flashlightButton setImage:LM18FlashlightIconImage([UIColor whiteColor]) forState:UIControlStateNormal];
        }
    }];
}

- (void)onFlashlightHeld:(UILongPressGestureRecognizer *)lp {
    UIButton *btn = (UIButton *)lp.view;
    if (lp.state == UIGestureRecognizerStateBegan) {
        [self popCircleButtonFeedback:btn];
        [self setTorchEnabled:!self.torchIsOn];
    } else if (lp.state == UIGestureRecognizerStateEnded || lp.state == UIGestureRecognizerStateCancelled) {
        [self onCircleBtnUp:btn];
    }
}

- (void)onCameraHeld:(UILongPressGestureRecognizer *)lp {
    UIButton *btn = (UIButton *)lp.view;
    if (lp.state == UIGestureRecognizerStateEnded || lp.state == UIGestureRecognizerStateCancelled) {
        [self onCircleBtnUp:btn];
        return;
    }
    if (lp.state != UIGestureRecognizerStateBegan) return;

    [self popCircleButtonFeedback:btn];
    if (self.torchIsOn) [self setTorchEnabled:NO];

    BOOL hasPasscode = [self isPasscodeEnabledOnDevice];
    if (hasPasscode) {
        Class acCls = NSClassFromString(@"SBAwayController");
        SBAwayController *ac = (acCls && [acCls respondsToSelector:@selector(sharedAwayControllerIfExists)])
            ? [acCls sharedAwayControllerIfExists] : nil;
        if (ac && [ac respondsToSelector:@selector(_activateCamera)]) {
            [ac _activateCamera];
            return;
        }
        if (ac && [ac respondsToSelector:@selector(activateCamera)]) {
            [ac activateCamera];
            return;
        }
    }

    // Reliable iOS 6 Camera launch: unlock silently & open com.apple.camera!
    [self handleUnlockStarting];
    [self performSilentNativeUnlock];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIApplication *sb = [UIApplication sharedApplication];
        if (sb && [sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
            [(SpringBoard *)sb launchApplicationWithIdentifier:@"com.apple.camera" suspended:NO];
            return;
        }
        Class appCtrlCls = NSClassFromString(@"SBApplicationController");
        Class uiCtrlCls = NSClassFromString(@"SBUIController");
        if (appCtrlCls && uiCtrlCls && [appCtrlCls respondsToSelector:@selector(sharedInstance)] && [uiCtrlCls respondsToSelector:@selector(sharedInstance)]) {
            SBApplication *cam = [[appCtrlCls sharedInstance] applicationWithDisplayIdentifier:@"com.apple.camera"];
            SBUIController *uic = [uiCtrlCls sharedInstance];
            if (cam && [uic respondsToSelector:@selector(activateApplicationAnimated:)]) {
                [uic activateApplicationAnimated:cam];
            }
        }
    });
}

#pragma mark - Now Playing Extraction & Debounced Hide

- (SBMediaController *)mediaController {
    Class mcCls = NSClassFromString(@"SBMediaController");
    if (mcCls && [mcCls respondsToSelector:@selector(sharedInstance)]) {
        return [mcCls sharedInstance];
    }
    return nil;
}

- (NSDictionary *)nowPlayingInfoFromMediaController:(SBMediaController *)mc {
    NSDictionary *sbInfo = nil;
    if (mc) {
        if ([mc respondsToSelector:@selector(_nowPlayingInfo)]) {
            NSDictionary *d = [mc _nowPlayingInfo];
            if ([d isKindOfClass:[NSDictionary class]] && d.count > 0) sbInfo = d;
        }
        if (!sbInfo) {
            @try {
                id d = [mc valueForKey:@"_nowPlayingInfo"];
                if ([d isKindOfClass:[NSDictionary class]] && [(NSDictionary *)d count] > 0) sbInfo = (NSDictionary *)d;
            } @catch (NSException *e) {
            }
        }
    }
    BOOL hasMR = (gLM18MRNowPlayingInfo && gLM18MRNowPlayingInfo.count > 0);
    BOOL hasHook = (gLM18SBHookNowPlayingInfo && gLM18SBHookNowPlayingInfo.count > 0);
    BOOL hasSB = (sbInfo && sbInfo.count > 0);
    if (!hasMR && !hasHook && !hasSB) return nil;
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    if (hasMR) LM18MergeNowPlayingDict(merged, gLM18MRNowPlayingInfo);
    if (hasHook) LM18MergeNowPlayingDict(merged, gLM18SBHookNowPlayingInfo);
    if (hasSB) LM18MergeNowPlayingDict(merged, sbInfo);
    return merged.count > 0 ? merged : nil;
}

- (id)resolveArtworkObjectFromInfo:(NSDictionary *)info mediaController:(SBMediaController *)mc title:(NSString *)title artist:(NSString *)artist {
    if (info && info.count > 0) {
        NSArray *artKeys = [NSArray arrayWithObjects:
            LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoArtworkData", @"kMRMediaRemoteNowPlayingInfoArtworkData"),
            @"kMRMediaRemoteNowPlayingInfoArtworkData",
            @"artworkData",
            MPMediaItemPropertyArtwork,
            @"artwork",
            @"kMRMediaRemoteNowPlayingInfoArtwork",
            @"albumArt",
            @"image",
            nil];
        for (NSString *k in artKeys) {
            id obj = [info objectForKey:k];
            if (!obj) continue;
            if ([obj isKindOfClass:[NSData class]] && [(NSData *)obj length] > 0) return obj;
            if ([obj isKindOfClass:[UIImage class]]) return obj;
            if ([obj isKindOfClass:[MPMediaItemArtwork class]]) return obj;
        }
        // Fuzzy fallback: match any image/data value stored under an artwork-related key (skipping MIME/identifier strings)
        for (id rawKey in info) {
            if (![rawKey isKindOfClass:[NSString class]]) continue;
            NSString *lk = [(NSString *)rawKey lowercaseString];
            if ([lk rangeOfString:@"artist"].location != NSNotFound) continue;
            if ([lk rangeOfString:@"art"].location == NSNotFound && [lk rangeOfString:@"image"].location == NSNotFound) continue;
            id obj = [info objectForKey:rawKey];
            if ([obj isKindOfClass:[NSData class]] && [(NSData *)obj length] > 0) return obj;
            if ([obj isKindOfClass:[UIImage class]]) return obj;
            if ([obj isKindOfClass:[MPMediaItemArtwork class]]) return obj;
        }
    }
    if (mc) {
        if ([mc respondsToSelector:@selector(artwork)]) {
            @try {
                id a = [mc artwork];
                if (a && ([a isKindOfClass:[UIImage class]] || ([a isKindOfClass:[NSData class]] && [(NSData *)a length] > 0) || [a isKindOfClass:[MPMediaItemArtwork class]])) {
                    return a;
                }
            } @catch (NSException *e) {}
        }
        if ([mc respondsToSelector:@selector(nowPlayingArtwork)]) {
            @try {
                id a = [mc nowPlayingArtwork];
                if (a && ([a isKindOfClass:[UIImage class]] || ([a isKindOfClass:[NSData class]] && [(NSData *)a length] > 0) || [a isKindOfClass:[MPMediaItemArtwork class]])) {
                    return a;
                }
            } @catch (NSException *e) {}
        }
        @try {
            id a = [mc valueForKey:@"_nowPlayingArtwork"];
            if (a && ([a isKindOfClass:[UIImage class]] || ([a isKindOfClass:[NSData class]] && [(NSData *)a length] > 0) || [a isKindOfClass:[MPMediaItemArtwork class]])) {
                return a;
            }
        } @catch (NSException *e) {}
    }
    if (gLM18CapturedStockArtwork) {
        NSString *curSig = [NSString stringWithFormat:@"%@|%@", title ? title : @"", artist ? artist : @""];
        if (!gLM18CapturedArtworkTrackSig || gLM18CapturedArtworkTrackSig.length == 0
            || [gLM18CapturedArtworkTrackSig isEqualToString:curSig]) {
            return gLM18CapturedStockArtwork;
        }
    }
    return nil;
}

- (BOOL)hasActiveMediaSessionForController:(SBMediaController *)mc {
    if (gLM18MRIsPlaying) return YES;
    if (!mc) return (gLM18MRNowPlayingInfo && gLM18MRNowPlayingInfo.count > 0);
    if ([mc respondsToSelector:@selector(isPlaying)] && [mc isPlaying]) return YES;
    if ([mc respondsToSelector:@selector(hasTrack)] && [mc hasTrack]) return YES;
    NSDictionary *info = [self nowPlayingInfoFromMediaController:mc];
    if (info && info.count > 0) {
        id rateObj = [info objectForKey:@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
        if (!rateObj) rateObj = [info objectForKey:MPNowPlayingInfoPropertyPlaybackRate];
        if ([rateObj isKindOfClass:[NSNumber class]] && [(NSNumber *)rateObj doubleValue] > 0.01) return YES;
        id titleObj = [info objectForKey:@"kMRMediaRemoteNowPlayingInfoTitle"];
        if (!titleObj) titleObj = [info objectForKey:MPMediaItemPropertyTitle];
        if ([titleObj isKindOfClass:[NSString class]] && [(NSString *)titleObj length] > 0) return YES;
    }
    if ([mc respondsToSelector:@selector(nowPlayingTitle)] && [[mc nowPlayingTitle] length] > 0) return YES;
    SBApplication *app = [mc respondsToSelector:@selector(nowPlayingApplication)] ? [mc nowPlayingApplication] : nil;
    if (!app) return NO;
    if ([app respondsToSelector:@selector(isRunning)]) {
        return [app isRunning];
    }
    return YES;
}

- (BOOL)isUsingIPodMusicPlayer:(SBMediaController *)mc {
    NSString *appID = nil;
    if (mc && [mc respondsToSelector:@selector(nowPlayingApplication)]) {
        SBApplication *app = [mc nowPlayingApplication];
        if (app && [app respondsToSelector:@selector(displayIdentifier)]) {
            appID = [app displayIdentifier];
        }
    }
    if (appID.length > 0) return [appID isEqualToString:@"com.apple.mobileipod"];
    // If MediaRemote/SBMediaController has non-iPod info or is playing from a 3rd-party app, don't hijack with paused iPod!
    NSDictionary *info = [self nowPlayingInfoFromMediaController:mc];
    MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
    BOOL ipodPlaying = (ipod && ipod.playbackState == MPMusicPlaybackStatePlaying);
    if (ipodPlaying) return YES;
    if (info && info.count > 0) return NO;
    return (ipod && ipod.nowPlayingItem != nil);
}

static UIImage *LM18NowPlayingArtwork(MPMediaItem *item, NSData *data) {
    MPMediaItemArtwork *artwork = [item valueForProperty:MPMediaItemPropertyArtwork];
    UIImage *image = [artwork imageWithSize:CGSizeMake(200.0f, 200.0f)];
    if (image) return image;
    return data.length > 0 ? [UIImage imageWithData:data] : nil;
}

static UIImage *LM18ArtworkImageFromObject(id artworkObject) {
    if (!artworkObject) return nil;
    if ([artworkObject isKindOfClass:[UIImage class]]) return (UIImage *)artworkObject;
    if ([artworkObject isKindOfClass:[NSData class]] && [(NSData *)artworkObject length] > 0) {
        return [UIImage imageWithData:(NSData *)artworkObject];
    }
    if ([artworkObject isKindOfClass:[MPMediaItemArtwork class]]) {
        return [(MPMediaItemArtwork *)artworkObject imageWithSize:CGSizeMake(200.0f, 200.0f)];
    }
    return nil;
}

- (void)updateNotificationCenterCardWithTitle:(NSString *)title
                                       artist:(NSString *)artist
                                     trackKey:(NSString *)trackKey
                                         item:(MPMediaItem *)item
                                  artworkData:(NSData *)artworkData
                                       playing:(BOOL)playing
                                       elapsed:(double)elapsed
                                      duration:(double)duration {
    LM18NowPlayingCardView *card = self.notificationCenterCard;
    if (!card) {
        CGRect bounds = self.notificationCenterRotContainer ? self.notificationCenterRotContainer.bounds : self.notificationCenterWindow.bounds;
        CGRect frame = [self targetCardFrameForBounds:bounds hasNotifs:(self.notificationCenterEntries.count > 0) expanded:NO];
        card = [[LM18NowPlayingCardView alloc] initWithFrame:frame];
        card.delegate = self;
        card.artworkButton.userInteractionEnabled = NO;
        UIImage *blur = LM18BlurredImageFromImage(self.notificationCenterWallpaper, bounds.size);
        [card updateBackdropImage:blur screenBounds:bounds];
        [self.notificationCenterTable.superview insertSubview:card aboveSubview:self.notificationCenterTable];
        self.notificationCenterCard = card;
        card.hidden = YES;
    }

    if (![trackKey isEqualToString:self.notificationCenterTrackKey]) {
        self.notificationCenterTrackKey = trackKey;
        [card updateTitle:title artist:artist artwork:LM18NowPlayingArtwork(item, artworkData)];
    }
    UIGestureRecognizerState dismissState = self.notificationCenterDismissPan.state;
    BOOL trackingDismiss = dismissState == UIGestureRecognizerStateBegan || dismissState == UIGestureRecognizerStateChanged;
    BOOL waveformAllowed = self.notificationCenterTable.superview.userInteractionEnabled && !trackingDismiss;
    [card updateIsPlaying:playing waveformAllowed:waveformAllowed];
    [card updateElapsed:elapsed duration:duration];
    if (card.hidden) {
        card.hidden = NO;
        if (!self.notificationCenterWindow.hidden) [self layoutNotificationCenter];
    }
}

- (void)refreshNowPlayingAnimated:(BOOL)animated {
    BOOL showingCenter = self.notificationCenterWindow != nil;
    BOOL showingControls = [self.controlCenter isVisible];
    BOOL refreshControls = [self.controlCenter acceptsMediaUpdates]
        && (showingControls || (!showingCenter && LM18CanShowNotificationCenter()));
    if (showingControls && !refreshControls) return;
    if (showingCenter) {
        if (self.notificationCenterClosing || [self notificationCenterIsMoving]) return;
    } else if (!refreshControls && (!self.awayView || !self.cardView || [self isUnlockSuppressed])) {
        return;
    }

    SBMediaController *mc = [self mediaController];
    BOOL activeSession = [self hasActiveMediaSessionForController:mc];
    NSDictionary *info = activeSession ? [self nowPlayingInfoFromMediaController:mc] : nil;
    BOOL useIPod = activeSession && [self isUsingIPodMusicPlayer:mc];
    MPMusicPlayerController *ipod = useIPod ? [MPMusicPlayerController iPodMusicPlayer] : nil;
    MPMediaItem *ipodItem = ipod ? ipod.nowPlayingItem : nil;

    BOOL isPlaying = NO;
    if (activeSession) {
        if (mc && [mc respondsToSelector:@selector(isPlaying)] && [mc isPlaying]) {
            isPlaying = YES;
        } else if (gLM18MRIsPlaying) {
            isPlaying = YES;
        } else if (ipod && ipod.playbackState == MPMusicPlaybackStatePlaying) {
            isPlaying = YES;
        } else if (info) {
            id rObj = [info objectForKey:@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
            if (!rObj) rObj = [info objectForKey:MPNowPlayingInfoPropertyPlaybackRate];
            if ([rObj isKindOfClass:[NSNumber class]] && [(NSNumber *)rObj doubleValue] > 0.01) {
                isPlaying = YES;
            }
        }
    }

    BOOL hasTrack = NO;
    if (activeSession) {
        if (mc && [mc respondsToSelector:@selector(hasTrack)]) hasTrack = [mc hasTrack];
        if (!hasTrack && ipodItem != nil) hasTrack = YES;
        if (!hasTrack && info && info.count > 0) hasTrack = YES;
    }

    NSString *title = nil;
    NSString *artist = nil;
    double duration = 0.0;
    double elapsed = 0.0;

    if (ipodItem) {
        id t = [ipodItem valueForProperty:MPMediaItemPropertyTitle];
        if ([t isKindOfClass:[NSString class]]) title = (NSString *)t;
        id a = [ipodItem valueForProperty:MPMediaItemPropertyArtist];
        if ([a isKindOfClass:[NSString class]]) artist = (NSString *)a;
        id d = [ipodItem valueForProperty:MPMediaItemPropertyPlaybackDuration];
        if ([d isKindOfClass:[NSNumber class]]) duration = [(NSNumber *)d doubleValue];
        NSTimeInterval cur = ipod.currentPlaybackTime;
        if (isfinite(cur) && cur >= 0.0) elapsed = cur;
    }

    if (title.length == 0 && info) {
        NSArray *tKeys = [NSArray arrayWithObjects:
            LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoTitle", @"kMRMediaRemoteNowPlayingInfoTitle"),
            @"kMRMediaRemoteNowPlayingInfoTitle",
            MPMediaItemPropertyTitle,
            @"title",
            nil];
        id t = LM18InfoObjectForKeys(info, tKeys, @"title", @"album");
        if ([t isKindOfClass:[NSString class]]) title = (NSString *)t;
    }
    if (title.length == 0 && mc && [mc respondsToSelector:@selector(nowPlayingTitle)]) title = [mc nowPlayingTitle];

    if (artist.length == 0 && info) {
        NSArray *aKeys = [NSArray arrayWithObjects:
            LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoArtist", @"kMRMediaRemoteNowPlayingInfoArtist"),
            @"kMRMediaRemoteNowPlayingInfoArtist",
            MPMediaItemPropertyArtist,
            @"artist",
            LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoAlbum", @"kMRMediaRemoteNowPlayingInfoAlbum"),
            @"kMRMediaRemoteNowPlayingInfoAlbum",
            MPMediaItemPropertyAlbumTitle,
            @"album",
            nil];
        id a = LM18InfoObjectForKeys(info, aKeys, @"artist", nil);
        if ([a isKindOfClass:[NSString class]]) artist = (NSString *)a;
    }
    if (artist.length == 0 && mc && [mc respondsToSelector:@selector(nowPlayingArtist)]) artist = [mc nowPlayingArtist];

    // Fallback to playing app name (e.g. YouTube, Safari, Spotify, Zing MP3) if app doesn't publish title/artist
    SBApplication *npApp = (mc && [mc respondsToSelector:@selector(nowPlayingApplication)]) ? [mc nowPlayingApplication] : nil;
    NSString *npAppName = (npApp && [npApp respondsToSelector:@selector(displayName)]) ? [npApp displayName] : nil;
    if (title.length == 0 && (isPlaying || hasTrack) && npAppName.length > 0) {
        title = npAppName;
    }
    if (artist.length == 0 && npAppName.length > 0 && ![npAppName isEqualToString:title]) {
        artist = npAppName;
    }

    if (duration <= 0.0 && info) {
        NSArray *dKeys = [NSArray arrayWithObjects:
            LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoDuration", @"kMRMediaRemoteNowPlayingInfoDuration"),
            @"kMRMediaRemoteNowPlayingInfoDuration",
            MPMediaItemPropertyPlaybackDuration,
            @"playbackDuration",
            @"duration",
            @"totalTime",
            nil];
        id d = LM18InfoObjectForKeys(info, dKeys, @"duration", nil);
        BOOL okD = NO;
        double parsedD = LM18DoubleFromObject(d, &okD);
        if (okD && parsedD > 0.0) duration = parsedD;
    }

    if (!ipodItem && (info || isPlaying)) {
        double rawElapsed = 0.0;
        BOOL hasRawElapsed = NO;
        if (info) {
            NSArray *eKeys = [NSArray arrayWithObjects:
                LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoElapsedTime", @"kMRMediaRemoteNowPlayingInfoElapsedTime"),
                @"kMRMediaRemoteNowPlayingInfoElapsedTime",
                MPNowPlayingInfoPropertyElapsedPlaybackTime,
                @"elapsedTime",
                @"elapsedPlaybackTime",
                @"currentTime",
                nil];
            id e = LM18InfoObjectForKeys(info, eKeys, @"elapsed", nil);
            rawElapsed = LM18DoubleFromObject(e, &hasRawElapsed);
            if (!hasRawElapsed || rawElapsed < 0.0) rawElapsed = 0.0;
        }
        elapsed = rawElapsed;

        // Track local snapshot timestamp when reported track/elapsed changes so progress advances even without kMR...Timestamp
        NSString *timeSig = [NSString stringWithFormat:@"%@|%@|%.2f|%.1f",
            title ? title : @"", artist ? artist : @"", rawElapsed, duration];
        if (![timeSig isEqualToString:gLM18TrackTimeSnapSig]) {
            gLM18TrackTimeSnapSig = timeSig;
            gLM18TrackTimeSnapBase = rawElapsed;
            gLM18TrackTimeSnapAt = CFAbsoluteTimeGetCurrent();
        }

        if (isPlaying) {
            NSArray *tsKeys = [NSArray arrayWithObjects:
                LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoTimestamp", @"kMRMediaRemoteNowPlayingInfoTimestamp"),
                @"kMRMediaRemoteNowPlayingInfoTimestamp",
                @"timestamp",
                nil];
            id ts = info ? LM18InfoObjectForKeys(info, tsKeys, @"timestamp", nil) : nil;

            NSArray *rKeys = [NSArray arrayWithObjects:
                LM18MRSymbolString("kMRMediaRemoteNowPlayingInfoPlaybackRate", @"kMRMediaRemoteNowPlayingInfoPlaybackRate"),
                @"kMRMediaRemoteNowPlayingInfoPlaybackRate",
                MPNowPlayingInfoPropertyPlaybackRate,
                @"playbackRate",
                @"rate",
                nil];
            id rateObj = info ? LM18InfoObjectForKeys(info, rKeys, @"rate", nil) : nil;
            BOOL okRate = NO;
            double rate = LM18DoubleFromObject(rateObj, &okRate);
            if (!okRate || rate <= 0.0) rate = 1.0;

            if ([ts isKindOfClass:[NSDate class]]) {
                NSTimeInterval delta = [[NSDate date] timeIntervalSinceDate:(NSDate *)ts];
                if (delta > 0.0 && delta < 86400.0) elapsed += delta * rate;
            } else if ([ts isKindOfClass:[NSNumber class]]) {
                double tsVal = [(NSNumber *)ts doubleValue];
                NSTimeInterval delta = (tsVal > 1000000000.0)
                    ? ([[NSDate date] timeIntervalSince1970] - tsVal)
                    : (CFAbsoluteTimeGetCurrent() - tsVal);
                if (delta > 0.0 && delta < 86400.0) elapsed += delta * rate;
            } else if (gLM18TrackTimeSnapAt > 0.0) {
                NSTimeInterval delta = CFAbsoluteTimeGetCurrent() - gLM18TrackTimeSnapAt;
                if (delta > 0.0 && delta < 86400.0) elapsed = gLM18TrackTimeSnapBase + delta * rate;
            }
        } else if (!hasRawElapsed && gLM18TrackTimeSnapBase > 0.0) {
            elapsed = gLM18TrackTimeSnapBase;
        }
    }

    if (title.length > 0) hasTrack = YES;
    BOOL shouldShow = hasTrack || isPlaying || (!showingCenter && !refreshControls && self.forceShowCard);
    NSData *artworkData = nil;
    id rawArtworkObj = nil;
    NSString *trackKey = nil;
    if (shouldShow) {
        rawArtworkObj = [self resolveArtworkObjectFromInfo:info mediaController:mc title:title artist:artist];
        if ([rawArtworkObj isKindOfClass:[NSData class]]) artworkData = (NSData *)rawArtworkObj;
        NSUInteger artSig = artworkData.length;
        if (artSig == 0 && rawArtworkObj) artSig = (NSUInteger)[rawArtworkObj hash];
        trackKey = [NSString stringWithFormat:@"%@|%@|%lu", title ? title : @"", artist ? artist : @"",
                    (unsigned long)artSig];

        // If 3rd-party app is missing artwork or duration, periodically pull fresh MediaRemote info
        if (!ipodItem && (!rawArtworkObj || duration <= 0.5)) {
            static CFAbsoluteTime lastRetryMR = 0.0;
            CFAbsoluteTime nowMR = CFAbsoluteTimeGetCurrent();
            if ((nowMR - lastRetryMR) >= 1.5) {
                lastRetryMR = nowMR;
                LM18RequestMediaRemoteSync(NO, ^{
                    [[LM18LockController sharedController] refreshNowPlayingAnimated:NO];
                });
            }
        }
    }

    if (refreshControls) {
        [self.controlCenter updateMusicWithTitle:title artist:artist trackKey:trackKey playing:isPlaying
                                        elapsed:elapsed duration:duration loadArtwork:^UIImage *{
            UIImage *img = LM18NowPlayingArtwork(ipodItem, artworkData);
            return img ? img : LM18ArtworkImageFromObject(rawArtworkObj);
        }];
        return;
    }

    if (showingCenter) {
        if (shouldShow) {
            NSData *ncArtData = artworkData;
            if (!ncArtData && rawArtworkObj) {
                UIImage *ai = LM18ArtworkImageFromObject(rawArtworkObj);
                if (ai) ncArtData = UIImagePNGRepresentation(ai);
            }
            [self updateNotificationCenterCardWithTitle:title artist:artist trackKey:trackKey item:ipodItem
                                            artworkData:ncArtData playing:isPlaying elapsed:elapsed duration:duration];
        } else if (self.notificationCenterCard && !self.notificationCenterCard.hidden
                   && CFAbsoluteTimeGetCurrent() >= self.trackChangeGraceUntil) {
            [self.notificationCenterCard updateIsPlaying:NO waveformAllowed:NO];
            [self.notificationCenterCard hideVolumeBarAnimated:NO];
            self.notificationCenterCard.hidden = YES;
            self.notificationCenterTrackKey = nil;
            [self layoutNotificationCenter];
        }
        return;
    }

    self.currentTrackTitle = title;
    if (hasTrack) self.forceShowCard = NO;

    if (shouldShow) {
        [self.pendingHideTimer invalidate];
        self.pendingHideTimer = nil;
        [self hideStockClutterInAwayView:self.awayView];
        // Lazy blur: ONLY capture wallpaper blur when music card is actually shown!
        [self captureWallpaperBackdropIfNeeded:NO];

        if (![trackKey isEqualToString:self.lastTrackKey]) {
            self.lastTrackKey = trackKey;
            UIImage *artImg = LM18NowPlayingArtwork(ipodItem, artworkData);
            if (!artImg) artImg = LM18ArtworkImageFromObject(rawArtworkObj);
            self.cachedArtwork = artImg;
            self.cachedArtBlur = artImg ? LM18BlurredImageFromImage(artImg, [UIScreen mainScreen].bounds.size) : nil;
            [self.cardView updateTitle:title artist:artist artwork:artImg];

            UIImage *newBigArt = artImg ? artImg : LM18PlaceholderArtworkImage();
            UIImage *newBigBg = self.cachedArtBlur ? self.cachedArtBlur : self.cachedWallpaperBlur;
            if (self.isExpanded && self.expandedArtView) {
                [UIView transitionWithView:self.expandedArtView
                                  duration:0.28
                                   options:(UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction)
                                animations:^{
                    self.expandedArtView.image = newBigArt;
                } completion:nil];
                if (self.expandedBackdropView) {
                    [UIView transitionWithView:self.expandedBackdropView
                                      duration:0.32
                                       options:(UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction)
                                    animations:^{
                        self.expandedBackdropView.image = newBigBg;
                    } completion:nil];
                }
            } else {
                if (self.expandedArtView) self.expandedArtView.image = newBigArt;
                if (self.expandedBackdropView) self.expandedBackdropView.image = newBigBg;
            }
            if (self.isExpanded && self.cachedArtBlur && self.awayView) {
                CGRect sb = self.awayView.bounds;
                if (sb.size.width < 100.0f) sb = [UIScreen mainScreen].bounds;
                [self.cardView updateBackdropImage:self.cachedArtBlur screenBounds:sb];
            }
        }

        [self.cardView updateIsPlaying:isPlaying waveformAllowed:self.isScreenAwake];
        [self.cardView updateElapsed:elapsed duration:duration];
        [self setCardVisible:YES animated:animated];
        [self updateProgressTimerRunning:(isPlaying && self.isScreenAwake)];
    } else {
        NSTimeInterval now = CFAbsoluteTimeGetCurrent();
        if (self.cardVisible || self.isExpanded) {
            NSTimeInterval delay = (now < self.trackChangeGraceUntil) ? 1.25 : 0.85;
            if (!self.pendingHideTimer) {
                self.pendingHideTimer = [NSTimer scheduledTimerWithTimeInterval:delay
                                                                         target:self
                                                                       selector:@selector(onPendingHideTimerFired)
                                                                       userInfo:nil
                                                                        repeats:NO];
            }
            return;
        }
        [self performActualHideAnimated:animated];
    }
}

- (void)onPendingHideTimerFired {
    [self.pendingHideTimer invalidate];
    self.pendingHideTimer = nil;
    if ([self isUnlockSuppressed]) return;

    SBMediaController *mc = [self mediaController];
    BOOL activeSession = [self hasActiveMediaSessionForController:mc];
    BOOL isPlaying = activeSession && (mc && [mc respondsToSelector:@selector(isPlaying)]) ? [mc isPlaying] : NO;
    BOOL hasTrack = activeSession && (mc && [mc respondsToSelector:@selector(hasTrack)]) ? [mc hasTrack] : NO;
    if (activeSession && !hasTrack) {
        MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
        if (ipod && ipod.nowPlayingItem != nil) hasTrack = YES;
    }

    if (hasTrack || isPlaying || self.forceShowCard) {
        [self refreshNowPlayingAnimated:NO];
    } else {
        [self performActualHideAnimated:YES];
    }
}

- (void)performActualHideAnimated:(BOOL)animated {
    if (self.isExpanded) [self setExpanded:NO animated:animated];
    [self.cardView updateIsPlaying:NO waveformAllowed:NO];
    [self setCardVisible:NO animated:animated];
    [self updateProgressTimerRunning:NO];
}

- (void)setCardVisible:(BOOL)visible animated:(BOOL)animated {
    if (self.cardVisible == visible && self.cardView.hidden == !visible) return;
    self.cardVisible = visible;
    if (self.passcodeActive || [self isUnlockSuppressed]) {
        self.cardView.hidden = YES;
        return;
    }
    if (visible) {
        [self resetNotificationScrollAnimated:NO];
        [self layoutForAwayView:self.awayView];
        self.cardView.hidden = NO;
        if (!animated) {
            self.cardView.alpha = 1.0f;
            self.cardView.transform = CGAffineTransformIdentity;
            return;
        }
        self.cardView.alpha = 0.0f;
        self.cardView.transform = CGAffineTransformMakeScale(0.95f, 0.95f);
        LM18FluidAnimate(0.28, ^{
            self.cardView.alpha = 1.0f;
            self.cardView.transform = CGAffineTransformIdentity;
        }, nil);
    } else {
        [self.cardView hideVolumeBarAnimated:NO];
        if (!animated) {
            self.cardView.alpha = 0.0f;
            self.cardView.hidden = YES;
            [self layoutForAwayView:self.awayView];
            return;
        }
        LM18FluidAnimate(0.22, ^{
            self.cardView.alpha = 0.0f;
            self.cardView.transform = CGAffineTransformMakeScale(0.95f, 0.95f);
        }, ^(BOOL finished) {
            if (!self.cardVisible) {
                self.cardView.hidden = YES;
                self.cardView.transform = CGAffineTransformIdentity;
                [self layoutForAwayView:self.awayView];
            }
        });
    }
}

- (void)startClockTimer {
    if (!self.clockTimer && self.isScreenAwake) {
        self.clockTimer = [NSTimer timerWithTimeInterval:1.0
                                                  target:self
                                                selector:@selector(onClockTick)
                                                userInfo:nil
                                                 repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:self.clockTimer forMode:NSRunLoopCommonModes];
    }
}

- (void)stopClockTimer {
    [self.clockTimer invalidate];
    self.clockTimer = nil;
}

- (void)onClockTick {
    if (!self.isScreenAwake) {
        [self stopClockTimer];
        return;
    }
    [self.clockHeaderView updateClockAndDate];
    if (self.awayView && !self.passcodeActive && ![self isUnlockSuppressed]) {
        BOOL waveDead = (self.cardVisible && self.cardView && self.cardView.isPlaying
                         && !self.cardView.hidden && !self.isExpanded
                         && !self.cardView.waveformView.animating);
        if (!self.progressTimer || waveDead) {
            SBMediaController *mc = [self mediaController];
            BOOL playing = ((mc && [mc respondsToSelector:@selector(isPlaying)]) ? [mc isPlaying] : NO)
                || gLM18MRIsPlaying;
            if (playing || self.cardVisible) {
                [self refreshNowPlayingAnimated:NO];
            }
        }
    }
    static int widTickCount = 0;
    widTickCount++;
    if (widTickCount >= 5) {
        widTickCount = 0;
        [self.widgetsRowView refreshWidgets];
        [self refreshNotificationTimestamps];
    }
}

- (void)updateProgressTimerRunning:(BOOL)running {
    if (running) {
        if (!self.progressTimer) {
            self.progressTimer = [NSTimer timerWithTimeInterval:0.5
                                                         target:self
                                                       selector:@selector(onProgressTick)
                                                       userInfo:nil
                                                        repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.progressTimer forMode:NSRunLoopCommonModes];
        }
    } else {
        [self.progressTimer invalidate];
        self.progressTimer = nil;
    }
}

- (void)onProgressTick {
    if (!self.isScreenAwake || !self.cardVisible) {
        [self updateProgressTimerRunning:NO];
        return;
    }
    [self refreshNowPlayingAnimated:NO];
}

#pragma mark - Expand / Collapse Album Art Mode (Silky 0.48s / 0.44s)

- (void)setExpanded:(BOOL)expanded animated:(BOOL)animated {
    if (!self.expandedOverlay || !self.cardView) return;
    if (self.isExpanded == expanded) return;
    self.isExpanded = expanded;
    LM18RestartLockScreenDimTimer();

    CGRect sb = (self.awayView && self.awayView.bounds.size.width >= 100.0f) ? self.awayView.bounds : [UIScreen mainScreen].bounds;
    BOOL hasNotifs = [self hasVisibleNotificationsInAwayView:self.awayView];

    if (expanded) {
        BOOL hadNotifs = (hasNotifs && !self.passcodeActive);
        [self resetNotificationScrollAnimated:NO];
        CGRect preCardFrame = self.cardView.frame;
        [self layoutForAwayView:self.awayView];
        [self ensureProperZOrderInAwayView:self.awayView];

        CGRect targetExpandedCardFrame = [self targetCardFrameForBounds:sb hasNotifs:hasNotifs expanded:YES];
        UIImage *expandedBg = self.cachedArtBlur ? self.cachedArtBlur : self.cachedWallpaperBlur;
        self.expandedArtView.image = self.cachedArtwork ? self.cachedArtwork : LM18PlaceholderArtworkImage();
        self.expandedBackdropView.image = expandedBg;
        [self.cardView setExpandedMode:YES animated:animated];

        self.expandedOverlay.hidden = NO;
        self.expandedOverlay.transform = CGAffineTransformIdentity;
        self.expandedArtShadow.alpha = 1.0f;
        self.expandedBackdropView.alpha = 1.0f;
        self.expandedDimView.alpha = 1.0f;
        if (self.notifTableView) self.notifTableView.userInteractionEnabled = NO;

        if (!animated) {
            self.expandedOverlay.alpha = 1.0f;
            self.widgetsRowView.alpha = 0.0f;
            self.expandedArtShadow.transform = CGAffineTransformIdentity;
            self.cardView.frame = targetExpandedCardFrame;
            if (expandedBg) [self.cardView updateBackdropImage:expandedBg screenBounds:sb];
            if (self.notifHeaderBar) {
                self.notifHeaderBar.alpha = 0.0f;
                self.notifHeaderBar.hidden = YES;
            }
            if (self.notifTableView) {
                self.notifTableView.alpha = 0.0f;
                self.notifTableView.transform = CGAffineTransformMakeTranslation(0.0f, 18.0f);
                self.notifTableView.hidden = YES;
            }
            return;
        }

        // Glide card smoothly down from its notification-docked position while fading notifications out cleanly
        self.cardView.frame = preCardFrame;
        if (hadNotifs) {
            if (self.notifHeaderBar) {
                self.notifHeaderBar.hidden = NO;
                self.notifHeaderBar.alpha = 1.0f;
            }
            if (self.notifTableView) {
                self.notifTableView.hidden = NO;
                self.notifTableView.alpha = 1.0f;
                self.notifTableView.transform = CGAffineTransformIdentity;
            }
        }
        self.expandedOverlay.alpha = 0.0f;
        self.expandedArtShadow.transform = CGAffineTransformConcat(
            CGAffineTransformMakeScale(0.76f, 0.76f),
            CGAffineTransformMakeTranslation(0.0f, 28.0f));
        LM18SmoothAnimate(0.48, ^{
            self.expandedOverlay.alpha = 1.0f;
            self.widgetsRowView.alpha = 0.0f;
            self.expandedArtShadow.transform = CGAffineTransformIdentity;
            self.cardView.frame = targetExpandedCardFrame;
            if (expandedBg) [self.cardView updateBackdropImage:expandedBg screenBounds:sb];
            if (self.notifHeaderBar) self.notifHeaderBar.alpha = 0.0f;
            if (self.notifTableView) {
                self.notifTableView.alpha = 0.0f;
                self.notifTableView.transform = CGAffineTransformMakeTranslation(0.0f, 18.0f);
            }
        }, ^(BOOL finished) {
            if (self.isExpanded) {
                if (self.notifHeaderBar) self.notifHeaderBar.hidden = YES;
                if (self.notifTableView) self.notifTableView.hidden = YES;
            }
        });
    } else {
        [self.cardView setExpandedMode:NO animated:animated];
        CGRect targetCollapsedCardFrame = [self targetCardFrameForBounds:sb hasNotifs:hasNotifs expanded:NO];
        if (hasNotifs && !self.passcodeActive) {
            if (self.notifHeaderBar) {
                self.notifHeaderBar.hidden = NO;
                if (animated) self.notifHeaderBar.alpha = 0.0f;
            }
            if (self.notifTableView) {
                self.notifTableView.hidden = NO;
                self.notifTableView.userInteractionEnabled = YES;
                if (animated) {
                    self.notifTableView.alpha = 0.0f;
                    self.notifTableView.transform = CGAffineTransformMakeTranslation(0.0f, 18.0f);
                }
            }
        }

        if (!animated) {
            self.expandedOverlay.alpha = 0.0f;
            self.expandedOverlay.hidden = YES;
            self.widgetsRowView.alpha = 1.0f;
            self.expandedArtShadow.transform = CGAffineTransformIdentity;
            self.cardView.frame = targetCollapsedCardFrame;
            if (self.cachedWallpaperBlur) [self.cardView updateBackdropImage:self.cachedWallpaperBlur screenBounds:sb];
            if (self.notifHeaderBar) {
                self.notifHeaderBar.alpha = 1.0f;
                self.notifHeaderBar.hidden = (!hasNotifs || self.passcodeActive);
            }
            if (self.notifTableView) {
                self.notifTableView.alpha = 1.0f;
                self.notifTableView.transform = CGAffineTransformIdentity;
                self.notifTableView.hidden = (!hasNotifs || self.passcodeActive);
                self.notifTableView.userInteractionEnabled = (hasNotifs && !self.passcodeActive);
            }
            [self layoutForAwayView:self.awayView];
            return;
        }

        LM18SmoothAnimate(0.44, ^{
            self.expandedOverlay.alpha = 0.0f;
            self.widgetsRowView.alpha = 1.0f;
            self.expandedArtShadow.transform = CGAffineTransformConcat(
                CGAffineTransformMakeScale(0.78f, 0.78f),
                CGAffineTransformMakeTranslation(0.0f, 26.0f));
            self.cardView.frame = targetCollapsedCardFrame;
            if (self.cachedWallpaperBlur) [self.cardView updateBackdropImage:self.cachedWallpaperBlur screenBounds:sb];
            if (hasNotifs && !self.passcodeActive) {
                if (self.notifHeaderBar) self.notifHeaderBar.alpha = 1.0f;
                if (self.notifTableView) {
                    self.notifTableView.alpha = 1.0f;
                    self.notifTableView.transform = CGAffineTransformIdentity;
                }
            }
        }, ^(BOOL finished) {
            if (!self.isExpanded) {
                self.expandedOverlay.hidden = YES;
                self.expandedArtShadow.transform = CGAffineTransformIdentity;
                [self layoutForAwayView:self.awayView];
            }
        });
    }
}

- (void)onExpandedOverlayTapped {
    [self setExpanded:NO animated:YES];
}

#pragma mark - iOS 18 Notification Actions (Tap to Open, Swipe Left to Delete, Clear All X)

- (void)launchBundleIdentifier:(NSString *)bundleID {
    if (bundleID.length == 0) return;
    NSString *launchID = [bundleID copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIApplication *sb = [UIApplication sharedApplication];
        if (sb && [sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
            [(SpringBoard *)sb launchApplicationWithIdentifier:launchID suspended:NO];
            return;
        }
        Class appCtrlCls = NSClassFromString(@"SBApplicationController");
        Class uiCtrlCls = NSClassFromString(@"SBUIController");
        if (appCtrlCls && uiCtrlCls && [appCtrlCls respondsToSelector:@selector(sharedInstance)] && [uiCtrlCls respondsToSelector:@selector(sharedInstance)]) {
            SBApplication *app = [[appCtrlCls sharedInstance] applicationWithDisplayIdentifier:launchID];
            SBUIController *uic = [uiCtrlCls sharedInstance];
            if (app && [uic respondsToSelector:@selector(activateApplicationAnimated:)]) {
                [uic activateApplicationAnimated:app];
            }
        }
    });
}

- (void)openClockAlarm {
    LM18PostAlarmRequest();
    [self launchBundleIdentifier:@"com.apple.mobiletimer"];
}

- (void)openCalculator {
    [self launchBundleIdentifier:@"com.apple.calculator"];
}

- (void)openCamera {
    [self launchBundleIdentifier:@"com.apple.camera"];
}

- (void)notifCardCellDidTap:(LM18NotifCardCell *)cell {
    if (!cell || !gLM18UnreadNotifs) return;
    NSIndexPath *ip = [self.notificationCenterTable indexPathForCell:cell];
    BOOL fromCenter = (ip != nil);
    if (fromCenter && (self.notificationCenterClosing || !LM18CanShowNotificationCenter())) return;
    if (!ip) ip = [self.notifTableView indexPathForCell:cell];
    if (!ip) return;
    NSUInteger index = fromCenter ? LM18IndexOfUnreadNotification([cell.notificationEntry objectForKey:@"key"]) : (NSUInteger)ip.row;
    if (index >= gLM18UnreadNotifs.count) return;

    NSDictionary *entry = [gLM18UnreadNotifs objectAtIndex:index];
    NSString *secID = [[entry objectForKey:@"sectionID"] copy];
    id b = [entry objectForKey:@"bulletin"];

    [gLM18UnreadNotifs removeObjectAtIndex:index];
    LM18ClearBulletinFromSystemObservers(b, secID);
    if (fromCenter) {
        [self closeNotificationCenterAnimated:NO];
        [self handleNotificationsDataChanged:NO];
        [self launchBundleIdentifier:secID];
        return;
    }
    [self.notifTableView reloadData];
    if (self.awayView) [self layoutForAwayView:self.awayView];

    gLM18OpeningNotification = YES;
    if ([self isPasscodeEnabledOnDevice]) {
        self.pendingLaunchBundleID = secID;
        [self performSilentNativeUnlock];
        return;
    }

    self.pendingLaunchBundleID = nil;
    [self handleUnlockStarting];
    [self performSilentNativeUnlock];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.60 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gLM18OpeningNotification = NO;
    });
    [self launchBundleIdentifier:secID];
}

- (void)notifCardCellDidRequestDelete:(LM18NotifCardCell *)cell {
    if (!cell || !gLM18UnreadNotifs) return;
    NSIndexPath *ip = [self.notificationCenterTable indexPathForCell:cell];
    BOOL fromCenter = (ip != nil);
    if (fromCenter && (self.notificationCenterClosing || !LM18CanShowNotificationCenter())) return;
    if (!ip) ip = [self.notifTableView indexPathForCell:cell];
    NSUInteger index = NSNotFound;
    if (ip) index = fromCenter ? LM18IndexOfUnreadNotification([cell.notificationEntry objectForKey:@"key"]) : (NSUInteger)ip.row;
    if (index >= gLM18UnreadNotifs.count) {
        [cell resetSlideVisuals];
        return;
    }

    NSDictionary *entry = [gLM18UnreadNotifs objectAtIndex:index];
    NSString *secID = [entry objectForKey:@"sectionID"];
    id b = [entry objectForKey:@"bulletin"];

    [gLM18UnreadNotifs removeObjectAtIndex:index];
    LM18ClearBulletinFromSystemObservers(b, secID);

    if (fromCenter) {
        [self handleNotificationsDataChanged:NO];
        return;
    }
    if (gLM18UnreadNotifs.count == 0) {
        [self.notifTableView reloadData];
        [self resetNotificationScrollAnimated:YES];
    } else {
        @try {
            [self.notifTableView deleteRowsAtIndexPaths:[NSArray arrayWithObject:ip]
                                       withRowAnimation:UITableViewRowAnimationFade];
        } @catch (NSException *e) {
            [self.notifTableView reloadData];
        }
    }
    if (self.awayView) {
        [self layoutForAwayView:self.awayView];
    }
}

- (void)clearAllNotifications {
    if (!gLM18UnreadNotifs || gLM18UnreadNotifs.count == 0) return;
    NSArray *snapshot = [NSArray arrayWithArray:gLM18UnreadNotifs];

    LM18GentleUnlockAnimate(0.44, ^{
        if (self.notifTableView) {
            self.notifTableView.alpha = 0.0f;
            self.notifTableView.transform = CGAffineTransformMakeTranslation(0.0f, -14.0f);
        }
        if (self.notifHeaderBar) {
            self.notifHeaderBar.alpha = 0.0f;
        }
    }, ^(BOOL finished) {
        for (NSDictionary *entry in snapshot) {
            LM18ClearBulletinFromSystemObservers([entry objectForKey:@"bulletin"], [entry objectForKey:@"sectionID"]);
        }
        [gLM18UnreadNotifs removeAllObjects];
        [self reloadNotificationCenter];
        if (self.notifTableView) {
            [self.notifTableView reloadData];
            self.notifTableView.transform = CGAffineTransformIdentity;
            self.notifTableView.alpha = 1.0f;
            self.notifTableView.hidden = YES;
        }
        if (self.notifHeaderBar) {
            self.notifHeaderBar.alpha = 1.0f;
            self.notifHeaderBar.hidden = YES;
        }
        [self resetNotificationScrollAnimated:YES];
        if (self.awayView) {
            [self layoutForAwayView:self.awayView];
        }
    });
}

- (void)onClearAllNotificationsTapped {
    LM18RestartLockScreenDimTimer();
    [UIView animateWithDuration:0.10 animations:^{
        self.notifClearButton.transform = CGAffineTransformMakeScale(0.84f, 0.84f);
    } completion:^(BOOL finished) {
        LM18FluidAnimate(0.22, ^{
            self.notifClearButton.transform = CGAffineTransformIdentity;
        }, nil);
    }];
    [self clearAllNotifications];
}

#pragma mark - Lock Screen Lifecycle

- (void)handleScreenWake {
    BOOL wasAwake = self.isScreenAwake;
    self.screenStateEpoch = self.screenStateEpoch + 1;
    NSUInteger wakeEpoch = self.screenStateEpoch;
    self.unlockSuppressUntil = 0.0;
    self.isCurtainUnlocking = NO;
    self.isScreenAwake = YES;
    LM18RequestMediaRemoteSync(YES, ^{
        LM18LockController *c = [LM18LockController sharedController];
        if (c.isScreenAwake && c.awayView && !c.passcodeActive && ![c isUnlockSuppressed]) {
            [c refreshNowPlayingAnimated:NO];
        }
    });
    if (!wasAwake && self.awayView) {
        [self attachToAwayView:self.awayView];
    } else {
        LM18BootstrapUnreadFromNotificationCenter();
        if (self.notifTableView) [self.notifTableView reloadData];
        [self refreshNotificationTimestamps];
        if (self.awayView) [self layoutForAwayView:self.awayView];
        [self startClockTimer];
        [self refreshNowPlayingAnimated:NO];
    }
    if (self.cardVisible && self.cardView && self.cardView.isPlaying && !self.cardView.hidden && !self.isExpanded) {
        [self.cardView.waveformView setAnimating:YES];
        [self updateProgressTimerRunning:YES];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.screenStateEpoch == wakeEpoch && self.isScreenAwake && self.awayView && !self.passcodeActive && ![self isUnlockSuppressed]) {
            LM18RequestMediaRemoteSync(YES, ^{
                LM18LockController *c = [LM18LockController sharedController];
                if (c.screenStateEpoch == wakeEpoch && c.isScreenAwake && c.awayView && !c.passcodeActive && ![c isUnlockSuppressed]) {
                    [c refreshNowPlayingAnimated:NO];
                }
            });
            [self refreshNowPlayingAnimated:NO];
        }
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.85 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.screenStateEpoch == wakeEpoch && self.isScreenAwake && self.awayView && !self.passcodeActive && ![self isUnlockSuppressed]) {
            [self refreshNowPlayingAnimated:NO];
        }
    });
}

- (void)handleScreenDim {
    self.screenStateEpoch = self.screenStateEpoch + 1;
    [self closeNotificationCenterAnimated:NO];
    [self.controlCenter closeAnimated:NO];
    [self.controlCenter updateBottomEdgeGrabber];
    self.isScreenAwake = NO;
    [self stopClockTimer];
    [self updateProgressTimerRunning:NO];
    [self setNotifScrollPerformanceMode:NO];
    [self.cardView.waveformView setAnimating:NO];
    [self.cardView hideVolumeBarAnimated:NO];
    [self resetStatusBarTransformAnimated:NO];
}

- (void)handleUnlockStarting {
    if (self.isCurtainUnlocking) return;
    self.screenStateEpoch = self.screenStateEpoch + 1;
    self.unlockSuppressUntil = CFAbsoluteTimeGetCurrent() + 0.75;
    self.isScreenAwake = NO;
    self.forceShowCard = NO;
    [self stopClockTimer];
    [self.pendingHideTimer invalidate];
    self.pendingHideTimer = nil;
    [self updateProgressTimerRunning:NO];
    [self.cardView.waveformView setAnimating:NO];
    [self.cardView hideVolumeBarAnimated:NO];
    [self resetStatusBarTransformAnimated:NO];

    self.lockContainer.hidden = YES;
    self.notifHeaderBar.hidden = YES;
    self.notifTableView.hidden = YES;
    [self resetNotificationScrollAnimated:NO];
    self.cardView.alpha = 0.0f;
    self.cardView.hidden = YES;
    self.cardVisible = NO;
    self.cardView.transform = CGAffineTransformIdentity;
    self.cardView.userInteractionEnabled = YES;
    [self.cardView setExpandedMode:NO animated:NO];
    if (self.expandedOverlay) {
        self.expandedOverlay.alpha = 0.0f;
        self.expandedOverlay.hidden = YES;
        self.isExpanded = NO;
    }
    self.widgetsRowView.alpha = 1.0f;
    [self resetNotificationViewsTransforms];
}

- (void)handleUnlockCancelled {
    gLM18OpeningNotification = NO;
    self.pendingLaunchBundleID = nil;
    self.screenStateEpoch = self.screenStateEpoch + 1;
    self.unlockSuppressUntil = 0.0;
    self.isCurtainUnlocking = NO;
    self.isScreenAwake = YES;
    self.passcodeActive = NO;
    self.lockContainer.transform = CGAffineTransformIdentity;
    self.lockContainer.alpha = 1.0f;
    self.cardView.userInteractionEnabled = YES;
    self.widgetsRowView.alpha = self.isExpanded ? 0.0f : 1.0f;
    self.homeBarPill.transform = CGAffineTransformIdentity;
    if (self.expandedOverlay) {
        self.expandedOverlay.transform = CGAffineTransformIdentity;
        self.expandedArtShadow.transform = CGAffineTransformIdentity;
        self.expandedArtShadow.alpha = 1.0f;
        self.expandedBackdropView.alpha = 1.0f;
        self.expandedDimView.alpha = 1.0f;
    }
    if (self.notifTableView) [self.notifTableView reloadData];
    [self resetNotificationViewsTransforms];
    [self resetNotificationScrollAnimated:NO];
    if (self.awayView) [self layoutForAwayView:self.awayView];
    [self updateOwnViewsVisibility];
    [self startClockTimer];
    [self refreshNowPlayingAnimated:YES];
}

- (void)handleUnlocked {
    if (self.alarmActive) {
        [self dismissAlarmOverlayAnimated:NO];
    }
    NSString *pendingID = [self.pendingLaunchBundleID copy];
    self.pendingLaunchBundleID = nil;
    [self handleUnlockStarting];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self.controlCenter updateBottomEdgeGrabber];
    });
    if (pendingID.length > 0) {
        [self launchBundleIdentifier:pendingID];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.60 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            gLM18OpeningNotification = NO;
        });
    } else {
        gLM18OpeningNotification = NO;
    }
    [self scheduleNotificationCenterPreparation];
    [self.controlCenter schedulePreparation];
}

- (void)handleDoubleTapHomeOnLockScreen {
    if (!self.awayView || !self.cardView || self.passcodeActive) return;
    if (self.cardVisible) {
        [UIView animateWithDuration:0.10 animations:^{
            self.cardView.transform = CGAffineTransformMakeScale(1.025f, 1.025f);
        } completion:^(BOOL finished) {
            LM18FluidAnimate(0.24, ^{
                self.cardView.transform = CGAffineTransformIdentity;
            }, nil);
        }];
    } else {
        self.forceShowCard = YES;
        [self refreshNowPlayingAnimated:YES];
    }
}

#pragma mark - iOS 18 Lock Screen Alarm & Timer Overlay

static BOOL LM18IsDeviceLocked(void) {
    Class acCls = NSClassFromString(@"SBAwayController");
    if (acCls && [acCls respondsToSelector:@selector(sharedAwayControllerIfExists)]) {
        SBAwayController *ac = [acCls sharedAwayControllerIfExists];
        if (ac && [ac respondsToSelector:@selector(isLocked)]) {
            return [ac isLocked];
        }
    }
    return NO;
}

static NSString *LM18BulletinUniqueID(id bulletin) {
    if (!bulletin) return nil;
    if ([bulletin respondsToSelector:@selector(bulletinID)]) {
        NSString *bid = [(LM18BulletinStub *)bulletin bulletinID];
        if ([bid isKindOfClass:[NSString class]] && bid.length > 0) return bid;
    }
    if ([bulletin respondsToSelector:@selector(recordID)]) {
        NSString *rid = [(LM18BulletinStub *)bulletin recordID];
        if ([rid isKindOfClass:[NSString class]] && rid.length > 0) return rid;
    }
    return nil;
}

static BOOL LM18IsClockAlarmBulletin(id bulletin) {
    NSString *sec = LM18BulletinSectionID(bulletin);
    return (sec && [sec isEqualToString:@"com.apple.mobiletimer"]);
}

static id LM18BulletinFromAlertItem(id item) {
    if (!item) return nil;
    if ([item respondsToSelector:@selector(bulletin)]) {
        id b = [(LM18AlertItemStub *)item bulletin];
        if (b) return b;
    }
    @try {
        id b = [item valueForKey:@"_bulletin"];
        if (b) return b;
    } @catch (NSException *e) {
    }
    return nil;
}

static BOOL LM18IsClockAlarmAlertItem(id item) {
    if (!item) return NO;
    id bul = LM18BulletinFromAlertItem(item);
    if (LM18IsClockAlarmBulletin(bul)) return YES;
    NSString *cls = NSStringFromClass([item class]);
    if (cls &&
        ([cls rangeOfString:@"ClockAlert" options:NSCaseInsensitiveSearch].location != NSNotFound ||
         [cls rangeOfString:@"AlarmAlert" options:NSCaseInsensitiveSearch].location != NSNotFound ||
         [cls rangeOfString:@"TimerAlert" options:NSCaseInsensitiveSearch].location != NSNotFound ||
         [cls rangeOfString:@"MobileTimer" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
        return YES;
    }
    if ([item respondsToSelector:@selector(application)]) {
        id app = [(LM18AlertItemStub *)item application];
        if (app && [app respondsToSelector:@selector(displayIdentifier)]) {
            NSString *did = [(SBApplication *)app displayIdentifier];
            if ([did isKindOfClass:[NSString class]] && [did isEqualToString:@"com.apple.mobiletimer"]) {
                return YES;
            }
        }
    }
    return NO;
}

static BOOL LM18TextMatchesAny(NSString *text, NSArray *keywords) {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return NO;
    NSString *low = [text lowercaseString];
    for (NSString *kw in keywords) {
        if ([low rangeOfString:kw].location != NSNotFound) return YES;
    }
    return NO;
}

static UIImage *LM18RenderAlarmBellIcon(CGFloat side) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        CGFloat s = side / 28.0f;
        CGContextScaleCTM(ctx, s, s);
        UIColor *orange = [UIColor colorWithRed:1.0f green:0.624f blue:0.039f alpha:1.0f];
        [orange setStroke];
        [orange setFill];
        CGContextSetLineWidth(ctx, 2.2f);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);

        // Main clock circle
        CGContextStrokeEllipseInRect(ctx, CGRectMake(5.0f, 6.5f, 18.0f, 18.0f));
        // Clock hands (12:15 style)
        CGContextMoveToPoint(ctx, 14.0f, 10.5f);
        CGContextAddLineToPoint(ctx, 14.0f, 15.5f);
        CGContextAddLineToPoint(ctx, 17.8f, 17.2f);
        CGContextStrokePath(ctx);
        // Top-left & top-right alarm bells
        CGContextMoveToPoint(ctx, 4.2f, 7.6f);
        CGContextAddLineToPoint(ctx, 8.6f, 3.6f);
        CGContextMoveToPoint(ctx, 23.8f, 7.6f);
        CGContextAddLineToPoint(ctx, 19.4f, 3.6f);
        CGContextStrokePath(ctx);
        // Little bottom feet
        CGContextMoveToPoint(ctx, 7.5f, 23.2f);
        CGContextAddLineToPoint(ctx, 5.5f, 25.6f);
        CGContextMoveToPoint(ctx, 20.5f, 23.2f);
        CGContextAddLineToPoint(ctx, 22.5f, 25.6f);
        CGContextStrokePath(ctx);
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)ensureAlarmWindow {
    if (self.alarmWindow) return;
    CGRect bounds = [UIScreen mainScreen].bounds;

    UIWindow *win = [[UIWindow alloc] initWithFrame:bounds];
    win.windowLevel = 2300.0f; // Above stock UIAlertNormalWindow (~2000) & SBAwayView (1000)
    win.backgroundColor = [UIColor colorWithRed:0.05f green:0.055f blue:0.07f alpha:1.0f];
    win.hidden = YES;
    win.alpha = 0.0f;

    self.alarmBackdropView = [[UIImageView alloc] initWithFrame:bounds];
    self.alarmBackdropView.contentMode = UIViewContentModeScaleAspectFill;
    self.alarmBackdropView.clipsToBounds = YES;
    [win addSubview:self.alarmBackdropView];

    self.alarmDimView = [[UIView alloc] initWithFrame:bounds];
    self.alarmDimView.backgroundColor = [UIColor colorWithRed:0.03f green:0.035f blue:0.05f alpha:0.64f];
    [win addSubview:self.alarmDimView];

    self.alarmIconView = [[UIImageView alloc] initWithImage:LM18RenderAlarmBellIcon(28.0f)];
    self.alarmIconView.contentMode = UIViewContentModeScaleAspectFit;
    [win addSubview:self.alarmIconView];

    self.alarmTimeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.alarmTimeLabel.backgroundColor = [UIColor clearColor];
    self.alarmTimeLabel.textColor = [UIColor whiteColor];
    self.alarmTimeLabel.textAlignment = NSTextAlignmentCenter;
    self.alarmTimeLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:74.0f];
    if (!self.alarmTimeLabel.font) self.alarmTimeLabel.font = [UIFont boldSystemFontOfSize:74.0f];
    self.alarmTimeLabel.adjustsFontSizeToFitWidth = YES;
    self.alarmTimeLabel.minimumScaleFactor = 0.65f;
    self.alarmTimeLabel.layer.shadowColor = [UIColor blackColor].CGColor;
    self.alarmTimeLabel.layer.shadowOpacity = 0.35f;
    self.alarmTimeLabel.layer.shadowRadius = 10.0f;
    self.alarmTimeLabel.layer.shadowOffset = CGSizeMake(0.0f, 3.0f);
    [win addSubview:self.alarmTimeLabel];

    self.alarmTitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.alarmTitleLabel.backgroundColor = [UIColor clearColor];
    self.alarmTitleLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.90f];
    self.alarmTitleLabel.textAlignment = NSTextAlignmentCenter;
    self.alarmTitleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:22.0f];
    if (!self.alarmTitleLabel.font) self.alarmTitleLabel.font = [UIFont boldSystemFontOfSize:22.0f];
    self.alarmTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.alarmTitleLabel.numberOfLines = 2;
    [win addSubview:self.alarmTitleLabel];

    BOOL vi = LM18IsVietnamese();

    self.alarmSnoozeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.alarmSnoozeButton.backgroundColor = [UIColor colorWithRed:1.0f green:0.624f blue:0.039f alpha:1.0f];
    [self.alarmSnoozeButton setTitle:(vi ? @"B\u00e1o l\u1ea1i" : @"Snooze") forState:UIControlStateNormal];
    [self.alarmSnoozeButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.alarmSnoozeButton.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:20.0f];
    if (!self.alarmSnoozeButton.titleLabel.font) self.alarmSnoozeButton.titleLabel.font = [UIFont boldSystemFontOfSize:20.0f];
    self.alarmSnoozeButton.layer.shadowColor = [UIColor colorWithRed:1.0f green:0.55f blue:0.0f alpha:1.0f].CGColor;
    self.alarmSnoozeButton.layer.shadowOpacity = 0.36f;
    self.alarmSnoozeButton.layer.shadowRadius = 14.0f;
    self.alarmSnoozeButton.layer.shadowOffset = CGSizeMake(0.0f, 5.0f);
    [self.alarmSnoozeButton addTarget:self action:@selector(onAlarmButtonDown:) forControlEvents:UIControlEventTouchDown];
    [self.alarmSnoozeButton addTarget:self action:@selector(onAlarmButtonUp:) forControlEvents:(UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [self.alarmSnoozeButton addTarget:self action:@selector(onAlarmSnoozeTapped:) forControlEvents:UIControlEventTouchUpInside];
    [win addSubview:self.alarmSnoozeButton];

    self.alarmStopButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.alarmStopButton setTitle:(vi ? @"D\u1eebng" : @"Stop") forState:UIControlStateNormal];
    [self.alarmStopButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.alarmStopButton addTarget:self action:@selector(onAlarmButtonDown:) forControlEvents:UIControlEventTouchDown];
    [self.alarmStopButton addTarget:self action:@selector(onAlarmButtonUp:) forControlEvents:(UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [self.alarmStopButton addTarget:self action:@selector(onAlarmStopTapped:) forControlEvents:UIControlEventTouchUpInside];
    [win addSubview:self.alarmStopButton];

    self.alarmWindow = win;
    [self layoutAlarmWindow];
}

- (void)layoutAlarmWindow {
    if (!self.alarmWindow) return;
    CGRect bounds = [UIScreen mainScreen].bounds;
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    BOOL tall = (h >= 540.0f);

    self.alarmWindow.frame = bounds;
    self.alarmBackdropView.frame = bounds;
    self.alarmDimView.frame = bounds;

    CGFloat iconY = tall ? 66.0f : 44.0f;
    self.alarmIconView.frame = CGRectMake(floorf((float)((w - 28.0f) * 0.5f)), iconY, 28.0f, 28.0f);
    self.alarmTimeLabel.frame = CGRectMake(14.0f, iconY + 34.0f, w - 28.0f, 82.0f);
    self.alarmTitleLabel.frame = CGRectMake(24.0f, iconY + 120.0f, w - 48.0f, 54.0f);

    if (self.alarmCanSnooze) {
        self.alarmSnoozeButton.hidden = NO;
        CGFloat snW = 228.0f;
        CGFloat snH = 62.0f;
        CGFloat snY = h - (tall ? 206.0f : 180.0f);
        self.alarmSnoozeButton.frame = CGRectMake(floorf((float)((w - snW) * 0.5f)), snY, snW, snH);
        self.alarmSnoozeButton.layer.cornerRadius = snH * 0.5f;

        CGFloat stW = 152.0f;
        CGFloat stH = 48.0f;
        CGFloat stY = h - (tall ? 106.0f : 90.0f);
        self.alarmStopButton.frame = CGRectMake(floorf((float)((w - stW) * 0.5f)), stY, stW, stH);
        self.alarmStopButton.layer.cornerRadius = stH * 0.5f;
        self.alarmStopButton.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.16f];
        self.alarmStopButton.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.24f].CGColor;
        self.alarmStopButton.layer.borderWidth = 0.75f;
        self.alarmStopButton.layer.shadowOpacity = 0.0f;
        self.alarmStopButton.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:17.0f];
        if (!self.alarmStopButton.titleLabel.font) self.alarmStopButton.titleLabel.font = [UIFont boldSystemFontOfSize:17.0f];
    } else {
        self.alarmSnoozeButton.hidden = YES;
        CGFloat stW = 228.0f;
        CGFloat stH = 62.0f;
        CGFloat stY = h - (tall ? 156.0f : 134.0f);
        self.alarmStopButton.frame = CGRectMake(floorf((float)((w - stW) * 0.5f)), stY, stW, stH);
        self.alarmStopButton.layer.cornerRadius = stH * 0.5f;
        self.alarmStopButton.backgroundColor = [UIColor colorWithRed:1.0f green:0.624f blue:0.039f alpha:1.0f];
        self.alarmStopButton.layer.borderWidth = 0.0f;
        self.alarmStopButton.layer.shadowColor = [UIColor colorWithRed:1.0f green:0.55f blue:0.0f alpha:1.0f].CGColor;
        self.alarmStopButton.layer.shadowOpacity = 0.36f;
        self.alarmStopButton.layer.shadowRadius = 14.0f;
        self.alarmStopButton.layer.shadowOffset = CGSizeMake(0.0f, 5.0f);
        self.alarmStopButton.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:20.0f];
        if (!self.alarmStopButton.titleLabel.font) self.alarmStopButton.titleLabel.font = [UIFont boldSystemFontOfSize:20.0f];
    }
}

- (void)updateAlarmClockText {
    if (!self.alarmTimeLabel) return;
    static NSDateFormatter *sAlarmFmt = nil;
    if (!sAlarmFmt) {
        sAlarmFmt = [[NSDateFormatter alloc] init];
        [sAlarmFmt setDateFormat:@"HH:mm"];
    }
    self.alarmTimeLabel.text = [sAlarmFmt stringFromDate:[NSDate date]];
}

- (void)hideStockAlertSheetForItem:(id)item {
    if (!item || ![item respondsToSelector:@selector(alertSheet)]) return;
    UIAlertView *sheet = [(LM18AlertItemStub *)item alertSheet];
    if ([sheet isKindOfClass:[UIView class]]) {
        sheet.alpha = 0.0f;
        sheet.hidden = YES;
        if (sheet.superview && [NSStringFromClass([sheet.superview class]) rangeOfString:@"Dimming" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            sheet.superview.alpha = 0.0f;
        }
    }
}

- (void)inspectAlarmCapabilitiesAndTitle {
    BOOL vi = LM18IsVietnamese();
    NSString *title = nil;
    NSString *msg = nil;

    id bul = self.activeAlarmBulletin;
    if (bul) {
        if ([bul respondsToSelector:@selector(title)]) title = [(LM18BulletinStub *)bul title];
        if ([bul respondsToSelector:@selector(message)]) msg = [(LM18BulletinStub *)bul message];
    }

    UIAlertView *sheet = (self.activeAlarmAlertItem && [self.activeAlarmAlertItem respondsToSelector:@selector(alertSheet)])
        ? [(LM18AlertItemStub *)self.activeAlarmAlertItem alertSheet] : nil;
    if (sheet) {
        if ((!title || title.length == 0) && sheet.title.length > 0) title = sheet.title;
        if ((!msg || msg.length == 0) && sheet.message.length > 0) msg = sheet.message;
    }

    NSString *displayLabel = nil;
    if (msg.length > 0 && ![msg isEqualToString:@"Clock"] && ![msg isEqualToString:@"\u0110\u1ed3ng h\u1ed3"]) {
        displayLabel = msg;
    } else if (title.length > 0 && ![title isEqualToString:@"Clock"] && ![title isEqualToString:@"\u0110\u1ed3ng h\u1ed3"]) {
        displayLabel = title;
    } else {
        displayLabel = vi ? @"B\u00e1o th\u1ee9c" : @"Alarm";
    }
    self.alarmTitleLabel.text = displayLabel;

    NSArray *snoozeWords = [NSArray arrayWithObjects:@"b\u00e1o l\u1ea1i", @"snooze", @"nh\u1eafc l\u1ea1i", @"t\u1ea1m d\u1eebng", nil];
    NSArray *stopWords = [NSArray arrayWithObjects:@"d\u1eebng", @"stop", @"ok", @"\u0111\u00f3ng", @"close", @"t\u1eaft", @"dismiss", nil];

    self.alarmSnoozeButtonIndex = -1;
    self.alarmStopButtonIndex = -1;
    BOOL canSnooze = NO;

    if (sheet && sheet.numberOfButtons > 0) {
        for (NSInteger i = 0; i < sheet.numberOfButtons; i++) {
            NSString *bt = [sheet buttonTitleAtIndex:i];
            if (LM18TextMatchesAny(bt, snoozeWords)) {
                self.alarmSnoozeButtonIndex = i;
                canSnooze = YES;
            } else if (LM18TextMatchesAny(bt, stopWords)) {
                self.alarmStopButtonIndex = i;
            }
        }
        // On iOS 6 Lock Screen with Snooze ON, stock alertSheet has 1 single Snooze button while Stop is on the Lock Bar
        if (sheet.numberOfButtons == 1 && self.alarmSnoozeButtonIndex < 0 && self.alarmStopButtonIndex < 0) {
            self.alarmSnoozeButtonIndex = 0;
            canSnooze = YES;
        }
    }

    if (!canSnooze && bul) {
        if ([bul respondsToSelector:@selector(snoozeAction)] && [(LM18BulletinStub *)bul snoozeAction] != nil) {
            canSnooze = YES;
        } else if ([bul respondsToSelector:@selector(alternateAction)] && [(LM18BulletinStub *)bul alternateAction] != nil) {
            canSnooze = YES;
        } else if ([bul respondsToSelector:@selector(buttons)]) {
            NSArray *btns = [(LM18BulletinStub *)bul buttons];
            if ([btns isKindOfClass:[NSArray class]] && btns.count > 0) {
                canSnooze = YES;
            }
        }
    }

    // Countdown timers never have Snooze
    if (LM18TextMatchesAny(displayLabel, [NSArray arrayWithObjects:@"h\u1eb9n gi\u1edd", @"timer", nil]) && self.alarmSnoozeButtonIndex < 0) {
        canSnooze = NO;
    }

    self.alarmCanSnooze = canSnooze;
    [self layoutAlarmWindow];
}

- (void)presentAlarmOverlay {
    [self ensureAlarmWindow];
    [self closeNotificationCenterAnimated:NO];
    [self inspectAlarmCapabilitiesAndTitle];
    [self updateAlarmClockText];

    UIImage *bg = self.cachedWallpaperBlur;
    if (!bg && self.awayView) {
        bg = LM18BlurredLockWallpaper(self.awayView, self.lockContainer, self.expandedOverlay, nil);
        if (bg) self.cachedWallpaperBlur = bg;
    }
    self.alarmBackdropView.image = bg;

    [self.alarmClockTimer invalidate];
    self.alarmClockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                            target:self
                                                          selector:@selector(updateAlarmClockText)
                                                          userInfo:nil
                                                           repeats:YES];

    // Gentle pulse on the orange alarm icon
    [self.alarmIconView.layer removeAnimationForKey:@"lm18AlarmPulse"];
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = [NSNumber numberWithFloat:1.0f];
    pulse.toValue = [NSNumber numberWithFloat:0.45f];
    pulse.duration = 0.85;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [self.alarmIconView.layer addAnimation:pulse forKey:@"lm18AlarmPulse"];

    if (!self.alarmActive) {
        self.alarmActive = YES;
        self.alarmWindow.hidden = NO;
        self.alarmWindow.alpha = 0.0f;
        self.alarmSnoozeButton.transform = CGAffineTransformMakeScale(0.94f, 0.94f);
        self.alarmStopButton.transform = CGAffineTransformMakeScale(0.94f, 0.94f);
        LM18FluidAnimate(0.32, ^{
            self.alarmWindow.alpha = 1.0f;
            self.alarmSnoozeButton.transform = CGAffineTransformIdentity;
            self.alarmStopButton.transform = CGAffineTransformIdentity;
        }, nil);
    } else {
        self.alarmWindow.hidden = NO;
        self.alarmWindow.alpha = 1.0f;
    }
    LM18RestartLockScreenDimTimer();
}

- (void)dismissAlarmOverlayAnimated:(BOOL)animated {
    [self.alarmClockTimer invalidate];
    self.alarmClockTimer = nil;
    [self.alarmIconView.layer removeAnimationForKey:@"lm18AlarmPulse"];

    self.activeAlarmAlertItem = nil;
    self.activeAlarmBulletin = nil;
    self.activeAlarmObserver = nil;
    self.activeAlarmBulletinID = nil;
    self.alarmSnoozeButtonIndex = -1;
    self.alarmStopButtonIndex = -1;

    if (!self.alarmActive && (!self.alarmWindow || self.alarmWindow.hidden)) return;
    self.alarmActive = NO;

    if (animated && self.alarmWindow && !self.alarmWindow.hidden) {
        LM18FluidAnimate(0.28, ^{
            self.alarmWindow.alpha = 0.0f;
        }, ^(BOOL finished) {
            if (!self.alarmActive) {
                self.alarmWindow.hidden = YES;
            }
        });
    } else if (self.alarmWindow) {
        self.alarmWindow.alpha = 0.0f;
        self.alarmWindow.hidden = YES;
    }
}

- (void)killAlarmSoundSafetyNetForBulletin:(id)bulletin {
    Class scCls = NSClassFromString(@"SBBulletinSoundController");
    if (!scCls) return;
    id sc = nil;
    if ([scCls respondsToSelector:@selector(sharedInstanceIfExists)]) {
        sc = [(id)scCls sharedInstanceIfExists];
    } else if ([scCls respondsToSelector:@selector(sharedInstance)]) {
        sc = [(id)scCls sharedInstance];
    }
    if (!sc) return;
    if (bulletin && [sc respondsToSelector:@selector(killSoundForBulletin:)]) {
        [(LM18BulletinSoundControllerStub *)sc killSoundForBulletin:bulletin];
    } else if ([sc respondsToSelector:@selector(killSounds)]) {
        [(LM18BulletinSoundControllerStub *)sc killSounds];
    }
}

- (void)onAlarmButtonDown:(UIButton *)btn {
    [UIView animateWithDuration:0.12 animations:^{
        btn.transform = CGAffineTransformMakeScale(0.94f, 0.94f);
        btn.alpha = 0.86f;
    }];
}

- (void)onAlarmButtonUp:(UIButton *)btn {
    [UIView animateWithDuration:0.20 animations:^{
        btn.transform = CGAffineTransformIdentity;
        btn.alpha = 1.0f;
    }];
}

- (void)onAlarmSnoozeTapped:(UIButton *)btn {
    [self onAlarmButtonUp:btn];
    id item = self.activeAlarmAlertItem;
    id bul = self.activeAlarmBulletin;
    id obs = self.activeAlarmObserver;
    NSInteger snIdx = self.alarmSnoozeButtonIndex;

    BOOL handled = NO;
    UIAlertView *sheet = (item && [item respondsToSelector:@selector(alertSheet)])
        ? [(LM18AlertItemStub *)item alertSheet] : nil;
    if (sheet && snIdx >= 0 && snIdx < sheet.numberOfButtons) {
        [sheet dismissWithClickedButtonIndex:snIdx animated:NO];
        handled = YES;
    }

    if (!handled && bul && obs && [obs respondsToSelector:@selector(sendResponse:)]) {
        id resp = nil;
        if ([bul respondsToSelector:@selector(responseForSnoozeAction)]) {
            resp = [(LM18BulletinStub *)bul responseForSnoozeAction];
        }
        if (!resp && [bul respondsToSelector:@selector(responseForButtonActionAtIndex:)]) {
            resp = [(LM18BulletinStub *)bul responseForButtonActionAtIndex:0];
        }
        if (!resp && [bul respondsToSelector:@selector(responseForAlternateAction)]) {
            resp = [(LM18BulletinStub *)bul responseForAlternateAction];
        }
        if (resp) {
            [(LM18BBObserverStub *)obs sendResponse:resp];
            handled = YES;
        }
    }

    if (!handled && item) {
        Class aicCls = NSClassFromString(@"SBAlertItemsController");
        id aic = (aicCls && [aicCls respondsToSelector:@selector(sharedInstanceIfExists)])
            ? [(id)aicCls sharedInstanceIfExists] : nil;
        if (aic && [aic respondsToSelector:@selector(deactivateAlertItem:reason:)]) {
            [(SBAlertItemsController *)aic deactivateAlertItem:item reason:1];
        } else if ([item respondsToSelector:@selector(dismiss:)]) {
            [(LM18AlertItemStub *)item dismiss:1];
        }
    }

    [self killAlarmSoundSafetyNetForBulletin:bul];
    if (bul) {
        LM18RemoveUnreadBulletinObj(bul);
        [self handleNotificationsDataChanged:NO];
    }
    [self dismissAlarmOverlayAnimated:YES];
}

- (void)onAlarmStopTapped:(UIButton *)btn {
    [self onAlarmButtonUp:btn];
    id item = self.activeAlarmAlertItem;
    id bul = self.activeAlarmBulletin;
    id obs = self.activeAlarmObserver;
    NSInteger stIdx = self.alarmStopButtonIndex;

    BOOL handled = NO;
    UIAlertView *sheet = (item && [item respondsToSelector:@selector(alertSheet)])
        ? [(LM18AlertItemStub *)item alertSheet] : nil;

    // 1. If stock alert sheet has an explicit Stop / OK button (Timer or Snooze OFF), click it natively
    if (sheet && stIdx >= 0 && stIdx < sheet.numberOfButtons) {
        [sheet dismissWithClickedButtonIndex:stIdx animated:NO];
        handled = YES;
    }

    // 2. Otherwise (Lock Screen Alarm with Snooze ON), send native Default (Stop) BBResponse so Clock stops & cancels snooze
    if (!handled && bul && obs && [obs respondsToSelector:@selector(sendResponse:)]) {
        id resp = nil;
        if ([bul respondsToSelector:@selector(responseForDefaultAction)]) {
            resp = [(LM18BulletinStub *)bul responseForDefaultAction];
        }
        if (!resp && [bul respondsToSelector:@selector(responseForAcknowledgeAction)]) {
            resp = [(LM18BulletinStub *)bul responseForAcknowledgeAction];
        }
        if (resp) {
            [(LM18BBObserverStub *)obs sendResponse:resp];
            handled = YES;
        }
    }

    // 3. Fallback: invoke SBBulletinModalAlert's own unlock/stop action
    if (!handled && item && [item respondsToSelector:@selector(performUnlockAction)]) {
        [(LM18AlertItemStub *)item performUnlockAction];
        handled = YES;
    }

    // 4. Cleanly deactivate the hidden stock modal alert (reason 0 = deactivate, never snooze!)
    if (item) {
        Class aicCls = NSClassFromString(@"SBAlertItemsController");
        id aic = (aicCls && [aicCls respondsToSelector:@selector(sharedInstanceIfExists)])
            ? [(id)aicCls sharedInstanceIfExists] : nil;
        if (aic && [aic respondsToSelector:@selector(deactivateAlertItem:reason:)]) {
            [(SBAlertItemsController *)aic deactivateAlertItem:item reason:0];
        } else if (aic && [aic respondsToSelector:@selector(deactivateAlertItem:)]) {
            [(SBAlertItemsController *)aic deactivateAlertItem:item];
        } else if ([item respondsToSelector:@selector(dismiss:)]) {
            [(LM18AlertItemStub *)item dismiss:0];
        }
    }

    [self killAlarmSoundSafetyNetForBulletin:bul];
    if (bul) {
        LM18RemoveUnreadBulletinObj(bul);
        [self handleNotificationsDataChanged:NO];
    }
    [self dismissAlarmOverlayAnimated:YES];
}

- (void)handleAlarmBulletinAdded:(id)bulletin observer:(id)observer {
    if (!bulletin || !LM18IsDeviceLocked()) return;
    self.activeAlarmBulletin = bulletin;
    if (observer) self.activeAlarmObserver = observer;
    self.activeAlarmBulletinID = LM18BulletinUniqueID(bulletin);
    [self presentAlarmOverlay];
}

- (void)handleAlarmBulletinRemoved:(id)bulletin {
    if (!self.alarmActive || !bulletin) return;
    NSString *bid = LM18BulletinUniqueID(bulletin);
    BOOL match = (bulletin == self.activeAlarmBulletin) ||
                 (bid.length > 0 && self.activeAlarmBulletinID.length > 0 && [bid isEqualToString:self.activeAlarmBulletinID]);
    if (match) {
        [self dismissAlarmOverlayAnimated:YES];
    }
}

- (void)handleAlarmAlertItemActivated:(id)item {
    if (!item || !LM18IsDeviceLocked()) return;
    self.activeAlarmAlertItem = item;
    id bul = LM18BulletinFromAlertItem(item);
    if (bul) {
        self.activeAlarmBulletin = bul;
        self.activeAlarmBulletinID = LM18BulletinUniqueID(bul);
    }
    [self hideStockAlertSheetForItem:item];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60000000LL), dispatch_get_main_queue(), ^{
        if (self.alarmActive && self.activeAlarmAlertItem == item) {
            [self hideStockAlertSheetForItem:item];
            [self inspectAlarmCapabilitiesAndTitle];
        }
    });
    [self presentAlarmOverlay];
}

- (void)handleAlarmAlertItemDeactivated:(id)item {
    if (!self.alarmActive) return;
    if (!item || item == self.activeAlarmAlertItem) {
        [self dismissAlarmOverlayAnimated:YES];
    }
}

#pragma mark - LM18NowPlayingCardDelegate

- (void)cardDidTapArtwork:(LM18NowPlayingCardView *)card {
    [self setExpanded:!self.isExpanded animated:YES];
}

- (void)cardDidTapPrev:(LM18NowPlayingCardView *)card {
    SBMediaController *mc = [self mediaController];
    if (![self hasActiveMediaSessionForController:mc]) return;
    self.trackChangeGraceUntil = CFAbsoluteTimeGetCurrent() + 1.5;
    if (mc && [mc respondsToSelector:@selector(changeTrack:)]) {
        [mc changeTrack:-1];
    } else {
        [[MPMusicPlayerController iPodMusicPlayer] skipToPreviousItem];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlayingAnimated:NO];
    });
}

- (void)cardDidTapPlayPause:(LM18NowPlayingCardView *)card {
    SBMediaController *mc = [self mediaController];
    if (![self hasActiveMediaSessionForController:mc]) return;
    self.trackChangeGraceUntil = CFAbsoluteTimeGetCurrent() + 1.0;
    if (mc && [mc respondsToSelector:@selector(togglePlayPause)]) {
        [mc togglePlayPause];
    } else {
        MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
        if (ipod.playbackState == MPMusicPlaybackStatePlaying) {
            [ipod pause];
        } else {
            [ipod play];
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlayingAnimated:NO];
    });
}

- (void)cardDidTapNext:(LM18NowPlayingCardView *)card {
    SBMediaController *mc = [self mediaController];
    if (![self hasActiveMediaSessionForController:mc]) return;
    self.trackChangeGraceUntil = CFAbsoluteTimeGetCurrent() + 1.5;
    if (mc && [mc respondsToSelector:@selector(changeTrack:)]) {
        [mc changeTrack:1];
    } else {
        [[MPMusicPlayerController iPodMusicPlayer] skipToNextItem];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlayingAnimated:NO];
    });
}

- (void)card:(LM18NowPlayingCardView *)card didSeekToFraction:(float)fraction {
    [self seekToFraction:fraction duration:card.trackDuration];
}

- (void)seekToFraction:(float)fraction duration:(double)dur {
    if (dur <= 0.5) return;
    double target = MAX(0.0, MIN(dur - 0.25, (double)fraction * dur));

    SBMediaController *mc = [self mediaController];
    if ([self isUsingIPodMusicPlayer:mc]) {
        MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
        if (ipod) ipod.currentPlaybackTime = target;
    } else {
        LM18TryMediaRemoteSetElapsedTime(target);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 550000000LL), dispatch_get_main_queue(), ^{
        [self refreshNowPlayingAnimated:NO];
    });
}

- (float)cardCurrentSystemVolume:(LM18NowPlayingCardView *)card {
    SBMediaController *mc = [self mediaController];
    if (mc && [mc respondsToSelector:@selector(volume)]) return [mc volume];
    return [MPMusicPlayerController iPodMusicPlayer].volume;
}

- (void)setSystemVolume:(float)volume suppressHUD:(BOOL)suppressHUD {
    float v = MAX(0.0f, MIN(1.0f, volume));
    SBMediaController *mc = [self mediaController];
    if (mc && [mc respondsToSelector:@selector(setVolume:)]) {
        if (suppressHUD && [mc respondsToSelector:@selector(suppressHUD)] && [mc respondsToSelector:@selector(setSuppressHUD:)]) {
            BOOL previous = [mc suppressHUD];
            [mc setSuppressHUD:YES];
            @try {
                [mc setVolume:v];
            } @finally {
                [mc setSuppressHUD:previous];
            }
        } else {
            [mc setVolume:v];
        }
    } else {
        [MPMusicPlayerController iPodMusicPlayer].volume = v;
    }
}

- (void)card:(LM18NowPlayingCardView *)card didChangeVolume:(float)volume {
    [self setSystemVolume:volume suppressHUD:NO];
}

- (void)setControlCenterVolume:(float)volume {
    [self setSystemVolume:volume suppressHUD:YES];
}

@end

// ============================================================================
// SpringBoard Hooks
// ============================================================================
static int LM18ReadRawBatteryPercentage(BOOL *outCharging, id fallbackItem) {
    int pct = -1;
    BOOL charging = NO;
    Class uiCls = NSClassFromString(@"SBUIController");
    if (uiCls && [uiCls respondsToSelector:@selector(sharedInstance)]) {
        SBUIController *uic = [uiCls sharedInstance];
        if (uic) {
            if ([uic respondsToSelector:@selector(batteryCapacityAsPercentage)]) {
                int p = [uic batteryCapacityAsPercentage];
                if (p >= 0 && p <= 100) pct = p;
            }
            if (pct < 0 && [uic respondsToSelector:@selector(curvedBatteryCapacityAsPercentage)]) {
                int p = [uic curvedBatteryCapacityAsPercentage];
                if (p >= 0 && p <= 100) pct = p;
            }
            if ([uic respondsToSelector:@selector(isBatteryCharging)]) {
                charging = [uic isBatteryCharging];
            } else if ([uic respondsToSelector:@selector(isOnAC)]) {
                charging = [uic isOnAC];
            }
        }
    }
    if (fallbackItem) {
        @try {
            if (pct < 0) {
                id capObj = [fallbackItem valueForKey:@"_capacity"];
                if ([capObj isKindOfClass:[NSNumber class]]) {
                    int c = [(NSNumber *)capObj intValue];
                    if (c >= 0 && c <= 100) pct = c;
                }
            }
            if (!charging) {
                id stObj = [fallbackItem valueForKey:@"_state"];
                if ([stObj isKindOfClass:[NSNumber class]]) {
                    int st = [(NSNumber *)stObj intValue];
                    if (st == 1 || st == 2) charging = YES;
                }
            }
        } @catch (NSException *e) {
        }
    }
    if (pct < 0) {
        UIDevice *dev = [UIDevice currentDevice];
        dev.batteryMonitoringEnabled = YES;
        float lvl = dev.batteryLevel;
        pct = (lvl >= 0.0f) ? (int)lroundf(lvl * 100.0f) : 100;
        if (!charging) {
            charging = (dev.batteryState == UIDeviceBatteryStateCharging || dev.batteryState == UIDeviceBatteryStateFull);
        }
    }
    if (outCharging) *outCharging = charging;
    return MAX(0, MIN(100, pct));
}

static UIImage *LM18StatusBarBatteryImage(int pct, BOOL charging) {
    static int gLastPct = -1;
    static BOOL gLastCharging = NO;
    static UIImage *gCachedBatteryImg = nil;

    pct = MAX(0, MIN(100, pct));
    if (gCachedBatteryImg && gLastPct == pct && gLastCharging == charging) {
        return gCachedBatteryImg;
    }

    // Pure iOS 18 rounded battery icon (no digits inside; % stays on the left!)
    CGSize sz = CGSizeMake(27.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    CGRect bodyRect = CGRectMake(0.5f, 4.25f, 23.0f, 11.5f);
    UIBezierPath *bodyPath = [UIBezierPath bezierPathWithRoundedRect:bodyRect cornerRadius:3.2f];

    // Subtle dark backing for legibility over light wallpapers
    [[UIColor colorWithWhite:0.0f alpha:0.20f] setFill];
    [bodyPath fill];

    // Crisp iOS 18 translucent rounded outline
    [[UIColor colorWithWhite:1.0f alpha:0.48f] setStroke];
    bodyPath.lineWidth = 1.0f;
    [bodyPath stroke];

    // Right rounded battery terminal nub
    CGRect nubRect = CGRectMake(24.5f, 8.0f, 1.5f, 4.0f);
    UIBezierPath *nubPath = [UIBezierPath bezierPathWithRoundedRect:nubRect
                                                  byRoundingCorners:(UIRectCornerTopRight | UIRectCornerBottomRight)
                                                        cornerRadii:CGSizeMake(1.0f, 1.0f)];
    [[UIColor colorWithWhite:1.0f alpha:0.50f] setFill];
    [nubPath fill];

    // Inner dynamic fill bar (inset 2pt inside outline)
    CGRect innerTrack = CGRectInset(bodyRect, 2.0f, 2.0f);
    CGFloat frac = (CGFloat)pct / 100.0f;
    CGFloat fillW = MAX(2.0f, innerTrack.size.width * frac);
    CGRect fillRect = CGRectMake(innerTrack.origin.x, innerTrack.origin.y, fillW, innerTrack.size.height);
    UIBezierPath *fillPath = [UIBezierPath bezierPathWithRoundedRect:fillRect cornerRadius:1.6f];

    if (charging) {
        [[UIColor colorWithRed:0.20f green:0.84f blue:0.32f alpha:1.0f] setFill];
    } else if (pct <= 20) {
        [[UIColor colorWithRed:1.0f green:0.23f blue:0.19f alpha:1.0f] setFill];
    } else {
        [[UIColor whiteColor] setFill];
    }
    [fillPath fill];

    // Centered crisp white lightning bolt when charging
    if (charging) {
        CGFloat boltW = 5.6f;
        CGFloat boltH = 9.4f;
        CGFloat bx = bodyRect.origin.x + (bodyRect.size.width - boltW) * 0.5f;
        CGFloat by = bodyRect.origin.y + (bodyRect.size.height - boltH) * 0.5f;
        UIBezierPath *bolt = [UIBezierPath bezierPath];
        [bolt moveToPoint:CGPointMake(bx + boltW * 0.64f, by)];
        [bolt addLineToPoint:CGPointMake(bx, by + boltH * 0.56f)];
        [bolt addLineToPoint:CGPointMake(bx + boltW * 0.46f, by + boltH * 0.56f)];
        [bolt addLineToPoint:CGPointMake(bx + boltW * 0.34f, by + boltH)];
        [bolt addLineToPoint:CGPointMake(bx + boltW, by + boltH * 0.42f)];
        [bolt addLineToPoint:CGPointMake(bx + boltW * 0.54f, by + boltH * 0.42f)];
        [bolt closePath];

        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0.0f, 0.5f), 1.0f, [UIColor colorWithWhite:0.0f alpha:0.45f].CGColor);
        [[UIColor whiteColor] setFill];
        [bolt fill];
        CGContextRestoreGState(ctx);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    gLastPct = pct;
    gLastCharging = charging;
    gCachedBatteryImg = img;
    return img;
}

static int gLM18StatusBarLastPct = -1;
static BOOL gLM18StatusBarLastChg = NO;

%group LM18SpringBoardHooks

%hook SBHUDController

- (void)presentHUDView:(id)view {
    if (!LM18ShouldSuppressControlCenterVolumeHUD(view)) %orig;
}

- (void)presentHUDView:(id)view autoDismissWithDelay:(NSTimeInterval)delay {
    if (!LM18ShouldSuppressControlCenterVolumeHUD(view)) %orig;
}

%end

%hook UIStatusBarBackgroundView

- (void)didMoveToSuperview {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
    self.backgroundColor = [UIColor clearColor];
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
    self.backgroundColor = [UIColor clearColor];
}

- (void)setAlpha:(CGFloat)alpha {
    %orig(0.0f);
}

- (void)setHidden:(BOOL)hidden {
    %orig(YES);
}

- (void)updateClock {
    %orig;
    [[LM18LockController sharedController] syncClockAndWidgetsNow];
}

- (void)update {
    %orig;
    [[LM18LockController sharedController] syncClockAndWidgetsNow];
}

%end

%hook UIStatusBarBatteryItemView

- (BOOL)updateForNewData:(id)data actions:(int)actions {
    BOOL origChanged = %orig;
    BOOL chg = NO;
    int pct = LM18ReadRawBatteryPercentage(&chg, self);
    if (pct != gLM18StatusBarLastPct || chg != gLM18StatusBarLastChg) {
        gLM18StatusBarLastPct = pct;
        gLM18StatusBarLastChg = chg;
        return YES;
    }
    return origChanged;
}

- (id)contentsImageForStyle:(int)style {
    id origImg = %orig;
    if (origImg && ![origImg isKindOfClass:[UIImage class]]) {
        return origImg;
    }
    BOOL chg = NO;
    int pct = LM18ReadRawBatteryPercentage(&chg, self);
    gLM18StatusBarLastPct = pct;
    gLM18StatusBarLastChg = chg;
    UIImage *pill = LM18StatusBarBatteryImage(pct, chg);
    return pill ? pill : origImg;
}

- (BOOL)_needsAccessoryImage {
    return NO;
}

- (CGFloat)extraRightPadding {
    return 2.0f;
}

%end

%hook UIStatusBarTimeItemView

- (void)didMoveToWindow {
    %orig;
    if ([self.window isKindOfClass:[LM18NotificationCenterWindow class]]) self.hidden = YES;
}

- (void)setHidden:(BOOL)hidden {
    BOOL inNotificationCenter = [self.window isKindOfClass:[LM18NotificationCenterWindow class]];
    %orig(hidden || inNotificationCenter);
}

%end

%hook SBAwayDateView

- (void)didMoveToSuperview {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
    self.userInteractionEnabled = NO;
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
    self.userInteractionEnabled = NO;
}

- (void)setAlpha:(CGFloat)alpha {
    %orig(0.0f);
}

- (void)setHidden:(BOOL)hidden {
    %orig(YES);
}

- (void)updateClock {
    %orig;
    [[LM18LockController sharedController] syncClockAndWidgetsNow];
}

- (void)update {
    %orig;
    [[LM18LockController sharedController] syncClockAndWidgetsNow];
}

%end

%hook SBNowPlayingArtView

- (void)setAlbumArtImage:(UIImage *)image maxSize:(CGSize)maxSize {
    self.hidden = YES;
    self.alpha = 0.0f;
    if (image && [image isKindOfClass:[UIImage class]]) {
        gLM18CapturedStockArtwork = image;
        SBMediaController *mc = [NSClassFromString(@"SBMediaController") respondsToSelector:@selector(sharedInstance)]
            ? [NSClassFromString(@"SBMediaController") sharedInstance] : nil;
        NSString *t = (mc && [mc respondsToSelector:@selector(nowPlayingTitle)]) ? [mc nowPlayingTitle] : nil;
        NSString *a = (mc && [mc respondsToSelector:@selector(nowPlayingArtist)]) ? [mc nowPlayingArtist] : nil;
        gLM18CapturedArtworkTrackSig = (t.length > 0 || a.length > 0)
            ? [NSString stringWithFormat:@"%@|%@", t ? t : @"", a ? a : @""]
            : nil;
        [[LM18LockController sharedController] refreshNowPlayingAnimated:NO];
    } else if (!image) {
        gLM18CapturedStockArtwork = nil;
        gLM18CapturedArtworkTrackSig = nil;
    }
}

- (void)didMoveToSuperview {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
}

%end

%hook SBAwayChargingView

- (void)addChargingView {
    self.hidden = YES;
    self.alpha = 0.0f;
}

- (void)didMoveToSuperview {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
}

%end

%hook SBBatteryChargingView

- (void)didMoveToSuperview {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
}

%end

static void LM18RunOnMainSyncOrAsync(void (^block)(void)) {
    if (!block) return;
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

static BOOL LM18CancelNotificationCenterSwipe(void) {
    LM18NotificationSwipeRoute route = gLM18NotificationSwipeRoute;
    gLM18NotificationSwipeRoute = LM18NotificationSwipeStock;
    if (route == LM18NotificationSwipeReveal) {
        LM18LockController *controller = [LM18LockController sharedController];
        if (controller.notificationCenterOpening) {
            [controller closeNotificationCenterAnimated:YES];
        } else {
            [controller scheduleNotificationCenterPreparation];
        }
    } else if (route == LM18NotificationSwipeControlCenter) {
        [[[LM18LockController sharedController] controlCenter] cancelReveal];
    } else if (route == LM18NotificationSwipeControlCenterDismiss) {
        [[[LM18LockController sharedController] controlCenter] cancelExternalDismiss];
    }
    return route != LM18NotificationSwipeStock;
}

%hook SBUIController

- (BOOL)shouldShowNotificationCenterTabControlOnFirstSwipe {
    if (LM18CanShowNotificationCenter()) return NO;
    return %orig;
}

- (void)_showNotificationsGestureBeganWithLocation:(CGPoint)location {
    gLM18NotificationSwipeRoute = LM18NotificationSwipeStock;
    LM18LockController *controller = [LM18LockController sharedController];

    UIInterfaceOrientation ori = LM18CurrentOrientation();
    BOOL landscape = LM18IsLandscapeOrientation(ori);
    CGFloat width = LM18OrientedScreenSize(ori).width;
    if (location.x < 0.0f || !LM18CanShowNotificationCenter()) {
        [controller closeNotificationCenterAnimated:NO];
        [controller.controlCenter closeAnimated:NO];
        %orig;
        return;
    }

    BOOL wantsControls = NO;
    if (!LM18UseBottomEdgeControlCenter()) {
        if (landscape && (CACurrentMediaTime() - gLM18AppTopEdgeTime) < 0.75 && gLM18AppTopEdgeSide != 0) {
            wantsControls = (gLM18AppTopEdgeSide > 0);
            gLM18AppTopEdgeSide = 0;
        } else if (landscape) {
            wantsControls = (location.x >= width * 0.50f);
        } else {
            wantsControls = (location.x >= width * (2.0f / 3.0f));
        }
    }

    BOOL controlsVisible = [controller.controlCenter isVisible];
    if (controlsVisible) {
        if (LM18UseBottomEdgeControlCenter()) {
            gLM18NotificationSwipeRoute = LM18NotificationSwipeControlCenterDismiss;
            gLM18NotificationCenterStartY = location.y;
            [controller.controlCenter beginExternalDismiss];
        } else {
            gLM18NotificationSwipeRoute = LM18NotificationSwipeIgnore;
        }
        return;
    }
    if (!wantsControls && controller.notificationCenterWindow) {
        gLM18NotificationSwipeRoute = LM18NotificationSwipeIgnore;
        return;
    }

    SBBulletinListController *stock = wantsControls ? gLM18NCController : LM18SystemBulletinList();
    BOOL canCheckStock = [stock respondsToSelector:@selector(listViewIsActive)];
    if ((!wantsControls && !canCheckStock) || (canCheckStock && [stock listViewIsActive])) {
        %orig;
        return;
    }

    BOOL hasTab = [self respondsToSelector:@selector(isShowingNotificationCenterTabControl)]
        && [self isShowingNotificationCenterTabControl];
    if (hasTab && [self respondsToSelector:@selector(_hideNotificationCenterTabControl)]) {
        [self _hideNotificationCenterTabControl];
    }

    if (wantsControls) {
        [[LM18FloatingBannerController sharedBanner] dismissAnimated:NO];
        [controller closeNotificationCenterAnimated:NO];
        gLM18NotificationSwipeRoute = LM18NotificationSwipeControlCenter;
        [controller.controlCenter prepareReveal];
    } else {
        [[LM18FloatingBannerController sharedBanner] dismissAnimated:NO];
        [controller.controlCenter closeAnimated:NO];
        gLM18NotificationSwipeRoute = LM18NotificationSwipeReveal;
    }
    gLM18NotificationCenterStartY = location.y;
}

- (void)_showNotificationsGestureChangedWithLocation:(CGPoint)location velocity:(CGPoint)velocity {
    if (gLM18NotificationSwipeRoute == LM18NotificationSwipeStock) {
        %orig;
    } else if (gLM18NotificationSwipeRoute == LM18NotificationSwipeReveal) {
        CGFloat distance = location.y - gLM18NotificationCenterStartY;
        [[LM18LockController sharedController] trackNotificationCenterRevealAtDistance:distance];
    } else if (gLM18NotificationSwipeRoute == LM18NotificationSwipeControlCenter) {
        CGFloat distance = location.y - gLM18NotificationCenterStartY;
        [[[LM18LockController sharedController] controlCenter] trackRevealAtDistance:distance];
    } else if (gLM18NotificationSwipeRoute == LM18NotificationSwipeControlCenterDismiss) {
        CGFloat distance = location.y - gLM18NotificationCenterStartY;
        [[[LM18LockController sharedController] controlCenter] trackExternalDismissAtDistance:distance];
    }
}

- (void)_showNotificationsGestureEndedWithLocation:(CGPoint)location velocity:(CGPoint)velocity {
    LM18NotificationSwipeRoute route = gLM18NotificationSwipeRoute;
    gLM18NotificationSwipeRoute = LM18NotificationSwipeStock;
    if (route == LM18NotificationSwipeStock) {
        %orig;
    } else if (route == LM18NotificationSwipeReveal) {
        CGFloat distance = location.y - gLM18NotificationCenterStartY;
        [[LM18LockController sharedController] finishNotificationCenterRevealAtDistance:distance velocity:velocity.y];
    } else if (route == LM18NotificationSwipeControlCenter) {
        CGFloat distance = location.y - gLM18NotificationCenterStartY;
        [[[LM18LockController sharedController] controlCenter] finishRevealAtDistance:distance velocity:velocity.y];
    } else if (route == LM18NotificationSwipeControlCenterDismiss) {
        CGFloat distance = location.y - gLM18NotificationCenterStartY;
        [[[LM18LockController sharedController] controlCenter] finishExternalDismissAtDistance:distance velocity:velocity.y];
    }
}

- (void)_showNotificationsGestureCancelled {
    if (!LM18CancelNotificationCenterSwipe()) %orig;
}

- (void)_showNotificationsGestureFailed {
    if (!LM18CancelNotificationCenterSwipe()) %orig;
}

- (BOOL)clickedMenuButton {
    LM18LockController *controller = [LM18LockController sharedController];
    if ([controller.controlCenter isVisible]) {
        [controller.controlCenter closeAnimated:YES];
        return YES;
    }
    if (controller.notificationCenterWindow) {
        [controller closeNotificationCenterAnimated:YES];
        return YES;
    }
    return %orig;
}

- (void)activeInterfaceOrientationWillChangeToOrientation:(int)orientation {
    LM18LockController *controller = [LM18LockController sharedController];
    [[LM18FloatingBannerController sharedBanner] dismissAnimated:NO];
    [controller closeNotificationCenterAnimated:NO];
    [controller.controlCenter closeAnimated:NO];
    [controller.controlCenter discardPreparedInterface];
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [controller.controlCenter updateBottomEdgeGrabber];
    });
}

%end

%hook SBAwayBulletinListView

- (void)didMoveToSuperview {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
    self.userInteractionEnabled = NO;
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0f;
    self.userInteractionEnabled = NO;
}

- (void)setHidden:(BOOL)hidden {
    %orig(YES);
}

- (void)setAlpha:(CGFloat)alpha {
    %orig(0.0f);
}

%end

%hook SBAwayBulletinListController

- (id)init {
    id r = %orig;
    if (r) gLM18BulletinListController = r;
    return r;
}

- (id)unlockActionContext {
    if (!gLM18OpeningNotification) return nil;
    return %orig;
}

- (void)observer:(id)observer addBulletin:(id)bulletin forFeed:(unsigned)feed {
    gLM18BulletinListController = self;
    %orig;
    if (bulletin) {
        LM18RunOnMainSyncOrAsync(^{
            if (LM18IsClockAlarmBulletin(bulletin) && LM18IsDeviceLocked()) {
                [[LM18LockController sharedController] handleAlarmBulletinAdded:bulletin observer:observer];
                return;
            }
            BOOL inserted = LM18UpsertUnreadBulletin(bulletin, YES);
            [[LM18LockController sharedController] handleNotificationsDataChanged:inserted];
        });
    }
}

- (void)observer:(id)observer removeBulletin:(id)bulletin {
    gLM18BulletinListController = self;
    %orig;
    if (bulletin) {
        LM18RunOnMainSyncOrAsync(^{
            [[LM18LockController sharedController] handleAlarmBulletinRemoved:bulletin];
            if (LM18RemoveUnreadBulletinObj(bulletin)) {
                [[LM18LockController sharedController] handleNotificationsDataChanged:NO];
            }
        });
    }
}

- (void)observer:(id)observer modifyBulletin:(id)bulletin {
    gLM18BulletinListController = self;
    %orig;
    if (bulletin) {
        LM18RunOnMainSyncOrAsync(^{
            if (LM18IsClockAlarmBulletin(bulletin) && LM18IsDeviceLocked()) {
                [[LM18LockController sharedController] handleAlarmBulletinAdded:bulletin observer:observer];
                return;
            }
            LM18UpsertUnreadBulletin(bulletin, YES);
            [[LM18LockController sharedController] handleNotificationsDataChanged:NO];
        });
    }
}

%end

@interface SBBulletinSoundController : NSObject
+ (id)sharedInstanceIfExists;
- (BOOL)playSoundForBulletin:(id)bulletin;
- (BOOL)_shouldHonorPlaySoundRequestForBulletin:(id)bulletin;
- (BOOL)quietModeEnabled;
@end

@interface LM18BulletinSoundHelper : NSObject
- (id)sound;
@end

@interface LM18UISoundStub : NSObject
- (int)soundType;
- (unsigned long)systemSoundID;
- (void)setSystemSoundID:(unsigned int)sid;
@end

@interface LM18TelephonyCallStub : NSObject
+ (id)sharedTelephonyManager;
- (BOOL)inCall;
@end

static BOOL LM18IsInActivePhoneCall(void) {
    Class telCls = NSClassFromString(@"SBTelephonyManager");
    if (telCls && [telCls respondsToSelector:@selector(sharedTelephonyManager)]) {
        id tel = [(id)telCls sharedTelephonyManager];
        if (tel && [tel respondsToSelector:@selector(inCall)] && [(LM18TelephonyCallStub *)tel inCall]) {
            return YES;
        }
    }
    return NO;
}

static BOOL LM18IsNotificationSystemSoundID(UInt32 sid) {
    return (sid == 1000 || sid == 1003 || (sid >= 1007 && sid <= 1036) || (sid >= 1307 && sid <= 1336));
}

%hook SBBulletinSoundController

- (BOOL)playSoundForBulletin:(id)bulletin {
    if (!LM18ShouldForceReboundSound() || !bulletin) return %orig;
    if (LM18IsClockAlarmBulletin(bulletin)) return %orig;

    NSString *sec = LM18BulletinSectionID(bulletin);
    if (sec.length > 0 &&
        ([sec isEqualToString:@"com.apple.mobilephone"] ||
         [sec isEqualToString:@"com.apple.facetime"] ||
         [sec isEqualToString:@"com.apple.mobiletimer"] ||
         [sec isEqualToString:@"com.apple.InCallService"])) {
        return %orig;
    }

    if ([bulletin respondsToSelector:@selector(sound)]) {
        if (![(LM18BulletinSoundHelper *)bulletin sound]) return %orig;
    }

    if ([self respondsToSelector:@selector(_shouldHonorPlaySoundRequestForBulletin:)]
        && ![self _shouldHonorPlaySoundRequestForBulletin:bulletin]) {
        return %orig;
    }

    if ([self respondsToSelector:@selector(quietModeEnabled)] && [self quietModeEnabled]) {
        return %orig;
    }

    if (LM18IsInActivePhoneCall()) return %orig;

    LM18PlayReboundAlertSound(NO);
    return YES;
}

%end

@interface SBSoundController : NSObject
@end

%hook SBSoundController

- (BOOL)playSound:(id)sound completion:(id)completion {
    if (LM18ShouldForceReboundSound() && sound && !LM18IsInActivePhoneCall()) {
        if ([sound respondsToSelector:@selector(soundType)] && [sound respondsToSelector:@selector(systemSoundID)]) {
            int st = [(LM18UISoundStub *)sound soundType];
            UInt32 sid = (UInt32)[(LM18UISoundStub *)sound systemSoundID];
            if (st == 0 && LM18IsNotificationSystemSoundID(sid)) {
                if (sid != 1007 && [sound respondsToSelector:@selector(setSystemSoundID:)]) {
                    [(LM18UISoundStub *)sound setSystemSoundID:1007];
                }
                return %orig;
            }
        }
    }
    return %orig;
}

- (BOOL)playSound:(id)sound {
    if (LM18ShouldForceReboundSound() && sound && !LM18IsInActivePhoneCall()) {
        if ([sound respondsToSelector:@selector(soundType)] && [sound respondsToSelector:@selector(systemSoundID)]) {
            int st = [(LM18UISoundStub *)sound soundType];
            UInt32 sid = (UInt32)[(LM18UISoundStub *)sound systemSoundID];
            if (st == 0 && LM18IsNotificationSystemSoundID(sid)) {
                if (sid != 1007 && [sound respondsToSelector:@selector(setSystemSoundID:)]) {
                    [(LM18UISoundStub *)sound setSystemSoundID:1007];
                }
                return %orig;
            }
        }
    }
    return %orig;
}

%end

@interface SBAlertItem : NSObject
@end

%hook SBAlertItem

- (void)playPresentationSound {
    if (LM18ShouldForceReboundSound() && !LM18IsClockAlarmAlertItem(self) && !LM18IsInActivePhoneCall()) {
        id bul = LM18BulletinFromAlertItem(self);
        NSString *cls = NSStringFromClass([self class]);
        BOOL isNotifAlert = (bul != nil) || (cls && (
            [cls rangeOfString:@"Bulletin" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"Notification" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"SMS" options:NSCaseInsensitiveSearch].location != NSNotFound));
        if (isNotifAlert) {
            NSString *sec = bul ? LM18BulletinSectionID(bul) : nil;
            if (!(sec.length > 0 && ([sec isEqualToString:@"com.apple.mobilephone"] ||
                                     [sec isEqualToString:@"com.apple.facetime"] ||
                                     [sec isEqualToString:@"com.apple.mobiletimer"]))) {
                LM18PlayReboundAlertSound(NO);
                return;
            }
        }
    }
    %orig;
}

%end

// ============================================================================
// iOS 18 Floating Notification Banner (Portrait & Landscape, Everywhere)
// ============================================================================
@interface LM18BannerWindow : UIWindow
@property (nonatomic, weak) UIView *hitTargetView;
@end

@implementation LM18BannerWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha <= 0.01f || !self.hitTargetView || self.hitTargetView.hidden) {
        return nil;
    }
    CGPoint localPt = [self convertPoint:point toView:self.hitTargetView];
    if (CGRectContainsPoint(self.hitTargetView.bounds, localPt)) {
        return [super hitTest:point withEvent:event];
    }
    return nil;
}

@end

@interface LM18FloatingBannerController () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) LM18BannerWindow *bannerWindow;
@property (nonatomic, strong) UIView *rotContainer;
@property (nonatomic, strong) UIView *bannerWrap;
@property (nonatomic, strong) UIView *bannerCard;
@property (nonatomic, strong) CAGradientLayer *sheenLayer;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UILabel *bodyLabel;
@property (nonatomic, strong) NSTimer *dismissTimer;
@property (nonatomic, strong) id currentBulletin;
@property (nonatomic, copy) NSString *currentSectionID;
@property (nonatomic, copy) NSString *lastShownKey;
@property (nonatomic, assign) CFTimeInterval lastShownTime;
@property (nonatomic, assign) UIInterfaceOrientation activeOrientation;
@property (nonatomic, assign) BOOL bannerVisible;
@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) NSUInteger bannerToken;
@end

@implementation LM18FloatingBannerController

+ (LM18FloatingBannerController *)sharedBanner {
    static LM18FloatingBannerController *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[LM18FloatingBannerController alloc] init];
    });
    return shared;
}

- (void)invalidateDismissTimer {
    if (self.dismissTimer) {
        [self.dismissTimer invalidate];
        self.dismissTimer = nil;
    }
}

- (void)scheduleDismissAfter:(NSTimeInterval)delay {
    [self invalidateDismissTimer];
    self.dismissTimer = [NSTimer scheduledTimerWithTimeInterval:delay
                                                         target:self
                                                       selector:@selector(onAutoDismissTimer)
                                                       userInfo:nil
                                                        repeats:NO];
}

- (void)onAutoDismissTimer {
    [self invalidateDismissTimer];
    if (!self.dragging && self.bannerVisible) {
        [self dismissAnimated:YES];
    }
}

- (void)buildBannerWindowIfNeeded {
    if (self.bannerWindow) return;

    CGRect screenBounds = [UIScreen mainScreen].bounds;
    LM18BannerWindow *win = [[LM18BannerWindow alloc] initWithFrame:screenBounds];
    win.windowLevel = UIWindowLevelStatusBar + 85.0f;
    win.backgroundColor = [UIColor clearColor];
    win.opaque = NO;
    win.hidden = YES;

    UIView *rot = [[UIView alloc] initWithFrame:screenBounds];
    rot.backgroundColor = [UIColor clearColor];
    [win addSubview:rot];

    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(8.0f, 22.0f, 304.0f, 62.0f)];
    wrap.backgroundColor = [UIColor clearColor];
    wrap.layer.shadowColor = [UIColor blackColor].CGColor;
    wrap.layer.shadowOpacity = 0.44f;
    wrap.layer.shadowRadius = 12.0f;
    wrap.layer.shadowOffset = CGSizeMake(0.0f, 5.0f);
    [rot addSubview:wrap];

    UIView *card = [[UIView alloc] initWithFrame:wrap.bounds];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    card.backgroundColor = [UIColor colorWithRed:0.11f green:0.11f blue:0.13f alpha:0.84f];
    card.layer.cornerRadius = 20.0f;
    card.layer.borderWidth = 0.5f;
    card.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.22f].CGColor;
    card.clipsToBounds = YES;
    [wrap addSubview:card];

    CAGradientLayer *sheen = [CAGradientLayer layer];
    sheen.frame = card.bounds;
    sheen.colors = [NSArray arrayWithObjects:
        (id)[UIColor colorWithWhite:1.0f alpha:0.15f].CGColor,
        (id)[UIColor colorWithWhite:1.0f alpha:0.03f].CGColor,
        (id)[UIColor colorWithWhite:0.0f alpha:0.08f].CGColor,
        nil];
    sheen.locations = [NSArray arrayWithObjects:
        [NSNumber numberWithFloat:0.0f],
        [NSNumber numberWithFloat:0.45f],
        [NSNumber numberWithFloat:1.0f],
        nil];
    [card.layer addSublayer:sheen];

    UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(12.0f, 12.0f, 38.0f, 38.0f)];
    icon.contentMode = UIViewContentModeScaleAspectFill;
    icon.layer.cornerRadius = 9.0f;
    icon.clipsToBounds = YES;
    icon.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.12f];
    [card addSubview:icon];

    UILabel *timeLbl = [[UILabel alloc] initWithFrame:CGRectMake(236.0f, 12.0f, 54.0f, 16.0f)];
    timeLbl.backgroundColor = [UIColor clearColor];
    timeLbl.textColor = [UIColor colorWithWhite:1.0f alpha:0.62f];
    timeLbl.font = [UIFont fontWithName:@"HelveticaNeue" size:11.5f];
    if (!timeLbl.font) timeLbl.font = [UIFont systemFontOfSize:11.5f];
    timeLbl.textAlignment = NSTextAlignmentRight;
    [card addSubview:timeLbl];

    UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(60.0f, 11.0f, 170.0f, 18.0f)];
    titleLbl.backgroundColor = [UIColor clearColor];
    titleLbl.textColor = [UIColor whiteColor];
    titleLbl.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:13.5f];
    if (!titleLbl.font) titleLbl.font = [UIFont boldSystemFontOfSize:13.5f];
    titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    titleLbl.numberOfLines = 1;
    [card addSubview:titleLbl];

    UILabel *bodyLbl = [[UILabel alloc] initWithFrame:CGRectMake(60.0f, 29.0f, 230.0f, 18.0f)];
    bodyLbl.backgroundColor = [UIColor clearColor];
    bodyLbl.textColor = [UIColor colorWithWhite:1.0f alpha:0.90f];
    bodyLbl.font = [UIFont fontWithName:@"HelveticaNeue" size:13.0f];
    if (!bodyLbl.font) bodyLbl.font = [UIFont systemFontOfSize:13.0f];
    bodyLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    bodyLbl.numberOfLines = 2;
    [card addSubview:bodyLbl];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onBannerTapped:)];
    tap.delegate = self;
    [wrap addGestureRecognizer:tap];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onBannerPan:)];
    pan.maximumNumberOfTouches = 1;
    pan.delegate = self;
    [wrap addGestureRecognizer:pan];

    win.hitTargetView = wrap;

    self.bannerWindow = win;
    self.rotContainer = rot;
    self.bannerWrap = wrap;
    self.bannerCard = card;
    self.sheenLayer = sheen;
    self.iconView = icon;
    self.titleLabel = titleLbl;
    self.timeLabel = timeLbl;
    self.bodyLabel = bodyLbl;
}

- (void)layoutForOrientation:(UIInterfaceOrientation)ori title:(NSString *)title body:(NSString *)body {
    self.activeOrientation = ori;
    CGRect screenBounds = [UIScreen mainScreen].bounds;
    CGSize oriented = LM18OrientedScreenSize(ori);
    CGRect rotBounds = CGRectMake(0.0f, 0.0f, oriented.width, oriented.height);

    self.rotContainer.transform = CGAffineTransformIdentity;
    self.rotContainer.bounds = rotBounds;
    self.rotContainer.center = CGPointMake(screenBounds.size.width * 0.5f, screenBounds.size.height * 0.5f);
    self.rotContainer.transform = CGAffineTransformMakeRotation(LM18RotationAngleForOrientation(ori));

    BOOL landscape = LM18IsLandscapeOrientation(ori);
    CGFloat cardW = landscape ? MIN(344.0f, oriented.width - 32.0f) : MAX(260.0f, oriented.width - 16.0f);
    CGFloat cardX = floorf((oriented.width - cardW) * 0.5f);
    CGFloat cardY = landscape ? 10.0f : 22.0f;

    NSString *nowStr = LM18IsVietnamese() ? @"b\u00e2y gi\u1edd" : @"now";
    self.timeLabel.text = nowStr;
    CGSize timeSz = [nowStr sizeWithFont:self.timeLabel.font constrainedToSize:CGSizeMake(72.0f, 18.0f) lineBreakMode:NSLineBreakByClipping];
    CGFloat timeW = ceilf(timeSz.width) + 2.0f;
    CGFloat rightPad = 14.0f;
    CGFloat textX = 60.0f;
    CGFloat titleW = MAX(80.0f, cardW - textX - rightPad - timeW - 8.0f);
    CGFloat bodyW = MAX(100.0f, cardW - textX - rightPad);

    self.titleLabel.text = title;
    self.bodyLabel.text = body;

    CGFloat bodyH = 0.0f;
    if (body.length > 0) {
        CGSize bsz = [body sizeWithFont:self.bodyLabel.font constrainedToSize:CGSizeMake(bodyW, 36.0f) lineBreakMode:NSLineBreakByTruncatingTail];
        bodyH = MAX(17.0f, MIN(35.0f, ceilf(bsz.height)));
    }

    CGFloat cardH = (bodyH > 22.0f) ? 76.0f : ((bodyH > 0.0f) ? 62.0f : 56.0f);
    CGFloat iconY = floorf((cardH - 38.0f) * 0.5f);

    CGAffineTransform savedTransform = self.bannerWrap.transform;
    self.bannerWrap.transform = CGAffineTransformIdentity;
    self.bannerWrap.frame = CGRectMake(cardX, cardY, cardW, cardH);
    self.bannerCard.frame = self.bannerWrap.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.sheenLayer.frame = self.bannerCard.bounds;
    self.bannerWrap.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bannerWrap.bounds cornerRadius:20.0f].CGPath;
    [CATransaction commit];

    self.iconView.frame = CGRectMake(12.0f, iconY, 38.0f, 38.0f);
    if (bodyH > 0.0f) {
        CGFloat topBlockY = (cardH >= 74.0f) ? 10.0f : 11.0f;
        self.titleLabel.frame = CGRectMake(textX, topBlockY, titleW, 18.0f);
        self.timeLabel.frame = CGRectMake(cardW - rightPad - timeW, topBlockY + 1.0f, timeW, 16.0f);
        self.bodyLabel.frame = CGRectMake(textX, topBlockY + 18.0f, bodyW, bodyH);
        self.bodyLabel.hidden = NO;
    } else {
        CGFloat midY = floorf((cardH - 18.0f) * 0.5f);
        self.titleLabel.frame = CGRectMake(textX, midY, titleW, 18.0f);
        self.timeLabel.frame = CGRectMake(cardW - rightPad - timeW, midY + 1.0f, timeW, 16.0f);
        self.bodyLabel.hidden = YES;
    }
    self.bannerWrap.transform = savedTransform;
}

- (void)showBulletin:(id)bulletin {
    if (!bulletin || !LM18IsSpringBoardUnlocked()) return;
    if (__atomic_load_n(&gLM18NotificationCenterVisible, __ATOMIC_RELAXED)) return;
    LM18LockController *lc = [LM18LockController sharedController];
    if ([lc.controlCenter isVisible]) return;

    NSString *secID = LM18BulletinSectionID(bulletin);
    if (secID.length == 0) return;

    NSString *bKey = LM18BulletinKey(bulletin);
    CFTimeInterval now = CACurrentMediaTime();
    if (bKey.length > 0 && self.lastShownKey && [self.lastShownKey isEqualToString:bKey] && (now - self.lastShownTime) < 2.5) {
        return;
    }
    self.lastShownKey = bKey;
    self.lastShownTime = now;

    // Trigger notification sound cleanly (since intercepting SBBulletinBannerController bypasses its stock sound call)
    BOOL hasSound = ![bulletin respondsToSelector:@selector(sound)] || ([(LM18BulletinSoundHelper *)bulletin sound] != nil);
    if (hasSound && !LM18IsInActivePhoneCall() && !LM18IsClockAlarmBulletin(bulletin)) {
        Class scCls = NSClassFromString(@"SBBulletinSoundController");
        id sc = (scCls && [scCls respondsToSelector:@selector(sharedInstanceIfExists)]) ? [(id)scCls sharedInstanceIfExists] : nil;
        BOOL allowedBySystem = YES;
        if (sc && [sc respondsToSelector:@selector(_shouldHonorPlaySoundRequestForBulletin:)]) {
            allowedBySystem = [(SBBulletinSoundController *)sc _shouldHonorPlaySoundRequestForBulletin:bulletin];
        }
        if (allowedBySystem) {
            if (LM18ShouldForceReboundSound()) {
                LM18PlayReboundAlertSound(NO);
            } else if (sc && [sc respondsToSelector:@selector(playSoundForBulletin:)]) {
                [(SBBulletinSoundController *)sc playSoundForBulletin:bulletin];
            }
        }
    }

    NSString *rawTitle = nil;
    NSString *rawSub = nil;
    NSString *rawMsg = nil;
    @try {
        if ([bulletin respondsToSelector:@selector(title)]) rawTitle = [(LM18BulletinStub *)bulletin title];
        if ([bulletin respondsToSelector:@selector(subtitle)]) rawSub = [(LM18BulletinStub *)bulletin subtitle];
        if ([bulletin respondsToSelector:@selector(message)]) rawMsg = [(LM18BulletinStub *)bulletin message];
    } @catch (NSException *e) {
    }
    NSString *appName = LM18AppDisplayNameForSectionID(secID);
    NSString *headline = (rawTitle.length > 0) ? rawTitle : appName;
    NSString *body = @"";
    if (rawSub.length > 0 && rawMsg.length > 0) {
        body = [NSString stringWithFormat:@"%@: %@", rawSub, rawMsg];
    } else if (rawMsg.length > 0) {
        body = rawMsg;
    } else if (rawSub.length > 0) {
        body = rawSub;
    }

    [self buildBannerWindowIfNeeded];
    self.currentBulletin = bulletin;
    self.currentSectionID = secID;
    self.iconView.image = LM18AppIconForSectionID(secID, headline);

    UIInterfaceOrientation ori = LM18CurrentOrientation();
    BOOL alreadyShowing = (self.bannerVisible && !self.bannerWindow.hidden && self.activeOrientation == ori);

    self.bannerToken += 1;
    self.dragging = NO;
    [self.bannerWrap.layer removeAllAnimations];
    [self layoutForOrientation:ori title:(headline ? headline : @"") body:body];

    if (alreadyShowing) {
        self.bannerWrap.transform = CGAffineTransformMakeScale(1.03f, 1.03f);
        self.bannerWrap.alpha = 1.0f;
        LM18SmoothAnimate(0.24, ^{
            self.bannerWrap.transform = CGAffineTransformIdentity;
        }, nil);
    } else {
        CGFloat offY = -(CGRectGetMaxY(self.bannerWrap.frame) + 22.0f);
        self.bannerWrap.transform = CGAffineTransformMakeTranslation(0.0f, offY);
        self.bannerWrap.alpha = 0.0f;
        self.bannerWindow.hidden = NO;
        self.bannerVisible = YES;
        NSUInteger token = self.bannerToken;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.bannerToken != token || !self.bannerVisible) return;
            [CATransaction begin];
            [CATransaction setAnimationTimingFunction:
                [CAMediaTimingFunction functionWithControlPoints:0.22f :1.00f :0.36f :1.00f]];
            [UIView animateWithDuration:0.38
                                  delay:0.0
                                options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                             animations:^{
                self.bannerWrap.transform = CGAffineTransformIdentity;
                self.bannerWrap.alpha = 1.0f;
            } completion:nil];
            [CATransaction commit];
        });
    }

    [self scheduleDismissAfter:4.5];
}

- (void)showTestBannerPreview {
    if (!LM18IsSpringBoardUnlocked()) return;
    [self buildBannerWindowIfNeeded];
    self.currentBulletin = nil;
    self.currentSectionID = nil;
    self.iconView.image = LM18AppIconForSectionID(@"com.apple.Preferences", @"iOS18Suite");

    UIInterfaceOrientation ori = LM18CurrentOrientation();
    self.bannerToken += 1;
    self.dragging = NO;
    [self.bannerWrap.layer removeAllAnimations];
    NSString *title = @"iOS18Suite";
    NSString *body = LM18IsVietnamese()
        ? @"\u00c2m Rebound & Th\u00f4ng b\u00e1o n\u1ed5i iOS 18 \u0111ang ho\u1ea1t \u0111\u1ed9ng!"
        : @"iOS 18 Rebound sound & floating banner active!";
    [self layoutForOrientation:ori title:title body:body];

    CGFloat offY = -(CGRectGetMaxY(self.bannerWrap.frame) + 22.0f);
    self.bannerWrap.transform = CGAffineTransformMakeTranslation(0.0f, offY);
    self.bannerWrap.alpha = 0.0f;
    self.bannerWindow.hidden = NO;
    self.bannerVisible = YES;
    NSUInteger token = self.bannerToken;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.bannerToken != token || !self.bannerVisible) return;
        [CATransaction begin];
        [CATransaction setAnimationTimingFunction:
            [CAMediaTimingFunction functionWithControlPoints:0.22f :1.00f :0.36f :1.00f]];
        [UIView animateWithDuration:0.38
                              delay:0.0
                            options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                         animations:^{
            self.bannerWrap.transform = CGAffineTransformIdentity;
            self.bannerWrap.alpha = 1.0f;
        } completion:nil];
        [CATransaction commit];
    });
    [self scheduleDismissAfter:4.0];
}

- (void)dismissAnimated:(BOOL)animated {
    [self invalidateDismissTimer];
    self.dragging = NO;
    if (!self.bannerWindow || self.bannerWindow.hidden) {
        self.bannerVisible = NO;
        return;
    }
    self.bannerVisible = NO;
    self.bannerToken += 1;
    NSUInteger token = self.bannerToken;

    if (!animated) {
        [self.bannerWrap.layer removeAllAnimations];
        self.bannerWindow.hidden = YES;
        self.bannerWrap.transform = CGAffineTransformIdentity;
        self.bannerWrap.alpha = 1.0f;
        self.currentBulletin = nil;
        self.currentSectionID = nil;
        return;
    }

    CGFloat offY = -(CGRectGetMaxY(self.bannerWrap.frame) + 24.0f);
    LM18SmoothAnimate(0.26, ^{
        self.bannerWrap.transform = CGAffineTransformMakeTranslation(0.0f, offY);
        self.bannerWrap.alpha = 0.0f;
    }, ^(BOOL finished) {
        if (self.bannerToken != token) return;
        self.bannerWindow.hidden = YES;
        self.bannerWrap.transform = CGAffineTransformIdentity;
        self.bannerWrap.alpha = 1.0f;
        self.currentBulletin = nil;
        self.currentSectionID = nil;
    });
}

- (void)onBannerTapped:(UITapGestureRecognizer *)tap {
    if (!self.bannerVisible) return;
    NSString *secID = [self.currentSectionID copy];
    id bul = self.currentBulletin;
    [self dismissAnimated:YES];

    if (bul) {
        LM18RemoveUnreadBulletinObj(bul);
        LM18ClearBulletinFromSystemObservers(bul, secID);
        [[LM18LockController sharedController] handleNotificationsDataChanged:NO];
    }
    if (secID.length > 0) {
        [[LM18LockController sharedController] launchBundleIdentifier:secID];
    }
}

- (void)onBannerPan:(UIPanGestureRecognizer *)pan {
    if (!self.bannerVisible) return;
    CGPoint tr = [pan translationInView:self.rotContainer];
    CGPoint vel = [pan velocityInView:self.rotContainer];

    if (pan.state == UIGestureRecognizerStateBegan) {
        self.dragging = YES;
        [self invalidateDismissTimer];
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat ty = tr.y;
        if (ty > 0.0f) ty = MIN(14.0f, ty * 0.28f);
        self.bannerWrap.transform = CGAffineTransformMakeTranslation(0.0f, ty);
        if (ty < -8.0f) {
            self.bannerWrap.alpha = MAX(0.35f, 1.0f + ty / 90.0f);
        } else {
            self.bannerWrap.alpha = 1.0f;
        }
    } else if (pan.state == UIGestureRecognizerStateEnded ||
               pan.state == UIGestureRecognizerStateCancelled ||
               pan.state == UIGestureRecognizerStateFailed) {
        self.dragging = NO;
        if (tr.y < -16.0f || vel.y < -220.0f) {
            [self dismissAnimated:YES];
        } else {
            LM18SmoothAnimate(0.26, ^{
                self.bannerWrap.transform = CGAffineTransformIdentity;
                self.bannerWrap.alpha = 1.0f;
            }, nil);
            [self scheduleDismissAfter:3.2];
        }
    }
}

@end

static NSString *LM18FrontMostBundleID(void) {
    UIApplication *app = [UIApplication sharedApplication];
    if ([app respondsToSelector:@selector(_accessibilityFrontMostApplication)]) {
        id front = [app _accessibilityFrontMostApplication];
        if (front && [front respondsToSelector:@selector(displayIdentifier)]) {
            return [(SBApplication *)front displayIdentifier];
        }
    }
    return nil;
}

%hook SBBulletinBannerController

- (void)observer:(id)observer addBulletin:(id)bulletin forFeed:(unsigned)feed {
    if (__atomic_load_n(&gLM18NotificationCenterVisible, __ATOMIC_RELAXED)) return;
    if ([[[LM18LockController sharedController] controlCenter] isVisible]) return;
    if (LM18ShouldUseFloatingBanner() && bulletin && !LM18IsClockAlarmBulletin(bulletin) && LM18IsSpringBoardUnlocked()) {
        if (LM18IsRealUserBulletin(bulletin)) {
            LM18RunOnMainSyncOrAsync(^{
                [[LM18FloatingBannerController sharedBanner] showBulletin:bulletin];
            });
            return;
        }
    }
    %orig;
}

- (void)_queueBulletin:(id)bulletin {
    if (__atomic_load_n(&gLM18NotificationCenterVisible, __ATOMIC_RELAXED)) return;
    if ([[[LM18LockController sharedController] controlCenter] isVisible]) return;
    if (LM18ShouldUseFloatingBanner() && bulletin && !LM18IsClockAlarmBulletin(bulletin) && LM18IsSpringBoardUnlocked()) {
        if (LM18IsRealUserBulletin(bulletin)) {
            LM18RunOnMainSyncOrAsync(^{
                [[LM18FloatingBannerController sharedBanner] showBulletin:bulletin];
            });
            return;
        }
    }
    %orig;
}

%end

%hook SBBulletinListController

- (id)init {
    id r = %orig;
    if (r) gLM18NCController = r;
    return r;
}

- (void)observer:(id)observer addBulletin:(id)bulletin forFeed:(unsigned)feed {
    gLM18NCController = self;
    %orig;
    if (bulletin) {
        LM18RunOnMainSyncOrAsync(^{
            if (LM18IsClockAlarmBulletin(bulletin) && LM18IsDeviceLocked()) {
                [[LM18LockController sharedController] handleAlarmBulletinAdded:bulletin observer:observer];
                return;
            }
            BOOL inserted = LM18UpsertUnreadBulletin(bulletin, YES);
            [[LM18LockController sharedController] handleNotificationsDataChanged:inserted];
            if (inserted && LM18ShouldUseFloatingBanner() && LM18IsSpringBoardUnlocked() && !LM18IsClockAlarmBulletin(bulletin)) {
                NSString *secID = LM18BulletinSectionID(bulletin);
                NSString *frontID = LM18FrontMostBundleID();
                if (!(frontID.length > 0 && secID.length > 0 && [frontID isEqualToString:secID])) {
                    [[LM18FloatingBannerController sharedBanner] showBulletin:bulletin];
                }
            }
        });
    }
}

- (void)observer:(id)observer removeBulletin:(id)bulletin {
    gLM18NCController = self;
    %orig;
    if (bulletin) {
        LM18RunOnMainSyncOrAsync(^{
            [[LM18LockController sharedController] handleAlarmBulletinRemoved:bulletin];
            if (LM18RemoveUnreadBulletinObj(bulletin)) {
                [[LM18LockController sharedController] handleNotificationsDataChanged:NO];
            }
        });
    }
}

- (void)observer:(id)observer modifyBulletin:(id)bulletin {
    gLM18NCController = self;
    %orig;
    if (bulletin) {
        LM18RunOnMainSyncOrAsync(^{
            LM18UpsertUnreadBulletin(bulletin, YES);
            [[LM18LockController sharedController] handleNotificationsDataChanged:NO];
        });
    }
}

%end

%hook SBAlertItemsController

- (void)activateAlertItem:(id)item {
    BOOL isLockAlarm = (LM18IsClockAlarmAlertItem(item) && LM18IsDeviceLocked());
    if (!isLockAlarm) {
        [[LM18LockController sharedController] handleNewNotificationOrAlert];
    }
    %orig;
    if (isLockAlarm) {
        LM18RunOnMainSyncOrAsync(^{
            [[LM18LockController sharedController] handleAlarmAlertItemActivated:item];
        });
    }
}

- (void)deactivateAlertItem:(id)item {
    %orig;
    LM18RunOnMainSyncOrAsync(^{
        [[LM18LockController sharedController] handleAlarmAlertItemDeactivated:item];
    });
}

- (void)deactivateAlertItem:(id)item reason:(int)reason {
    %orig;
    LM18RunOnMainSyncOrAsync(^{
        [[LM18LockController sharedController] handleAlarmAlertItemDeactivated:item];
    });
}

%end

%hook TPBottomLockBar

- (void)unlock {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig;
}

%end

%hook SBAwayLockBar

- (void)unlock {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig;
}

%end

%hook SBAwayView

- (void)lockBarUnlocked:(id)lockBar {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig;
}

- (BOOL)shouldShowChargingView {
    return NO;
}

- (void)showChargingView {
    [[LM18LockController sharedController] hideStockClutterInAwayView:self];
}

- (void)setShowingChargingView:(BOOL)showing {
    %orig(NO);
    [[LM18LockController sharedController] hideStockClutterInAwayView:self];
}

- (void)updateChargingView {
    [[LM18LockController sharedController] hideStockClutterInAwayView:self];
}

- (void)addSubview:(UIView *)view {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if ([ctrl isStockClutterView:view]) {
        view.hidden = YES;
        view.alpha = 0.0f;
        view.userInteractionEnabled = NO;
    } else if ([ctrl isPasscodeView:view]) {
        [ctrl hideStockClutterInAwayView:self];
    }
}

- (void)didMoveToWindow {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if (self.window && ![ctrl isUnlockSuppressed]) {
        [ctrl attachToAwayView:self];
    }
}

- (void)layoutSubviews {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if (ctrl.isAdjustingLayout) return;
    if (ctrl.awayView == nil && self.window && ![ctrl isUnlockSuppressed]) {
        [ctrl attachToAwayView:self];
    }
    if (ctrl.awayView == self) {
        [ctrl hideStockClutterInAwayView:self];
        if (![ctrl isUnlockSuppressed]) {
            [ctrl layoutForAwayView:self];
        }
    }
}

- (void)showNowPlayingArt:(BOOL)show {
    %orig(NO);
    [[LM18LockController sharedController] hideStockClutterInAwayView:self];
}

- (void)updateNowPlayingArt {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    [ctrl hideStockClutterInAwayView:self];
    [ctrl refreshNowPlayingAnimated:NO];
}

- (void)setShowingMediaControls:(BOOL)showing {
    if (showing) {
        %orig(NO);
        [[LM18LockController sharedController] handleDoubleTapHomeOnLockScreen];
        return;
    }
    %orig(showing);
}

%end

%hook SBAwayController

- (void)enableLockScreenBundleWithName:(NSString *)name activationContext:(id)ctx {
    if (name && [name rangeOfString:@"NowPlayingArt" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return;
    }
    %orig;
}

- (void)activatePluginWithName:(NSString *)name {
    if (name && [name rangeOfString:@"NowPlayingArt" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return;
    }
    %orig;
}

- (id)unlockActionContext {
    if (!gLM18OpeningNotification) return nil;
    return %orig;
}

- (void)lock {
    [[LM18FloatingBannerController sharedBanner] dismissAnimated:NO];
    LM18LockController *ctrl = [LM18LockController sharedController];
    [ctrl handleScreenDim];
    %orig;
    SBAwayView *avNow = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
    if (avNow) {
        [ctrl attachToAwayView:avNow];
        [ctrl handleScreenDim];
    }
    NSUInteger dimEpoch = ctrl.screenStateEpoch;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ctrl.screenStateEpoch != dimEpoch || ctrl.isScreenAwake) return;
        BOOL stillDimmed = [self respondsToSelector:@selector(isDimmed)] ? [self isDimmed] : NO;
        if (!stillDimmed) return;
        SBAwayView *av = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
        if (av) {
            [ctrl attachToAwayView:av];
        }
        [ctrl handleScreenDim];
    });
}

- (void)frontLocked:(BOOL)locked animate:(BOOL)animate automatically:(BOOL)automatically {
    LM18LockController *ctrl = [LM18LockController sharedController];
    if (locked) {
        [ctrl handleScreenDim];
    }
    %orig;
    if (locked) {
        SBAwayView *avNow = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
        if (avNow) {
            [ctrl attachToAwayView:avNow];
            [ctrl handleScreenDim];
        }
        NSUInteger dimEpoch = ctrl.screenStateEpoch;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (ctrl.screenStateEpoch != dimEpoch || ctrl.isScreenAwake) return;
            BOOL stillDimmed = [self respondsToSelector:@selector(isDimmed)] ? [self isDimmed] : NO;
            if (!stillDimmed) return;
            SBAwayView *av = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
            if (av) {
                [ctrl attachToAwayView:av];
            }
            [ctrl handleScreenDim];
        });
    }
}

- (void)_undimScreen {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if ([ctrl isUnlockSuppressed]) return;
    if ([self respondsToSelector:@selector(isLocked)] && ![self isLocked]) return;
    [ctrl syncClockAndWidgetsNow];
    [ctrl handleScreenWake];
    SBAwayView *av = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
    if (av) {
        [ctrl attachToAwayView:av];
    }
}

- (void)undimScreen {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if ([ctrl isUnlockSuppressed]) return;
    if ([self respondsToSelector:@selector(isLocked)] && ![self isLocked]) return;
    [ctrl syncClockAndWidgetsNow];
    [ctrl handleScreenWake];
    SBAwayView *av = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
    if (av) {
        [ctrl attachToAwayView:av];
    }
}

- (void)undimScreenWithDuration:(float)duration {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if ([ctrl isUnlockSuppressed]) return;
    if ([self respondsToSelector:@selector(isLocked)] && ![self isLocked]) return;
    [ctrl syncClockAndWidgetsNow];
    [ctrl handleScreenWake];
    SBAwayView *av = [self respondsToSelector:@selector(awayView)] ? [self awayView] : nil;
    if (av) {
        [ctrl attachToAwayView:av];
    }
}

- (void)dimScreen:(BOOL)dim {
    %orig;
    LM18LockController *ctrl = [LM18LockController sharedController];
    if (dim) {
        [ctrl handleScreenDim];
    } else {
        if ([ctrl isUnlockSuppressed]) return;
        if ([self respondsToSelector:@selector(isLocked)] && ![self isLocked]) return;
        [ctrl handleScreenWake];
    }
}

- (void)unlockWithSound:(BOOL)sound {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig(gLM18SuppressUnlockSound ? NO : sound);
}

- (void)unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig(gLM18SuppressUnlockSound ? NO : sound, autoUnlock);
}

- (void)unlockWithSound:(BOOL)sound alertDisplay:(id)alert {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig(gLM18SuppressUnlockSound ? NO : sound, alert);
}

- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig(gLM18SuppressUnlockSound ? NO : sound, autoUnlock);
}

- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock unlockType:(int)type {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig(gLM18SuppressUnlockSound ? NO : sound, autoUnlock, type);
}

- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock unlockSource:(int)source {
    [[LM18LockController sharedController] handleUnlockStarting];
    %orig(gLM18SuppressUnlockSound ? NO : sound, autoUnlock, source);
}

- (void)_finishedUnlockAttemptWithStatus:(BOOL)status {
    %orig;
    if (status) {
        [[LM18LockController sharedController] handleUnlocked];
    } else {
        [[LM18LockController sharedController] handleUnlockCancelled];
    }
}

- (void)deviceLockViewCancelButtonPressed:(id)lockView {
    %orig;
    [[LM18LockController sharedController] handleUnlockCancelled];
}

%end

%hook SBMediaController

- (void)handleVolumeEvent:(struct __GSEvent *)event {
    gLM18ControlCenterVolumeHUDUntil = 0.0;
    %orig;
}

- (void)_nowPlayingInfoChanged {
    %orig;
    LM18RequestMediaRemoteSync(NO, ^{
        [[LM18LockController sharedController] refreshNowPlayingAnimated:NO];
    });
    [[LM18LockController sharedController] refreshNowPlayingAnimated:YES];
}

- (void)_nowPlayingAppIsPlayingDidChange {
    %orig;
    LM18RequestMediaRemoteSync(YES, ^{
        [[LM18LockController sharedController] refreshNowPlayingAnimated:NO];
    });
    [[LM18LockController sharedController] refreshNowPlayingAnimated:YES];
}

- (void)setNowPlayingInfo:(id)info {
    %orig;
    if ([info isKindOfClass:[NSDictionary class]] && [(NSDictionary *)info count] > 0) {
        gLM18SBHookNowPlayingInfo = [NSDictionary dictionaryWithDictionary:(NSDictionary *)info];
        gLM18MRReceivedAt = CFAbsoluteTimeGetCurrent();
    } else {
        gLM18SBHookNowPlayingInfo = nil;
        gLM18CapturedStockArtwork = nil;
        gLM18CapturedArtworkTrackSig = nil;
    }
    LM18RequestMediaRemoteSync(NO, ^{
        [[LM18LockController sharedController] refreshNowPlayingAnimated:NO];
    });
    [[LM18LockController sharedController] refreshNowPlayingAnimated:YES];
}

%end

// ============================================================================
// Integrated Passcode18 Module (iOS 18 Blurred Circular Frosted-Glass Keypad)
// Hooks SBDeviceLockView + SBDeviceLockViewWithKeypad + SBDeviceLockViewWithKeypadPhone
// ============================================================================
@interface SBDeviceLockEntryField : UIView
- (NSString *)stringValue;
- (void)setStringValue:(NSString *)value;
- (void)appendString:(NSString *)str;
- (void)deleteLastCharacter;
@end

@interface SBDeviceLockTitle : UIView
- (NSString *)title;
- (void)setTitle:(NSString *)title;
- (NSString *)subtitle;
- (void)setSubtitle:(NSString *)subtitle;
@end

@interface SBDeviceLockView : UIView
+ (id)newWithStyle:(int)style interfaceOrientation:(int)orientation showsEmergencyCall:(BOOL)showsEmergency;
- (int)style;
- (id)delegate;
- (NSString *)passcode;
- (void)setPasscode:(NSString *)passcode;
- (BOOL)showsEmergencyCallButton;
- (void)setShowsEmergencyCallButton:(BOOL)shows;
- (BOOL)playsKeyboardClicks;
- (void)notifyDelegateThatPasscodeDidChange;
- (void)notifyDelegateThatPasscodeWasEntered;
- (void)notifyDelegateThatCancelButtonWasPressed;
- (void)notifyDelegateThatEmergencyCallButtonWasPressed;
- (void)deviceLockEntryFieldDidAcceptEntry:(id)field;
- (void)deviceLockEntryFieldDidCancelEntry:(id)field;
- (void)deviceLockEntryFieldTextDidChange:(id)field;
- (SBDeviceLockTitle *)statusView;
- (SBDeviceLockEntryField *)entryView;
- (NSString *)statusTitle;
- (void)setStatusTitle:(NSString *)title;
- (NSString *)statusSubtitle;
- (void)setStatusSubtitle:(NSString *)subtitle;
@end

@interface SBDeviceLockViewWithKeypad : SBDeviceLockView
- (void)phonePad:(id)pad appendString:(NSString *)str;
- (void)phonePadDeleteLastCharacter:(id)pad;
@end

@interface SBDeviceLockViewWithKeypadPhone : SBDeviceLockViewWithKeypad
@end

@protocol P18DeviceLockDelegateFallback <NSObject>
@optional
- (void)deviceLockViewCancelButtonPressed:(id)view;
- (void)deviceLockViewEmergencyCallButtonPressed:(id)view;
- (void)deviceLockViewPasscodeEntered:(id)view;
@end

static BOOL P18IsNumericPasscodeLockView(UIView *v) {
    if (!v) return NO;
    NSString *cls = NSStringFromClass([v class]);
    if (!cls || [cls hasPrefix:@"P18"] || [cls hasPrefix:@"LM18"]) return NO;
    if ([cls rangeOfString:@"Keyboard" options:NSCaseInsensitiveSearch].location != NSNotFound) return NO;
    if ([cls rangeOfString:@"Keypad" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    if ([v respondsToSelector:@selector(phonePad:appendString:)]) return YES;
    if ([cls rangeOfString:@"DeviceLockView" options:NSCaseInsensitiveSearch].location != NSNotFound &&
        [v respondsToSelector:@selector(style)]) {
        if ([(SBDeviceLockView *)v style] == 0) return YES;
    }
    return NO;
}

static NSString *P18DefaultTitleText(void) {
    return LM18IsVietnamese() ? @"Nh\u1eadp m\u1eadt m\u00e3" : @"Enter Passcode";
}

static NSString *P18EmergencyText(void) {
    return LM18IsVietnamese() ? @"Kh\u1ea9n c\u1ea5p" : @"Emergency";
}

static NSString *P18CancelText(void) {
    return LM18IsVietnamese() ? @"H\u1ee7y" : @"Cancel";
}

static NSString *P18DeleteText(void) {
    return LM18IsVietnamese() ? @"X\u00f3a" : @"Delete";
}

static UIImage *P18PadlockIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(16.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor whiteColor] setFill];
    [[UIColor whiteColor] setStroke];

    CGContextSetLineWidth(ctx, 2.1f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGMutablePathRef shackle = CGPathCreateMutable();
    CGPathMoveToPoint(shackle, NULL, 4.5f, 9.5f);
    CGPathAddLineToPoint(shackle, NULL, 4.5f, 6.2f);
    CGPathAddArc(shackle, NULL, 8.0f, 6.2f, 3.5f, (CGFloat)M_PI, 0.0f, false);
    CGPathAddLineToPoint(shackle, NULL, 11.5f, 9.5f);
    CGContextAddPath(ctx, shackle);
    CGContextStrokePath(ctx);
    CGPathRelease(shackle);

    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.5f, 8.8f, 11.0f, 9.2f) cornerRadius:2.2f] fill];

    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *P18CaptureBlurredLockWallpaper(UIView *lockView) {
    // 1. Reuse LockMusic18's already-blurred wallpaper if available (instant & 0% freeze risk!)
    LM18LockController *lm = [LM18LockController sharedController];
    if (lm && lm.cachedWallpaperBlur) {
        return lm.cachedWallpaperBlur;
    }

    // 2. Otherwise render ONLY raw SBUIController wallpaperView (NEVER av.window & NEVER toggle hidden!)
    UIView *sourceView = nil;
    Class uiCls = NSClassFromString(@"SBUIController");
    if (uiCls && [uiCls respondsToSelector:@selector(sharedInstance)]) {
        SBUIController *uic = [uiCls sharedInstance];
        if (uic && [uic respondsToSelector:@selector(wallpaperView)]) {
            sourceView = [uic wallpaperView];
        }
    }
    if (!sourceView) return nil;

    CGSize srcSize = sourceView.bounds.size;
    if (srcSize.width < 100.0f || srcSize.height < 100.0f) return nil;

    size_t width = 56;
    size_t height = (size_t)MAX(56.0f, floorf((float)(56.0f * (srcSize.height / srcSize.width))));
    size_t bytesPerRow = width * 4;
    size_t bufSize = bytesPerRow * height;

    void *inBuf = calloc(1, bufSize);
    void *outBuf = malloc(bufSize);
    UIImage *result = nil;

    if (inBuf && outBuf) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        if (cs) {
            CGContextRef ctx = CGBitmapContextCreate(inBuf, width, height, 8, bytesPerRow, cs,
                                                     kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
            if (ctx) {
                CGContextSetRGBFillColor(ctx, 0.08f, 0.08f, 0.11f, 1.0f);
                CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
                CGContextTranslateCTM(ctx, 0.0f, (CGFloat)height);
                CGContextScaleCTM(ctx, (CGFloat)width / srcSize.width, -((CGFloat)height / srcSize.height));
                [sourceView.layer renderInContext:ctx];
                CGContextRelease(ctx);

                vImage_Buffer src = { inBuf, height, width, bytesPerRow };
                vImage_Buffer dst = { outBuf, height, width, bytesPerRow };
                uint32_t k = 15;
                vImage_Error err = vImageBoxConvolve_ARGB8888(&src, &dst, NULL, 0, 0, k, k, NULL, kvImageEdgeExtend);
                if (err == kvImageNoError) {
                    err = vImageBoxConvolve_ARGB8888(&dst, &src, NULL, 0, 0, k, k, NULL, kvImageEdgeExtend);
                }
                if (err == kvImageNoError) {
                    err = vImageBoxConvolve_ARGB8888(&src, &dst, NULL, 0, 0, k, k, NULL, kvImageEdgeExtend);
                }

                void *finalBuf = (err == kvImageNoError) ? outBuf : inBuf;
                CGContextRef outCtx = CGBitmapContextCreate(finalBuf, width, height, 8, bytesPerRow, cs,
                                                            kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
                if (outCtx) {
                    CGImageRef imgRef = CGBitmapContextCreateImage(outCtx);
                    if (imgRef) {
                        result = [UIImage imageWithCGImage:imgRef];
                        CGImageRelease(imgRef);
                    }
                    CGContextRelease(outCtx);
                }
            }
            CGColorSpaceRelease(cs);
        }
    }

    if (inBuf) free(inBuf);
    if (outBuf) free(outBuf);
    return result;
}

@interface P18CircleKeyButton : UIButton
@property (nonatomic, copy) NSString *digitString;
@property (nonatomic, strong) UIView *circleBgView;
@property (nonatomic, strong) UILabel *digitLabel;
@property (nonatomic, strong) UILabel *lettersLabel;
- (id)initWithDigit:(NSString *)digit letters:(NSString *)letters;
- (void)flashHighlightDown;
- (void)fadeHighlightUp;
@end

@implementation P18CircleKeyButton

- (id)initWithDigit:(NSString *)digit letters:(NSString *)letters {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.digitString = digit;
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = NO;
        self.adjustsImageWhenHighlighted = NO;

        self.circleBgView = [[UIView alloc] initWithFrame:CGRectZero];
        self.circleBgView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.17f];
        self.circleBgView.layer.borderWidth = 0.5f;
        self.circleBgView.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.16f].CGColor;
        self.circleBgView.userInteractionEnabled = NO;
        [self addSubview:self.circleBgView];

        self.digitLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.digitLabel.backgroundColor = [UIColor clearColor];
        self.digitLabel.textColor = [UIColor whiteColor];
        self.digitLabel.textAlignment = NSTextAlignmentCenter;
        self.digitLabel.text = digit;
        self.digitLabel.userInteractionEnabled = NO;
        [self addSubview:self.digitLabel];

        if (letters.length > 0) {
            self.lettersLabel = [[UILabel alloc] initWithFrame:CGRectZero];
            self.lettersLabel.backgroundColor = [UIColor clearColor];
            self.lettersLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.90f];
            self.lettersLabel.textAlignment = NSTextAlignmentCenter;
            self.lettersLabel.text = letters;
            self.lettersLabel.userInteractionEnabled = NO;
            [self addSubview:self.lettersLabel];
        }
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat d = MIN(w, h);
    self.circleBgView.frame = CGRectMake((w - d) * 0.5f, (h - d) * 0.5f, d, d);
    self.circleBgView.layer.cornerRadius = d * 0.5f;

    CGFloat digitSize = (d >= 70.0f) ? 31.0f : 29.0f;
    UIFont *digitFont = [UIFont fontWithName:@"HelveticaNeue-Medium" size:digitSize];
    if (!digitFont) digitFont = [UIFont boldSystemFontOfSize:digitSize];
    self.digitLabel.font = digitFont;

    if (self.lettersLabel) {
        UIFont *letFont = [UIFont fontWithName:@"HelveticaNeue-Bold" size:8.5f];
        if (!letFont) letFont = [UIFont boldSystemFontOfSize:8.5f];
        self.lettersLabel.font = letFont;

        CGFloat digitH = ceilf((float)(digitSize * 1.10f));
        CGFloat letH = 11.0f;
        CGFloat topY = floorf((float)((h - (digitH + letH - 2.0f)) * 0.5f)) - 1.0f;
        self.digitLabel.frame = CGRectMake(0.0f, topY, w, digitH);
        self.lettersLabel.frame = CGRectMake(0.0f, topY + digitH - 3.0f, w, letH);
    } else {
        self.digitLabel.frame = CGRectMake(0.0f, 0.0f, w, h);
    }
}

- (void)flashHighlightDown {
    [self.circleBgView.layer removeAllAnimations];
    self.circleBgView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.54f];
}

- (void)fadeHighlightUp {
    [UIView animateWithDuration:0.34
                          delay:0.0
                        options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:^{
        self.circleBgView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.17f];
    } completion:nil];
}

@end

@interface P18PasscodeOverlayView : UIView
@property (nonatomic, weak) SBDeviceLockView *hostLockView;
@property (nonatomic, strong) UIImageView *backdropImageView;
@property (nonatomic, strong) UIView *darkVeilView;
@property (nonatomic, strong) UIImageView *padlockView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIView *dotsContainer;
@property (nonatomic, strong) NSMutableArray *dotViews;
@property (nonatomic, strong) NSMutableArray *keyButtons;
@property (nonatomic, strong) UIButton *emergencyButton;
@property (nonatomic, strong) UIButton *cancelDeleteButton;
@property (nonatomic, assign) NSUInteger displayedCount;
@property (nonatomic, assign) BOOL isSubmitting;
- (id)initWithHostLockView:(SBDeviceLockView *)lockView;
- (void)refreshWallpaperBlur;
- (void)syncFromHostLockViewAnimated:(BOOL)animated;
- (void)syncStatusTextsFromHost;
- (void)playWrongPasscodeShake;
@end

@implementation P18PasscodeOverlayView

- (id)initWithHostLockView:(SBDeviceLockView *)lockView {
    self = [super initWithFrame:lockView.bounds];
    if (self) {
        self.hostLockView = lockView;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);

        self.backdropImageView = [[UIImageView alloc] initWithFrame:self.bounds];
        self.backdropImageView.backgroundColor = [UIColor colorWithRed:0.07f green:0.07f blue:0.10f alpha:1.0f];
        self.backdropImageView.contentMode = UIViewContentModeScaleAspectFill;
        self.backdropImageView.userInteractionEnabled = NO;
        [self addSubview:self.backdropImageView];

        self.darkVeilView = [[UIView alloc] initWithFrame:self.bounds];
        self.darkVeilView.backgroundColor = [UIColor colorWithRed:0.04f green:0.04f blue:0.07f alpha:0.36f];
        self.darkVeilView.userInteractionEnabled = NO;
        [self addSubview:self.darkVeilView];

        self.padlockView = [[UIImageView alloc] initWithImage:P18PadlockIconImage()];
        self.padlockView.contentMode = UIViewContentModeCenter;
        self.padlockView.userInteractionEnabled = NO;
        [self addSubview:self.padlockView];

        self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLabel.backgroundColor = [UIColor clearColor];
        self.titleLabel.textColor = [UIColor whiteColor];
        self.titleLabel.textAlignment = NSTextAlignmentCenter;
        self.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:17.5f];
        if (!self.titleLabel.font) self.titleLabel.font = [UIFont systemFontOfSize:17.5f];
        self.titleLabel.text = P18DefaultTitleText();
        self.titleLabel.adjustsFontSizeToFitWidth = YES;
        self.titleLabel.minimumScaleFactor = 0.72f;
        [self addSubview:self.titleLabel];

        self.subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.subtitleLabel.backgroundColor = [UIColor clearColor];
        self.subtitleLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        self.subtitleLabel.textAlignment = NSTextAlignmentCenter;
        self.subtitleLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:12.5f];
        if (!self.subtitleLabel.font) self.subtitleLabel.font = [UIFont systemFontOfSize:12.5f];
        self.subtitleLabel.hidden = YES;
        [self addSubview:self.subtitleLabel];

        self.dotsContainer = [[UIView alloc] initWithFrame:CGRectZero];
        self.dotsContainer.backgroundColor = [UIColor clearColor];
        self.dotsContainer.userInteractionEnabled = NO;
        [self addSubview:self.dotsContainer];

        self.dotViews = [NSMutableArray arrayWithCapacity:4];
        for (int i = 0; i < 4; i++) {
            UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 12.0f, 12.0f)];
            dot.backgroundColor = [UIColor clearColor];
            dot.layer.cornerRadius = 6.0f;
            dot.layer.borderWidth = 1.4f;
            dot.layer.borderColor = [UIColor whiteColor].CGColor;
            [self.dotsContainer addSubview:dot];
            [self.dotViews addObject:dot];
        }

        NSArray *digits = [NSArray arrayWithObjects:@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"0", nil];
        NSArray *letters = [NSArray arrayWithObjects:@"", @"A B C", @"D E F", @"G H I", @"J K L", @"M N O", @"P Q R S", @"T U V", @"W X Y Z", @"", nil];
        self.keyButtons = [NSMutableArray arrayWithCapacity:10];
        for (NSUInteger i = 0; i < 10; i++) {
            NSString *d = [digits objectAtIndex:i];
            NSString *l = [letters objectAtIndex:i];
            P18CircleKeyButton *btn = [[P18CircleKeyButton alloc] initWithDigit:d letters:l];
            [btn addTarget:self action:@selector(onKeyDown:) forControlEvents:UIControlEventTouchDown];
            [btn addTarget:self action:@selector(onKeyUp:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
            [self addSubview:btn];
            [self.keyButtons addObject:btn];
        }

        self.emergencyButton = [UIButton buttonWithType:UIButtonTypeCustom];
        self.emergencyButton.backgroundColor = [UIColor clearColor];
        self.emergencyButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        self.emergencyButton.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:15.5f];
        if (!self.emergencyButton.titleLabel.font) self.emergencyButton.titleLabel.font = [UIFont systemFontOfSize:15.5f];
        [self.emergencyButton setTitle:P18EmergencyText() forState:UIControlStateNormal];
        [self.emergencyButton setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.94f] forState:UIControlStateNormal];
        [self.emergencyButton setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.45f] forState:UIControlStateHighlighted];
        [self.emergencyButton addTarget:self action:@selector(onEmergencyTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.emergencyButton];

        self.cancelDeleteButton = [UIButton buttonWithType:UIButtonTypeCustom];
        self.cancelDeleteButton.backgroundColor = [UIColor clearColor];
        self.cancelDeleteButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
        self.cancelDeleteButton.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:15.5f];
        if (!self.cancelDeleteButton.titleLabel.font) self.cancelDeleteButton.titleLabel.font = [UIFont systemFontOfSize:15.5f];
        [self.cancelDeleteButton setTitle:P18CancelText() forState:UIControlStateNormal];
        [self.cancelDeleteButton setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.94f] forState:UIControlStateNormal];
        [self.cancelDeleteButton setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.45f] forState:UIControlStateHighlighted];
        [self.cancelDeleteButton addTarget:self action:@selector(onCancelOrDeleteTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.cancelDeleteButton];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    if (w < 100.0f || h < 200.0f) return;

    CGRect sb = [UIScreen mainScreen].bounds;
    CGFloat hostOriginY = self.hostLockView ? self.hostLockView.frame.origin.y : 0.0f;
    CGRect fullBgFrame = CGRectMake(0.0f, -hostOriginY, sb.size.width, sb.size.height);
    self.backdropImageView.frame = fullBgFrame;
    self.darkVeilView.frame = fullBgFrame;

    BOOL isTall = (h >= 500.0f);
    BOOL includesStatusBar = (hostOriginY < 10.0f);
    CGFloat statusPad = includesStatusBar ? 20.0f : 0.0f;

    CGFloat lockY = statusPad + (isTall ? 20.0f : 8.0f);
    self.padlockView.frame = CGRectMake((w - 20.0f) * 0.5f, lockY, 20.0f, 20.0f);

    CGFloat titleY = lockY + (isTall ? 34.0f : 24.0f);
    self.titleLabel.frame = CGRectMake(20.0f, titleY, w - 40.0f, 24.0f);
    self.subtitleLabel.frame = CGRectMake(20.0f, titleY + 23.0f, w - 40.0f, 16.0f);

    CGFloat dotsY = titleY + (self.subtitleLabel.hidden ? (isTall ? 36.0f : 30.0f) : (isTall ? 46.0f : 40.0f));
    CGFloat dotD = 12.0f;
    CGFloat dotGap = 20.0f;
    CGFloat dotsW = 4.0f * dotD + 3.0f * dotGap;
    self.dotsContainer.frame = CGRectMake(floorf((float)((w - dotsW) * 0.5f)), dotsY, dotsW, dotD);
    for (NSUInteger i = 0; i < self.dotViews.count; i++) {
        UIView *dot = [self.dotViews objectAtIndex:i];
        dot.frame = CGRectMake((CGFloat)i * (dotD + dotGap), 0.0f, dotD, dotD);
        dot.layer.cornerRadius = dotD * 0.5f;
    }

    CGFloat keyD = isTall ? 72.0f : 66.0f;
    CGFloat hGap = isTall ? 22.0f : 20.0f;
    CGFloat vGap = isTall ? 15.0f : 12.0f;
    CGFloat gridW = 3.0f * keyD + 2.0f * hGap;
    CGFloat gridH = 4.0f * keyD + 3.0f * vGap;
    CGFloat startX = floorf((float)((w - gridW) * 0.5f));

    CGFloat bottomBarH = 40.0f;
    CGFloat availTop = dotsY + dotD + 14.0f;
    CGFloat availBottom = h - bottomBarH - (isTall ? 14.0f : 6.0f);
    CGFloat startY = floorf((float)(availTop + MAX(0.0f, (availBottom - availTop - gridH) * 0.45f)));

    for (NSUInteger i = 0; i < 9 && i < self.keyButtons.count; i++) {
        NSUInteger row = i / 3;
        NSUInteger col = i % 3;
        P18CircleKeyButton *btn = [self.keyButtons objectAtIndex:i];
        btn.frame = CGRectMake(startX + (CGFloat)col * (keyD + hGap),
                               startY + (CGFloat)row * (keyD + vGap),
                               keyD, keyD);
    }
    if (self.keyButtons.count >= 10) {
        P18CircleKeyButton *zeroBtn = [self.keyButtons objectAtIndex:9];
        zeroBtn.frame = CGRectMake(startX + (keyD + hGap),
                                   startY + 3.0f * (keyD + vGap),
                                   keyD, keyD);
    }

    CGFloat bottomY = h - bottomBarH - (isTall ? 12.0f : 4.0f);
    self.emergencyButton.frame = CGRectMake(26.0f, bottomY, 120.0f, bottomBarH);
    self.cancelDeleteButton.frame = CGRectMake(w - 26.0f - 100.0f, bottomY, 100.0f, bottomBarH);
}

- (void)refreshWallpaperBlur {
    UIImage *blur = P18CaptureBlurredLockWallpaper(self.hostLockView);
    if (blur) {
        self.backdropImageView.image = blur;
    }
}

- (id)keypadFromHost {
    if (!self.hostLockView) return nil;
    @try {
        return [self.hostLockView valueForKey:@"_keypad"];
    } @catch (NSException *e) {
    }
    return nil;
}

- (SBDeviceLockEntryField *)entryFieldFromHost {
    if (!self.hostLockView) return nil;
    if ([self.hostLockView respondsToSelector:@selector(entryView)]) {
        SBDeviceLockEntryField *ef = [self.hostLockView entryView];
        if (ef) return ef;
    }
    @try {
        id v = [self.hostLockView valueForKey:@"_entryView"];
        if ([v isKindOfClass:[UIView class]]) return (SBDeviceLockEntryField *)v;
    } @catch (NSException *e) {
    }
    return nil;
}

- (NSString *)currentHostPasscode {
    if (!self.hostLockView) return @"";
    if ([self.hostLockView respondsToSelector:@selector(passcode)]) {
        NSString *p = [self.hostLockView passcode];
        if (p) return p;
    }
    SBDeviceLockEntryField *ef = [self entryFieldFromHost];
    if (ef && [ef respondsToSelector:@selector(stringValue)]) {
        NSString *p = [ef stringValue];
        if (p) return p;
    }
    return @"";
}

- (void)applyDotCount:(NSUInteger)count animated:(BOOL)animated {
    if (count > 4) count = 4;
    NSUInteger prev = self.displayedCount;
    self.displayedCount = count;

    for (NSUInteger i = 0; i < self.dotViews.count; i++) {
        UIView *dot = [self.dotViews objectAtIndex:i];
        BOOL filled = (i < count);
        dot.backgroundColor = filled ? [UIColor whiteColor] : [UIColor clearColor];
        if (animated && filled && i == count - 1 && count > prev) {
            dot.transform = CGAffineTransformMakeScale(1.22f, 1.22f);
            [UIView animateWithDuration:0.16 animations:^{
                dot.transform = CGAffineTransformIdentity;
            }];
        } else {
            dot.transform = CGAffineTransformIdentity;
        }
    }

    NSString *rightTitle = (count > 0) ? P18DeleteText() : P18CancelText();
    [self.cancelDeleteButton setTitle:rightTitle forState:UIControlStateNormal];
}

- (void)syncFromHostLockViewAnimated:(BOOL)animated {
    if (!self.hostLockView) return;
    NSString *p = [self currentHostPasscode];
    NSUInteger len = p.length;

    if (self.displayedCount >= 4 && len == 0 && self.window != nil) {
        self.isSubmitting = NO;
        [self applyDotCount:0 animated:NO];
        [self playWrongPasscodeShake];
    } else {
        if (len < 4) self.isSubmitting = NO;
        [self applyDotCount:len animated:animated];
    }

    BOOL showEmergency = YES;
    if ([self.hostLockView respondsToSelector:@selector(showsEmergencyCallButton)]) {
        showEmergency = [self.hostLockView showsEmergencyCallButton];
    }
    self.emergencyButton.hidden = !showEmergency;
    [self syncStatusTextsFromHost];
}

- (void)syncStatusTextsFromHost {
    if (!self.hostLockView) return;
    NSString *title = nil;
    NSString *subtitle = nil;

    if ([self.hostLockView respondsToSelector:@selector(statusTitle)]) {
        title = [self.hostLockView statusTitle];
    }
    if ([self.hostLockView respondsToSelector:@selector(statusSubtitle)]) {
        subtitle = [self.hostLockView statusSubtitle];
    }

    if (title.length == 0 && [self.hostLockView respondsToSelector:@selector(statusView)]) {
        SBDeviceLockTitle *sv = [self.hostLockView statusView];
        if (sv && [sv respondsToSelector:@selector(title)]) title = [sv title];
        if (sv && [sv respondsToSelector:@selector(subtitle)] && subtitle.length == 0) subtitle = [sv subtitle];
    }

    NSString *finalTitle = nil;
    if (title.length == 0 ||
        [title isEqualToString:@"Nh\u1eadp M\u1eadt kh\u1ea9u"] ||
        [title isEqualToString:@"Enter Passcode"]) {
        finalTitle = P18DefaultTitleText();
    } else {
        finalTitle = title;
    }
    if (![self.titleLabel.text isEqualToString:finalTitle]) {
        self.titleLabel.text = finalTitle;
    }

    BOOL wantSubHidden = (subtitle.length == 0);
    NSString *finalSub = wantSubHidden ? @"" : subtitle;
    BOOL subVisChanged = (self.subtitleLabel.hidden != wantSubHidden);
    if (![self.subtitleLabel.text isEqualToString:finalSub]) {
        self.subtitleLabel.text = finalSub;
    }
    if (subVisChanged) {
        self.subtitleLabel.hidden = wantSubHidden;
        [self setNeedsLayout];
    }
}

- (void)playWrongPasscodeShake {
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    shake.duration = 0.42;
    shake.values = [NSArray arrayWithObjects:
                    [NSNumber numberWithFloat:0.0f],
                    [NSNumber numberWithFloat:-14.0f],
                    [NSNumber numberWithFloat:14.0f],
                    [NSNumber numberWithFloat:-10.0f],
                    [NSNumber numberWithFloat:10.0f],
                    [NSNumber numberWithFloat:-5.0f],
                    [NSNumber numberWithFloat:5.0f],
                    [NSNumber numberWithFloat:0.0f],
                    nil];
    [self.dotsContainer.layer addAnimation:shake forKey:@"p18Shake"];
}

- (id)delegateFromHost {
    SBDeviceLockView *lv = self.hostLockView;
    if (!lv) return nil;
    if ([lv respondsToSelector:@selector(delegate)]) {
        id d = [lv delegate];
        if (d) return d;
    }
    @try {
        return [lv valueForKey:@"_delegate"];
    } @catch (NSException *e) {
    }
    return nil;
}

- (void)submitPasscodeIfStillPending {
    SBDeviceLockView *lv = self.hostLockView;
    if (!lv || !self.window) return;
    if ([self currentHostPasscode].length < 4) return;

    SBDeviceLockEntryField *ef = [self entryFieldFromHost];
    if ([lv respondsToSelector:@selector(deviceLockEntryFieldDidAcceptEntry:)]) {
        [lv deviceLockEntryFieldDidAcceptEntry:ef];
    }
    if (!self.window || [self currentHostPasscode].length < 4) return;

    if ([lv respondsToSelector:@selector(notifyDelegateThatPasscodeWasEntered)]) {
        [lv notifyDelegateThatPasscodeWasEntered];
    }
    if (!self.window || [self currentHostPasscode].length < 4) return;

    id del = [self delegateFromHost];
    if (del && [del respondsToSelector:@selector(deviceLockViewPasscodeEntered:)]) {
        [(id<P18DeviceLockDelegateFallback>)del deviceLockViewPasscodeEntered:lv];
    }
}

- (void)forwardDigitToHost:(NSString *)digit {
    SBDeviceLockView *lv = self.hostLockView;
    if (!lv || digit.length == 0) return;

    NSString *before = [self currentHostPasscode];
    NSUInteger beforeLen = before.length;
    id keypad = [self keypadFromHost];
    SBDeviceLockEntryField *ef = [self entryFieldFromHost];

    BOOL appended = NO;
    if ([lv respondsToSelector:@selector(phonePad:appendString:)]) {
        [(SBDeviceLockViewWithKeypad *)lv phonePad:keypad appendString:digit];
        if ([self currentHostPasscode].length != beforeLen || !self.window) {
            appended = YES;
        }
    }

    if (!appended && ef && [ef respondsToSelector:@selector(appendString:)]) {
        [ef appendString:digit];
        if ([self currentHostPasscode].length != beforeLen || !self.window) {
            appended = YES;
        }
    }

    if (!appended) {
        NSString *next = [before stringByAppendingString:digit];
        if ([lv respondsToSelector:@selector(setPasscode:)]) {
            [lv setPasscode:next];
        } else if (ef && [ef respondsToSelector:@selector(setStringValue:)]) {
            [ef setStringValue:next];
        }
        if ([lv respondsToSelector:@selector(notifyDelegateThatPasscodeDidChange)]) {
            [lv notifyDelegateThatPasscodeDidChange];
        }
    }

    // If we now have 4 digits (and stock didn't auto-submit yet), explicitly trigger Enter!
    if (self.window && (beforeLen >= 3 || [self currentHostPasscode].length >= 4)) {
        __weak P18PasscodeOverlayView *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.04 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            P18PasscodeOverlayView *ss = weakSelf;
            if (ss) {
                [ss submitPasscodeIfStillPending];
            }
        });
    }
}

- (void)onKeyDown:(P18CircleKeyButton *)btn {
    [btn flashHighlightDown];
    if (self.isSubmitting || !self.hostLockView) return;

    BOOL playClick = YES;
    if ([self.hostLockView respondsToSelector:@selector(playsKeyboardClicks)]) {
        playClick = [self.hostLockView playsKeyboardClicks];
    }
    if (playClick) {
        AudioServicesPlaySystemSound(1104);
    }

    NSString *digit = btn.digitString;
    if (digit.length == 0) return;

    NSUInteger curLen = [self currentHostPasscode].length;
    if (curLen >= 3) {
        self.isSubmitting = YES;
        [self applyDotCount:4 animated:YES];
        __weak P18PasscodeOverlayView *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            P18PasscodeOverlayView *ss = weakSelf;
            if (!ss) return;
            [ss forwardDigitToHost:digit];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.60 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                P18PasscodeOverlayView *ss2 = weakSelf;
                if (ss2 && ss2.isSubmitting) {
                    ss2.isSubmitting = NO;
                    [ss2 syncFromHostLockViewAnimated:NO];
                }
            });
        });
    } else {
        [self forwardDigitToHost:digit];
        [self applyDotCount:MIN(4, curLen + 1) animated:YES];
    }
}

- (void)onKeyUp:(P18CircleKeyButton *)btn {
    [btn fadeHighlightUp];
}

- (void)onCancelOrDeleteTapped {
    SBDeviceLockView *lv = self.hostLockView;
    if (!lv) return;

    if (self.displayedCount > 0 && !self.isSubmitting) {
        NSUInteger beforeLen = [self currentHostPasscode].length;
        id keypad = [self keypadFromHost];
        SBDeviceLockEntryField *ef = [self entryFieldFromHost];
        if ([lv respondsToSelector:@selector(phonePadDeleteLastCharacter:)]) {
            [(SBDeviceLockViewWithKeypad *)lv phonePadDeleteLastCharacter:keypad];
        }
        if ([self currentHostPasscode].length == beforeLen && ef && [ef respondsToSelector:@selector(deleteLastCharacter)]) {
            [ef deleteLastCharacter];
        }
        if ([self currentHostPasscode].length == beforeLen && beforeLen > 0) {
            NSString *cur = [self currentHostPasscode];
            NSString *trimmed = [cur substringToIndex:(cur.length - 1)];
            if ([lv respondsToSelector:@selector(setPasscode:)]) {
                [lv setPasscode:trimmed];
            } else if (ef && [ef respondsToSelector:@selector(setStringValue:)]) {
                [ef setStringValue:trimmed];
            }
            if ([lv respondsToSelector:@selector(notifyDelegateThatPasscodeDidChange)]) {
                [lv notifyDelegateThatPasscodeDidChange];
            }
        }
        [self syncFromHostLockViewAnimated:NO];
    } else {
        if ([lv respondsToSelector:@selector(notifyDelegateThatCancelButtonWasPressed)]) {
            [lv notifyDelegateThatCancelButtonWasPressed];
        } else if ([lv respondsToSelector:@selector(deviceLockEntryFieldDidCancelEntry:)]) {
            [lv deviceLockEntryFieldDidCancelEntry:[self entryFieldFromHost]];
        } else {
            id del = [lv respondsToSelector:@selector(delegate)] ? [lv delegate] : nil;
            if (del && [del respondsToSelector:@selector(deviceLockViewCancelButtonPressed:)]) {
                [(id<P18DeviceLockDelegateFallback>)del deviceLockViewCancelButtonPressed:lv];
            }
        }
    }
}

- (void)onEmergencyTapped {
    SBDeviceLockView *lv = self.hostLockView;
    if (!lv) return;
    if ([lv respondsToSelector:@selector(notifyDelegateThatEmergencyCallButtonWasPressed)]) {
        [lv notifyDelegateThatEmergencyCallButtonWasPressed];
    } else {
        id del = [lv respondsToSelector:@selector(delegate)] ? [lv delegate] : nil;
        if (del && [del respondsToSelector:@selector(deviceLockViewEmergencyCallButtonPressed:)]) {
            [(id<P18DeviceLockDelegateFallback>)del deviceLockViewEmergencyCallButtonPressed:lv];
        }
    }
}

@end

static char kP18OverlayAssocKey;
static BOOL gP18InLayout = NO;

static P18PasscodeOverlayView *P18OverlayForLockView(UIView *lv, BOOL createIfMissing) {
    if (!lv || !P18IsNumericPasscodeLockView(lv)) return nil;
    P18PasscodeOverlayView *ov = objc_getAssociatedObject(lv, &kP18OverlayAssocKey);
    if (!ov && createIfMissing) {
        ov = [[P18PasscodeOverlayView alloc] initWithHostLockView:(SBDeviceLockView *)lv];
        objc_setAssociatedObject(lv, &kP18OverlayAssocKey, ov, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [lv addSubview:ov];
    }
    return ov;
}

static void P18StyleStockSubviewsAndBringOverlayFront(UIView *lv) {
    if (gP18InLayout || !lv) return;
    P18PasscodeOverlayView *ov = P18OverlayForLockView(lv, YES);
    if (!ov) return;
    gP18InLayout = YES;
    lv.clipsToBounds = NO;
    lv.backgroundColor = [UIColor clearColor];
    for (UIView *sub in lv.subviews) {
        if (sub != ov) {
            if (sub.alpha != 0.0f) sub.alpha = 0.0f;
            if (sub.userInteractionEnabled) sub.userInteractionEnabled = NO;
        }
    }
    if (!CGRectEqualToRect(ov.frame, lv.bounds)) {
        ov.frame = lv.bounds;
    }
    if (ov.alpha != 1.0f) ov.alpha = 1.0f;
    if (ov.hidden) ov.hidden = NO;
    if (lv.subviews.lastObject != ov) {
        [lv bringSubviewToFront:ov];
    }
    gP18InLayout = NO;
}

static void P18AttachAndActivateOverlayIfNeeded(UIView *lv) {
    if (!lv || !P18IsNumericPasscodeLockView(lv)) return;
    P18StyleStockSubviewsAndBringOverlayFront(lv);
    P18PasscodeOverlayView *ov = P18OverlayForLockView(lv, NO);
    if (ov) {
        [ov syncFromHostLockViewAnimated:NO];
        __weak P18PasscodeOverlayView *weakOv = ov;
        dispatch_async(dispatch_get_main_queue(), ^{
            P18PasscodeOverlayView *ss = weakOv;
            if (ss && ss.window) {
                [ss refreshWallpaperBlur];
            }
        });
    }
}

static void P18NotifyDismissedIfStillLocked(void) {
    Class acCls = NSClassFromString(@"SBAwayController");
    if (acCls && [acCls respondsToSelector:@selector(sharedAwayControllerIfExists)]) {
        SBAwayController *ac = [acCls sharedAwayControllerIfExists];
        if (ac && [ac respondsToSelector:@selector(isLocked)] && [ac isLocked]) {
            [[NSNotificationCenter defaultCenter] postNotificationName:@"LM18PasscodeDismissedNotification" object:nil];
        }
    }
}

// Hook ONLY the single base class SBDeviceLockView (NEVER duplicate hooks on parent + subclass!)
%hook SBDeviceLockView

- (void)didMoveToWindow {
    %orig;
    if (!P18IsNumericPasscodeLockView(self)) return;
    if (self.window) {
        __weak UIView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *ss = weakSelf;
            if (ss && ss.window) {
                P18AttachAndActivateOverlayIfNeeded(ss);
            }
        });
    } else {
        P18NotifyDismissedIfStillLocked();
    }
}

- (void)setHidden:(BOOL)hidden {
    %orig;
    if (!P18IsNumericPasscodeLockView(self)) return;
    if (!hidden && self.window) {
        __weak UIView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *ss = weakSelf;
            if (ss && ss.window && !ss.hidden) {
                P18AttachAndActivateOverlayIfNeeded(ss);
            }
        });
    } else if (hidden) {
        P18NotifyDismissedIfStillLocked();
    }
}

- (void)layoutSubviews {
    %orig;
    if (!P18IsNumericPasscodeLockView(self) || !self.window) return;
    P18StyleStockSubviewsAndBringOverlayFront(self);
    P18PasscodeOverlayView *ov = P18OverlayForLockView(self, NO);
    if (ov) {
        [ov syncStatusTextsFromHost];
    }
}

- (void)setPasscode:(NSString *)passcode {
    %orig;
    P18PasscodeOverlayView *ov = P18OverlayForLockView(self, NO);
    if (ov) {
        [ov syncFromHostLockViewAnimated:NO];
    }
}

- (void)setShowsEmergencyCallButton:(BOOL)shows {
    %orig;
    P18PasscodeOverlayView *ov = P18OverlayForLockView(self, NO);
    if (ov) {
        ov.emergencyButton.hidden = !shows;
    }
}

- (void)setStatusTitle:(NSString *)title {
    %orig;
    P18PasscodeOverlayView *ov = P18OverlayForLockView(self, NO);
    if (ov) {
        [ov syncStatusTextsFromHost];
    }
}

- (void)setStatusSubtitle:(NSString *)subtitle {
    %orig;
    P18PasscodeOverlayView *ov = P18OverlayForLockView(self, NO);
    if (ov) {
        [ov syncStatusTextsFromHost];
    }
}

- (void)deviceLockEntryFieldTextDidChange:(id)field {
    %orig;
    P18PasscodeOverlayView *ov = P18OverlayForLockView(self, NO);
    if (ov) {
        [ov syncFromHostLockViewAnimated:NO];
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
    if (!IOS18SuiteModuleEnabled(@"enableLockMusic")) return;
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if ([bundleID isEqualToString:@"com.apple.springboard"]) {
        %init(LM18SpringBoardHooks);
        LM18ReloadSuiteSoundPreference();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        LM18SuitePrefsChangedCallback,
                                        CFSTR("com.solidglass.ios18suite/prefsChanged"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        LM18TestReboundCallback,
                                        CFSTR("com.solidglass.ios18suite/testRebound"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        LM18Weather18UpdatedCallback,
                                        CFSTR("com.solidglass.weather18.updated"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    } else if ([bundleID isEqualToString:@"com.apple.mobiletimer"]) {
        LM18InstallClockAlarmShortcut();
    }
}

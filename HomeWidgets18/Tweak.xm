// HomeWidgets18 v1.0.0 — Modern iOS 18 Home Screen Widgets for iOS 6 (armv7 / iPhone 4S)
// - 5 native widgets: Weather (4x2 with 6-hour forecast & sunset + 2x2), Photo, Calendar, Battery, Music
// - Automatic icon-grid reflow on SBRootIconListView (zero SBIconListModel mutation -> zero crashes)
// - Long-press drag-to-move directly on Home Screen with snap preview & cross-page edge drag
// - Live reload via Darwin notification from Settings (no Respring required)
// - Target: iOS 6.0+ | ARC | Zero Obj-C literals | Zero iOS 7+ APIs

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Accelerate/Accelerate.h>
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <math.h>
#import <stdlib.h>

static NSString *const kHW18PrefsPath   = @"/var/mobile/Library/Preferences/com.solidglass.homewidgets18.plist";
static NSString *const kHW18PhotosDir   = @"/var/mobile/Library/Preferences/HomeWidgets18";
static NSString *const kHW18NotifyName  = @"com.solidglass.homewidgets18/changed";
static const NSInteger kHW18WidgetTagBase = 281800;
static const NSInteger kHW18SnapViewTag   = 281899;

// ============================================================================
// Private iOS 6 SpringBoard & Weather.framework Declarations
// ============================================================================
@interface SBIconListModel : NSObject
- (NSArray *)icons;
- (unsigned int)indexForIcon:(id)icon;
@end

@interface SBIconListView : UIView
- (SBIconListModel *)model;
- (CGPoint)originForIconAtX:(unsigned int)x Y:(unsigned int)y;
- (CGPoint)originForIconAtIndex:(int)index;
- (CGPoint)originForIcon:(id)icon;
- (void)layoutIconsNow;
- (void)setIconsNeedLayout;
- (id)iconAtPoint:(CGPoint)point index:(unsigned int *)index;
- (id)iconAtPoint:(CGPoint)point index:(unsigned int *)index proposedOrder:(int *)order grabbedIcon:(id)grabbedIcon;
@end

@interface SBIconView : UIView
- (id)icon;
@end

@interface SBIconScrollView : UIScrollView
@end

@interface SBIconListPageControl : UIPageControl
@end

@interface HW18ExtraPageView : UIView
@property (nonatomic, assign) NSInteger pageIndex;
@end

@implementation HW18ExtraPageView
@end

@interface SBSearchView : UIView
@end

@interface SBSearchController : NSObject
@end

@class HW18WeatherData;

@interface HW18TodayView : UIView
- (void)reloadPrefsAndRebuild;
- (void)refreshContentWithWeather:(HW18WeatherData *)weather;
@end

static NSString *const kHW18TodayPrefsPath  = @"/var/mobile/Library/Preferences/com.solidglass.todayview18.plist";
static NSString *const kHW18TodayNotifyName = @"com.solidglass.todayview18/changed";
static HW18TodayView *gHW18TodayView = nil;
static __weak UIView *gHW18SearchHostView = nil;
static __weak UIScrollView *gHW18IconScrollView = nil;
static UIImageView *gHW18TodayBlurView = nil;
static UIImage *gHW18CachedBlurredWallpaper = nil;
static NSArray *gHW18CachedSlideTargets = nil;
static __weak UIView *gHW18CachedSlideHost = nil;
static __weak HW18WeatherData *gHW18TodayLastWeather = nil;
static CGFloat gHW18LastTodayProgress = -1.0f;

static int gHW18TodayEnabledCached = -1;

static BOOL HW18TodayViewIsEnabled(void) {
    if (gHW18TodayEnabledCached < 0) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kHW18TodayPrefsPath];
        if (![d isKindOfClass:[NSDictionary class]]) {
            gHW18TodayEnabledCached = 1;
        } else {
            id en = [d objectForKey:@"enabled"];
            gHW18TodayEnabledCached = (en && [en respondsToSelector:@selector(boolValue)]) ? ([en boolValue] ? 1 : 0) : 1;
        }
    }
    return (gHW18TodayEnabledCached == 1);
}

@interface SBIconController : NSObject
+ (id)sharedInstance;
- (UIView *)contentView;
- (UIScrollView *)scrollView;
- (UIView *)dock;
- (UIView *)dockContainerView;
- (id)rootIconListAtIndex:(int)index;
- (id)currentRootIconList;
- (int)currentIconListIndex;
- (NSArray *)rootIconLists;
- (void)scrollToIconListAtIndex:(int)index animate:(BOOL)animate;
- (BOOL)isEditing;
@end

static BOOL HW18IsHomePageListView(UIView *v) {
    if (!v) return NO;
    NSString *cls = NSStringFromClass([v class]);
    // On iOS 6, Home Screen pages are strictly SBIconListView (NOT SBDockIconListView / SBFolderIconListView)
    if ([cls isEqualToString:@"SBIconListView"] || [cls isEqualToString:@"SBRootIconListView"]) {
        if (v.superview) {
            NSString *supCls = NSStringFromClass([v.superview class]);
            if ([supCls rangeOfString:@"Dock"].location != NSNotFound ||
                [supCls rangeOfString:@"Newsstand"].location != NSNotFound ||
                ([supCls rangeOfString:@"Folder"].location != NSNotFound &&
                 [supCls rangeOfString:@"Root"].location == NSNotFound)) {
                return NO;
            }
        }
        return YES;
    }
    return NO;
}

@interface SBApplicationController : NSObject
+ (id)sharedInstance;
- (id)applicationWithDisplayIdentifier:(NSString *)identifier;
@end

@interface SBUIController : NSObject
+ (id)sharedInstance;
- (void)activateApplicationAnimated:(id)app;
- (int)batteryCapacityAsPercentage;
- (int)curvedBatteryCapacityAsPercentage;
- (BOOL)isBatteryCharging;
- (BOOL)isOnAC;
@end

@interface SBMediaController : NSObject
+ (id)sharedInstance;
- (BOOL)isPlaying;
- (BOOL)hasTrack;
- (NSString *)nowPlayingTitle;
- (NSString *)nowPlayingArtist;
- (BOOL)togglePlayPause;
- (BOOL)changeTrack:(int)direction;
@end

@interface HW18WeatherDayForecast : NSObject
- (NSString *)high;
- (NSString *)low;
@end

@interface HW18WeatherHourlyForecast : NSObject
- (NSString *)time;
- (NSString *)detail;
- (int)conditionCode;
@end

@interface HW18WeatherCity : NSObject
- (NSString *)name;
- (NSString *)temperature;
- (int)conditionCode;
- (unsigned int)sunsetTime;
- (unsigned int)sunriseTime;
- (BOOL)isLocalWeatherCity;
- (NSArray *)dayForecasts;
- (NSArray *)hourlyForecasts;
- (void)setAutoUpdate:(BOOL)autoUpdate;
- (void)update;
@end

@interface HW18WeatherPreferences : NSObject
+ (id)sharedPreferences;
- (HW18WeatherCity *)localWeatherCity;
- (NSArray *)loadSavedCities;
- (HW18WeatherCity *)loadSavedCityAtIndex:(int)index;
@end

// ============================================================================
// Localization & Weather Data Helper (Weather.framework + Disk Fallback)
// ============================================================================
static BOOL HW18IsVietnamese(void) {
    NSArray *langs = [NSLocale preferredLanguages];
    if (langs && langs.count > 0) {
        NSString *first = [langs objectAtIndex:0];
        if ([first isKindOfClass:[NSString class]] && [first hasPrefix:@"vi"]) return YES;
    }
    return NO;
}

static NSInteger HW18NormalizeCelsius(NSInteger raw) {
    // Convert Fahrenheit values (> 45) automatically to Celsius
    if (raw > 45 && raw <= 135) {
        return (NSInteger)lround(((double)raw - 32.0) * 5.0 / 9.0);
    }
    return raw;
}

static NSString *HW18WeatherConditionText(int code) {
    BOOL vi = HW18IsVietnamese();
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

@interface HW18HourlySlot : NSObject
@property (nonatomic, copy) NSString *timeLabel;
@property (nonatomic, copy) NSString *tempLabel;
@property (nonatomic, assign) int condCode;
@property (nonatomic, assign) BOOL isSunset;
@property (nonatomic, assign) BOOL isSunrise;
@end

@implementation HW18HourlySlot
@end

@interface HW18WeatherData : NSObject
@property (nonatomic, assign) BOOL valid;
@property (nonatomic, copy) NSString *cityName;
@property (nonatomic, assign) BOOL isLocal;
@property (nonatomic, assign) NSInteger tempC;
@property (nonatomic, assign) NSInteger highC;
@property (nonatomic, assign) NSInteger lowC;
@property (nonatomic, assign) BOOL hasHiLo;
@property (nonatomic, assign) int condCode;
@property (nonatomic, assign) NSInteger sunsetHHMM;
@property (nonatomic, assign) NSInteger sunriseHHMM;
@property (nonatomic, strong) NSArray *hourlySlots; // 6 HW18HourlySlot items
@end

@implementation HW18WeatherData
@end

static HW18WeatherCity *gHW18TrackedCity = nil;
static CFAbsoluteTime gHW18LastWeatherReq = 0.0;

static NSInteger HW18ParseHHMM(id raw) {
    if (!raw) return -1;
    if ([raw isKindOfClass:[NSNumber class]]) {
        NSInteger v = [(NSNumber *)raw integerValue];
        if (v >= 0 && v <= 2359) return v;
    } else if ([raw isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)raw;
        NSRange colon = [s rangeOfString:@":"];
        if (colon.location != NSNotFound) {
            NSInteger hh = [[s substringToIndex:colon.location] integerValue];
            NSInteger mm = [[s substringFromIndex:(colon.location + 1)] integerValue];
            if (hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59) return hh * 100 + mm;
        } else if (s.length > 0) {
            NSInteger v = [s integerValue];
            if (v >= 0 && v <= 2359) return v;
        }
    }
    return -1;
}

static NSString *HW18FormatHourLabel(NSInteger hour24) {
    NSInteger h = ((hour24 % 24) + 24) % 24;
    if (HW18IsVietnamese()) {
        return [NSString stringWithFormat:@"%ld gi\u1edd", (long)h];
    }
    if (h == 0) return @"12AM";
    if (h < 12) return [NSString stringWithFormat:@"%ldAM", (long)h];
    if (h == 12) return @"12PM";
    return [NSString stringWithFormat:@"%ldPM", (long)(h - 12)];
}

static NSArray *HW18BuildSixHourlySlots(HW18WeatherData *wd, NSArray *rawHourly) {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *nowC = [cal components:(NSHourCalendarUnit | NSMinuteCalendarUnit) fromDate:[NSDate date]];
    NSInteger nowHour = nowC.hour;
    NSInteger nowMin = nowC.minute;

    // Collect parsed hourly entries if available (hour -> temp, condCode)
    NSMutableArray *parsed = [NSMutableArray array];
    if (rawHourly && rawHourly.count > 0) {
        for (id item in rawHourly) {
            NSString *tStr = nil;
            NSString *dStr = nil;
            int cc = wd.condCode;
            if ([item isKindOfClass:[NSDictionary class]]) {
                NSDictionary *d = (NSDictionary *)item;
                id to = [d objectForKey:@"Time"];
                if (!to) to = [d objectForKey:@"time"];
                if ([to isKindOfClass:[NSString class]]) tStr = (NSString *)to;
                else if ([to isKindOfClass:[NSNumber class]]) tStr = [(NSNumber *)to stringValue];
                id det = [d objectForKey:@"Detail"];
                if (!det) det = [d objectForKey:@"detail"];
                if (!det) det = [d objectForKey:@"Temperature"];
                if ([det isKindOfClass:[NSString class]]) dStr = (NSString *)det;
                else if ([det isKindOfClass:[NSNumber class]]) dStr = [(NSNumber *)det stringValue];
                id co = [d objectForKey:@"Condition"];
                if (!co) co = [d objectForKey:@"conditionCode"];
                if (co && [co respondsToSelector:@selector(intValue)]) cc = [co intValue];
            } else {
                @try {
                    if ([item respondsToSelector:@selector(time)]) tStr = [item time];
                    if ([item respondsToSelector:@selector(detail)]) dStr = [item detail];
                    if ([item respondsToSelector:@selector(conditionCode)]) cc = [item conditionCode];
                } @catch (NSException *e) {
                }
            }
            if (tStr.length > 0 && dStr.length > 0) {
                NSInteger hhmm = HW18ParseHHMM(tStr);
                NSInteger hh = (hhmm >= 100) ? (hhmm / 100) : [tStr integerValue];
                NSInteger tv = HW18NormalizeCelsius([dStr integerValue]);
                NSDictionary *entry = [NSDictionary dictionaryWithObjectsAndKeys:
                    [NSNumber numberWithInteger:(hh % 24)], @"h",
                    [NSNumber numberWithInteger:tv], @"t",
                    [NSNumber numberWithInt:cc], @"c",
                    nil];
                [parsed addObject:entry];
            }
        }
    }

    // Build 6 upcoming slots (inserting a golden Sunset/Sunrise slot if within the 6-hour window!)
    NSMutableArray *slots = [NSMutableArray array];
    NSInteger sunEventHHMM = -1;
    BOOL sunEventIsSunset = NO;
    NSInteger windowStartMin = nowHour * 60 + nowMin;
    NSInteger windowEndMin = windowStartMin + 6 * 60;

    if (wd.sunsetHHMM > 0) {
        NSInteger sm = (wd.sunsetHHMM / 100) * 60 + (wd.sunsetHHMM % 100);
        if (sm > windowStartMin + 15 && sm < windowEndMin) {
            sunEventHHMM = wd.sunsetHHMM;
            sunEventIsSunset = YES;
        }
    }
    if (sunEventHHMM < 0 && wd.sunriseHHMM > 0) {
        NSInteger rm = (wd.sunriseHHMM / 100) * 60 + (wd.sunriseHHMM % 100);
        if (rm > windowStartMin + 15 && rm < windowEndMin) {
            sunEventHHMM = wd.sunriseHHMM;
            sunEventIsSunset = NO;
        }
    }

    NSInteger hi = wd.hasHiLo ? wd.highC : (wd.tempC + 2);
    NSInteger lo = wd.hasHiLo ? wd.lowC : (wd.tempC - 3);
    if (hi < wd.tempC) hi = wd.tempC;
    if (lo > wd.tempC) lo = wd.tempC;

    BOOL insertedSun = NO;
    for (NSInteger i = 1; i <= 7 && (NSInteger)slots.count < 6; i++) {
        NSInteger h = (nowHour + i) % 24;
        NSInteger prevAbsMin = (nowHour + i - 1) * 60 + ((i == 1) ? nowMin : 0);
        NSInteger curAbsMin  = (nowHour + i) * 60;

        // Estimate temp for hour h (use real hourly data if found, else smooth diurnal curve)
        NSInteger slotTemp = wd.tempC;
        int slotCode = wd.condCode;
        BOOL foundParsed = NO;
        for (NSDictionary *p in parsed) {
            if ([(NSNumber *)[p objectForKey:@"h"] integerValue] == h) {
                slotTemp = [(NSNumber *)[p objectForKey:@"t"] integerValue];
                slotCode = [(NSNumber *)[p objectForKey:@"c"] intValue];
                foundParsed = YES;
                break;
            }
        }
        if (!foundParsed) {
            // Smooth diurnal interpolation peaking around 14:00 and coolest around 04:00
            double phaseNow = cos(((double)nowHour - 14.0) * M_PI / 12.0);
            double phaseH   = cos(((double)h - 14.0) * M_PI / 12.0);
            double span = (double)(hi - lo) * 0.5;
            double delta = (phaseH - phaseNow) * span;
            slotTemp = (NSInteger)lround((double)wd.tempC + delta);
            if (slotTemp > hi) slotTemp = hi;
            if (slotTemp < lo) slotTemp = lo;
        }

        // Insert sunset/sunrise event slot right before the next hour when it occurs between prevAbsMin..curAbsMin
        if (!insertedSun && sunEventHHMM > 0 && (NSInteger)slots.count < 6) {
            NSInteger evMin = (sunEventHHMM / 100) * 60 + (sunEventHHMM % 100);
            if (evMin >= prevAbsMin && evMin <= curAbsMin) {
                HW18HourlySlot *sunSlot = [[HW18HourlySlot alloc] init];
                sunSlot.timeLabel = [NSString stringWithFormat:@"%02ld:%02ld", (long)(sunEventHHMM / 100), (long)(sunEventHHMM % 100)];
                sunSlot.tempLabel = [NSString stringWithFormat:@"%ld\u00b0", (long)slotTemp];
                sunSlot.condCode = slotCode;
                sunSlot.isSunset = sunEventIsSunset;
                sunSlot.isSunrise = !sunEventIsSunset;
                [slots addObject:sunSlot];
                insertedSun = YES;
                if ((NSInteger)slots.count >= 6) break;
            }
        }

        HW18HourlySlot *slot = [[HW18HourlySlot alloc] init];
        slot.timeLabel = HW18FormatHourLabel(h);
        slot.tempLabel = [NSString stringWithFormat:@"%ld\u00b0", (long)slotTemp];
        slot.condCode = slotCode;
        [slots addObject:slot];
    }
    return slots;
}

static BOOL HW18FillFromCityDict(NSDictionary *dict, HW18WeatherData *wd) {
    if (![dict isKindOfClass:[NSDictionary class]]) return NO;
    id rawTemp = [dict objectForKey:@"Temperature"];
    if (!rawTemp) rawTemp = [dict objectForKey:@"temperature"];
    if (!rawTemp || ![rawTemp respondsToSelector:@selector(integerValue)]) return NO;
    NSString *s = [rawTemp isKindOfClass:[NSString class]] ? (NSString *)rawTemp : [rawTemp stringValue];
    if (s.length == 0) return NO;
    NSInteger tInt = [s integerValue];
    if (tInt == 0 && ![s hasPrefix:@"0"]) return NO;

    wd.valid = YES;
    wd.tempC = HW18NormalizeCelsius(tInt);
    NSString *name = [dict objectForKey:@"Name"];
    if (!name) name = [dict objectForKey:@"name"];
    wd.cityName = (name.length > 0) ? name : (HW18IsVietnamese() ? @"V\u1ecb tr\u00ed c\u1ee7a t\u00f4i" : @"My Location");
    id locFlag = [dict objectForKey:@"IsLocalWeather"];
    wd.isLocal = (locFlag && [locFlag respondsToSelector:@selector(boolValue)]) ? [locFlag boolValue] : YES;

    id condObj = [dict objectForKey:@"Condition"];
    if (!condObj) condObj = [dict objectForKey:@"ConditionCode"];
    if (!condObj) condObj = [dict objectForKey:@"BigIcon"];
    wd.condCode = (condObj && [condObj respondsToSelector:@selector(intValue)]) ? [condObj intValue] : 26;

    wd.sunsetHHMM = HW18ParseHHMM([dict objectForKey:@"SunsetTime"]);
    wd.sunriseHHMM = HW18ParseHHMM([dict objectForKey:@"SunriseTime"]);

    id forecasts = [dict objectForKey:@"DayForecasts"];
    if ([forecasts isKindOfClass:[NSArray class]] && [(NSArray *)forecasts count] > 0) {
        id d0 = [(NSArray *)forecasts objectAtIndex:0];
        if ([d0 isKindOfClass:[NSDictionary class]]) {
            id hObj = [(NSDictionary *)d0 objectForKey:@"High"];
            id lObj = [(NSDictionary *)d0 objectForKey:@"Low"];
            if (hObj && lObj && [hObj respondsToSelector:@selector(integerValue)] && [lObj respondsToSelector:@selector(integerValue)]) {
                wd.highC = HW18NormalizeCelsius([hObj integerValue]);
                wd.lowC  = HW18NormalizeCelsius([lObj integerValue]);
                wd.hasHiLo = YES;
            }
        }
    }

    NSArray *rawHourly = nil;
    id hf = [dict objectForKey:@"HourlyForecasts"];
    if ([hf isKindOfClass:[NSArray class]]) rawHourly = (NSArray *)hf;
    wd.hourlySlots = HW18BuildSixHourlySlots(wd, rawHourly);
    return YES;
}

static BOOL HW18FillFromCityObj(HW18WeatherCity *city, HW18WeatherData *wd) {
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
    NSInteger tInt = [rawTemp integerValue];
    if (tInt == 0 && ![rawTemp hasPrefix:@"0"]) return NO;

    wd.valid = YES;
    wd.tempC = HW18NormalizeCelsius(tInt);
    @try {
        NSString *nm = [city respondsToSelector:@selector(name)] ? [city name] : nil;
        wd.cityName = (nm.length > 0) ? nm : (HW18IsVietnamese() ? @"V\u1ecb tr\u00ed c\u1ee7a t\u00f4i" : @"My Location");
        wd.isLocal = [city respondsToSelector:@selector(isLocalWeatherCity)] ? [city isLocalWeatherCity] : YES;
        wd.condCode = [city respondsToSelector:@selector(conditionCode)] ? [city conditionCode] : 26;
        if ([city respondsToSelector:@selector(sunsetTime)]) {
            unsigned int ss = [city sunsetTime];
            if (ss > 0 && ss <= 2359) wd.sunsetHHMM = (NSInteger)ss;
        }
        if ([city respondsToSelector:@selector(sunriseTime)]) {
            unsigned int sr = [city sunriseTime];
            if (sr > 0 && sr <= 2359) wd.sunriseHHMM = (NSInteger)sr;
        }
        if ([city respondsToSelector:@selector(dayForecasts)]) {
            NSArray *days = [city dayForecasts];
            if (days && days.count > 0) {
                HW18WeatherDayForecast *today = [days objectAtIndex:0];
                NSString *h = [today respondsToSelector:@selector(high)] ? [today high] : nil;
                NSString *l = [today respondsToSelector:@selector(low)] ? [today low] : nil;
                if (h.length > 0 && l.length > 0) {
                    wd.highC = HW18NormalizeCelsius([h integerValue]);
                    wd.lowC  = HW18NormalizeCelsius([l integerValue]);
                    wd.hasHiLo = YES;
                }
            }
        }
        NSArray *rawHourly = [city respondsToSelector:@selector(hourlyForecasts)] ? [city hourlyForecasts] : nil;
        wd.hourlySlots = HW18BuildSixHourlySlots(wd, rawHourly);
    } @catch (NSException *e) {
    }
    return YES;
}

static int HW18YahooCodeFromWMO(int wmo, BOOL isNight) {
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

static NSInteger HW18ParseIsoHHMM(NSString *iso) {
    if (![iso isKindOfClass:[NSString class]] || iso.length < 16) return -1;
    NSInteger hh = [[iso substringWithRange:NSMakeRange(11, 2)] integerValue];
    NSInteger mm = [[iso substringWithRange:NSMakeRange(14, 2)] integerValue];
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return -1;
    return hh * 100 + mm;
}

static BOOL gHW18OpenMeteoInFlight = NO;
static CFAbsoluteTime gHW18OpenMeteoLastTry = 0.0;

static void HW18RefreshOpenMeteoSharedCacheIfNeeded(NSDictionary *existing) {
    NSTimeInterval nowEpoch = [[NSDate date] timeIntervalSince1970];
    double updatedAt = ([existing isKindOfClass:[NSDictionary class]] && [[existing objectForKey:@"updatedAt"] isKindOfClass:[NSNumber class]])
        ? [[existing objectForKey:@"updatedAt"] doubleValue] : 0.0;
    if (existing && (nowEpoch - updatedAt) < 900.0) return;
    CFAbsoluteTime monoNow = CFAbsoluteTimeGetCurrent();
    if (gHW18OpenMeteoInFlight || (monoNow - gHW18OpenMeteoLastTry) < 60.0) return;
    gHW18OpenMeteoInFlight = YES;
    gHW18OpenMeteoLastTry = monoNow;

    double lat = 21.0285;
    double lon = 105.8542;
    NSString *cityName = HW18IsVietnamese() ? @"H\u00e0 N\u1ed9i" : @"Hanoi";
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
                            int condCode = HW18YahooCodeFromWMO(curWmo, isNight);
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
                                    NSInteger sr = HW18ParseIsoHHMM([srs objectAtIndex:0]);
                                    if (sr >= 0) srHHMM = sr;
                                }
                                if ([sss isKindOfClass:[NSArray class]] && sss.count > 0) {
                                    NSInteger ss = HW18ParseIsoHHMM([sss objectAtIndex:0]);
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
                                            [NSNumber numberWithInt:HW18YahooCodeFromWMO(hwmo, hNight)], @"condCode",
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
            gHW18OpenMeteoInFlight = NO;
            if (payload) {
                [payload writeToFile:@"/var/mobile/Library/Preferences/com.solidglass.weather18.live.plist" atomically:YES];
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                     CFSTR("com.solidglass.weather18.updated"),
                                                     NULL, NULL, true);
            }
        });
    });
}

static HW18WeatherData *HW18LoadWeatherData(void) {
    HW18WeatherData *wd = [[HW18WeatherData alloc] init];
    wd.condCode = 26;
    wd.sunsetHHMM = -1;
    wd.sunriseHHMM = -1;

    // 0. Priority 1: Shared Weather18 Open-Meteo live cache (100% synced with Weather18 & Lock Screen!)
    NSDictionary *w18 = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.solidglass.weather18.live.plist"];
    HW18RefreshOpenMeteoSharedCacheIfNeeded(w18);
    if ([w18 isKindOfClass:[NSDictionary class]]) {
        NSNumber *tN = [w18 objectForKey:@"tempC"];
        if ([tN isKindOfClass:[NSNumber class]]) {
            BOOL useC = YES;
            id cObj = [w18 objectForKey:@"useCelsius"];
            if ([cObj respondsToSelector:@selector(boolValue)]) useC = [cObj boolValue];

            wd.valid = YES;
            NSString *cn = [w18 objectForKey:@"cityName"];
            wd.cityName = ([cn isKindOfClass:[NSString class]] && cn.length > 0)
                ? cn : (HW18IsVietnamese() ? @"V\u1ecb tr\u00ed c\u1ee7a t\u00f4i" : @"My Location");
            id locObj = [w18 objectForKey:@"isLocal"];
            wd.isLocal = [locObj respondsToSelector:@selector(boolValue)] ? [locObj boolValue] : NO;

            NSInteger tVal = [tN integerValue];
            if (!useC) tVal = (NSInteger)lround((double)tVal * 9.0 / 5.0 + 32.0);
            wd.tempC = tVal;

            NSNumber *hiN = [w18 objectForKey:@"highC"];
            NSNumber *loN = [w18 objectForKey:@"lowC"];
            if ([hiN isKindOfClass:[NSNumber class]] && [loN isKindOfClass:[NSNumber class]]) {
                NSInteger hVal = [hiN integerValue];
                NSInteger lVal = [loN integerValue];
                if (!useC) {
                    hVal = (NSInteger)lround((double)hVal * 9.0 / 5.0 + 32.0);
                    lVal = (NSInteger)lround((double)lVal * 9.0 / 5.0 + 32.0);
                }
                wd.highC = hVal;
                wd.lowC = lVal;
                wd.hasHiLo = YES;
            }
            NSNumber *ccN = [w18 objectForKey:@"condCode"];
            wd.condCode = [ccN isKindOfClass:[NSNumber class]] ? [ccN intValue] : 30;
            NSNumber *srN = [w18 objectForKey:@"sunriseHHMM"];
            NSNumber *ssN = [w18 objectForKey:@"sunsetHHMM"];
            if ([srN isKindOfClass:[NSNumber class]]) wd.sunriseHHMM = [srN integerValue];
            if ([ssN isKindOfClass:[NSNumber class]]) wd.sunsetHHMM = [ssN integerValue];

            NSArray *rawSlots = [w18 objectForKey:@"hourlySlots"];
            if ([rawSlots isKindOfClass:[NSArray class]] && rawSlots.count > 0) {
                NSMutableArray *built = [NSMutableArray array];
                for (NSUInteger i = 0; i < rawSlots.count && built.count < 6; i++) {
                    NSDictionary *sd = [rawSlots objectAtIndex:i];
                    if (![sd isKindOfClass:[NSDictionary class]]) continue;
                    HW18HourlySlot *slot = [[HW18HourlySlot alloc] init];
                    BOOL isSR = [[sd objectForKey:@"isSunrise"] boolValue];
                    BOOL isSS = [[sd objectForKey:@"isSunset"] boolValue];
                    slot.isSunrise = isSR;
                    slot.isSunset = isSS;
                    slot.condCode = [[sd objectForKey:@"condCode"] intValue];
                    if (isSR || isSS) {
                        NSString *lbl = [sd objectForKey:@"label"];
                        slot.timeLabel = ([lbl isKindOfClass:[NSString class]] && lbl.length > 0) ? lbl : @"--:--";
                        NSInteger st = [[sd objectForKey:@"tempC"] integerValue];
                        if (!useC) st = (NSInteger)lround((double)st * 9.0 / 5.0 + 32.0);
                        slot.tempLabel = [NSString stringWithFormat:@"%ld\u00b0", (long)st];
                    } else {
                        NSInteger h24 = [[sd objectForKey:@"hour24"] integerValue];
                        slot.timeLabel = (h24 >= 0 && h24 <= 23) ? HW18FormatHourLabel(h24) : ([sd objectForKey:@"label"] ? [sd objectForKey:@"label"] : @"--");
                        NSInteger st = [[sd objectForKey:@"tempC"] integerValue];
                        if (!useC) st = (NSInteger)lround((double)st * 9.0 / 5.0 + 32.0);
                        slot.tempLabel = [NSString stringWithFormat:@"%ld\u00b0", (long)st];
                    }
                    [built addObject:slot];
                }
                if (built.count > 0) {
                    wd.hourlySlots = built;
                    return wd;
                }
            }
            wd.hourlySlots = HW18BuildSixHourlySlots(wd, nil);
            return wd;
        }
    }

    static BOOL triedDlopen = NO;
    if (!triedDlopen) {
        triedDlopen = YES;
        dlopen("/System/Library/PrivateFrameworks/Weather.framework/Weather", RTLD_LAZY);
    }

    Class prefsCls = NSClassFromString(@"WeatherPreferences");
    if (prefsCls && [prefsCls respondsToSelector:@selector(sharedPreferences)]) {
        @try {
            HW18WeatherPreferences *prefs = [prefsCls sharedPreferences];
            if (prefs && !gHW18TrackedCity) {
                HW18WeatherCity *c = nil;
                if ([prefs respondsToSelector:@selector(localWeatherCity)]) c = [prefs localWeatherCity];
                if (!c && [prefs respondsToSelector:@selector(loadSavedCities)]) {
                    NSArray *cities = [prefs loadSavedCities];
                    if (cities && cities.count > 0) c = [cities objectAtIndex:0];
                }
                if (!c && [prefs respondsToSelector:@selector(loadSavedCityAtIndex:)]) {
                    c = [prefs loadSavedCityAtIndex:0];
                }
                gHW18TrackedCity = c;
            }
            CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
            if (gHW18TrackedCity && (now - gHW18LastWeatherReq > 600.0)) {
                gHW18LastWeatherReq = now;
                if ([gHW18TrackedCity respondsToSelector:@selector(setAutoUpdate:)]) [gHW18TrackedCity setAutoUpdate:YES];
                if ([gHW18TrackedCity respondsToSelector:@selector(update)]) [gHW18TrackedCity update];
            }
            if (gHW18TrackedCity && HW18FillFromCityObj(gHW18TrackedCity, wd)) return wd;
            if (prefs && [prefs respondsToSelector:@selector(loadSavedCities)]) {
                for (id c in [prefs loadSavedCities]) {
                    if (HW18FillFromCityObj((HW18WeatherCity *)c, wd)) {
                        gHW18TrackedCity = (HW18WeatherCity *)c;
                        return wd;
                    }
                }
            }
        } @catch (NSException *e) {
        }
    }

    @try {
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.apple.weather.plist"];
        if (plist) {
            id localW = [plist objectForKey:@"LocalWeather"];
            if ([localW isKindOfClass:[NSDictionary class]] && HW18FillFromCityDict((NSDictionary *)localW, wd)) {
                return wd;
            }
            id cities = [plist objectForKey:@"Cities"];
            if ([cities isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray *)cities) {
                    if ([item isKindOfClass:[NSDictionary class]] && HW18FillFromCityDict((NSDictionary *)item, wd)) {
                        return wd;
                    }
                }
            }
        }
    } @catch (NSException *e) {
    }

    wd.cityName = HW18IsVietnamese() ? @"Th\u1eddi ti\u1ebft" : @"Weather";
    wd.tempC = 22;
    wd.highC = 24;
    wd.lowC = 18;
    wd.hasHiLo = NO;
    wd.hourlySlots = HW18BuildSixHourlySlots(wd, nil);
    return wd;
}

// ============================================================================
// Crisp Retina @2x CoreGraphics Vector Icons (Weather, GPS, Sunset, Music, Battery)
// ============================================================================
static UIImage *HW18GPSArrowImage(UIColor *tint) {
    UIColor *c = tint ? tint : [UIColor whiteColor];
    CGSize sz = CGSizeMake(11.0f, 11.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [c setFill];
    CGContextMoveToPoint(ctx, 1.0f, 5.2f);
    CGContextAddLineToPoint(ctx, 10.0f, 1.2f);
    CGContextAddLineToPoint(ctx, 6.2f, 10.0f);
    CGContextAddLineToPoint(ctx, 5.1f, 6.1f);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *HW18WeatherIcon(int code, BOOL isSunset, BOOL isSunrise, UIColor *tint) {
    UIColor *c = tint ? tint : [UIColor whiteColor];
    CGSize sz = CGSizeMake(22.0f, 18.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    if (isSunset || isSunrise) {
        UIColor *gold = [UIColor colorWithRed:1.0f green:0.82f blue:0.20f alpha:1.0f];
        // Horizon line
        [c setStroke];
        CGContextSetLineWidth(ctx, 1.5f);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextMoveToPoint(ctx, 2.5f, 14.2f);
        CGContextAddLineToPoint(ctx, 19.5f, 14.2f);
        CGContextStrokePath(ctx);

        // Rising/setting half sun
        [gold setFill];
        [gold setStroke];
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, CGRectMake(0.0f, 0.0f, 22.0f, 13.6f));
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6.5f, 9.2f, 9.0f, 9.0f)] fill];
        CGContextSetLineWidth(ctx, 1.3f);
        CGFloat rayAngles[5] = { (CGFloat)(M_PI * 1.08), (CGFloat)(M_PI * 1.28), (CGFloat)(M_PI * 1.50), (CGFloat)(M_PI * 1.72), (CGFloat)(M_PI * 1.92) };
        for (int i = 0; i < 5; i++) {
            CGFloat a = rayAngles[i];
            CGContextMoveToPoint(ctx, 11.0f + 5.8f * cosf(a), 13.7f + 5.8f * sinf(a));
            CGContextAddLineToPoint(ctx, 11.0f + 7.6f * cosf(a), 13.7f + 7.6f * sinf(a));
        }
        CGContextStrokePath(ctx);
        CGContextRestoreGState(ctx);

        // Tiny down/up arrow above sun
        [[c colorWithAlphaComponent:0.90f] setStroke];
        CGContextSetLineWidth(ctx, 1.3f);
        CGContextMoveToPoint(ctx, 11.0f, 1.5f);
        CGContextAddLineToPoint(ctx, 11.0f, 5.2f);
        if (isSunset) {
            CGContextMoveToPoint(ctx, 9.2f, 3.6f);
            CGContextAddLineToPoint(ctx, 11.0f, 5.4f);
            CGContextAddLineToPoint(ctx, 12.8f, 3.6f);
        } else {
            CGContextMoveToPoint(ctx, 9.2f, 3.2f);
            CGContextAddLineToPoint(ctx, 11.0f, 1.4f);
            CGContextAddLineToPoint(ctx, 12.8f, 3.2f);
        }
        CGContextStrokePath(ctx);
    } else {
        BOOL isRain = ((code >= 5 && code <= 18) || code == 35 || (code >= 37 && code <= 47));
        BOOL isSunny = (code == 32 || code == 34 || code == 36);
        BOOL isNight = (code == 31 || code == 33 || code == 29);

        if (isSunny) {
            UIColor *sunCol = [UIColor colorWithRed:1.0f green:0.84f blue:0.22f alpha:1.0f];
            [sunCol setFill];
            [sunCol setStroke];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6.5f, 4.5f, 9.0f, 9.0f)] fill];
            CGContextSetLineWidth(ctx, 1.4f);
            CGContextSetLineCap(ctx, kCGLineCapRound);
            for (int i = 0; i < 8; i++) {
                double a = (double)i * (M_PI / 4.0);
                CGContextMoveToPoint(ctx, 11.0f + (CGFloat)(5.8 * cos(a)), 9.0f + (CGFloat)(5.8 * sin(a)));
                CGContextAddLineToPoint(ctx, 11.0f + (CGFloat)(7.6 * cos(a)), 9.0f + (CGFloat)(7.6 * sin(a)));
            }
            CGContextStrokePath(ctx);
        } else if (isNight) {
            [c setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(5.5f, 3.0f, 11.0f, 11.0f)] fill];
            CGContextSetBlendMode(ctx, kCGBlendModeClear);
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.2f, 1.8f, 10.0f, 10.0f)] fill];
        } else {
            [c setFill];
            CGFloat cy = isRain ? 0.0f : 2.2f;
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6.8f, 2.0f + cy, 7.6f, 7.6f)] fill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.4f, 4.8f + cy, 6.2f, 6.2f)] fill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(11.6f, 5.2f + cy, 6.2f, 5.8f)] fill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(5.2f, 6.4f + cy, 10.8f, 4.6f) cornerRadius:2.3f] fill];
            if (isRain) {
                [[UIColor colorWithRed:0.55f green:0.84f blue:1.0f alpha:1.0f] setStroke];
                CGContextSetLineWidth(ctx, 1.4f);
                CGContextSetLineCap(ctx, kCGLineCapRound);
                CGFloat xs[3] = { 7.2f, 11.0f, 14.8f };
                for (int i = 0; i < 3; i++) {
                    CGContextMoveToPoint(ctx, xs[i], 12.6f);
                    CGContextAddLineToPoint(ctx, xs[i] - 1.0f, 16.0f);
                }
                CGContextStrokePath(ctx);
            }
        }
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *HW18BatteryRingImage(int pct, BOOL charging, int kind, CGFloat side, UIColor *ringCol, UIColor *trackCol, UIColor *glyphCol, UIColor *cutoutCol) {
    // kind: -1 = empty placeholder ring, 0 = iPhone, 1 = AirPods / Bluetooth audio
    CGSize sz = CGSizeMake(side, side);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat lineW = MAX(4.4f, side * 0.098f);
    CGFloat radius = (side - lineW) * 0.5f - 1.5f;
    CGPoint center = CGPointMake(side * 0.5f, side * 0.5f);

    CGContextSetLineWidth(ctx, lineW);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    [trackCol setStroke];
    CGContextAddArc(ctx, center.x, center.y, radius, 0.0f, (CGFloat)(M_PI * 2.0), 0);
    CGContextStrokePath(ctx);

    if (kind >= 0) {
        float frac = MAX(0.03f, MIN(1.0f, (float)pct / 100.0f));
        CGFloat startA = (CGFloat)(-M_PI_2);
        CGFloat endA   = startA + (CGFloat)(M_PI * 2.0 * frac);
        [ringCol setStroke];
        CGContextAddArc(ctx, center.x, center.y, radius, startA, endA, 0);
        CGContextStrokePath(ctx);

        if (kind == 0) {
            // Crisp iOS 18 iPhone glyph centered inside ring
            [glyphCol setStroke];
            [glyphCol setFill];
            CGFloat pw = side * 0.25f;
            CGFloat ph = side * 0.40f;
            CGRect pr = CGRectMake(center.x - pw * 0.5f, center.y - ph * 0.5f, pw, ph);
            UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:pr cornerRadius:2.4f];
            body.lineWidth = 1.65f;
            [body stroke];
            // Subtle top notch/speaker + bottom home indicator
            CGFloat spW = pw * 0.36f;
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(center.x - spW * 0.5f, pr.origin.y + 2.3f, spW, 1.3f) cornerRadius:0.65f] fill];
            CGFloat hbW = pw * 0.44f;
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(center.x - hbW * 0.5f, CGRectGetMaxY(pr) - 3.3f, hbW, 1.2f) cornerRadius:0.6f] fill];
        } else {
            // Crisp iOS 18 AirPods pair glyph centered inside ring
            [glyphCol setFill];
            CGFloat cx = center.x;
            CGFloat cy = center.y;
            CGFloat headR = side * 0.088f;
            CGFloat stemW = MAX(2.2f, side * 0.055f);
            CGFloat stemH = side * 0.19f;
            // Left earbud head + stem
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - headR * 2.25f, cy - headR * 1.45f, headR * 2.0f, headR * 1.85f)] fill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - headR * 1.15f, cy - headR * 0.45f, stemW, stemH) cornerRadius:stemW * 0.45f] fill];
            // Right earbud head + stem
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx + headR * 0.25f, cy - headR * 1.45f, headR * 2.0f, headR * 1.85f)] fill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx + headR * 1.15f - stemW, cy - headR * 0.45f, stemW, stemH) cornerRadius:stemW * 0.45f] fill];
        }

        // Subtle charging lightning badge tucked cleanly at top of ring when charging
        if (charging) {
            CGFloat bx = center.x;
            CGFloat by = center.y - radius;
            CGFloat s = MAX(4.2f, side * 0.115f);
            if (cutoutCol) {
                [cutoutCol setFill];
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(bx - s * 1.05f, by - s * 1.05f, s * 2.1f, s * 2.1f)] fill];
            }
            [ringCol setFill];
            CGContextMoveToPoint(ctx, bx + s * 0.12f, by - s * 0.95f);
            CGContextAddLineToPoint(ctx, bx - s * 0.58f, by + s * 0.08f);
            CGContextAddLineToPoint(ctx, bx - s * 0.04f, by + s * 0.08f);
            CGContextAddLineToPoint(ctx, bx - s * 0.18f, by + s * 0.95f);
            CGContextAddLineToPoint(ctx, bx + s * 0.58f, by - s * 0.08f);
            CGContextAddLineToPoint(ctx, bx + s * 0.04f, by - s * 0.08f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static NSArray *HW18CollectBatteryDevices(void) {
    // Returns array of NSDictionary: { "pct": NSNumber, "charging": NSNumber, "kind": NSNumber (0=iPhone, 1=BT) }
    NSMutableArray *list = [NSMutableArray array];

    int pct = -1;
    BOOL charging = NO;
    Class uiCls = NSClassFromString(@"SBUIController");
    if (uiCls && [uiCls respondsToSelector:@selector(sharedInstance)]) {
        SBUIController *uic = [uiCls sharedInstance];
        if ([uic respondsToSelector:@selector(batteryCapacityAsPercentage)]) {
            int p = [uic batteryCapacityAsPercentage];
            if (p >= 0 && p <= 100) pct = p;
        }
        if (pct < 0 && [uic respondsToSelector:@selector(curvedBatteryCapacityAsPercentage)]) {
            int p = [uic curvedBatteryCapacityAsPercentage];
            if (p >= 0 && p <= 100) pct = p;
        }
        if ([uic respondsToSelector:@selector(isBatteryCharging)]) charging = [uic isBatteryCharging];
        else if ([uic respondsToSelector:@selector(isOnAC)]) charging = [uic isOnAC];
    }
    UIDevice *dev = [UIDevice currentDevice];
    dev.batteryMonitoringEnabled = YES;
    if (pct < 0) pct = (dev.batteryLevel >= 0.0f) ? (int)lroundf(dev.batteryLevel * 100.0f) : 100;
    if (!charging) charging = (dev.batteryState == UIDeviceBatteryStateCharging || dev.batteryState == UIDeviceBatteryStateFull);
    pct = MAX(0, MIN(100, pct));

    NSDictionary *phoneEntry = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInt:pct], @"pct",
        [NSNumber numberWithBool:charging], @"charging",
        [NSNumber numberWithInt:0], @"kind",
        nil];
    [list addObject:phoneEntry];

    // Also inspect connected Bluetooth audio devices reporting battery level (AirPods / headsets)
    static BOOL triedBTDlopen = NO;
    if (!triedBTDlopen) {
        triedBTDlopen = YES;
        dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
    }
    Class btCls = NSClassFromString(@"BluetoothManager");
    if (btCls && [btCls respondsToSelector:@selector(sharedInstance)]) {
        @try {
            id btMgr = ((id (*)(id, SEL))objc_msgSend)(btCls, @selector(sharedInstance));
            SEL connSel = NSSelectorFromString(@"connectedDevices");
            if (btMgr && [btMgr respondsToSelector:connSel]) {
                NSArray *devs = ((id (*)(id, SEL))objc_msgSend)(btMgr, connSel);
                SEL supSel = NSSelectorFromString(@"supportsBatteryLevel");
                SEL lvlSel = NSSelectorFromString(@"batteryLevel");
                for (id btDev in devs) {
                    if (list.count >= 4) break;
                    if (![btDev respondsToSelector:supSel] || ![btDev respondsToSelector:lvlSel]) continue;
                    BOOL supports = ((BOOL (*)(id, SEL))objc_msgSend)(btDev, supSel);
                    if (!supports) continue;
                    int btPct = ((int (*)(id, SEL))objc_msgSend)(btDev, lvlSel);
                    if (btPct >= 0 && btPct <= 100) {
                        NSDictionary *btEntry = [NSDictionary dictionaryWithObjectsAndKeys:
                            [NSNumber numberWithInt:btPct], @"pct",
                            [NSNumber numberWithBool:NO], @"charging",
                            [NSNumber numberWithInt:1], @"kind",
                            nil];
                        [list addObject:btEntry];
                    }
                }
            }
        } @catch (NSException *e) {
        }
    }
    return list;
}

static UIImage *HW18CalendarGridImage(CGSize sz, UIColor *textCol, UIColor *mutedCol) {
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *now = [NSDate date];
    NSDateComponents *dc = [cal components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:now];
    NSInteger today = dc.day;

    NSDateComponents *firstC = [[NSDateComponents alloc] init];
    firstC.year = dc.year;
    firstC.month = dc.month;
    firstC.day = 1;
    NSDate *firstDate = [cal dateFromComponents:firstC];
    NSDateComponents *wdC = [cal components:NSWeekdayCalendarUnit fromDate:firstDate];
    // Convert Sunday=1..Saturday=7 -> Monday=0..Sunday=6
    NSInteger startOffset = (wdC.weekday + 5) % 7;
    NSRange daysRange = [cal rangeOfUnit:NSDayCalendarUnit inUnit:NSMonthCalendarUnit forDate:now];
    NSInteger numDays = (NSInteger)daysRange.length;

    NSArray *headers = HW18IsVietnamese()
        ? [NSArray arrayWithObjects:@"T2", @"T3", @"T4", @"T5", @"T6", @"T7", @"CN", nil]
        : [NSArray arrayWithObjects:@"M", @"T", @"W", @"T", @"F", @"S", @"S", nil];

    CGFloat colW = sz.width / 7.0f;
    CGFloat rowH = sz.height / 7.0f;
    UIFont *hdrFont = [UIFont fontWithName:@"HelveticaNeue-Bold" size:8.0f];
    if (!hdrFont) hdrFont = [UIFont boldSystemFontOfSize:8.0f];
    UIFont *dayFont = [UIFont fontWithName:@"HelveticaNeue-Medium" size:9.5f];
    if (!dayFont) dayFont = [UIFont systemFontOfSize:9.5f];
    UIFont *dayBold = [UIFont fontWithName:@"HelveticaNeue-Bold" size:9.5f];
    if (!dayBold) dayBold = [UIFont boldSystemFontOfSize:9.5f];

    UIColor *accentRed = [UIColor colorWithRed:0.98f green:0.22f blue:0.28f alpha:1.0f];

    for (NSInteger c = 0; c < 7; c++) {
        [(c == 6 ? accentRed : mutedCol) setFill];
        NSString *hs = [headers objectAtIndex:(NSUInteger)c];
        CGRect r = CGRectMake(c * colW, 0.0f, colW, rowH);
        [hs drawInRect:r withFont:hdrFont lineBreakMode:NSLineBreakByClipping alignment:NSTextAlignmentCenter];
    }

    for (NSInteger d = 1; d <= numDays; d++) {
        NSInteger idx = startOffset + (d - 1);
        NSInteger col = idx % 7;
        NSInteger row = 1 + (idx / 7);
        if (row >= 7) break;
        CGRect cellR = CGRectMake(col * colW, row * rowH, colW, rowH);
        NSString *ds = [NSString stringWithFormat:@"%ld", (long)d];
        if (d == today) {
            CGFloat diam = MIN(colW, rowH) - 1.0f;
            CGRect dotR = CGRectMake(CGRectGetMidX(cellR) - diam * 0.5f, CGRectGetMidY(cellR) - diam * 0.5f - 0.5f, diam, diam);
            [accentRed setFill];
            [[UIBezierPath bezierPathWithOvalInRect:dotR] fill];
            [[UIColor whiteColor] setFill];
            CGRect tr = CGRectMake(cellR.origin.x, CGRectGetMidY(cellR) - 6.0f, cellR.size.width, 12.0f);
            [ds drawInRect:tr withFont:dayBold lineBreakMode:NSLineBreakByClipping alignment:NSTextAlignmentCenter];
        } else {
            [(col == 6 ? mutedCol : textCol) setFill];
            CGRect tr = CGRectMake(cellR.origin.x, CGRectGetMidY(cellR) - 6.0f, cellR.size.width, 12.0f);
            [ds drawInRect:tr withFont:dayFont lineBreakMode:NSLineBreakByClipping alignment:NSTextAlignmentCenter];
        }
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *HW18MediaGlyph(int kind, CGFloat size, UIColor *col) {
    // kind: 0 = play, 1 = pause, 2 = next, 3 = prev, 4 = music note
    CGSize sz = CGSizeMake(size, size);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [col setFill];
    [col setStroke];
    CGFloat p = size * 0.18f;
    if (kind == 0) {
        CGContextMoveToPoint(ctx, p + 1.5f, p);
        CGContextAddLineToPoint(ctx, size - p, size * 0.5f);
        CGContextAddLineToPoint(ctx, p + 1.5f, size - p);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
    } else if (kind == 1) {
        CGFloat bw = size * 0.22f;
        CGFloat bh = size - p * 2.0f;
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(p + 1.0f, p, bw, bh) cornerRadius:1.5f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(size - p - bw - 1.0f, p, bw, bh) cornerRadius:1.5f] fill];
    } else if (kind == 2 || kind == 3) {
        CGFloat mid = size * 0.5f;
        if (kind == 2) {
            CGContextMoveToPoint(ctx, p, p + 1.0f);
            CGContextAddLineToPoint(ctx, mid, mid);
            CGContextAddLineToPoint(ctx, p, size - p - 1.0f);
            CGContextClosePath(ctx);
            CGContextMoveToPoint(ctx, mid, p + 1.0f);
            CGContextAddLineToPoint(ctx, size - p, mid);
            CGContextAddLineToPoint(ctx, mid, size - p - 1.0f);
            CGContextClosePath(ctx);
        } else {
            CGContextMoveToPoint(ctx, size - p, p + 1.0f);
            CGContextAddLineToPoint(ctx, mid, mid);
            CGContextAddLineToPoint(ctx, size - p, size - p - 1.0f);
            CGContextClosePath(ctx);
            CGContextMoveToPoint(ctx, mid, p + 1.0f);
            CGContextAddLineToPoint(ctx, p, mid);
            CGContextAddLineToPoint(ctx, mid, size - p - 1.0f);
            CGContextClosePath(ctx);
        }
        CGContextFillPath(ctx);
    } else {
        // Music note
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(p, size - p - 5.5f, 6.0f, 4.8f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(size - p - 6.0f, size - p - 7.0f, 6.0f, 4.8f)] fill];
        CGContextSetLineWidth(ctx, 1.8f);
        CGContextMoveToPoint(ctx, p + 5.2f, size - p - 3.5f);
        CGContextAddLineToPoint(ctx, p + 5.2f, p + 2.0f);
        CGContextAddLineToPoint(ctx, size - p - 0.8f, p);
        CGContextAddLineToPoint(ctx, size - p - 0.8f, size - p - 4.8f);
        CGContextStrokePath(ctx);
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

// ============================================================================
// Widget Configuration Model & Storage
// ============================================================================
@interface HW18WidgetConfig : NSObject
@property (nonatomic, copy) NSString *widgetId;
@property (nonatomic, copy) NSString *type;   // weather, photo, calendar, battery, music
@property (nonatomic, copy) NSString *size;   // 4x2 or 2x2
@property (nonatomic, copy) NSString *theme;  // auto, dark, light, glass
@property (nonatomic, copy) NSString *photoPath;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) NSInteger page;
@property (nonatomic, assign) NSInteger col;
@property (nonatomic, assign) NSInteger row;
@property (nonatomic, assign) BOOL needsAutoPlace;
@property (nonatomic, assign) BOOL soloRow;
- (NSInteger)spanCols;
- (NSInteger)spanRows;
- (NSString *)displayLabel;
- (NSDictionary *)toDictionary;
+ (HW18WidgetConfig *)fromDictionary:(NSDictionary *)dict;
@end

@implementation HW18WidgetConfig

- (NSInteger)spanCols {
    return [self.size isEqualToString:@"4x2"] ? 4 : 2;
}

- (NSInteger)spanRows {
    return 2;
}

- (NSString *)displayLabel {
    BOOL vi = HW18IsVietnamese();
    if ([self.type isEqualToString:@"weather"])  return vi ? @"Th\u1eddi ti\u1ebft" : @"Weather";
    if ([self.type isEqualToString:@"photo"])    return vi ? @"\u1ea2nh" : @"Photos";
    if ([self.type isEqualToString:@"calendar"]) return vi ? @"L\u1ecbch" : @"Calendar";
    if ([self.type isEqualToString:@"battery"])  return vi ? @"Pin" : @"Batteries";
    if ([self.type isEqualToString:@"music"])    return vi ? @"Nh\u1ea1c" : @"Music";
    return @"Widget";
}

- (NSDictionary *)toDictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [d setObject:(self.widgetId ? self.widgetId : @"w_1") forKey:@"id"];
    [d setObject:(self.type ? self.type : @"weather") forKey:@"type"];
    [d setObject:(self.size ? self.size : @"4x2") forKey:@"size"];
    [d setObject:(self.theme ? self.theme : @"auto") forKey:@"theme"];
    [d setObject:[NSNumber numberWithBool:self.enabled] forKey:@"enabled"];
    [d setObject:[NSNumber numberWithInteger:self.page] forKey:@"page"];
    [d setObject:[NSNumber numberWithInteger:self.col] forKey:@"col"];
    [d setObject:[NSNumber numberWithInteger:self.row] forKey:@"row"];
    if (self.needsAutoPlace) [d setObject:[NSNumber numberWithBool:YES] forKey:@"needsAutoPlace"];
    if (self.soloRow) [d setObject:[NSNumber numberWithBool:YES] forKey:@"soloRow"];
    if (self.photoPath.length > 0) [d setObject:self.photoPath forKey:@"photoPath"];
    return d;
}

+ (HW18WidgetConfig *)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    HW18WidgetConfig *c = [[HW18WidgetConfig alloc] init];
    NSString *wid = [dict objectForKey:@"id"];
    c.widgetId = ([wid isKindOfClass:[NSString class]] && wid.length > 0) ? wid : @"w_default";
    NSString *tp = [dict objectForKey:@"type"];
    c.type = ([tp isKindOfClass:[NSString class]] && tp.length > 0) ? tp : @"weather";
    NSString *sz = [dict objectForKey:@"size"];
    c.size = ([sz isKindOfClass:[NSString class]] && [sz isEqualToString:@"2x2"]) ? @"2x2" : @"4x2";
    NSString *th = [dict objectForKey:@"theme"];
    c.theme = ([th isKindOfClass:[NSString class]] && th.length > 0) ? th : @"auto";
    NSString *pp = [dict objectForKey:@"photoPath"];
    c.photoPath = ([pp isKindOfClass:[NSString class]]) ? pp : nil;
    id en = [dict objectForKey:@"enabled"];
    c.enabled = (en && [en respondsToSelector:@selector(boolValue)]) ? [en boolValue] : YES;
    id pg = [dict objectForKey:@"page"];
    c.page = (pg && [pg respondsToSelector:@selector(integerValue)]) ? MAX(0, [pg integerValue]) : 0;
    id cl = [dict objectForKey:@"col"];
    c.col = (cl && [cl respondsToSelector:@selector(integerValue)]) ? [cl integerValue] : 0;
    id rw = [dict objectForKey:@"row"];
    c.row = (rw && [rw respondsToSelector:@selector(integerValue)]) ? [rw integerValue] : 0;
    id ap = [dict objectForKey:@"needsAutoPlace"];
    c.needsAutoPlace = (ap && [ap respondsToSelector:@selector(boolValue)]) ? [ap boolValue] : NO;
    id sr = [dict objectForKey:@"soloRow"];
    c.soloRow = (sr && [sr respondsToSelector:@selector(boolValue)]) ? [sr boolValue] : NO;

    // Clamp cleanly to 4x4 grid bounds
    NSInteger maxC = 4 - [c spanCols];
    NSInteger maxR = 4 - [c spanRows];
    c.col = MAX(0, MIN(maxC, c.col));
    c.row = MAX(0, MIN(maxR, c.row));
    return c;
}

@end

// ============================================================================
// Forward Declaration of Manager & Card View
// ============================================================================
@class HW18WidgetCardView;
@class HW18Manager;

static HW18Manager *HW18SharedManager(void);

@interface HW18WidgetCardView : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, strong) HW18WidgetConfig *config;
@property (nonatomic, assign) NSUInteger appliedVersion;
@property (nonatomic, strong) UIView *shadowHost;
@property (nonatomic, strong) UIView *cardBody;
@property (nonatomic, strong) CAGradientLayer *bgGradient;
@property (nonatomic, strong) UILabel *captionLabel;

// Weather subviews
@property (nonatomic, strong) UILabel *wCityLabel;
@property (nonatomic, strong) UIImageView *wGpsIcon;
@property (nonatomic, strong) UILabel *wTempLabel;
@property (nonatomic, strong) UIImageView *wCondIcon;
@property (nonatomic, strong) UILabel *wCondLabel;
@property (nonatomic, strong) UILabel *wHiLoLabel;
@property (nonatomic, strong) NSMutableArray *wHourTimeLabels;
@property (nonatomic, strong) NSMutableArray *wHourIcons;
@property (nonatomic, strong) NSMutableArray *wHourTempLabels;

// Photo subviews
@property (nonatomic, strong) UIImageView *photoView;
@property (nonatomic, strong) UILabel *photoPlaceholder;

// Calendar subviews
@property (nonatomic, strong) UILabel *calWeekdayLabel;
@property (nonatomic, strong) UILabel *calDayLabel;
@property (nonatomic, strong) UILabel *calMonthLabel;
@property (nonatomic, strong) UIImageView *calGridImage;

// Battery subviews (Authentic iOS 18 Small 1-dev / 4-ring & Medium 4-ring)
@property (nonatomic, strong) NSMutableArray *batSlotRings;
@property (nonatomic, strong) NSMutableArray *batSlotLabels;
@property (nonatomic, strong) UILabel *batBigPctLabel;
@property (nonatomic, assign) NSInteger batDeviceCount;

// Music subviews
@property (nonatomic, strong) UIImageView *musArtView;
@property (nonatomic, strong) UIImageView *musNoteIcon;
@property (nonatomic, strong) UILabel *musTitleLabel;
@property (nonatomic, strong) UILabel *musArtistLabel;
@property (nonatomic, strong) UIButton *musPrevBtn;
@property (nonatomic, strong) UIButton *musPlayBtn;
@property (nonatomic, strong) UIButton *musNextBtn;

// Dragging state
@property (nonatomic, assign) BOOL isTodayViewWidget;
@property (nonatomic, assign) BOOL isDragging;
@property (nonatomic, assign) CGPoint dragTouchOffset;
@property (nonatomic, assign) NSInteger dragPreviewPage;
@property (nonatomic, assign) NSInteger dragPreviewCol;
@property (nonatomic, assign) NSInteger dragPreviewRow;
@property (nonatomic, assign) CFAbsoluteTime edgeHoverStart;
@property (nonatomic, assign) NSInteger edgeHoverDir;
@property (nonatomic, strong) UIImageView *dragProxyView;
@property (nonatomic, assign) UIScrollView *dragScrollView;

- (id)initWithConfig:(HW18WidgetConfig *)cfg;
- (void)applyConfig:(HW18WidgetConfig *)cfg showLabel:(BOOL)showLabel;
- (void)refreshContentWithWeather:(HW18WeatherData *)weather;
@end

@interface HW18Manager : NSObject
@property (nonatomic, assign) BOOL masterEnabled;
@property (nonatomic, assign) BOOL showLabels;
@property (nonatomic, strong) NSMutableArray *widgets;
@property (nonatomic, strong) HW18WeatherData *cachedWeather;
@property (nonatomic, assign) CFAbsoluteTime lastWeatherFetch;
@property (nonatomic, strong) NSCache *photoCache;
@property (nonatomic, strong) NSHashTable *trackedListViews;
@property (nonatomic, strong) NSMutableArray *extraPageViews;
@property (nonatomic, strong) NSArray *lastPublishedPageCounts;
@property (nonatomic, assign) BOOL migratedLastPageV103;
@property (nonatomic, strong) UIView *snapPreviewView;
@property (nonatomic, weak) HW18WidgetCardView *activeDraggingCard;
@property (nonatomic, assign) BOOL widgetsScattered;
@property (nonatomic, assign) NSUInteger scatterAnimGen;
@property (nonatomic, assign) CFAbsoluteTime lastUnlockFlyInTime;
@property (nonatomic, assign) CFAbsoluteTime unlockAnimatingUntil;
@property (nonatomic, assign) BOOL isSavingInternally;
@property (nonatomic, assign) NSUInteger configVersion;

+ (HW18Manager *)shared;
- (void)reloadPrefsFromDisk;
- (void)savePrefsToDisk;
- (NSArray *)enabledWidgetsForPage:(NSInteger)page;
- (void)computeOccupiedGrid:(BOOL[4][4])grid forPage:(NSInteger)page excludingWidgetId:(NSString *)excludeId;
- (BOOL)canPlaceWidget:(HW18WidgetConfig *)cfg onPage:(NSInteger)page col:(NSInteger)col row:(NSInteger)row;
- (void)refreshAllPagesRelayout:(BOOL)relayoutIcons;
- (void)refreshAllContent;
- (void)registerListView:(SBIconListView *)lv;
- (NSArray *)orderedNativeListViews;
- (NSArray *)orderedAllPageViews;
- (NSInteger)pageIndexForPageView:(UIView *)pv;
- (CGRect)frameForWidget:(HW18WidgetConfig *)cfg inPageView:(UIView *)pv includeLabel:(BOOL)includeLabel;
- (void)syncWidgetsInPageView:(UIView *)pv;
- (void)reflowIconSubviewsInListView:(SBIconListView *)lv;
- (CGFloat)minimumScrollContentWidthForScrollView:(UIScrollView *)sv;
- (NSInteger)minimumPageCountForPageControl:(UIPageControl *)pc;
- (void)setWidgetsScattered:(BOOL)scattered animated:(BOOL)animated delay:(NSTimeInterval)delay;
- (void)playUnlockFlyInAnimation;
- (void)restoreWidgetsIfOnHomeScreenAnimated:(BOOL)animated;
- (void)launchBundleIdentifier:(NSString *)bundleID;
@end

// ============================================================================
// HW18WidgetCardView Implementation
// ============================================================================
@implementation HW18WidgetCardView

- (id)initWithConfig:(HW18WidgetConfig *)cfg {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = YES;

        self.shadowHost = [[UIView alloc] initWithFrame:CGRectZero];
        self.shadowHost.backgroundColor = [UIColor clearColor];
        self.shadowHost.layer.shadowColor = [UIColor blackColor].CGColor;
        self.shadowHost.layer.shadowOpacity = 0.28f;
        self.shadowHost.layer.shadowRadius = 10.0f;
        self.shadowHost.layer.shadowOffset = CGSizeMake(0.0f, 4.0f);
        [self addSubview:self.shadowHost];

        self.cardBody = [[UIView alloc] initWithFrame:CGRectZero];
        self.cardBody.backgroundColor = [UIColor colorWithRed:0.14f green:0.16f blue:0.20f alpha:1.0f];
        self.cardBody.layer.cornerRadius = 20.0f;
        self.cardBody.layer.borderWidth = 0.5f;
        self.cardBody.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.22f].CGColor;
        self.cardBody.clipsToBounds = YES;
        [self.shadowHost addSubview:self.cardBody];

        self.bgGradient = [CAGradientLayer layer];
        self.bgGradient.startPoint = CGPointMake(0.5f, 0.0f);
        self.bgGradient.endPoint = CGPointMake(0.5f, 1.0f);
        [self.cardBody.layer insertSublayer:self.bgGradient atIndex:0];

        self.captionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.captionLabel.backgroundColor = [UIColor clearColor];
        self.captionLabel.textColor = [UIColor whiteColor];
        self.captionLabel.textAlignment = NSTextAlignmentCenter;
        self.captionLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:11.0f];
        if (!self.captionLabel.font) self.captionLabel.font = [UIFont boldSystemFontOfSize:11.0f];
        self.captionLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.55f];
        self.captionLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        [self addSubview:self.captionLabel];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onWidgetTapped:)];
        tap.delegate = self;
        tap.cancelsTouchesInView = NO;
        [self addGestureRecognizer:tap];

        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onWidgetLongPress:)];
        lp.minimumPressDuration = 0.45;
        lp.allowableMovement = 14.0f;
        [self addGestureRecognizer:lp];

        [self applyConfig:cfg showLabel:HW18SharedManager().showLabels];
    }
    return self;
}

- (void)clearTypeSubviews {
    for (UIView *sub in [self.cardBody.subviews copy]) {
        [sub removeFromSuperview];
    }
    self.wCityLabel = nil; self.wGpsIcon = nil; self.wTempLabel = nil;
    self.wCondIcon = nil; self.wCondLabel = nil; self.wHiLoLabel = nil;
    self.wHourTimeLabels = nil; self.wHourIcons = nil; self.wHourTempLabels = nil;
    self.photoView = nil; self.photoPlaceholder = nil;
    self.calWeekdayLabel = nil; self.calDayLabel = nil; self.calMonthLabel = nil; self.calGridImage = nil;
    self.batSlotRings = nil; self.batSlotLabels = nil; self.batBigPctLabel = nil; self.batDeviceCount = 0;
    self.musArtView = nil; self.musNoteIcon = nil; self.musTitleLabel = nil; self.musArtistLabel = nil;
    self.musPrevBtn = nil; self.musPlayBtn = nil; self.musNextBtn = nil;
}

- (void)buildWeatherSubviews {
    UIColor *shad = [UIColor colorWithWhite:0.0f alpha:0.22f];

    self.wCityLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.wCityLabel.backgroundColor = [UIColor clearColor];
    self.wCityLabel.textColor = [UIColor whiteColor];
    self.wCityLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:13.5f];
    if (!self.wCityLabel.font) self.wCityLabel.font = [UIFont boldSystemFontOfSize:13.5f];
    self.wCityLabel.shadowColor = shad;
    self.wCityLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    self.wCityLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.cardBody addSubview:self.wCityLabel];

    self.wGpsIcon = [[UIImageView alloc] initWithImage:HW18GPSArrowImage([UIColor whiteColor])];
    self.wGpsIcon.contentMode = UIViewContentModeScaleAspectFit;
    [self.cardBody addSubview:self.wGpsIcon];

    self.wTempLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.wTempLabel.backgroundColor = [UIColor clearColor];
    self.wTempLabel.textColor = [UIColor whiteColor];
    self.wTempLabel.font = [UIFont fontWithName:@"HelveticaNeue-Light" size:36.0f];
    if (!self.wTempLabel.font) self.wTempLabel.font = [UIFont systemFontOfSize:36.0f];
    self.wTempLabel.shadowColor = shad;
    self.wTempLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    [self.cardBody addSubview:self.wTempLabel];

    self.wCondIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.wCondIcon.contentMode = UIViewContentModeScaleAspectFit;
    [self.cardBody addSubview:self.wCondIcon];

    self.wCondLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.wCondLabel.backgroundColor = [UIColor clearColor];
    self.wCondLabel.textColor = [UIColor whiteColor];
    self.wCondLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:12.0f];
    if (!self.wCondLabel.font) self.wCondLabel.font = [UIFont systemFontOfSize:12.0f];
    self.wCondLabel.shadowColor = shad;
    self.wCondLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    [self.cardBody addSubview:self.wCondLabel];

    self.wHiLoLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.wHiLoLabel.backgroundColor = [UIColor clearColor];
    self.wHiLoLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.92f];
    self.wHiLoLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:11.5f];
    if (!self.wHiLoLabel.font) self.wHiLoLabel.font = [UIFont systemFontOfSize:11.5f];
    self.wHiLoLabel.shadowColor = shad;
    self.wHiLoLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
    [self.cardBody addSubview:self.wHiLoLabel];

    self.wHourTimeLabels = [NSMutableArray array];
    self.wHourIcons = [NSMutableArray array];
    self.wHourTempLabels = [NSMutableArray array];
    for (int i = 0; i < 6; i++) {
        UILabel *tl = [[UILabel alloc] initWithFrame:CGRectZero];
        tl.backgroundColor = [UIColor clearColor];
        tl.textColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
        tl.textAlignment = NSTextAlignmentCenter;
        tl.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:10.0f];
        if (!tl.font) tl.font = [UIFont systemFontOfSize:10.0f];
        tl.adjustsFontSizeToFitWidth = YES;
        tl.minimumScaleFactor = 0.78f;
        [self.cardBody addSubview:tl];
        [self.wHourTimeLabels addObject:tl];

        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [self.cardBody addSubview:iv];
        [self.wHourIcons addObject:iv];

        UILabel *dl = [[UILabel alloc] initWithFrame:CGRectZero];
        dl.backgroundColor = [UIColor clearColor];
        dl.textColor = [UIColor whiteColor];
        dl.textAlignment = NSTextAlignmentCenter;
        dl.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:12.0f];
        if (!dl.font) dl.font = [UIFont boldSystemFontOfSize:12.0f];
        [self.cardBody addSubview:dl];
        [self.wHourTempLabels addObject:dl];
    }
}

- (void)buildPhotoSubviews {
    self.photoView = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.photoView.contentMode = UIViewContentModeScaleAspectFill;
    self.photoView.clipsToBounds = YES;
    [self.cardBody addSubview:self.photoView];

    self.photoPlaceholder = [[UILabel alloc] initWithFrame:CGRectZero];
    self.photoPlaceholder.backgroundColor = [UIColor clearColor];
    self.photoPlaceholder.textColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
    self.photoPlaceholder.textAlignment = NSTextAlignmentCenter;
    self.photoPlaceholder.numberOfLines = 0;
    self.photoPlaceholder.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:12.0f];
    if (!self.photoPlaceholder.font) self.photoPlaceholder.font = [UIFont systemFontOfSize:12.0f];
    self.photoPlaceholder.text = HW18IsVietnamese()
        ? @"Ch\u1ecdn \u1ea3nh trong\nC\u00e0i \u0111\u1eb7t \u2192 HomeWidgets18"
        : @"Choose a photo in\nSettings \u2192 HomeWidgets18";
    [self.cardBody addSubview:self.photoPlaceholder];
}

- (void)buildCalendarSubviews {
    self.calWeekdayLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.calWeekdayLabel.backgroundColor = [UIColor clearColor];
    self.calWeekdayLabel.textColor = [UIColor colorWithRed:0.98f green:0.22f blue:0.28f alpha:1.0f];
    self.calWeekdayLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:11.0f];
    if (!self.calWeekdayLabel.font) self.calWeekdayLabel.font = [UIFont boldSystemFontOfSize:11.0f];
    [self.cardBody addSubview:self.calWeekdayLabel];

    self.calDayLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.calDayLabel.backgroundColor = [UIColor clearColor];
    self.calDayLabel.font = [UIFont fontWithName:@"HelveticaNeue-Light" size:46.0f];
    if (!self.calDayLabel.font) self.calDayLabel.font = [UIFont systemFontOfSize:46.0f];
    [self.cardBody addSubview:self.calDayLabel];

    self.calMonthLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.calMonthLabel.backgroundColor = [UIColor clearColor];
    self.calMonthLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:12.0f];
    if (!self.calMonthLabel.font) self.calMonthLabel.font = [UIFont systemFontOfSize:12.0f];
    [self.cardBody addSubview:self.calMonthLabel];

    self.calGridImage = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.calGridImage.contentMode = UIViewContentModeScaleAspectFit;
    [self.cardBody addSubview:self.calGridImage];
}

- (void)buildBatterySubviews {
    self.batSlotRings = [NSMutableArray array];
    self.batSlotLabels = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [self.cardBody addSubview:iv];
        [self.batSlotRings addObject:iv];

        UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
        lbl.backgroundColor = [UIColor clearColor];
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:14.5f];
        if (!lbl.font) lbl.font = [UIFont systemFontOfSize:14.5f];
        [self.cardBody addSubview:lbl];
        [self.batSlotLabels addObject:lbl];
    }

    self.batBigPctLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.batBigPctLabel.backgroundColor = [UIColor clearColor];
    self.batBigPctLabel.textAlignment = NSTextAlignmentLeft;
    self.batBigPctLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:34.0f];
    if (!self.batBigPctLabel.font) self.batBigPctLabel.font = [UIFont systemFontOfSize:34.0f];
    self.batBigPctLabel.adjustsFontSizeToFitWidth = YES;
    self.batBigPctLabel.minimumScaleFactor = 0.75f;
    [self.cardBody addSubview:self.batBigPctLabel];
}

- (void)buildMusicSubviews {
    self.musArtView = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.musArtView.contentMode = UIViewContentModeScaleAspectFill;
    self.musArtView.clipsToBounds = YES;
    self.musArtView.layer.cornerRadius = 11.0f;
    self.musArtView.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.15f];
    [self.cardBody addSubview:self.musArtView];

    self.musNoteIcon = [[UIImageView alloc] initWithImage:HW18MediaGlyph(4, 18.0f, [UIColor colorWithWhite:1.0f alpha:0.85f])];
    self.musNoteIcon.contentMode = UIViewContentModeScaleAspectFit;
    [self.cardBody addSubview:self.musNoteIcon];

    self.musTitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.musTitleLabel.backgroundColor = [UIColor clearColor];
    self.musTitleLabel.textColor = [UIColor whiteColor];
    self.musTitleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:13.5f];
    if (!self.musTitleLabel.font) self.musTitleLabel.font = [UIFont boldSystemFontOfSize:13.5f];
    self.musTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.cardBody addSubview:self.musTitleLabel];

    self.musArtistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.musArtistLabel.backgroundColor = [UIColor clearColor];
    self.musArtistLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
    self.musArtistLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:11.5f];
    if (!self.musArtistLabel.font) self.musArtistLabel.font = [UIFont systemFontOfSize:11.5f];
    self.musArtistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.cardBody addSubview:self.musArtistLabel];

    self.musPrevBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.musPrevBtn setImage:HW18MediaGlyph(3, 20.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
    [self.musPrevBtn addTarget:self action:@selector(onMusicPrev) forControlEvents:UIControlEventTouchUpInside];
    [self.cardBody addSubview:self.musPrevBtn];

    self.musPlayBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.musPlayBtn.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.20f];
    self.musPlayBtn.layer.cornerRadius = 15.0f;
    [self.musPlayBtn addTarget:self action:@selector(onMusicPlayPause) forControlEvents:UIControlEventTouchUpInside];
    [self.cardBody addSubview:self.musPlayBtn];

    self.musNextBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.musNextBtn setImage:HW18MediaGlyph(2, 20.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
    [self.musNextBtn addTarget:self action:@selector(onMusicNext) forControlEvents:UIControlEventTouchUpInside];
    [self.cardBody addSubview:self.musNextBtn];
}

- (void)applyConfig:(HW18WidgetConfig *)cfg showLabel:(BOOL)showLabel {
    BOOL typeChanged = (!self.config || ![self.config.type isEqualToString:cfg.type]);
    self.config = cfg;
    self.captionLabel.text = [cfg displayLabel];
    self.captionLabel.hidden = !showLabel;

    if (typeChanged) {
        [self clearTypeSubviews];
        if ([cfg.type isEqualToString:@"weather"])       [self buildWeatherSubviews];
        else if ([cfg.type isEqualToString:@"photo"])    [self buildPhotoSubviews];
        else if ([cfg.type isEqualToString:@"calendar"]) [self buildCalendarSubviews];
        else if ([cfg.type isEqualToString:@"battery"])  [self buildBatterySubviews];
        else if ([cfg.type isEqualToString:@"music"])    [self buildMusicSubviews];
    }
    [self setNeedsLayout];
    [self refreshContentWithWeather:HW18SharedManager().cachedWeather];
}

- (void)applyBackgroundForWeather:(HW18WeatherData *)weather {
    NSString *th = self.config.theme ? self.config.theme : @"auto";
    UIColor *top = nil;
    UIColor *bot = nil;
    UIColor *borderCol = [UIColor colorWithWhite:1.0f alpha:0.22f];

    if ([th isEqualToString:@"light"]) {
        top = [UIColor colorWithRed:0.97f green:0.97f blue:0.98f alpha:0.96f];
        bot = [UIColor colorWithRed:0.91f green:0.92f blue:0.94f alpha:0.96f];
        borderCol = [UIColor colorWithWhite:0.0f alpha:0.08f];
    } else if ([th isEqualToString:@"dark"]) {
        top = [UIColor colorWithRed:0.15f green:0.15f blue:0.17f alpha:0.96f];
        bot = [UIColor colorWithRed:0.09f green:0.09f blue:0.11f alpha:0.96f];
    } else if ([th isEqualToString:@"glass"]) {
        top = [UIColor colorWithRed:0.18f green:0.20f blue:0.25f alpha:0.56f];
        bot = [UIColor colorWithRed:0.10f green:0.12f blue:0.16f alpha:0.62f];
        borderCol = [UIColor colorWithWhite:1.0f alpha:0.35f];
    } else {
        // Authentic iOS 18 per-widget automatic theme!
        if ([self.config.type isEqualToString:@"weather"]) {
            int cc = weather ? weather.condCode : 26;
            BOOL isRain  = ((cc >= 5 && cc <= 18) || cc == 35 || (cc >= 37 && cc <= 47));
            BOOL isSunny = (cc == 32 || cc == 34 || cc == 36);
            BOOL isNight = (cc == 31 || cc == 33 || cc == 29);
            if (isSunny) {
                top = [UIColor colorWithRed:0.11f green:0.46f blue:0.82f alpha:0.96f];
                bot = [UIColor colorWithRed:0.30f green:0.64f blue:0.90f alpha:0.96f];
            } else if (isNight) {
                top = [UIColor colorWithRed:0.08f green:0.12f blue:0.23f alpha:0.96f];
                bot = [UIColor colorWithRed:0.16f green:0.23f blue:0.38f alpha:0.96f];
            } else if (isRain) {
                top = [UIColor colorWithRed:0.22f green:0.28f blue:0.36f alpha:0.96f];
                bot = [UIColor colorWithRed:0.33f green:0.40f blue:0.49f alpha:0.96f];
            } else {
                // Iconic iOS 18 overcast slate-blue gradient matching reference screenshot!
                top = [UIColor colorWithRed:0.35f green:0.41f blue:0.49f alpha:0.96f];
                bot = [UIColor colorWithRed:0.44f green:0.50f blue:0.58f alpha:0.96f];
            }
        } else if ([self.config.type isEqualToString:@"music"]) {
            top = [UIColor colorWithRed:0.96f green:0.18f blue:0.30f alpha:0.96f];
            bot = [UIColor colorWithRed:0.72f green:0.10f blue:0.22f alpha:0.96f];
        } else if ([self.config.type isEqualToString:@"calendar"]) {
            top = [UIColor colorWithRed:0.13f green:0.13f blue:0.15f alpha:0.96f];
            bot = [UIColor colorWithRed:0.09f green:0.09f blue:0.11f alpha:0.96f];
        } else if ([self.config.type isEqualToString:@"battery"]) {
            // Deep iOS 18 Batteries charcoal navy matching reference screenshot
            top = [UIColor colorWithRed:0.09f green:0.10f blue:0.13f alpha:0.96f];
            bot = [UIColor colorWithRed:0.07f green:0.08f blue:0.11f alpha:0.96f];
        } else {
            top = [UIColor colorWithRed:0.18f green:0.20f blue:0.26f alpha:0.94f];
            bot = [UIColor colorWithRed:0.11f green:0.13f blue:0.18f alpha:0.94f];
        }
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.cardBody.backgroundColor = [UIColor clearColor];
    self.cardBody.layer.borderColor = borderCol.CGColor;
    self.bgGradient.colors = [NSArray arrayWithObjects:(id)top.CGColor, (id)bot.CGColor, nil];
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat totalH = self.bounds.size.height;
    BOOL showLbl = !self.captionLabel.hidden;
    CGFloat cardH = showLbl ? MAX(60.0f, totalH - 16.0f) : totalH;

    CGRect cardRect = CGRectMake(0.0f, 0.0f, w, cardH);
    self.shadowHost.frame = cardRect;
    self.cardBody.frame = self.shadowHost.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bgGradient.frame = self.cardBody.bounds;
    self.shadowHost.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.shadowHost.bounds cornerRadius:20.0f].CGPath;
    [CATransaction commit];

    if (showLbl) {
        self.captionLabel.frame = CGRectMake(0.0f, cardH + 2.0f, w, 14.0f);
    }

    BOOL isWide = ([self.config spanCols] >= 4);
    CGFloat cw = self.cardBody.bounds.size.width;
    CGFloat ch = self.cardBody.bounds.size.height;

    if ([self.config.type isEqualToString:@"weather"]) {
        if (isWide) {
            // Exact iOS 18 4x2 Weather layout matching user screenshot!
            CGFloat padX = 14.0f;
            CGSize citySz = [self.wCityLabel.text ? self.wCityLabel.text : @"" sizeWithFont:self.wCityLabel.font];
            CGFloat maxCityW = cw * 0.56f - 16.0f;
            CGFloat actualCityW = MIN(maxCityW, ceilf((float)citySz.width) + 2.0f);
            self.wCityLabel.frame = CGRectMake(padX, 10.0f, actualCityW, 18.0f);
            self.wGpsIcon.frame = CGRectMake(padX + actualCityW + 3.0f, 13.5f, 10.5f, 10.5f);
            self.wTempLabel.frame = CGRectMake(padX - 1.0f, 26.0f, 120.0f, 40.0f);

            self.wCondIcon.frame = CGRectMake(cw - padX - 22.0f, 10.0f, 22.0f, 18.0f);
            self.wCondLabel.textAlignment = NSTextAlignmentRight;
            self.wCondLabel.frame = CGRectMake(cw * 0.45f, 30.0f, cw * 0.55f - padX, 16.0f);
            self.wHiLoLabel.textAlignment = NSTextAlignmentRight;
            self.wHiLoLabel.frame = CGRectMake(cw * 0.45f, 47.0f, cw * 0.55f - padX, 15.0f);

            // 6-column Hourly Forecast strip across the bottom half
            CGFloat stripY = ch - 56.0f;
            CGFloat innerX = 8.0f;
            CGFloat colW = (cw - innerX * 2.0f) / 6.0f;
            for (NSUInteger i = 0; i < 6 && i < self.wHourTimeLabels.count; i++) {
                CGFloat cx = innerX + colW * (CGFloat)i;
                UILabel *tl = [self.wHourTimeLabels objectAtIndex:i];
                UIImageView *iv = [self.wHourIcons objectAtIndex:i];
                UILabel *dl = [self.wHourTempLabels objectAtIndex:i];
                tl.hidden = NO; iv.hidden = NO; dl.hidden = NO;
                tl.frame = CGRectMake(cx, stripY, colW, 14.0f);
                iv.frame = CGRectMake(cx + (colW - 20.0f) * 0.5f, stripY + 17.0f, 20.0f, 16.0f);
                dl.frame = CGRectMake(cx, stripY + 35.0f, colW, 16.0f);
            }
        } else {
            // Compact 2x2 Weather square
            CGFloat padX = 12.0f;
            CGSize citySz = [self.wCityLabel.text ? self.wCityLabel.text : @"" sizeWithFont:self.wCityLabel.font];
            CGFloat maxCityW = cw - padX * 2.0f - 14.0f;
            CGFloat actualCityW = MIN(maxCityW, ceilf((float)citySz.width) + 2.0f);
            self.wCityLabel.frame = CGRectMake(padX, 11.0f, actualCityW, 17.0f);
            self.wGpsIcon.frame = CGRectMake(padX + actualCityW + 3.0f, 14.0f, 10.0f, 10.0f);
            self.wTempLabel.frame = CGRectMake(padX - 1.0f, 28.0f, cw - padX * 2.0f, 38.0f);

            self.wCondIcon.frame = CGRectMake(padX, ch - 52.0f, 20.0f, 16.0f);
            self.wCondLabel.textAlignment = NSTextAlignmentLeft;
            self.wCondLabel.frame = CGRectMake(padX, ch - 34.0f, cw - padX * 2.0f, 15.0f);
            self.wHiLoLabel.textAlignment = NSTextAlignmentLeft;
            self.wHiLoLabel.frame = CGRectMake(padX, ch - 19.0f, cw - padX * 2.0f, 14.0f);

            for (NSUInteger i = 0; i < self.wHourTimeLabels.count; i++) {
                ((UIView *)[self.wHourTimeLabels objectAtIndex:i]).hidden = YES;
                ((UIView *)[self.wHourIcons objectAtIndex:i]).hidden = YES;
                ((UIView *)[self.wHourTempLabels objectAtIndex:i]).hidden = YES;
            }
        }
    } else if ([self.config.type isEqualToString:@"photo"]) {
        self.photoView.frame = self.cardBody.bounds;
        self.photoPlaceholder.frame = CGRectInset(self.cardBody.bounds, 12.0f, 12.0f);
    } else if ([self.config.type isEqualToString:@"calendar"]) {
        if (isWide) {
            self.calWeekdayLabel.frame = CGRectMake(16.0f, 16.0f, 105.0f, 16.0f);
            self.calDayLabel.frame = CGRectMake(14.0f, 32.0f, 105.0f, 54.0f);
            self.calMonthLabel.frame = CGRectMake(16.0f, ch - 28.0f, 105.0f, 16.0f);
            self.calGridImage.hidden = NO;
            self.calGridImage.frame = CGRectMake(122.0f, 12.0f, cw - 134.0f, ch - 24.0f);
        } else {
            self.calWeekdayLabel.frame = CGRectMake(14.0f, 14.0f, cw - 28.0f, 16.0f);
            self.calDayLabel.frame = CGRectMake(12.0f, 32.0f, cw - 24.0f, 56.0f);
            self.calMonthLabel.frame = CGRectMake(14.0f, ch - 28.0f, cw - 28.0f, 16.0f);
            self.calGridImage.hidden = YES;
        }
    } else if ([self.config.type isEqualToString:@"battery"]) {
        if (isWide) {
            // Medium (4x2): 4 horizontal rings side-by-side + centered % underneath active slots!
            self.batBigPctLabel.hidden = YES;
            CGFloat padX = 12.0f;
            CGFloat colW = (cw - padX * 2.0f) / 4.0f;
            CGFloat ringS = MIN(56.0f, colW - 6.0f);
            CGFloat ringY = floorf((float)((ch - (ringS + 28.0f)) * 0.5f));
            for (NSUInteger i = 0; i < 4 && i < self.batSlotRings.count; i++) {
                UIImageView *iv = [self.batSlotRings objectAtIndex:i];
                UILabel *lbl = [self.batSlotLabels objectAtIndex:i];
                CGFloat cx = padX + colW * (CGFloat)i;
                iv.hidden = NO;
                iv.frame = CGRectMake(cx + (colW - ringS) * 0.5f, ringY, ringS, ringS);
                lbl.hidden = (lbl.text.length == 0);
                lbl.frame = CGRectMake(cx, ringY + ringS + 9.0f, colW, 19.0f);
            }
        } else if (self.batDeviceCount >= 2) {
            // Small (2x2) with 2+ devices: crisp 2x2 grid of 4 circles!
            self.batBigPctLabel.hidden = YES;
            CGFloat padX = 12.0f;
            CGFloat padY = 14.0f;
            CGFloat ringS = MIN(52.0f, floorf((float)((MIN(cw - padX * 2.0f, ch - padY * 2.0f) - 10.0f) * 0.5f)));
            CGFloat gapX = MAX(8.0f, cw - padX * 2.0f - ringS * 2.0f);
            CGFloat gapY = MAX(8.0f, ch - padY * 2.0f - ringS * 2.0f);
            for (NSUInteger i = 0; i < 4 && i < self.batSlotRings.count; i++) {
                UIImageView *iv = [self.batSlotRings objectAtIndex:i];
                UILabel *lbl = [self.batSlotLabels objectAtIndex:i];
                NSUInteger c = i % 2;
                NSUInteger r = i / 2;
                iv.hidden = NO;
                iv.frame = CGRectMake(padX + (CGFloat)c * (ringS + gapX),
                                      padY + (CGFloat)r * (ringS + gapY),
                                      ringS, ringS);
                lbl.hidden = YES;
            }
        } else {
            // Small (2x2) with 1 device: top-left ring + large bottom-left "60%" (exact iOS 18 style!)
            CGFloat ringS = 56.0f;
            for (NSUInteger i = 0; i < 4 && i < self.batSlotRings.count; i++) {
                UIImageView *iv = [self.batSlotRings objectAtIndex:i];
                UILabel *lbl = [self.batSlotLabels objectAtIndex:i];
                lbl.hidden = YES;
                if (i == 0) {
                    iv.hidden = NO;
                    iv.frame = CGRectMake(14.0f, 14.0f, ringS, ringS);
                } else {
                    iv.hidden = YES;
                }
            }
            self.batBigPctLabel.hidden = NO;
            self.batBigPctLabel.frame = CGRectMake(14.0f, ch - 52.0f, cw - 24.0f, 40.0f);
        }
    } else if ([self.config.type isEqualToString:@"music"]) {
        if (isWide) {
            CGFloat artS = MIN(96.0f, ch - 28.0f);
            self.musArtView.frame = CGRectMake(14.0f, (ch - artS) * 0.5f, artS, artS);
            self.musNoteIcon.frame = CGRectMake(cw - 28.0f, 12.0f, 16.0f, 16.0f);
            CGFloat rx = 14.0f + artS + 12.0f;
            CGFloat rw = cw - rx - 14.0f;
            self.musTitleLabel.frame = CGRectMake(rx, 24.0f, rw - 18.0f, 18.0f);
            self.musArtistLabel.frame = CGRectMake(rx, 44.0f, rw, 16.0f);
            CGFloat by = ch - 46.0f;
            self.musPrevBtn.hidden = NO;
            self.musPrevBtn.frame = CGRectMake(rx, by, 32.0f, 30.0f);
            self.musPlayBtn.frame = CGRectMake(rx + 42.0f, by, 36.0f, 30.0f);
            self.musNextBtn.frame = CGRectMake(rx + 88.0f, by, 32.0f, 30.0f);
        } else {
            self.musArtView.frame = CGRectMake(12.0f, 12.0f, 54.0f, 54.0f);
            self.musNoteIcon.frame = CGRectMake(cw - 28.0f, 14.0f, 16.0f, 16.0f);
            self.musTitleLabel.frame = CGRectMake(12.0f, 71.0f, cw - 24.0f, 17.0f);
            self.musArtistLabel.frame = CGRectMake(12.0f, 88.0f, cw - 24.0f, 15.0f);
            self.musPrevBtn.hidden = YES;
            CGFloat by = ch - 36.0f;
            self.musPlayBtn.frame = CGRectMake(12.0f, by, 48.0f, 26.0f);
            self.musPlayBtn.layer.cornerRadius = 13.0f;
            self.musNextBtn.frame = CGRectMake(cw - 44.0f, by, 32.0f, 26.0f);
        }
    }
}

- (void)refreshContentWithWeather:(HW18WeatherData *)weather {
    [self applyBackgroundForWeather:weather];
    BOOL isLight = [self.config.theme isEqualToString:@"light"];
    UIColor *primaryInk = isLight ? [UIColor colorWithWhite:0.10f alpha:1.0f] : [UIColor whiteColor];
    UIColor *mutedInk   = isLight ? [UIColor colorWithWhite:0.42f alpha:1.0f] : [UIColor colorWithWhite:1.0f alpha:0.70f];

    if ([self.config.type isEqualToString:@"weather"]) {
        HW18WeatherData *wd = weather ? weather : HW18LoadWeatherData();
        self.wCityLabel.textColor = primaryInk;
        self.wTempLabel.textColor = primaryInk;
        self.wCondLabel.textColor = primaryInk;
        self.wHiLoLabel.textColor = isLight ? mutedInk : [UIColor colorWithWhite:1.0f alpha:0.92f];
        self.wGpsIcon.image = HW18GPSArrowImage(primaryInk);
        self.wGpsIcon.hidden = !wd.isLocal;

        self.wCityLabel.text = wd.cityName ? wd.cityName : @"Weather";
        self.wTempLabel.text = wd.valid ? [NSString stringWithFormat:@"%ld\u00b0", (long)wd.tempC] : @"--\u00b0";
        self.wCondIcon.image = HW18WeatherIcon(wd.condCode, NO, NO, primaryInk);
        self.wCondLabel.text = wd.valid ? HW18WeatherConditionText(wd.condCode) : (HW18IsVietnamese() ? @"Th\u1eddi ti\u1ebft" : @"Weather");
        if (wd.valid && wd.hasHiLo) {
            self.wHiLoLabel.text = HW18IsVietnamese()
                ? [NSString stringWithFormat:@"C:%ld\u00b0 T:%ld\u00b0", (long)wd.highC, (long)wd.lowC]
                : [NSString stringWithFormat:@"H:%ld\u00b0 L:%ld\u00b0", (long)wd.highC, (long)wd.lowC];
        } else {
            self.wHiLoLabel.text = HW18IsVietnamese() ? @"C:--\u00b0 T:--\u00b0" : @"H:--\u00b0 L:--\u00b0";
        }

        NSArray *slots = wd.hourlySlots;
        for (NSUInteger i = 0; i < 6 && i < self.wHourTimeLabels.count; i++) {
            UILabel *tl = [self.wHourTimeLabels objectAtIndex:i];
            UIImageView *iv = [self.wHourIcons objectAtIndex:i];
            UILabel *dl = [self.wHourTempLabels objectAtIndex:i];
            tl.textColor = mutedInk;
            dl.textColor = primaryInk;
            if (slots && i < slots.count) {
                HW18HourlySlot *s = [slots objectAtIndex:i];
                tl.text = s.timeLabel;
                iv.image = HW18WeatherIcon(s.condCode, s.isSunset, s.isSunrise, primaryInk);
                dl.text = wd.valid ? s.tempLabel : @"--\u00b0";
            }
        }
        [self setNeedsLayout];
    } else if ([self.config.type isEqualToString:@"photo"]) {
        UIImage *img = nil;
        if (self.config.photoPath.length > 0) {
            img = [HW18SharedManager().photoCache objectForKey:self.config.photoPath];
            if (!img) {
                img = [UIImage imageWithContentsOfFile:self.config.photoPath];
                if (img) [HW18SharedManager().photoCache setObject:img forKey:self.config.photoPath];
            }
        }
        self.photoView.image = img;
        self.photoPlaceholder.hidden = (img != nil);
    } else if ([self.config.type isEqualToString:@"calendar"]) {
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSDate *now = [NSDate date];
        NSDateComponents *c = [cal components:(NSWeekdayCalendarUnit | NSDayCalendarUnit | NSMonthCalendarUnit | NSYearCalendarUnit) fromDate:now];
        NSArray *wds = HW18IsVietnamese()
            ? [NSArray arrayWithObjects:@"CH\u1ee6 NH\u1eacT", @"TH\u1ee8 HAI", @"TH\u1ee8 BA", @"TH\u1ee8 T\u01af", @"TH\u1ee8 N\u0102M", @"TH\u1ee8 S\u00c1U", @"TH\u1ee8 B\u1ea2Y", nil]
            : [NSArray arrayWithObjects:@"SUNDAY", @"MONDAY", @"TUESDAY", @"WEDNESDAY", @"THURSDAY", @"FRIDAY", @"SATURDAY", nil];
        NSInteger wdIdx = c.weekday - 1;
        self.calWeekdayLabel.text = (wdIdx >= 0 && wdIdx < (NSInteger)wds.count) ? [wds objectAtIndex:(NSUInteger)wdIdx] : @"";
        self.calDayLabel.text = [NSString stringWithFormat:@"%ld", (long)c.day];
        self.calDayLabel.textColor = primaryInk;
        self.calMonthLabel.text = HW18IsVietnamese()
            ? [NSString stringWithFormat:@"Th\u00e1ng %ld, %ld", (long)c.month, (long)c.year]
            : [NSString stringWithFormat:@"Month %ld, %ld", (long)c.month, (long)c.year];
        self.calMonthLabel.textColor = mutedInk;
        if ([self.config spanCols] >= 4) {
            self.calGridImage.image = HW18CalendarGridImage(CGSizeMake(154.0f, 120.0f), primaryInk, mutedInk);
        }
    } else if ([self.config.type isEqualToString:@"battery"]) {
        NSArray *devices = HW18CollectBatteryDevices();
        self.batDeviceCount = (NSInteger)devices.count;

        UIColor *trackCol  = isLight ? [UIColor colorWithWhite:0.0f alpha:0.10f] : [UIColor colorWithWhite:1.0f alpha:0.15f];
        UIColor *cutoutCol = isLight ? [UIColor colorWithRed:0.95f green:0.95f blue:0.96f alpha:1.0f]
                                     : [UIColor colorWithRed:0.09f green:0.10f blue:0.13f alpha:1.0f];
        CGFloat ringS = ([self.config spanCols] >= 4) ? 56.0f : ((self.batDeviceCount >= 2) ? 52.0f : 56.0f);

        for (NSUInteger i = 0; i < 4 && i < self.batSlotRings.count; i++) {
            UIImageView *iv = [self.batSlotRings objectAtIndex:i];
            UILabel *lbl = [self.batSlotLabels objectAtIndex:i];
            lbl.textColor = primaryInk;
            if (i < devices.count) {
                NSDictionary *d = [devices objectAtIndex:i];
                int pct = [(NSNumber *)[d objectForKey:@"pct"] intValue];
                BOOL charging = [(NSNumber *)[d objectForKey:@"charging"] boolValue];
                int kind = [(NSNumber *)[d objectForKey:@"kind"] intValue];

                UIColor *ringCol = [UIColor colorWithRed:0.19f green:0.82f blue:0.35f alpha:1.0f];
                if (!charging && pct <= 10) ringCol = [UIColor colorWithRed:1.0f green:0.27f blue:0.23f alpha:1.0f];
                else if (!charging && pct <= 20) ringCol = [UIColor colorWithRed:1.0f green:0.62f blue:0.04f alpha:1.0f];

                iv.image = HW18BatteryRingImage(pct, charging, kind, ringS, ringCol, trackCol, primaryInk, cutoutCol);
                lbl.text = [NSString stringWithFormat:@"%d%%", pct];
                if (i == 0) {
                    self.batBigPctLabel.text = [NSString stringWithFormat:@"%d%%", pct];
                    self.batBigPctLabel.textColor = primaryInk;
                }
            } else {
                iv.image = HW18BatteryRingImage(0, NO, -1, ringS, trackCol, trackCol, primaryInk, nil);
                lbl.text = @"";
            }
        }
        [self setNeedsLayout];
    } else if ([self.config.type isEqualToString:@"music"]) {
        NSString *title = nil;
        NSString *artist = nil;
        BOOL playing = NO;
        UIImage *art = nil;

        Class mcCls = NSClassFromString(@"SBMediaController");
        if (mcCls && [mcCls respondsToSelector:@selector(sharedInstance)]) {
            SBMediaController *mc = [mcCls sharedInstance];
            if ([mc respondsToSelector:@selector(nowPlayingTitle)]) title = [mc nowPlayingTitle];
            if ([mc respondsToSelector:@selector(nowPlayingArtist)]) artist = [mc nowPlayingArtist];
            if ([mc respondsToSelector:@selector(isPlaying)]) playing = [mc isPlaying];
        }
        MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
        MPMediaItem *item = ipod ? ipod.nowPlayingItem : nil;
        if (item) {
            if (title.length == 0) title = [item valueForProperty:MPMediaItemPropertyTitle];
            if (artist.length == 0) artist = [item valueForProperty:MPMediaItemPropertyArtist];
            MPMediaItemArtwork *aw = [item valueForProperty:MPMediaItemPropertyArtwork];
            if (aw) art = [aw imageWithSize:CGSizeMake(96.0f, 96.0f)];
        }
        self.musTitleLabel.textColor = primaryInk;
        self.musArtistLabel.textColor = mutedInk;
        self.musTitleLabel.text = (title.length > 0) ? title : (HW18IsVietnamese() ? @"Kh\u00f4ng ph\u00e1t" : @"Not Playing");
        self.musArtistLabel.text = (artist.length > 0) ? artist : (HW18IsVietnamese() ? @"Ch\u1ea1m \u0111\u1ec3 m\u1edf Nh\u1ea1c" : @"Tap to open Music");
        self.musArtView.image = art ? art : HW18MediaGlyph(4, 34.0f, [UIColor colorWithWhite:1.0f alpha:0.60f]);
        self.musArtView.contentMode = art ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
        [self.musPlayBtn setImage:HW18MediaGlyph(playing ? 1 : 0, 18.0f, primaryInk) forState:UIControlStateNormal];
        [self.musPrevBtn setImage:HW18MediaGlyph(3, 18.0f, primaryInk) forState:UIControlStateNormal];
        [self.musNextBtn setImage:HW18MediaGlyph(2, 18.0f, primaryInk) forState:UIControlStateNormal];
        self.musNoteIcon.image = HW18MediaGlyph(4, 16.0f, mutedInk);
    }
}

#pragma mark - Music Inline Controls & Tap to Launch App

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if ([touch.view isKindOfClass:[UIButton class]]) return NO;
    return YES;
}

- (void)onMusicPlayPause {
    Class mcCls = NSClassFromString(@"SBMediaController");
    if (mcCls && [mcCls respondsToSelector:@selector(sharedInstance)]) {
        SBMediaController *mc = [mcCls sharedInstance];
        if ([mc respondsToSelector:@selector(togglePlayPause)]) [mc togglePlayPause];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshContentWithWeather:HW18SharedManager().cachedWeather];
    });
}

- (void)onMusicNext {
    Class mcCls = NSClassFromString(@"SBMediaController");
    if (mcCls && [mcCls respondsToSelector:@selector(sharedInstance)]) {
        SBMediaController *mc = [mcCls sharedInstance];
        if ([mc respondsToSelector:@selector(changeTrack:)]) [mc changeTrack:1];
    }
}

- (void)onMusicPrev {
    Class mcCls = NSClassFromString(@"SBMediaController");
    if (mcCls && [mcCls respondsToSelector:@selector(sharedInstance)]) {
        SBMediaController *mc = [mcCls sharedInstance];
        if ([mc respondsToSelector:@selector(changeTrack:)]) [mc changeTrack:-1];
    }
}

- (void)onWidgetTapped:(UITapGestureRecognizer *)tap {
    if (self.isDragging) return;
    NSString *bid = nil;
    if ([self.config.type isEqualToString:@"weather"])       bid = @"com.apple.weather";
    else if ([self.config.type isEqualToString:@"calendar"]) bid = @"com.apple.mobilecal";
    else if ([self.config.type isEqualToString:@"music"])    bid = @"com.apple.mobileipod";
    else if ([self.config.type isEqualToString:@"photo"])    bid = @"com.apple.mobileslideshow";
    else if ([self.config.type isEqualToString:@"battery"])  bid = @"com.apple.Preferences";
    if (bid) [HW18SharedManager() launchBundleIdentifier:bid];
}

#pragma mark - Long-Press Drag-to-Move (Freeze-Free Floating Snapshot + Cross-Page Scroll)

- (UIImage *)renderDragSnapshot {
    CGSize sz = self.bounds.size;
    if (sz.width < 10.0f || sz.height < 10.0f) return nil;
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        [self.layer renderInContext:ctx];
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)updateDragPreviewForTouchInHost:(CGPoint)ptInHost hostView:(UIView *)hostView {
    HW18Manager *mgr = HW18SharedManager();
    NSArray *pages = [mgr orderedAllPageViews];
    if (pages.count == 0) return;

    UIScrollView *sv = self.dragScrollView;
    if (!sv) {
        UIView *firstPV = [pages objectAtIndex:0];
        if ([firstPV.superview isKindOfClass:[UIScrollView class]]) {
            sv = (UIScrollView *)firstPV.superview;
        }
    }

    // Determine currently visible page directly from scrollView contentOffset
    NSInteger curPage = 0;
    UIView *curPV = [pages objectAtIndex:0];
    if (sv) {
        CGFloat bestD = 1e9f;
        for (NSUInteger i = 0; i < pages.count; i++) {
            UIView *cand = [pages objectAtIndex:i];
            CGFloat d = fabsf((float)(cand.frame.origin.x - sv.contentOffset.x));
            if (d < bestD) {
                bestD = d;
                curPage = (NSInteger)i;
                curPV = cand;
            }
        }
    }

    // Cross-page edge hover detection (left/right 26pt edge for 0.60s)
    CGFloat screenW = hostView.bounds.size.width;
    NSInteger dir = 0;
    if (ptInHost.x < 26.0f) dir = -1;
    else if (ptInHost.x > screenW - 26.0f) dir = 1;

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (dir != 0 && sv) {
        if (self.edgeHoverDir != dir) {
            self.edgeHoverDir = dir;
            self.edgeHoverStart = now;
        } else if (now - self.edgeHoverStart >= 0.60) {
            self.edgeHoverStart = now + 0.45;
            NSInteger targetPage = MAX(0, MIN((NSInteger)pages.count - 1, curPage + dir));
            if (targetPage != curPage) {
                UIView *targetPV = [pages objectAtIndex:(NSUInteger)targetPage];
                [sv setContentOffset:CGPointMake(targetPV.frame.origin.x, sv.contentOffset.y) animated:YES];
                curPage = targetPage;
                curPV = targetPV;
            }
        }
    } else {
        self.edgeHoverDir = 0;
    }

    if (!curPV) return;

    CGPoint proxyCenter = self.dragProxyView ? self.dragProxyView.center : ptInHost;
    CGPoint centerInPV = [curPV convertPoint:proxyCenter fromView:hostView];

    CGPoint o00 = CGPointMake(16.0f, 14.0f);
    CGPoint o10 = CGPointMake(92.0f, 14.0f);
    CGPoint o01 = CGPointMake(16.0f, 102.0f);
    if ([curPV respondsToSelector:@selector(originForIconAtX:Y:)]) {
        SBIconListView *lv = (SBIconListView *)curPV;
        o00 = [lv originForIconAtX:0 Y:0];
        o10 = [lv originForIconAtX:1 Y:0];
        o01 = [lv originForIconAtX:0 Y:1];
    }
    CGFloat dx = MAX(60.0f, o10.x - o00.x);
    CGFloat dy = MAX(70.0f, o01.y - o00.y);

    NSInteger spanC = [self.config spanCols];
    NSInteger spanR = [self.config spanRows];
    NSInteger maxC = 4 - spanC;
    NSInteger maxR = 4 - spanR;

    NSInteger bestC = 0;
    NSInteger bestR = 0;
    CGFloat bestDist = 1e9f;
    BOOL foundValid = NO;

    for (NSInteger r = 0; r <= maxR; r++) {
        for (NSInteger c = 0; c <= maxC; c++) {
            if (![mgr canPlaceWidget:self.config onPage:curPage col:c row:r]) continue;
            CGFloat slotCX = o00.x + ((CGFloat)c + (CGFloat)spanC * 0.5f) * dx - 8.0f;
            CGFloat slotCY = o00.y + ((CGFloat)r + (CGFloat)spanR * 0.5f) * dy - 8.0f;
            CGFloat d = hypotf((float)(centerInPV.x - slotCX), (float)(centerInPV.y - slotCY));
            if (d < bestDist) {
                bestDist = d;
                bestC = c;
                bestR = r;
                foundValid = YES;
            }
        }
    }

    if (foundValid) {
        self.dragPreviewPage = curPage;
        self.dragPreviewCol = bestC;
        self.dragPreviewRow = bestR;

        HW18WidgetConfig *tmp = [[HW18WidgetConfig alloc] init];
        tmp.size = self.config.size;
        tmp.col = bestC;
        tmp.row = bestR;
        CGRect snapInPV = [mgr frameForWidget:tmp inPageView:curPV includeLabel:NO];
        UIView *snap = mgr.snapPreviewView;
        if (!snap) {
            snap = [[UIView alloc] initWithFrame:snapInPV];
            snap.tag = kHW18SnapViewTag;
            snap.userInteractionEnabled = NO;
            snap.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.18f];
            snap.layer.cornerRadius = 20.0f;
            snap.layer.borderWidth = 1.5f;
            snap.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.72f].CGColor;
            mgr.snapPreviewView = snap;
        }
        if (snap.superview != curPV) {
            [snap removeFromSuperview];
            [curPV addSubview:snap];
        }
        snap.hidden = NO;
        [UIView animateWithDuration:0.14 animations:^{
            snap.frame = snapInPV;
        }];
    }
}

- (void)onWidgetLongPress:(UILongPressGestureRecognizer *)lp {
    if (self.isTodayViewWidget) return;
    UIView *hostView = self.window;
    if (!hostView) return;

    CGPoint pt = [lp locationInView:hostView];
    if (lp.state == UIGestureRecognizerStateBegan) {
        self.isDragging = YES;
        HW18SharedManager().activeDraggingCard = self;
        self.edgeHoverDir = 0;
        self.dragPreviewPage = self.config.page;
        self.dragPreviewCol = self.config.col;
        self.dragPreviewRow = self.config.row;

        // Lock Home Screen scroll view during drag so it never steals touches
        UIScrollView *sv = nil;
        UIView *p = self.superview;
        while (p) {
            if ([p isKindOfClass:[UIScrollView class]]) {
                sv = (UIScrollView *)p;
                break;
            }
            p = p.superview;
        }
        self.dragScrollView = sv;
        if (sv) sv.scrollEnabled = NO;

        // Float a lightweight snapshot proxy in window while keeping self in-place (NEVER reparent self -> zero iOS 6 gesture freeze!)
        CGRect frameInHost = [hostView convertRect:self.frame fromView:self.superview];
        UIImage *snapImg = [self renderDragSnapshot];
        UIImageView *proxy = [[UIImageView alloc] initWithFrame:frameInHost];
        proxy.image = snapImg;
        proxy.userInteractionEnabled = NO;
        proxy.layer.shadowColor = [UIColor blackColor].CGColor;
        proxy.layer.shadowOpacity = 0.40f;
        proxy.layer.shadowRadius = 14.0f;
        proxy.layer.shadowOffset = CGSizeMake(0.0f, 8.0f);
        [hostView addSubview:proxy];
        self.dragProxyView = proxy;

        self.dragTouchOffset = CGPointMake(pt.x - proxy.center.x, pt.y - proxy.center.y);
        self.alpha = 0.02f;

        [UIView animateWithDuration:0.15 animations:^{
            proxy.transform = CGAffineTransformMakeScale(1.04f, 1.04f);
            proxy.alpha = 0.94f;
        }];
        [self updateDragPreviewForTouchInHost:pt hostView:hostView];
    } else if (lp.state == UIGestureRecognizerStateChanged) {
        if (!self.isDragging || !self.dragProxyView) return;
        self.dragProxyView.center = CGPointMake(pt.x - self.dragTouchOffset.x, pt.y - self.dragTouchOffset.y);
        [self updateDragPreviewForTouchInHost:pt hostView:hostView];
    } else if (lp.state == UIGestureRecognizerStateEnded || lp.state == UIGestureRecognizerStateCancelled || lp.state == UIGestureRecognizerStateFailed) {
        if (!self.isDragging) return;
        self.isDragging = NO;
        if (HW18SharedManager().activeDraggingCard == self) {
            HW18SharedManager().activeDraggingCard = nil;
        }
        self.edgeHoverDir = 0;

        if (self.dragScrollView) {
            self.dragScrollView.scrollEnabled = YES;
            self.dragScrollView = nil;
        }
        if (self.dragProxyView) {
            [self.dragProxyView removeFromSuperview];
            self.dragProxyView = nil;
        }
        UIView *snap = HW18SharedManager().snapPreviewView;
        if (snap) {
            [snap removeFromSuperview];
            snap.hidden = YES;
        }
        self.alpha = 1.0f;

        if (lp.state == UIGestureRecognizerStateEnded) {
            self.config.page = self.dragPreviewPage;
            self.config.col  = self.dragPreviewCol;
            self.config.row  = self.dragPreviewRow;
            [HW18SharedManager() savePrefsToDisk];
        }
        [HW18SharedManager() refreshAllPagesRelayout:YES];
    }
}

@end

// ============================================================================
// HW18Manager Implementation
// ============================================================================
@implementation HW18Manager

+ (HW18Manager *)shared {
    static HW18Manager *inst = nil;
    if (!inst) {
        inst = [[HW18Manager alloc] init];
    }
    return inst;
}

- (id)init {
    self = [super init];
    if (self) {
        self.masterEnabled = YES;
        self.showLabels = YES;
        self.widgets = [NSMutableArray array];
        self.photoCache = [[NSCache alloc] init];
        self.photoCache.countLimit = 8;
        self.trackedListViews = [NSHashTable weakObjectsHashTable];
        self.extraPageViews = [NSMutableArray array];
        [self reloadPrefsFromDisk];
        self.cachedWeather = HW18LoadWeatherData();
        self.lastWeatherFetch = CFAbsoluteTimeGetCurrent();
    }
    return self;
}

- (void)reloadPrefsFromDisk {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kHW18PrefsPath];
    if (!prefs) {
        // First install default: 1 enabled 4x2 Weather widget, auto-placed onto last page (or new page if full)
        self.masterEnabled = YES;
        self.showLabels = YES;
        self.migratedLastPageV103 = YES;
        HW18WidgetConfig *defW = [[HW18WidgetConfig alloc] init];
        defW.widgetId = @"w_weather_default";
        defW.type = @"weather";
        defW.size = @"4x2";
        defW.theme = @"auto";
        defW.enabled = YES;
        defW.page = 0;
        defW.col = 0;
        defW.row = 0;
        defW.needsAutoPlace = YES;
        self.widgets = [NSMutableArray arrayWithObject:defW];
        [self savePrefsToDisk];
        return;
    }

    id enObj = [prefs objectForKey:@"enabled"];
    self.masterEnabled = (enObj && [enObj respondsToSelector:@selector(boolValue)]) ? [enObj boolValue] : YES;
    id lbObj = [prefs objectForKey:@"showLabels"];
    self.showLabels = (lbObj && [lbObj respondsToSelector:@selector(boolValue)]) ? [lbObj boolValue] : YES;
    id migObj = [prefs objectForKey:@"migratedLastPageV103"];
    self.migratedLastPageV103 = (migObj && [migObj respondsToSelector:@selector(boolValue)]) ? [migObj boolValue] : NO;
    id pcObj = [prefs objectForKey:@"springboardPageIconCounts"];
    if ([pcObj isKindOfClass:[NSArray class]]) self.lastPublishedPageCounts = (NSArray *)pcObj;

    [self.widgets removeAllObjects];
    NSArray *arr = [prefs objectForKey:@"widgets"];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (id item in arr) {
            HW18WidgetConfig *cfg = [HW18WidgetConfig fromDictionary:item];
            if (cfg) [self.widgets addObject:cfg];
        }
    }
    [self.photoCache removeAllObjects];
    self.configVersion += 1;
}

- (void)savePrefsToDisk {
    self.isSavingInternally = YES;
    self.configVersion += 1;
    NSMutableArray *arr = [NSMutableArray array];
    for (HW18WidgetConfig *cfg in self.widgets) {
        [arr addObject:[cfg toDictionary]];
    }
    NSMutableDictionary *root = [NSMutableDictionary dictionary];
    [root setObject:[NSNumber numberWithBool:self.masterEnabled] forKey:@"enabled"];
    [root setObject:[NSNumber numberWithBool:self.showLabels] forKey:@"showLabels"];
    [root setObject:[NSNumber numberWithBool:self.migratedLastPageV103] forKey:@"migratedLastPageV103"];
    if (self.lastPublishedPageCounts.count > 0) {
        [root setObject:self.lastPublishedPageCounts forKey:@"springboardPageIconCounts"];
    }
    [root setObject:arr forKey:@"widgets"];
    [root writeToFile:kHW18PrefsPath atomically:YES];
    self.isSavingInternally = NO;
}

- (NSArray *)enabledWidgetsForPage:(NSInteger)page {
    if (!self.masterEnabled || page < 0) return [NSArray array];
    NSMutableArray *res = [NSMutableArray array];
    for (HW18WidgetConfig *cfg in self.widgets) {
        if (cfg.enabled && cfg.page == page) [res addObject:cfg];
    }
    return res;
}

- (void)computeOccupiedGrid:(BOOL[4][4])grid forPage:(NSInteger)page excludingWidgetId:(NSString *)excludeId {
    for (int r = 0; r < 4; r++) {
        for (int c = 0; c < 4; c++) grid[r][c] = NO;
    }
    if (!self.masterEnabled || page < 0) return;
    for (HW18WidgetConfig *cfg in self.widgets) {
        if (!cfg.enabled || cfg.page != page) continue;
        if (excludeId && [cfg.widgetId isEqualToString:excludeId]) continue;
        NSInteger sc = [cfg spanCols];
        NSInteger sr = [cfg spanRows];
        for (NSInteger r = cfg.row; r < cfg.row + sr && r < 4; r++) {
            for (NSInteger c = cfg.col; c < cfg.col + sc && c < 4; c++) {
                if (r >= 0 && c >= 0) grid[r][c] = YES;
            }
        }
    }
}

- (BOOL)canPlaceWidget:(HW18WidgetConfig *)cfg onPage:(NSInteger)page col:(NSInteger)col row:(NSInteger)row {
    NSInteger sc = [cfg spanCols];
    NSInteger sr = [cfg spanRows];
    if (col < 0 || row < 0 || col + sc > 4 || row + sr > 4) return NO;
    BOOL occ[4][4];
    [self computeOccupiedGrid:occ forPage:page excludingWidgetId:cfg.widgetId];
    for (NSInteger r = row; r < row + sr; r++) {
        for (NSInteger c = col; c < col + sc; c++) {
            if (occ[r][c]) return NO;
        }
    }
    return YES;
}

- (void)registerListView:(SBIconListView *)lv {
    if (HW18IsHomePageListView(lv) && ![self.trackedListViews containsObject:lv]) {
        [self.trackedListViews addObject:lv];
    }
}

static void HW18CollectHomeListViewsInTree(UIView *root, NSMutableArray *outArr, int depth) {
    if (!root || depth > 8) return;
    if (HW18IsHomePageListView(root)) {
        if (![outArr containsObject:root]) [outArr addObject:root];
        return;
    }
    for (UIView *sub in root.subviews) {
        HW18CollectHomeListViewsInTree(sub, outArr, depth + 1);
    }
}

- (NSArray *)orderedNativeListViews {
    NSMutableArray *found = [NSMutableArray array];

    // 1. Collect from tracked list views and their superview (SBIconScrollView holds ALL pages!)
    for (SBIconListView *lv in self.trackedListViews.allObjects) {
        if (!HW18IsHomePageListView(lv)) continue;
        if (![found containsObject:lv]) [found addObject:lv];
        if (lv.superview) {
            for (UIView *sib in lv.superview.subviews) {
                if (HW18IsHomePageListView(sib) && ![found containsObject:sib]) {
                    [found addObject:sib];
                }
            }
        }
    }

    // 2. Fallback: discover directly from SBIconController
    if (found.count == 0) {
        Class icCls = NSClassFromString(@"SBIconController");
        if (icCls && [icCls respondsToSelector:@selector(sharedInstance)]) {
            SBIconController *ic = [icCls sharedInstance];
            if (ic && [ic respondsToSelector:@selector(currentRootIconList)]) {
                UIView *cur = [ic currentRootIconList];
                if (cur && cur.superview) {
                    for (UIView *sib in cur.superview.subviews) {
                        if (HW18IsHomePageListView(sib) && ![found containsObject:sib]) {
                            [found addObject:sib];
                        }
                    }
                }
            }
            if (found.count == 0 && ic && [ic respondsToSelector:@selector(contentView)]) {
                HW18CollectHomeListViewsInTree([ic contentView], found, 0);
            }
        }
    }

    // Sort strictly by frame.origin.x ascending -> index 0 = Page 1, index 1 = Page 2 (ignores Spotlight at x=0!)
    [found sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        if (a.frame.origin.x < b.frame.origin.x) return NSOrderedAscending;
        if (a.frame.origin.x > b.frame.origin.x) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    for (SBIconListView *lv in found) {
        [self registerListView:lv];
    }
    return found;
}

- (NSInteger)appIconCountOnListView:(SBIconListView *)lv {
    if (!lv) return 0;
    SBIconListModel *m = [lv respondsToSelector:@selector(model)] ? [lv model] : nil;
    if (m && [m respondsToSelector:@selector(icons)]) {
        NSArray *icons = [m icons];
        if ([icons isKindOfClass:[NSArray class]]) return (NSInteger)icons.count;
    }
    Class ivCls = NSClassFromString(@"SBIconView");
    NSInteger cnt = 0;
    if (ivCls) {
        for (UIView *sub in lv.subviews) {
            if ([sub isKindOfClass:ivCls]) cnt++;
        }
    }
    return cnt;
}

- (void)publishPageIconCountsFromNativeLists:(NSArray *)nativeLists {
    if (nativeLists.count == 0) return;
    NSMutableArray *counts = [NSMutableArray array];
    for (SBIconListView *lv in nativeLists) {
        [counts addObject:[NSNumber numberWithInteger:[self appIconCountOnListView:lv]]];
    }
    if (!self.lastPublishedPageCounts || ![self.lastPublishedPageCounts isEqualToArray:counts]) {
        self.lastPublishedPageCounts = counts;
        [self savePrefsToDisk];
    }
}

- (void)autoPlaceWidgetOnLastOrNewPage:(HW18WidgetConfig *)cfg nativeLists:(NSArray *)nativeLists {
    NSInteger nativeCount = (NSInteger)nativeLists.count;
    NSInteger maxOtherPage = MAX(0, nativeCount - 1);
    for (HW18WidgetConfig *other in self.widgets) {
        if (other == cfg || !other.enabled) continue;
        if (other.page > maxOtherPage) maxOtherPage = other.page;
    }
    NSInteger lastPage = maxOtherPage;
    NSInteger appIcons = (lastPage >= 0 && lastPage < nativeCount)
        ? [self appIconCountOnListView:[nativeLists objectAtIndex:(NSUInteger)lastPage]]
        : 0;

    // Count widget cells already occupied on lastPage
    BOOL occ[4][4];
    [self computeOccupiedGrid:occ forPage:lastPage excludingWidgetId:cfg.widgetId];
    NSInteger occWidgetCells = 0;
    for (int r = 0; r < 4; r++) {
        for (int c = 0; c < 4; c++) {
            if (occ[r][c]) occWidgetCells++;
        }
    }

    NSInteger spanC = [cfg spanCols];
    NSInteger spanR = [cfg spanRows];
    NSInteger needCells = spanC * spanR;
    BOOL placedOnLast = NO;

    if (appIcons + occWidgetCells + needCells <= 16) {
        // Prefer placing below existing app rows when apps occupy the top rows, else top-left
        NSInteger appRows = (appIcons + 3) / 4;
        NSInteger prefRowOrder[3] = { 0, 2, 1 };
        if (appRows >= 1 && appRows <= 2) {
            prefRowOrder[0] = 2; prefRowOrder[1] = 0; prefRowOrder[2] = 1;
        }
        for (int ri = 0; ri < 3 && !placedOnLast; ri++) {
            NSInteger r = prefRowOrder[ri];
            if (r + spanR > 4) continue;
            for (NSInteger c = 0; c <= 4 - spanC && !placedOnLast; c += 2) {
                if ([self canPlaceWidget:cfg onPage:lastPage col:c row:r]) {
                    cfg.page = lastPage;
                    cfg.col = c;
                    cfg.row = r;
                    placedOnLast = YES;
                }
            }
        }
    }

    if (!placedOnLast) {
        // Not enough room on last page -> create a brand-new page!
        cfg.page = lastPage + 1;
        cfg.col = 0;
        cfg.row = 0;
    }
    cfg.needsAutoPlace = NO;
}

- (void)processAutoPlaceAndMigration:(NSArray *)nativeLists {
    if (nativeLists.count == 0) return;
    BOOL changed = NO;

    // One-time v1.0.3 migration: if upgrade from v1.0.2 left default Weather widget overlapping a full Page 1, move it cleanly!
    if (!self.migratedLastPageV103) {
        self.migratedLastPageV103 = YES;
        changed = YES;
        for (HW18WidgetConfig *cfg in self.widgets) {
            if (cfg.enabled && cfg.page == 0 && [cfg.widgetId isEqualToString:@"w_weather_default"]) {
                NSInteger p0Icons = [self appIconCountOnListView:[nativeLists objectAtIndex:0]];
                if (p0Icons + ([cfg spanCols] * [cfg spanRows]) > 16) {
                    cfg.needsAutoPlace = YES;
                }
            }
        }
    }

    for (HW18WidgetConfig *cfg in self.widgets) {
        if (cfg.needsAutoPlace) {
            [self autoPlaceWidgetOnLastOrNewPage:cfg nativeLists:nativeLists];
            changed = YES;
        }
    }
    if (changed) {
        [self savePrefsToDisk];
    }
}

- (NSInteger)maxEnabledWidgetPage {
    if (!self.masterEnabled) return -1;
    NSInteger maxP = -1;
    for (HW18WidgetConfig *cfg in self.widgets) {
        if (cfg.enabled && cfg.page > maxP) maxP = cfg.page;
    }
    return maxP;
}

- (void)ensureExtraPagesForNativeLists:(NSArray *)nativeLists {
    if (nativeLists.count == 0) return;
    SBIconListView *firstLV = [nativeLists objectAtIndex:0];
    SBIconListView *lastLV  = [nativeLists lastObject];
    if (![firstLV.superview isKindOfClass:[UIScrollView class]]) return;
    UIScrollView *sv = (UIScrollView *)firstLV.superview;

    NSInteger nativeCount = (NSInteger)nativeLists.count;
    NSInteger maxWPage = [self maxEnabledWidgetPage];
    NSInteger neededExtra = (maxWPage >= nativeCount) ? (maxWPage - nativeCount + 1) : 0;

    CGFloat pageW = MAX(320.0f, firstLV.bounds.size.width);
    CGFloat pageH = MAX(340.0f, firstLV.bounds.size.height);
    CGFloat pageY = firstLV.frame.origin.y;
    CGFloat baseX = lastLV.frame.origin.x + pageW;

    while ((NSInteger)self.extraPageViews.count > neededExtra) {
        HW18ExtraPageView *stale = [self.extraPageViews lastObject];
        [stale removeFromSuperview];
        [self.extraPageViews removeLastObject];
    }
    while ((NSInteger)self.extraPageViews.count < neededExtra) {
        HW18ExtraPageView *ep = [[HW18ExtraPageView alloc] initWithFrame:CGRectZero];
        ep.backgroundColor = [UIColor clearColor];
        ep.userInteractionEnabled = YES;
        [self.extraPageViews addObject:ep];
        [sv addSubview:ep];
    }

    for (NSInteger i = 0; i < (NSInteger)self.extraPageViews.count; i++) {
        HW18ExtraPageView *ep = [self.extraPageViews objectAtIndex:(NSUInteger)i];
        ep.pageIndex = nativeCount + i;
        CGRect f = CGRectMake(baseX + (CGFloat)i * pageW, pageY, pageW, pageH);
        if (!CGRectEqualToRect(ep.frame, f)) ep.frame = f;
        if (ep.superview != sv) [sv addSubview:ep];
    }

    // Ensure scrollView contentSize covers every extra page
    if (neededExtra > 0) {
        CGFloat wantW = baseX + (CGFloat)neededExtra * pageW;
        if (sv.contentSize.width < wantW - 0.5f) {
            sv.contentSize = CGSizeMake(wantW, sv.contentSize.height);
        }
    }

    // Sync SBIconListPageControl dot count
    UIView *root = sv.superview;
    if (root) {
        NSInteger totalPages = nativeCount + neededExtra;
        for (UIView *sub in root.subviews) {
            if ([sub isKindOfClass:[UIPageControl class]]) {
                UIPageControl *pc = (UIPageControl *)sub;
                if (pc.numberOfPages < totalPages) {
                    pc.numberOfPages = totalPages;
                }
            }
        }
    }
}

- (CGFloat)minimumScrollContentWidthForScrollView:(UIScrollView *)sv {
    if (!sv || !self.masterEnabled) return 0.0f;
    NSArray *natives = [self orderedNativeListViews];
    if (natives.count == 0) return 0.0f;
    SBIconListView *firstLV = [natives objectAtIndex:0];
    if (firstLV.superview != sv) return 0.0f;
    NSInteger nativeCount = (NSInteger)natives.count;
    NSInteger maxWPage = [self maxEnabledWidgetPage];
    if (maxWPage < nativeCount) return 0.0f;
    SBIconListView *lastLV = [natives lastObject];
    CGFloat pageW = MAX(320.0f, firstLV.bounds.size.width);
    return lastLV.frame.origin.x + pageW * (CGFloat)(maxWPage - nativeCount + 2);
}

- (NSInteger)minimumPageCountForPageControl:(UIPageControl *)pc {
    if (!pc || !self.masterEnabled) return 0;
    NSInteger maxWPage = [self maxEnabledWidgetPage];
    if (maxWPage < 0) return 0;
    return maxWPage + 1;
}

- (NSArray *)orderedAllPageViews {
    NSArray *natives = [self orderedNativeListViews];
    [self ensureExtraPagesForNativeLists:natives];
    NSMutableArray *all = [NSMutableArray arrayWithArray:natives];
    for (HW18ExtraPageView *ep in self.extraPageViews) {
        [all addObject:ep];
    }
    return all;
}

- (NSInteger)pageIndexForPageView:(UIView *)pv {
    if (!pv) return -1;
    if ([pv isKindOfClass:[HW18ExtraPageView class]]) {
        return ((HW18ExtraPageView *)pv).pageIndex;
    }
    if (!HW18IsHomePageListView(pv)) return -1;
    [self registerListView:(SBIconListView *)pv];
    NSArray *ordered = [self orderedNativeListViews];
    NSUInteger idx = [ordered indexOfObjectIdenticalTo:pv];
    if (idx != NSNotFound) return (NSInteger)idx;
    return -1;
}

- (CGRect)frameForWidget:(HW18WidgetConfig *)cfg inPageView:(UIView *)pv includeLabel:(BOOL)includeLabel {
    NSInteger sc = [cfg spanCols];
    NSInteger sr = [cfg spanRows];
    NSInteger c0 = MAX(0, MIN(4 - sc, cfg.col));
    NSInteger r0 = MAX(0, MIN(4 - sr, cfg.row));
    NSInteger c1 = c0 + sc - 1;
    NSInteger r1 = r0 + sr - 1;

    // For extra virtual pages, borrow exact icon-grid origins from native Page 1!
    UIView *metricLV = pv;
    if (![metricLV respondsToSelector:@selector(originForIconAtX:Y:)]) {
        NSArray *natives = [self orderedNativeListViews];
        if (natives.count > 0) metricLV = [natives objectAtIndex:0];
    }

    CGPoint p0 = [metricLV respondsToSelector:@selector(originForIconAtX:Y:)]
        ? [(SBIconListView *)metricLV originForIconAtX:(unsigned int)c0 Y:(unsigned int)r0]
        : CGPointMake(16.0f + c0 * 76.0f, 14.0f + r0 * 88.0f);
    CGPoint p1 = [metricLV respondsToSelector:@selector(originForIconAtX:Y:)]
        ? [(SBIconListView *)metricLV originForIconAtX:(unsigned int)c1 Y:(unsigned int)r1]
        : CGPointMake(16.0f + c1 * 76.0f, 14.0f + r1 * 88.0f);
    CGFloat iconSide = 59.0f;
    CGFloat x = p0.x;
    CGFloat y = p0.y;
    CGFloat w = MAX(110.0f, (p1.x + iconSide) - p0.x);
    CGFloat cardH = MAX(110.0f, (p1.y + iconSide) - p0.y);
    CGFloat totalH = (includeLabel && self.showLabels) ? (cardH + 16.0f) : cardH;
    return CGRectMake(x, y, w, totalH);
}

- (void)reflowIconSubviewsInListView:(SBIconListView *)lv {
    if (!HW18IsHomePageListView(lv)) return;
    NSInteger page = [self pageIndexForPageView:lv];
    if (page < 0) return;

    BOOL occ[4][4];
    [self computeOccupiedGrid:occ forPage:page excludingWidgetId:nil];
    BOOL anyOccupied = NO;
    int freeX[16];
    int freeY[16];
    int freeCount = 0;
    for (int r = 0; r < 4; r++) {
        for (int c = 0; c < 4; c++) {
            if (occ[r][c]) {
                anyOccupied = YES;
            } else {
                freeX[freeCount] = c;
                freeY[freeCount] = r;
                freeCount++;
            }
        }
    }
    if (!anyOccupied) return;

    SBIconListModel *m = [lv respondsToSelector:@selector(model)] ? [lv model] : nil;
    NSArray *modelIcons = (m && [m respondsToSelector:@selector(icons)]) ? [m icons] : nil;
    Class iconViewCls = NSClassFromString(@"SBIconView");
    if (!iconViewCls) return;

    for (UIView *sub in lv.subviews) {
        if (![sub isKindOfClass:iconViewCls]) continue;
        SBIconView *iv = (SBIconView *)sub;
        id icon = [iv respondsToSelector:@selector(icon)] ? [iv icon] : nil;
        if (!icon || !modelIcons) continue;
        NSUInteger idx = [modelIcons indexOfObjectIdenticalTo:icon];
        if (idx == NSNotFound || (int)idx >= freeCount) continue;

        CGPoint origin = [lv respondsToSelector:@selector(originForIconAtX:Y:)]
            ? [lv originForIconAtX:(unsigned int)freeX[idx] Y:(unsigned int)freeY[idx]]
            : CGPointMake(16.0f + freeX[idx] * 76.0f, 14.0f + freeY[idx] * 88.0f);
        CGRect f = iv.frame;
        if (fabsf((float)(f.origin.x - origin.x)) > 0.5f || fabsf((float)(f.origin.y - origin.y)) > 0.5f) {
            f.origin = origin;
            iv.frame = f;
        }
    }
}

- (void)syncWidgetsInPageView:(UIView *)pv {
    if (!pv) return;
    if (self.activeDraggingCard != nil) return;
    if (HW18IsHomePageListView(pv)) [self registerListView:(SBIconListView *)pv];
    NSInteger page = [self pageIndexForPageView:pv];
    if (page < 0) return;

    NSArray *want = [self enabledWidgetsForPage:page];
    NSMutableDictionary *existingById = [NSMutableDictionary dictionary];
    for (UIView *sub in [pv.subviews copy]) {
        if ([sub isKindOfClass:[HW18WidgetCardView class]]) {
            HW18WidgetCardView *card = (HW18WidgetCardView *)sub;
            if (card.config.widgetId && ![existingById objectForKey:card.config.widgetId]) {
                [existingById setObject:card forKey:card.config.widgetId];
            } else {
                // Remove any orphaned or duplicate card immediately
                [card removeFromSuperview];
            }
        }
    }

    NSMutableSet *keptIds = [NSMutableSet set];
    for (HW18WidgetConfig *cfg in want) {
        [keptIds addObject:cfg.widgetId];
        HW18WidgetCardView *card = [existingById objectForKey:cfg.widgetId];
        CGRect targetF = [self frameForWidget:cfg inPageView:pv includeLabel:YES];
        if (!card) {
            card = [[HW18WidgetCardView alloc] initWithConfig:cfg];
            card.tag = kHW18WidgetTagBase;
            card.appliedVersion = self.configVersion;
            card.frame = targetF;
            [pv addSubview:card];
            if (self.widgetsScattered) {
                card.transform = [self scatterTransformForCard:card inPageView:pv];
                card.alpha = 0.0f;
            }
        } else {
            // Update bounds & center directly so resizing (2x2 <-> 4x2) works even while scattered behind Settings.app!
            CGRect targetBounds = CGRectMake(0.0f, 0.0f, targetF.size.width, targetF.size.height);
            CGPoint targetCenter = CGPointMake(CGRectGetMidX(targetF), CGRectGetMidY(targetF));
            BOOL geomChanged = (!CGRectEqualToRect(card.bounds, targetBounds) ||
                                fabsf((float)(card.center.x - targetCenter.x)) > 0.5f ||
                                fabsf((float)(card.center.y - targetCenter.y)) > 0.5f);
            if (geomChanged) {
                card.bounds = targetBounds;
                card.center = targetCenter;
                [card setNeedsLayout];
                if (self.widgetsScattered) {
                    card.transform = [self scatterTransformForCard:card inPageView:pv];
                }
            }
            if (card.appliedVersion != self.configVersion) {
                card.appliedVersion = self.configVersion;
                [card applyConfig:cfg showLabel:self.showLabels];
            }
        }
    }

    for (NSString *wid in existingById) {
        if (![keptIds containsObject:wid]) {
            UIView *stale = [existingById objectForKey:wid];
            [stale removeFromSuperview];
        }
    }

    if (HW18IsHomePageListView(pv)) {
        [self reflowIconSubviewsInListView:(SBIconListView *)pv];
        // Ensure widgets are ALWAYS above any SBIconView (guarded so zero layoutSubviews recursion!)
        Class iconViewCls = NSClassFromString(@"SBIconView");
        if (iconViewCls && want.count > 0) {
            NSInteger highestIconIdx = -1;
            NSArray *subs = pv.subviews;
            for (NSInteger i = 0; i < (NSInteger)subs.count; i++) {
                if ([[subs objectAtIndex:(NSUInteger)i] isKindOfClass:iconViewCls]) highestIconIdx = i;
            }
            if (highestIconIdx >= 0) {
                for (UIView *sub in [subs copy]) {
                    if ([sub isKindOfClass:[HW18WidgetCardView class]]) {
                        NSUInteger wIdx = [pv.subviews indexOfObjectIdenticalTo:sub];
                        if (wIdx != NSNotFound && (NSInteger)wIdx < highestIconIdx) {
                            [pv bringSubviewToFront:sub];
                        }
                    }
                }
            }
        }
    }
}

- (void)refreshAllPagesRelayout:(BOOL)relayoutIcons {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!self.cachedWeather || !self.cachedWeather.valid || (now - self.lastWeatherFetch > 300.0)) {
        self.cachedWeather = HW18LoadWeatherData();
        self.lastWeatherFetch = now;
    }

    NSArray *natives = [self orderedNativeListViews];
    [self publishPageIconCountsFromNativeLists:natives];
    [self processAutoPlaceAndMigration:natives];
    [self ensureExtraPagesForNativeLists:natives];

    for (SBIconListView *lv in natives) {
        if (relayoutIcons) {
            if ([lv respondsToSelector:@selector(setIconsNeedLayout)]) [lv setIconsNeedLayout];
            if ([lv respondsToSelector:@selector(layoutIconsNow)]) [lv layoutIconsNow];
        }
        [self syncWidgetsInPageView:lv];
    }
    for (HW18ExtraPageView *ep in self.extraPageViews) {
        [self syncWidgetsInPageView:ep];
    }
}

- (void)refreshAllContent {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!self.cachedWeather || !self.cachedWeather.valid || (now - self.lastWeatherFetch > 180.0)) {
        self.cachedWeather = HW18LoadWeatherData();
        self.lastWeatherFetch = now;
    }
    for (UIView *pv in [self orderedAllPageViews]) {
        for (UIView *sub in pv.subviews) {
            if ([sub isKindOfClass:[HW18WidgetCardView class]]) {
                [(HW18WidgetCardView *)sub refreshContentWithWeather:self.cachedWeather];
            }
        }
    }
    if (gHW18TodayView) {
        [gHW18TodayView refreshContentWithWeather:self.cachedWeather];
    }
}

- (CGAffineTransform)scatterTransformForCard:(HW18WidgetCardView *)card inPageView:(UIView *)pv {
    CGFloat pw = (pv && pv.bounds.size.width >= 200.0f) ? pv.bounds.size.width : 320.0f;
    CGFloat ph = (pv && pv.bounds.size.height >= 200.0f) ? pv.bounds.size.height : 372.0f;
    CGFloat dx = card.center.x - (pw * 0.5f);
    CGFloat dy = card.center.y - (ph * 0.5f);
    if (fabsf((float)dx) < 12.0f && fabsf((float)dy) < 12.0f) {
        dy = -65.0f;
    }
    CGFloat tx = dx * 2.35f;
    CGFloat ty = dy * 2.25f;
    return CGAffineTransformConcat(CGAffineTransformMakeScale(1.48f, 1.48f),
                                   CGAffineTransformMakeTranslation(tx, ty));
}

- (void)setWidgetsScattered:(BOOL)scattered animated:(BOOL)animated delay:(NSTimeInterval)delay {
    if (self.activeDraggingCard != nil) return;
    // Do not let redundant iOS 6 restoreIconList/finishedUnscattering cancel our timed unlock fly-in!
    if (!scattered && CFAbsoluteTimeGetCurrent() < self.unlockAnimatingUntil) return;
    if (scattered == self.widgetsScattered && animated) return;
    self.widgetsScattered = scattered;
    self.scatterAnimGen += 1;
    NSUInteger myGen = self.scatterAnimGen;

    NSArray *pages = [self orderedAllPageViews];
    NSMutableArray *cards = [NSMutableArray array];
    for (UIView *pv in pages) {
        for (UIView *sub in pv.subviews) {
            if ([sub isKindOfClass:[HW18WidgetCardView class]]) {
                HW18WidgetCardView *card = (HW18WidgetCardView *)sub;
                if (!card.isDragging) [cards addObject:card];
            }
        }
    }
    if (cards.count == 0) return;

    if (!animated) {
        for (HW18WidgetCardView *card in cards) {
            [card.layer removeAllAnimations];
            card.layer.shouldRasterize = NO;
            if (scattered) {
                card.transform = [self scatterTransformForCard:card inPageView:card.superview];
                card.alpha = 0.0f;
            } else {
                card.transform = CGAffineTransformIdentity;
                card.alpha = 1.0f;
            }
        }
        return;
    }

    CGFloat scale = [UIScreen mainScreen].scale;
    for (HW18WidgetCardView *card in cards) {
        card.layer.shouldRasterize = YES;
        card.layer.rasterizationScale = scale;
        // If unscattering while currently at identity, jump to scattered start pose first so it visibly flies in!
        if (!scattered && CGAffineTransformIsIdentity(card.transform) && card.alpha > 0.9f) {
            card.transform = [self scatterTransformForCard:card inPageView:card.superview];
            card.alpha = 0.0f;
        }
    }

    NSTimeInterval dur = scattered ? 0.34 : 0.44;
    NSTimeInterval dly = MAX(0.0, MIN(0.40, delay));
    UIViewAnimationOptions opts = (scattered ? UIViewAnimationOptionCurveEaseIn : UIViewAnimationOptionCurveEaseOut) | UIViewAnimationOptionBeginFromCurrentState;

    [UIView animateWithDuration:dur delay:dly options:opts animations:^{
        for (HW18WidgetCardView *card in cards) {
            if (scattered) {
                card.transform = [self scatterTransformForCard:card inPageView:card.superview];
                card.alpha = 0.0f;
            } else {
                card.transform = CGAffineTransformIdentity;
                card.alpha = 1.0f;
            }
        }
    } completion:^(BOOL finished) {
        if (self.scatterAnimGen != myGen) return;
        for (HW18WidgetCardView *card in cards) {
            card.layer.shouldRasterize = NO;
            if (!self.widgetsScattered) {
                card.transform = CGAffineTransformIdentity;
                card.alpha = 1.0f;
            }
        }
    }];
}

- (void)playUnlockFlyInAnimation {
    if (self.activeDraggingCard != nil) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - self.lastUnlockFlyInTime < 0.65) return;
    self.lastUnlockFlyInTime = now;
    self.unlockAnimatingUntil = now + 0.68;

    NSArray *pages = [self orderedAllPageViews];
    NSMutableArray *cards = [NSMutableArray array];
    for (UIView *pv in pages) {
        for (UIView *sub in pv.subviews) {
            if ([sub isKindOfClass:[HW18WidgetCardView class]]) {
                HW18WidgetCardView *card = (HW18WidgetCardView *)sub;
                if (!card.isDragging) [cards addObject:card];
            }
        }
    }
    if (cards.count == 0) {
        self.widgetsScattered = NO;
        return;
    }

    // Force widgets to scattered outer start pose right as Lock Screen lifts, then swoop in visibly!
    self.scatterAnimGen += 1;
    NSUInteger myGen = self.scatterAnimGen;
    self.widgetsScattered = NO;

    CGFloat scale = [UIScreen mainScreen].scale;
    for (HW18WidgetCardView *card in cards) {
        [card.layer removeAllAnimations];
        card.layer.shouldRasterize = YES;
        card.layer.rasterizationScale = scale;
        card.transform = [self scatterTransformForCard:card inPageView:card.superview];
        card.alpha = 0.0f;
    }

    [UIView animateWithDuration:0.46
                          delay:0.12
                        options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState)
                     animations:^{
        for (HW18WidgetCardView *card in cards) {
            card.transform = CGAffineTransformIdentity;
            card.alpha = 1.0f;
        }
    } completion:^(BOOL finished) {
        if (self.scatterAnimGen != myGen) return;
        for (HW18WidgetCardView *card in cards) {
            card.layer.shouldRasterize = NO;
            card.transform = CGAffineTransformIdentity;
            card.alpha = 1.0f;
        }
    }];
}

static BOOL HW18IsUnlockedOnHomeScreen(void) {
    Class awayCls = NSClassFromString(@"SBAwayController");
    if (awayCls && [awayCls respondsToSelector:@selector(sharedAwayControllerIfExists)]) {
        id away = ((id (*)(id, SEL))objc_msgSend)(awayCls, @selector(sharedAwayControllerIfExists));
        if (away && [away respondsToSelector:@selector(isLocked)]) {
            BOOL locked = ((BOOL (*)(id, SEL))objc_msgSend)(away, @selector(isLocked));
            if (locked) return NO;
        }
    }
    UIApplication *app = [UIApplication sharedApplication];
    SEL frontSel = NSSelectorFromString(@"_accessibilityFrontMostApplication");
    if (app && [app respondsToSelector:frontSel]) {
        id front = ((id (*)(id, SEL))objc_msgSend)(app, frontSel);
        if (front != nil) return NO;
    }
    return YES;
}

- (void)restoreWidgetsIfOnHomeScreenAnimated:(BOOL)animated {
    if (!self.widgetsScattered) return;
    if (CFAbsoluteTimeGetCurrent() < self.unlockAnimatingUntil) return;
    if (HW18IsUnlockedOnHomeScreen()) {
        [self setWidgetsScattered:NO animated:animated delay:0.0];
    }
}

- (void)launchBundleIdentifier:(NSString *)bundleID {
    if (bundleID.length == 0) return;
    Class acCls = NSClassFromString(@"SBApplicationController");
    Class uiCls = NSClassFromString(@"SBUIController");
    if (acCls && uiCls && [acCls respondsToSelector:@selector(sharedInstance)] && [uiCls respondsToSelector:@selector(sharedInstance)]) {
        SBApplicationController *ac = [acCls sharedInstance];
        SBUIController *uic = [uiCls sharedInstance];
        if ([ac respondsToSelector:@selector(applicationWithDisplayIdentifier:)] && [uic respondsToSelector:@selector(activateApplicationAnimated:)]) {
            id app = [ac applicationWithDisplayIdentifier:bundleID];
            if (app) [uic activateApplicationAnimated:app];
        }
    }
}

@end

static HW18Manager *HW18SharedManager(void) {
    return [HW18Manager shared];
}

// ============================================================================
// Darwin Notification Callback (Live Settings -> Home Screen Reload)
// ============================================================================
static void HW18DarwinPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        HW18Manager *mgr = HW18SharedManager();
        if (mgr.isSavingInternally) return;
        [mgr reloadPrefsFromDisk];
        [mgr refreshAllPagesRelayout:YES];
    });
}

// ============================================================================
// SpringBoard Hooks: SBIconListView (Real iOS 6 Home Screen Page Class!)
// Strictly filtered via HW18IsHomePageListView so Dock & Folders are untouched.
// ============================================================================
static BOOL gHW18InIconAtPoint = NO;

static BOOL HW18RemapPointForHomeListView(SBIconListView *listView,
                                          CGPoint point,
                                          CGPoint *outRemapped,
                                          BOOL *outOverWidget,
                                          unsigned int *outFallbackIndex) {
    if (outOverWidget) *outOverWidget = NO;
    if (!HW18IsHomePageListView(listView)) return NO;
    HW18Manager *mgr = HW18SharedManager();
    if (!mgr.masterEnabled) return NO;
    NSInteger page = [mgr pageIndexForPageView:listView];
    if (page < 0) return NO;

    BOOL occ[4][4];
    [mgr computeOccupiedGrid:occ forPage:page excludingWidgetId:nil];
    BOOL anyOccupied = NO;
    for (int r = 0; r < 4 && !anyOccupied; r++) {
        for (int c = 0; c < 4; c++) {
            if (occ[r][c]) { anyOccupied = YES; break; }
        }
    }
    if (!anyOccupied) return NO;

    // Locate the closest visual grid cell (r, c) to the touch point
    int bestR = 0, bestC = 0;
    CGPoint bestOrigin = CGPointZero;
    CGFloat bestDistSq = 1e12f;
    for (int r = 0; r < 4; r++) {
        for (int c = 0; c < 4; c++) {
            CGPoint o = [listView originForIconAtX:(unsigned int)c Y:(unsigned int)r];
            CGFloat dx = point.x - (o.x + 28.5f);
            CGFloat dy = point.y - (o.y + 28.5f);
            CGFloat d2 = dx * dx + dy * dy;
            if (d2 < bestDistSq) {
                bestDistSq = d2;
                bestR = r;
                bestC = c;
                bestOrigin = o;
            }
        }
    }

    // Count free cells preceding (bestR, bestC) -> exact logical modelIndex at this visual cell!
    unsigned int modelIdx = 0;
    for (int r = 0; r < 4; r++) {
        for (int c = 0; c < 4; c++) {
            if (r == bestR && c == bestC) goto foundCell;
            if (!occ[r][c]) modelIdx++;
        }
    }
foundCell:
    if (occ[bestR][bestC]) {
        if (outOverWidget) *outOverWidget = YES;
        if (outFallbackIndex) *outFallbackIndex = modelIdx;
        return YES;
    }

    unsigned int stockR = modelIdx / 4;
    unsigned int stockC = modelIdx % 4;
    CGPoint stockOrigin = [listView originForIconAtX:stockC Y:stockR];
    if (outRemapped) {
        *outRemapped = CGPointMake(point.x - bestOrigin.x + stockOrigin.x,
                                   point.y - bestOrigin.y + stockOrigin.y);
    }
    return YES;
}

// ============================================================================
// Authentic iOS 18 Today View (Replaces Left Spotlight Page, Zero Search Bar!)
// ============================================================================
@interface HW18TodayScrollView : UIScrollView
@end

@implementation HW18TodayScrollView

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.panGestureRecognizer) {
        CGPoint v = [self.panGestureRecognizer velocityInView:self];
        if (fabsf((float)v.x) > fabsf((float)v.y) * 1.30f) {
            return NO;
        }
    }
    return [super gestureRecognizerShouldBegin:gestureRecognizer];
}

- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    return YES;
}

@end

@interface HW18TodayView ()
@property (nonatomic, strong) HW18TodayScrollView *scrollView;
@property (nonatomic, strong) NSMutableArray *cards;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation HW18TodayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.cards = [NSMutableArray array];

        self.scrollView = [[HW18TodayScrollView alloc] initWithFrame:self.bounds];
        self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.scrollView.backgroundColor = [UIColor clearColor];
        self.scrollView.showsVerticalScrollIndicator = NO;
        self.scrollView.showsHorizontalScrollIndicator = NO;
        self.scrollView.alwaysBounceVertical = YES;
        self.scrollView.directionalLockEnabled = YES;
        self.scrollView.delaysContentTouches = NO;
        self.scrollView.canCancelContentTouches = YES;
        [self addSubview:self.scrollView];

        [self reloadPrefsAndRebuild];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (fabsf((float)(self.bounds.size.width - self.lastLayoutWidth)) > 2.0f && self.bounds.size.width >= 200.0f) {
        [self layoutCardFrames];
    }
}

- (NSArray *)loadTodayWidgetConfigs {
    NSDictionary *raw = [NSDictionary dictionaryWithContentsOfFile:kHW18TodayPrefsPath];
    NSArray *arr = [raw isKindOfClass:[NSDictionary class]] ? [raw objectForKey:@"widgets"] : nil;
    NSMutableArray *configs = [NSMutableArray array];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (id item in arr) {
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            HW18WidgetConfig *cfg = [HW18WidgetConfig fromDictionary:(NSDictionary *)item];
            if (cfg && cfg.enabled) {
                [configs addObject:cfg];
            }
        }
        return configs;
    }

    // Authentic iOS 18 default Today View stack (Weather 4x2, Battery 2x2 + Calendar 2x2, Music 4x2)
    NSDictionary *d1 = [NSDictionary dictionaryWithObjectsAndKeys:
        @"tv_weather", @"id", @"weather", @"type", @"4x2", @"size", @"auto", @"theme",
        [NSNumber numberWithBool:YES], @"enabled", nil];
    NSDictionary *d2 = [NSDictionary dictionaryWithObjectsAndKeys:
        @"tv_battery", @"id", @"battery", @"type", @"2x2", @"size", @"dark", @"theme",
        [NSNumber numberWithBool:YES], @"enabled", nil];
    NSDictionary *d3 = [NSDictionary dictionaryWithObjectsAndKeys:
        @"tv_calendar", @"id", @"calendar", @"type", @"2x2", @"size", @"light", @"theme",
        [NSNumber numberWithBool:YES], @"enabled", nil];
    NSDictionary *d4 = [NSDictionary dictionaryWithObjectsAndKeys:
        @"tv_music", @"id", @"music", @"type", @"4x2", @"size", @"dark", @"theme",
        [NSNumber numberWithBool:YES], @"enabled", nil];
    NSArray *defs = [NSArray arrayWithObjects:d1, d2, d3, d4, nil];
    for (NSDictionary *d in defs) {
        [configs addObject:[HW18WidgetConfig fromDictionary:d]];
    }
    return configs;
}

- (void)layoutCardFrames {
    CGFloat w = self.bounds.size.width;
    if (w < 200.0f) w = 320.0f;
    self.lastLayoutWidth = w;

    CGFloat pad = 14.0f;
    CGFloat gap = 12.0f;
    CGFloat fullW = w - pad * 2.0f;
    CGFloat halfW = floorf((float)((fullW - gap) * 0.5f));
    CGFloat cardH = 138.0f;
    CGFloat y = 34.0f;

    NSUInteger i = 0;
    while (i < self.cards.count) {
        HW18WidgetCardView *card = [self.cards objectAtIndex:i];
        BOOL isSmall = [card.config.size isEqualToString:@"2x2"];
        if (isSmall) {
            card.frame = CGRectMake(pad, y, halfW, cardH);
            if (!card.config.soloRow && i + 1 < self.cards.count) {
                HW18WidgetCardView *nextCard = [self.cards objectAtIndex:i + 1];
                if ([nextCard.config.size isEqualToString:@"2x2"] && !nextCard.config.soloRow) {
                    nextCard.frame = CGRectMake(pad + halfW + gap, y, halfW, cardH);
                    i += 2;
                    y += cardH + gap;
                    continue;
                }
            }
            i += 1;
            y += cardH + gap;
        } else {
            card.frame = CGRectMake(pad, y, fullW, cardH);
            i += 1;
            y += cardH + gap;
        }
    }

    self.scrollView.contentSize = CGSizeMake(w, MAX(self.bounds.size.height + 1.0f, y + 26.0f));
}

- (void)reloadPrefsAndRebuild {
    for (UIView *sub in [self.scrollView.subviews copy]) {
        [sub removeFromSuperview];
    }
    [self.cards removeAllObjects];

    NSArray *configs = [self loadTodayWidgetConfigs];
    HW18Manager *mgr = HW18SharedManager();
    if (!mgr.cachedWeather || !mgr.cachedWeather.valid) {
        mgr.cachedWeather = HW18LoadWeatherData();
        mgr.lastWeatherFetch = CFAbsoluteTimeGetCurrent();
    }

    for (HW18WidgetConfig *cfg in configs) {
        HW18WidgetCardView *card = [[HW18WidgetCardView alloc] initWithConfig:cfg];
        card.isTodayViewWidget = YES;
        [card applyConfig:cfg showLabel:NO];
        [card refreshContentWithWeather:mgr.cachedWeather];
        // Pre-bake each Today View card into a single flat GPU texture (eliminates 4x shadow+cornerRadius FBO passes during swipe!)
        card.layer.rasterizationScale = [UIScreen mainScreen].scale;
        card.layer.shouldRasterize = YES;
        [self.scrollView addSubview:card];
        [self.cards addObject:card];
    }
    gHW18TodayLastWeather = mgr.cachedWeather;
    [self layoutCardFrames];
}

- (void)refreshContentWithWeather:(HW18WeatherData *)weather {
    gHW18TodayLastWeather = weather;
    CGFloat sc = [UIScreen mainScreen].scale;
    for (HW18WidgetCardView *card in self.cards) {
        card.layer.shouldRasterize = NO;
        [card refreshContentWithWeather:weather];
        card.layer.rasterizationScale = sc;
        card.layer.shouldRasterize = YES;
    }
}

@end

static UIView *HW18FindWallpaperViewIn(UIView *v, int depth) {
    if (!v || depth > 6) return nil;
    NSString *cls = NSStringFromClass([v class]);
    if ([cls rangeOfString:@"WallpaperView"].location != NSNotFound &&
        v.bounds.size.width >= 200.0f && v.bounds.size.height >= 300.0f) {
        return v;
    }
    for (UIView *sub in v.subviews) {
        UIView *found = HW18FindWallpaperViewIn(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static UIImage *HW18CaptureBlurredWallpaper(UIWindow *win) {
    if (!win) return nil;
    UIView *wp = HW18FindWallpaperViewIn(win, 0);
    CGSize srcSize = wp ? wp.bounds.size : win.bounds.size;
    if (srcSize.width < 100.0f || srcSize.height < 100.0f) return nil;

    size_t width = 64;
    size_t height = (size_t)MAX(64.0f, floorf((float)(64.0f * (srcSize.height / srcSize.width))));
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
    CGBitmapInfo bi = (CGBitmapInfo)((uint32_t)kCGImageAlphaPremultipliedLast | (uint32_t)kCGBitmapByteOrder32Big);
    CGContextRef ctx = CGBitmapContextCreate(inBuf, width, height, 8, bytesPerRow, cs, bi);
    if (!ctx) {
        CGColorSpaceRelease(cs);
        free(inBuf);
        free(outBuf);
        return nil;
    }

    if (wp) {
        CGContextTranslateCTM(ctx, 0.0f, (CGFloat)height);
        CGContextScaleCTM(ctx, (CGFloat)width / srcSize.width, -((CGFloat)height / srcSize.height));
        [wp.layer renderInContext:ctx];
    } else {
        CGContextSetRGBFillColor(ctx, 0.08f, 0.10f, 0.14f, 1.0f);
        CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
    }
    CGContextRelease(ctx);

    vImage_Buffer src = { inBuf, height, width, bytesPerRow };
    vImage_Buffer dst = { outBuf, height, width, bytesPerRow };
    uint32_t kernel = 13;
    vImageBoxConvolve_ARGB8888(&src, &dst, NULL, 0, 0, kernel, kernel, NULL, kvImageEdgeExtend);
    vImageBoxConvolve_ARGB8888(&dst, &src, NULL, 0, 0, kernel, kernel, NULL, kvImageEdgeExtend);

    CGContextRef outCtx = CGBitmapContextCreate(inBuf, width, height, 8, bytesPerRow, cs, bi);
    UIImage *result = nil;
    if (outCtx) {
        // Subtle 26% dark tint matching real iOS 18 Today View frosted wallpaper veil
        CGContextSetRGBFillColor(outCtx, 0.0f, 0.0f, 0.0f, 0.26f);
        CGContextFillRect(outCtx, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
        CGImageRef imgRef = CGBitmapContextCreateImage(outCtx);
        if (imgRef) {
            result = [UIImage imageWithCGImage:imgRef];
            CGImageRelease(imgRef);
        }
        CGContextRelease(outCtx);
    }

    CGColorSpaceRelease(cs);
    free(inBuf);
    free(outBuf);
    return result;
}

static void HW18PrewarmTodayBlurBackdrop(UIScrollView *sv, BOOL forceRecapture) {
    if (!sv || !sv.superview || !sv.window) return;
    if (!HW18TodayViewIsEnabled()) return;
    if (forceRecapture || !gHW18CachedBlurredWallpaper) {
        UIImage *img = HW18CaptureBlurredWallpaper(sv.window);
        if (img) gHW18CachedBlurredWallpaper = img;
    }
    UIView *host = sv.superview;
    if (!gHW18TodayBlurView) {
        gHW18TodayBlurView = [[UIImageView alloc] initWithFrame:host.bounds];
        gHW18TodayBlurView.userInteractionEnabled = NO;
        gHW18TodayBlurView.contentMode = UIViewContentModeScaleAspectFill;
        gHW18TodayBlurView.clipsToBounds = YES;
        gHW18TodayBlurView.alpha = 0.0f;
        gHW18TodayBlurView.hidden = YES;
    }
    if (gHW18CachedBlurredWallpaper && gHW18TodayBlurView.image != gHW18CachedBlurredWallpaper) {
        gHW18TodayBlurView.image = gHW18CachedBlurredWallpaper;
    }
    if (gHW18TodayBlurView.superview != host) {
        [host insertSubview:gHW18TodayBlurView belowSubview:sv];
    }
    CGRect fullInHost = [host convertRect:sv.window.bounds fromView:sv.window];
    if (!CGRectEqualToRect(gHW18TodayBlurView.frame, fullInHost)) {
        gHW18TodayBlurView.frame = fullInHost;
    }
}

static void HW18RebuildCachedSlideTargets(UIScrollView *sv) {
    if (!sv || !sv.superview) return;
    UIView *host = sv.superview;
    gHW18CachedSlideHost = host;
    NSMutableArray *slideTargets = [NSMutableArray array];
    NSMutableArray *containers = [NSMutableArray arrayWithObject:host];
    if (host.superview && host.superview != sv.window) {
        [containers addObject:host.superview];
    }
    for (UIView *c in containers) {
        for (UIView *sib in c.subviews) {
            if (sib == sv || sib == gHW18TodayBlurView || sib == host) continue;
            NSString *cls = NSStringFromClass([sib class]);
            if ([cls rangeOfString:@"Dock"].location != NSNotFound ||
                [cls rangeOfString:@"PageControl"].location != NSNotFound) {
                if (![slideTargets containsObject:sib]) [slideTargets addObject:sib];
            }
        }
    }
    Class icCls = NSClassFromString(@"SBIconController");
    if (icCls && [icCls respondsToSelector:@selector(sharedInstance)]) {
        SBIconController *ic = [icCls sharedInstance];
        UIView *dockV = nil;
        if (ic && [ic respondsToSelector:@selector(dockContainerView)]) dockV = [ic dockContainerView];
        if (!dockV && ic && [ic respondsToSelector:@selector(dock)]) dockV = [ic dock];
        if (dockV && ![slideTargets containsObject:dockV]) {
            BOOL parentAlreadyTracked = NO;
            for (UIView *t in slideTargets) {
                if ([dockV isDescendantOfView:t]) { parentAlreadyTracked = YES; break; }
            }
            if (!parentAlreadyTracked) [slideTargets addObject:dockV];
        }
    }
    gHW18CachedSlideTargets = [slideTargets copy];
}

static void HW18UpdateTodayTransitionForScrollView(UIScrollView *sv) {
    if (!sv || !sv.superview) return;
    if (gHW18IconScrollView != sv) {
        BOOL hasSearch = (gHW18SearchHostView && gHW18SearchHostView.superview == sv);
        if (!hasSearch) {
            for (UIView *sub in sv.subviews) {
                if ([NSStringFromClass([sub class]) isEqualToString:@"SBSearchView"]) {
                    gHW18SearchHostView = sub;
                    hasSearch = YES;
                    break;
                }
            }
        }
        if (!hasSearch) return;
        gHW18IconScrollView = sv;
    }

    CGFloat pageW = MAX(320.0f, sv.bounds.size.width);
    CGFloat offX = sv.contentOffset.x;
    // Ultra-fast early exit on normal Page 1 <-> Page 2 <-> Page 3 scrolling (0 allocations!)
    if (offX >= pageW && gHW18LastTodayProgress <= 0.001f) {
        return;
    }

    BOOL enabled = HW18TodayViewIsEnabled();
    CGFloat progress = enabled ? MAX(0.0f, MIN(1.0f, (pageW - offX) / pageW)) : 0.0f;
    if (fabsf((float)(progress - gHW18LastTodayProgress)) < 0.002f && progress > 0.001f && progress < 0.999f) {
        return;
    }
    gHW18LastTodayProgress = progress;

    UIView *host = sv.superview;
    if (!gHW18CachedSlideTargets || gHW18CachedSlideTargets.count == 0 || gHW18CachedSlideHost != host) {
        HW18RebuildCachedSlideTargets(sv);
    }

    CGAffineTransform slideT = (progress > 0.001f)
        ? CGAffineTransformMakeTranslation(progress * pageW, 0.0f)
        : CGAffineTransformIdentity;

    // Pure GPU 0-allocation frame update (disables implicit CALayer animations!)
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (UIView *t in gHW18CachedSlideTargets) {
        t.transform = slideT;
    }
    if (progress > 0.002f) {
        if (!gHW18TodayBlurView || gHW18TodayBlurView.superview != host || !gHW18TodayBlurView.image) {
            HW18PrewarmTodayBlurBackdrop(sv, NO);
        }
        if (gHW18TodayBlurView) {
            if (gHW18TodayBlurView.hidden) gHW18TodayBlurView.hidden = NO;
            gHW18TodayBlurView.alpha = progress;
        }
    } else if (gHW18TodayBlurView && !gHW18TodayBlurView.hidden) {
        gHW18TodayBlurView.alpha = 0.0f;
        gHW18TodayBlurView.hidden = YES;
    }
    [CATransaction commit];
}

static void HW18SyncTodayViewInSearchView(UIView *searchView) {
    if (!searchView) return;
    gHW18SearchHostView = searchView;
    BOOL enabled = HW18TodayViewIsEnabled();

    if (!enabled) {
        if (gHW18TodayView && gHW18TodayView.superview == searchView) {
            [gHW18TodayView removeFromSuperview];
        }
        for (UIView *sub in searchView.subviews) {
            sub.hidden = NO;
        }
        if ([searchView.superview isKindOfClass:[UIScrollView class]]) {
            gHW18LastTodayProgress = -1.0f;
            HW18UpdateTodayTransitionForScrollView((UIScrollView *)searchView.superview);
        }
        return;
    }

    // Extend Today View full-screen top-to-bottom (no Dock cutoff!)
    searchView.clipsToBounds = NO;
    if (searchView.superview) {
        searchView.superview.clipsToBounds = NO;
    }
    CGRect targetFrame = searchView.bounds;
    if (searchView.window) {
        CGRect winBounds = searchView.window.bounds;
        CGPoint originInWin = [searchView convertPoint:CGPointZero toView:searchView.window];
        targetFrame = CGRectMake(0.0f, -originInWin.y, winBounds.size.width, winBounds.size.height);
    }

    if (!gHW18TodayView) {
        gHW18TodayView = [[HW18TodayView alloc] initWithFrame:targetFrame];
    }
    if (gHW18TodayView.superview != searchView) {
        [searchView addSubview:gHW18TodayView];
    }
    if (!CGRectEqualToRect(gHW18TodayView.frame, targetFrame) && targetFrame.size.width >= 200.0f) {
        gHW18TodayView.frame = targetFrame;
    }
    for (UIView *sub in searchView.subviews) {
        if (sub != gHW18TodayView) {
            sub.hidden = YES;
        }
    }
    gHW18TodayView.hidden = NO;
    [searchView bringSubviewToFront:gHW18TodayView];

    if ([searchView.superview isKindOfClass:[UIScrollView class]]) {
        UIScrollView *sv = (UIScrollView *)searchView.superview;
        HW18RebuildCachedSlideTargets(sv);
        HW18PrewarmTodayBlurBackdrop(sv, NO);
        HW18UpdateTodayTransitionForScrollView(sv);
    }
}

%group HW18Hooks

%hook SBIconListView

- (id)iconAtPoint:(CGPoint)point index:(unsigned int *)index proposedOrder:(int *)order grabbedIcon:(id)grabbedIcon {
    if (!gHW18InIconAtPoint) {
        CGPoint remapped = point;
        BOOL overWidget = NO;
        unsigned int fbIdx = 0;
        if (HW18RemapPointForHomeListView(self, point, &remapped, &overWidget, &fbIdx)) {
            if (overWidget) {
                if (index) *index = fbIdx;
                if (order) *order = 0;
                return nil;
            }
            gHW18InIconAtPoint = YES;
            id res = %orig(remapped, index, order, grabbedIcon);
            gHW18InIconAtPoint = NO;
            return res;
        }
    }
    return %orig;
}

- (id)iconAtPoint:(CGPoint)point index:(unsigned int *)index {
    if (!gHW18InIconAtPoint) {
        CGPoint remapped = point;
        BOOL overWidget = NO;
        unsigned int fbIdx = 0;
        if (HW18RemapPointForHomeListView(self, point, &remapped, &overWidget, &fbIdx)) {
            if (overWidget) {
                if (index) *index = fbIdx;
                return nil;
            }
            gHW18InIconAtPoint = YES;
            id res = %orig(remapped, index);
            gHW18InIconAtPoint = NO;
            return res;
        }
    }
    return %orig;
}

- (CGPoint)originForIconAtIndex:(int)index {
    if (!gHW18InIconAtPoint && HW18IsHomePageListView(self)) {
        HW18Manager *mgr = HW18SharedManager();
        if (mgr.masterEnabled && index >= 0) {
            NSInteger page = [mgr pageIndexForPageView:self];
            if (page >= 0) {
                BOOL occ[4][4];
                [mgr computeOccupiedGrid:occ forPage:page excludingWidgetId:nil];
                BOOL anyOccupied = NO;
                int freeCount = 0;
                int targetX = -1, targetY = -1;
                for (int r = 0; r < 4; r++) {
                    for (int c = 0; c < 4; c++) {
                        if (occ[r][c]) {
                            anyOccupied = YES;
                        } else {
                            if (freeCount == index) {
                                targetX = c;
                                targetY = r;
                            }
                            freeCount++;
                        }
                    }
                }
                if (anyOccupied && targetX >= 0 && targetY >= 0) {
                    return [self originForIconAtX:(unsigned int)targetX Y:(unsigned int)targetY];
                }
            }
        }
    }
    return %orig;
}

- (CGPoint)originForIcon:(id)icon {
    if (!gHW18InIconAtPoint && HW18IsHomePageListView(self)) {
        HW18Manager *mgr = HW18SharedManager();
        if (mgr.masterEnabled && icon) {
            SBIconListModel *m = [self respondsToSelector:@selector(model)] ? [self model] : nil;
            if (m && [m respondsToSelector:@selector(indexForIcon:)]) {
                unsigned int idx = [m indexForIcon:icon];
                if (idx < 32) {
                    return [self originForIconAtIndex:(int)idx];
                }
            }
        }
    }
    return %orig;
}

- (void)layoutIconsNow {
    %orig;
    if (HW18IsHomePageListView(self)) {
        [HW18SharedManager() syncWidgetsInPageView:self];
    }
}

- (void)layoutSubviews {
    %orig;
    if (HW18IsHomePageListView(self)) {
        [HW18SharedManager() syncWidgetsInPageView:self];
    }
}

%end

%hook SBIconScrollView

- (void)setContentSize:(CGSize)size {
    CGFloat minW = [HW18SharedManager() minimumScrollContentWidthForScrollView:self];
    if (minW > size.width) {
        size.width = minW;
    }
    %orig(size);
}

- (void)setContentOffset:(CGPoint)contentOffset {
    %orig(contentOffset);
    HW18UpdateTodayTransitionForScrollView(self);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (HW18TodayViewIsEnabled() && gHW18TodayView && !gHW18TodayView.hidden && gHW18SearchHostView &&
        gHW18SearchHostView.superview == self && self.contentOffset.x < self.bounds.size.width * 0.5f) {
        CGPoint ptInToday = [self convertPoint:point toView:gHW18TodayView];
        if (CGRectContainsPoint(gHW18TodayView.bounds, ptInToday)) {
            return YES;
        }
    }
    return %orig;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    HW18Manager *mgr = HW18SharedManager();
    if (mgr.widgetsScattered) {
        [mgr restoreWidgetsIfOnHomeScreenAnimated:NO];
    }
    if (HW18TodayViewIsEnabled() && gHW18TodayView && !gHW18TodayView.hidden && gHW18SearchHostView &&
        gHW18SearchHostView.superview == self && self.contentOffset.x < self.bounds.size.width * 0.5f) {
        CGPoint ptInToday = [self convertPoint:point toView:gHW18TodayView];
        if (CGRectContainsPoint(gHW18TodayView.bounds, ptInToday)) {
            UIView *hit = [gHW18TodayView hitTest:ptInToday withEvent:event];
            if (hit) return hit;
        }
    }
    return %orig;
}

%end

%hook SBIconListPageControl

- (void)setNumberOfPages:(NSInteger)pages {
    NSInteger minP = [HW18SharedManager() minimumPageCountForPageControl:self];
    if (minP > pages) pages = minP;
    %orig(pages);
}

%end

// ============================================================================
// Sync Widget Fly-In / Fly-Out with Real iOS 6.1.3 SpringBoard Scatter Lifecycle!
// Covers Lock/Unlock (SBAwayController) + App Launch/Close (SBUIController/SBIconController)
// ============================================================================
%hook SBIconController

- (void)scatterAnimated:(BOOL)animated {
    [HW18SharedManager() setWidgetsScattered:YES animated:animated delay:0.0];
    %orig;
}

- (void)scatterAnimated:(BOOL)animated withCompletion:(id)completion {
    [HW18SharedManager() setWidgetsScattered:YES animated:animated delay:0.0];
    %orig;
}

- (void)unscatterAnimated:(BOOL)animated afterDelay:(double)delay {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:delay];
    %orig;
}

- (void)unscatterAnimated:(BOOL)animated afterDelay:(double)delay withCompletion:(id)completion {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:delay];
    %orig;
}

- (void)scatter:(BOOL)animated {
    [HW18SharedManager() setWidgetsScattered:YES animated:animated delay:0.0];
    %orig;
}

- (void)unscatter:(BOOL)animated {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:0.0];
    %orig;
}

%end

%hook SBUIController

- (void)scatterIconListAndBar:(BOOL)animated {
    [HW18SharedManager() setWidgetsScattered:YES animated:animated delay:0.0];
    %orig;
}

- (void)activateApplicationAnimated:(id)app {
    [HW18SharedManager() setWidgetsScattered:YES animated:YES delay:0.0];
    %orig;
}

- (void)animateApplicationActivation:(id)app animateDefaultImage:(BOOL)img scatterIcons:(BOOL)scatter {
    if (scatter) {
        [HW18SharedManager() setWidgetsScattered:YES animated:YES delay:0.0];
    }
    %orig;
}

- (BOOL)clickedMenuButton {
    HW18Manager *mgr = HW18SharedManager();
    BOOL wasScattered = mgr.widgetsScattered;
    BOOL res = %orig;
    if (wasScattered) {
        [mgr setWidgetsScattered:NO animated:YES delay:0.02];
    }
    return res;
}

- (void)restoreIconList:(BOOL)animated {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:0.0];
    %orig;
}

- (void)restoreIconList:(BOOL)animated force:(BOOL)force {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:0.0];
    %orig;
}

- (void)restoreIconListAnimated:(BOOL)animated {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:0.0];
    %orig;
}

- (void)restoreIconListAnimated:(BOOL)animated animateWallpaper:(BOOL)wp keepSwitcher:(BOOL)ks {
    [HW18SharedManager() setWidgetsScattered:NO animated:animated delay:0.0];
    %orig;
}

- (void)finishedUnscattering {
    %orig;
    HW18Manager *mgr = HW18SharedManager();
    if (mgr.widgetsScattered) {
        [mgr setWidgetsScattered:NO animated:YES delay:0.0];
    }
}

%end

%hook SBAwayController

- (void)lock {
    HW18SharedManager().unlockAnimatingUntil = 0.0;
    [HW18SharedManager() setWidgetsScattered:YES animated:NO delay:0.0];
    %orig;
}

- (void)frontLocked:(BOOL)locked animate:(BOOL)animate automatically:(BOOL)automatically {
    if (locked) {
        HW18SharedManager().unlockAnimatingUntil = 0.0;
        [HW18SharedManager() setWidgetsScattered:YES animated:NO delay:0.0];
    }
    %orig;
}

- (void)unlockWithSound:(BOOL)sound {
    [HW18SharedManager() playUnlockFlyInAnimation];
    %orig;
}

- (void)unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock {
    [HW18SharedManager() playUnlockFlyInAnimation];
    %orig;
}

- (void)unlockWithSound:(BOOL)sound alertDisplay:(id)alert {
    [HW18SharedManager() playUnlockFlyInAnimation];
    %orig;
}

- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock {
    [HW18SharedManager() playUnlockFlyInAnimation];
    %orig;
}

- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock unlockType:(int)unlockType {
    [HW18SharedManager() playUnlockFlyInAnimation];
    %orig;
}

- (void)_unlockWithSound:(BOOL)sound isAutoUnlock:(BOOL)autoUnlock unlockSource:(int)unlockSource {
    [HW18SharedManager() playUnlockFlyInAnimation];
    %orig;
}

- (void)_finishedUnlockAttemptWithStatus:(BOOL)status {
    if (status) {
        [HW18SharedManager() playUnlockFlyInAnimation];
    }
    %orig;
}

%end

// Catch app termination / quick kill from Switcher6 or crashes returning directly to Home Screen!
// Restore silently (animated:NO) behind Switcher6 so widgets & icons appear together without solo widget fly-in.
%hook SpringBoard

- (void)frontDisplayDidChange {
    %orig;
    HW18Manager *mgr = HW18SharedManager();
    [mgr restoreWidgetsIfOnHomeScreenAnimated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [mgr restoreWidgetsIfOnHomeScreenAnimated:NO];
    });
}

- (void)frontDisplayDidChange:(id)display {
    %orig;
    HW18Manager *mgr = HW18SharedManager();
    [mgr restoreWidgetsIfOnHomeScreenAnimated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [mgr restoreWidgetsIfOnHomeScreenAnimated:NO];
    });
}

%end

%hook SBSearchView

- (void)layoutSubviews {
    %orig;
    HW18SyncTodayViewInSearchView(self);
}

- (void)didAddSubview:(UIView *)subview {
    %orig;
    if (HW18TodayViewIsEnabled() && gHW18TodayView && gHW18TodayView.superview == self && subview != gHW18TodayView) {
        subview.hidden = YES;
        [self bringSubviewToFront:gHW18TodayView];
    }
}

- (void)setShowsKeyboard:(BOOL)shows animated:(BOOL)animated {
    if (HW18TodayViewIsEnabled()) {
        %orig(NO, NO);
        return;
    }
    %orig;
}

- (void)setShowingNoResultsView:(BOOL)showing {
    if (HW18TodayViewIsEnabled()) {
        %orig(NO);
        return;
    }
    %orig;
}

%end

%hook SBSearchController

- (void)controllerWasActivated {
    if (HW18TodayViewIsEnabled()) {
        HW18Manager *mgr = HW18SharedManager();
        if (gHW18TodayView && mgr.cachedWeather && gHW18TodayLastWeather != mgr.cachedWeather) {
            [gHW18TodayView refreshContentWithWeather:mgr.cachedWeather];
        }
        return;
    }
    %orig;
}

- (BOOL)shouldShowKeyboardOnScroll {
    if (HW18TodayViewIsEnabled()) return NO;
    return %orig;
}

%end

%hook SBApplication

- (void)exitedCommon {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [HW18SharedManager() restoreWidgetsIfOnHomeScreenAnimated:NO];
    });
}

- (void)exitedAbnormally {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [HW18SharedManager() restoreWidgetsIfOnHomeScreenAnimated:NO];
    });
}

%end

%end

// ============================================================================
// Constructor: Register Darwin + System Observers
// ============================================================================
static BOOL IOS18SuiteModuleEnabled(NSString *key) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.solidglass.ios18suite.plist"];
    if (![d isKindOfClass:[NSDictionary class]]) return YES;
    id v = [d objectForKey:key];
    return (v && [v respondsToSelector:@selector(boolValue)]) ? [v boolValue] : YES;
}

static void HW18Weather18UpdatedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        HW18SharedManager().lastWeatherFetch = 0.0;
        [HW18SharedManager() refreshAllContent];
    });
}

static void HW18TodayPrefsChangedCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        gHW18TodayEnabledCached = -1;
        [HW18SharedManager().photoCache removeAllObjects];
        gHW18CachedSlideTargets = nil;
        gHW18LastTodayProgress = -1.0f;
        if (gHW18SearchHostView) {
            HW18SyncTodayViewInSearchView(gHW18SearchHostView);
        }
        if (gHW18TodayView && HW18TodayViewIsEnabled()) {
            [gHW18TodayView reloadPrefsAndRebuild];
        }
        if (gHW18IconScrollView) {
            HW18PrewarmTodayBlurBackdrop(gHW18IconScrollView, YES);
            HW18UpdateTodayTransitionForScrollView(gHW18IconScrollView);
        }
    });
}

%ctor {
    if (!IOS18SuiteModuleEnabled(@"enableHomeWidgets")) return;
    %init(HW18Hooks);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    HW18DarwinPrefsChanged,
                                    (CFStringRef)kHW18NotifyName,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    HW18TodayPrefsChangedCallback,
                                    (CFStringRef)kHW18TodayNotifyName,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    HW18Weather18UpdatedCallback,
                                    CFSTR("com.solidglass.weather18.updated"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:UIApplicationDidFinishLaunchingNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [HW18SharedManager() refreshAllPagesRelayout:YES];
        });
        // Retry once more shortly after WeatherX finishes initial fetch
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            HW18SharedManager().lastWeatherFetch = 0.0;
            [HW18SharedManager() refreshAllContent];
        });
    }];

    NSArray *refreshNotes = [NSArray arrayWithObjects:
        UIDeviceBatteryLevelDidChangeNotification,
        UIDeviceBatteryStateDidChangeNotification,
        UIApplicationSignificantTimeChangeNotification,
        @"SBMediaNowPlayingChangedNotification",
        @"SBMediaNowPlayingPlaybackStateChangedNotification",
        @"BluetoothDeviceConnectSuccessNotification",
        @"BluetoothDeviceDisconnectSuccessNotification",
        @"BluetoothDeviceBatteryChangedNotification",
        nil];
    for (NSString *nName in refreshNotes) {
        [nc addObserverForName:nName
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            [HW18SharedManager() refreshAllContent];
        }];
    }
    [nc addObserverForName:@"SBAwayControllerScreenUnlockedNotification"
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        HW18Manager *mgr = HW18SharedManager();
        // Refresh blurred wallpaper off-swipe 1.4s after unlock (never stalls first swipe!)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIScrollView *sv = gHW18IconScrollView;
            if (sv && !sv.dragging && !sv.decelerating) {
                HW18PrewarmTodayBlurBackdrop(sv, YES);
            }
        });
        [mgr refreshAllContent];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (mgr.widgetsScattered) {
                [mgr setWidgetsScattered:NO animated:YES delay:0.0];
            }
        });
    }];
}

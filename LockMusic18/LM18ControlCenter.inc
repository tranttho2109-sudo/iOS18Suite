#import "LM18ControlCenterServices.inc"

static CFTimeInterval gLM18ControlCenterVolumeHUDUntil;

static BOOL LM18ShouldSuppressControlCenterVolumeHUD(id view) {
    if (gLM18ControlCenterVolumeHUDUntil <= CACurrentMediaTime()) return NO;
    Class volumeClass = NSClassFromString(@"SBVolumeHUDView");
    Class ringerClass = NSClassFromString(@"SBRingerHUDView");
    return volumeClass && [view isKindOfClass:volumeClass] && (!ringerClass || ![view isKindOfClass:ringerClass]);
}

@interface UIApplication (LM18ControlCenterFrontApp)
- (id)_accessibilityFrontMostApplication;
@end

static BOOL LM18HasForegroundApp(void) {
    UIApplication *app = [UIApplication sharedApplication];
    if ([app respondsToSelector:@selector(_accessibilityFrontMostApplication)]) {
        return [app _accessibilityFrontMostApplication] != nil;
    }
    return NO;
}

static CGImageRef LM18CreateControlCenterScreenImage(void) {
    typedef CGImageRef (*ScreenImageFunction)(void);
    static ScreenImageFunction capture;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        capture = (ScreenImageFunction)dlsym(RTLD_DEFAULT, "UICreateScreenImage");
        if (!capture) capture = (ScreenImageFunction)dlsym(RTLD_DEFAULT, "UIGetScreenImage");
    });
    return capture ? capture() : NULL;
}

static UIImage *LM18ControlCenterWallpaperImage(void) {
    Class cls = NSClassFromString(@"SBWallpaperView");
    if ([cls instancesRespondToSelector:@selector(initWithOrientation:variant:)]) {
        SBWallpaperView *home = [[cls alloc] initWithOrientation:UIImageOrientationUp variant:1];
        if (home.image) return home.image;
    }
    return LM18LockWallpaperImage();
}

static UIImage *LM18RoundedArtworkImage(UIImage *image, CGFloat side, CGFloat radius) {
    if (!image || side <= 1.0f) return nil;
    CGSize size = CGSizeMake(side, side);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        UIGraphicsEndImageContext();
        return image;
    }
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, side, side) cornerRadius:radius] addClip];
    CGSize src = image.size;
    CGFloat drawW = side, drawH = side, drawX = 0.0f, drawY = 0.0f;
    if (src.width > 0.0f && src.height > 0.0f) {
        CGFloat scale = MAX(side / src.width, side / src.height);
        drawW = src.width * scale;
        drawH = src.height * scale;
        drawX = (side - drawW) * 0.5f;
        drawY = (side - drawH) * 0.5f;
    }
    [image drawInRect:CGRectMake(drawX, drawY, drawW, drawH)];
    UIImage *rounded = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return rounded ? rounded : image;
}

static UIImage *LM18BlurredControlCenterBackdrop(CGImageRef screen, CGSize targetAspect) {
    if (!screen) return nil;
    CGFloat aspect = (targetAspect.width > 1.0f) ? (targetAspect.height / targetAspect.width) : 1.5f;
    size_t width = 40;
    size_t height = (size_t)MAX(40.0f, floorf((float)(40.0f * aspect)));
    size_t bytesPerRow = width * 4;
    size_t bufSize = bytesPerRow * height;

    void *inBuf = malloc(bufSize);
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

    CGContextSetInterpolationQuality(ctx, kCGInterpolationNone);
    CGFloat imgW = (CGFloat)CGImageGetWidth(screen);
    CGFloat imgH = (CGFloat)CGImageGetHeight(screen);
    CGFloat drawW = (CGFloat)width;
    CGFloat drawH = (CGFloat)height;
    CGFloat drawX = 0.0f;
    CGFloat drawY = 0.0f;
    if (imgW > 0.0f && imgH > 0.0f) {
        CGFloat scale = MAX((CGFloat)width / imgW, (CGFloat)height / imgH);
        drawW = imgW * scale;
        drawH = imgH * scale;
        drawX = ((CGFloat)width - drawW) * 0.5f;
        drawY = ((CGFloat)height - drawH) * 0.5f;
    }
    CGContextDrawImage(ctx, CGRectMake(drawX, drawY, drawW, drawH), screen);
    // Bake the dark frosted veil into the 40x60 bitmap so no full-screen shade overlay is needed.
    CGContextSetRGBFillColor(ctx, 0.04f, 0.04f, 0.06f, 0.30f);
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);

    UIImage *res = LM18BlurBuffer(inBuf, outBuf, width, height, bytesPerRow, 11);
    free(inBuf);
    free(outBuf);
    return res;
}

typedef NS_ENUM(NSUInteger, LM18ControlCenterPresentation) {
    LM18ControlCenterHidden,
    LM18ControlCenterRevealing,
    LM18ControlCenterOpen,
    LM18ControlCenterDraggingClose,
    LM18ControlCenterSettling
};

typedef NS_ENUM(NSUInteger, LM18ControlIcon) {
    LM18ControlIconWiFi, LM18ControlIconBluetooth, LM18ControlIconAirplane,
    LM18ControlIconCellular, LM18ControlIconRotation, LM18ControlIconBell, LM18ControlIconBellSlash,
    LM18ControlIconMoon, LM18ControlIconAlarm, LM18ControlIconFlashlight,
    LM18ControlIconCalculator, LM18ControlIconCamera, LM18ControlIconAirPlay,
    LM18ControlIconRespring, LM18ControlIconPower,
    LM18ControlIconBrightness, LM18ControlIconVolume
};

static NSString *LM18ControlText(NSString *vietnamese, NSString *english) {
    return LM18IsVietnamese() ? vietnamese : english;
}

static UILabel *LM18ControlLabel(CGRect frame, CGFloat size, BOOL bold) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor whiteColor];
    label.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

static UIColor *LM18ControlSurfaceColor(void) {
    return [UIColor colorWithWhite:0.06f alpha:0.50f];
}

static UIColor *LM18ControlBorderColor(void) {
    return [UIColor colorWithWhite:1.0f alpha:0.11f];
}

static UIColor *LM18ControlActiveSurfaceColor(void) {
    return [UIColor colorWithWhite:1.0f alpha:0.93f];
}

static UIColor *LM18ControlAccent(LM18Control control) {
    switch (control) {
        case LM18ControlAirplane: return [UIColor colorWithRed:1.00f green:0.58f blue:0.00f alpha:1.0f];
        case LM18ControlCellular: return [UIColor colorWithRed:0.20f green:0.78f blue:0.35f alpha:1.0f];
        case LM18ControlRotation: return [UIColor colorWithRed:0.96f green:0.26f blue:0.36f alpha:1.0f];
        case LM18ControlSilent: return [UIColor colorWithRed:0.96f green:0.24f blue:0.28f alpha:1.0f];
        case LM18ControlDoNotDisturb: return [UIColor colorWithRed:0.37f green:0.36f blue:0.90f alpha:1.0f];
        case LM18ControlFlashlight: return [UIColor colorWithRed:0.92f green:0.58f blue:0.08f alpha:1.0f];
        default: return [UIColor colorWithRed:0.00f green:0.48f blue:1.00f alpha:1.0f];
    }
}

static UIImage *LM18DrawControlIcon(LM18ControlIcon icon, CGFloat size, UIColor *ink) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextScaleCTM(ctx, size / 24.0f, size / 24.0f);
    UIColor *color = ink ? ink : [UIColor whiteColor];
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 2.35f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    switch (icon) {
        case LM18ControlIconWiFi:
            CGContextSetLineWidth(ctx, 3.0f);
            CGContextAddArc(ctx, 12.0f, 22.0f, 15.1f, -2.20f, -0.94f, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12.0f, 21.5f, 9.1f, -2.17f, -0.97f, 0);
            CGContextStrokePath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(9.9f, 16.3f, 4.2f, 4.2f));
            break;
        case LM18ControlIconBluetooth:
            CGContextSetLineWidth(ctx, 2.65f);
            CGContextMoveToPoint(ctx, 7.0f, 6.8f);
            CGContextAddLineToPoint(ctx, 17.0f, 16.7f);
            CGContextAddLineToPoint(ctx, 12.0f, 21.0f);
            CGContextAddLineToPoint(ctx, 12.0f, 3.0f);
            CGContextAddLineToPoint(ctx, 17.0f, 7.3f);
            CGContextAddLineToPoint(ctx, 7.0f, 17.2f);
            CGContextStrokePath(ctx);
            break;
        case LM18ControlIconAirplane:
            CGContextMoveToPoint(ctx, 4.7f, 10.1f);
            CGContextAddLineToPoint(ctx, 10.1f, 10.1f);
            CGContextAddLineToPoint(ctx, 6.9f, 3.8f);
            CGContextAddQuadCurveToPoint(ctx, 6.4f, 2.8f, 7.5f, 2.8f);
            CGContextAddLineToPoint(ctx, 9.3f, 2.8f);
            CGContextAddLineToPoint(ctx, 15.7f, 10.1f);
            CGContextAddLineToPoint(ctx, 19.8f, 10.1f);
            CGContextAddQuadCurveToPoint(ctx, 22.6f, 10.3f, 22.6f, 12.0f);
            CGContextAddQuadCurveToPoint(ctx, 22.6f, 13.7f, 19.8f, 13.9f);
            CGContextAddLineToPoint(ctx, 15.7f, 13.9f);
            CGContextAddLineToPoint(ctx, 9.3f, 21.2f);
            CGContextAddLineToPoint(ctx, 7.5f, 21.2f);
            CGContextAddQuadCurveToPoint(ctx, 6.4f, 21.2f, 6.9f, 20.2f);
            CGContextAddLineToPoint(ctx, 10.1f, 13.9f);
            CGContextAddLineToPoint(ctx, 4.7f, 13.9f);
            CGContextAddLineToPoint(ctx, 2.9f, 16.5f);
            CGContextAddLineToPoint(ctx, 1.6f, 16.5f);
            CGContextAddLineToPoint(ctx, 1.6f, 7.5f);
            CGContextAddLineToPoint(ctx, 2.9f, 7.5f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        case LM18ControlIconCellular:
            for (NSUInteger index = 0; index < 4; index++) {
                CGFloat height = 5.4f + 3.1f * index;
                UIBezierPath *bar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.9f + 5.35f * index, 19.5f - height, 4.15f, height)
                                                              cornerRadius:1.25f];
                CGContextAddPath(ctx, bar.CGPath);
                CGContextFillPath(ctx);
            }
            break;
        case LM18ControlIconRotation: {
            CGContextSetStrokeColorWithColor(ctx, [color colorWithAlphaComponent:0.67f].CGColor);
            CGContextAddArc(ctx, 11.4f, 12.0f, 8.6f, 0.65f, 5.87f, 0);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, 17.5f, 8.8f);
            CGContextAddLineToPoint(ctx, 19.4f, 10.8f);
            CGContextAddLineToPoint(ctx, 21.5f, 8.6f);
            CGContextStrokePath(ctx);
            CGContextSetStrokeColorWithColor(ctx, color.CGColor);
            CGContextSetLineWidth(ctx, 1.55f);
            CGContextAddArc(ctx, 10.9f, 10.8f, 2.0f, M_PI, 2.0f * M_PI, 0);
            CGContextStrokePath(ctx);
            UIBezierPath *lock = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.2f, 10.3f, 7.4f, 6.5f) cornerRadius:1.3f];
            CGContextAddPath(ctx, lock.CGPath);
            CGContextFillPath(ctx);
            break;
        }
        case LM18ControlIconBell:
        case LM18ControlIconBellSlash: {
            CGContextFillEllipseInRect(ctx, CGRectMake(10.6f, 2.3f, 2.8f, 2.8f));
            CGContextMoveToPoint(ctx, 12.0f, 4.2f);
            CGContextAddCurveToPoint(ctx, 7.6f, 4.2f, 6.2f, 7.6f, 6.2f, 11.4f);
            CGContextAddLineToPoint(ctx, 6.2f, 14.3f);
            CGContextAddQuadCurveToPoint(ctx, 6.0f, 16.0f, 4.3f, 16.9f);
            CGContextAddQuadCurveToPoint(ctx, 3.6f, 17.3f, 4.1f, 18.2f);
            CGContextAddLineToPoint(ctx, 19.9f, 18.2f);
            CGContextAddQuadCurveToPoint(ctx, 20.4f, 17.3f, 19.7f, 16.9f);
            CGContextAddQuadCurveToPoint(ctx, 18.0f, 16.0f, 17.8f, 14.3f);
            CGContextAddLineToPoint(ctx, 17.8f, 11.4f);
            CGContextAddCurveToPoint(ctx, 17.8f, 7.6f, 16.4f, 4.2f, 12.0f, 4.2f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(9.7f, 19.1f, 4.6f, 2.9f));
            if (icon == LM18ControlIconBellSlash) {
                CGContextSaveGState(ctx);
                CGContextSetBlendMode(ctx, kCGBlendModeClear);
                CGContextSetLineWidth(ctx, 4.6f);
                CGContextMoveToPoint(ctx, 3.6f, 3.6f);
                CGContextAddLineToPoint(ctx, 20.4f, 20.4f);
                CGContextStrokePath(ctx);
                CGContextRestoreGState(ctx);
                CGContextSetLineWidth(ctx, 2.35f);
                CGContextMoveToPoint(ctx, 3.6f, 3.6f);
                CGContextAddLineToPoint(ctx, 20.4f, 20.4f);
                CGContextStrokePath(ctx);
            }
            break;
        }
        case LM18ControlIconCalculator: {
            UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(5.0f, 2.2f, 14.0f, 19.6f) cornerRadius:2.6f];
            CGContextAddPath(ctx, body.CGPath);
            UIBezierPath *screen = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.2f, 4.4f, 9.6f, 3.8f) cornerRadius:0.9f];
            CGContextAddPath(ctx, screen.CGPath);
            for (NSUInteger row = 0; row < 3; row++) {
                CGFloat cy = 11.2f + (CGFloat)row * 3.7f;
                for (NSUInteger col = 0; col < 3; col++) {
                    CGFloat cx = 8.2f + (CGFloat)col * 3.8f;
                    CGContextAddEllipseInRect(ctx, CGRectMake(cx - 1.25f, cy - 1.25f, 2.5f, 2.5f));
                }
            }
            CGContextEOFillPath(ctx);
            break;
        }
        case LM18ControlIconCamera: {
            UIBezierPath *camBody = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.2f, 6.8f, 19.6f, 13.4f) cornerRadius:3.1f];
            CGContextAddPath(ctx, camBody.CGPath);
            CGContextMoveToPoint(ctx, 7.2f, 7.2f);
            CGContextAddLineToPoint(ctx, 8.7f, 4.4f);
            CGContextAddQuadCurveToPoint(ctx, 9.1f, 3.8f, 9.9f, 3.8f);
            CGContextAddLineToPoint(ctx, 14.1f, 3.8f);
            CGContextAddQuadCurveToPoint(ctx, 14.9f, 3.8f, 15.3f, 4.4f);
            CGContextAddLineToPoint(ctx, 16.8f, 7.2f);
            CGContextClosePath(ctx);
            CGContextAddEllipseInRect(ctx, CGRectMake(7.7f, 9.3f, 8.6f, 8.6f));
            CGContextAddEllipseInRect(ctx, CGRectMake(17.5f, 8.8f, 1.9f, 1.9f));
            CGContextEOFillPath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(9.6f, 11.2f, 4.8f, 4.8f));
            break;
        }
        case LM18ControlIconAirPlay: {
            CGContextSetLineWidth(ctx, 2.0f);
            CGContextAddArc(ctx, 12.0f, 13.0f, 8.8f, 2.35f, 0.79f, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12.0f, 13.0f, 5.4f, 2.35f, 0.79f, 0);
            CGContextStrokePath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(10.4f, 11.4f, 3.2f, 3.2f));
            CGContextMoveToPoint(ctx, 12.0f, 15.2f);
            CGContextAddLineToPoint(ctx, 7.8f, 21.0f);
            CGContextAddLineToPoint(ctx, 16.2f, 21.0f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        }
        case LM18ControlIconRespring:
            CGContextAddArc(ctx, 12.0f, 12.0f, 8.2f, -0.86f, 4.27f, 0);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, 17.3f, 3.3f);
            CGContextAddLineToPoint(ctx, 17.3f, 7.3f);
            CGContextAddLineToPoint(ctx, 21.1f, 7.3f);
            CGContextStrokePath(ctx);
            break;
        case LM18ControlIconMoon: {
            CGContextSaveGState(ctx);
            UIColor *badgeBg = ink ? [color colorWithAlphaComponent:0.18f] : [UIColor colorWithWhite:1.0f alpha:0.18f];
            CGContextSetFillColorWithColor(ctx, badgeBg.CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(0.8f, 0.8f, 22.4f, 22.4f));
            CGContextSetFillColorWithColor(ctx, color.CGColor);
            CGContextAddEllipseInRect(ctx, CGRectMake(5.8f, 5.8f, 12.4f, 12.4f));
            CGContextClip(ctx);
            CGContextAddEllipseInRect(ctx, CGRectMake(5.8f, 5.8f, 12.4f, 12.4f));
            CGContextAddEllipseInRect(ctx, CGRectMake(10.1f, 4.6f, 9.4f, 9.4f));
            CGContextEOFillPath(ctx);
            CGContextRestoreGState(ctx);
            break;
        }
        case LM18ControlIconAlarm:
            CGContextSetLineWidth(ctx, 2.35f);
            CGContextSetStrokeColorWithColor(ctx, [color colorWithAlphaComponent:0.96f].CGColor);
            CGContextStrokeEllipseInRect(ctx, CGRectMake(4.8f, 5.4f, 14.4f, 14.4f));
            CGContextMoveToPoint(ctx, 3.5f, 6.0f);
            CGContextAddLineToPoint(ctx, 6.0f, 3.5f);
            CGContextMoveToPoint(ctx, 18.0f, 3.5f);
            CGContextAddLineToPoint(ctx, 20.5f, 6.0f);
            CGContextMoveToPoint(ctx, 7.0f, 19.5f);
            CGContextAddLineToPoint(ctx, 5.8f, 21.0f);
            CGContextMoveToPoint(ctx, 17.0f, 19.5f);
            CGContextAddLineToPoint(ctx, 18.2f, 21.0f);
            CGContextStrokePath(ctx);
            CGContextSetStrokeColorWithColor(ctx, color.CGColor);
            CGContextMoveToPoint(ctx, 12.0f, 8.6f);
            CGContextAddLineToPoint(ctx, 12.0f, 12.4f);
            CGContextAddLineToPoint(ctx, 15.0f, 12.4f);
            CGContextStrokePath(ctx);
            break;
        case LM18ControlIconFlashlight: {
            UIBezierPath *rim = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(6.3f, 2.0f, 11.4f, 3.4f) cornerRadius:1.2f];
            CGContextAddPath(ctx, rim.CGPath);
            CGContextFillPath(ctx);
            CGContextMoveToPoint(ctx, 6.3f, 7.0f);
            CGContextAddLineToPoint(ctx, 17.7f, 7.0f);
            CGContextAddLineToPoint(ctx, 15.3f, 11.3f);
            CGContextAddLineToPoint(ctx, 15.3f, 19.7f);
            CGContextAddQuadCurveToPoint(ctx, 15.3f, 22.0f, 13.0f, 22.0f);
            CGContextAddLineToPoint(ctx, 11.0f, 22.0f);
            CGContextAddQuadCurveToPoint(ctx, 8.7f, 22.0f, 8.7f, 19.7f);
            CGContextAddLineToPoint(ctx, 8.7f, 11.3f);
            CGContextClosePath(ctx);
            CGContextAddEllipseInRect(ctx, CGRectMake(10.4f, 12.4f, 3.2f, 4.3f));
            CGContextEOFillPath(ctx);
            break;
        }
        case LM18ControlIconPower:
            CGContextAddArc(ctx, 12.0f, 12.8f, 7.5f, -0.92f, 4.06f, 0);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, 12.0f, 3.0f);
            CGContextAddLineToPoint(ctx, 12.0f, 11.8f);
            CGContextStrokePath(ctx);
            break;
        case LM18ControlIconBrightness:
            CGContextFillEllipseInRect(ctx, CGRectMake(7.5f, 7.5f, 9.0f, 9.0f));
            CGContextSetFillColorWithColor(ctx, [color colorWithAlphaComponent:0.84f].CGColor);
            for (NSUInteger index = 0; index < 8; index++) {
                CGFloat angle = (CGFloat)index * (CGFloat)M_PI / 4.0f;
                CGFloat x = 12.0f + cosf(angle) * 8.5f;
                CGFloat y = 12.0f + sinf(angle) * 8.5f;
                CGFloat radius = index % 2 == 0 ? 1.35f : 1.0f;
                CGContextFillEllipseInRect(ctx, CGRectMake(x - radius, y - radius, 2.0f * radius, 2.0f * radius));
            }
            break;
        case LM18ControlIconVolume:
            CGContextMoveToPoint(ctx, 3.0f, 9.0f);
            CGContextAddLineToPoint(ctx, 7.0f, 9.0f);
            CGContextAddLineToPoint(ctx, 12.0f, 5.0f);
            CGContextAddLineToPoint(ctx, 12.0f, 19.0f);
            CGContextAddLineToPoint(ctx, 7.0f, 15.0f);
            CGContextAddLineToPoint(ctx, 3.0f, 15.0f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            CGContextAddArc(ctx, 12.0f, 12.0f, 5.5f, -0.67f, 0.67f, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12.0f, 12.0f, 8.5f, -0.67f, 0.67f, 0);
            CGContextStrokePath(ctx);
            break;
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface LM18ControlCenterButton : UIButton
@property (nonatomic, assign) CFTimeInterval pressedAt;
@property (nonatomic, assign) NSUInteger pressSequence;
@property (nonatomic, assign) BOOL usesColoredFill;
@property (nonatomic, strong) UIColor *inactiveSurfaceColor;
@end

@implementation LM18ControlCenterButton

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) self.adjustsImageWhenHighlighted = NO;
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    BOOL changed = highlighted != self.highlighted;
    [super setHighlighted:highlighted];
    if (!changed) return;
    NSUInteger sequence = ++self.pressSequence;
    if (highlighted) {
        self.pressedAt = CACurrentMediaTime();
        LM18SmoothAnimate(0.08, ^{
            self.transform = CGAffineTransformMakeScale(0.94f, 0.94f);
        }, nil);
        return;
    }

    // Keep a quick tap visible for at least a few frames before easing back.
    CFTimeInterval remaining = 0.07 - (CACurrentMediaTime() - self.pressedAt);
    void (^releasePress)(void) = ^{
        if (self.pressSequence != sequence) return;
        LM18SmoothAnimate(0.16, ^{
            self.transform = CGAffineTransformIdentity;
        }, nil);
    };
    if (remaining > 0.0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int32_t)(remaining * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), releasePress);
    } else {
        releasePress();
    }
}

@end

@interface LM18ControlSlider : UIControl
@property (nonatomic, strong) UIView *track;
@property (nonatomic, strong) UIView *fill;
@property (nonatomic, strong) UIImageView *glyph;
@property (nonatomic, strong) UIImageView *filledGlyph;
@property (nonatomic, assign) BOOL vertical;
@property (nonatomic, assign) BOOL wideTrack;
@property (nonatomic, assign) CGFloat value;
@property (nonatomic, assign) CGPoint dragOrigin;
@property (nonatomic, assign) CGFloat dragStartValue;
@property (nonatomic, assign) BOOL adjusting;
@property (nonatomic, assign) CGFloat lastSentValue;
@property (nonatomic, assign) CFTimeInterval lastValueEvent;
- (id)initWithFrame:(CGRect)frame vertical:(BOOL)vertical icon:(UIImage *)icon filledIcon:(UIImage *)filledIcon;
@end

@implementation LM18ControlSlider

- (id)initWithFrame:(CGRect)frame vertical:(BOOL)vertical icon:(UIImage *)icon filledIcon:(UIImage *)filledIcon {
    self = [super initWithFrame:frame];
    if (self) {
        self.vertical = vertical;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
        self.track = [[UIView alloc] initWithFrame:CGRectZero];
        self.track.userInteractionEnabled = NO;
        self.track.backgroundColor = vertical ? LM18ControlSurfaceColor() : [UIColor colorWithWhite:1.0f alpha:0.22f];
        self.track.layer.cornerRadius = vertical ? 21.0f : 2.0f;
        if (vertical) {
            self.track.layer.borderWidth = 0.5f;
            self.track.layer.borderColor = LM18ControlBorderColor().CGColor;
            self.track.clipsToBounds = YES;
            self.track.layer.rasterizationScale = [UIScreen mainScreen].scale;
        } else {
            self.track.clipsToBounds = NO;
        }
        [self addSubview:self.track];
        self.fill = [[UIView alloc] initWithFrame:CGRectZero];
        self.fill.backgroundColor = vertical ? [UIColor colorWithWhite:1.0f alpha:0.92f]
                                             : [UIColor colorWithWhite:1.0f alpha:0.86f];
        if (!vertical) self.fill.layer.cornerRadius = 2.0f;
        self.fill.clipsToBounds = vertical;
        if (icon) {
            self.glyph = [[UIImageView alloc] initWithImage:icon];
            self.glyph.contentMode = UIViewContentModeCenter;
            [self.track addSubview:self.glyph];
            self.filledGlyph = [[UIImageView alloc] initWithImage:filledIcon];
            self.filledGlyph.contentMode = UIViewContentModeCenter;
            [self.fill addSubview:self.filledGlyph];
        }
        [self.track addSubview:self.fill];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat vInset = self.wideTrack ? 0.0f : 5.5f;
    self.track.frame = self.vertical ? CGRectInset(self.bounds, vInset, 0.0f)
                                     : CGRectMake(0.0f, floorf(CGRectGetMidY(self.bounds)) - 2.0f, self.bounds.size.width, 4.0f);
    CGRect rect = self.track.bounds;
    if (self.vertical) {
        self.track.layer.cornerRadius = self.wideTrack ? MIN(25.0f, floorf(rect.size.width * 0.42f)) : 21.0f;
        CGFloat height = roundf(rect.size.height * self.value);
        CGFloat fillTop = rect.size.height - height;
        self.fill.frame = CGRectMake(0.0f, fillTop, rect.size.width, height);
        CGFloat glyphH = self.wideTrack ? 30.0f : 24.0f;
        CGFloat glyphBottom = self.wideTrack ? 39.0f : 32.0f;
        self.glyph.frame = CGRectMake(0.0f, rect.size.height - glyphBottom, rect.size.width, glyphH);
        self.filledGlyph.frame = CGRectOffset(self.glyph.frame, 0.0f, -fillTop);
    } else {
        self.fill.frame = CGRectMake(0.0f, 0.0f, roundf(rect.size.width * self.value), rect.size.height);
    }
}

- (void)setValue:(CGFloat)value {
    CGFloat bounded = MAX(0.0f, MIN(1.0f, value));
    if (fabsf(_value - bounded) < 0.001f) return;
    _value = bounded;
    self.accessibilityValue = [NSString stringWithFormat:@"%d%%", (int)lroundf(_value * 100.0f)];
    [self setNeedsLayout];
}

- (void)sendValueChangeIfNeeded:(BOOL)final {
    if (self.lastSentValue == self.value) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (self.vertical && !final && now - self.lastValueEvent < 1.0 / 30.0) return;
    self.lastValueEvent = now;
    self.lastSentValue = self.value;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)updateValueWithTouch:(UITouch *)touch {
    if (!touch) return;
    CGPoint point = [touch locationInView:self];
    if (self.vertical) {
        CGFloat dy = point.y - self.dragOrigin.y;
        if (!self.adjusting) {
            CGFloat dx = point.x - self.dragOrigin.x;
            if (fabsf(dy) < 4.0f || fabsf(dy) < fabsf(dx)) return;
            self.adjusting = YES;
            self.dragOrigin = CGPointMake(point.x, self.dragOrigin.y + copysignf(4.0f, dy));
            dy = point.y - self.dragOrigin.y;
        }
        CGFloat nextValue = self.dragStartValue - dy / MAX(1.0f, self.bounds.size.height);
        self.value = nextValue;
        if (nextValue < 0.0f || nextValue > 1.0f) {
            // Let a reversal take effect immediately at either limit.
            self.dragOrigin = point;
            self.dragStartValue = self.value;
        }
    } else {
        self.value = point.x / MAX(1.0f, self.bounds.size.width);
    }
    [self sendValueChangeIfNeeded:NO];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    self.lastSentValue = self.value;
    self.lastValueEvent = 0.0;
    if (self.vertical) {
        self.dragOrigin = [touch locationInView:self];
        self.dragStartValue = self.value;
        self.adjusting = NO;
    } else {
        [self updateValueWithTouch:touch];
    }
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateValueWithTouch:touch];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateValueWithTouch:touch];
    if (self.vertical) {
        BOOL wasAdjusting = self.adjusting;
        if (wasAdjusting) [self sendValueChangeIfNeeded:YES];
        self.adjusting = NO;
        if (wasAdjusting) [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
        return;
    }
    [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    BOOL wasAdjusting = (self.vertical && self.adjusting);
    if (wasAdjusting) [self sendValueChangeIfNeeded:YES];
    self.adjusting = NO;
    if (wasAdjusting) [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
    [super cancelTrackingWithEvent:event];
}

- (void)accessibilityIncrement {
    self.value += 0.10f;
    [self sendActionsForControlEvents:UIControlEventValueChanged | UIControlEventEditingDidEnd];
}

- (void)accessibilityDecrement {
    self.value -= 0.10f;
    [self sendActionsForControlEvents:UIControlEventValueChanged | UIControlEventEditingDidEnd];
}

@end

@interface LM18ControlCenter : NSObject <UIGestureRecognizerDelegate, UIAlertViewDelegate>
@property (nonatomic, weak) id<LM18ControlCenterDelegate> delegate;
@property (nonatomic, strong) LM18ControlCenterServices *services;
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UIView *rotContainer;
@property (nonatomic, assign) UIInterfaceOrientation builtOrientation;
@property (nonatomic, assign) BOOL builtGridStyle;
@property (nonatomic, assign) BOOL bottomEdgeMode;
@property (nonatomic, strong) UIWindow *bottomEdgeWindow;
@property (nonatomic, strong) UIPanGestureRecognizer *bottomEdgePan;
@property (nonatomic, assign) UIInterfaceOrientation bottomEdgePanOri;
@property (nonatomic, strong) UIImageView *backdropImage;
@property (nonatomic, strong) UIView *controls;
@property (nonatomic, strong) UIStatusBar *statusBar;
@property (nonatomic, strong) NSArray *switchButtons;
@property (nonatomic, strong) LM18ControlSlider *brightness;
@property (nonatomic, strong) LM18ControlSlider *volume;
@property (nonatomic, strong) LM18ControlSlider *songProgress;
@property (nonatomic, strong) UIImageView *artwork;
@property (nonatomic, strong) UILabel *songTitle;
@property (nonatomic, strong) UILabel *songArtist;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;
@property (nonatomic, strong) UIButton *previous;
@property (nonatomic, strong) UIButton *playPause;
@property (nonatomic, strong) UIButton *next;
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic, strong) UIAlertView *powerAlert;
@property (nonatomic, assign) NSInteger powerConfirmButtonIndex;
@property (nonatomic, copy) NSString *trackKey;
@property (nonatomic, assign) double trackDuration;
@property (nonatomic, assign) LM18ControlCenterPresentation presentation;
@property (nonatomic, assign) CGFloat progress;
@property (nonatomic, assign) CFTimeInterval lastTrackTime;
@property (nonatomic, assign) NSUInteger transition;
@property (nonatomic, assign) NSUInteger backdropGeneration;
@property (nonatomic, assign) BOOL backdropPreparing;
@property (nonatomic, strong) UIImage *cachedBackdropImage;
@property (nonatomic, assign) NSUInteger liveBackdropGeneration;
@property (nonatomic, assign) BOOL liveBackdropInFlight;
@property (nonatomic, assign) BOOL usingLiveBackdrop;
@property (nonatomic, strong) UIImage *pendingLiveBackdropImage;
@property (nonatomic, strong) AVCaptureDevice *cachedTorchDevice;
- (BOOL)isVisible;
- (BOOL)acceptsMediaUpdates;
- (void)schedulePreparation;
- (void)discardPreparedInterface;
- (void)handlePreferencesChanged;
- (void)updateBottomEdgeGrabber;
- (void)prepareReveal;
- (void)trackRevealAtDistance:(CGFloat)distance;
- (void)finishRevealAtDistance:(CGFloat)distance velocity:(CGFloat)velocity;
- (void)cancelReveal;
- (void)beginExternalDismiss;
- (void)trackExternalDismissAtDistance:(CGFloat)distance;
- (void)finishExternalDismissAtDistance:(CGFloat)distance velocity:(CGFloat)velocity;
- (void)cancelExternalDismiss;
- (void)openAnimated;
- (void)closeAnimated:(BOOL)animated;
- (void)refreshControls;
- (void)confirmPowerAction:(LM18Control)control;
- (void)settleOpen:(BOOL)open velocity:(CGFloat)velocity;
- (void)updateMusicWithTitle:(NSString *)title artist:(NSString *)artist trackKey:(NSString *)trackKey
                     playing:(BOOL)playing elapsed:(double)elapsed duration:(double)duration
                 loadArtwork:(UIImage *(^)(void))loadArtwork;
@end

@implementation LM18ControlCenter

- (id)init {
    self = [super init];
    if (self) {
        self.services = [[LM18ControlCenterServices alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onWallpaperChanged:)
                                                     name:@"SBWallpaperDidChangeNotification"
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onWallpaperChanged:(NSNotification *)note {
    self.backdropGeneration++;
    self.backdropPreparing = NO;
    self.cachedBackdropImage = nil;
    if (![self isVisible]) [self schedulePreparation];
}

- (BOOL)isVisible {
    return self.presentation != LM18ControlCenterHidden;
}

- (BOOL)acceptsMediaUpdates {
    return self.window && (self.presentation == LM18ControlCenterOpen || self.presentation == LM18ControlCenterHidden);
}

- (UIButton *)makeControlAt:(CGRect)frame icon:(LM18ControlIcon)icon size:(CGFloat)size title:(NSString *)title
                    control:(LM18Control)control showsTitle:(BOOL)showsTitle {
    LM18ControlCenterButton *button = [[LM18ControlCenterButton alloc] initWithFrame:frame];
    button.tag = control;
    button.accessibilityLabel = title;
    button.backgroundColor = LM18ControlSurfaceColor();
    button.inactiveSurfaceColor = LM18ControlSurfaceColor();
    button.layer.cornerRadius = frame.size.height * (showsTitle ? 0.46f : 0.5f);
    button.layer.borderWidth = 0.5f;
    button.layer.borderColor = LM18ControlBorderColor().CGColor;
    [button setImage:LM18DrawControlIcon(icon, size, nil) forState:UIControlStateNormal];
    if (control != LM18ControlAlarm && control != LM18ControlCalculator && control != LM18ControlCamera) {
        UIColor *accent = LM18ControlAccent(control);
        LM18ControlIcon activeIcon = (control == LM18ControlSilent) ? LM18ControlIconBellSlash : icon;
        [button setImage:LM18DrawControlIcon(activeIcon, size, accent) forState:UIControlStateSelected];
        [button setTitleColor:[UIColor colorWithWhite:0.12f alpha:1.0f] forState:UIControlStateSelected];
    }
    if (showsTitle) {
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        button.contentEdgeInsets = UIEdgeInsetsMake(0.0f, 11.0f, 0.0f, 14.0f);
        button.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 8.0f, 0.0f, -8.0f);
        button.titleLabel.font = [UIFont boldSystemFontOfSize:11.5f];
        button.titleLabel.adjustsFontSizeToFitWidth = YES;
        button.titleLabel.minimumScaleFactor = 0.78f;
        if (control == LM18ControlRotation || control == LM18ControlFlashlight) button.titleLabel.numberOfLines = 2;
        [button setTitle:title forState:UIControlStateNormal];
        [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    }
    [button addTarget:self action:@selector(onControlTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.controls addSubview:button];
    return button;
}

- (NSArray *)addConnectivitySquareAt:(CGRect)frame {
    UIView *card = [[UIView alloc] initWithFrame:frame];
    card.backgroundColor = LM18ControlSurfaceColor();
    card.layer.cornerRadius = 24.0f;
    card.layer.borderWidth = 0.5f;
    card.layer.borderColor = LM18ControlBorderColor().CGColor;
    [self.controls addSubview:card];

    CGFloat pad = floorf(frame.size.width * 0.09f);
    if (pad < 10.0f) pad = 10.0f;
    CGFloat innerGap = pad;
    CGFloat btnD = floorf((frame.size.width - 2.0f * pad - innerGap) * 0.5f);
    CGFloat iconSz = roundf(btnD * 0.52f);
    UIColor *offFill = [UIColor colorWithWhite:1.0f alpha:0.15f];

    LM18Control ctrls[4] = { LM18ControlAirplane, LM18ControlCellular, LM18ControlWiFi, LM18ControlBluetooth };
    LM18ControlIcon icons[4] = { LM18ControlIconAirplane, LM18ControlIconCellular, LM18ControlIconWiFi, LM18ControlIconBluetooth };
    NSString *titles[4] = {
        LM18ControlText(@"M\u00e1y bay", @"Airplane"),
        LM18ControlText(@"D\u1eef li\u1ec7u di \u0111\u1ed9ng", @"Cellular Data"),
        @"Wi-Fi",
        @"Bluetooth"
    };

    NSMutableArray *buttons = [NSMutableArray arrayWithCapacity:4];
    for (NSUInteger i = 0; i < 4; i++) {
        NSUInteger row = i / 2;
        NSUInteger col = i % 2;
        CGRect bf = CGRectMake(pad + col * (btnD + innerGap), pad + row * (btnD + innerGap), btnD, btnD);
        LM18ControlCenterButton *btn = [[LM18ControlCenterButton alloc] initWithFrame:bf];
        btn.tag = ctrls[i];
        btn.accessibilityLabel = titles[i];
        btn.usesColoredFill = YES;
        btn.inactiveSurfaceColor = offFill;
        btn.backgroundColor = offFill;
        btn.layer.cornerRadius = btnD * 0.5f;
        btn.layer.borderWidth = 0.0f;
        UIImage *img = LM18DrawControlIcon(icons[i], iconSz, [UIColor whiteColor]);
        [btn setImage:img forState:UIControlStateNormal];
        [btn setImage:img forState:UIControlStateSelected];
        [btn addTarget:self action:@selector(onControlTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:btn];
        [buttons addObject:btn];
    }
    return buttons;
}

- (void)addSquareMusicCardAt:(CGRect)frame {
    UIView *card = [[UIView alloc] initWithFrame:frame];
    card.backgroundColor = LM18ControlSurfaceColor();
    card.layer.cornerRadius = 24.0f;
    card.layer.borderWidth = 0.5f;
    card.layer.borderColor = LM18ControlBorderColor().CGColor;
    [self.controls addSubview:card];

    CGFloat pad = 12.0f;
    CGFloat artSide = roundf(MIN(frame.size.height * 0.35f, 46.0f));
    self.artwork = [[UIImageView alloc] initWithFrame:CGRectMake(pad, pad, artSide, artSide)];
    self.artwork.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.15f];
    self.artwork.layer.cornerRadius = 10.0f;
    self.artwork.clipsToBounds = YES;
    self.artwork.contentMode = UIViewContentModeScaleAspectFill;
    [card addSubview:self.artwork];

    CGFloat badgeD = 29.0f;
    UIView *airBadge = [[UIView alloc] initWithFrame:CGRectMake(frame.size.width - pad - badgeD, pad, badgeD, badgeD)];
    airBadge.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.15f];
    airBadge.layer.cornerRadius = badgeD * 0.5f;
    airBadge.userInteractionEnabled = NO;
    UIImageView *airIcon = [[UIImageView alloc] initWithFrame:airBadge.bounds];
    airIcon.contentMode = UIViewContentModeCenter;
    airIcon.image = LM18DrawControlIcon(LM18ControlIconAirPlay, 18.0f, [UIColor whiteColor]);
    [airBadge addSubview:airIcon];
    [card addSubview:airBadge];

    CGFloat textY = CGRectGetMaxY(self.artwork.frame) + 7.0f;
    CGFloat textW = frame.size.width - 2.0f * pad;
    self.songTitle = LM18ControlLabel(CGRectMake(pad, textY, textW, 17.0f), 13.0f, YES);
    self.songArtist = LM18ControlLabel(CGRectMake(pad, textY + 16.0f, textW, 12.0f), 9.5f, NO);
    self.songArtist.textColor = [UIColor colorWithWhite:1.0f alpha:0.65f];
    [card addSubview:self.songTitle];
    [card addSubview:self.songArtist];

    CGFloat btnRowH = 32.0f;
    CGFloat btnRowY = frame.size.height - btnRowH - 6.0f;
    CGFloat btnRowX = 8.0f;
    CGFloat btnRowW = frame.size.width - 16.0f;
    CGFloat btnW = floorf(btnRowW / 3.0f);
    CGFloat startX = btnRowX + floorf((btnRowW - 3.0f * btnW) * 0.5f);
    self.previous = [self mediaButtonAt:CGRectMake(startX, btnRowY, btnW, btnRowH) image:LM18PrevIconImage()
        label:LM18ControlText(@"B\u00e0i tr\u01b0\u1edbc", @"Previous") action:@selector(onPrevious) parent:card];
    self.playPause = [self mediaButtonAt:CGRectMake(startX + btnW, btnRowY, btnW, btnRowH) image:LM18PlayIconImage()
        label:LM18ControlText(@"Ph\u00e1t", @"Play") action:@selector(onPlayPause) parent:card];
    self.next = [self mediaButtonAt:CGRectMake(startX + 2.0f * btnW, btnRowY, btnW, btnRowH) image:LM18NextIconImage()
        label:LM18ControlText(@"B\u00e0i sau", @"Next") action:@selector(onNext) parent:card];

    self.songProgress = nil;
    self.elapsedLabel = nil;
    self.remainingLabel = nil;
    [self updateMusicWithTitle:nil artist:nil trackKey:nil playing:NO elapsed:0.0 duration:0.0 loadArtwork:nil];
}

- (void)addPowerButtonAt:(CGRect)frame icon:(LM18ControlIcon)icon title:(NSString *)title control:(LM18Control)control {
    UIButton *button = [[LM18ControlCenterButton alloc] initWithFrame:frame];
    button.tag = control;
    button.accessibilityLabel = title;
    button.accessibilityHint = LM18ControlText(@"Ch\u1ea1m v\u00e0 gi\u1eef \u0111\u1ec3 m\u1edf x\u00e1c nh\u1eadn", @"Touch and hold to open confirmation");
    [button setImage:LM18DrawControlIcon(icon, 18.0f, nil) forState:UIControlStateNormal];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onPowerButtonHeld:)];
    hold.minimumPressDuration = 0.60;
    [button addGestureRecognizer:hold];
    [self.controls addSubview:button];
}

- (UIButton *)mediaButtonAt:(CGRect)frame image:(UIImage *)image label:(NSString *)label action:(SEL)action parent:(UIView *)parent {
    UIButton *button = [[LM18ControlCenterButton alloc] initWithFrame:frame];
    button.accessibilityLabel = label;
    [button setImage:image forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:button];
    return button;
}

- (void)addMusicCardAt:(CGRect)frame {
    UIView *card = [[UIView alloc] initWithFrame:frame];
    card.backgroundColor = LM18ControlSurfaceColor();
    card.layer.cornerRadius = 22.0f;
    card.layer.borderWidth = 0.5f;
    card.layer.borderColor = LM18ControlBorderColor().CGColor;
    [self.controls addSubview:card];

    CGFloat artInset = 11.0f;
    CGFloat artSide = MIN(frame.size.height - artInset * 2.0f, floorf(frame.size.width * 0.34f));
    CGFloat artY = floorf((frame.size.height - artSide) * 0.5f);
    self.artwork = [[UIImageView alloc] initWithFrame:CGRectMake(artInset, artY, artSide, artSide)];
    self.artwork.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.16f];
    self.artwork.layer.cornerRadius = 13.0f;
    self.artwork.clipsToBounds = NO;
    self.artwork.contentMode = UIViewContentModeScaleToFill;
    [card addSubview:self.artwork];

    CGFloat x = CGRectGetMaxX(self.artwork.frame) + 10.0f;
    CGFloat width = frame.size.width - x - 12.0f;
    self.songTitle = LM18ControlLabel(CGRectMake(x, 14.0f, width, 20.0f), 14.5f, YES);
    self.songArtist = LM18ControlLabel(CGRectMake(x, 34.0f, width, 13.0f), 10.0f, NO);
    self.songArtist.textColor = [UIColor colorWithWhite:1.0f alpha:0.68f];
    [card addSubview:self.songTitle];
    [card addSubview:self.songArtist];

    CGFloat buttonWidth = floorf(width / 3.0f);
    CGFloat buttonX = x + (width - 3.0f * buttonWidth) * 0.5f;
    self.previous = [self mediaButtonAt:CGRectMake(buttonX, 46.0f, buttonWidth, 38.0f) image:LM18PrevIconImage()
        label:LM18ControlText(@"B\u00e0i tr\u01b0\u1edbc", @"Previous") action:@selector(onPrevious) parent:card];
    self.playPause = [self mediaButtonAt:CGRectMake(buttonX + buttonWidth, 46.0f, buttonWidth, 38.0f) image:LM18PlayIconImage()
        label:LM18ControlText(@"Ph\u00e1t", @"Play") action:@selector(onPlayPause) parent:card];
    self.next = [self mediaButtonAt:CGRectMake(buttonX + 2.0f * buttonWidth, 46.0f, buttonWidth, 38.0f) image:LM18NextIconImage()
        label:LM18ControlText(@"B\u00e0i sau", @"Next") action:@selector(onNext) parent:card];

    self.songProgress = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(x, 84.0f, width, 14.0f)
                                                       vertical:NO icon:nil filledIcon:nil];
    self.songProgress.accessibilityLabel = LM18ControlText(@"Ti\u1ebfn \u0111\u1ed9 b\u00e0i h\u00e1t", @"Playback position");
    [self.songProgress addTarget:self action:@selector(onSeek) forControlEvents:UIControlEventEditingDidEnd];
    [card addSubview:self.songProgress];
    CGFloat timeW = MIN(56.0f, floorf(width * 0.48f));
    self.elapsedLabel = LM18ControlLabel(CGRectMake(x, 99.0f, timeW, 12.0f), 9.0f, NO);
    self.remainingLabel = LM18ControlLabel(CGRectMake(x + width - timeW, 99.0f, timeW, 12.0f), 9.0f, NO);
    self.remainingLabel.textAlignment = NSTextAlignmentRight;
    [card addSubview:self.elapsedLabel];
    [card addSubview:self.remainingLabel];
    [self updateMusicWithTitle:nil artist:nil trackKey:nil playing:NO elapsed:0.0 duration:0.0 loadArtwork:nil];
}

static UIImage *LM18DrawChevronDownIcon(void) {
    static UIImage *cached = nil;
    if (cached) return cached;
    CGSize sz = CGSizeMake(30.0f, 12.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1.0f alpha:0.65f].CGColor);
    CGContextSetLineWidth(ctx, 3.2f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextMoveToPoint(ctx, 4.0f, 3.0f);
    CGContextAddLineToPoint(ctx, 15.0f, 9.0f);
    CGContextAddLineToPoint(ctx, 26.0f, 3.0f);
    CGContextStrokePath(ctx);
    cached = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return cached;
}

- (void)addDismissHandleForWidth:(CGFloat)width height:(CGFloat)height landscape:(BOOL)landscape {
    if (self.bottomEdgeMode) {
        UIButton *chevronBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        chevronBtn.frame = CGRectMake(floorf((width - 120.0f) * 0.5f), landscape ? 2.0f : 6.0f, 120.0f, 34.0f);
        chevronBtn.accessibilityLabel = LM18ControlText(@"\u0110\u00f3ng Trung t\u00e2m \u0111i\u1ec1u khi\u1ec3n", @"Close Control Center");
        [chevronBtn setImage:LM18DrawChevronDownIcon() forState:UIControlStateNormal];
        [chevronBtn addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
        UIPanGestureRecognizer *topPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDismissPan:)];
        topPan.delegate = self;
        topPan.maximumNumberOfTouches = 1;
        [chevronBtn addGestureRecognizer:topPan];
        [self.controls addSubview:chevronBtn];

        UIPanGestureRecognizer *bgPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDismissPan:)];
        bgPan.delegate = self;
        bgPan.maximumNumberOfTouches = 1;
        [self.controls addGestureRecognizer:bgPan];
        return;
    }

    CGFloat h = landscape ? 34.0f : 38.0f;
    CGFloat barW = landscape ? 104.0f : 72.0f;
    CGFloat barY = landscape ? 22.0f : 26.0f;
    UIButton *dismiss = [UIButton buttonWithType:UIButtonTypeCustom];
    dismiss.frame = CGRectMake(0.0f, height - h, width, h);
    dismiss.accessibilityLabel = LM18ControlText(@"\u0110\u00f3ng Trung t\u00e2m \u0111i\u1ec1u khi\u1ec3n", @"Close Control Center");
    [dismiss addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake((width - barW) * 0.5f, barY, barW, 4.0f)];
    bar.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.72f];
    bar.layer.cornerRadius = 2.0f;
    bar.userInteractionEnabled = NO;
    [dismiss addSubview:bar];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDismissPan:)];
    pan.delegate = self;
    pan.maximumNumberOfTouches = 1;
    [dismiss addGestureRecognizer:pan];
    [self.controls addSubview:dismiss];
}

- (void)updateBottomEdgeGrabber {
    BOOL wantBottom = LM18UseBottomEdgeControlCenter();
    if (!wantBottom) {
        if (self.bottomEdgeWindow) {
            self.bottomEdgeWindow.hidden = YES;
            self.bottomEdgeWindow = nil;
            self.bottomEdgePan = nil;
        }
        return;
    }
    if (!self.bottomEdgeWindow) {
        self.bottomEdgeWindow = [[UIWindow alloc] initWithFrame:CGRectZero];
        self.bottomEdgeWindow.windowLevel = 1050.0f;
        self.bottomEdgeWindow.backgroundColor = [UIColor clearColor];
        self.bottomEdgeWindow.opaque = NO;
        self.bottomEdgeWindow.userInteractionEnabled = YES;
        self.bottomEdgePan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onBottomEdgePan:)];
        self.bottomEdgePan.delegate = self;
        self.bottomEdgePan.maximumNumberOfTouches = 1;
        [self.bottomEdgeWindow addGestureRecognizer:self.bottomEdgePan];
    }

    CGRect sb = [UIScreen mainScreen].bounds;
    CGFloat w = sb.size.width;
    CGFloat h = sb.size.height;
    CGFloat strip = 16.0f;
    UIInterfaceOrientation ori = LM18CurrentOrientation();
    if (ori == UIInterfaceOrientationLandscapeRight) {
        self.bottomEdgeWindow.frame = CGRectMake(0.0f, 24.0f, strip, MAX(80.0f, h - 48.0f));
    } else if (ori == UIInterfaceOrientationLandscapeLeft) {
        self.bottomEdgeWindow.frame = CGRectMake(w - strip, 24.0f, strip, MAX(80.0f, h - 48.0f));
    } else if (ori == UIInterfaceOrientationPortraitUpsideDown) {
        self.bottomEdgeWindow.frame = CGRectMake(24.0f, 0.0f, MAX(80.0f, w - 48.0f), strip);
    } else {
        self.bottomEdgeWindow.frame = CGRectMake(24.0f, h - strip, MAX(80.0f, w - 48.0f), strip);
    }

    BOOL canShow = LM18CanShowNotificationCenter() && ![self isVisible];
    self.bottomEdgeWindow.hidden = !canShow;
}

- (void)onBottomEdgePan:(UIPanGestureRecognizer *)pan {
    UIWindow *win = self.bottomEdgeWindow;
    if (!win) return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.bottomEdgePanOri = LM18CurrentOrientation();
        [self prepareReveal];
    }
    CGPoint tr = [pan translationInView:win];
    CGPoint vel = [pan velocityInView:win];
    CGFloat upDist = -tr.y;
    CGFloat upVel = -vel.y;
    if (self.bottomEdgePanOri == UIInterfaceOrientationLandscapeRight) {
        upDist = tr.x;
        upVel = vel.x;
    } else if (self.bottomEdgePanOri == UIInterfaceOrientationLandscapeLeft) {
        upDist = -tr.x;
        upVel = -vel.x;
    } else if (self.bottomEdgePanOri == UIInterfaceOrientationPortraitUpsideDown) {
        upDist = tr.y;
        upVel = vel.y;
    }

    if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) {
        [self trackRevealAtDistance:MAX(0.0f, upDist)];
    } else if (pan.state == UIGestureRecognizerStateEnded) {
        [self finishRevealAtDistance:MAX(0.0f, upDist) velocity:upVel];
    } else if (pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed) {
        [self cancelReveal];
    }
}

- (void)buildInterfaceIfNeeded {
    UIInterfaceOrientation ori = LM18CurrentOrientation();
    BOOL gridStyle = LM18ShouldUseGridControlCenter();
    BOOL bottomMode = LM18UseBottomEdgeControlCenter();
    if (self.window) {
        if ((self.builtOrientation == ori && self.builtGridStyle == gridStyle && self.bottomEdgeMode == bottomMode) || [self isVisible]) return;
        [self discardPreparedInterface];
    }
    self.builtOrientation = ori;
    self.builtGridStyle = gridStyle;
    self.bottomEdgeMode = bottomMode;
    BOOL landscape = LM18IsLandscapeOrientation(ori);
    CGRect screenBounds = [UIScreen mainScreen].bounds;
    CGSize oriented = LM18OrientedScreenSize(ori);
    CGRect bounds = CGRectMake(0.0f, 0.0f, oriented.width, oriented.height);
    CGFloat width = bounds.size.width;
    CGFloat height = bounds.size.height;

    self.window = [[LM18NotificationCenterWindow alloc] initWithFrame:screenBounds];
    self.window.windowLevel = UIWindowLevelStatusBar + 70.0f;
    self.window.backgroundColor = [UIColor clearColor];
    self.window.opaque = NO;
    self.window.clipsToBounds = YES;

    self.backdropImage = [[UIImageView alloc] initWithFrame:screenBounds];
    self.backdropImage.opaque = NO;
    self.backdropImage.contentMode = UIViewContentModeScaleToFill;
    self.backdropImage.userInteractionEnabled = NO;
    self.backdropImage.image = self.cachedBackdropImage;
    self.backdropImage.backgroundColor = self.cachedBackdropImage ? [UIColor clearColor]
                                                                  : [UIColor colorWithRed:0.07f green:0.08f blue:0.11f alpha:0.86f];
    [self.window addSubview:self.backdropImage];

    self.rotContainer = [[UIView alloc] initWithFrame:bounds];
    self.rotContainer.bounds = bounds;
    self.rotContainer.center = CGPointMake(screenBounds.size.width * 0.5f, screenBounds.size.height * 0.5f);
    self.rotContainer.transform = CGAffineTransformMakeRotation(LM18RotationAngleForOrientation(ori));
    self.rotContainer.backgroundColor = [UIColor clearColor];
    self.rotContainer.clipsToBounds = YES;
    [self.window addSubview:self.rotContainer];

    self.controls = [[UIView alloc] initWithFrame:bounds];
    self.controls.layer.rasterizationScale = [UIScreen mainScreen].scale;
    UITapGestureRecognizer *dismissTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onClose)];
    dismissTap.delegate = self;
    dismissTap.cancelsTouchesInView = NO;
    [self.controls addGestureRecognizer:dismissTap];
    [self.rotContainer addSubview:self.controls];

    NSString *brightnessLabel = LM18ControlText(@"\u0110\u1ed9 s\u00e1ng", @"Brightness");
    NSString *volumeLabel = LM18ControlText(@"\u00c2m l\u01b0\u1ee3ng", @"Volume");
    UIColor *sun = [UIColor colorWithRed:1.0f green:0.80f blue:0.20f alpha:1.0f];
    UIColor *filledSun = [UIColor colorWithRed:0.96f green:0.72f blue:0.04f alpha:1.0f];
    UIColor *filledVolume = gridStyle
        ? [UIColor colorWithRed:0.12f green:0.62f blue:0.96f alpha:1.0f]
        : [UIColor colorWithWhite:0.22f alpha:1.0f];

    if (landscape && gridStyle) {
        // iOS 18 Grid Landscape Control Center (480x320 / 568x320)
        CGFloat totalW = 452.0f;
        CGFloat padX = floorf((width - totalW) * 0.5f);
        if (padX < 10.0f) padX = 10.0f;

        [self addPowerButtonAt:CGRectMake(padX - 4.0f, 4.0f, 38.0f, 38.0f) icon:LM18ControlIconRespring title:@"Respring" control:LM18ControlRespring];
        [self addPowerButtonAt:CGRectMake(width - padX - 34.0f, 4.0f, 38.0f, 38.0f) icon:LM18ControlIconPower
            title:LM18ControlText(@"T\u1eaft ngu\u1ed3n", @"Power off") control:LM18ControlPower];
        self.statusBar = LM18MakeNotificationCenterStatusBar(totalW - 84.0f);
        if (self.statusBar) {
            self.statusBar.frame = CGRectMake(padX + 42.0f, 13.0f, totalW - 84.0f, 20.0f);
            self.statusBar.userInteractionEnabled = NO;
            [self.controls addSubview:self.statusBar];
        }

        // Column 1: Connectivity 2x2 + Rotation/Silent + Focus Pill
        CGFloat col1W = 120.0f;
        NSArray *connBtns = [self addConnectivitySquareAt:CGRectMake(padX, 46.0f, col1W, 120.0f)];
        UIButton *rotation = [self makeControlAt:CGRectMake(padX, 174.0f, 54.0f, 50.0f) icon:LM18ControlIconRotation size:26.0f
                                         title:LM18ControlText(@"Kh\u00f3a xoay", @"Rotation") control:LM18ControlRotation showsTitle:NO];
        UIButton *silent = [self makeControlAt:CGRectMake(padX + 66.0f, 174.0f, 54.0f, 50.0f) icon:LM18ControlIconBell size:26.0f
                                       title:LM18ControlText(@"Im l\u1eb7ng", @"Silent") control:LM18ControlSilent showsTitle:NO];
        UIButton *quiet = [self makeControlAt:CGRectMake(padX, 232.0f, col1W, 44.0f) icon:LM18ControlIconMoon size:25.0f
                                      title:LM18ControlText(@"T\u1eadp trung", @"Focus") control:LM18ControlDoNotDisturb showsTitle:YES];
        quiet.layer.cornerRadius = 22.0f;

        // Column 2: Square/Compact Music Card + 4 Quick Action Circles
        CGFloat col2X = padX + col1W + 10.0f;
        CGFloat col2W = 192.0f;
        [self addSquareMusicCardAt:CGRectMake(col2X, 46.0f, col2W, 120.0f)];

        CGFloat qD = 44.0f;
        CGFloat qGap = floorf((col2W - 4.0f * qD) / 3.0f);
        CGFloat qY = 196.0f;
        UIButton *torch = [self makeControlAt:CGRectMake(col2X, qY, qD, qD) icon:LM18ControlIconFlashlight size:25.0f
                                      title:LM18ControlText(@"\u0110\u00e8n pin", @"Flashlight") control:LM18ControlFlashlight showsTitle:NO];
        [self makeControlAt:CGRectMake(col2X + (qD + qGap), qY, qD, qD) icon:LM18ControlIconAlarm size:25.0f
                      title:LM18ControlText(@"B\u00e1o th\u1ee9c", @"Clock") control:LM18ControlAlarm showsTitle:NO];
        [self makeControlAt:CGRectMake(col2X + 2.0f * (qD + qGap), qY, qD, qD) icon:LM18ControlIconCalculator size:24.0f
                      title:LM18ControlText(@"M\u00e1y t\u00ednh", @"Calculator") control:LM18ControlCalculator showsTitle:NO];
        [self makeControlAt:CGRectMake(col2X + 3.0f * (qD + qGap), qY, qD, qD) icon:LM18ControlIconCamera size:25.0f
                      title:@"Camera" control:LM18ControlCamera showsTitle:NO];

        NSMutableArray *allSwitches = [NSMutableArray arrayWithArray:connBtns];
        [allSwitches addObject:rotation];
        [allSwitches addObject:silent];
        [allSwitches addObject:quiet];
        [allSwitches addObject:torch];
        self.switchButtons = allSwitches;

        // Column 3: Plump Vertical Brightness (left) & Volume (right) Sliders
        CGFloat col3X = col2X + col2W + 10.0f;
        CGFloat sW = 54.0f;
        CGFloat sH = 230.0f;
        self.brightness = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(col3X, 46.0f, sW, sH)
                                                         vertical:YES icon:LM18DrawControlIcon(LM18ControlIconBrightness, 27.0f, sun)
                                                       filledIcon:LM18DrawControlIcon(LM18ControlIconBrightness, 27.0f, filledSun)];
        self.volume = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(col3X + sW + 12.0f, 46.0f, sW, sH)
                                                     vertical:YES icon:LM18DrawControlIcon(LM18ControlIconVolume, 26.0f, nil)
                                                   filledIcon:LM18DrawControlIcon(LM18ControlIconVolume, 26.0f, filledVolume)];
        self.brightness.wideTrack = YES;
        self.volume.wideTrack = YES;
        self.brightness.accessibilityLabel = brightnessLabel;
        self.volume.accessibilityLabel = volumeLabel;
        [self.brightness addTarget:self action:@selector(onBrightness:) forControlEvents:UIControlEventValueChanged];
        [self.brightness addTarget:self action:@selector(onBrightnessEnd:) forControlEvents:UIControlEventEditingDidEnd];
        [self.volume addTarget:self action:@selector(onVolume:) forControlEvents:UIControlEventValueChanged];
        [self.controls addSubview:self.brightness];
        [self.controls addSubview:self.volume];

        [self addDismissHandleForWidth:width height:height landscape:YES];
        return;
    }

    if (landscape) {
        // Authentic 3-column iOS 18 Landscape Control Center (480x320 / 568x320)
        CGFloat totalW = 444.0f;
        CGFloat padX = floorf((width - totalW) * 0.5f);
        if (padX < 12.0f) padX = 12.0f;

        [self addPowerButtonAt:CGRectMake(padX - 4.0f, 4.0f, 38.0f, 38.0f) icon:LM18ControlIconRespring title:@"Respring" control:LM18ControlRespring];
        [self addPowerButtonAt:CGRectMake(width - padX - 34.0f, 4.0f, 38.0f, 38.0f) icon:LM18ControlIconPower
            title:LM18ControlText(@"T\u1eaft ngu\u1ed3n", @"Power off") control:LM18ControlPower];
        self.statusBar = LM18MakeNotificationCenterStatusBar(totalW - 84.0f);
        if (self.statusBar) {
            self.statusBar.frame = CGRectMake(padX + 42.0f, 13.0f, totalW - 84.0f, 20.0f);
            self.statusBar.userInteractionEnabled = NO;
            [self.controls addSubview:self.statusBar];
        }

        // Column 1: Music Card + 4 Round Network Buttons
        CGFloat col1W = 216.0f;
        [self addMusicCardAt:CGRectMake(padX, 50.0f, col1W, 114.0f)];

        CGFloat netY = 176.0f;
        CGFloat netD = 48.0f;
        CGFloat netGap = 8.0f;
        UIButton *wifi = [self makeControlAt:CGRectMake(padX, netY, netD, netD) icon:LM18ControlIconWiFi size:24.0f
                                     title:@"Wi-Fi" control:LM18ControlWiFi showsTitle:NO];
        UIButton *bluetooth = [self makeControlAt:CGRectMake(padX + (netD + netGap), netY, netD, netD) icon:LM18ControlIconBluetooth size:22.0f
                                          title:@"Bluetooth" control:LM18ControlBluetooth showsTitle:NO];
        UIButton *data = [self makeControlAt:CGRectMake(padX + 2.0f * (netD + netGap), netY, netD, netD) icon:LM18ControlIconCellular size:24.0f
                                     title:LM18ControlText(@"D\u1eef li\u1ec7u di \u0111\u1ed9ng", @"Cellular Data") control:LM18ControlCellular showsTitle:NO];
        UIButton *airplane = [self makeControlAt:CGRectMake(padX + 3.0f * (netD + netGap), netY, netD, netD) icon:LM18ControlIconAirplane size:25.0f
                                         title:LM18ControlText(@"M\u00e1y bay", @"Airplane") control:LM18ControlAirplane showsTitle:NO];

        // Column 2: 4 Stacked Pills (Rotation, Alarm, Flashlight, Do Not Disturb)
        CGFloat col2X = padX + col1W + 10.0f;
        CGFloat col2W = 104.0f;
        CGFloat pH = 46.0f;
        CGFloat pGap = 8.0f;
        UIButton *rotation = [self makeControlAt:CGRectMake(col2X, 50.0f, col2W, pH) icon:LM18ControlIconRotation size:20.0f
                                         title:LM18ControlText(@"Kh\u00f3a xoay", @"Rotation") control:LM18ControlRotation showsTitle:YES];
        [self makeControlAt:CGRectMake(col2X, 50.0f + (pH + pGap), col2W, pH) icon:LM18ControlIconAlarm size:21.0f
                      title:LM18ControlText(@"B\u00e1o th\u1ee9c", @"Alarm") control:LM18ControlAlarm showsTitle:YES];
        UIButton *torch = [self makeControlAt:CGRectMake(col2X, 50.0f + 2.0f * (pH + pGap), col2W, pH) icon:LM18ControlIconFlashlight size:20.0f
                                      title:LM18ControlText(@"\u0110\u00e8n pin", @"Flashlight") control:LM18ControlFlashlight showsTitle:YES];
        UIButton *quiet = [self makeControlAt:CGRectMake(col2X, 50.0f + 3.0f * (pH + pGap), col2W, pH) icon:LM18ControlIconMoon size:20.0f
                                      title:LM18ControlText(@"K. l\u00e0m phi\u1ec1n", @"DND") control:LM18ControlDoNotDisturb showsTitle:YES];
        self.switchButtons = [NSArray arrayWithObjects:wifi, bluetooth, airplane, data, rotation, quiet, torch, nil];

        // Column 3: Tall Vertical Brightness & Volume Sliders
        CGFloat col3X = col2X + col2W + 10.0f;
        CGFloat sW = 48.0f;
        CGFloat sH = 208.0f;
        self.brightness = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(col3X, 50.0f, sW, sH)
                                                         vertical:YES icon:LM18DrawControlIcon(LM18ControlIconBrightness, 22.0f, sun)
                                                       filledIcon:LM18DrawControlIcon(LM18ControlIconBrightness, 22.0f, filledSun)];
        self.volume = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(col3X + sW + 8.0f, 50.0f, sW, sH)
                                                     vertical:YES icon:LM18DrawControlIcon(LM18ControlIconVolume, 22.0f, nil)
                                                   filledIcon:LM18DrawControlIcon(LM18ControlIconVolume, 22.0f, filledVolume)];
        self.brightness.accessibilityLabel = brightnessLabel;
        self.volume.accessibilityLabel = volumeLabel;
        [self.brightness addTarget:self action:@selector(onBrightness:) forControlEvents:UIControlEventValueChanged];
        [self.brightness addTarget:self action:@selector(onBrightnessEnd:) forControlEvents:UIControlEventEditingDidEnd];
        [self.volume addTarget:self action:@selector(onVolume:) forControlEvents:UIControlEventValueChanged];
        [self.controls addSubview:self.brightness];
        [self.controls addSubview:self.volume];

        [self addDismissHandleForWidth:width height:height landscape:YES];
        return;
    }

    if (gridStyle) {
        // Authentic iOS 18 Grid Portrait Control Center (320x480 iPhone 4S / 320x568 iPhone 5)
        CGFloat margin = 22.0f, gap = 12.0f;
        CGFloat contentWidth = width - 2.0f * margin;
        CGFloat unit = floorf((contentWidth - 3.0f * gap) / 4.0f);
        CGFloat halfWidth = 2.0f * unit + gap;
        CGFloat col1 = margin;
        CGFloat col2 = col1 + unit + gap;
        CGFloat col3 = col2 + unit + gap;
        CGFloat col4 = col3 + unit + gap;
        CGFloat tallShift = MAX(0.0f, floorf((height - 480.0f) * 0.30f));

        [self addPowerButtonAt:CGRectMake(margin - 6.0f, 8.0f, 44.0f, 44.0f) icon:LM18ControlIconRespring title:@"Respring" control:LM18ControlRespring];
        [self addPowerButtonAt:CGRectMake(width - margin - 38.0f, 8.0f, 44.0f, 44.0f) icon:LM18ControlIconPower
            title:LM18ControlText(@"T\u1eaft ngu\u1ed3n", @"Power off") control:LM18ControlPower];
        self.statusBar = LM18MakeNotificationCenterStatusBar(contentWidth);
        if (self.statusBar) {
            self.statusBar.frame = CGRectMake(margin, 54.0f + tallShift * 0.4f, contentWidth, 20.0f);
            self.statusBar.userInteractionEnabled = NO;
            [self.controls addSubview:self.statusBar];
        }

        // Top Row: 2x2 Connectivity Square (left) + 2x2 Music Square (right)
        CGFloat topY = 84.0f + tallShift;
        NSArray *connBtns = [self addConnectivitySquareAt:CGRectMake(col1, topY, halfWidth, halfWidth)];
        [self addSquareMusicCardAt:CGRectMake(col3, topY, halfWidth, halfWidth)];

        // Middle Section: Left (Rotation + Silent, Focus pill) | Right (Plump Brightness + Volume Sliders)
        CGFloat midY = topY + halfWidth + 14.0f;
        CGFloat focusY = midY + unit + gap;
        UIButton *rotation = [self makeControlAt:CGRectMake(col1, midY, unit, unit) icon:LM18ControlIconRotation size:32.0f
                                         title:LM18ControlText(@"Kh\u00f3a xoay", @"Rotation") control:LM18ControlRotation showsTitle:NO];
        UIButton *silent = [self makeControlAt:CGRectMake(col2, midY, unit, unit) icon:LM18ControlIconBell size:31.0f
                                       title:LM18ControlText(@"Im l\u1eb7ng", @"Silent") control:LM18ControlSilent showsTitle:NO];
        UIButton *quiet = [self makeControlAt:CGRectMake(col1, focusY, halfWidth, unit) icon:LM18ControlIconMoon size:30.0f
                                      title:LM18ControlText(@"T\u1eadp trung", @"Focus") control:LM18ControlDoNotDisturb showsTitle:YES];
        quiet.layer.cornerRadius = unit * 0.5f;
        quiet.contentEdgeInsets = UIEdgeInsetsMake(0.0f, 12.0f, 0.0f, 12.0f);
        quiet.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 8.0f, 0.0f, -8.0f);
        quiet.titleLabel.font = [UIFont boldSystemFontOfSize:13.0f];

        self.brightness = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(col3, midY, unit, halfWidth)
                                                         vertical:YES icon:LM18DrawControlIcon(LM18ControlIconBrightness, 29.0f, sun)
                                                       filledIcon:LM18DrawControlIcon(LM18ControlIconBrightness, 29.0f, filledSun)];
        self.volume = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(col4, midY, unit, halfWidth)
                                                     vertical:YES icon:LM18DrawControlIcon(LM18ControlIconVolume, 28.0f, nil)
                                                   filledIcon:LM18DrawControlIcon(LM18ControlIconVolume, 28.0f, filledVolume)];
        self.brightness.wideTrack = YES;
        self.volume.wideTrack = YES;
        self.brightness.accessibilityLabel = brightnessLabel;
        self.volume.accessibilityLabel = volumeLabel;
        [self.brightness addTarget:self action:@selector(onBrightness:) forControlEvents:UIControlEventValueChanged];
        [self.brightness addTarget:self action:@selector(onBrightnessEnd:) forControlEvents:UIControlEventEditingDidEnd];
        [self.volume addTarget:self action:@selector(onVolume:) forControlEvents:UIControlEventValueChanged];
        [self.controls addSubview:self.brightness];
        [self.controls addSubview:self.volume];

        // Bottom Row: 4 Circular Quick Actions (Flashlight, Clock/Alarm, Calculator, Camera)
        CGFloat botY = midY + halfWidth + 14.0f;
        UIButton *torch = [self makeControlAt:CGRectMake(col1, botY, unit, unit) icon:LM18ControlIconFlashlight size:31.0f
                                      title:LM18ControlText(@"\u0110\u00e8n pin", @"Flashlight") control:LM18ControlFlashlight showsTitle:NO];
        [self makeControlAt:CGRectMake(col2, botY, unit, unit) icon:LM18ControlIconAlarm size:31.0f
                      title:LM18ControlText(@"B\u00e1o th\u1ee9c", @"Clock") control:LM18ControlAlarm showsTitle:NO];
        [self makeControlAt:CGRectMake(col3, botY, unit, unit) icon:LM18ControlIconCalculator size:30.0f
                      title:LM18ControlText(@"M\u00e1y t\u00ednh", @"Calculator") control:LM18ControlCalculator showsTitle:NO];
        [self makeControlAt:CGRectMake(col4, botY, unit, unit) icon:LM18ControlIconCamera size:31.0f
                      title:@"Camera" control:LM18ControlCamera showsTitle:NO];

        NSMutableArray *allSwitches = [NSMutableArray arrayWithArray:connBtns];
        [allSwitches addObject:rotation];
        [allSwitches addObject:silent];
        [allSwitches addObject:quiet];
        [allSwitches addObject:torch];
        self.switchButtons = allSwitches;

        [self addDismissHandleForWidth:width height:height landscape:NO];
        return;
    }

    CGFloat margin = 23.0f, gap = 11.0f;
    CGFloat contentWidth = width - 2.0f * margin;
    CGFloat unit = (contentWidth - 3.0f * gap) / 4.0f;
    CGFloat halfWidth = 2.0f * unit + gap;
    CGFloat second = margin + unit + gap;
    CGFloat third = second + unit + gap;
    CGFloat fourth = third + unit + gap;
    CGFloat tallShift = MAX(0.0f, floorf((height - 480.0f) * 0.28f));

    [self addPowerButtonAt:CGRectMake(margin - 6.0f, 8.0f, 44.0f, 44.0f) icon:LM18ControlIconRespring title:@"Respring" control:LM18ControlRespring];
    [self addPowerButtonAt:CGRectMake(width - margin - 38.0f, 8.0f, 44.0f, 44.0f) icon:LM18ControlIconPower
        title:LM18ControlText(@"T\u1eaft ngu\u1ed3n", @"Power off") control:LM18ControlPower];
    self.statusBar = LM18MakeNotificationCenterStatusBar(contentWidth);
    if (self.statusBar) {
        self.statusBar.frame = CGRectMake(margin, 56.0f + tallShift * 0.4f, contentWidth, 20.0f);
        self.statusBar.userInteractionEnabled = NO;
        [self.controls addSubview:self.statusBar];
    }
    CGRect musicFrame = CGRectMake(margin, 82.0f + tallShift, contentWidth, 114.0f);
    [self addMusicCardAt:musicFrame];

    CGFloat radioY = CGRectGetMaxY(musicFrame) + 12.0f;
    CGFloat pairY = radioY + unit + 11.0f;
    CGFloat pillHeight = 51.0f;
    CGFloat pairHeight = 2.0f * pillHeight + gap;
    CGFloat shortcutsY = pairY + pairHeight + 11.0f;
    UIButton *wifi = [self makeControlAt:CGRectMake(margin, radioY, unit, unit) icon:LM18ControlIconWiFi size:27.0f
                                 title:@"Wi-Fi" control:LM18ControlWiFi showsTitle:NO];
    UIButton *bluetooth = [self makeControlAt:CGRectMake(second, radioY, unit, unit) icon:LM18ControlIconBluetooth size:25.0f
                                      title:@"Bluetooth" control:LM18ControlBluetooth showsTitle:NO];
    UIButton *data = [self makeControlAt:CGRectMake(third, radioY, unit, unit) icon:LM18ControlIconCellular size:27.0f
                                 title:LM18ControlText(@"D\u1eef li\u1ec7u di \u0111\u1ed9ng", @"Cellular Data") control:LM18ControlCellular showsTitle:NO];
    UIButton *airplane = [self makeControlAt:CGRectMake(fourth, radioY, unit, unit) icon:LM18ControlIconAirplane size:28.0f
                                     title:LM18ControlText(@"M\u00e1y bay", @"Airplane") control:LM18ControlAirplane showsTitle:NO];
    UIButton *rotation = [self makeControlAt:CGRectMake(margin, pairY, halfWidth, pillHeight) icon:LM18ControlIconRotation size:24.0f
                                     title:LM18ControlText(@"Kh\u00f3a xoay", @"Rotation") control:LM18ControlRotation showsTitle:YES];
    [self makeControlAt:CGRectMake(margin, pairY + pillHeight + gap, halfWidth, pillHeight) icon:LM18ControlIconAlarm size:25.0f
                  title:LM18ControlText(@"B\u00e1o th\u1ee9c", @"Alarm") control:LM18ControlAlarm showsTitle:YES];
    UIButton *torch = [self makeControlAt:CGRectMake(margin, shortcutsY, halfWidth, 46.0f) icon:LM18ControlIconFlashlight size:23.0f
                                  title:LM18ControlText(@"\u0110\u00e8n pin", @"Flashlight") control:LM18ControlFlashlight showsTitle:YES];
    UIButton *quiet = [self makeControlAt:CGRectMake(third, shortcutsY, halfWidth, 46.0f) icon:LM18ControlIconMoon size:24.0f
                                  title:LM18ControlText(@"Kh\u00f4ng l\u00e0m phi\u1ec1n", @"Do Not Disturb") control:LM18ControlDoNotDisturb showsTitle:YES];
    self.switchButtons = [NSArray arrayWithObjects:wifi, bluetooth, airplane, data, rotation, quiet, torch, nil];

    self.brightness = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(third, pairY, unit, pairHeight)
                                                     vertical:YES icon:LM18DrawControlIcon(LM18ControlIconBrightness, 23.0f, sun)
                                                   filledIcon:LM18DrawControlIcon(LM18ControlIconBrightness, 23.0f, filledSun)];
    self.volume = [[LM18ControlSlider alloc] initWithFrame:CGRectMake(fourth, pairY, unit, pairHeight)
                                                 vertical:YES icon:LM18DrawControlIcon(LM18ControlIconVolume, 23.0f, nil)
                                               filledIcon:LM18DrawControlIcon(LM18ControlIconVolume, 23.0f, filledVolume)];
    self.brightness.accessibilityLabel = brightnessLabel;
    self.volume.accessibilityLabel = volumeLabel;
    [self.brightness addTarget:self action:@selector(onBrightness:) forControlEvents:UIControlEventValueChanged];
    [self.brightness addTarget:self action:@selector(onBrightnessEnd:) forControlEvents:UIControlEventEditingDidEnd];
    [self.volume addTarget:self action:@selector(onVolume:) forControlEvents:UIControlEventValueChanged];
    [self.controls addSubview:self.brightness];
    [self.controls addSubview:self.volume];
    [self addDismissHandleForWidth:width height:height landscape:NO];
}

- (void)schedulePreparation {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(prepareIfIdle:) object:nil];
    [self updateBottomEdgeGrabber];
    if (![self isVisible]) {
        [self performSelector:@selector(prepareIfIdle:) withObject:nil afterDelay:0.26
                      inModes:[NSArray arrayWithObject:NSDefaultRunLoopMode]];
    }
}

- (void)prepareIfIdle:(id)unused {
    if ([self isVisible] || gLM18NotificationSwipeRoute != LM18NotificationSwipeStock
        || __atomic_load_n(&gLM18NotificationCenterVisible, __ATOMIC_RELAXED) || !LM18CanShowNotificationCenter()) return;
    [self.services prepare];
    [self buildInterfaceIfNeeded];
    [self prepareCachedBackdropIfNeeded];
    [self refreshControls];
    [self.delegate refreshNowPlayingAnimated:NO];
}

- (void)discardPreparedInterface {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(prepareIfIdle:) object:nil];
    if ([self isVisible]) return;
    self.window = nil;
    self.rotContainer = nil;
    self.builtOrientation = (UIInterfaceOrientation)0;
    self.builtGridStyle = NO;
    self.backdropImage = nil;
    self.controls = nil;
    self.statusBar = nil;
    self.switchButtons = nil;
    self.brightness = nil;
    self.volume = nil;
    self.songProgress = nil;
    self.artwork = nil;
    self.songTitle = nil;
    self.songArtist = nil;
    self.elapsedLabel = nil;
    self.remainingLabel = nil;
    self.previous = nil;
    self.playPause = nil;
    self.next = nil;
    self.trackKey = nil;
    self.backdropGeneration++;
    self.backdropPreparing = NO;
    self.cachedBackdropImage = nil;
    self.liveBackdropGeneration++;
    self.liveBackdropInFlight = NO;
    self.usingLiveBackdrop = NO;
    self.pendingLiveBackdropImage = nil;
    self.cachedTorchDevice = nil;
}

- (void)handlePreferencesChanged {
    if (![self isVisible] && self.window && self.builtGridStyle != LM18ShouldUseGridControlCenter()) {
        [self discardPreparedInterface];
        [self schedulePreparation];
    }
}

- (void)setControlsRasterized:(BOOL)rasterized {
    if (!self.controls) return;
    if (self.controls.layer.shouldRasterize != rasterized) {
        self.controls.layer.shouldRasterize = rasterized;
    }
}

- (void)applyLiveBackdropImage:(UIImage *)blur animated:(BOOL)animated {
    if (!blur || !self.backdropImage) return;
    self.pendingLiveBackdropImage = nil;
    if (animated) {
        CATransition *fade = [CATransition animation];
        fade.type = kCATransitionFade;
        fade.duration = 0.14;
        [self.backdropImage.layer addAnimation:fade forKey:@"LM18LiveBlurFade"];
    }
    self.backdropImage.image = blur;
    self.backdropImage.backgroundColor = [UIColor clearColor];
}

- (void)captureLiveBackdropForReveal {
    NSUInteger generation = ++self.liveBackdropGeneration;
    self.pendingLiveBackdropImage = nil;
    self.liveBackdropInFlight = NO;
    CGImageRef screen = LM18CreateControlCenterScreenImage();
    if (!screen) return;

    self.liveBackdropInFlight = YES;
    CGSize bounds = [UIScreen mainScreen].bounds.size;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        @autoreleasepool {
            UIImage *blur = LM18BlurredControlCenterBackdrop(screen, bounds);
            CGImageRelease(screen);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.liveBackdropGeneration != generation) return;
                self.liveBackdropInFlight = NO;
                if (!blur) return;
                if (self.presentation == LM18ControlCenterHidden) {
                    if (gLM18NotificationSwipeRoute == LM18NotificationSwipeControlCenter) {
                        self.pendingLiveBackdropImage = blur;
                    }
                    return;
                }
                if (self.window.hidden
                    || !self.usingLiveBackdrop
                    || self.presentation == LM18ControlCenterDraggingClose
                    || (self.presentation == LM18ControlCenterSettling && self.progress == 0.0f)) return;
                if (self.presentation == LM18ControlCenterRevealing || self.presentation == LM18ControlCenterSettling) {
                    [self applyLiveBackdropImage:blur animated:NO];
                } else if (self.presentation == LM18ControlCenterOpen) {
                    [self applyLiveBackdropImage:blur animated:YES];
                }
            });
        }
    });
}

- (void)prepareCachedBackdropIfNeeded {
    if (self.cachedBackdropImage || self.backdropPreparing) return;
    UIImage *wallpaper = LM18ControlCenterWallpaperImage();
    CGImageRef srcRef = wallpaper.CGImage;
    if (!srcRef) return;
    CGImageRetain(srcRef);
    self.backdropPreparing = YES;
    NSUInteger generation = ++self.backdropGeneration;
    CGSize bounds = [UIScreen mainScreen].bounds.size;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        @autoreleasepool {
            UIImage *blur = LM18BlurredControlCenterBackdrop(srcRef, bounds);
            CGImageRelease(srcRef);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.backdropGeneration != generation) return;
                self.backdropPreparing = NO;
                if (!blur) return;
                self.cachedBackdropImage = blur;
                if (self.backdropImage && !self.usingLiveBackdrop) {
                    self.backdropImage.image = blur;
                    self.backdropImage.backgroundColor = [UIColor clearColor];
                }
            });
        }
    });
}

- (void)captureLiveBackdropSynchronously {
    self.usingLiveBackdrop = YES;
    self.liveBackdropGeneration++;
    self.liveBackdropInFlight = NO;
    CGImageRef screen = LM18CreateControlCenterScreenImage();
    if (screen) {
        UIImage *blur = LM18BlurredControlCenterBackdrop(screen, [UIScreen mainScreen].bounds.size);
        CGImageRelease(screen);
        self.pendingLiveBackdropImage = blur;
    } else {
        self.usingLiveBackdrop = NO;
        [self prepareCachedBackdropIfNeeded];
    }
}

- (void)prepareReveal {
    if (self.presentation != LM18ControlCenterHidden || !LM18CanShowNotificationCenter()) return;
    [self buildInterfaceIfNeeded];
    if (self.bottomEdgeMode) {
        [self captureLiveBackdropSynchronously];
    } else if (LM18HasForegroundApp()) {
        self.usingLiveBackdrop = YES;
        [self captureLiveBackdropForReveal];
    } else {
        self.usingLiveBackdrop = NO;
        [self prepareCachedBackdropIfNeeded];
    }
}

- (void)updateMusicWithTitle:(NSString *)title artist:(NSString *)artist trackKey:(NSString *)trackKey
                     playing:(BOOL)playing elapsed:(double)elapsed duration:(double)duration
                 loadArtwork:(UIImage *(^)(void))loadArtwork {
    BOOL hasTrack = trackKey != nil;
    if (!hasTrack) {
        self.trackKey = nil;
        self.artwork.image = nil;
        self.artwork.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.16f];
    } else if (![self.trackKey isEqualToString:trackKey]) {
        self.trackKey = trackKey;
        UIImage *raw = loadArtwork ? loadArtwork() : nil;
        CGFloat corner = self.artwork.layer.cornerRadius > 0.0f ? self.artwork.layer.cornerRadius : 13.0f;
        UIImage *rounded = raw ? LM18RoundedArtworkImage(raw, self.artwork.bounds.size.width, corner) : nil;
        self.artwork.image = rounded;
        self.artwork.backgroundColor = rounded ? [UIColor clearColor] : [UIColor colorWithWhite:1.0f alpha:0.16f];
    }
    self.songTitle.text = title.length ? title : (hasTrack ? LM18ControlText(@"\u0110ang ph\u00e1t", @"Now Playing")
                                                         : LM18ControlText(@"Kh\u00f4ng ph\u00e1t", @"Not Playing"));
    CGFloat titlePt = self.builtGridStyle ? (hasTrack ? 13.0f : 12.5f) : (hasTrack ? 15.0f : 13.5f);
    self.songTitle.font = [UIFont boldSystemFontOfSize:titlePt];
    self.songTitle.alpha = hasTrack ? 1.0f : 0.56f;
    self.songArtist.text = hasTrack ? artist : nil;
    self.previous.enabled = hasTrack;
    self.playPause.enabled = YES;
    self.next.enabled = hasTrack;
    self.previous.alpha = hasTrack ? 1.0f : 0.38f;
    self.playPause.alpha = (hasTrack || self.builtGridStyle) ? 1.0f : 0.38f;
    self.next.alpha = self.previous.alpha;
    [self.playPause setImage:(playing ? LM18PauseIconImage() : LM18PlayIconImage()) forState:UIControlStateNormal];
    self.playPause.accessibilityLabel = playing ? LM18ControlText(@"T\u1ea1m d\u1eebng", @"Pause") : LM18ControlText(@"Ph\u00e1t", @"Play");
    self.trackDuration = hasTrack && isfinite(duration) && duration > 0.0 ? duration : 0.0;
    self.songProgress.enabled = self.trackDuration > 0.5;
    self.songProgress.alpha = self.songProgress.enabled ? 1.0f : 0.48f;
    self.elapsedLabel.alpha = hasTrack ? 0.83f : 0.58f;
    self.remainingLabel.alpha = self.elapsedLabel.alpha;
    if (!self.songProgress.tracking) {
        elapsed = isfinite(elapsed) ? MAX(0.0, elapsed) : 0.0;
        self.songProgress.value = self.trackDuration > 0.0 ? elapsed / self.trackDuration : 0.0;
        self.elapsedLabel.text = hasTrack ? LM18FormatTime(elapsed, NO) : @"--:--";
        self.remainingLabel.text = self.trackDuration > 0.0 ? LM18FormatTime(MAX(0.0, self.trackDuration - elapsed), YES) : @"--:--";
    }
}

- (NSInteger)stateForControl:(LM18Control)control {
    if (control == LM18ControlFlashlight) {
        if (!self.cachedTorchDevice) {
            self.cachedTorchDevice = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
        }
        return self.cachedTorchDevice.hasTorch ? (self.cachedTorchDevice.torchMode == AVCaptureTorchModeOn) : -1;
    }
    if (control == LM18ControlCellular && [self.services stateForControl:LM18ControlAirplane] == 1) return -1;
    return [self.services stateForControl:control];
}

- (void)updateStateTitleForButton:(UIButton *)button value:(NSString *)value {
    NSString *title = button.accessibilityLabel;
    NSMutableAttributedString *displayTitle = nil;
    if (value.length > 0) {
        UIColor *titleColor = [button titleColorForState:button.selected ? UIControlStateSelected : UIControlStateNormal];
        UIColor *stateColor = button.selected ? [UIColor colorWithWhite:0.34f alpha:1.0f]
                                              : [UIColor colorWithWhite:1.0f alpha:0.72f];
        NSDictionary *titleStyle = [NSDictionary dictionaryWithObjectsAndKeys:
            [UIFont boldSystemFontOfSize:11.5f], NSFontAttributeName, titleColor, NSForegroundColorAttributeName, nil];
        NSDictionary *stateStyle = [NSDictionary dictionaryWithObjectsAndKeys:
            [UIFont systemFontOfSize:9.5f], NSFontAttributeName, stateColor, NSForegroundColorAttributeName, nil];
        displayTitle = [[NSMutableAttributedString alloc] initWithString:title attributes:titleStyle];
        [displayTitle appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:value]
                                                                              attributes:stateStyle]];
    }
    [button setAttributedTitle:displayTitle forState:UIControlStateNormal];
    [button setAttributedTitle:displayTitle forState:UIControlStateSelected];
}

- (void)refreshSwitchButton:(UIButton *)button {
    LM18Control control = (LM18Control)button.tag;
    NSInteger state = [self stateForControl:control];
    button.enabled = state >= 0;
    button.alpha = state >= 0 ? 1.0f : 0.52f;
    BOOL active = state == 1;
    LM18ControlCenterButton *ccButton = [button isKindOfClass:[LM18ControlCenterButton class]]
        ? (LM18ControlCenterButton *)button : nil;
    if (button.selected != active) {
        button.selected = active;
        UIColor *color = nil;
        if (ccButton && ccButton.usesColoredFill) {
            color = active ? LM18ControlAccent(control)
                           : (ccButton.inactiveSurfaceColor ? ccButton.inactiveSurfaceColor : [UIColor colorWithWhite:1.0f alpha:0.15f]);
            button.layer.borderColor = [UIColor clearColor].CGColor;
        } else {
            color = active ? LM18ControlActiveSurfaceColor() : LM18ControlSurfaceColor();
            button.layer.borderColor = active ? [UIColor colorWithWhite:1.0f alpha:0.35f].CGColor
                                              : LM18ControlBorderColor().CGColor;
        }
        if (self.presentation == LM18ControlCenterOpen) {
            LM18SmoothAnimate(0.14, ^{ button.backgroundColor = color; }, nil);
        } else {
            button.backgroundColor = color;
        }
    }
    NSString *value = nil;
    if (state >= 0) {
        if (control == LM18ControlRotation) {
            value = active ? LM18ControlText(@"\u0110\u00e3 kh\u00f3a", @"Locked")
                           : LM18ControlText(@"\u0110\u00e3 m\u1edf", @"Unlocked");
        } else {
            value = active ? LM18ControlText(@"B\u1eadt", @"On") : LM18ControlText(@"T\u1eaft", @"Off");
        }
    }
    if (button.accessibilityValue != value && ![button.accessibilityValue isEqualToString:value]) {
        if (!self.builtGridStyle && (control == LM18ControlRotation || control == LM18ControlFlashlight)) {
            [self updateStateTitleForButton:button value:value];
        }
        button.accessibilityValue = value;
    }
}

- (void)refreshControls {
    for (UIButton *button in self.switchButtons) [self refreshSwitchButton:button];
    if (!self.brightness.tracking) self.brightness.value = [self.services currentSystemBrightness];
    if (!self.volume.tracking) self.volume.value = [self.delegate cardCurrentSystemVolume:nil];
}

- (void)onRefresh:(NSTimer *)timer {
    if (self.presentation != LM18ControlCenterOpen) return;
    [self refreshControls];
    [self.delegate refreshNowPlayingAnimated:NO];
}

- (void)refreshAfterToggle {
    if (self.presentation == LM18ControlCenterOpen) [self refreshControls];
}

- (void)applyControlTap:(UIButton *)button {
    LM18Control control = (LM18Control)button.tag;
    if (control == LM18ControlAlarm) {
        [self closeAnimated:NO];
        [self.delegate openClockAlarm];
        return;
    }
    if (control == LM18ControlCalculator) {
        [self closeAnimated:NO];
        [self.delegate openCalculator];
        return;
    }
    if (control == LM18ControlCamera) {
        [self closeAnimated:NO];
        [self.delegate openCamera];
        return;
    }
    NSInteger state = [self stateForControl:control];
    if (state < 0) return;
    if (control == LM18ControlFlashlight) [self.delegate setTorchEnabled:(state == 0)];
    else [self.services setState:(state == 0) forControl:control];
    [self refreshSwitchButton:button];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refreshAfterToggle) object:nil];
    [self performSelector:@selector(refreshAfterToggle) withObject:nil afterDelay:0.28];
}

- (void)onControlTapped:(UIButton *)button {
    if (self.presentation != LM18ControlCenterOpen) return;
    NSUInteger transition = self.transition;
    // Give the press feedback a frame before calling the legacy system services.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 55 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (self.presentation == LM18ControlCenterOpen && self.transition == transition) {
            [self applyControlTap:button];
        }
    });
}

- (void)onPowerButtonHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan) return;
    UIButton *button = (UIButton *)hold.view;
    button.highlighted = NO;
    [self confirmPowerAction:(LM18Control)button.tag];
}

- (void)confirmPowerAction:(LM18Control)control {
    if (control != LM18ControlRespring && control != LM18ControlPower) return;
    if (self.presentation != LM18ControlCenterOpen || self.powerAlert.visible || !LM18CanShowNotificationCenter()) return;
    SpringBoard *springBoard = (SpringBoard *)[UIApplication sharedApplication];
    SEL action = control == LM18ControlRespring ? @selector(relaunchSpringBoard) : @selector(powerDown);
    if (![springBoard respondsToSelector:action]) return;
    [self closeAnimated:NO];
    NSString *title = control == LM18ControlRespring ? @"Respring" : LM18ControlText(@"T\u1eaft ngu\u1ed3n", @"Power Off");
    NSString *message = control == LM18ControlRespring
        ? LM18ControlText(@"N\u1ea1p l\u1ea1i SpringBoard?", @"Reload SpringBoard?")
        : LM18ControlText(@"T\u1eaft ngu\u1ed3n iPhone?", @"Power off the iPhone?");
    // Set the buttons individually so variadic alert hooks cannot alter the confirmation's arguments.
    UIAlertView *alert = [[UIAlertView alloc] init];
    alert.title = title;
    alert.message = message;
    alert.delegate = self;
    NSInteger cancelIndex = [alert addButtonWithTitle:LM18ControlText(@"H\u1ee7y", @"Cancel")];
    self.powerConfirmButtonIndex = [alert addButtonWithTitle:title];
    alert.cancelButtonIndex = cancelIndex;
    alert.tag = control;
    self.powerAlert = alert;
    [alert show];
}

- (void)alertView:(UIAlertView *)alertView didDismissWithButtonIndex:(NSInteger)buttonIndex {
    if (alertView != self.powerAlert) return;
    NSInteger confirmIndex = self.powerConfirmButtonIndex;
    self.powerAlert = nil;
    if (buttonIndex < 0 || buttonIndex != confirmIndex || !LM18IsSpringBoardUnlocked()) return;
    SpringBoard *springBoard = (SpringBoard *)[UIApplication sharedApplication];
    if (alertView.tag == LM18ControlRespring && [springBoard respondsToSelector:@selector(relaunchSpringBoard)]) {
        [springBoard relaunchSpringBoard];
    } else if (alertView.tag == LM18ControlPower && [springBoard respondsToSelector:@selector(powerDown)]) {
        [springBoard powerDown];
    }
}

- (void)onBrightness:(LM18ControlSlider *)slider {
    if (self.presentation == LM18ControlCenterOpen) [self.services setSystemBrightness:(float)slider.value commit:NO];
}

- (void)onBrightnessEnd:(LM18ControlSlider *)slider {
    [self.services setSystemBrightness:(float)slider.value commit:YES];
}

- (void)onVolume:(LM18ControlSlider *)slider {
    if (self.presentation != LM18ControlCenterOpen) return;
    // SpringBoard can present the HUD from a volume notification after the setter returns.
    gLM18ControlCenterVolumeHUDUntil = CACurrentMediaTime() + 0.35;
    [self.delegate setControlCenterVolume:(float)slider.value];
}

- (void)onSeek {
    if (self.presentation == LM18ControlCenterOpen) [self.delegate seekToFraction:(float)self.songProgress.value duration:self.trackDuration];
}

- (void)onPrevious { if (self.trackKey) [self.delegate cardDidTapPrev:nil]; }
- (void)onPlayPause { [self.delegate cardDidTapPlayPause:nil]; }
- (void)onNext { if (self.trackKey) [self.delegate cardDidTapNext:nil]; }
- (void)onClose { [self closeAnimated:YES]; }

- (void)setProgress:(CGFloat)progress {
    CGFloat clamped = MAX(0.0f, MIN(1.0f, progress));
    if (clamped == _progress) return;
    if (clamped > 0.0f && clamped < 1.0f && fabsf(_progress - clamped) < 0.002f) return;
    _progress = clamped;
    if (self.bottomEdgeMode) {
        CGFloat activeH = self.rotContainer ? self.rotContainer.bounds.size.height : self.window.bounds.size.height;
        if (activeH < 100.0f) activeH = [UIScreen mainScreen].bounds.size.height;
        // Reach full creamy blur by ~25% pull height (matching real iOS Control Center!)
        self.backdropImage.alpha = MIN(1.0f, _progress * 4.0f);
        self.controls.alpha = 1.0f;
        CGFloat ty = (_progress >= 1.0f) ? 0.0f : (1.0f - _progress) * activeH;
        self.controls.transform = CGAffineTransformMakeTranslation(0.0f, ty);
    } else {
        self.backdropImage.alpha = _progress;
        self.controls.alpha = _progress;
        CGFloat ty = (_progress >= 1.0f) ? 0.0f : -(1.0f - _progress) * 36.0f;
        self.controls.transform = CGAffineTransformMakeTranslation(0.0f, ty);
    }
}

- (void)beginRevealPresentationIfNeeded {
    if (self.presentation != LM18ControlCenterHidden) return;
    [self buildInterfaceIfNeeded];
    BOOL inApp = self.usingLiveBackdrop || LM18HasForegroundApp();
    self.usingLiveBackdrop = inApp;
    if (inApp) {
        if (self.pendingLiveBackdropImage) {
            [self applyLiveBackdropImage:self.pendingLiveBackdropImage animated:NO];
        } else {
            self.backdropImage.image = nil;
            self.backdropImage.backgroundColor = [UIColor colorWithWhite:0.05f alpha:0.68f];
            if (!self.liveBackdropInFlight) {
                // Capture while the overlay window is still hidden.
                [self captureLiveBackdropForReveal];
            }
        }
    } else {
        [self prepareCachedBackdropIfNeeded];
        self.backdropImage.image = self.cachedBackdropImage;
        self.backdropImage.backgroundColor = self.cachedBackdropImage
            ? [UIColor clearColor]
            : [UIColor colorWithRed:0.07f green:0.08f blue:0.11f alpha:0.86f];
    }
    self.presentation = LM18ControlCenterRevealing;
    self.controls.userInteractionEnabled = NO;
    _progress = 0.0f;
    self.lastTrackTime = CACurrentMediaTime();
    self.backdropImage.alpha = 0.0f;
    self.controls.alpha = self.bottomEdgeMode ? 1.0f : 0.0f;
    CGFloat startShift = -36.0f;
    if (self.bottomEdgeMode) {
        CGFloat activeH = self.rotContainer ? self.rotContainer.bounds.size.height : self.window.bounds.size.height;
        startShift = (activeH >= 100.0f) ? activeH : [UIScreen mainScreen].bounds.size.height;
    }
    self.controls.transform = CGAffineTransformMakeTranslation(0.0f, startShift);
    [self setControlsRasterized:YES];
    self.window.hidden = NO;
}

- (void)trackRevealAtDistance:(CGFloat)distance {
    if (self.presentation == LM18ControlCenterHidden) {
        if (distance <= 0.0f || !LM18CanShowNotificationCenter()) return;
        [self beginRevealPresentationIfNeeded];
    }
    if (self.presentation == LM18ControlCenterRevealing) {
        CGFloat activeH = self.rotContainer ? self.rotContainer.bounds.size.height : self.window.bounds.size.height;
        if (activeH < 100.0f) activeH = [UIScreen mainScreen].bounds.size.height;
        if (self.bottomEdgeMode) {
            // True 1:1 pixel-for-pixel tracking under the finger + gentle elastic rubber-band past the top!
            if (distance > activeH) {
                _progress = 1.0f;
                self.backdropImage.alpha = 1.0f;
                self.controls.alpha = 1.0f;
                self.controls.transform = CGAffineTransformMakeTranslation(0.0f, -(distance - activeH) * 0.16f);
            } else {
                CGFloat clamped = MAX(0.0f, MIN(1.0f, distance / activeH));
                _progress = clamped;
                self.backdropImage.alpha = MIN(1.0f, clamped * 4.0f);
                self.controls.alpha = 1.0f;
                self.controls.transform = CGAffineTransformMakeTranslation(0.0f, (1.0f - clamped) * activeH);
            }
            return;
        }
        CGFloat rawTarget = MAX(0.0f, MIN(1.0f, distance / MAX(1.0f, activeH * 0.62f)));
        CFTimeInterval now = CACurrentMediaTime();
        CFTimeInterval dt = now - self.lastTrackTime;
        self.lastTrackTime = now;
        if (dt < 0.001) dt = 0.016;
        if (dt > 0.05) dt = 0.05;
        // Cap reveal speed so fast flicks glide smoothly instead of jumping in 2-3 frames.
        CGFloat maxStep = (CGFloat)(dt * 2.1);
        CGFloat next = self.progress;
        if (rawTarget > next) next = MIN(rawTarget, next + maxStep);
        else next = MAX(rawTarget, next - maxStep * 1.4f);
        self.progress = next;
    }
}

- (void)finishRevealAtDistance:(CGFloat)distance velocity:(CGFloat)velocity {
    CGFloat height = self.rotContainer
        ? self.rotContainer.bounds.size.height
        : LM18OrientedScreenSize(LM18CurrentOrientation()).height;
    BOOL open = LM18CanShowNotificationCenter() && LM18ShouldFinishNotificationCenterSwipe(distance, velocity, height);
    if (open && self.presentation == LM18ControlCenterHidden) {
        [self beginRevealPresentationIfNeeded];
    }
    if (self.presentation == LM18ControlCenterRevealing) {
        [self settleOpen:open velocity:velocity];
    } else if (![self isVisible]) {
        self.liveBackdropGeneration++;
        self.liveBackdropInFlight = NO;
        self.usingLiveBackdrop = NO;
        self.pendingLiveBackdropImage = nil;
        [self schedulePreparation];
    }
}

- (void)cancelReveal {
    if (self.presentation == LM18ControlCenterRevealing) {
        [self settleOpen:NO velocity:0.0f];
    } else if (![self isVisible]) {
        self.liveBackdropGeneration++;
        self.liveBackdropInFlight = NO;
        self.usingLiveBackdrop = NO;
        self.pendingLiveBackdropImage = nil;
        [self schedulePreparation];
    }
}

- (void)finishClosing {
    [self.services endBrightnessAdjustment];
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
    gLM18ControlCenterVolumeHUDUntil = 0.0;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refreshAfterToggle) object:nil];
    [self setControlsRasterized:NO];
    self.window.hidden = YES;
    self.liveBackdropGeneration++;
    self.liveBackdropInFlight = NO;
    self.usingLiveBackdrop = NO;
    self.pendingLiveBackdropImage = nil;
    [self.backdropImage.layer removeAllAnimations];
    [self.controls.layer removeAllAnimations];
    self.backdropImage.image = nil;
    self.controls.userInteractionEnabled = NO;
    self.backdropImage.alpha = 0.0f;
    self.controls.alpha = self.bottomEdgeMode ? 1.0f : 0.0f;
    CGFloat resetShift = -36.0f;
    if (self.bottomEdgeMode) {
        CGFloat activeH = self.rotContainer ? self.rotContainer.bounds.size.height : self.window.bounds.size.height;
        resetShift = (activeH >= 100.0f) ? activeH : [UIScreen mainScreen].bounds.size.height;
    }
    self.controls.transform = CGAffineTransformMakeTranslation(0.0f, resetShift);
    self.presentation = LM18ControlCenterHidden;
    _progress = 0.0f;
    [self updateBottomEdgeGrabber];
    [self schedulePreparation];
}

- (void)settleOpen:(BOOL)open velocity:(CGFloat)velocity {
    self.presentation = LM18ControlCenterSettling;
    self.controls.userInteractionEnabled = NO;
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;

    NSUInteger transition = ++self.transition;
    CGFloat target = open ? 1.0f : 0.0f;
    CGFloat remaining = fabsf(target - self.progress);
    void (^complete)(BOOL) = ^(BOOL finished) {
        if (self.transition != transition) return;
        if (!open || !LM18CanShowNotificationCenter()) {
            [self finishClosing];
            return;
        }
        self.presentation = LM18ControlCenterOpen;
        [self setControlsRasterized:NO];
        self.controls.userInteractionEnabled = YES;
        if (self.bottomEdgeWindow) self.bottomEdgeWindow.hidden = YES;
        if (self.usingLiveBackdrop && self.pendingLiveBackdropImage) {
            [self applyLiveBackdropImage:self.pendingLiveBackdropImage animated:YES];
        }
        [self.services prepare];
        if ([self.statusBar respondsToSelector:@selector(forceUpdateData:)]) [self.statusBar forceUpdateData:YES];
        [self onRefresh:nil];
        self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(onRefresh:) userInfo:nil repeats:YES];
    };
    if (remaining <= 0.003f && (!open || fabsf((float)self.controls.transform.ty) <= 0.5f)) {
        self.progress = target;
        complete(YES);
        return;
    }
    [self setControlsRasterized:YES];
    if (self.bottomEdgeMode) {
        NSTimeInterval duration = open ? (0.38 + 0.16 * remaining) : (0.26 + 0.14 * remaining);
        if (open) {
            // Reach full creamy blur quickly + distinct Apple spring overshoot bounce at the top!
            [UIView animateWithDuration:MIN(0.18, duration * 0.42)
                                  delay:0.0
                                options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction)
                             animations:^{
                self.backdropImage.alpha = 1.0f;
            } completion:nil];

            [CATransaction begin];
            [CATransaction setAnimationTimingFunction:
                [CAMediaTimingFunction functionWithControlPoints:0.18f :1.26f :0.32f :1.0f]];
            [UIView animateWithDuration:duration
                                  delay:0.0
                                options:(UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction)
                             animations:^{
                _progress = 1.0f;
                self.controls.alpha = 1.0f;
                self.controls.transform = CGAffineTransformIdentity;
            } completion:complete];
            [CATransaction commit];
        } else {
            [CATransaction begin];
            [CATransaction setAnimationTimingFunction:
                [CAMediaTimingFunction functionWithControlPoints:0.32f :0.0f :0.28f :1.0f]];
            [UIView animateWithDuration:duration
                                  delay:0.0
                                options:(UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction)
                             animations:^{
                self.progress = 0.0f;
            } completion:complete];
            [CATransaction commit];
        }
    } else {
        NSTimeInterval duration = open ? (0.24 + 0.18 * remaining) : (0.20 + 0.14 * remaining);
        LM18SmoothAnimate(duration, ^{
            self.progress = target;
        }, complete);
    }
}

- (void)openAnimated {
    if ([self isVisible] || !LM18CanShowNotificationCenter()) return;
    [self buildInterfaceIfNeeded];
    if (self.bottomEdgeMode || LM18HasForegroundApp()) {
        [self captureLiveBackdropSynchronously];
    } else {
        self.usingLiveBackdrop = NO;
        [self prepareCachedBackdropIfNeeded];
    }
    [self beginRevealPresentationIfNeeded];
    [self settleOpen:YES velocity:0.0f];
}

- (void)closeAnimated:(BOOL)animated {
    if (![self isVisible]) return;
    if (gLM18NotificationSwipeRoute == LM18NotificationSwipeControlCenter
        || gLM18NotificationSwipeRoute == LM18NotificationSwipeControlCenterDismiss) {
        gLM18NotificationSwipeRoute = LM18NotificationSwipeIgnore;
    }
    if (animated) {
        [self settleOpen:NO velocity:0.0f];
    } else {
        self.transition++;
        [self.backdropImage.layer removeAllAnimations];
        [self.controls.layer removeAllAnimations];
        [self finishClosing];
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.bottomEdgePan) {
        return self.presentation == LM18ControlCenterHidden
            && LM18CanShowNotificationCenter()
            && !__atomic_load_n(&gLM18NotificationCenterVisible, __ATOMIC_RELAXED);
    }
    if ([gestureRecognizer isKindOfClass:[UITapGestureRecognizer class]]) {
        return self.presentation == LM18ControlCenterOpen && touch.view == self.controls;
    }
    if ([gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]] && gestureRecognizer.view == self.controls) {
        UIView *v = touch.view;
        while (v && v != self.controls) {
            if ([v isKindOfClass:[LM18ControlSlider class]]) return NO;
            v = v.superview;
        }
    }
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.bottomEdgePan) {
        if (self.presentation != LM18ControlCenterHidden || !LM18CanShowNotificationCenter()) return NO;
        if (__atomic_load_n(&gLM18NotificationCenterVisible, __ATOMIC_RELAXED)) return NO;
        UIWindow *win = self.bottomEdgeWindow;
        if (!win) return NO;
        CGPoint vel = [self.bottomEdgePan velocityInView:win];
        UIInterfaceOrientation ori = LM18CurrentOrientation();
        CGFloat upVel = -vel.y;
        CGFloat sideVel = vel.x;
        if (ori == UIInterfaceOrientationLandscapeRight) {
            upVel = vel.x;
            sideVel = vel.y;
        } else if (ori == UIInterfaceOrientationLandscapeLeft) {
            upVel = -vel.x;
            sideVel = vel.y;
        } else if (ori == UIInterfaceOrientationPortraitUpsideDown) {
            upVel = vel.y;
            sideVel = vel.x;
        }
        return upVel > 0.0f && upVel >= fabsf(sideVel) * 1.1f;
    }
    if (self.presentation != LM18ControlCenterOpen) return NO;
    if (![gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    UIView *coordView = self.rotContainer ? self.rotContainer : self.window;
    CGPoint velocity = [(UIPanGestureRecognizer *)gestureRecognizer velocityInView:coordView];
    if (self.bottomEdgeMode) {
        return velocity.y > 0.0f && velocity.y >= fabsf(velocity.x);
    }
    return velocity.y < 0.0f && -velocity.y >= fabsf(velocity.x);
}

- (void)onDismissPan:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.presentation = LM18ControlCenterDraggingClose;
        self.lastTrackTime = CACurrentMediaTime();
        [self setControlsRasterized:YES];
    }
    if (self.presentation != LM18ControlCenterDraggingClose) return;
    UIView *coordView = self.rotContainer ? self.rotContainer : self.window;
    CGFloat height = coordView.bounds.size.height;
    CGFloat offset = [pan translationInView:coordView].y;
    if (self.bottomEdgeMode) {
        if (offset < 0.0f) {
            _progress = 1.0f;
            self.backdropImage.alpha = 1.0f;
            self.controls.alpha = 1.0f;
            self.controls.transform = CGAffineTransformMakeTranslation(0.0f, offset * 0.16f);
        } else {
            CGFloat clamped = MAX(0.0f, MIN(1.0f, 1.0f - offset / MAX(1.0f, height)));
            _progress = clamped;
            self.backdropImage.alpha = MIN(1.0f, clamped * 4.0f);
            self.controls.alpha = 1.0f;
            self.controls.transform = CGAffineTransformMakeTranslation(0.0f, (1.0f - clamped) * height);
        }
    } else {
        CGFloat rawTarget = MAX(0.0f, MIN(1.0f, 1.0f + offset / MAX(1.0f, height * 0.62f)));
        CFTimeInterval now = CACurrentMediaTime();
        CFTimeInterval dt = now - self.lastTrackTime;
        self.lastTrackTime = now;
        if (dt < 0.001) dt = 0.016;
        if (dt > 0.05) dt = 0.05;
        CGFloat maxStep = (CGFloat)(dt * 2.4);
        CGFloat next = self.progress;
        if (rawTarget < next) next = MAX(rawTarget, next - maxStep);
        else next = MIN(rawTarget, next + maxStep * 1.4f);
        self.progress = next;
    }
    if (pan.state == UIGestureRecognizerStateEnded) {
        CGFloat velocity = [pan velocityInView:coordView].y;
        CGFloat closeDist = self.bottomEdgeMode ? offset : -offset;
        CGFloat closeVel = self.bottomEdgeMode ? velocity : -velocity;
        BOOL close = LM18ShouldFinishNotificationCenterSwipe(closeDist, closeVel, height);
        [self settleOpen:!close velocity:velocity];
    } else if (pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed) {
        [self settleOpen:YES velocity:0.0f];
    }
}

- (void)beginExternalDismiss {
    if (self.presentation != LM18ControlCenterOpen || !self.bottomEdgeMode) return;
    self.presentation = LM18ControlCenterDraggingClose;
    self.lastTrackTime = CACurrentMediaTime();
    [self setControlsRasterized:YES];
}

- (void)trackExternalDismissAtDistance:(CGFloat)distance {
    if (self.presentation != LM18ControlCenterDraggingClose || !self.bottomEdgeMode) return;
    UIView *coordView = self.rotContainer ? self.rotContainer : self.window;
    CGFloat height = coordView ? coordView.bounds.size.height : [UIScreen mainScreen].bounds.size.height;
    if (distance < 0.0f) {
        _progress = 1.0f;
        self.backdropImage.alpha = 1.0f;
        self.controls.alpha = 1.0f;
        self.controls.transform = CGAffineTransformMakeTranslation(0.0f, distance * 0.16f);
    } else {
        CGFloat clamped = MAX(0.0f, MIN(1.0f, 1.0f - distance / MAX(1.0f, height)));
        _progress = clamped;
        self.backdropImage.alpha = MIN(1.0f, clamped * 4.0f);
        self.controls.alpha = 1.0f;
        self.controls.transform = CGAffineTransformMakeTranslation(0.0f, (1.0f - clamped) * height);
    }
}

- (void)finishExternalDismissAtDistance:(CGFloat)distance velocity:(CGFloat)velocity {
    if (self.presentation != LM18ControlCenterDraggingClose || !self.bottomEdgeMode) return;
    UIView *coordView = self.rotContainer ? self.rotContainer : self.window;
    CGFloat height = coordView ? coordView.bounds.size.height : [UIScreen mainScreen].bounds.size.height;
    BOOL close = LM18ShouldFinishNotificationCenterSwipe(distance, velocity, height);
    [self settleOpen:!close velocity:velocity];
}

- (void)cancelExternalDismiss {
    if (self.presentation == LM18ControlCenterDraggingClose) {
        [self settleOpen:YES velocity:0.0f];
    }
}

@end

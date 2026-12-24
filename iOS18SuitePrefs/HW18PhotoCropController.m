// HW18PhotoCropController — Aspect-Ratio WYSIWYG Photo Cropper (2x2 & 4x2) for iOS 6
// Target: iOS 6.0+ (armv7) | ARC | Zero Obj-C literals | Zero iOS 7+ APIs

#import "HW18PhotoCropController.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static UIImage *HW18CropNormalizeImage(UIImage *src, CGFloat maxSide) {
    if (!src) return nil;
    CGSize sz = src.size;
    if (sz.width <= 0.0f || sz.height <= 0.0f) return src;
    CGFloat scale = MIN(1.0f, maxSide / MAX(sz.width, sz.height));
    CGSize target = CGSizeMake(MAX(2.0f, floorf((float)(sz.width * scale))),
                               MAX(2.0f, floorf((float)(sz.height * scale))));
    UIGraphicsBeginImageContextWithOptions(target, YES, 1.0f);
    [src drawInRect:CGRectMake(0.0f, 0.0f, target.width, target.height)];
    UIImage *outImg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return outImg ? outImg : src;
}

@interface HW18PhotoCropController ()
@property (nonatomic, strong) UIImage *sourceImage;
@property (nonatomic, assign) BOOL isWide;
@property (nonatomic, copy) void (^cancelBlock)(void);
@property (nonatomic, copy) void (^finishBlock)(UIImage *croppedImage);
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIImageView *maskOverlayView;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, assign) CGRect cropRect;
@property (nonatomic, assign) CGSize baseImageViewSize;
@property (nonatomic, assign) BOOL didInitialCenter;
@end

@implementation HW18PhotoCropController

- (id)initWithImage:(UIImage *)image
             isWide:(BOOL)isWide
           onCancel:(void (^)(void))cancelBlock
           onFinish:(void (^)(UIImage *croppedImage))finishBlock {
    self = [super init];
    if (self) {
        self.sourceImage = HW18CropNormalizeImage(image, 1100.0f);
        self.isWide = isWide;
        self.cancelBlock = cancelBlock;
        self.finishBlock = finishBlock;
        self.title = isWide ? @"C\u0103n \u1ea3nh 4\u00d72" : @"C\u0103n \u1ea3nh 2\u00d72";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    self.scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.backgroundColor = [UIColor blackColor];
    self.scrollView.showsHorizontalScrollIndicator = NO;
    self.scrollView.showsVerticalScrollIndicator = NO;
    self.scrollView.bouncesZoom = YES;
    self.scrollView.decelerationRate = UIScrollViewDecelerationRateFast;
    self.scrollView.delegate = self;
    [self.view addSubview:self.scrollView];

    self.imageView = [[UIImageView alloc] initWithImage:self.sourceImage];
    self.imageView.contentMode = UIViewContentModeScaleToFill;
    [self.scrollView addSubview:self.imageView];

    self.maskOverlayView = [[UIImageView alloc] initWithFrame:self.view.bounds];
    self.maskOverlayView.userInteractionEnabled = NO;
    [self.view addSubview:self.maskOverlayView];

    self.hintLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.hintLabel.backgroundColor = [UIColor clearColor];
    self.hintLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
    self.hintLabel.textAlignment = NSTextAlignmentCenter;
    self.hintLabel.font = [UIFont boldSystemFontOfSize:13.0f];
    self.hintLabel.text = self.isWide
        ? @"K\u00e9o & ph\u00f3ng to \u0111\u1ec3 c\u0103n khung 4\u00d72"
        : @"K\u00e9o & ph\u00f3ng to \u0111\u1ec3 c\u0103n khung 2\u00d72";
    [self.view addSubview:self.hintLabel];

    self.bottomBar = [[UIView alloc] initWithFrame:CGRectZero];
    self.bottomBar.backgroundColor = [UIColor colorWithWhite:0.08f alpha:0.94f];
    [self.view addSubview:self.bottomBar];

    UIView *topLine = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
    topLine.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    topLine.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.18f];
    [self.bottomBar addSubview:topLine];

    UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    cancelBtn.tag = 101;
    cancelBtn.titleLabel.font = [UIFont systemFontOfSize:16.5f];
    [cancelBtn setTitle:@"H\u1ee7y" forState:UIControlStateNormal];
    [cancelBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [cancelBtn addTarget:self action:@selector(onCancelTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:cancelBtn];

    UIButton *chooseBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    chooseBtn.tag = 102;
    chooseBtn.titleLabel.font = [UIFont boldSystemFontOfSize:16.5f];
    [chooseBtn setTitle:@"Ch\u1ecdn" forState:UIControlStateNormal];
    [chooseBtn setTitleColor:[UIColor colorWithRed:0.24f green:0.66f blue:1.0f alpha:1.0f] forState:UIControlStateNormal];
    [chooseBtn addTarget:self action:@selector(onChooseTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:chooseBtn];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    if (w < 100.0f || h < 150.0f) return;

    CGFloat barH = 54.0f;
    CGFloat workH = h - barH;
    self.scrollView.frame = CGRectMake(0.0f, 0.0f, w, workH);
    self.maskOverlayView.frame = CGRectMake(0.0f, 0.0f, w, workH);
    self.bottomBar.frame = CGRectMake(0.0f, workH, w, barH);

    UIButton *cancelBtn = (UIButton *)[self.bottomBar viewWithTag:101];
    UIButton *chooseBtn = (UIButton *)[self.bottomBar viewWithTag:102];
    cancelBtn.frame = CGRectMake(12.0f, 4.0f, 84.0f, barH - 8.0f);
    chooseBtn.frame = CGRectMake(w - 96.0f, 4.0f, 84.0f, barH - 8.0f);

    // Exact WYSIWYG widget aspect ratio: 4x2 = 292:138 (~2.116:1), 2x2 = 1:1
    CGFloat cropW = self.isWide ? MIN(292.0f, w - 28.0f) : MIN(256.0f, w - 64.0f);
    CGFloat cropH = self.isWide ? floorf((float)(cropW * (138.0f / 292.0f))) : cropW;
    CGFloat cropX = floorf((float)((w - cropW) * 0.5f));
    CGFloat cropY = floorf((float)((workH - cropH) * 0.5f));
    self.cropRect = CGRectMake(cropX, cropY, cropW, cropH);

    self.hintLabel.frame = CGRectMake(16.0f, MAX(14.0f, cropY - 34.0f), w - 32.0f, 22.0f);
    self.maskOverlayView.image = [self buildMaskOverlayForSize:CGSizeMake(w, workH) cropRect:self.cropRect];

    if (!self.didInitialCenter && self.sourceImage) {
        self.didInitialCenter = YES;
        CGSize imgSz = self.sourceImage.size;
        CGFloat baseScale = MAX(cropW / MAX(1.0f, imgSz.width), cropH / MAX(1.0f, imgSz.height));
        CGFloat ivW = ceilf((float)(imgSz.width * baseScale));
        CGFloat ivH = ceilf((float)(imgSz.height * baseScale));
        self.baseImageViewSize = CGSizeMake(ivW, ivH);

        self.scrollView.zoomScale = 1.0f;
        self.scrollView.minimumZoomScale = 1.0f;
        self.scrollView.maximumZoomScale = 4.5f;
        self.imageView.frame = CGRectMake(0.0f, 0.0f, ivW, ivH);
        self.scrollView.contentSize = CGSizeMake(ivW, ivH);
        self.scrollView.contentInset = UIEdgeInsetsMake(cropY, cropX, workH - CGRectGetMaxY(self.cropRect), w - CGRectGetMaxX(self.cropRect));
        self.scrollView.contentOffset = CGPointMake(floorf((float)((ivW - cropW) * 0.5f)) - cropX,
                                                    floorf((float)((ivH - cropH) * 0.5f)) - cropY);
    }
}

- (UIImage *)buildMaskOverlayForSize:(CGSize)sz cropRect:(CGRect)cr {
    UIGraphicsBeginImageContextWithOptions(sz, NO, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        CGFloat rad = self.isWide ? 20.0f : 24.0f;
        UIBezierPath *outer = [UIBezierPath bezierPathWithRect:CGRectMake(0.0f, 0.0f, sz.width, sz.height)];
        UIBezierPath *hole = [UIBezierPath bezierPathWithRoundedRect:cr cornerRadius:rad];
        [outer appendPath:hole];
        outer.usesEvenOddFillRule = YES;
        [[UIColor colorWithWhite:0.0f alpha:0.64f] setFill];
        [outer fill];

        // Subtle 3x3 framing guide grid inside crop box
        [[UIColor colorWithWhite:1.0f alpha:0.22f] setStroke];
        CGContextSetLineWidth(ctx, 0.5f);
        for (int i = 1; i <= 2; i++) {
            CGFloat gx = cr.origin.x + cr.size.width * ((CGFloat)i / 3.0f);
            CGFloat gy = cr.origin.y + cr.size.height * ((CGFloat)i / 3.0f);
            CGContextMoveToPoint(ctx, gx, cr.origin.y + 4.0f);
            CGContextAddLineToPoint(ctx, gx, CGRectGetMaxY(cr) - 4.0f);
            CGContextMoveToPoint(ctx, cr.origin.x + 4.0f, gy);
            CGContextAddLineToPoint(ctx, CGRectGetMaxX(cr) - 4.0f, gy);
        }
        CGContextStrokePath(ctx);

        // Crisp white rounded frame border
        hole.lineWidth = 1.5f;
        [[UIColor colorWithWhite:1.0f alpha:0.92f] setStroke];
        [hole stroke];
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.imageView;
}

- (void)onCancelTapped {
    if (self.cancelBlock) self.cancelBlock();
}

- (void)onChooseTapped {
    if (!self.sourceImage) {
        if (self.cancelBlock) self.cancelBlock();
        return;
    }
    CGFloat z = MAX(0.1f, self.scrollView.zoomScale);
    CGFloat visX = (self.scrollView.contentOffset.x + self.cropRect.origin.x) / z;
    CGFloat visY = (self.scrollView.contentOffset.y + self.cropRect.origin.y) / z;
    CGFloat visW = self.cropRect.size.width / z;
    CGFloat visH = self.cropRect.size.height / z;

    // Crisp Retina @2x output matching exact widget geometry (584x276 for 4x2, 440x440 for 2x2)
    CGSize outSize = self.isWide ? CGSizeMake(584.0f, 276.0f) : CGSizeMake(440.0f, 440.0f);
    CGFloat sx = outSize.width / MAX(1.0f, visW);
    CGFloat sy = outSize.height / MAX(1.0f, visH);

    UIGraphicsBeginImageContextWithOptions(outSize, YES, 1.0f);
    [self.sourceImage drawInRect:CGRectMake(-visX * sx,
                                            -visY * sy,
                                            self.baseImageViewSize.width * sx,
                                            self.baseImageViewSize.height * sy)];
    UIImage *cropped = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    if (self.finishBlock) self.finishBlock(cropped ? cropped : self.sourceImage);
}

@end

// HW18PhotoCropController — Aspect-Ratio WYSIWYG Photo Cropper (2x2 & 4x2) for iOS 6
// Target: iOS 6.0+ (armv7) | ARC | Zero Obj-C literals | Zero iOS 7+ APIs

#import <UIKit/UIKit.h>

@interface HW18PhotoCropController : UIViewController <UIScrollViewDelegate>
- (id)initWithImage:(UIImage *)image
             isWide:(BOOL)isWide
           onCancel:(void (^)(void))cancelBlock
           onFinish:(void (^)(UIImage *croppedImage))finishBlock;
@end

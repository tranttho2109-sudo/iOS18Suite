// HomeWidgets18Prefs — Native iOS 6 Settings Manager (Add / Edit / Toggle / Delete / Photo Picker)
// Target: iOS 6.0+ (armv7) | ARC | Zero Obj-C literals | Zero iOS 7+ APIs

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <time.h>
#import "HW18PhotoCropController.h"

@interface PSViewController : UIViewController
@end

static NSString *const kHW18PrefsPath  = @"/var/mobile/Library/Preferences/com.solidglass.homewidgets18.plist";
static NSString *const kHW18PhotosDir  = @"/var/mobile/Library/Preferences/HomeWidgets18";
static NSString *const kHW18NotifyName = @"com.solidglass.homewidgets18/changed";

static void HW18NotifySpringBoard(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (CFStringRef)kHW18NotifyName,
                                         NULL,
                                         NULL,
                                         true);
}

static NSMutableDictionary *HW18LoadPrefsRoot(void) {
    NSDictionary *raw = [NSDictionary dictionaryWithContentsOfFile:kHW18PrefsPath];
    NSMutableDictionary *root = nil;
    if ([raw isKindOfClass:[NSDictionary class]]) {
        root = [raw mutableCopy];
    } else {
        root = [NSMutableDictionary dictionary];
        [root setObject:[NSNumber numberWithBool:YES] forKey:@"enabled"];
        [root setObject:[NSNumber numberWithBool:YES] forKey:@"showLabels"];
        NSMutableDictionary *defW = [NSMutableDictionary dictionary];
        [defW setObject:@"w_weather_default" forKey:@"id"];
        [defW setObject:@"weather" forKey:@"type"];
        [defW setObject:@"4x2" forKey:@"size"];
        [defW setObject:@"auto" forKey:@"theme"];
        [defW setObject:[NSNumber numberWithBool:YES] forKey:@"enabled"];
        [defW setObject:[NSNumber numberWithInteger:0] forKey:@"page"];
        [defW setObject:[NSNumber numberWithInteger:0] forKey:@"col"];
        [defW setObject:[NSNumber numberWithInteger:0] forKey:@"row"];
        [defW setObject:[NSNumber numberWithBool:YES] forKey:@"needsAutoPlace"];
        [root setObject:[NSMutableArray arrayWithObject:defW] forKey:@"widgets"];
    }

    NSArray *wArr = [root objectForKey:@"widgets"];
    NSMutableArray *mutWidgets = [NSMutableArray array];
    if ([wArr isKindOfClass:[NSArray class]]) {
        for (id item in wArr) {
            if ([item isKindOfClass:[NSDictionary class]]) {
                [mutWidgets addObject:[item mutableCopy]];
            }
        }
    }
    [root setObject:mutWidgets forKey:@"widgets"];
    return root;
}

static void HW18SavePrefsRoot(NSDictionary *root) {
    if (!root) return;
    [root writeToFile:kHW18PrefsPath atomically:YES];
    HW18NotifySpringBoard();
}

static NSString *HW18TypeDisplayName(NSString *type) {
    if ([type isEqualToString:@"weather"])  return @"Th\u1eddi ti\u1ebft";
    if ([type isEqualToString:@"photo"])    return @"\u1ea2nh";
    if ([type isEqualToString:@"calendar"]) return @"L\u1ecbch";
    if ([type isEqualToString:@"battery"])  return @"Pin";
    if ([type isEqualToString:@"music"])    return @"Nh\u1ea1c";
    return @"Widget";
}

static NSString *HW18SizeDisplayName(NSString *size) {
    return [size isEqualToString:@"2x2"] ? @"2\u00d72" : @"4\u00d72";
}

static UIImage *HW18ResizeImageMaxSide(UIImage *src, CGFloat maxSide) {
    if (!src) return nil;
    CGSize sz = src.size;
    if (sz.width <= 0.0f || sz.height <= 0.0f) return src;
    CGFloat scale = MIN(1.0f, maxSide / MAX(sz.width, sz.height));
    CGSize target = CGSizeMake(floorf((float)(sz.width * scale)), floorf((float)(sz.height * scale)));
    UIGraphicsBeginImageContextWithOptions(target, YES, 1.0f);
    [src drawInRect:CGRectMake(0.0f, 0.0f, target.width, target.height)];
    UIImage *outImg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return outImg ? outImg : src;
}

// ============================================================================
// Widget Editor Controller (Toggle / Type / Size / Theme / Page / Photo / Delete)
// ============================================================================
@interface HW18WidgetEditorController : UITableViewController <UIActionSheetDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, copy) NSString *widgetId;
@property (nonatomic, strong) NSMutableDictionary *prefsRoot;
@property (nonatomic, strong) NSMutableDictionary *widgetDict;
@property (nonatomic, copy) void (^onChanged)(void);
- (id)initWithWidgetId:(NSString *)wid onChanged:(void (^)(void))callback;
@end

@implementation HW18WidgetEditorController

- (id)initWithWidgetId:(NSString *)wid onChanged:(void (^)(void))callback {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.widgetId = wid;
        self.onChanged = callback;
        [self reloadModel];
    }
    return self;
}

- (void)reloadModel {
    self.prefsRoot = HW18LoadPrefsRoot();
    NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
    self.widgetDict = nil;
    for (NSMutableDictionary *w in widgets) {
        NSString *curId = [w objectForKey:@"id"];
        if (curId && [curId isEqualToString:self.widgetId]) {
            self.widgetDict = w;
            break;
        }
    }
    NSString *tp = [self.widgetDict objectForKey:@"type"];
    self.title = [NSString stringWithFormat:@"S\u1eeda %@", HW18TypeDisplayName(tp)];
}

- (void)commitChangesAndReload:(BOOL)reloadTable {
    if (!self.widgetDict) return;
    // Clamp col/row safely if size changed (e.g. 2x2 -> 4x2)
    NSString *sz = [self.widgetDict objectForKey:@"size"];
    NSInteger spanC = [sz isEqualToString:@"4x2"] ? 4 : 2;
    NSInteger col = [(NSNumber *)[self.widgetDict objectForKey:@"col"] integerValue];
    NSInteger row = [(NSNumber *)[self.widgetDict objectForKey:@"row"] integerValue];
    col = MAX(0, MIN(4 - spanC, col));
    row = MAX(0, MIN(2, row));
    [self.widgetDict setObject:[NSNumber numberWithInteger:col] forKey:@"col"];
    [self.widgetDict setObject:[NSNumber numberWithInteger:row] forKey:@"row"];

    HW18SavePrefsRoot(self.prefsRoot);
    if (self.onChanged) self.onChanged();
    if (reloadTable) [self.tableView reloadData];
}

- (BOOL)isPhotoType {
    NSString *tp = [self.widgetDict objectForKey:@"type"];
    return [tp isEqualToString:@"photo"];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self isPhotoType] ? 3 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 5;
    if ([self isPhotoType] && section == 1) return 1;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Thi\u1ebft l\u1eadp Widget";
    if ([self isPhotoType] && section == 1) return @"\u1ea2nh hi\u1ec3n th\u1ecb";
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"Thay \u0111\u1ed5i \u00e1p d\u1ee5ng ngay kh\u00f4ng c\u1ea7n Respring. Ngo\u00e0i m\u00e0n h\u00ecnh ch\u00ednh, nh\u1ea5n gi\u1eef v\u00e0o widget \u0111\u1ec3 k\u00e9o di chuy\u1ec3n.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        if (indexPath.row == 0) {
            cell.textLabel.text = @"Hi\u1ec3n th\u1ecb widget n\u00e0y";
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
            id enObj = [self.widgetDict objectForKey:@"enabled"];
            sw.on = (enObj && [enObj respondsToSelector:@selector(boolValue)]) ? [enObj boolValue] : YES;
            [sw addTarget:self action:@selector(onToggleWidgetEnabled:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else if (indexPath.row == 1) {
            cell.selectionStyle = UITableViewCellSelectionStyleBlue;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.textLabel.text = @"Lo\u1ea1i widget";
            cell.detailTextLabel.text = HW18TypeDisplayName([self.widgetDict objectForKey:@"type"]);
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"K\u00edch th\u01b0\u1edbc";
            NSArray *items = [NSArray arrayWithObjects:@"2\u00d72", @"4\u00d72", nil];
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:items];
            seg.segmentedControlStyle = UISegmentedControlStyleBar;
            seg.frame = CGRectMake(0.0f, 0.0f, 128.0f, 29.0f);
            NSString *sz = [self.widgetDict objectForKey:@"size"];
            seg.selectedSegmentIndex = [sz isEqualToString:@"2x2"] ? 0 : 1;
            [seg addTarget:self action:@selector(onSizeChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = seg;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"N\u1ec1n";
            NSArray *items = [NSArray arrayWithObjects:@"T\u1ef1 \u0111\u1ed9ng", @"T\u1ed1i", @"S\u00e1ng", @"K\u00ednh", nil];
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:items];
            seg.segmentedControlStyle = UISegmentedControlStyleBar;
            seg.frame = CGRectMake(0.0f, 0.0f, 204.0f, 29.0f);
            NSString *th = [self.widgetDict objectForKey:@"theme"];
            NSInteger idx = 0;
            if ([th isEqualToString:@"dark"]) idx = 1;
            else if ([th isEqualToString:@"light"]) idx = 2;
            else if ([th isEqualToString:@"glass"]) idx = 3;
            seg.selectedSegmentIndex = idx;
            [seg addTarget:self action:@selector(onThemeChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = seg;
        } else if (indexPath.row == 4) {
            cell.selectionStyle = UITableViewCellSelectionStyleBlue;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.textLabel.text = @"Trang hi\u1ec3n th\u1ecb";
            NSInteger pg = [(NSNumber *)[self.widgetDict objectForKey:@"page"] integerValue] + 1;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Trang %ld", (long)pg];
        }
        return cell;
    }

    if ([self isPhotoType] && indexPath.section == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        NSString *pp = [self.widgetDict objectForKey:@"photoPath"];
        UIImage *img = (pp.length > 0) ? [UIImage imageWithContentsOfFile:pp] : nil;
        cell.textLabel.text = img ? @"\u0110\u1ed5i \u1ea3nh t\u1eeb Th\u01b0 vi\u1ec7n..." : @"Ch\u1ecdn \u1ea3nh t\u1eeb Th\u01b0 vi\u1ec7n...";
        if (img) {
            cell.imageView.image = HW18ResizeImageMaxSide(img, 64.0f);
            cell.imageView.layer.cornerRadius = 6.0f;
            cell.imageView.clipsToBounds = YES;
        }
        return cell;
    }

    // Delete section
    UITableViewCell *delCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    delCell.textLabel.text = @"X\u00f3a Widget n\u00e0y";
    delCell.textLabel.textAlignment = NSTextAlignmentCenter;
    delCell.textLabel.textColor = [UIColor colorWithRed:0.88f green:0.14f blue:0.18f alpha:1.0f];
    return delCell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 1) {
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"Ch\u1ecdn lo\u1ea1i Widget"
                                                           delegate:self
                                                  cancelButtonTitle:@"H\u1ee7y"
                                             destructiveButtonTitle:nil
                                                  otherButtonTitles:@"Th\u1eddi ti\u1ebft", @"\u1ea2nh", @"L\u1ecbch", @"Pin", @"Nh\u1ea1c", nil];
        sheet.tag = 101;
        [sheet showInView:self.view];
        return;
    }
    if (indexPath.section == 0 && indexPath.row == 4) {
        NSArray *sbCounts = [self.prefsRoot objectForKey:@"springboardPageIconCounts"];
        NSInteger maxPg = [sbCounts isKindOfClass:[NSArray class]] ? (NSInteger)sbCounts.count : 3;
        NSArray *wArr = [self.prefsRoot objectForKey:@"widgets"];
        for (NSDictionary *wd in wArr) {
            NSInteger wp = [(NSNumber *)[wd objectForKey:@"page"] integerValue] + 1;
            if (wp > maxPg) maxPg = wp;
        }
        NSInteger offerPages = MAX(4, MIN(8, maxPg + 1));
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"Ch\u1ecdn trang hi\u1ec3n th\u1ecb"
                                                           delegate:self
                                                  cancelButtonTitle:nil
                                             destructiveButtonTitle:nil
                                                  otherButtonTitles:nil];
        for (NSInteger p = 1; p <= offerPages; p++) {
            NSString *lbl = (p == offerPages && p > maxPg)
                ? [NSString stringWithFormat:@"Trang %ld (Trang m\u1edbi)", (long)p]
                : [NSString stringWithFormat:@"Trang %ld", (long)p];
            [sheet addButtonWithTitle:lbl];
        }
        sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"H\u1ee7y"];
        sheet.tag = 103;
        [sheet showInView:self.view];
        return;
    }
    if ([self isPhotoType] && indexPath.section == 1) {
        if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) {
            UIImagePickerController *picker = [[UIImagePickerController alloc] init];
            picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
            picker.allowsEditing = NO;
            picker.delegate = self;
            [self presentViewController:picker animated:YES completion:nil];
        }
        return;
    }
    NSInteger delSection = [self isPhotoType] ? 2 : 1;
    if (indexPath.section == delSection) {
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"X\u00f3a Widget n\u00e0y kh\u1ecfi m\u00e0n h\u00ecnh ch\u00ednh?"
                                                           delegate:self
                                                  cancelButtonTitle:@"H\u1ee7y"
                                             destructiveButtonTitle:@"X\u00f3a Widget"
                                                  otherButtonTitles:nil];
        sheet.tag = 102;
        [sheet showInView:self.view];
    }
}

- (void)onToggleWidgetEnabled:(UISwitch *)sw {
    [self.widgetDict setObject:[NSNumber numberWithBool:sw.on] forKey:@"enabled"];
    [self commitChangesAndReload:NO];
}

- (void)onSizeChanged:(UISegmentedControl *)seg {
    NSString *sz = (seg.selectedSegmentIndex == 0) ? @"2x2" : @"4x2";
    [self.widgetDict setObject:sz forKey:@"size"];
    [self commitChangesAndReload:NO];
}

- (void)onThemeChanged:(UISegmentedControl *)seg {
    NSArray *vals = [NSArray arrayWithObjects:@"auto", @"dark", @"light", @"glass", nil];
    NSInteger idx = MAX(0, MIN(3, seg.selectedSegmentIndex));
    [self.widgetDict setObject:[vals objectAtIndex:(NSUInteger)idx] forKey:@"theme"];
    [self commitChangesAndReload:NO];
}

- (void)onPageChanged:(UISegmentedControl *)seg {
    [self.widgetDict setObject:[NSNumber numberWithInteger:seg.selectedSegmentIndex] forKey:@"page"];
    [self commitChangesAndReload:NO];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (actionSheet.tag == 101) {
        NSArray *types = [NSArray arrayWithObjects:@"weather", @"photo", @"calendar", @"battery", @"music", nil];
        if (buttonIndex >= 0 && buttonIndex < (NSInteger)types.count) {
            NSString *chosen = [types objectAtIndex:(NSUInteger)buttonIndex];
            [self.widgetDict setObject:chosen forKey:@"type"];
            self.title = [NSString stringWithFormat:@"S\u1eeda %@", HW18TypeDisplayName(chosen)];
            [self commitChangesAndReload:YES];
        }
    } else if (actionSheet.tag == 103) {
        if (buttonIndex >= 0 && buttonIndex != actionSheet.cancelButtonIndex) {
            [self.widgetDict setObject:[NSNumber numberWithInteger:buttonIndex] forKey:@"page"];
            [self.widgetDict removeObjectForKey:@"needsAutoPlace"];
            [self commitChangesAndReload:YES];
        }
    } else if (actionSheet.tag == 102) {
        if (buttonIndex == actionSheet.destructiveButtonIndex) {
            NSString *pp = [self.widgetDict objectForKey:@"photoPath"];
            if (pp.length > 0) {
                [[NSFileManager defaultManager] removeItemAtPath:pp error:nil];
            }
            NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
            [widgets removeObject:self.widgetDict];
            HW18SavePrefsRoot(self.prefsRoot);
            if (self.onChanged) self.onChanged();
            [self.navigationController popViewControllerAnimated:YES];
        }
    }
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *img = [info objectForKey:UIImagePickerControllerOriginalImage];
    if (!img) img = [info objectForKey:UIImagePickerControllerEditedImage];
    if (!img) {
        [picker dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    BOOL isWide = [[self.widgetDict objectForKey:@"size"] isEqualToString:@"4x2"];
    __weak HW18WidgetEditorController *weakSelf = self;
    [picker dismissViewControllerAnimated:NO completion:^{
        HW18WidgetEditorController *ss = weakSelf;
        if (!ss) return;
        HW18PhotoCropController *cropper = [[HW18PhotoCropController alloc] initWithImage:img isWide:isWide onCancel:^{
            HW18WidgetEditorController *s2 = weakSelf;
            if (s2) [s2 dismissViewControllerAnimated:YES completion:nil];
        } onFinish:^(UIImage *croppedImage) {
            HW18WidgetEditorController *s2 = weakSelf;
            if (!s2) return;
            if (croppedImage && s2.widgetDict) {
                [[NSFileManager defaultManager] createDirectoryAtPath:kHW18PhotosDir
                                          withIntermediateDirectories:YES
                                                           attributes:nil
                                                                error:nil];
                NSData *jpg = UIImageJPEGRepresentation(croppedImage, 0.88f);
                if (jpg) {
                    NSString *fname = [NSString stringWithFormat:@"photo_%@_%ld.jpg", s2.widgetId, (long)time(NULL)];
                    NSString *fullPath = [kHW18PhotosDir stringByAppendingPathComponent:fname];
                    NSString *oldPath = [s2.widgetDict objectForKey:@"photoPath"];
                    if (oldPath.length > 0) {
                        [[NSFileManager defaultManager] removeItemAtPath:oldPath error:nil];
                    }
                    if ([jpg writeToFile:fullPath atomically:YES]) {
                        [s2.widgetDict setObject:fullPath forKey:@"photoPath"];
                        [s2 commitChangesAndReload:YES];
                    }
                }
            }
            [s2 dismissViewControllerAnimated:YES completion:nil];
        }];
        [ss presentViewController:cropper animated:YES completion:nil];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

@end

// ============================================================================
// Main Settings Root Controller (PSViewController -> Native Grouped Table)
// ============================================================================
@interface HW18RootListController : PSViewController <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableDictionary *prefsRoot;
@end

@implementation HW18RootListController

- (void)ensureTableView {
    if (!self.tableView && self.view) {
        self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
        self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self.view addSubview:self.tableView];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"HomeWidgets18";
    [self ensureTableView];
    [self reloadPrefs];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self ensureTableView];
    [self reloadPrefs];
}

- (void)reloadPrefs {
    self.prefsRoot = HW18LoadPrefsRoot();
    [self.tableView reloadData];
}

- (NSMutableArray *)widgetsArray {
    return [self.prefsRoot objectForKey:@"widgets"];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (section == 1) return (NSInteger)[self widgetsArray].count + 1;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"C\u00e0i \u0111\u1eb7t chung";
    if (section == 1) return @"Danh s\u00e1ch Widget";
    return @"Kh\u00f4i ph\u1ee5c";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return @"Ch\u1ea1m v\u00e0o t\u1eebng Widget \u0111\u1ec3 b\u1eadt/t\u1eaft, \u0111\u1ed5i lo\u1ea1i, ch\u1ecdn \u1ea3nh ho\u1eb7c x\u00f3a. Vu\u1ed1t sang tr\u00e1i \u0111\u1ec3 x\u00f3a nhanh.\nNgo\u00e0i m\u00e0n h\u00ecnh ch\u00ednh: nh\u1ea5n gi\u1eef v\u00e0o Widget r\u1ed3i k\u00e9o \u0111\u1ec3 di chuy\u1ec3n (k\u00e9o s\u00e1t m\u00e9p \u0111\u1ec3 sang trang kh\u00e1c).";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"B\u1eadt HomeWidgets18";
            id enObj = [self.prefsRoot objectForKey:@"enabled"];
            sw.on = (enObj && [enObj respondsToSelector:@selector(boolValue)]) ? [enObj boolValue] : YES;
            [sw addTarget:self action:@selector(onMasterToggle:) forControlEvents:UIControlEventValueChanged];
        } else {
            cell.textLabel.text = @"Hi\u1ec7n t\u00ean d\u01b0\u1edbi Widget";
            id lbObj = [self.prefsRoot objectForKey:@"showLabels"];
            sw.on = (lbObj && [lbObj respondsToSelector:@selector(boolValue)]) ? [lbObj boolValue] : YES;
            [sw addTarget:self action:@selector(onLabelsToggle:) forControlEvents:UIControlEventValueChanged];
        }
        cell.accessoryView = sw;
        return cell;
    }

    if (indexPath.section == 1) {
        NSMutableArray *widgets = [self widgetsArray];
        if (indexPath.row < (NSInteger)widgets.count) {
            NSDictionary *w = [widgets objectAtIndex:(NSUInteger)indexPath.row];
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            NSString *tp = [w objectForKey:@"type"];
            NSString *sz = [w objectForKey:@"size"];
            NSInteger pg = [(NSNumber *)[w objectForKey:@"page"] integerValue] + 1;
            id enObj = [w objectForKey:@"enabled"];
            BOOL isOn = (enObj && [enObj respondsToSelector:@selector(boolValue)]) ? [enObj boolValue] : YES;
            cell.textLabel.text = [NSString stringWithFormat:@"%@ (%@)", HW18TypeDisplayName(tp), HW18SizeDisplayName(sz)];
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Trang %ld \u00b7 %@", (long)pg, isOn ? @"B\u1eadt" : @"T\u1eaft"];
            cell.textLabel.textColor = isOn ? [UIColor blackColor] : [UIColor grayColor];
            return cell;
        } else {
            UITableViewCell *addCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            addCell.textLabel.text = @"+ Th\u00eam Widget m\u1edbi";
            addCell.textLabel.textAlignment = NSTextAlignmentCenter;
            addCell.textLabel.textColor = [UIColor colorWithRed:0.08f green:0.44f blue:0.88f alpha:1.0f];
            return addCell;
        }
    }

    UITableViewCell *rstCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    rstCell.textLabel.text = @"\u0110\u1eb7t l\u1ea1i m\u1eb7c \u0111\u1ecbnh";
    rstCell.textLabel.textAlignment = NSTextAlignmentCenter;
    rstCell.textLabel.textColor = [UIColor colorWithRed:0.88f green:0.14f blue:0.18f alpha:1.0f];
    return rstCell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.section == 1 && indexPath.row < (NSInteger)[self widgetsArray].count);
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.section == 1) {
        NSMutableArray *widgets = [self widgetsArray];
        if (indexPath.row >= 0 && indexPath.row < (NSInteger)widgets.count) {
            NSDictionary *w = [widgets objectAtIndex:(NSUInteger)indexPath.row];
            NSString *pp = [w objectForKey:@"photoPath"];
            if (pp.length > 0) [[NSFileManager defaultManager] removeItemAtPath:pp error:nil];
            [widgets removeObjectAtIndex:(NSUInteger)indexPath.row];
            HW18SavePrefsRoot(self.prefsRoot);
            [tableView deleteRowsAtIndexPaths:[NSArray arrayWithObject:indexPath] withRowAnimation:UITableViewRowAnimationFade];
        }
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        NSMutableArray *widgets = [self widgetsArray];
        if (indexPath.row < (NSInteger)widgets.count) {
            NSDictionary *w = [widgets objectAtIndex:(NSUInteger)indexPath.row];
            NSString *wid = [w objectForKey:@"id"];
            __weak HW18RootListController *weakSelf = self;
            HW18WidgetEditorController *ed = [[HW18WidgetEditorController alloc] initWithWidgetId:wid onChanged:^{
                [weakSelf reloadPrefs];
            }];
            [self.navigationController pushViewController:ed animated:YES];
        } else {
            UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"Ch\u1ecdn lo\u1ea1i Widget mu\u1ed1n th\u00eam"
                                                               delegate:self
                                                      cancelButtonTitle:@"H\u1ee7y"
                                                 destructiveButtonTitle:nil
                                                      otherButtonTitles:@"Th\u1eddi ti\u1ebft (4\u00d72)", @"\u1ea2nh (2\u00d72)", @"L\u1ecbch (2\u00d72)", @"Pin (2\u00d72)", @"Nh\u1ea1c (4\u00d72)", nil];
            sheet.tag = 201;
            [sheet showInView:self.view];
        }
    } else if (indexPath.section == 2) {
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"\u0110\u1eb7t l\u1ea1i v\u1ec1 1 Widget Th\u1eddi ti\u1ebft 4\u00d72 m\u1eb7c \u0111\u1ecbnh?"
                                                           delegate:self
                                                  cancelButtonTitle:@"H\u1ee7y"
                                             destructiveButtonTitle:@"\u0110\u1eb7t l\u1ea1i"
                                                  otherButtonTitles:nil];
        sheet.tag = 202;
        [sheet showInView:self.view];
    }
}

- (void)onMasterToggle:(UISwitch *)sw {
    [self.prefsRoot setObject:[NSNumber numberWithBool:sw.on] forKey:@"enabled"];
    HW18SavePrefsRoot(self.prefsRoot);
}

- (void)onLabelsToggle:(UISwitch *)sw {
    [self.prefsRoot setObject:[NSNumber numberWithBool:sw.on] forKey:@"showLabels"];
    HW18SavePrefsRoot(self.prefsRoot);
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (actionSheet.tag == 201) {
        NSArray *types = [NSArray arrayWithObjects:@"weather", @"photo", @"calendar", @"battery", @"music", nil];
        NSArray *defSizes = [NSArray arrayWithObjects:@"4x2", @"2x2", @"2x2", @"2x2", @"4x2", nil];
        if (buttonIndex >= 0 && buttonIndex < (NSInteger)types.count) {
            NSString *tp = [types objectAtIndex:(NSUInteger)buttonIndex];
            NSString *sz = [defSizes objectAtIndex:(NSUInteger)buttonIndex];
            NSString *wid = [NSString stringWithFormat:@"w_%@_%ld", tp, (long)time(NULL)];

            // Place new widget on the LAST page if there is space (accounting for app icons + existing widgets);
            // otherwise create a brand-new page!
            NSMutableArray *widgets = [self widgetsArray];
            NSArray *sbCounts = [self.prefsRoot objectForKey:@"springboardPageIconCounts"];
            NSInteger nativePages = ([sbCounts isKindOfClass:[NSArray class]] && sbCounts.count > 0) ? (NSInteger)sbCounts.count : 0;

            NSInteger lastPage = MAX(0, nativePages - 1);
            for (NSDictionary *ex in widgets) {
                id enObj = [ex objectForKey:@"enabled"];
                if (enObj && [enObj respondsToSelector:@selector(boolValue)] && ![enObj boolValue]) continue;
                NSInteger ep = [(NSNumber *)[ex objectForKey:@"page"] integerValue];
                if (ep > lastPage) lastPage = ep;
            }

            NSInteger spanC = [sz isEqualToString:@"4x2"] ? 4 : 2;
            NSInteger needCells = spanC * 2;
            NSInteger appIconsOnLast = (lastPage >= 0 && lastPage < nativePages)
                ? [(NSNumber *)[sbCounts objectAtIndex:(NSUInteger)lastPage] integerValue]
                : 0;

            BOOL occ[4][4];
            for (int r = 0; r < 4; r++) for (int c = 0; c < 4; c++) occ[r][c] = NO;
            NSInteger occWidgetCells = 0;
            for (NSDictionary *ex in widgets) {
                id enObj = [ex objectForKey:@"enabled"];
                if (enObj && [enObj respondsToSelector:@selector(boolValue)] && ![enObj boolValue]) continue;
                if ([(NSNumber *)[ex objectForKey:@"page"] integerValue] != lastPage) continue;
                NSInteger esc = [[ex objectForKey:@"size"] isEqualToString:@"4x2"] ? 4 : 2;
                NSInteger ec = [(NSNumber *)[ex objectForKey:@"col"] integerValue];
                NSInteger er = [(NSNumber *)[ex objectForKey:@"row"] integerValue];
                for (NSInteger r = er; r < er + 2 && r < 4; r++) {
                    for (NSInteger c = ec; c < ec + esc && c < 4; c++) {
                        if (r >= 0 && c >= 0 && !occ[r][c]) {
                            occ[r][c] = YES;
                            occWidgetCells++;
                        }
                    }
                }
            }

            NSInteger chosenPage = lastPage;
            NSInteger chosenCol = 0;
            NSInteger chosenRow = 0;
            BOOL placed = NO;

            if (nativePages > 0 && (appIconsOnLast + occWidgetCells + needCells <= 16)) {
                NSInteger appRows = (appIconsOnLast + 3) / 4;
                NSInteger prefRowOrder[3] = { 0, 2, 1 };
                if (appRows >= 1 && appRows <= 2) {
                    prefRowOrder[0] = 2; prefRowOrder[1] = 0; prefRowOrder[2] = 1;
                }
                for (int ri = 0; ri < 3 && !placed; ri++) {
                    NSInteger r = prefRowOrder[ri];
                    for (NSInteger c = 0; c <= 4 - spanC && !placed; c += 2) {
                        BOOL ok = YES;
                        for (NSInteger rr = r; rr < r + 2; rr++) {
                            for (NSInteger cc = c; cc < c + spanC; cc++) {
                                if (occ[rr][cc]) ok = NO;
                            }
                        }
                        if (ok) {
                            chosenPage = lastPage;
                            chosenCol = c;
                            chosenRow = r;
                            placed = YES;
                        }
                    }
                }
            }

            if (!placed && nativePages > 0) {
                // Not enough space on last page -> create a brand-new page!
                chosenPage = lastPage + 1;
                chosenCol = 0;
                chosenRow = 0;
            }

            NSMutableDictionary *nw = [NSMutableDictionary dictionary];
            [nw setObject:wid forKey:@"id"];
            [nw setObject:tp forKey:@"type"];
            [nw setObject:sz forKey:@"size"];
            [nw setObject:@"auto" forKey:@"theme"];
            [nw setObject:[NSNumber numberWithBool:YES] forKey:@"enabled"];
            [nw setObject:[NSNumber numberWithInteger:chosenPage] forKey:@"page"];
            [nw setObject:[NSNumber numberWithInteger:chosenCol] forKey:@"col"];
            [nw setObject:[NSNumber numberWithInteger:chosenRow] forKey:@"row"];
            if (nativePages == 0) {
                [nw setObject:[NSNumber numberWithBool:YES] forKey:@"needsAutoPlace"];
            }

            [widgets addObject:nw];
            HW18SavePrefsRoot(self.prefsRoot);
            [self.tableView reloadData];

            __weak HW18RootListController *weakSelf = self;
            HW18WidgetEditorController *ed = [[HW18WidgetEditorController alloc] initWithWidgetId:wid onChanged:^{
                [weakSelf reloadPrefs];
            }];
            [self.navigationController pushViewController:ed animated:YES];
        }
    } else if (actionSheet.tag == 202) {
        if (buttonIndex == actionSheet.destructiveButtonIndex) {
            [[NSFileManager defaultManager] removeItemAtPath:kHW18PrefsPath error:nil];
            [self reloadPrefs];
            HW18SavePrefsRoot(self.prefsRoot);
        }
    }
}

@end

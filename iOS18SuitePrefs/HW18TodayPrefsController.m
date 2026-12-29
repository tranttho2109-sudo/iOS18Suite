// HW18TodayPrefsController — Native iOS 6 Settings Manager for iOS 18 Today View
// Target: iOS 6.0+ (armv7) | ARC | Zero Obj-C literals | Zero iOS 7+ APIs

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <time.h>
#import "HW18PhotoCropController.h"

@interface PSViewController : UIViewController
@end

static NSString *const kHW18TodayPrefsPath  = @"/var/mobile/Library/Preferences/com.solidglass.todayview18.plist";
static NSString *const kHW18TodayPhotosDir  = @"/var/mobile/Library/Preferences/HomeWidgets18";
static NSString *const kHW18TodayNotifyName = @"com.solidglass.todayview18/changed";

static void HW18TodayNotifySpringBoard(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (CFStringRef)kHW18TodayNotifyName,
                                         NULL,
                                         NULL,
                                         true);
}

static NSMutableDictionary *HW18TodayLoadPrefsRoot(void) {
    NSDictionary *raw = [NSDictionary dictionaryWithContentsOfFile:kHW18TodayPrefsPath];
    NSMutableDictionary *root = nil;
    if ([raw isKindOfClass:[NSDictionary class]]) {
        root = [raw mutableCopy];
    } else {
        root = [NSMutableDictionary dictionary];
        [root setObject:[NSNumber numberWithBool:YES] forKey:@"enabled"];

        NSMutableDictionary *d1 = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            @"tv_weather", @"id", @"weather", @"type", @"4x2", @"size", @"auto", @"theme",
            [NSNumber numberWithBool:YES], @"enabled", nil];
        NSMutableDictionary *d2 = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            @"tv_battery", @"id", @"battery", @"type", @"2x2", @"size", @"dark", @"theme",
            [NSNumber numberWithBool:YES], @"enabled", nil];
        NSMutableDictionary *d3 = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            @"tv_calendar", @"id", @"calendar", @"type", @"2x2", @"size", @"light", @"theme",
            [NSNumber numberWithBool:YES], @"enabled", nil];
        NSMutableDictionary *d4 = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            @"tv_music", @"id", @"music", @"type", @"4x2", @"size", @"dark", @"theme",
            [NSNumber numberWithBool:YES], @"enabled", nil];
        [root setObject:[NSMutableArray arrayWithObjects:d1, d2, d3, d4, nil] forKey:@"widgets"];
    }

    NSArray *arr = [root objectForKey:@"widgets"];
    NSMutableArray *mut = [NSMutableArray array];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (id item in arr) {
            if ([item isKindOfClass:[NSDictionary class]]) {
                [mut addObject:[item mutableCopy]];
            }
        }
    }
    [root setObject:mut forKey:@"widgets"];
    return root;
}

static void HW18TodaySavePrefsRoot(NSDictionary *root) {
    if (!root) return;
    [root writeToFile:kHW18TodayPrefsPath atomically:YES];
    HW18TodayNotifySpringBoard();
}

static NSString *HW18TodayTypeName(NSString *type) {
    if ([type isEqualToString:@"weather"])  return @"Weather";
    if ([type isEqualToString:@"photo"])    return @"Photo";
    if ([type isEqualToString:@"calendar"]) return @"Calendar";
    if ([type isEqualToString:@"battery"])  return @"Battery";
    if ([type isEqualToString:@"music"])    return @"Music";
    return @"Widget";
}

static NSString *HW18TodayThemeName(NSString *theme) {
    if ([theme isEqualToString:@"light"]) return @"Light";
    if ([theme isEqualToString:@"dark"])  return @"Dark";
    if ([theme isEqualToString:@"glass"]) return @"Glass";
    return @"Auto";
}

static UIImage *HW18TodayResizeImage(UIImage *src, CGFloat maxSide) {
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
// Today View Widget Editor (Toggle / Type / Size / Theme / Move Up-Down / Photo / Delete)
// ============================================================================
@interface HW18TodayWidgetEditorController : UITableViewController <UIActionSheetDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, copy) NSString *widgetId;
@property (nonatomic, strong) NSMutableDictionary *prefsRoot;
@property (nonatomic, strong) NSMutableDictionary *widgetDict;
@property (nonatomic, assign) NSInteger widgetIndex;
@property (nonatomic, copy) void (^onChanged)(void);
- (id)initWithWidgetId:(NSString *)wid onChanged:(void (^)(void))cb;
@end

@implementation HW18TodayWidgetEditorController

- (id)initWithWidgetId:(NSString *)wid onChanged:(void (^)(void))cb {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.widgetId = wid;
        self.onChanged = cb;
        [self reloadModel];
    }
    return self;
}

- (void)reloadModel {
    self.prefsRoot = HW18TodayLoadPrefsRoot();
    NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
    self.widgetDict = nil;
    self.widgetIndex = -1;
    for (NSUInteger i = 0; i < widgets.count; i++) {
        NSMutableDictionary *w = [widgets objectAtIndex:i];
        if ([[w objectForKey:@"id"] isEqualToString:self.widgetId]) {
            self.widgetDict = w;
            self.widgetIndex = (NSInteger)i;
            break;
        }
    }
    NSString *tp = [self.widgetDict objectForKey:@"type"];
    self.title = [NSString stringWithFormat:@"Edit %@", HW18TodayTypeName(tp)];
}

- (void)commitAndReload:(BOOL)reloadTable {
    HW18TodaySavePrefsRoot(self.prefsRoot);
    if (self.onChanged) self.onChanged();
    if (reloadTable) {
        [self reloadModel];
        [self.tableView reloadData];
    }
}

- (BOOL)isPhotoType {
    return [[self.widgetDict objectForKey:@"type"] isEqualToString:@"photo"];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self isPhotoType] ? 4 : 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 4; // Toggle, Type, Size, Theme
    if (section == 1) return 2; // Move Up, Move Down
    if ([self isPhotoType] && section == 2) return 1; // Pick Photo
    return 1; // Delete
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Widget Settings";
    if (section == 1) return @"Order";
    if ([self isPhotoType] && section == 2) return @"Photo";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && indexPath.row == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Show Widget";
        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
        id en = [self.widgetDict objectForKey:@"enabled"];
        sw.on = (en && [en respondsToSelector:@selector(boolValue)]) ? [en boolValue] : YES;
        [sw addTarget:self action:@selector(onToggleWidget:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    }

    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        if (indexPath.row == 1) {
            cell.textLabel.text = @"Widget Type";
            cell.detailTextLabel.text = HW18TodayTypeName([self.widgetDict objectForKey:@"type"]);
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"Size";
            NSString *sz = [self.widgetDict objectForKey:@"size"];
            BOOL solo = [[self.widgetDict objectForKey:@"soloRow"] boolValue];
            if ([sz isEqualToString:@"2x2"]) {
                cell.detailTextLabel.text = solo ? @"2\u00d72 (Solo Row)" : @"2\u00d72 (Paired)";
            } else {
                cell.detailTextLabel.text = @"4\u00d72 (Full Width)";
            }
        } else {
            cell.textLabel.text = @"Theme";
            cell.detailTextLabel.text = HW18TodayThemeName([self.widgetDict objectForKey:@"theme"]);
        }
        return cell;
    }

    if (indexPath.section == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"\u2191  Move Up";
            cell.textLabel.textColor = (self.widgetIndex > 0) ? [UIColor colorWithRed:0.0f green:0.45f blue:0.95f alpha:1.0f] : [UIColor grayColor];
        } else {
            cell.textLabel.text = @"\u2193  Move Down";
            cell.textLabel.textColor = (self.widgetIndex >= 0 && self.widgetIndex < (NSInteger)widgets.count - 1) ? [UIColor colorWithRed:0.0f green:0.45f blue:0.95f alpha:1.0f] : [UIColor grayColor];
        }
        return cell;
    }

    if ([self isPhotoType] && indexPath.section == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        NSString *p = [self.widgetDict objectForKey:@"photoPath"];
        UIImage *img = (p.length > 0) ? [UIImage imageWithContentsOfFile:p] : nil;
        cell.textLabel.text = img ? @"Change Photo..." : @"Choose Photo...";
        if (img) {
            cell.imageView.image = HW18TodayResizeImage(img, 64.0f);
            cell.imageView.layer.cornerRadius = 6.0f;
            cell.imageView.clipsToBounds = YES;
        }
        return cell;
    }

    UITableViewCell *delCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    delCell.textLabel.textAlignment = NSTextAlignmentCenter;
    delCell.textLabel.textColor = [UIColor colorWithRed:0.86f green:0.16f blue:0.16f alpha:1.0f];
    delCell.textLabel.font = [UIFont boldSystemFontOfSize:16.0f];
    delCell.textLabel.text = @"Delete Widget";
    return delCell;
}

- (void)onToggleWidget:(UISwitch *)sw {
    if (!self.widgetDict) return;
    [self.widgetDict setObject:[NSNumber numberWithBool:sw.on] forKey:@"enabled"];
    [self commitAndReload:NO];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.widgetDict) return;

    if (indexPath.section == 0 && indexPath.row == 1) {
        UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"Select Widget Type"
                                                        delegate:self
                                               cancelButtonTitle:@"Cancel"
                                          destructiveButtonTitle:nil
                                               otherButtonTitles:@"Weather", @"Battery", @"Calendar", @"Music", @"Photo", nil];
        as.tag = 101;
        [as showInView:self.view];
    } else if (indexPath.section == 0 && indexPath.row == 2) {
        UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"Select Size"
                                                        delegate:self
                                               cancelButtonTitle:@"Cancel"
                                          destructiveButtonTitle:nil
                                               otherButtonTitles:@"2\u00d72 (Paired)",
                                                                 @"2\u00d72 (Solo Row)",
                                                                 @"4\u00d72 (Full Width)", nil];
        as.tag = 102;
        [as showInView:self.view];
    } else if (indexPath.section == 0 && indexPath.row == 3) {
        UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"Select Theme"
                                                        delegate:self
                                               cancelButtonTitle:@"Cancel"
                                          destructiveButtonTitle:nil
                                               otherButtonTitles:@"Auto", @"Light", @"Dark", @"Glass", nil];
        as.tag = 103;
        [as showInView:self.view];
    } else if (indexPath.section == 1) {
        NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
        if (indexPath.row == 0 && self.widgetIndex > 0) {
            [widgets exchangeObjectAtIndex:(NSUInteger)self.widgetIndex withObjectAtIndex:(NSUInteger)(self.widgetIndex - 1)];
            [self commitAndReload:YES];
        } else if (indexPath.row == 1 && self.widgetIndex >= 0 && self.widgetIndex < (NSInteger)widgets.count - 1) {
            [widgets exchangeObjectAtIndex:(NSUInteger)self.widgetIndex withObjectAtIndex:(NSUInteger)(self.widgetIndex + 1)];
            [self commitAndReload:YES];
        }
    } else if ([self isPhotoType] && indexPath.section == 2) {
        if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) {
            UIImagePickerController *picker = [[UIImagePickerController alloc] init];
            picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
            picker.delegate = self;
            picker.allowsEditing = NO;
            [self presentViewController:picker animated:YES completion:nil];
        }
    } else {
        NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
        if (self.widgetIndex >= 0 && (NSUInteger)self.widgetIndex < widgets.count) {
            NSString *oldPath = [self.widgetDict objectForKey:@"photoPath"];
            if (oldPath.length > 0) {
                [[NSFileManager defaultManager] removeItemAtPath:oldPath error:nil];
            }
            [widgets removeObjectAtIndex:(NSUInteger)self.widgetIndex];
            HW18TodaySavePrefsRoot(self.prefsRoot);
            if (self.onChanged) self.onChanged();
            [self.navigationController popViewControllerAnimated:YES];
        }
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (actionSheet.tag == 101) {
        NSArray *types = [NSArray arrayWithObjects:@"weather", @"battery", @"calendar", @"music", @"photo", nil];
        if (buttonIndex >= 0 && (NSUInteger)buttonIndex < types.count) {
            [self.widgetDict setObject:[types objectAtIndex:(NSUInteger)buttonIndex] forKey:@"type"];
            [self commitAndReload:YES];
        }
    } else if (actionSheet.tag == 102) {
        if (buttonIndex == 0) {
            [self.widgetDict setObject:@"2x2" forKey:@"size"];
            [self.widgetDict setObject:[NSNumber numberWithBool:NO] forKey:@"soloRow"];
        } else if (buttonIndex == 1) {
            [self.widgetDict setObject:@"2x2" forKey:@"size"];
            [self.widgetDict setObject:[NSNumber numberWithBool:YES] forKey:@"soloRow"];
        } else if (buttonIndex == 2) {
            [self.widgetDict setObject:@"4x2" forKey:@"size"];
            [self.widgetDict setObject:[NSNumber numberWithBool:NO] forKey:@"soloRow"];
        }
        [self commitAndReload:YES];
    } else if (actionSheet.tag == 103) {
        NSArray *themes = [NSArray arrayWithObjects:@"auto", @"light", @"dark", @"glass", nil];
        if (buttonIndex >= 0 && (NSUInteger)buttonIndex < themes.count) {
            [self.widgetDict setObject:[themes objectAtIndex:(NSUInteger)buttonIndex] forKey:@"theme"];
            [self commitAndReload:YES];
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
    __weak HW18TodayWidgetEditorController *weakSelf = self;
    [picker dismissViewControllerAnimated:NO completion:^{
        HW18TodayWidgetEditorController *ss = weakSelf;
        if (!ss) return;
        HW18PhotoCropController *cropper = [[HW18PhotoCropController alloc] initWithImage:img isWide:isWide onCancel:^{
            HW18TodayWidgetEditorController *s2 = weakSelf;
            if (s2) [s2 dismissViewControllerAnimated:YES completion:nil];
        } onFinish:^(UIImage *croppedImage) {
            HW18TodayWidgetEditorController *s2 = weakSelf;
            if (!s2) return;
            if (croppedImage && s2.widgetDict) {
                NSData *jpg = UIImageJPEGRepresentation(croppedImage, 0.88f);
                if (jpg && jpg.length > 0) {
                    [[NSFileManager defaultManager] createDirectoryAtPath:kHW18TodayPhotosDir withIntermediateDirectories:YES attributes:nil error:nil];
                    NSString *filePath = [NSString stringWithFormat:@"%@/tv_%@_%ld.jpg", kHW18TodayPhotosDir, s2.widgetId, (long)time(NULL)];
                    NSString *oldPath = [s2.widgetDict objectForKey:@"photoPath"];
                    if (oldPath.length > 0) {
                        [[NSFileManager defaultManager] removeItemAtPath:oldPath error:nil];
                    }
                    if ([jpg writeToFile:filePath atomically:YES]) {
                        [s2.widgetDict setObject:filePath forKey:@"photoPath"];
                        [s2 commitAndReload:YES];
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
// Root Today View Settings Controller (Opened from iOS18Suite -> Today View)
// ============================================================================
@interface HW18TodayViewPrefsController : PSViewController <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableDictionary *prefsRoot;
@end

@implementation HW18TodayViewPrefsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Today View";
    self.prefsRoot = HW18TodayLoadPrefsRoot();

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.prefsRoot = HW18TodayLoadPrefsRoot();
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    NSArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
    return (NSInteger)widgets.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Today View";
    return @"Widgets";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && indexPath.row == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Enable Today View";
        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
        id en = [self.prefsRoot objectForKey:@"enabled"];
        sw.on = (en && [en respondsToSelector:@selector(boolValue)]) ? [en boolValue] : YES;
        [sw addTarget:self action:@selector(onToggleTodayEnabled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    }

    if (indexPath.section == 0 && indexPath.row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.textLabel.textColor = [UIColor colorWithRed:0.0f green:0.45f blue:0.95f alpha:1.0f];
        cell.textLabel.font = [UIFont boldSystemFontOfSize:15.5f];
        cell.textLabel.text = @"+ Add Widget";
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TVRow"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"TVRow"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    NSArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
    NSDictionary *w = [widgets objectAtIndex:(NSUInteger)indexPath.row];
    NSString *tp = [w objectForKey:@"type"];
    NSString *sz = [w objectForKey:@"size"];
    NSString *th = [w objectForKey:@"theme"];
    BOOL en = [[w objectForKey:@"enabled"] boolValue];
    BOOL solo = [[w objectForKey:@"soloRow"] boolValue];
    NSString *szLabel = [sz isEqualToString:@"2x2"]
        ? (solo ? @"2\u00d72 (Solo)" : @"2\u00d72")
        : @"4\u00d72";

    cell.textLabel.text = [NSString stringWithFormat:@"%ld. %@", (long)(indexPath.row + 1), HW18TodayTypeName(tp)];
    cell.textLabel.textColor = en ? [UIColor blackColor] : [UIColor grayColor];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ \u00b7 %@ \u00b7 %@",
                                 szLabel,
                                 HW18TodayThemeName(th),
                                 en ? @"On" : @"Off"];
    return cell;
}

- (void)onToggleTodayEnabled:(UISwitch *)sw {
    [self.prefsRoot setObject:[NSNumber numberWithBool:sw.on] forKey:@"enabled"];
    HW18TodaySavePrefsRoot(self.prefsRoot);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 1) {
        UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"Add Widget"
                                                        delegate:self
                                               cancelButtonTitle:@"Cancel"
                                          destructiveButtonTitle:nil
                                               otherButtonTitles:@"Weather (4\u00d72)",
                                                                 @"Battery (2\u00d72)",
                                                                 @"Calendar (2\u00d72)",
                                                                 @"Music (4\u00d72)",
                                                                 @"Photo (2\u00d72)",
                                                                 nil];
        [as showInView:self.view];
    } else if (indexPath.section == 1) {
        NSArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
        if ((NSUInteger)indexPath.row >= widgets.count) return;
        NSDictionary *w = [widgets objectAtIndex:(NSUInteger)indexPath.row];
        NSString *wid = [w objectForKey:@"id"];
        __weak HW18TodayViewPrefsController *weakSelf = self;
        HW18TodayWidgetEditorController *ed = [[HW18TodayWidgetEditorController alloc] initWithWidgetId:wid onChanged:^{
            HW18TodayViewPrefsController *ss = weakSelf;
            if (!ss) return;
            ss.prefsRoot = HW18TodayLoadPrefsRoot();
            [ss.tableView reloadData];
        }];
        [self.navigationController pushViewController:ed animated:YES];
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    NSArray *types = [NSArray arrayWithObjects:@"weather", @"battery", @"calendar", @"music", @"photo", nil];
    NSArray *sizes = [NSArray arrayWithObjects:@"4x2", @"2x2", @"2x2", @"4x2", @"2x2", nil];
    NSArray *themes = [NSArray arrayWithObjects:@"auto", @"dark", @"light", @"dark", @"auto", nil];
    if (buttonIndex < 0 || (NSUInteger)buttonIndex >= types.count) return;

    NSString *tp = [types objectAtIndex:(NSUInteger)buttonIndex];
    NSString *sz = [sizes objectAtIndex:(NSUInteger)buttonIndex];
    NSString *th = [themes objectAtIndex:(NSUInteger)buttonIndex];
    NSString *wid = [NSString stringWithFormat:@"tv_%@_%ld", tp, (long)time(NULL)];

    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        wid, @"id",
        tp, @"type",
        sz, @"size",
        th, @"theme",
        [NSNumber numberWithBool:YES], @"enabled",
        nil];
    NSMutableArray *widgets = [self.prefsRoot objectForKey:@"widgets"];
    [widgets addObject:entry];
    HW18TodaySavePrefsRoot(self.prefsRoot);
    [self.tableView reloadData];
}

@end

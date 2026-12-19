#import "RootViewController.h"
#import "GFLog.h"
#import "GFNAuth.h"
#import "GFNCatalog.h"
#import "GFNSessionClient.h"
#import "GFNZones.h"
#import "ZonePickerViewController.h"
#import <CoreImage/CoreImage.h>

@interface RootViewController ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *loginButton;
@property (nonatomic, strong) UIButton *openButton;
@property (nonatomic, strong) UIButton *logoutButton;
@property (nonatomic, strong) UIButton *catalogButton;
@property (nonatomic, strong) UIButton *stopButton;
@property (nonatomic, strong) UIButton *libraryButton;
@property (nonatomic, strong) UIButton *zoneButton;
@property (nonatomic, strong) UIImageView *qrView;
@property (nonatomic, strong) UILabel *codeLabel;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSArray<NSDictionary *> *allGames;
@property (nonatomic, copy) NSArray<NSDictionary *> *shownGames;
@property (nonatomic, copy) NSString *verificationURL;
@end

@implementation RootViewController

- (UIButton *)makeButton:(NSString *)title action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    b.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1];
    b.layer.cornerRadius = 8;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = @"GFN12";
    self.titleLabel.textColor = [UIColor colorWithRed:0.46 green:0.73 blue:0.0 alpha:1];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:30];
    [self.view addSubview:self.titleLabel];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.textColor = [UIColor lightGrayColor];
    self.statusLabel.font = [UIFont systemFontOfSize:14];
    self.statusLabel.numberOfLines = 3;
    [self.view addSubview:self.statusLabel];

    self.loginButton = [self makeButton:@"Dang nhap" action:@selector(loginTapped)];
    self.openButton = [self makeButton:@"Mo trang xac nhan" action:@selector(openTapped)];
    self.logoutButton = [self makeButton:@"Dang xuat" action:@selector(logoutTapped)];
    self.catalogButton = [self makeButton:@"Danh sach cong khai" action:@selector(catalogTapped)];
    self.stopButton = [self makeButton:@"Dung phien choi" action:@selector(stopTapped)];
    self.libraryButton = [self makeButton:@"Thu vien cua toi" action:@selector(libraryTapped)];
    self.zoneButton = [self makeButton:@"May chu: tu dong" action:@selector(zoneTapped)];
    self.openButton.hidden = YES;

    self.qrView = [[UIImageView alloc] init];
    self.qrView.backgroundColor = [UIColor whiteColor];
    self.qrView.contentMode = UIViewContentModeScaleAspectFit;
    self.qrView.hidden = YES;
    [self.view addSubview:self.qrView];

    self.codeLabel = [[UILabel alloc] init];
    self.codeLabel.textColor = [UIColor whiteColor];
    self.codeLabel.font = [UIFont fontWithName:@"Courier-Bold" size:26];
    self.codeLabel.textAlignment = NSTextAlignmentCenter;
    self.codeLabel.hidden = YES;
    [self.view addSubview:self.codeLabel];

    self.logView = [[UITextView alloc] init];
    self.logView.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
    self.logView.textColor = [UIColor colorWithWhite:0.9 alpha:1];
    self.logView.font = [UIFont fontWithName:@"Courier" size:11];
    self.logView.editable = NO;
    [self.view addSubview:self.logView];

    self.searchBar = [[UISearchBar alloc] init];
    self.searchBar.placeholder = @"Tim game";
    self.searchBar.delegate = self;
    self.searchBar.barStyle = UIBarStyleBlack;
    self.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    [self.view addSubview:self.searchBar];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.separatorColor = [UIColor colorWithWhite:0.2 alpha:1];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.tableView];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onLog:)
                                                 name:GFLogDidAppendNotification object:nil];

    GFNAuth *auth = [GFNAuth shared];
    __weak typeof(self) weakSelf = self;
    auth.onProgress = ^(NSString *msg) { weakSelf.statusLabel.text = msg; };
    auth.onFinished = ^(GFNSession *s, NSString *error) {
        [weakSelf loginFinished:s error:error];
    };

    GFNSessionClient *sc = [GFNSessionClient shared];
    sc.onUpdate = ^(NSDictionary *info) {
        NSString *phase = info[@"phase"];
        if ([info[@"queuePosition"] longLongValue] > 0)
            weakSelf.statusLabel.text = [NSString stringWithFormat:@"Dang xep hang: vi tri %@", info[@"queuePosition"]];
        else weakSelf.statusLabel.text = [NSString stringWithFormat:@"Phien: %@", phase];
    };
    sc.onFailed = ^(NSString *err) { weakSelf.statusLabel.text = [@"Loi phien: " stringByAppendingString:err]; };
    [sc loadSaved];
    [self updateZoneTitle];

    GFLog(@"GFN12 0.4.0 - %@ iOS %@", UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion);
    [auth loadSavedSession];
    [self refreshStatus];
    if (auth.session) {
        [auth refreshIfNeeded:^(BOOL ok, NSString *err) { if (!ok) GFLog(@"%@", err); }];
    }
}

- (void)refreshStatus {
    GFNSession *s = [GFNAuth shared].session;
    if (s) {
        self.statusLabel.text = [NSString stringWithFormat:@"Da dang nhap: %@\n%@",
                                 s.displayName ?: s.userId, s.email ?: @""];
    } else {
        self.statusLabel.text = @"Chua dang nhap";
    }
    self.loginButton.enabled = (s == nil);
    self.logoutButton.enabled = (s != nil);
    self.loginButton.alpha = self.loginButton.enabled ? 1 : 0.4;
    self.logoutButton.alpha = self.logoutButton.enabled ? 1 : 0.4;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets in = self.view.safeAreaInsets;
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    CGFloat m = 16, top = in.top + 10;
    CGFloat leftW = MIN(360, W * 0.45);
    CGFloat x = in.left + m;

    self.titleLabel.frame = CGRectMake(x, top, leftW, 38);
    self.statusLabel.frame = CGRectMake(x, top + 40, leftW, 52);
    CGFloat by = top + 98, bw = (leftW - 8) / 2;
    self.loginButton.frame = CGRectMake(x, by, bw, 40);
    self.logoutButton.frame = CGRectMake(x + bw + 8, by, bw, 40);
    CGFloat r1 = by + 46, r2 = by + 92, r3 = by + 138;
    self.catalogButton.frame = CGRectMake(x, r1, bw, 40);
    self.libraryButton.frame = CGRectMake(x + bw + 8, r1, bw, 40);
    self.zoneButton.frame = CGRectMake(x, r2, bw, 40);
    self.stopButton.frame = CGRectMake(x + bw + 8, r2, bw, 40);
    self.openButton.frame = CGRectMake(x, r3, leftW, 40);
    CGFloat qy = by + 184, qs = MIN(leftW, 200);
    self.qrView.frame = CGRectMake(x, qy, qs, qs);
    self.codeLabel.frame = CGRectMake(x, qy + qs + 4, leftW, 34);
    CGFloat ly = qy + qs + 44;
    self.logView.frame = CGRectMake(x, ly, leftW, MAX(80, H - in.bottom - m - ly));

    CGFloat rx = x + leftW + m, rw = W - in.right - m - rx;
    self.searchBar.frame = CGRectMake(rx, top, rw, 44);
    self.tableView.frame = CGRectMake(rx, top + 46, rw, H - in.bottom - m - top - 46);
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)onLog:(NSNotification *)n {
    self.logView.text = [self.logView.text stringByAppendingString:n.object];
    [self.logView scrollRangeToVisible:NSMakeRange(self.logView.text.length, 0)];
}

#pragma mark - Dang nhap

- (UIImage *)qrImageForString:(NSString *)str {
    CIFilter *f = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [f setValue:[str dataUsingEncoding:NSISOLatin1StringEncoding] forKey:@"inputMessage"];
    [f setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *ci = [f.outputImage imageByApplyingTransform:CGAffineTransformMakeScale(8, 8)];
    CIContext *ctx = [CIContext contextWithOptions:nil];
    CGImageRef cg = [ctx createCGImage:ci fromRect:ci.extent];
    if (!cg) return nil;
    UIImage *img = [UIImage imageWithCGImage:cg];
    CGImageRelease(cg);
    return img;
}

- (void)loginTapped {
    self.loginButton.enabled = NO;
    self.statusLabel.text = @"Dang xin ma dang nhap...";
    [[GFNAuth shared] startDeviceLogin:^(NSDictionary *info, NSString *error) {
        if (error) {
            GFLog(@"%@", error);
            self.statusLabel.text = @"Khong bat dau duoc dang nhap (xem log)";
            self.loginButton.enabled = YES;
            return;
        }
        self.verificationURL = info[@"verificationUriComplete"];
        self.codeLabel.text = info[@"userCode"];
        self.qrView.image = [self qrImageForString:self.verificationURL];
        self.qrView.hidden = NO;
        self.codeLabel.hidden = NO;
        self.openButton.hidden = NO;
        self.statusLabel.text = [NSString stringWithFormat:@"Quet QR hoac nhap ma tai %@", info[@"verificationUri"]];
        GFLog(@"Ma dang nhap: %@ (het han sau %@ giay)", info[@"userCode"], info[@"expiresIn"]);
    }];
}

- (void)openTapped {
    NSURL *url = [NSURL URLWithString:self.verificationURL ?: @""];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)loginFinished:(GFNSession *)s error:(NSString *)error {
    self.qrView.hidden = YES;
    self.codeLabel.hidden = YES;
    self.openButton.hidden = YES;
    if (error) GFLog(@"Dang nhap loi: %@", error);
    [self refreshStatus];
    if (error) self.statusLabel.text = [@"Loi: " stringByAppendingString:error];
}

- (void)logoutTapped {
    [[GFNAuth shared] logout];
    [self refreshStatus];
}

#pragma mark - Catalog

- (void)catalogTapped {
    self.catalogButton.enabled = NO;
    GFLog(@"Dang tai danh sach game...");
    [GFNCatalog fetchGames:^(NSArray<NSDictionary *> *games, NSString *error) {
        self.catalogButton.enabled = YES;
        if (error) { GFLog(@"%@", error); return; }
        self.allGames = games;
        GFLog(@"Xong: %lu game", (unsigned long)games.count);
        [self applyFilter:self.searchBar.text];
    }];
}

- (void)applyFilter:(NSString *)q {
    NSString *t = [q stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!t.length) {
        self.shownGames = self.allGames;
    } else {
        NSPredicate *p = [NSPredicate predicateWithFormat:@"title CONTAINS[cd] %@", t];
        self.shownGames = [self.allGames filteredArrayUsingPredicate:p];
    }
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText { [self applyFilter:searchText]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [searchBar resignFirstResponder]; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.shownGames.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"g"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"g"];
        c.backgroundColor = [UIColor clearColor];
        c.textLabel.textColor = [UIColor whiteColor];
        c.detailTextLabel.textColor = [UIColor grayColor];
    }
    NSDictionary *g = self.shownGames[ip.row];
    c.textLabel.text = g[@"title"];
    c.detailTextLabel.text = [NSString stringWithFormat:@"%@ - id %@", g[@"store"], g[@"variantId"]];
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *g = self.shownGames[ip.row];
    NSString *appId = g[@"variantId"];
    BOOL numeric = appId.length && [appId rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
    if (!numeric) { GFLog(@"%@ khong co app id so, bo qua", g[@"title"]); return; }
    if (![GFNAuth shared].session) { GFLog(@"Hay dang nhap truoc"); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:g[@"title"]
        message:@"Mo phien choi that tren tai khoan cua ban? Phien se xep hang / tinh gio choi. Nho bam 'Dung phien choi' khi xong. (Moc 2a: chua hien hinh)"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Huy" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Mo phien" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.statusLabel.text = @"Dang mo phien...";
        [[GFNSessionClient shared] startWithAppId:appId title:g[@"title"]];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)stopTapped {
    [[GFNSessionClient shared] stop:^(NSString *err) {
        self.statusLabel.text = err ?: @"Da dung phien";
        if (err) GFLog(@"%@", err);
    }];
}

#pragma mark - Thu vien va may chu

- (void)updateZoneTitle {
    NSString *z = [GFNZones preferredZoneId];
    [self.zoneButton setTitle:z ? [@"May chu: " stringByAppendingString:z] : @"May chu: tu dong" forState:UIControlStateNormal];
}

- (void)libraryTapped {
    if (![GFNAuth shared].session) { GFLog(@"Hay dang nhap truoc"); return; }
    self.libraryButton.enabled = NO;
    GFLog(@"Dang tai thu vien cua ban...");
    [GFNCatalog fetchLibrary:^(NSArray<NSDictionary *> *games, NSString *error) {
        self.libraryButton.enabled = YES;
        if (error) { GFLog(@"%@", error); return; }
        self.allGames = games;
        GFLog(@"Thu vien: %lu game (ID mo phien = variant da so huu)", (unsigned long)games.count);
        [self applyFilter:self.searchBar.text];
    }];
}

- (void)zoneTapped {
    ZonePickerViewController *vc = [[ZonePickerViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    vc.onPick = ^(NSString *zoneId) {
        [GFNZones setPreferredZoneId:zoneId];
        [weakSelf updateZoneTitle];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
}


@end

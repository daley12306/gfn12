#import "RootViewController.h"
#import "GFLog.h"

@interface RootViewController ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *infoLabel;
@property (nonatomic, strong) UIButton *testButton;
@property (nonatomic, strong) UITextView *logView;
@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = @"GFN12";
    self.titleLabel.textColor = [UIColor colorWithRed:0.46 green:0.73 blue:0.0 alpha:1];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:34];
    [self.view addSubview:self.titleLabel];

    self.infoLabel = [[UILabel alloc] init];
    self.infoLabel.textColor = [UIColor lightGrayColor];
    self.infoLabel.font = [UIFont systemFontOfSize:14];
    self.infoLabel.numberOfLines = 2;
    self.infoLabel.text = [NSString stringWithFormat:@"%@ - iOS %@ - Moc 0: khung ung dung + kiem tra ket noi",
                           UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion];
    [self.view addSubview:self.infoLabel];

    self.testButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.testButton setTitle:@"Kiem tra ket noi HTTPS" forState:UIControlStateNormal];
    self.testButton.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [self.testButton addTarget:self action:@selector(testConnection) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.testButton];

    self.logView = [[UITextView alloc] init];
    self.logView.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
    self.logView.textColor = [UIColor colorWithWhite:0.9 alpha:1];
    self.logView.font = [UIFont fontWithName:@"Courier" size:12];
    self.logView.editable = NO;
    [self.view addSubview:self.logView];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onLog:)
                                                 name:GFLogDidAppendNotification object:nil];
    GFLog(@"Khoi dong GFN12 tren %@ iOS %@", UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    CGFloat top = 30, m = 20;
    self.titleLabel.frame = CGRectMake(m, top, w - 2 * m, 44);
    self.infoLabel.frame = CGRectMake(m, top + 46, w - 2 * m, 40);
    self.testButton.frame = CGRectMake(m, top + 92, 260, 44);
    self.logView.frame = CGRectMake(m, top + 144, w - 2 * m, h - top - 144 - m);
}

- (BOOL)prefersStatusBarHidden { return NO; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)onLog:(NSNotification *)n {
    self.logView.text = [self.logView.text stringByAppendingString:n.object];
    NSRange end = NSMakeRange(self.logView.text.length, 0);
    [self.logView scrollRangeToVisible:end];
}

// Kiem tra TLS/HTTPS hoat dong tren iOS 12.5.8 (root cert, ATS).
// Dung endpoint khong can dang nhap duoc OpenNOW-vita nhac toi (pcs.geforcenow.com/v1/serviceUrls).
- (void)testConnection {
    NSURL *url = [NSURL URLWithString:@"https://pcs.geforcenow.com/v1/serviceUrls"];
    GFLog(@"GET %@", url.absoluteString);
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            if (err) {
                GFLog(@"LOI: %@ (%ld)", err.localizedDescription, (long)err.code);
                return;
            }
            NSInteger code = [(NSHTTPURLResponse *)resp statusCode];
            NSString *body = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"(khong phai UTF-8)";
            if (body.length > 400) body = [body substringToIndex:400];
            GFLog(@"HTTP %ld, %lu bytes\n%@", (long)code, (unsigned long)data.length, body);
        }];
    [task resume];
}

@end

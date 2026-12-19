#import "ZonePickerViewController.h"
#import "GFNZones.h"
#import "GFLog.h"

@interface ZonePickerViewController ()
@property (nonatomic, copy) NSArray<NSDictionary *> *zones;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation ZonePickerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Chon may chu";
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Dong" style:UIBarButtonItemStylePlain target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Tu dong" style:UIBarButtonItemStylePlain target:self action:@selector(auto_)];
    self.tableView.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1];
    self.tableView.separatorColor = [UIColor colorWithWhite:0.2 alpha:1];
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    self.spinner.center = CGPointMake(self.view.bounds.size.width / 2, 80);
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [self.view addSubview:self.spinner];
    [self.spinner startAnimating];

    [GFNZones fetchZones:^(NSArray<NSDictionary *> *zones, NSString *source, NSString *error) {
        [self.spinner stopAnimating];
        if (error) { GFLog(@"%@", error); self.title = @"Khong tai duoc danh sach"; return; }
        self.zones = zones;
        self.source = source;
        self.title = [source isEqualToString:@"queue"] ? @"Chon may chu (theo hang cho)" : @"Chon vung (chinh thuc)";
        [self.tableView reloadData];
    }];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)auto_ { if (self.onPick) self.onPick(nil); [self close]; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.zones.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"z"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"z"];
        c.backgroundColor = [UIColor clearColor];
        c.textLabel.textColor = [UIColor whiteColor];
        c.detailTextLabel.textColor = [UIColor grayColor];
        c.tintColor = [UIColor colorWithRed:0.46 green:0.73 blue:0.0 alpha:1];
    }
    NSDictionary *z = self.zones[ip.row];
    c.textLabel.text = [NSString stringWithFormat:@"%@  -  %@", z[@"zoneId"], z[@"region"]];
    long long q = [z[@"queue"] longLongValue];
    NSString *eta = [z[@"etaMs"] isKindOfClass:[NSNumber class]]
        ? [NSString stringWithFormat:@", khoang %.0f phut", [z[@"etaMs"] doubleValue] / 60000.0] : @"";
    c.detailTextLabel.text = q >= 0 ? [NSString stringWithFormat:@"Hang cho: %lld%@", q, eta] : @"Khong co du lieu hang cho";
    c.accessoryType = [z[@"zoneId"] isEqualToString:[GFNZones preferredZoneId] ?: @""]
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSString *zoneId = self.zones[ip.row][@"zoneId"];
    if (![GFNZones baseURLForZone:zoneId]) {
        GFLog(@"Vung '%@' khong co ma zone hop le - khong chon duoc", zoneId);
        [tv deselectRowAtIndexPath:ip animated:YES];
        return;
    }
    if (self.onPick) self.onPick(zoneId);
    [self close];
}

@end

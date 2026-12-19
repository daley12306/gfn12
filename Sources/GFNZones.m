#import "GFNZones.h"
#import "GFNHTTP.h"
#import "GFLog.h"

// Nguon 1: hang cho theo tung zone tu dich vu cong dong api.printedwaste.com (OpenNOW cung dung).
//          Chi gui GET khong kem du lieu tai khoan.
// Nguon 2 (du phong): danh sach vung chinh thuc tu CloudMatch v2/serverInfo.
static NSString * const kQueueURL = @"https://api.printedwaste.com/gfn/queue/";
static NSString * const kServerInfo = @"https://prod.cloudmatchbeta.nvidiagrid.net/v2/serverInfo";

static NSString *Str(id v) { return [v isKindOfClass:[NSString class]] ? v : nil; }

@implementation GFNZones

+ (NSString *)zonePath {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:@"zone.txt"];
}

+ (NSString *)baseURLForZone:(NSString *)zoneId {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:@"^NP-[A-Z][A-Z0-9]{2,7}-[0-9]{2}$" options:0 error:nil];
    });
    if (!zoneId.length || [re numberOfMatchesInString:zoneId options:0 range:NSMakeRange(0, zoneId.length)] != 1) return nil;
    return [NSString stringWithFormat:@"https://%@.cloudmatchbeta.nvidiagrid.net/", zoneId.lowercaseString];
}

+ (NSString *)preferredZoneId {
    NSString *z = [[NSString stringWithContentsOfFile:[self zonePath] encoding:NSUTF8StringEncoding error:nil]
                   stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return [self baseURLForZone:z] ? z : nil;
}

+ (NSString *)preferredBaseURL {
    return [self baseURLForZone:[self preferredZoneId]];
}

+ (void)setPreferredZoneId:(NSString *)zoneId {
    if ([self baseURLForZone:zoneId]) {
        [zoneId writeToFile:[self zonePath] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        GFLog(@"Da chon may chu: %@", zoneId);
    } else {
        [[NSFileManager defaultManager] removeItemAtPath:[self zonePath] error:nil];
        GFLog(@"May chu: tu dong");
    }
}

+ (void)fetchZones:(void (^)(NSArray<NSDictionary *> *, NSString *, NSString *))completion {
    [GFNHTTP request:@"GET" url:kQueueURL
             headers:@{@"Accept": @"application/json", @"User-Agent": @"GFN12"}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        NSMutableArray *zones = [NSMutableArray array];
        NSDictionary *data = [json isKindOfClass:[NSDictionary class]] ? json[@"data"] : nil;
        if (!err && st == 200 && [data isKindOfClass:[NSDictionary class]]) {
            NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
            for (NSString *zoneId in data) {
                NSDictionary *e = data[zoneId];
                NSString *base = [self baseURLForZone:zoneId];
                if (!base || ![e isKindOfClass:[NSDictionary class]]) continue;
                if (![e[@"QueuePosition"] isKindOfClass:[NSNumber class]] ||
                    ![e[@"Last Updated"] isKindOfClass:[NSNumber class]]) continue;
                double upd = [e[@"Last Updated"] doubleValue];
                if (upd <= 0 || upd > now + 60 || now - upd > 900) continue;   // du lieu cu > 15 phut
                [zones addObject:@{@"zoneId": zoneId, @"region": Str(e[@"Region"]) ?: @"?",
                                   @"queue": e[@"QueuePosition"],
                                   @"etaMs": [e[@"eta"] isKindOfClass:[NSNumber class]] ? e[@"eta"] : [NSNull null],
                                   @"baseUrl": base}];
            }
        }
        if (zones.count) {
            [zones sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [a[@"queue"] compare:b[@"queue"]];
            }];
            completion(zones, @"queue", nil);
            return;
        }
        GFLog(@"Khong co du lieu hang cho (HTTP %ld %@) - dung danh sach vung chinh thuc", (long)st, err.localizedDescription ?: @"");
        [self fetchOfficialRegions:completion];
    }];
}

+ (void)fetchOfficialRegions:(void (^)(NSArray<NSDictionary *> *, NSString *, NSString *))completion {
    [GFNHTTP request:@"GET" url:kServerInfo
             headers:@{@"Accept": @"application/json", @"User-Agent": @"GFN12"}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        NSArray *meta = [json isKindOfClass:[NSDictionary class]] ? json[@"metaData"] : nil;
        if (![meta isKindOfClass:[NSArray class]]) {
            completion(nil, nil, [NSString stringWithFormat:@"Khong lay duoc danh sach vung: HTTP %ld %@", (long)st,
                                  err.localizedDescription ?: @""]);
            return;
        }
        NSMutableDictionary *kv = [NSMutableDictionary dictionary];
        for (NSDictionary *m in meta) {
            if ([m isKindOfClass:[NSDictionary class]] && Str(m[@"key"]) && Str(m[@"value"])) kv[m[@"key"]] = m[@"value"];
        }
        NSMutableArray *names = [NSMutableArray array];
        if (kv[@"local-region"]) [names addObject:kv[@"local-region"]];
        for (NSString *n in [(kv[@"gfn-regions"] ?: @"") componentsSeparatedByString:@","]) {
            NSString *t = [n stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (t.length) [names addObject:t];
        }
        NSMutableArray *zones = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (NSString *name in names) {
            NSString *raw = kv[name];
            NSURL *u = raw ? [NSURL URLWithString:raw] : nil;
            if (!u.host.length || ![u.scheme isEqualToString:@"https"] || ![u.host hasSuffix:@".nvidiagrid.net"]) continue;
            NSString *base = [NSString stringWithFormat:@"https://%@/", u.host];
            if ([seen containsObject:base]) continue;
            [seen addObject:base];
            NSString *zoneId = [[u.host componentsSeparatedByString:@"."].firstObject uppercaseString];
            [zones addObject:@{@"zoneId": [self baseURLForZone:zoneId] ? zoneId : name, @"region": name,
                               @"queue": @(-1), @"etaMs": [NSNull null], @"baseUrl": base}];
        }
        completion(zones, @"serverInfo", zones.count ? nil : @"serverInfo khong co vung hop le");
    }];
}

@end

#import "GFNCatalog.h"
#import "GFNHTTP.h"
#import "GFLog.h"
#import "GFNAuth.h"

// Danh muc cong khai (khong can dang nhap), theo cach OpenNOW/Decky lay danh sach.
static NSString * const kPublicGraphQL = @"https://public.games.geforce.com/graphql";
static NSString * const kServerInfo = @"https://prod.cloudmatchbeta.nvidiagrid.net/v2/serverInfo";
static NSString * const kDefaultVPC = @"NP-AMS-08";
static const int kMaxPages = 10;
static NSString * const kStaticList = @"https://static.nvidiagrid.net/supported-public-game-list/locales/gfnpc-en-US.json";
static NSString * const kGFNUA = @"Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36 NVIDIACEFClient/HEAD/7b92719716 GFN-PC/2.0.87.131";

static NSString * const kQuery =
    @"query Catalog($vpcId: String!, $locale: String!, $first: Int!, $after: String!) {"
    @" apps(vpcId: $vpcId, language: $locale, first: $first, after: $after) {"
    @"  pageInfo { hasNextPage endCursor }"
    @"  items { id title images { GAME_BOX_ART } variants { id appStore storeId } }"
    @" } }";

@implementation GFNCatalog

// Nguon chinh: file JSON tinh cong khai (giong ung dung OpenNOW chinh). Du phong: GraphQL.
+ (void)fetchGames:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    [GFNHTTP request:@"GET" url:kStaticList
             headers:@{@"Accept": @"application/json", @"User-Agent": kGFNUA}
                body:nil timeout:30
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (!err && st == 200 && [json isKindOfClass:[NSArray class]]) {
            NSMutableArray *games = [NSMutableArray array];
            for (NSDictionary *item in json) {
                if (![item isKindOfClass:[NSDictionary class]]) continue;
                if (![item[@"status"] isEqual:@"AVAILABLE"]) continue;
                NSString *title = [item[@"title"] isKindOfClass:[NSString class]] ? [item[@"title"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
                if (!title.length) continue;
                NSString *srcId = [item[@"id"] isKindOfClass:[NSString class]] ? item[@"id"]
                                : ([item[@"id"] isKindOfClass:[NSNumber class]] ? [item[@"id"] stringValue] : title);
                NSString *steamId = nil;
                NSString *steamUrl = [item[@"steamUrl"] isKindOfClass:[NSString class]] ? item[@"steamUrl"] : nil;
                NSRange r = [steamUrl rangeOfString:@"/app/"];
                if (steamUrl && r.location != NSNotFound) {
                    NSString *tail = [steamUrl substringFromIndex:NSMaxRange(r)];
                    NSString *num = [tail componentsSeparatedByString:@"/"].firstObject;
                    if (num.length && [num rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) steamId = num;
                }
                NSString *store = [item[@"store"] isKindOfClass:[NSString class]] && [item[@"store"] length] ? item[@"store"] : @"Unknown";
                NSString *appId = steamId ?: srcId;
                NSString *art = steamId ? [NSString stringWithFormat:@"https://cdn.cloudflare.steamstatic.com/steam/apps/%@/library_600x900_2x.jpg", steamId] : @"";
                [games addObject:@{@"id": srcId, @"title": title, @"store": store, @"variantId": appId, @"art": art}];
            }
            [games sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [a[@"title"] caseInsensitiveCompare:b[@"title"]];
            }];
            GFLog(@"Danh sach tinh: %lu game", (unsigned long)games.count);
            completion(games, nil);
            return;
        }
        GFLog(@"Danh sach tinh that bai (HTTP %ld %@) - thu GraphQL", (long)st, err.localizedDescription ?: @"");
        [self fetchGraphQLGames:completion];
    }];
}

+ (void)fetchGraphQLGames:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    [GFNHTTP request:@"GET" url:kServerInfo
             headers:@{@"Accept": @"application/json", @"User-Agent": @"GFN12"}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        NSString *vpc = kDefaultVPC;
        if ([json isKindOfClass:[NSDictionary class]]) {
            id rs = json[@"requestStatus"];
            id sid = [rs isKindOfClass:[NSDictionary class]] ? rs[@"serverId"] : nil;
            if ([sid isKindOfClass:[NSString class]] && [sid length]) vpc = sid;
        }
        GFLog(@"VPC: %@", vpc);
        [self fetchPage:vpc cursor:@"" page:0 acc:[NSMutableArray array] completion:completion];
    }];
}

+ (void)fetchPage:(NSString *)vpc cursor:(NSString *)cursor page:(int)page acc:(NSMutableArray *)acc
       completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    NSDictionary *body = @{@"query": kQuery,
                           @"variables": @{@"vpcId": vpc, @"locale": @"en_US", @"first": @1000, @"after": cursor}};
    NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [GFNHTTP request:@"POST" url:kPublicGraphQL
             headers:@{@"Content-Type": @"application/json", @"Accept": @"application/json", @"User-Agent": kGFNUA}
                body:data timeout:30
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (err || st != 200 || ![json isKindOfClass:[NSDictionary class]]) {
            completion(nil, [NSString stringWithFormat:@"Catalog loi: HTTP %ld %@ %@", (long)st,
                             err.localizedDescription ?: @"", [GFNHTTP snippet:raw max:200]]);
            return;
        }
        NSArray *errors = json[@"errors"];
        if ([errors isKindOfClass:[NSArray class]] && errors.count) {
            completion(nil, [NSString stringWithFormat:@"GraphQL loi: %@", errors.firstObject]);
            return;
        }
        NSDictionary *apps = json[@"data"][@"apps"];
        if (![apps isKindOfClass:[NSDictionary class]]) { completion(nil, @"Catalog: phan hoi khong co 'apps'"); return; }
        for (NSDictionary *item in apps[@"items"]) {
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            NSString *title = [item[@"title"] isKindOfClass:[NSString class]] ? item[@"title"] : nil;
            NSArray *variants = [item[@"variants"] isKindOfClass:[NSArray class]] ? item[@"variants"] : @[];
            if (!title.length || !variants.count) continue;
            NSDictionary *v = variants.firstObject;
            NSString *art = @"";
            id images = item[@"images"];
            if ([images isKindOfClass:[NSDictionary class]] && [images[@"GAME_BOX_ART"] isKindOfClass:[NSString class]]) art = images[@"GAME_BOX_ART"];
            NSString *clean = [[title stringByReplacingOccurrencesOfString:@"\u2122" withString:@""]
                               stringByReplacingOccurrencesOfString:@"\u00AE" withString:@""];
            [acc addObject:@{@"id": [NSString stringWithFormat:@"%@", item[@"id"] ?: @""],
                             @"title": clean,
                             @"store": [NSString stringWithFormat:@"%@", v[@"appStore"] ?: @"?"],
                             @"variantId": [NSString stringWithFormat:@"%@", v[@"id"] ?: @""],
                             @"art": art}];
        }
        NSDictionary *pi = apps[@"pageInfo"];
        BOOL more = [pi[@"hasNextPage"] boolValue];
        NSString *next = [pi[@"endCursor"] isKindOfClass:[NSString class]] ? pi[@"endCursor"] : @"";
        GFLog(@"Trang %d: tong %lu game", page + 1, (unsigned long)acc.count);
        if (more && next.length && page + 1 < kMaxPages) {
            [self fetchPage:vpc cursor:next page:page + 1 acc:acc completion:completion];
        } else {
            NSArray *sorted = [acc sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [a[@"title"] caseInsensitiveCompare:b[@"title"]];
            }];
            completion(sorted, nil);
        }
    }];
}

#pragma mark - Thu vien (co xac thuc)

static NSString * const kAuthGraphQL = @"https://games.geforce.com/graphql";
static NSString * const kLibraryQuery =
    @"query GetLibraryApps($vpcId: String!, $locale: String!, $sortString: String!, $fetchCount: Int!, $cursor: String!, $filters: AppFilterFields!) {"
    @" apps(vpcId: $vpcId, language: $locale, orderBy: $sortString, first: $fetchCount, after: $cursor, filters: $filters) {"
    @"  pageInfo { hasNextPage endCursor }"
    @"  items { id title variants { id appStore gfn { library { status selected } } } }"
    @" } }";

+ (NSDictionary *)authHeaders:(NSString *)token {
    return @{@"Accept": @"application/json, text/plain, */*",
             @"Content-Type": @"application/json",
             @"Authorization": [@"GFNJWT " stringByAppendingString:token ?: @""],
             @"nv-client-id": @"ec7e38d4-03af-4b58-b131-cfb0495903ab",
             @"nv-client-type": @"NATIVE",
             @"nv-client-version": @"2.0.87.131",
             @"nv-client-streamer": @"NVIDIA-CLASSIC",
             @"nv-device-os": @"WINDOWS",
             @"nv-device-type": @"DESKTOP",
             @"nv-device-make": @"GENERIC",
             @"nv-device-model": @"PC",
             @"x-nv-client-identity": @"GFN-PC",
             @"nv-browser-type": @"CHROME",
             @"Origin": @"https://play.geforcenow.com",
             @"Referer": @"https://play.geforcenow.com/",
             @"User-Agent": kGFNUA};
}

+ (void)fetchLibrary:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    GFNAuth *auth = [GFNAuth shared];
    if (!auth.session) { completion(nil, @"Chua dang nhap"); return; }
    [auth refreshIfNeeded:^(BOOL ok, NSString *err) {
        if (!ok) { completion(nil, err ?: @"Token het han"); return; }
        NSString *token = [auth.session sessionToken];
        [GFNHTTP request:@"GET" url:kServerInfo
                 headers:@{@"Accept": @"application/json", @"User-Agent": @"GFN12"}
                    body:nil timeout:10
              completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *e) {
            NSString *vpc = kDefaultVPC;
            id rs = [json isKindOfClass:[NSDictionary class]] ? json[@"requestStatus"] : nil;
            id sid = [rs isKindOfClass:[NSDictionary class]] ? rs[@"serverId"] : nil;
            if ([sid isKindOfClass:[NSString class]] && [sid length]) vpc = sid;
            [self libraryPage:vpc token:token cursor:@"" page:0 acc:[NSMutableArray array] completion:completion];
        }];
    }];
}

+ (BOOL)isNumeric:(NSString *)s {
    return s.length && [s rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
}

+ (void)libraryPage:(NSString *)vpc token:(NSString *)token cursor:(NSString *)cursor page:(int)page
                acc:(NSMutableArray *)acc completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    NSDictionary *vars = @{@"vpcId": vpc, @"locale": @"en_US",
                           @"sortString": @"variants.gfn.library.lastPlayedDate:DESC,computedValues.libraryAddedDate:DESC,sortName:ASC",
                           @"fetchCount": @100, @"cursor": cursor,
                           @"filters": @{@"variants": @{@"gfn": @{@"library": @{@"status": @{@"notEquals": @"NOT_OWNED"}}}}}};
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{@"query": kLibraryQuery, @"variables": vars} options:0 error:nil];
    [GFNHTTP request:@"POST" url:kAuthGraphQL headers:[self authHeaders:token] body:body timeout:30
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (err || st != 200 || ![json isKindOfClass:[NSDictionary class]]) {
            completion(nil, [NSString stringWithFormat:@"Thu vien loi: HTTP %ld %@ %@", (long)st,
                             err.localizedDescription ?: @"", [GFNHTTP snippet:raw max:240]]);
            return;
        }
        NSArray *errors = json[@"errors"];
        if ([errors isKindOfClass:[NSArray class]] && errors.count) {
            completion(nil, [NSString stringWithFormat:@"Thu vien GraphQL loi: %@", errors.firstObject]);
            return;
        }
        NSDictionary *apps = json[@"data"][@"apps"];
        if (![apps isKindOfClass:[NSDictionary class]]) { completion(nil, @"Thu vien: phan hoi khong co 'apps'"); return; }
        for (NSDictionary *item in apps[@"items"]) {
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            NSString *title = [item[@"title"] isKindOfClass:[NSString class]] ? item[@"title"] : nil;
            NSArray *variants = [item[@"variants"] isKindOfClass:[NSArray class]] ? item[@"variants"] : @[];
            NSDictionary *pick = nil, *owned = nil, *firstNumeric = nil;
            for (NSDictionary *v in variants) {
                if (![v isKindOfClass:[NSDictionary class]]) continue;
                NSString *vid = [v[@"id"] isKindOfClass:[NSString class]] ? v[@"id"] : nil;
                if (![self isNumeric:vid]) continue;
                if (!firstNumeric) firstNumeric = v;
                NSDictionary *lib = [v[@"gfn"] isKindOfClass:[NSDictionary class]] ? v[@"gfn"][@"library"] : nil;
                NSString *status = [lib isKindOfClass:[NSDictionary class]] && [lib[@"status"] isKindOfClass:[NSString class]] ? lib[@"status"] : @"";
                if ([lib isKindOfClass:[NSDictionary class]] && [lib[@"selected"] isEqual:@YES] && !pick) pick = v;
                if (!owned && ([status isEqualToString:@"MANUAL"] || [status isEqualToString:@"PLATFORM_SYNC"] || [status isEqualToString:@"IN_LIBRARY"])) owned = v;
            }
            NSDictionary *chosen = pick ?: owned ?: firstNumeric;
            if (!title.length || !chosen) continue;
            [acc addObject:@{@"id": [NSString stringWithFormat:@"%@", item[@"id"] ?: @""], @"title": title,
                             @"store": [NSString stringWithFormat:@"%@", chosen[@"appStore"] ?: @"?"],
                             @"variantId": chosen[@"id"], @"art": @""}];
        }
        NSDictionary *pi = apps[@"pageInfo"];
        NSString *next = [pi[@"endCursor"] isKindOfClass:[NSString class]] ? pi[@"endCursor"] : @"";
        GFLog(@"Thu vien trang %d: %lu game", page + 1, (unsigned long)acc.count);
        if ([pi[@"hasNextPage"] boolValue] && next.length && page + 1 < kMaxPages) {
            [self libraryPage:vpc token:token cursor:next page:page + 1 acc:acc completion:completion];
        } else {
            [acc sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [a[@"title"] caseInsensitiveCompare:b[@"title"]];
            }];
            completion(acc, nil);
        }
    }];
}

@end

#import "GFNAuth.h"
#import "GFNHTTP.h"
#import "GFLog.h"

// Luong dang nhap OAuth device-code cua GeForce NOW, viet lai theo mo ta cua du an OpenNOW (MIT).
static NSString * const kClientId   = @"q61ddeJrVt7O90Nl-P-N7I36yctih4Ml6FyXLrb6j-U";
static NSString * const kScopes     = @"openid consent email tk_client age";
static NSString * const kDefaultIdp = @"PDiAhv2kJTFeQ7WOPqiQ2tRZ7lGhR2X11dXvM4TZSxg";
static NSString * const kDefaultStreamingURL = @"https://prod.cloudmatchbeta.nvidiagrid.net/";
static NSString * const kServiceUrls   = @"https://pcs.geforcenow.com/v1/serviceUrls";
static NSString * const kDeviceAuth    = @"https://login.nvidia.com/device/authorize";
static NSString * const kTokenURL      = @"https://login.nvidia.com/token";
static NSString * const kClientTokenURL= @"https://login.nvidia.com/client_token";
static NSString * const kUserInfoURL   = @"https://login.nvidia.com/userinfo";
static NSString * const kUA = @"Mozilla/5.0 (X11; Linux x86_64; Steam Deck) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36";
static NSString * const kGFNUA = @"Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36 NVIDIACEFClient/HEAD/7b92719716 GFN-PC/2.0.87.131";

static NSTimeInterval Now(void) { return [[NSDate date] timeIntervalSince1970]; }

static NSDictionary *JWTClaims(NSString *jwt) {
    NSArray *p = [jwt componentsSeparatedByString:@"."];
    if (p.count < 2) return nil;
    NSString *b = [[p[1] stringByReplacingOccurrencesOfString:@"-" withString:@"+"]
                   stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    while (b.length % 4) b = [b stringByAppendingString:@"="];
    NSData *d = [[NSData alloc] initWithBase64EncodedString:b options:0];
    if (!d) return nil;
    id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    return [j isKindOfClass:[NSDictionary class]] ? j : nil;
}

static NSString *Str(id v) { return [v isKindOfClass:[NSString class]] ? v : nil; }
static double Num(id v) { return [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : 0; }

static NSTimeInterval IdTokenExpiry(GFNSession *s) {
    if (!s.idToken.length) return 0;
    if (s.idTokenExpiresAt > 0) return s.idTokenExpiresAt;
    NSDictionary *c = JWTClaims(s.idToken);
    return [c[@"exp"] isKindOfClass:[NSNumber class]] ? [c[@"exp"] doubleValue] : 0;
}

// Han dung cua token dung cho phien choi (id_token neu co, nguoc lai access_token)
static NSTimeInterval SessionExpiry(GFNSession *s) {
    NSTimeInterval e = IdTokenExpiry(s);
    return e > 0 ? e : s.expiresAt;
}

@implementation GFNSession
- (NSString *)sessionToken {
    NSTimeInterval e = IdTokenExpiry(self);
    if (self.idToken.length && (e == 0 || e > Now())) return self.idToken;
    return self.accessToken;
}
- (NSDictionary *)toDictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (self.accessToken) d[@"accessToken"] = self.accessToken;
    if (self.refreshToken) d[@"refreshToken"] = self.refreshToken;
    if (self.idToken) d[@"idToken"] = self.idToken;
    if (self.clientToken) d[@"clientToken"] = self.clientToken;
    d[@"expiresAt"] = @(self.expiresAt);
    d[@"idTokenExpiresAt"] = @(self.idTokenExpiresAt);
    d[@"clientTokenExpiresAt"] = @(self.clientTokenExpiresAt);
    if (self.provider) d[@"provider"] = self.provider;
    if (self.userId) d[@"userId"] = self.userId;
    if (self.displayName) d[@"displayName"] = self.displayName;
    if (self.email) d[@"email"] = self.email;
    return d;
}
+ (instancetype)fromDictionary:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]] || !Str(d[@"accessToken"])) return nil;
    GFNSession *s = [[GFNSession alloc] init];
    s.accessToken = Str(d[@"accessToken"]);
    s.refreshToken = Str(d[@"refreshToken"]);
    s.idToken = Str(d[@"idToken"]);
    s.clientToken = Str(d[@"clientToken"]);
    s.expiresAt = Num(d[@"expiresAt"]);
    s.idTokenExpiresAt = Num(d[@"idTokenExpiresAt"]);
    s.clientTokenExpiresAt = Num(d[@"clientTokenExpiresAt"]);
    s.provider = [d[@"provider"] isKindOfClass:[NSDictionary class]] ? d[@"provider"] : nil;
    s.userId = Str(d[@"userId"]);
    s.displayName = Str(d[@"displayName"]);
    s.email = Str(d[@"email"]);
    return s;
}
@end

@interface GFNAuth () {
    NSString *_deviceCode;
    NSDictionary *_pendingProvider;
    NSTimeInterval _deadline;
    NSTimeInterval _interval;
    NSInteger _attempt;
}
@property (nonatomic, strong, readwrite) GFNSession *session;
@property (nonatomic, copy, readwrite) NSString *deviceId;
@end

@implementation GFNAuth

+ (instancetype)shared {
    static GFNAuth *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GFNAuth alloc] init]; });
    return s;
}

#pragma mark - Luu tru

- (NSString *)docPath:(NSString *)name {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:name];
}

- (NSString *)deviceId {
    if (_deviceId) return _deviceId;
    NSString *path = [self docPath:@"device_id.txt"];
    NSString *saved = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (saved.length == 64) { _deviceId = saved; return _deviceId; }
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < 8; i++) [hex appendFormat:@"%08x", arc4random()];
    _deviceId = [hex copy];
    [_deviceId writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return _deviceId;
}

- (void)saveSession {
    NSData *data = [NSJSONSerialization dataWithJSONObject:[self.session toDictionary] options:0 error:nil];
    [data writeToFile:[self docPath:@"session.json"] atomically:YES];
}

- (void)loadSavedSession {
    NSData *data = [NSData dataWithContentsOfFile:[self docPath:@"session.json"]];
    if (!data) return;
    id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    GFNSession *s = [GFNSession fromDictionary:j];
    if (s) {
        self.session = s;
        GFLog(@"Da khoi phuc phien dang nhap: %@", s.displayName ?: s.userId);
        GFLog(@"Han token: access %.0f phut, id_token %.0f phut, client_token %.0f phut, refresh_token: %@",
              (s.expiresAt - Now()) / 60, (IdTokenExpiry(s) - Now()) / 60, (s.clientTokenExpiresAt - Now()) / 60,
              s.refreshToken.length ? @"co" : @"khong co");
    }
}

- (void)logout {
    _attempt++;
    self.session = nil;
    [[NSFileManager defaultManager] removeItemAtPath:[self docPath:@"session.json"] error:nil];
    GFLog(@"Da dang xuat (chi xoa token tren may, chua thu hoi token tren may chu)");
}

#pragma mark - Dang nhap

- (NSDictionary *)pickProvider:(NSDictionary *)payload {
    NSDictionary *info = payload[@"gfnServiceInfo"];
    NSArray *eps = [info isKindOfClass:[NSDictionary class]] ? info[@"gfnServiceEndpoints"] : nil;
    if (![eps isKindOfClass:[NSArray class]]) return nil;
    NSString *def = Str(info[@"defaultProvider"]);
    NSDictionary *best = nil; double bestPri = 1e9;
    for (NSDictionary *e in eps) {
        if (![e isKindOfClass:[NSDictionary class]]) continue;
        NSString *idp = Str(e[@"idpId"]), *code = Str(e[@"loginProviderCode"]), *url = Str(e[@"streamingServiceUrl"]);
        if (!idp || !code || !url) continue;
        NSDictionary *p = @{@"idpId": idp, @"code": code,
                            @"displayName": Str(e[@"loginProviderDisplayName"]) ?: code,
                            @"streamingServiceUrl": url};
        if (def && ([def isEqualToString:Str(e[@"loginProvider"]) ?: @""] || [def isEqualToString:code])) return p;
        double pri = Num(e[@"loginProviderPriority"]);
        if (pri < bestPri) { bestPri = pri; best = p; }
    }
    return best;
}

- (void)startDeviceLogin:(void (^)(NSDictionary *, NSString *))started {
    _attempt++;
    NSInteger attempt = _attempt;
    [GFNHTTP request:@"GET" url:kServiceUrls
             headers:@{@"Accept": @"application/json", @"User-Agent": kGFNUA}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (attempt != self->_attempt) return;
        NSDictionary *provider = nil;
        if (!err && st == 200 && [json isKindOfClass:[NSDictionary class]]) provider = [self pickProvider:json];
        if (!provider) {
            GFLog(@"Khong doc duoc provider (HTTP %ld) - dung NVIDIA mac dinh", (long)st);
            provider = @{@"idpId": kDefaultIdp, @"code": @"NVIDIA", @"displayName": @"NVIDIA",
                         @"streamingServiceUrl": kDefaultStreamingURL};
        }
        [self authorizeWithProvider:provider attempt:attempt started:started];
    }];
}

- (void)authorizeWithProvider:(NSDictionary *)provider attempt:(NSInteger)attempt
                      started:(void (^)(NSDictionary *, NSString *))started {
    NSDictionary *form = @{@"client_id": kClientId, @"scope": kScopes, @"device_id": self.deviceId,
                           @"display_name": @"GFN12", @"idp_id": provider[@"idpId"]};
    NSDictionary *headers = @{
        @"Accept": @"application/json, text/plain, */*",
        @"Content-Type": @"application/x-www-form-urlencoded; charset=UTF-8",
        @"Origin": @"https://play.geforcenow.com",
        @"Referer": @"https://play.geforcenow.com/",
        @"User-Agent": kUA,
        @"x-device-id": self.deviceId,
        @"nv-client-id": kClientId,
        @"nv-client-streamer": @"WEBRTC",
        @"nv-client-type": @"BROWSER",
        @"nv-client-platform-name": @"browser",
        @"nv-browser-type": @"CHROME",
        @"nv-device-os": @"STEAMOS",
        @"nv-device-type": @"CONSOLE",
        @"nv-device-model": @"STEAMDECK",
        @"nv-device-make": @"VALVE"};
    [GFNHTTP request:@"POST" url:kDeviceAuth headers:headers
                body:[[GFNHTTP formEncode:form] dataUsingEncoding:NSUTF8StringEncoding] timeout:15
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (attempt != self->_attempt) return;
        if (err || st != 200 || ![json isKindOfClass:[NSDictionary class]]) {
            started(nil, [NSString stringWithFormat:@"Device authorize that bai: HTTP %ld %@ %@", (long)st,
                          err.localizedDescription ?: @"", [GFNHTTP snippet:raw max:200]]);
            return;
        }
        NSString *dc = Str(json[@"device_code"]), *uc = Str(json[@"user_code"]);
        NSString *vu = Str(json[@"verification_uri"]), *vuc = Str(json[@"verification_uri_complete"]);
        if (!dc || !uc || !vu) { started(nil, @"Phan hoi device authorize thieu truong"); return; }
        double life = Num(json[@"expires_in"]); if (life <= 0 || life > 3600) life = 600;
        double iv = Num(json[@"interval"]); if (iv <= 0) iv = 5; if (iv > 60) iv = 60;
        self->_deviceCode = dc;
        self->_pendingProvider = provider;
        self->_deadline = Now() + life;
        self->_interval = iv;
        started(@{@"userCode": uc, @"verificationUri": vu, @"verificationUriComplete": vuc ?: vu,
                  @"expiresIn": @(life)}, nil);
        [self schedulePoll:attempt];
    }];
}

- (void)cancelDeviceLogin { _attempt++; }

- (void)finish:(GFNSession *)s error:(NSString *)error {
    if (self.onFinished) self.onFinished(s, error);
}

- (void)schedulePoll:(NSInteger)attempt {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(_interval * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [self pollOnce:attempt]; });
}

- (void)pollOnce:(NSInteger)attempt {
    if (attempt != _attempt) return;
    if (Now() > _deadline) { [self finish:nil error:@"Ma da het han, hay dang nhap lai"]; return; }
    NSDictionary *form = @{@"grant_type": @"urn:ietf:params:oauth:grant-type:device_code",
                           @"device_code": _deviceCode, @"client_id": kClientId};
    NSDictionary *headers = @{
        @"Accept": @"application/json, text/plain, */*",
        @"Content-Type": @"application/x-www-form-urlencoded; charset=UTF-8",
        @"Origin": @"https://play.geforcenow.com",
        @"Referer": @"https://play.geforcenow.com/",
        @"User-Agent": kUA};
    [GFNHTTP request:@"POST" url:kTokenURL headers:headers
                body:[[GFNHTTP formEncode:form] dataUsingEncoding:NSUTF8StringEncoding] timeout:15
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (attempt != self->_attempt) return;
        if (err) {
            GFLog(@"Loi mang khi poll: %@ - thu lai", err.localizedDescription);
            [self schedulePoll:attempt];
            return;
        }
        NSDictionary *p = [json isKindOfClass:[NSDictionary class]] ? json : @{};
        if (st == 200 && Str(p[@"access_token"])) {
            [self completeLogin:p attempt:attempt];
            return;
        }
        NSString *e = Str(p[@"error"]) ?: @"";
        if ([e isEqualToString:@"authorization_pending"]) {
            if (self.onProgress) self.onProgress(@"Dang cho ban xac nhan tren trinh duyet...");
            [self schedulePoll:attempt];
        } else if ([e isEqualToString:@"slow_down"]) {
            self->_interval = MIN(self->_interval + 5, 60);
            [self schedulePoll:attempt];
        } else if ([e isEqualToString:@"expired_token"]) {
            [self finish:nil error:@"Ma da het han"];
        } else if ([e isEqualToString:@"access_denied"]) {
            [self finish:nil error:@"Dang nhap bi tu choi"];
        } else {
            [self finish:nil error:[NSString stringWithFormat:@"Doi token that bai: HTTP %ld %@", (long)st,
                                    [GFNHTTP snippet:raw max:200]]];
        }
    }];
}

- (void)completeLogin:(NSDictionary *)p attempt:(NSInteger)attempt {
    if (self.onProgress) self.onProgress(@"Da xac nhan, dang lay thong tin tai khoan...");
    GFNSession *s = [[GFNSession alloc] init];
    s.accessToken = Str(p[@"access_token"]);
    s.refreshToken = Str(p[@"refresh_token"]);
    s.idToken = Str(p[@"id_token"]);
    s.clientToken = Str(p[@"client_token"]);
    double life = Num(p[@"expires_in"]);
    s.expiresAt = life > 0 ? Now() + life : 0;
    s.idTokenExpiresAt = IdTokenExpiry(s);
    s.provider = _pendingProvider;

    // client_token (best-effort, giong OpenNOW)
    [GFNHTTP request:@"GET" url:kClientTokenURL
             headers:@{@"Accept": @"application/json, text/plain, */*",
                       @"Authorization": [@"Bearer " stringByAppendingString:s.accessToken],
                       @"Origin": @"https://play.geforcenow.com",
                       @"Referer": @"https://play.geforcenow.com/",
                       @"User-Agent": kUA}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (attempt != self->_attempt) return;
        if (st == 200 && [json isKindOfClass:[NSDictionary class]] && Str(json[@"client_token"])) {
            s.clientToken = Str(json[@"client_token"]);
            double cl = Num(json[@"expires_in"]);
            s.clientTokenExpiresAt = cl > 0 ? Now() + cl : 0;
        } else {
            GFLog(@"client_token: bo qua (HTTP %ld)", (long)st);
        }
        [self fillUserInfo:s attempt:attempt];
    }];
}

- (void)fillUserInfo:(GFNSession *)s attempt:(NSInteger)attempt {
    NSDictionary *claims = s.idToken ? JWTClaims(s.idToken) : nil;
    if (claims && Str(claims[@"sub"]) && Str(claims[@"email"])) {
        s.userId = Str(claims[@"sub"]);
        s.email = Str(claims[@"email"]);
        s.displayName = Str(claims[@"preferred_username"]) ?: [s.email componentsSeparatedByString:@"@"].firstObject;
        [self commit:s];
        return;
    }
    [GFNHTTP request:@"GET" url:kUserInfoURL
             headers:@{@"Accept": @"application/json",
                       @"Authorization": [@"Bearer " stringByAppendingString:s.accessToken],
                       @"Origin": @"https://nvfile", @"User-Agent": kUA}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (attempt != self->_attempt) return;
        if (st == 200 && [json isKindOfClass:[NSDictionary class]] && Str(json[@"sub"])) {
            s.userId = Str(json[@"sub"]);
            s.email = Str(json[@"email"]);
            s.displayName = Str(json[@"preferred_username"]) ?: [s.email componentsSeparatedByString:@"@"].firstObject ?: @"User";
        } else if (claims && Str(claims[@"sub"])) {
            s.userId = Str(claims[@"sub"]);
            s.displayName = Str(claims[@"preferred_username"]) ?: @"User";
        } else {
            [self finish:nil error:[NSString stringWithFormat:@"Khong lay duoc thong tin tai khoan: HTTP %ld", (long)st]];
            return;
        }
        [self commit:s];
    }];
}

- (void)commit:(GFNSession *)s {
    self.session = s;
    [self saveSession];
    GFLog(@"Dang nhap thanh cong: %@ (%@)", s.displayName, s.provider[@"displayName"]);
    [self finish:s error:nil];
}

#pragma mark - Lam moi token

- (NSDictionary *)refreshHeaders {
    return @{@"Accept": @"application/json, text/plain, */*",
             @"Content-Type": @"application/x-www-form-urlencoded; charset=UTF-8",
             @"Origin": @"https://play.geforcenow.com",
             @"Referer": @"https://play.geforcenow.com/",
             @"User-Agent": kUA};
}

- (void)tokenRequest:(NSDictionary *)form label:(NSString *)label
          completion:(void (^)(NSDictionary *payload, NSString *error))cb {
    [GFNHTTP request:@"POST" url:kTokenURL headers:[self refreshHeaders]
                body:[[GFNHTTP formEncode:form] dataUsingEncoding:NSUTF8StringEncoding] timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (!err && st == 200 && [json isKindOfClass:[NSDictionary class]] && Str(json[@"access_token"])) {
            cb(json, nil);
        } else {
            cb(nil, [NSString stringWithFormat:@"%@: HTTP %ld %@%@", label, (long)st,
                     err.localizedDescription ?: @"", [GFNHTTP snippet:raw max:160]]);
        }
    }];
}

- (void)applyRefresh:(NSDictionary *)p to:(GFNSession *)s {
    s.accessToken = Str(p[@"access_token"]);
    if (Str(p[@"refresh_token"])) s.refreshToken = Str(p[@"refresh_token"]);
    if (Str(p[@"id_token"])) { s.idToken = Str(p[@"id_token"]); s.idTokenExpiresAt = 0; s.idTokenExpiresAt = IdTokenExpiry(s); }
    if (Str(p[@"client_token"])) s.clientToken = Str(p[@"client_token"]);
    double life = Num(p[@"expires_in"]);
    s.expiresAt = life > 0 ? Now() + life : 0;
}

// Lay client_token moi khi access token con han (de lan sau con lam moi duoc)
- (void)ensureClientToken:(GFNSession *)s done:(void (^)(void))done {
    if (!s.accessToken.length || (s.expiresAt > 0 && s.expiresAt <= Now())) { done(); return; }
    if (s.clientToken.length && s.clientTokenExpiresAt > Now() + 300) { done(); return; }
    [GFNHTTP request:@"GET" url:kClientTokenURL
             headers:@{@"Accept": @"application/json, text/plain, */*",
                       @"Authorization": [@"Bearer " stringByAppendingString:s.accessToken],
                       @"Origin": @"https://play.geforcenow.com",
                       @"Referer": @"https://play.geforcenow.com/",
                       @"User-Agent": kUA}
                body:nil timeout:10
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *err) {
        if (st == 200 && [json isKindOfClass:[NSDictionary class]] && Str(json[@"client_token"])) {
            s.clientToken = Str(json[@"client_token"]);
            double cl = Num(json[@"expires_in"]);
            s.clientTokenExpiresAt = cl > 0 ? Now() + cl : 0;
            [self saveSession];
            GFLog(@"Da lay client_token moi (han %.0f phut)", (s.clientTokenExpiresAt - Now()) / 60);
        } else {
            GFLog(@"Khong lay duoc client_token moi: HTTP %ld", (long)st);
        }
        done();
    }];
}

- (void)refreshIfNeeded:(void (^)(BOOL, NSString *))done {
    GFNSession *s = self.session;
    if (!s) { done(NO, @"Chua dang nhap"); return; }
    NSTimeInterval exp = SessionExpiry(s);
    if (exp == 0 || exp - Now() > 600) {
        [self ensureClientToken:s done:^{ done(YES, nil); }];
        return;
    }
    GFLog(@"Token sap het han (con %.0f giay), dang lam moi...", exp - Now());
    NSMutableArray *errors = [NSMutableArray array];

    void (^finish)(NSDictionary *) = ^(NSDictionary *payload) {
        [self applyRefresh:payload to:s];
        [self saveSession];
        GFLog(@"Da lam moi token (id_token %@)", Str(payload[@"id_token"]) ? @"moi" : @"giu nguyen");
        [self ensureClientToken:s done:^{ done(YES, nil); }];
    };
    void (^tryRefreshToken)(void) = ^{
        if (!s.refreshToken.length) {
            done(NO, errors.count ? [errors componentsJoinedByString:@" | "] : @"Het han va khong co co che lam moi - hay dang nhap lai");
            return;
        }
        [self tokenRequest:@{@"grant_type": @"refresh_token", @"refresh_token": s.refreshToken, @"client_id": kClientId}
                     label:@"refresh_token" completion:^(NSDictionary *payload, NSString *error) {
            if (payload) { finish(payload); return; }
            [errors addObject:error];
            done(NO, [errors componentsJoinedByString:@" | "]);
        }];
    };

    if (s.clientToken.length && s.clientTokenExpiresAt > Now() && s.userId.length) {
        [self tokenRequest:@{@"grant_type": @"urn:ietf:params:oauth:grant-type:client_token",
                             @"client_token": s.clientToken, @"client_id": kClientId, @"sub": s.userId}
                     label:@"client_token" completion:^(NSDictionary *payload, NSString *error) {
            if (payload) { finish(payload); return; }
            [errors addObject:error];
            tryRefreshToken();
        }];
    } else {
        [errors addObject:@"khong co client_token con han"];
        tryRefreshToken();
    }
}

@end

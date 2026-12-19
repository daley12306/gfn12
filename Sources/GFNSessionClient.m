#import "GFNSessionClient.h"
#import "GFNAuth.h"
#import "GFNHTTP.h"
#import "GFLog.h"
#import "GFNZones.h"

static NSString * const kLcarsClientId = @"ec7e38d4-03af-4b58-b131-cfb0495903ab";
static NSString * const kClientVersion = @"2.0.88.129";
static NSString * const kBrowserUA = @"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36 NVIDIACEFClient/HEAD/debb5919f6 GFN-PC/2.0.88.129";
static NSString * const kDefaultBase = @"https://prod.cloudmatchbeta.nvidiagrid.net/";

static NSString *Str(id v) { return [v isKindOfClass:[NSString class]] ? v : nil; }
static long long Int(id v) {
    if ([v isKindOfClass:[NSNumber class]]) return [v longLongValue];
    if ([v isKindOfClass:[NSString class]]) return [v longLongValue];
    return 0;
}
static NSString *FirstString(id v) {
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    if ([v isKindOfClass:[NSArray class]] && [v count]) return FirstString([v firstObject]);
    return nil;
}

@interface GFNSessionClient () {
    NSInteger _attempt;
    NSString *_base;
    NSString *_appId;
    NSString *_clientId;   // moi phien native dung mot nv-client-id rieng (UUID), poll/dung phai dung lai
}
@property (nonatomic, copy, readwrite) NSString *activeSessionId;
@end

@implementation GFNSessionClient

+ (instancetype)shared {
    static GFNSessionClient *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GFNSessionClient alloc] init]; });
    return s;
}

- (NSString *)docPath:(NSString *)name {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:name];
}

- (void)saveActive {
    if (!self.activeSessionId) {
        [[NSFileManager defaultManager] removeItemAtPath:[self docPath:@"active_session.json"] error:nil];
        return;
    }
    NSDictionary *d = @{@"sessionId": self.activeSessionId, @"base": _base ?: kDefaultBase, @"appId": _appId ?: @"", @"clientId": _clientId ?: @""};
    [[NSJSONSerialization dataWithJSONObject:d options:0 error:nil] writeToFile:[self docPath:@"active_session.json"] atomically:YES];
}

- (void)loadSaved {
    NSData *data = [NSData dataWithContentsOfFile:[self docPath:@"active_session.json"]];
    if (!data) return;
    NSDictionary *d = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([d isKindOfClass:[NSDictionary class]] && Str(d[@"sessionId"])) {
        self.activeSessionId = d[@"sessionId"];
        _base = Str(d[@"base"]) ?: kDefaultBase;
        _appId = Str(d[@"appId"]);
        _clientId = Str(d[@"clientId"]).length ? Str(d[@"clientId"]) : nil;
        GFLog(@"Con phien chua dung tu lan truoc: %@", self.activeSessionId);
    }
}

#pragma mark - Header / body

- (NSDictionary *)headersWithOrigin:(BOOL)origin {
    GFNSession *s = [GFNAuth shared].session;
    NSString *token = [s sessionToken];
    NSMutableDictionary *h = [@{@"User-Agent": kBrowserUA,
                                @"Authorization": [@"GFNJWT " stringByAppendingString:token ?: @""],
                                @"Content-Type": @"application/json",
                                @"Accept": @"application/json",
                                @"nv-browser-type": @"CHROME",
                                @"nv-client-id": _clientId ?: kLcarsClientId,
                                @"nv-client-streamer": @"NVIDIA-CLASSIC",
                                @"nv-client-type": @"NATIVE",
                                @"nv-client-version": kClientVersion,
                                @"nv-device-make": @"APPLE",
                                @"nv-device-model": @"iOS",
                                @"nv-device-os": @"WINDOWS",
                                @"nv-device-type": @"DESKTOP",
                                @"x-device-id": [GFNAuth shared].deviceId} mutableCopy];
    if (origin) h[@"Origin"] = @"https://play.geforcenow.com";
    return h;
}

- (NSDictionary *)headers { return [self headersWithOrigin:NO]; }

// Yeu cau phien dang NVST (native): can streamerVersion 14 + secureRTSPSupported de may chu cap
// endpoint RTSPS. Chi H.264 SDR 8-bit (iPad mini 3 / A7 khong giai ma cung HEVC).
- (NSDictionary *)bodyForApp:(NSString *)appId title:(NSString *)title {
    int w = 1280, h = 720, fps = 60;
    NSArray *meta = @[@{@"key": @"SubSessionId", @"value": [[NSUUID UUID] UUIDString]},
                      @{@"key": @"wssignaling", @"value": @"1"},
                      @{@"key": @"networkType", @"value": @"Unknown"},
                      @{@"key": @"ClientImeSupport", @"value": @"0"},
                      @{@"key": @"clientPhysicalResolution",
                        @"value": [NSString stringWithFormat:@"{\"horizontalPixels\":%d,\"verticalPixels\":%d}", w, h]},
                      @{@"key": @"surroundAudioInfo", @"value": @"2"}];
    NSDictionary *features = @{@"reflex": @NO, @"bitDepth": @0, @"trueHdr": @NO, @"enabledL4S": @NO,
                               @"supportedHidDevices": @0, @"profile": @0, @"fallbackToLogicalResolution": @NO,
                               @"chromaFormat": @0, @"prefilterMode": @0, @"prefilterSharpness": @0,
                               @"prefilterNoiseReduction": @0, @"hudStreamingMode": @0};
    NSDictionary *monitor = @{@"monitorId": @0, @"positionX": @0, @"positionY": @0,
                              @"widthInPixels": @(w), @"heightInPixels": @(h), @"framesPerSecond": @(fps),
                              @"sdrHdrMode": @0, @"displayData": [NSNull null],
                              @"hdr10PlusGamingData": [NSNull null], @"dpi": @100};
    NSDictionary *req = @{@"appId": @([appId longLongValue]),
                          @"internalTitle": title ?: [NSNull null],
                          @"availableSupportedControllers": @[@2],
                          @"networkTestSessionId": [NSNull null], @"parentSessionId": [NSNull null],
                          @"clientIdentification": @"GFN-PC", @"deviceHashId": [GFNAuth shared].deviceId,
                          @"clientVersion": @"30.0", @"sdkVersion": @"2.0", @"streamerVersion": @"14",
                          @"clientPlatformName": @"windows",
                          @"clientRequestMonitorSettings": @[monitor],
                          @"useOps": @YES, @"audioMode": @2, @"metaData": meta, @"sdrHdrMode": @0,
                          @"clientDisplayHdrCapabilities": [NSNull null], @"surroundAudioInfo": @0,
                          @"remoteControllersBitmap": @1,
                          @"clientTimezoneOffset": @((long long)[[NSTimeZone localTimeZone] secondsFromGMT] * 1000),
                          @"enhancedStreamMode": @0, @"requestedAudioFormat": @0, @"transport": [NSNull null],
                          @"appLaunchMode": @2, @"secureRTSPSupported": @YES, @"partnerCustomData": @"",
                          @"accountLinked": @YES, @"enablePersistingInGameSettings": @YES, @"userAge": @26,
                          @"requestedStreamingFeatures": features};
    return @{@"sessionRequestData": req};
}

#pragma mark - Tao phien

- (void)fail:(NSString *)msg {
    GFLog(@"%@", msg);
    if (self.onFailed) self.onFailed(msg);
}

- (void)startWithAppId:(NSString *)appId title:(NSString *)title {
    GFNAuth *auth = [GFNAuth shared];
    if (!auth.session) { [self fail:@"Chua dang nhap"]; return; }
    if (self.activeSessionId) { [self fail:@"Dang co phien chua dung - bam 'Dung phien' truoc"]; return; }
    _attempt++;
    NSInteger attempt = _attempt;
    [auth refreshIfNeeded:^(BOOL ok, NSString *err) {
        if (!ok) { [self fail:err ?: @"Token het han"]; return; }
        self->_clientId = [[NSUUID UUID] UUIDString];
        NSString *zoneBase = [GFNZones preferredBaseURL];
        NSString *base = zoneBase ?: auth.session.provider[@"streamingServiceUrl"] ?: kDefaultBase;
        if (zoneBase) GFLog(@"Dung may chu da chon: %@", [GFNZones preferredZoneId]);
        if (![base hasSuffix:@"/"]) base = [base stringByAppendingString:@"/"];
        self->_base = base;
        self->_appId = appId;
        NSString *url = [base stringByAppendingString:@"v2/session?keyboardLayout=en-US&languageCode=en_US"];
        NSData *body = [NSJSONSerialization dataWithJSONObject:[self bodyForApp:appId title:title] options:0 error:nil];
        GFLog(@"POST %@v2/session (app %@)", base, appId);
        [GFNHTTP request:@"POST" url:url headers:[self headersWithOrigin:YES] body:body timeout:30
              completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *error) {
            if (attempt != self->_attempt) return;
            if (error) { [self fail:[NSString stringWithFormat:@"Loi mang: %@", error.localizedDescription]]; return; }
            NSDictionary *p = [json isKindOfClass:[NSDictionary class]] ? json : @{};
            NSDictionary *rs = [p[@"requestStatus"] isKindOfClass:[NSDictionary class]] ? p[@"requestStatus"] : @{};
            NSDictionary *sess = [p[@"session"] isKindOfClass:[NSDictionary class]] ? p[@"session"] : nil;
            NSString *sid = Str(sess[@"sessionId"]);
            if (st < 200 || st >= 300 || !sid.length || Int(rs[@"statusCode"]) != 1) {
                NSString *desc = Str(rs[@"statusDescription"]) ?: [GFNHTTP snippet:raw max:200];
                NSString *hint = [desc hasPrefix:@"ENTITLEMENT"]
                    ? @"\nCo the tai khoan chua so huu/lien ket game nay hoac goi dich vu khong du quyen - thu game mien phi."
                    : @"";
                [self fail:[NSString stringWithFormat:@"Tao phien that bai: HTTP %ld, statusCode %lld, %@ (unifiedErrorCode %@)%@",
                            (long)st, Int(rs[@"statusCode"]), desc, rs[@"unifiedErrorCode"] ?: @"-", hint]];
                return;
            }
            self.activeSessionId = sid;
            [self saveActive];
            GFLog(@"Da tao phien %@", sid);
            [self handlePayload:p attempt:attempt];
        }];
    }];
}

#pragma mark - Theo doi

- (NSString *)controlBaseFromSession:(NSDictionary *)sess {
    NSDictionary *ci = [sess[@"sessionControlInfo"] isKindOfClass:[NSDictionary class]] ? sess[@"sessionControlInfo"] : nil;
    NSString *host = FirstString(ci[@"ip"]);
    long long port = ci[@"port"] ? Int(ci[@"port"]) : 443;
    if (host.length && port == 443 &&
        ([host hasSuffix:@".nvidiagrid.net"] || [host hasSuffix:@".geforcenow.com"])) {
        return [NSString stringWithFormat:@"https://%@/", host];
    }
    return nil;
}

// Don gian hoa select_webrtc_endpoint cua OpenNOW
- (NSString *)signalingURLFromConnections:(NSArray *)conns {
    NSMutableArray *ordered = [NSMutableArray array];
    for (NSDictionary *c in conns) {
        if (![c isKindOfClass:[NSDictionary class]]) continue;
        NSString *res = Str(c[@"resourcePath"]) ?: @"";
        long long usage = Int(c[@"usage"]), proto = Int(c[@"appLevelProtocol"]);
        BOOL rtsp = [res hasPrefix:@"rtsp://"] || [res hasPrefix:@"rtsps://"];
        if ([res hasPrefix:@"wss://"] || [res hasPrefix:@"https://"] ||
            (usage == 14 && proto != 1 && proto != 6 && !rtsp)) [ordered addObject:c];
    }
    for (NSDictionary *c in conns) if ([c isKindOfClass:[NSDictionary class]] && Int(c[@"usage"]) == 14) [ordered addObject:c];
    for (NSDictionary *c in conns) if ([c isKindOfClass:[NSDictionary class]] && Int(c[@"usage"]) == 16) [ordered addObject:c];
    for (NSDictionary *c in ordered) {
        long long usage = Int(c[@"usage"]);
        if (usage != 14 && usage != 16) continue;
        NSString *res = Str(c[@"resourcePath"]); if (!res.length) res = @"/nvst/";
        NSString *ip = FirstString(c[@"ip"]);
        BOOL native = usage == 16 || Int(c[@"appLevelProtocol"]) == 1 || Int(c[@"appLevelProtocol"]) == 6;
        if ([res hasPrefix:@"rtsp://"] || [res hasPrefix:@"rtsps://"]) {
            NSString *rest = [res substringFromIndex:[res rangeOfString:@"://"].location + 3];
            NSString *hostport = [rest componentsSeparatedByString:@"/"].firstObject;
            NSString *host = [hostport componentsSeparatedByString:@":"].firstObject;
            if (host.length) return [NSString stringWithFormat:@"wss://%@/nvst/", host];
        } else if ([res hasPrefix:@"wss://"] || [res hasPrefix:@"https://"]) {
            NSString *rest = [res substringFromIndex:[res rangeOfString:@"://"].location + 3];
            return [@"wss://" stringByAppendingString:rest];
        } else if ([res hasPrefix:@"/"] && ip.length) {
            NSString *portPart = (!native && c[@"port"] && Int(c[@"port"]) > 0)
                ? [NSString stringWithFormat:@":%lld", Int(c[@"port"])] : @"";
            return [NSString stringWithFormat:@"wss://%@%@%@", ip, portPart, res];
        }
    }
    return nil;
}

// Endpoint RTSPS (dieu khien NVST): muc co tag tren cong 322 truoc, roi muc khong tag cong 322, roi cong khac.
- (NSArray<NSString *> *)rtspsEndpointsFromConnections:(NSArray *)conns fallbackHost:(NSString *)fallbackHost {
    NSMutableArray *preferred = [NSMutableArray array], *untagged = [NSMutableArray array], *other = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *c in conns) {
        if (![c isKindOfClass:[NSDictionary class]]) continue;
        NSString *res = Str(c[@"resourcePath"]) ?: @"";
        NSString *low = res.lowercaseString;
        if ([low hasPrefix:@"rtsps://"] || [low hasPrefix:@"rtsp://"]) {
            if (![seen containsObject:res]) { [seen addObject:res]; [preferred addObject:res]; }
            continue;
        }
        BOOL tagged = Int(c[@"usage"]) == 16 || Int(c[@"appLevelProtocol"]) == 6;
        long long port = Int(c[@"port"]);
        if (!(tagged || port == 322) || port <= 0) continue;
        NSString *ip = FirstString(c[@"ip"]);
        NSString *host = [ip isEqualToString:@"0.0.0.0"] ? fallbackHost : (ip.length ? ip : fallbackHost);
        if (!host.length) continue;
        NSString *ep = [NSString stringWithFormat:@"rtsps://%@:%lld", host, port];
        if ([seen containsObject:ep]) continue;
        [seen addObject:ep];
        if (tagged && port == 322) [preferred addObject:ep];
        else if (tagged) [other addObject:ep];
        else [untagged addObject:ep];
    }
    return [[preferred arrayByAddingObjectsFromArray:untagged] arrayByAddingObjectsFromArray:other];
}

- (void)handlePayload:(NSDictionary *)p attempt:(NSInteger)attempt {
    NSDictionary *sess = [p[@"session"] isKindOfClass:[NSDictionary class]] ? p[@"session"] : @{};
    // Luu ban day du de debug (co the chua thong tin nhay cam - dung gui cong khai)
    [[NSJSONSerialization dataWithJSONObject:p options:NSJSONWritingPrettyPrinted error:nil]
        writeToFile:[self docPath:@"last_session.json"] atomically:YES];

    long long status = Int(sess[@"status"]);
    long long queue = 0;
    for (id c in @[sess[@"seatSetupInfo"][@"queuePosition"] ?: @0, sess[@"queuePosition"] ?: @0,
                   sess[@"sessionProgress"][@"queuePosition"] ?: @0, sess[@"progressInfo"][@"queuePosition"] ?: @0]) {
        if (Int(c) > 0) { queue = Int(c); break; }
    }
    NSString *phase = status == 1 ? @"preparing" : status == 2 ? @"ready" : status == 3 ? @"streaming"
                    : (status == 4 || status == 5) ? @"paused" : status == 6 ? @"resuming" : status == 7 ? @"finished"
                    : status > 3 ? @"failed" : @"requesting";
    NSArray *conns = [sess[@"connectionInfo"] isKindOfClass:[NSArray class]] ? sess[@"connectionInfo"] : @[];
    NSString *sigUrl = [self signalingURLFromConnections:conns];
    NSArray *ice = sess[@"iceServerConfiguration"][@"iceServers"];
    NSArray<NSString *> *rtsps = [self rtspsEndpointsFromConnections:conns fallbackHost:FirstString(sess[@"sessionControlInfo"][@"ip"])];
    NSString *ctrl = [self controlBaseFromSession:sess];
    if (ctrl) _base = ctrl;

    NSDictionary *info = @{@"phase": phase, @"status": @(status), @"queuePosition": @(queue),
                           @"signalingUrl": sigUrl ?: @"", @"serverIp": FirstString(sess[@"sessionControlInfo"][@"ip"]) ?: @"",
                           @"iceServerCount": @([ice isKindOfClass:[NSArray class]] ? ice.count : 0),
                           @"connectionCount": @(conns.count), @"rtspsEndpoints": rtsps};
    GFLog(@"Phien: status=%lld (%@) hang cho=%lld signaling=%@", status, phase, queue, sigUrl ?: @"(chua co)");
    if (self.onUpdate) self.onUpdate(info);

    if (status == 2 || status == 3) {
        GFLog(@"Phien da san sang. RTSPS endpoints (%lu): %@", (unsigned long)rtsps.count, rtsps.count ? [rtsps componentsJoinedByString:@", "] : @"(khong co - may chu chua cap che do native)");
        GFLog(@"Tom tat ket noi:");
        for (NSDictionary *c in conns) {
            if (![c isKindOfClass:[NSDictionary class]]) continue;
            GFLog(@"  usage=%@ proto=%@ port=%@ ip=%@ path=%@", c[@"usage"], c[@"appLevelProtocol"], c[@"port"],
                  FirstString(c[@"ip"]) ?: @"-", Str(c[@"resourcePath"]) ?: @"-");
        }
        return;   // dung poll; moc 2b se ket noi signaling/WebRTC
    }
    if (status == 7 || status > 5) {
        self.activeSessionId = nil; [self saveActive];
        [self fail:@"Phien da ket thuc hoac that bai tren may chu"];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self pollWithAttempt:attempt];
    });
}

- (void)pollWithAttempt:(NSInteger)attempt {
    if (attempt != _attempt || !self.activeSessionId) return;
    NSString *url = [NSString stringWithFormat:@"%@v2/session/%@", _base ?: kDefaultBase, self.activeSessionId];
    [GFNHTTP request:@"GET" url:url headers:[self headers] body:nil timeout:15
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *error) {
        if (attempt != self->_attempt) return;
        if (error || st >= 500) {   // loi tam thoi: thu lai
            GFLog(@"Poll tam loi (%ld %@), thu lai", (long)st, error.localizedDescription ?: @"");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self pollWithAttempt:attempt];
            });
            return;
        }
        if (st == 404) { self.activeSessionId = nil; [self saveActive]; [self fail:@"Phien khong con ton tai (404)"]; return; }
        if (st != 200 || ![json isKindOfClass:[NSDictionary class]]) {
            [self fail:[NSString stringWithFormat:@"Poll that bai: HTTP %ld %@", (long)st, [GFNHTTP snippet:raw max:200]]];
            return;
        }
        [self handlePayload:json attempt:attempt];
    }];
}

#pragma mark - Dung phien

- (void)stop:(void (^)(NSString *))done {
    NSString *sid = self.activeSessionId;
    if (!sid) { done(@"Khong co phien nao dang chay"); return; }
    _attempt++;   // huy poll
    NSString *url = [NSString stringWithFormat:@"%@v2/session/%@", _base ?: kDefaultBase, sid];
    GFLog(@"DELETE %@", url);
    [GFNHTTP request:@"DELETE" url:url headers:[self headers] body:nil timeout:15
          completion:^(NSInteger st, NSDictionary *h, id json, NSData *raw, NSError *error) {
        if (error) { done([NSString stringWithFormat:@"Loi mang khi dung phien: %@", error.localizedDescription]); return; }
        if (st == 404 || st == 204 || (st >= 200 && st < 300)) {
            self.activeSessionId = nil;
            [self saveActive];
            GFLog(@"Da dung phien (HTTP %ld)", (long)st);
            done(nil);
        } else {
            done([NSString stringWithFormat:@"Dung phien that bai: HTTP %ld %@", (long)st, [GFNHTTP snippet:raw max:200]]);
        }
    }];
}

@end

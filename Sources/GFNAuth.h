#import <Foundation/Foundation.h>

@interface GFNSession : NSObject
@property (nonatomic, copy) NSString *accessToken;
@property (nonatomic, copy) NSString *refreshToken;
@property (nonatomic, copy) NSString *idToken;
@property (nonatomic, copy) NSString *clientToken;
@property (nonatomic, assign) NSTimeInterval expiresAt;       // unix seconds (access token)
@property (nonatomic, assign) NSTimeInterval idTokenExpiresAt;
@property (nonatomic, assign) NSTimeInterval clientTokenExpiresAt;
@property (nonatomic, copy) NSDictionary *provider;           // idpId, code, displayName, streamingServiceUrl
@property (nonatomic, copy) NSString *userId;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, copy) NSString *email;
- (NSString *)sessionToken;   // id_token neu con han, nguoc lai access_token
- (NSDictionary *)toDictionary;
+ (instancetype)fromDictionary:(NSDictionary *)d;
@end

@interface GFNAuth : NSObject
+ (instancetype)shared;

@property (nonatomic, readonly) GFNSession *session;
@property (nonatomic, readonly, copy) NSString *deviceId;

// Dang nhap bang device code. info: userCode, verificationUri, verificationUriComplete, expiresIn
- (void)startDeviceLogin:(void (^)(NSDictionary *info, NSString *error))started;
- (void)cancelDeviceLogin;
@property (nonatomic, copy) void (^onProgress)(NSString *message);
@property (nonatomic, copy) void (^onFinished)(GFNSession *session, NSString *error);

- (void)loadSavedSession;
- (void)refreshIfNeeded:(void (^)(BOOL ok, NSString *error))done;
- (void)logout;
@end

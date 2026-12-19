#import <Foundation/Foundation.h>

// Mo / theo doi / dung phien choi qua CloudMatch (che do WebRTC giong trinh duyet).
// Moc 2a: chi tao phien va cho den khi san sang, chua stream.
@interface GFNSessionClient : NSObject
+ (instancetype)shared;

@property (nonatomic, copy, readonly) NSString *activeSessionId;
// info: phase, status, queuePosition, signalingUrl, serverIp, iceServerCount
@property (nonatomic, copy) void (^onUpdate)(NSDictionary *info);
@property (nonatomic, copy) void (^onFailed)(NSString *error);

- (void)loadSaved;
- (void)startWithAppId:(NSString *)appId title:(NSString *)title;
- (void)stop:(void (^)(NSString *error))done;   // error = nil neu thanh cong
@end

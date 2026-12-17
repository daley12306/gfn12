#import <Foundation/Foundation.h>

// status = 0 neu loi mang. json = NSDictionary/NSArray neu body la JSON hop le.
typedef void (^GFNHTTPCompletion)(NSInteger status, NSDictionary *headers, id json, NSData *raw, NSError *error);

@interface GFNHTTP : NSObject
+ (NSString *)formEncode:(NSDictionary<NSString *, NSString *> *)params;
// Callback luon chay tren main queue.
+ (void)request:(NSString *)method
            url:(NSString *)url
        headers:(NSDictionary<NSString *, NSString *> *)headers
           body:(NSData *)body
        timeout:(NSTimeInterval)timeout
     completion:(GFNHTTPCompletion)completion;
+ (NSString *)snippet:(NSData *)raw max:(NSUInteger)max;
@end

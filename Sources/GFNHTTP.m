#import "GFNHTTP.h"

@implementation GFNHTTP

+ (NSString *)formEncode:(NSDictionary<NSString *, NSString *> *)params {
    static NSCharacterSet *allowed;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        allowed = [NSCharacterSet characterSetWithCharactersInString:
                   @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
    });
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *key in [params.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *k = [key stringByAddingPercentEncodingWithAllowedCharacters:allowed];
        NSString *v = [params[key] stringByAddingPercentEncodingWithAllowedCharacters:allowed];
        [parts addObject:[NSString stringWithFormat:@"%@=%@", k, v]];
    }
    return [parts componentsJoinedByString:@"&"];
}

+ (void)request:(NSString *)method
            url:(NSString *)url
        headers:(NSDictionary<NSString *, NSString *> *)headers
           body:(NSData *)body
        timeout:(NSTimeInterval)timeout
     completion:(GFNHTTPCompletion)completion {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    req.HTTPMethod = method;
    req.timeoutInterval = timeout;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
        [req setValue:v forHTTPHeaderField:k];
    }];
    if (body) req.HTTPBody = body;

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            NSInteger status = 0;
            NSDictionary *hdrs = @{};
            if ([resp isKindOfClass:[NSHTTPURLResponse class]]) {
                status = ((NSHTTPURLResponse *)resp).statusCode;
                hdrs = ((NSHTTPURLResponse *)resp).allHeaderFields ?: @{};
            }
            id json = nil;
            if (data.length) {
                json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(status, hdrs, json, data, err);
            });
        }];
    [task resume];
}

+ (NSString *)snippet:(NSData *)raw max:(NSUInteger)max {
    if (!raw.length) return @"";
    NSString *s = [[NSString alloc] initWithData:raw encoding:NSUTF8StringEncoding] ?: @"(binary)";
    return s.length > max ? [s substringToIndex:max] : s;
}

@end

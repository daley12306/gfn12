#import <Foundation/Foundation.h>

// Chon may chu (zone). zone: zoneId, region, queue (NSNumber, -1 neu khong ro), etaMs (NSNumber hoac NSNull), baseUrl
@interface GFNZones : NSObject
+ (void)fetchZones:(void (^)(NSArray<NSDictionary *> *zones, NSString *source, NSString *error))completion;

+ (NSString *)preferredZoneId;          // nil = tu dong
+ (NSString *)preferredBaseURL;         // https://np-xxx-01.cloudmatchbeta.nvidiagrid.net/ hoac nil
+ (void)setPreferredZoneId:(NSString *)zoneId;
+ (NSString *)baseURLForZone:(NSString *)zoneId;   // nil neu zone id khong hop le
@end

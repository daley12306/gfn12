#import <Foundation/Foundation.h>

// Moi game: id, title, store (variant dau tien), variantId, art (URL anh bia hoac "")
@interface GFNCatalog : NSObject
+ (void)fetchGames:(void (^)(NSArray<NSDictionary *> *games, NSString *error))completion;
@end

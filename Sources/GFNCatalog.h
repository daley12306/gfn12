#import <Foundation/Foundation.h>

// Moi game: id, title, store (variant dau tien), variantId, art (URL anh bia hoac "")
@interface GFNCatalog : NSObject
+ (void)fetchGames:(void (^)(NSArray<NSDictionary *> *games, NSString *error))completion;
// Thu vien game ban so huu (can dang nhap). variantId = ID dung de mo phien (variant da chon/da so huu).
+ (void)fetchLibrary:(void (^)(NSArray<NSDictionary *> *games, NSString *error))completion;
@end

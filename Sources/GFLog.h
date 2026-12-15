#import <Foundation/Foundation.h>

// Log don gian: ghi ra man hinh (qua notification) va file Documents/gfn12.log
extern NSString * const GFLogDidAppendNotification;

void GFLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *GFLogFilePath(void);

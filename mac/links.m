// Keeps the link of an invitation that the person opens in a different app.
#import <Cocoa/Cocoa.h>

static NSData *last;

@interface BloodshelfLinks : NSObject
@end
@implementation BloodshelfLinks
- (void)open:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    (void)reply;
    last = [[event paramDescriptorForKeyword:keyDirectObject].stringValue dataUsingEncoding:NSUTF8StringEncoding];
}
@end

// macOS gives the link that started the app when the window opens, thus this comes before the window.
void media_links_start(void) {
    static BloodshelfLinks *links;
    links = [BloodshelfLinks new];
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:links andSelector:@selector(open:reply:)
                                                   forEventClass:kInternetEventClass andEventID:kAEGetURL];
}

// The result is the size of the link. 0 is no new link.
uint64_t media_links_next(uint8_t *out, size_t length) {
    NSData *link = last;
    last = nil;
    if (!link || link.length > length) return 0;
    [link getBytes:out length:link.length];
    return link.length;
}

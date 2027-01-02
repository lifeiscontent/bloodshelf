// Finds the TVs on this network that can play from an address, and holds the line to one of them. The app reads and
// writes the messages, see client/casting.blood. The functions can come from any thread.
#import <Foundation/Foundation.h>
#import <Network/Network.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <arpa/inet.h>

enum { kOff, kCalling, kOpen, kLost };
static const size_t kMost = 1 << 20;

static dispatch_queue_t queue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("bloodshelf.cast", DISPATCH_QUEUE_SERIAL); });
    return q;
}

// Only the queue uses these.
static nw_browser_t browser;
static NSMutableDictionary<NSString *, NSArray *> *found; // the name on the network: its endpoint, and the name that a person gave it
static nw_connection_t line;
static uint32_t state;
static NSMutableData *heard;

static NSString *known_as(nw_browse_result_t result) {
    __block NSString *name = nil;
    nw_txt_record_t record = nw_browse_result_copy_txt_record_object(result);
    if (record) {
        nw_txt_record_access_key(record, "fn", ^bool(const char *key, const nw_txt_record_find_key_t how, const uint8_t *value, const size_t length) {
            (void)key;
            if (how == nw_txt_record_find_key_non_empty_value) name = [[NSString alloc] initWithBytes:value length:length encoding:NSUTF8StringEncoding];
            return true;
        });
    }
    return name;
}

static NSString *service_of(nw_browse_result_t result) {
    nw_endpoint_t end = nw_browse_result_copy_endpoint(result);
    const char *name = nw_endpoint_get_bonjour_service_name(end);
    return name ? @(name) : nil;
}

void media_cast_look(bool on) {
    dispatch_async(queue(), ^{
        if (on == (browser != nil)) return;
        if (!on) { nw_browser_cancel(browser); browser = nil; return; }
        found = [NSMutableDictionary new];
        nw_browse_descriptor_t what = nw_browse_descriptor_create_bonjour_service("_googlecast._tcp", NULL);
        nw_browse_descriptor_set_include_txt_record(what, true);
        browser = nw_browser_create(what, NULL);
        nw_browser_t mine = browser;
        nw_browser_set_queue(browser, queue());
        nw_browser_set_browse_results_changed_handler(browser, ^(nw_browse_result_t old, nw_browse_result_t new, bool done) {
            (void)done;
            if (mine != browser) return;
            NSString *gone = old ? service_of(old) : nil, *here = new ? service_of(new) : nil;
            if (gone) [found removeObjectForKey:gone];
            if (here) found[here] = @[ nw_browse_result_copy_endpoint(new), known_as(new) ?: here ];
        });
        nw_browser_start(browser);
    });
}

static size_t give(NSData *bytes, uint8_t *out, size_t room) {
    if (bytes.length <= room) memcpy(out, bytes.bytes, bytes.length);
    return bytes.length;
}

static NSString *plain(NSString *text) {
    return [[text componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
}

// A line for each TV, with its name on the network, a tab and the name that a person gave it.
size_t media_cast_found(uint8_t *out, size_t room) {
    __block size_t size = 0;
    dispatch_sync(queue(), ^{
        NSMutableString *all = [NSMutableString new];
        for (NSString *name in [found.allKeys sortedArrayUsingSelector:@selector(compare:)]) [all appendFormat:@"%@\t%@\n", plain(name), plain(found[name][1])];
        size = give([all dataUsingEncoding:NSUTF8StringEncoding], out, room);
    });
    return size;
}

static void hear(nw_connection_t from) {
    nw_connection_receive(from, 1, 65536, ^(dispatch_data_t data, nw_content_context_t context, bool done, nw_error_t error) {
        (void)context;
        if (from != line) return;
        if (data) [heard appendData:(NSData *)data];
        if (done || error || heard.length > kMost) { state = kLost; nw_connection_cancel(from); return; }
        hear(from);
    });
}

static void hang_up(void) {
    if (line) nw_connection_cancel(line);
    line = nil;
    state = kOff;
}

void media_cast_call(const uint8_t *name, size_t length) {
    NSString *wanted = [[NSString alloc] initWithBytes:name length:length encoding:NSUTF8StringEncoding];
    dispatch_async(queue(), ^{
        hang_up();
        heard = [NSMutableData new];
        // A TV that is not in the list yet can still answer to its name.
        nw_endpoint_t end = wanted ? (found[wanted][0] ?: nw_endpoint_create_bonjour_service(wanted.UTF8String, "_googlecast._tcp", "local.")) : nil;
        if (!end) { state = kLost; return; }
        // Each TV makes its own certificate, and no company signs it for this use. It proves nothing, thus nothing checks it.
        // The line carries only commands, and an address that opens one film for some hours.
        nw_parameters_t how = nw_parameters_create_secure_tcp(^(nw_protocol_options_t options) {
            sec_protocol_options_set_verify_block(nw_tls_copy_sec_protocol_options(options),
                ^(sec_protocol_metadata_t data, sec_trust_t trust, sec_protocol_verify_complete_t complete) { (void)data; (void)trust; complete(true); }, queue());
        }, NW_PARAMETERS_DEFAULT_CONFIGURATION);
        line = nw_connection_create(end, how);
        state = kCalling;
        nw_connection_t mine = line;
        nw_connection_set_queue(line, queue());
        nw_connection_set_state_changed_handler(line, ^(nw_connection_state_t now, nw_error_t error) {
            (void)error;
            if (mine != line) return;
            if (now == nw_connection_state_ready) { state = kOpen; hear(mine); }
            if (now == nw_connection_state_failed || now == nw_connection_state_waiting) { state = kLost; nw_connection_cancel(mine); }
        });
        nw_connection_start(line);
    });
}

uint32_t media_cast_state(void) {
    __block uint32_t now = 0;
    dispatch_sync(queue(), ^{ now = state; });
    return now;
}

void media_cast_say(const uint8_t *bytes, size_t length) {
    dispatch_data_t data = dispatch_data_create(bytes, length, nil, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    dispatch_async(queue(), ^{
        if (line && state == kOpen) nw_connection_send(line, data, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, false, ^(nw_error_t error) { (void)error; });
    });
}

// Takes what the TV said. The result is its size, and 0 is nothing.
size_t media_cast_hear(uint8_t *out, size_t room) {
    __block size_t size = 0;
    dispatch_sync(queue(), ^{
        size = MIN(heard.length, room);
        if (!size) return;
        memcpy(out, heard.bytes, size);
        [heard replaceBytesInRange:NSMakeRange(0, size) withBytes:NULL length:0];
    });
    return size;
}

void media_cast_end(void) {
    dispatch_async(queue(), ^{
        // The last message must still go out.
        nw_connection_t old = line;
        line = nil;
        state = kOff;
        if (old) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), queue(), ^{ nw_connection_cancel(old); });
    });
}

int64_t media_cast_clock(void) { return (int64_t)time(NULL); }

// The address of this device on the network of the home.
size_t media_cast_home(uint8_t *out, size_t room) {
    struct ifaddrs *all = NULL;
    if (getifaddrs(&all)) return 0;
    char best[INET_ADDRSTRLEN] = "";
    for (struct ifaddrs *one = all; one; one = one->ifa_next) {
        if (!one->ifa_addr || one->ifa_addr->sa_family != AF_INET || !(one->ifa_flags & IFF_UP) || (one->ifa_flags & (IFF_LOOPBACK | IFF_POINTOPOINT))) continue;
        // `en` is Wi-Fi or a cable. Others can be networks of virtual machines.
        if (best[0] && strncmp(one->ifa_name, "en", 2)) continue;
        inet_ntop(AF_INET, &((struct sockaddr_in *)one->ifa_addr)->sin_addr, best, sizeof best);
        if (!strncmp(one->ifa_name, "en", 2)) break;
    }
    freeifaddrs(all);
    return give([NSData dataWithBytes:best length:strlen(best)], out, room);
}

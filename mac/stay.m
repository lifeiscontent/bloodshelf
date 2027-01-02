// The server that goes on when the app is closed. macOS starts it with the Mac, and again after an error.
#import <Foundation/Foundation.h>
#import <ServiceManagement/ServiceManagement.h>

static SMAppService *agent(void) {
    return [SMAppService agentServiceWithPlistName:@"com.seriouslyseriousllc.bloodshelf.server.plist"];
}

// Stops the server, and waits for its end. Then its port is free.
static void stop(SMAppService *server) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [server unregisterWithCompletionHandler:^(NSError *error) { (void)error; dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
}

// Starts the server in the background, or stops it. With `again`, a server that runs starts again. The result is false
// when the person must first allow it in the settings of the system, which then open.
bool media_stay(bool on, bool again) {
    SMAppService *server = agent();
    bool runs = server.status == SMAppServiceStatusEnabled;
    if (runs && (!on || again)) stop(server);
    if (!on) return true;
    if (runs && !again) return true;
    NSError *error = nil;
    if ([server registerAndReturnError:&error]) return true;
    NSLog(@"Cannot keep the server on: %@", error);
    if (server.status == SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
    return false;
}

// The panel "Now Playing" of macOS, and the media keys.
#import <AppKit/AppKit.h>
#import <MediaPlayer/MediaPlayer.h>

// The numbers of the keys in `next_press` of panel.blood.
enum { KeyPlay = 1, KeyPause, KeyToggle, KeyNext, KeyBefore, KeyForward, KeyBack, KeyPlace };

static NSMutableArray<NSArray<NSNumber *> *> *presses;
static NSMutableDictionary *now;
static NSString *pictureAt;
static MPMediaItemArtwork *picture;

static void on(MPRemoteCommand *key, int number) {
    [key addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        if (!now) return MPRemoteCommandHandlerStatusNoActionableNowPlayingItem;
        double place = number == KeyPlace ? ((MPChangePlaybackPositionCommandEvent *)e).positionTime : 0;
        dispatch_async(dispatch_get_main_queue(), ^{ [presses addObject:@[@(number), @(place)]]; });
        return MPRemoteCommandHandlerStatusSuccess;
    }];
}

static void start(void) {
    presses = [NSMutableArray new];
    MPRemoteCommandCenter *keys = MPRemoteCommandCenter.sharedCommandCenter;
    on(keys.playCommand, KeyPlay);
    on(keys.pauseCommand, KeyPause);
    on(keys.togglePlayPauseCommand, KeyToggle);
    on(keys.nextTrackCommand, KeyNext);
    on(keys.previousTrackCommand, KeyBefore);
    on(keys.skipForwardCommand, KeyForward);
    on(keys.skipBackwardCommand, KeyBack);
    on(keys.changePlaybackPositionCommand, KeyPlace);
    keys.skipForwardCommand.preferredIntervals = @[@30];
    keys.skipBackwardCommand.preferredIntervals = @[@10];
}

// The cookie must not go to a different address.
@interface PanelStay : NSObject <NSURLSessionTaskDelegate>
@end
@implementation PanelStay
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))done { (void)session; (void)task; (void)response; (void)request; done(nil); }
@end

static void get(NSString *name, NSString *address, NSString *spare, NSString *cookie) {
    if (!address.length) return;
    static NSURLSession *network;
    if (!network) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        c.HTTPShouldSetCookies = NO;
        network = [NSURLSession sessionWithConfiguration:c delegate:[PanelStay new] delegateQueue:nil];
    }
    NSURL *url = [NSURL URLWithString:address];
    if (!url) return;
    NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:url];
    if (cookie.length) [ask setValue:cookie forHTTPHeaderField:@"Cookie"];
    [[network dataTaskWithRequest:ask completionHandler:^(NSData *data, NSURLResponse *head, NSError *error) {
        (void)head; (void)error;
        NSImage *image = data.length ? [[NSImage alloc] initWithData:data] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!now || ![pictureAt isEqualToString:name]) return;
            if (!image) { get(name, spare, nil, cookie); return; }
            picture = [[MPMediaItemArtwork alloc] initWithBoundsSize:image.size requestHandler:^NSImage *(CGSize size) { (void)size; return image; }];
            now[MPMediaItemPropertyArtwork] = picture;
            MPNowPlayingInfoCenter *center = MPNowPlayingInfoCenter.defaultCenter;
            // The clock went on while the picture came.
            NSNumber *place = center.nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime];
            if (place) now[MPNowPlayingInfoPropertyElapsedPlaybackTime] = place;
            center.nowPlayingInfo = now;
        });
    }] resume];
}

// `kind` is 0 for a film, 1 for a channel, and 2 for a song.
void media_panel_show(const uint8_t *text, size_t size, int64_t kind, double length, double place, bool plays) {
    if (!presses) start();
    NSArray<NSString *> *parts = [[[NSString alloc] initWithBytes:text length:size encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\x1f"];
    if (parts.count < 6) return;
    now = [@{
        MPMediaItemPropertyTitle: parts[3], MPMediaItemPropertyArtist: parts[4], MPMediaItemPropertyAlbumTitle: parts[5],
        MPNowPlayingInfoPropertyMediaType: @(kind == 2 ? MPNowPlayingInfoMediaTypeAudio : MPNowPlayingInfoMediaTypeVideo),
        MPNowPlayingInfoPropertyPlaybackRate: @(plays ? 1.0 : 0.0), MPNowPlayingInfoPropertyIsLiveStream: @(kind == 1)
    } mutableCopy];
    if (kind != 1) {
        now[MPMediaItemPropertyPlaybackDuration] = @(length);
        now[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(place);
    }
    if (![pictureAt isEqualToString:parts[0]]) {
        pictureAt = parts[0];
        picture = nil;
        get(parts[0], parts[0], parts[1], parts[2]);
    }
    if (picture) now[MPMediaItemPropertyArtwork] = picture;
    MPRemoteCommandCenter *keys = MPRemoteCommandCenter.sharedCommandCenter;
    keys.skipForwardCommand.enabled = keys.skipBackwardCommand.enabled = kind == 0;
    keys.changePlaybackPositionCommand.enabled = kind != 1;
    MPNowPlayingInfoCenter *center = MPNowPlayingInfoCenter.defaultCenter;
    center.nowPlayingInfo = now;
    // macOS does not find this out by itself.
    center.playbackState = plays ? MPNowPlayingPlaybackStatePlaying : MPNowPlayingPlaybackStatePaused;
}

void media_panel_hide(void) {
    now = nil;
    pictureAt = nil;
    picture = nil;
    [presses removeAllObjects];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
    MPNowPlayingInfoCenter.defaultCenter.playbackState = MPNowPlayingPlaybackStateStopped;
}

// The result is 0 when there is no new key.
int64_t media_panel_next(double *place) {
    NSArray<NSNumber *> *first = presses.firstObject;
    if (!first) return 0;
    [presses removeObjectAtIndex:0];
    *place = first[1].doubleValue;
    return first[0].longLongValue;
}

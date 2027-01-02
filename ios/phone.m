// Holds the pages of Blood in a window of UIKit, sends the questions to the server in other
// threads, and plays the films with the player of Apple.
//
// The adapter of Blood is a part of this file, because it has no fonts of its own yet: see
// `blood_ui_font` below.
#include "ios/BloodViewController.m"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>

// The events of main.blood.
enum { PhoneSpace = 1001, PhoneClosed, PhoneMoved, PhoneEnded, PhoneAnswer, PhoneTick, PhoneSong, PhoneHeard, PhoneWords, PhoneNext, PhoneFetched, PhoneLinked };
// The times between two reports of the position, in seconds.
static const double kReportEvery = 5, kTickEvery = 0.25;
// The time after which the person heard a song. A short song needs only its half.
static const double kHeardAfter = 15;

@class Player, Jukebox, Cuts, Fetcher;

@interface PagesController : UIViewController <AVPlayerViewControllerDelegate>
@property(nonatomic) BloodSurface *surface;
@property(nonatomic) NSOperationQueue *work;
// The events that came while the app was in the background.
@property(nonatomic) NSMutableArray<BOOL (^)(void)> *late;
@property(nonatomic) Player *player;
@property(nonatomic) Jukebox *music;
@property(nonatomic) BOOL small;
@property(nonatomic) UILabel *note;
@property(nonatomic) UIStackView *skips;
@property(nonatomic) Cuts *cuts;
- (void)closed;
- (void)putAway;
- (void)tell:(uint32_t)kind at:(int32_t)ms text:(NSData *)text;
- (void)tell:(uint32_t)kind at:(int32_t)a and:(int32_t)b text:(NSData *)text;
@end

@interface Player : AVPlayerViewController
@property(nonatomic, weak) PagesController *pages;
@property(nonatomic) id timer, quick;
@property(nonatomic) UIView *noKeyboard;
@end

@implementation Player
// The system shows the keyboard of the last search again when a menu of the player opens. With a view of its own in that
// place, the player has no keyboard.
- (BOOL)canBecomeFirstResponder { return YES; }
- (UIView *)inputView {
    if (!_noKeyboard) _noKeyboard = [UIView new];
    return _noKeyboard;
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self becomeFirstResponder];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed && !self.pages.small) [self.pages closed];
}
@end

static __weak PagesController *shown;

static int32_t milliseconds(CMTime t) {
    double s = CMTimeGetSeconds(t);
    return isfinite(s) && s > 0 ? (int32_t)MIN(s * 1000, INT32_MAX) : 0;
}

static NSURLSession *network(void);

// The directory of the downloads. The server has all of them, thus they do not go into the backup of the phone.
static NSURL *downloads(void) {
    static NSURL *place;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *home = [NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:nil];
        place = [home URLByAppendingPathComponent:@"Downloads" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:place withIntermediateDirectories:YES attributes:nil error:nil];
        [place setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    });
    return place;
}

// The app speaks with a TV.
static BOOL hurry;

// The media at `address`. The player sends the cookie with each request.
static AVURLAsset *asset_at(NSURL *address, NSString *cookie) {
    NSDictionary *options = nil;
    if (cookie.length) {
        NSArray *cookies = [NSHTTPCookie cookiesWithResponseHeaderFields:@{ @"Set-Cookie": cookie } forURL:address];
        options = @{ AVURLAssetHTTPCookiesKey: cookies };
    }
    return [AVURLAsset URLAssetWithURL:address options:options];
}

// A song of the queue, and its number there.
@interface SongItem : AVPlayerItem
@property(nonatomic) NSInteger number;
@end
@implementation SongItem
@end

// Plays the queue. The pages sleep while the screen is off, thus this goes to the next song itself, and it answers the
// buttons on the lock screen and on headphones.
@interface Jukebox : NSObject
@property(nonatomic, weak) PagesController *pages;
@property(nonatomic) NSArray<NSArray<NSString *> *> *songs;
@property(nonatomic) NSString *server, *cookie;
@property(nonatomic) AVQueuePlayer *player;
@property(nonatomic) NSInteger at;
// The same song can come two times, thus its number does not tell that a new one started.
@property(nonatomic, weak) SongItem *item;
// 0 is no repeat, 1 repeats all songs, and 2 repeats one song.
@property(nonatomic) NSInteger again;
// What the person wants. The player can also wait for the network.
@property(nonatomic) BOOL goes, over, heard, failed;
// A new queue comes, thus the place of the old one has no value.
@property(nonatomic) BOOL waits;
@property(nonatomic) NSString *coverOf;
@property(nonatomic) MPMediaItemArtwork *cover;
@end

@implementation Jukebox

- (instancetype)init {
    self = [super init];
    _songs = @[];
    _player = [AVQueuePlayer new];
    [_player addObserver:self forKeyPath:@"currentItem" options:0 context:nil];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(ended:) name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    [center addObserver:self selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
    [center addObserver:self selector:@selector(unplugged:) name:AVAudioSessionRouteChangeNotification object:nil];
    __weak typeof(self) me = self;
    [_player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(kTickEvery, 1000) queue:dispatch_get_main_queue() usingBlock:^(CMTime t) {
        (void)t;
        [me look];
    }];
    MPRemoteCommandCenter *keys = MPRemoteCommandCenter.sharedCommandCenter;
    [self on:keys.playCommand do:^(MPRemoteCommandEvent *e) { (void)e; [me go:YES to:-1]; }];
    [self on:keys.pauseCommand do:^(MPRemoteCommandEvent *e) { (void)e; [me go:NO to:-1]; }];
    [self on:keys.togglePlayPauseCommand do:^(MPRemoteCommandEvent *e) { (void)e; [me go:!me.goes to:-1]; }];
    [self on:keys.nextTrackCommand do:^(MPRemoteCommandEvent *e) { (void)e; NSInteger next = [me after:me.at]; if (next >= 0) [me start:next]; }];
    [self on:keys.previousTrackCommand do:^(MPRemoteCommandEvent *e) {
        (void)e;
        if (me.at == 0 || CMTimeGetSeconds(me.player.currentTime) > 3) [me go:me.goes to:0]; else [me start:me.at - 1];
    }];
    [self on:keys.changePlaybackPositionCommand do:^(MPRemoteCommandEvent *e) { [me go:me.goes to:(int64_t)(((MPChangePlaybackPositionCommandEvent *)e).positionTime * 1000)]; }];
    return self;
}

// The film has its own buttons on the lock screen, thus these do nothing without music.
- (void)on:(MPRemoteCommand *)key do:(void (^)(MPRemoteCommandEvent *))work {
    __weak typeof(self) me = self;
    [key addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        if (!me.songs.count) return MPRemoteCommandHandlerStatusNoActionableNowPlayingItem;
        work(e);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
}

- (SongItem *)item:(NSInteger)number {
    NSString *form = _songs[number][7];
    NSURL *url = [form hasPrefix:@"file:"] ? [downloads() URLByAppendingPathComponent:[form substringFromIndex:5]]
                                            : [NSURL URLWithString:[NSString stringWithFormat:@"%@/music/%@%@", _server, _songs[number][0], form]];
    SongItem *item = [[SongItem alloc] initWithAsset:asset_at(url, _cookie)];
    item.number = number;
    return item;
}

// Each song has its own volume, thus all songs are equally loud.
- (void)balance {
    SongItem *now = (SongItem *)_player.currentItem;
    if (now && now.number < (NSInteger)_songs.count) _player.volume = _songs[now.number][6].floatValue;
}

- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    (void)path; (void)object; (void)change; (void)context;
    if (NSThread.isMainThread) [self balance]; else dispatch_async(dispatch_get_main_queue(), ^{ [self balance]; });
}

// The song after this one, or -1.
- (NSInteger)after:(NSInteger)number {
    if (number + 1 < (NSInteger)_songs.count) return number + 1;
    return _again ? 0 : -1;
}

- (NSInteger)following { return _again == 2 ? _at : [self after:_at]; }

- (void)insertNext {
    NSInteger next = self.following;
    if (next >= 0) [_player insertItem:[self item:next] afterItem:nil];
}

// The next song opened before its time, and now a different one comes.
- (void)changeNext {
    for (AVPlayerItem *item in _player.items) if (item != _player.currentItem) [_player removeItem:item];
    if (_player.currentItem) [self insertNext];
}

- (void)queue:(NSArray *)songs at:(NSInteger)at {
    SongItem *now = (SongItem *)_player.currentItem;
    if (!_songs.count || at < 0 || at >= (NSInteger)songs.count) return;
    // The phone can be at the next song already, and the pages do not know it yet.
    if (now && ![songs[at][0] isEqualToString:_songs[now.number][0]]) {
        NSUInteger found = [songs indexOfObjectPassingTest:^BOOL(NSArray *song, NSUInteger n, BOOL *stop) { (void)n; (void)stop; return [song[0] isEqualToString:self.songs[now.number][0]]; }];
        if (found != NSNotFound) at = (NSInteger)found;
    }
    _songs = songs;
    _at = at;
    now.number = at;
    [self changeNext];
    [self tell];
}

- (void)play:(NSArray *)songs at:(NSInteger)at server:(NSString *)server cookie:(NSString *)cookie {
    _songs = songs;
    _server = server;
    _cookie = cookie;
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    [self start:at];
}

- (void)start:(NSInteger)at {
    if (at < 0 || at >= (NSInteger)_songs.count) return;
    [_player removeAllItems];
    SongItem *item = [self item:at];
    [_player insertItem:item afterItem:nil];
    _item = item;
    _at = at;
    [self insertNext];
    _waits = _heard = _failed = NO;
    [self go:YES to:-1];
}

- (void)go:(BOOL)go to:(int64_t)ms {
    if (!_songs.count) return;
    if (go && (_over || _failed)) {
        NSInteger from = _over ? 0 : _at;
        _over = NO;
        [self start:from];
        return;
    }
    _over = NO;
    _goes = go;
    if (go) [AVAudioSession.sharedInstance setActive:YES error:nil];
    __weak typeof(self) me = self;
    if (ms >= 0) [_player seekToTime:CMTimeMake(ms, 1000) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL done) {
        (void)done;
        dispatch_async(dispatch_get_main_queue(), ^{ [me tell]; });
    }];
    if (go) [_player play]; else [_player pause];
    [self tell];
}

// Looks for the next song, and for the time when the person heard this one.
- (void)look {
    if (!_songs.count) return;
    SongItem *now = (SongItem *)_player.currentItem;
    if (now && now != _item) {
        _item = now;
        _at = now.number;
        _heard = NO;
    }
    if (now && now == _player.items.lastObject) [self insertNext];
    if (now.status == AVPlayerItemStatusFailed && !_failed) {
        NSLog(@"Cannot play a song: %@", now.error);
        _failed = YES;
        _goes = NO;
    }
    double at = CMTimeGetSeconds(_player.currentTime);
    if (!_heard && at > MIN(kHeardAfter, _songs[_at][2].doubleValue / 2000)) {
        _heard = YES;
        [_pages tell:PhoneHeard at:(int32_t)_at text:nil];
    }
    [self tell];
}

- (void)ended:(NSNotification *)note {
    if (![note.object isKindOfClass:SongItem.class]) return;
    // The player can be at the next song already.
    if (_again == 2 || [self after:((SongItem *)note.object).number] >= 0) return;
    _over = YES;
    _goes = NO;
    [self tell];
}

- (void)interrupted:(NSNotification *)note {
    if (!_songs.count) return;
    BOOL began = [note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] == AVAudioSessionInterruptionTypeBegan;
    BOOL resumes = [note.userInfo[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue] & AVAudioSessionInterruptionOptionShouldResume;
    static BOOL before;
    if (began) before = _goes;
    dispatch_async(dispatch_get_main_queue(), ^{ if (began) [self go:NO to:-1]; else if (resumes && before) [self go:YES to:-1]; });
}

// The person took the headphones off. The room must not hear the music.
- (void)unplugged:(NSNotification *)note {
    if ([note.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue] != AVAudioSessionRouteChangeReasonOldDeviceUnavailable) return;
    dispatch_async(dispatch_get_main_queue(), ^{ if (self.songs.count) [self go:NO to:-1]; });
}

// Gives the place to the pages, and the song to the lock screen.
- (void)tell {
    if (!_songs.count || _waits) return;
    NSArray<NSString *> *song = _songs[_at];
    int32_t at = _over ? song[2].intValue : milliseconds(_player.currentTime);
    const char *state = _failed ? "x" : _over ? "e" : _goes ? "p" : "s";
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground)
        [_pages.surface send:PhoneSong mods:0 a:(int32_t)_at b:at text:[NSData dataWithBytes:state length:1]];
    NSMutableDictionary *now = [@{
        MPMediaItemPropertyTitle: song[3], MPMediaItemPropertyArtist: song[4], MPMediaItemPropertyAlbumTitle: song[5],
        MPMediaItemPropertyPlaybackDuration: @(song[2].doubleValue / 1000), MPNowPlayingInfoPropertyElapsedPlaybackTime: @(at / 1000.0),
        MPNowPlayingInfoPropertyPlaybackRate: @(_goes ? _player.rate : 0), MPNowPlayingInfoPropertyPlaybackQueueIndex: @(_at),
        MPNowPlayingInfoPropertyPlaybackQueueCount: @(_songs.count)
    } mutableCopy];
    if ([_coverOf isEqualToString:song[1]]) { if (_cover) now[MPMediaItemPropertyArtwork] = _cover; } else [self findCover:song[1]];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = now;
}

- (void)findCover:(NSString *)album {
    _coverOf = album;
    _cover = nil;
    NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"%@/music/%@/cover", _server, album]]];
    if (_cookie.length) [ask setValue:_cookie forHTTPHeaderField:@"Cookie"];
    [[network() dataTaskWithRequest:ask completionHandler:^(NSData *data, NSURLResponse *head, NSError *error) {
        (void)head; (void)error;
        UIImage *picture = data.length ? [UIImage imageWithData:data] : nil;
        if (!picture) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![self.coverOf isEqualToString:album]) return;
            self.cover = [[MPMediaItemArtwork alloc] initWithBoundsSize:picture.size requestHandler:^UIImage *(CGSize size) { (void)size; return picture; }];
            [self tell];
        });
    }] resume];
}

- (void)stop {
    if (!_songs.count) return;
    _songs = @[];
    _goes = _over = NO;
    [_player pause];
    [_player removeAllItems];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
}
@end

uint64_t blood_ui_font(uint64_t h, uint64_t face, const uint8_t *name, uint64_t length, uint64_t weight) {
    BloodSurface *s = surface(h);
    if (!s || !s.renderer || face > 255) return 0;
    return ui_metal_register_face(s.renderer, (uint32_t)face, name, length, (uint32_t)MIN(weight, 3u));
}

// One subtitle that is a picture.
@interface Cut : NSObject
@property(nonatomic) NSString *key;
@property(nonatomic) int32_t from, to;
@property(nonatomic) CGRect place;
@property(nonatomic) CGSize screen;
@end
@implementation Cut
@end

// Shows the subtitles that are pictures above the film, and finds the subtitles that the person chose.
@interface Cuts : NSObject
@property(nonatomic, weak) PagesController *pages;
@property(nonatomic) NSArray<Cut *> *all;
@property(nonatomic) NSString *server, *cookie;
@property(nonatomic) NSCache<NSString *, UIImage *> *pictures;
@property(nonatomic) NSMutableSet<NSString *> *asked;
@property(nonatomic) UIImageView *view;
@property(nonatomic) NSInteger chosen;
@property(nonatomic, weak) AVPlayerItem *item;
@property(nonatomic) AVMediaSelectionGroup *group;
@end

@implementation Cuts
- (instancetype)init {
    self = [super init];
    _pictures = [NSCache new];
    _pictures.countLimit = 12;
    _asked = [NSMutableSet new];
    _chosen = -1;
    return self;
}

// The list of the server has the subtitles in the same order as the app.
- (void)look {
    AVPlayerItem *item = _pages.player.player.currentItem;
    if (item != _item) {
        _item = item;
        _group = nil;
        _chosen = -1;
        __weak typeof(self) me = self;
        [item.asset loadMediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible completionHandler:^(AVMediaSelectionGroup *g, NSError *e) {
            (void)e;
            dispatch_async(dispatch_get_main_queue(), ^{ if (me.item == item) me.group = g; });
        }];
    }
    if (!_group) return;
    AVMediaSelectionOption *option = [item.currentMediaSelection selectedMediaOptionInMediaSelectionGroup:_group];
    NSUInteger n = option ? [_group.options indexOfObject:option] : NSNotFound;
    NSInteger now = n == NSNotFound ? -1 : (NSInteger)n;
    if (now == _chosen) return;
    _chosen = now;
    [_pages tell:PhoneWords at:(int32_t)now text:nil];
}

- (void)take:(NSString *)lines server:(NSString *)server cookie:(NSString *)cookie {
    NSMutableArray *all = [NSMutableArray new];
    for (NSString *line in [lines componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *p = [line componentsSeparatedByString:@"\t"];
        if (p.count != 9) continue;
        Cut *c = [Cut new];
        c.key = p[0];
        c.from = p[1].intValue;
        c.to = p[2].intValue;
        c.place = CGRectMake(p[3].doubleValue, p[4].doubleValue, p[5].doubleValue, p[6].doubleValue);
        c.screen = CGSizeMake(MAX(p[7].doubleValue, 1), MAX(p[8].doubleValue, 1));
        [all addObject:c];
    }
    _all = all;
    _server = server;
    _cookie = cookie;
    [_asked removeAllObjects];
    [self show];
}

- (void)fetch:(Cut *)c {
    if ([_asked containsObject:c.key]) return;
    [_asked addObject:c.key];
    NSURL *address = [NSURL URLWithString:[_server stringByAppendingString:c.key]];
    if (!address) return;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:address];
    if (_cookie.length) [r setValue:_cookie forHTTPHeaderField:@"Cookie"];
    __weak typeof(self) me = self;
    [[network() dataTaskWithRequest:r completionHandler:^(NSData *data, NSURLResponse *head, NSError *e) {
        UIImage *picture = !e && ((NSHTTPURLResponse *)head).statusCode == 200 ? [UIImage imageWithData:data] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            // After a failure, the app asks again when it needs the picture.
            [me.asked removeObject:c.key];
            if (picture) [me.pictures setObject:picture forKey:c.key];
        });
    }] resume];
}

// The place on the screen. `cut_place` of the other apps has the same rules.
- (CGRect)placeOf:(Cut *)c in:(CGRect)film screen:(CGRect)screen {
    double across = film.size.width / c.screen.width;
    double down = c.screen.width > 720 ? across : film.size.height / c.screen.height;
    CGRect r = CGRectMake(film.origin.x + c.place.origin.x * across, CGRectGetMidY(film) + (c.place.origin.y - c.screen.height / 2) * down,
                          c.place.size.width * across, c.place.size.height * down);
    if (r.size.height < screen.size.height / 2) r.origin.y = MAX(MIN(r.origin.y, CGRectGetMaxY(screen) - r.size.height - 8), 8);
    return r;
}

- (void)show {
    Player *p = _pages.player;
    UIView *over = p.contentOverlayView;
    int32_t at = milliseconds(p.player.currentTime);
    Cut *now = nil;
    int ahead = 0;
    for (Cut *c in _all) {
        if (c.to <= at) continue;
        if (c.from <= at) now = c;
        if (![_pictures objectForKey:c.key]) [self fetch:c];
        if (++ahead == 3) break;
    }
    UIImage *picture = now ? [_pictures objectForKey:now.key] : nil;
    if (!picture || !over) { _view.hidden = YES; return; }
    if (_view.superview != over) {
        [_view removeFromSuperview];
        _view = [UIImageView new];
        [over addSubview:_view];
    }
    _view.image = picture;
    _view.frame = [self placeOf:now in:[over convertRect:p.videoBounds fromView:p.view] screen:over.bounds];
    _view.hidden = NO;
}
@end

@implementation PagesController

- (void)viewDidLoad {
    [super viewDidLoad];
    _work = [NSOperationQueue new];
    _work.maxConcurrentOperationCount = 4;
    _work.qualityOfService = NSQualityOfServiceUserInitiated;
    _late = [NSMutableArray new];
    _music = [Jukebox new];
    _music.pages = self;
    self.view.backgroundColor = [UIColor colorWithRed:0x11 / 255.0 green:0x10 / 255.0 blue:0x12 / 255.0 alpha:1];
    NSURL *home = [NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask
                                              appropriateForURL:nil create:YES error:nil];
    _surface = [[BloodSurface alloc] initWithFrame:CGRectZero];
    _surface.snapshotURL = [home URLByAppendingPathComponent:@"settings.json"];
    _surface.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_surface];
    // The pictures go below the clock and the camera. The pages know how much space that is.
    self.view.keyboardLayoutGuide.usesBottomSafeArea = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_surface.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_surface.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_surface.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_surface.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor]
    ]];
    shown = self;
    // The pages follow the other people with this, and they look for people who watch.
    __weak typeof(self) ticked = self;
    __block int quiet = 0;
    [NSTimer scheduledTimerWithTimeInterval:kTickEvery repeats:YES block:^(NSTimer *t) {
        if (!ticked) { [t invalidate]; return; }
        if (ticked.player) [ticked tick];
        else if ((hurry || ++quiet % 20 == 0) && UIApplication.sharedApplication.applicationState == UIApplicationStateActive)
            [ticked.surface send:PhoneTick mods:0 a:-1 b:0 text:nil];
    }];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(woke)
                                               name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets space = self.view.safeAreaInsets;
    // The surface opens the app at its own layout, which comes after this one.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.surface send:PhoneSpace mods:0 a:fixed(space.top) b:fixed(space.bottom) text:nil];
        [self flush];
    });
}

// Gives an event to the pages. It waits while the pages sleep.
- (void)tell:(uint32_t)kind at:(int32_t)ms text:(NSData *)text { [self tell:kind at:ms and:0 text:text]; }

- (void)tell:(uint32_t)kind at:(int32_t)a and:(int32_t)b text:(NSData *)text {
    __weak typeof(self) me = self;
    [_late addObject:^BOOL { return [me.surface send:kind mods:0 a:a b:b text:text]; }];
    [self flush];
}

// The place, the speed and the state of the player. An old tick has no value, thus it does not wait.
- (void)tick {
    AVPlayer *p = _player.player;
    AVPlayerItem *item = p.currentItem;
    int32_t about = (int32_t)(p.rate * 100 + 0.5f) & 0xffff;
    if (item.status == AVPlayerItemStatusReadyToPlay && item.playbackLikelyToKeepUp) about |= 1 << 16;
    if (p.timeControlStatus == AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate) about |= 1 << 17;
    if (item.status == AVPlayerItemStatusFailed) about |= 1 << 18;
    [_surface send:PhoneTick mods:0 a:milliseconds(p.currentTime) b:about text:nil];
    [_cuts look];
}

- (void)steer:(float)rate to:(int64_t)ms {
    AVPlayer *p = _player.player;
    if (ms >= 0) {
        CMTime near = CMTimeMake(100, 1000);
        [p seekToTime:CMTimeMake(ms, 1000) toleranceBefore:near toleranceAfter:near];
    }
    // People who watch together have one speed.
    _player.speeds = @[];
    p.rate = rate;
}

- (void)show:(NSString *)words {
    UIView *over = _player.contentOverlayView;
    if (!over) return;
    if (_note.superview != over) {
        [_note removeFromSuperview];
        _note = [UILabel new];
        _note.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _note.textColor = UIColor.whiteColor;
        _note.textAlignment = NSTextAlignmentCenter;
        _note.backgroundColor = [UIColor colorWithRed:0x11 / 255.0 green:0x10 / 255.0 blue:0x12 / 255.0 alpha:0.86];
        _note.layer.cornerRadius = 16;
        _note.layer.masksToBounds = YES;
        _note.translatesAutoresizingMaskIntoConstraints = NO;
        [over addSubview:_note];
        [NSLayoutConstraint activateConstraints:@[
            [_note.centerXAnchor constraintEqualToAnchor:over.centerXAnchor],
            [_note.topAnchor constraintEqualToAnchor:over.safeAreaLayoutGuide.topAnchor constant:64],
            [_note.heightAnchor constraintEqualToConstant:32]
        ]];
    }
    _note.text = words.length ? [NSString stringWithFormat:@"    %@    ", words] : @"";
    _note.hidden = words.length == 0;
    if (words.length) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, words);
}

// The buttons are above the controls of Apple, which take all touches on the film.
- (void)offer:(NSString *)lines {
    UIView *all = _player.view;
    [_skips removeFromSuperview];
    _skips = nil;
    if (!all || !lines.length) return;
    _skips = [UIStackView new];
    _skips.spacing = 10;
    _skips.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSString *line in [lines componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *p = [line componentsSeparatedByString:@"\t"];
        if (p.count != 2) continue;
        // The first button is the most useful one, and it is at the edge.
        BOOL first = _skips.arrangedSubviews.count == 0;
        UIButtonConfiguration *c = UIButtonConfiguration.filledButtonConfiguration;
        c.attributedTitle = [[NSAttributedString alloc] initWithString:p[0] attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold] }];
        c.baseBackgroundColor = first ? UIColor.whiteColor : [UIColor colorWithRed:0x11 / 255.0 green:0x10 / 255.0 blue:0x12 / 255.0 alpha:0.86];
        c.baseForegroundColor = first ? UIColor.blackColor : UIColor.whiteColor;
        c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
        c.contentInsets = NSDirectionalEdgeInsetsMake(12, 20, 12, 20);
        int64_t to = p[1].longLongValue;
        __weak typeof(self) me = self;
        UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { (void)a; [me skip:to]; }]];
        [_skips insertArrangedSubview:b atIndex:0];
    }
    [all addSubview:_skips];
    // The line of Apple's player with the time is below.
    [NSLayoutConstraint activateConstraints:@[
        [_skips.trailingAnchor constraintEqualToAnchor:all.safeAreaLayoutGuide.trailingAnchor constant:-20],
        [_skips.bottomAnchor constraintEqualToAnchor:all.safeAreaLayoutGuide.bottomAnchor constant:-124]
    ]];
}

// When people watch together, the app sees the new place and tells the others.
- (void)skip:(int64_t)ms {
    if (ms < 0) { [self tell:PhoneNext at:0 text:nil]; return; }
    [_player.player seekToTime:CMTimeMake(ms, 1000) toleranceBefore:kCMTimeZero toleranceAfter:CMTimeMake(1, 2)];
}

- (void)woke {
    [self flush];
    [_music tell];
}

- (void)flush {
    while (_late.count && _late.firstObject()) [_late removeObjectAtIndex:0];
}

- (void)ask:(uint64_t)ticket {
    [_work addOperationWithBlock:^{
        blood_thread_enter();
        uint64_t answer = media_work(ticket);
        if (blood_last_trap_code()) NSLog(@"A question failed: %s", blood_last_trap_msg());
        if (!answer) return;
        uint8_t bytes[8];
        for (int i = 0; i < 8; i++) bytes[i] = (uint8_t)(answer >> (56 - 8 * i));
        NSData *data = [NSData dataWithBytes:bytes length:8];
        dispatch_async(dispatch_get_main_queue(), ^{ [self tell:PhoneAnswer at:0 text:data]; });
    }];
}

- (void)play:(NSURL *)address cookie:(NSString *)cookie title:(NSString *)title from:(int64_t)ms go:(BOOL)go {
    [_music stop];
    // The field of the search can still have the keyboard.
    [self.view endEditing:YES];
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset_at(address, cookie)];
    AVMutableMetadataItem *name = [AVMutableMetadataItem metadataItem];
    name.identifier = AVMetadataCommonIdentifierTitle;
    name.value = title;
    name.extendedLanguageTag = @"und";
    item.externalMetadata = @[ name ];
    if (ms > 0) [item seekToTime:CMTimeMake(ms, 1000) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ended:)
                                               name:AVPlayerItemDidPlayToEndTimeNotification object:item];
    // The next episode uses the player that is already there.
    if (_player) {
        [_player.player replaceCurrentItemWithPlayerItem:item];
        if (go) [_player.player play];
        return;
    }
    Player *p = [Player new];
    p.pages = self;
    p.delegate = self;
    // The pages stay in the window below the player. Without this, they sleep and lose its events.
    p.modalPresentationStyle = UIModalPresentationOverFullScreen;
    p.player = [AVPlayer playerWithPlayerItem:item];
    p.canStartPictureInPictureAutomaticallyFromInline = YES;
    _player = p;
    _small = NO;
    __weak typeof(self) me = self;
    p.timer = [p.player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(kReportEvery, 1000) queue:dispatch_get_main_queue()
                                                usingBlock:^(CMTime t) {
        if (milliseconds(t) > 0) [me tell:PhoneMoved at:milliseconds(t) text:nil];
    }];
    _cuts = [Cuts new];
    _cuts.pages = self;
    p.quick = [p.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 20) queue:dispatch_get_main_queue() usingBlock:^(CMTime t) { (void)t; [me.cuts show]; }];
    [self presentViewController:p animated:YES completion:^{ if (go) [p.player play]; }];
}

- (void)ended:(NSNotification *)note {
    if (note.object != _player.player.currentItem) return;
    AVPlayerItem *item = note.object;
    [self tell:PhoneEnded at:milliseconds(item.duration) text:nil];
    // The next episode replaces the item in this time. Without one, the player goes away.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (self.player.player.currentItem == item && self.player.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    });
}

// The film can also be a small picture above the pages.
- (void)putAway {
    if (_player.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self closed];
}

- (void)closed {
    Player *p = _player;
    if (!p) return;
    _player = nil;
    int32_t at = milliseconds(p.player.currentTime);
    [p.player removeTimeObserver:p.timer];
    [p.player removeTimeObserver:p.quick];
    _cuts = nil;
    [p.player pause];
    [self tell:PhoneClosed at:at text:nil];
    if (!_music.songs.count) [AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

- (void)playerViewControllerWillStartPictureInPicture:(AVPlayerViewController *)p { (void)p; _small = YES; }
- (void)playerViewController:(AVPlayerViewController *)p
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL))done {
    _small = NO;
    if (p.presentingViewController) { done(YES); return; }
    [self presentViewController:p animated:YES completion:^{ done(YES); }];
}
- (void)playerViewControllerDidStopPictureInPicture:(AVPlayerViewController *)p {
    // The person closed the small picture.
    if (_small && !p.presentingViewController) [self closed];
    _small = NO;
}
@end

// main.blood calls these two in an event, thus the work starts after that event.
void media_phone_work(uint64_t ticket) { [shown ask:ticket]; }

static NSString *text(const uint8_t *bytes, size_t length) {
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding] ?: @"";
}

void media_phone_play(const uint8_t *address, size_t address_length, const uint8_t *cookie, size_t cookie_length,
                      const uint8_t *title, size_t title_length, int64_t from_ms, bool go) {
    NSString *place = text(address, address_length);
    NSURL *url = [place hasPrefix:@"file:"] ? [downloads() URLByAppendingPathComponent:[place substringFromIndex:5]] : [NSURL URLWithString:place];
    NSString *proof = text(cookie, cookie_length), *name = text(title, title_length);
    dispatch_async(dispatch_get_main_queue(), ^{ if (url) [shown play:url cookie:proof title:name from:from_ms go:go]; });
}

void media_phone_close(void) { dispatch_async(dispatch_get_main_queue(), ^{ [shown putAway]; }); }

void media_phone_steer(float rate, int64_t to_ms) { dispatch_async(dispatch_get_main_queue(), ^{ [shown steer:rate to:to_ms]; }); }

static NSArray *songs_in(NSString *lines) {
    NSMutableArray *songs = [NSMutableArray new];
    for (NSString *line in [lines componentsSeparatedByString:@"\n"]) {
        NSArray *parts = [line componentsSeparatedByString:@"\t"];
        if (parts.count == 8) [songs addObject:parts];
    }
    return songs;
}

void media_phone_even(void) { dispatch_async(dispatch_get_main_queue(), ^{ [shown.music balance]; }); }

// The number of the last timer. An older one does nothing.
static NSUInteger naps;

// Takes the volume down in some seconds, then pauses, and then the volume is as before.
static void doze(AVPlayer *player, float full, int step, NSUInteger nap, void (^pause)(void)) {
    if (nap != naps || !player.rate) { player.volume = full; return; }
    if (step == 0) { pause(); player.volume = full; return; }
    player.volume = full * step / 20;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{ doze(player, full, step - 1, nap, pause); });
}

void media_phone_sleep(int64_t after_ms) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSUInteger nap = ++naps;
        if (after_ms <= 0) return;
        NSDate *end = [NSDate dateWithTimeIntervalSinceNow:after_ms / 1000.0];
        // The volume starts to go down before the end, and the pages pause at the end when they are on the screen.
        // The system can run a usual timer late to save power. A strict one comes in time.
        static dispatch_source_t timer;
        if (timer) dispatch_source_cancel(timer);
        timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, DISPATCH_TIMER_STRICT, dispatch_get_main_queue());
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, MAX(after_ms - 5000, 0) * NSEC_PER_MSEC), DISPATCH_TIME_FOREVER, NSEC_PER_SEC / 10);
        dispatch_source_set_event_handler(timer, ^{
            // The phone slept, and the person can have started the music again since then.
            if (nap != naps || end.timeIntervalSinceNow < -10) return;
            Jukebox *music = shown.music;
            AVPlayer *film = shown.player.player;
            if (film.rate) doze(film, film.volume, 20, nap, ^{ [film pause]; });
            if (music.goes) doze(music.player, music.player.volume, 20, nap, ^{ [music go:NO to:-1]; });
        });
        dispatch_resume(timer);
    });
}

void media_phone_queue(const uint8_t *lines, size_t length, uint64_t at) {
    NSArray *songs = songs_in(text(lines, length));
    dispatch_async(dispatch_get_main_queue(), ^{ [shown.music queue:songs at:(NSInteger)at]; });
}

void media_phone_again(uint32_t how) {
    dispatch_async(dispatch_get_main_queue(), ^{
        shown.music.again = how;
        [shown.music changeNext];
    });
}

void media_phone_listen(const uint8_t *lines, size_t lines_length, uint64_t at, const uint8_t *server, size_t server_length,
                        const uint8_t *cookie, size_t cookie_length) {
    NSString *address = text(server, server_length), *proof = text(cookie, cookie_length);
    NSArray *songs = songs_in(text(lines, lines_length));
    shown.music.waits = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        [shown putAway];
        [shown.music play:songs at:(NSInteger)at server:address cookie:proof];
    });
}

void media_phone_hush(bool go, int64_t to_ms) { dispatch_async(dispatch_get_main_queue(), ^{ [shown.music go:go to:to_ms]; }); }

void media_phone_silence(void) { dispatch_async(dispatch_get_main_queue(), ^{ [shown.music stop]; }); }

void media_phone_hurry(bool on) { dispatch_async(dispatch_get_main_queue(), ^{ hurry = on; }); }

bool media_phone_is_tablet(void) { return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad; }

void media_phone_note(const uint8_t *words, size_t length) {
    NSString *note = text(words, length);
    dispatch_async(dispatch_get_main_queue(), ^{ [shown show:note]; });
}

void media_phone_skips(const uint8_t *lines, size_t length) {
    NSString *all = text(lines, length);
    dispatch_async(dispatch_get_main_queue(), ^{ [shown offer:all]; });
}

void media_phone_cuts(const uint8_t *lines, size_t lines_length, const uint8_t *server, size_t server_length, const uint8_t *cookie, size_t cookie_length) {
    NSString *all = text(lines, lines_length), *where = text(server, server_length), *proof = text(cookie, cookie_length);
    dispatch_async(dispatch_get_main_queue(), ^{ [shown.cuts take:all server:where cookie:proof]; });
}

// An answer of the server. network.blood reads it, then drops it.
@interface Reply : NSObject
@property(nonatomic) NSHTTPURLResponse *head;
@property(nonatomic) NSData *body;
@property(nonatomic) NSUInteger at;
@end
@implementation Reply
@end

// The pages send the cookies and read them. A new address could belong to a different computer, thus
// the cookies do not go there.
@interface Stay : NSObject <NSURLSessionTaskDelegate>
@end
@implementation Stay
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))done { done(nil); }
@end

static NSURLSession *network(void) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        c.HTTPShouldSetCookies = NO;
        c.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        c.URLCache = nil;
        session = [NSURLSession sessionWithConfiguration:c delegate:[Stay new] delegateQueue:nil];
    });
    return session;
}

static NSMutableDictionary<NSNumber *, Reply *> *replies(void) {
    static NSMutableDictionary *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ all = [NSMutableDictionary new]; });
    return all;
}

static Reply *reply(uint32_t question) {
    NSMutableDictionary *all = replies();
    @synchronized(all) { return all[@(question)]; }
}

static BOOL is_bad_certificate(NSError *e) {
    return [e.domain isEqualToString:NSURLErrorDomain] && e.code <= NSURLErrorSecureConnectionFailed && e.code >= NSURLErrorClientCertificateRequired;
}

int64_t media_phone_ask(const uint8_t *method, size_t method_length, const uint8_t *address, size_t address_length,
                        const uint8_t *headers, size_t headers_length, const uint8_t *body, size_t body_length, uint64_t ms) {
    @autoreleasepool {
        NSURL *url = [NSURL URLWithString:text(address, address_length)];
        if (!url) return -1;
        NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:url];
        ask.HTTPMethod = text(method, method_length);
        if (ms) ask.timeoutInterval = ms / 1000.0;
        if (body_length) ask.HTTPBody = [NSData dataWithBytes:body length:body_length];
        for (NSString *line in [text(headers, headers_length) componentsSeparatedByString:@"\n"]) {
            NSRange colon = [line rangeOfString:@": "];
            if (colon.length) [ask setValue:[line substringFromIndex:NSMaxRange(colon)] forHTTPHeaderField:[line substringToIndex:colon.location]];
        }
        Reply *r = [Reply new];
        __block NSError *failure = nil;
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        [[network() dataTaskWithRequest:ask completionHandler:^(NSData *data, NSURLResponse *head, NSError *error) {
            r.head = (NSHTTPURLResponse *)head;
            r.body = data ?: [NSData data];
            failure = error;
            dispatch_semaphore_signal(done);
        }] resume];
        dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
        if (failure || ![r.head isKindOfClass:NSHTTPURLResponse.class]) return is_bad_certificate(failure) ? -2 : -1;
        static uint32_t last;
        NSMutableDictionary *all = replies();
        @synchronized(all) {
            all[@(++last)] = r;
            return last;
        }
    }
}

uint32_t media_phone_status(uint32_t question) { return (uint32_t)reply(question).head.statusCode; }

uint64_t media_phone_heads(uint32_t question, uint8_t *out, size_t length) {
    @autoreleasepool {
        NSHTTPURLResponse *head = reply(question).head;
        if (!head) return 0;
        NSMutableString *lines = [NSMutableString new];
        for (NSHTTPCookie *c in [NSHTTPCookie cookiesWithResponseHeaderFields:head.allHeaderFields forURL:head.URL])
            [lines appendFormat:@"Set-Cookie: %@=%@\n", c.name, c.value];
        [head.allHeaderFields enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
            // The system already unpacked the body, thus its first form says nothing here.
            if (![@[ @"set-cookie", @"content-encoding", @"content-length" ] containsObject:name.lowercaseString]) [lines appendFormat:@"%@: %@\n", name, value];
        }];
        NSData *bytes = [lines dataUsingEncoding:NSUTF8StringEncoding];
        if (bytes.length > length) return 0;
        [bytes getBytes:out length:bytes.length];
        return bytes.length;
    }
}

uint64_t media_phone_read(uint32_t question, uint8_t *out, size_t length) {
    Reply *r = reply(question);
    NSUInteger count = MIN(length, r.body.length - r.at);
    [r.body getBytes:out range:NSMakeRange(r.at, count)];
    r.at += count;
    return count;
}

void media_phone_drop(uint32_t question) {
    NSMutableDictionary *all = replies();
    @synchronized(all) { [all removeObjectForKey:@(question)]; }
}

// Gets the files of the downloads. The system does this work, thus it goes on while the app sleeps.
@interface Fetcher : NSObject <NSURLSessionDownloadDelegate>
@property(nonatomic) NSURLSession *session;
// The system waits for this after it woke the app.
@property(nonatomic, copy) void (^slept)(void);
// The last thousandth that the pages know, for each file.
@property(nonatomic) NSMutableDictionary<NSString *, NSNumber *> *told;
@end

static NSString *const kFetcher = @"com.seriouslyseriousllc.bloodshelf.downloads";
// The server makes the file before it answers. This is longer than the server waits.
static const double kFetchWait = 2000;

@implementation Fetcher
+ (Fetcher *)shared {
    static Fetcher *one;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        one = [Fetcher new];
        one.told = [NSMutableDictionary new];
        NSURLSessionConfiguration *c = [NSURLSessionConfiguration backgroundSessionConfigurationWithIdentifier:kFetcher];
        c.HTTPShouldSetCookies = NO;
        c.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        c.timeoutIntervalForRequest = kFetchWait;
        c.sessionSendsLaunchEvents = YES;
        // All answers come to the main queue.
        one.session = [NSURLSession sessionWithConfiguration:c delegate:one delegateQueue:NSOperationQueue.mainQueue];
    });
    return one;
}

// The player finds the format of a song by the end of its name, and only the server knows the format.
static NSString *full_name(NSString *file, NSURLResponse *head) {
    if (![file hasSuffix:@".*"]) return file;
    NSString *end = @{ @"audio/mpeg": @"mp3", @"audio/mp4": @"m4a", @"audio/flac": @"flac", @"audio/wav": @"wav", @"audio/x-wav": @"wav", @"audio/aiff": @"aiff", @"audio/aac": @"aac" }[head.MIMEType.lowercaseString];
    return end ? [[file substringToIndex:file.length - 1] stringByAppendingString:end] : nil;
}

- (void)fetch:(NSURLRequest *)ask as:(NSString *)file {
    [_session getAllTasksWithCompletionHandler:^(NSArray<NSURLSessionTask *> *tasks) {
        for (NSURLSessionTask *t in tasks) {
            if (![t.taskDescription isEqualToString:file] || t.state == NSURLSessionTaskStateCompleted || t.state == NSURLSessionTaskStateCanceling) continue;
            // The proof of the person can be a new one.
            if ([t.originalRequest.URL isEqual:ask.URL] && [[t.originalRequest valueForHTTPHeaderField:@"Cookie"] isEqualToString:[ask valueForHTTPHeaderField:@"Cookie"]]) return;
            [t cancel];
        }
        NSURLSessionDownloadTask *t = [self.session downloadTaskWithRequest:ask];
        t.taskDescription = file;
        [t resume];
    }];
}

- (void)stop:(NSString *)file {
    [_session getAllTasksWithCompletionHandler:^(NSArray<NSURLSessionTask *> *tasks) {
        for (NSURLSessionTask *t in tasks) if ([t.taskDescription isEqualToString:file]) [t cancel];
    }];
}

- (void)tell:(NSString *)file about:(int32_t)what at:(int32_t)a {
    [shown tell:PhoneFetched at:a and:what text:[file dataUsingEncoding:NSUTF8StringEncoding]];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)some
    totalBytesWritten:(int64_t)written totalBytesExpectedToWrite:(int64_t)all {
    (void)session; (void)some;
    if (all <= 0 || ((NSHTTPURLResponse *)task.response).statusCode != 200) return;
    int32_t now = (int32_t)(written * 1000 / all);
    NSString *file = task.taskDescription;
    // The pages get the late events after they wake, thus only the last one has a value.
    if (!file || [_told[file] intValue] / 10 == now / 10 || UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
    _told[file] = @(now);
    [self tell:file about:0 at:now];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)place {
    (void)session;
    NSString *file = task.taskDescription;
    NSInteger status = ((NSHTTPURLResponse *)task.response).statusCode;
    [_told removeObjectForKey:file];
    // The server needs more time.
    if (status == 503) { [self fetch:task.originalRequest as:file]; return; }
    if (status != 200) { [self tell:file about:2 at:(int32_t)status]; return; }
    NSString *name = full_name(file, task.response);
    if (!name) { [self tell:file about:2 at:415]; return; }
    NSURL *to = [downloads() URLByAppendingPathComponent:name];
    NSFileManager *files = NSFileManager.defaultManager;
    // The system tells about a file again when the app went to sleep before it confirmed the first time. Then the file is
    // already in its place.
    BOOL moved = ![files fileExistsAtPath:place.path] && [files fileExistsAtPath:to.path];
    if (!moved) {
        [files removeItemAtURL:to error:nil];
        moved = [files moveItemAtURL:place toURL:to error:nil];
    }
    [self tell:name about:moved ? 1 : 2 at:moved ? 0 : -1];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session;
    if (!error || error.code == NSURLErrorCancelled) return;
    NSString *file = task.taskDescription;
    NSLog(@"A download stopped: %@", error);
    [_told removeObjectForKey:file];
    BOOL full = error.code == NSURLErrorCannotWriteToFile || ([error.domain isEqualToString:NSPOSIXErrorDomain] && error.code == ENOSPC);
    NSData *rest = error.userInfo[NSURLSessionDownloadTaskResumeData];
    if (rest && !full) {
        NSURLSessionDownloadTask *again = [_session downloadTaskWithResumeData:rest];
        again.taskDescription = file;
        again.earliestBeginDate = [NSDate dateWithTimeIntervalSinceNow:10];
        [again resume];
        return;
    }
    [self tell:file about:2 at:full ? -1 : 0];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))done { (void)session; (void)task; (void)response; (void)request; done(nil); }

- (void)URLSessionDidFinishEventsForBackgroundURLSession:(NSURLSession *)session {
    (void)session;
    if (_slept) _slept();
    _slept = nil;
}
@end

void media_phone_fetch(const uint8_t *file, size_t file_length, const uint8_t *address, size_t address_length, const uint8_t *cookie, size_t cookie_length, bool mobile) {
    NSString *name = text(file, file_length);
    NSURL *url = [NSURL URLWithString:text(address, address_length)];
    if (!url) return;
    NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:url];
    [ask setValue:text(cookie, cookie_length) forHTTPHeaderField:@"Cookie"];
    ask.allowsCellularAccess = mobile;
    ask.timeoutInterval = kFetchWait;
    [Fetcher.shared fetch:ask as:name];
}

void media_phone_unfetch(const uint8_t *file, size_t length) { [Fetcher.shared stop:text(file, length)]; }

uint64_t media_phone_downloads(uint8_t *out, size_t length) {
    NSData *bytes = [downloads().path dataUsingEncoding:NSUTF8StringEncoding];
    if (bytes.length > length) return 0;
    [bytes getBytes:out length:bytes.length];
    return bytes.length;
}

// The connection that the app wants now.
static _Atomic uint64_t bridges;

uint64_t media_phone_bridge_now(void) { return bridges; }

uint32_t media_phone_bridge(const uint8_t *key, size_t key_length, const uint8_t *place, size_t place_length) {
    uint64_t number = ++bridges;
    if (!key_length) return 0;
    uint32_t port = 42000 + arc4random_uniform(16000);
    NSData *name = [NSData dataWithBytes:key length:key_length], *at = [NSData dataWithBytes:place length:place_length];
    NSThread *thread = [[NSThread alloc] initWithBlock:^{
        NSData *roots = [NSData dataWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"roots" withExtension:@"pem"]];
        blood_thread_enter();
        media_bridge(number, port, name.bytes, name.length, at.bytes, at.length, roots.bytes, roots.length);
        if (blood_last_trap_code()) NSLog(@"The connection failed: %s", blood_last_trap_msg());
    }];
    // A thread of UIKit has only 512 KB, and the encryption needs more.
    thread.stackSize = 8 << 20;
    thread.qualityOfService = NSQualityOfServiceUserInitiated;
    [thread start];
    return port;
}

void media_phone_copy(const uint8_t *words, size_t length) { UIPasteboard.generalPasteboard.string = text(words, length); }

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    (void)session;
    _window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    _window.rootViewController = [PagesController new];
    [_window makeKeyAndVisible];
    [self scene:scene openURLContexts:options.URLContexts];
}

- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)links {
    (void)scene;
    NSData *link = [links.anyObject.URL.absoluteString dataUsingEncoding:NSUTF8StringEncoding];
    // The pages start after the window.
    if (link) dispatch_async(dispatch_get_main_queue(), ^{ [shown tell:PhoneLinked at:0 text:link]; });
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)app; (void)options;
    // The files that came while the app was away.
    (void)Fetcher.shared;
    return YES;
}
- (void)application:(UIApplication *)app handleEventsForBackgroundURLSession:(NSString *)name completionHandler:(void (^)(void))done {
    (void)app; (void)name;
    Fetcher.shared.slept = done;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}

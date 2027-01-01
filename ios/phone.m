// Holds the pages of Blood in a window of UIKit, sends the questions to the server in other
// threads, and plays the films with the player of Apple.
//
// The adapter of Blood is a part of this file, because it has no fonts of its own yet: see
// `blood_ui_font` below.
#include "ios/BloodViewController.m"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

// The events of main.blood.
enum { PhoneSpace = 1001, PhoneClosed, PhoneMoved, PhoneEnded, PhoneAnswer, PhoneTick };
// The times between two reports of the position, in seconds.
static const double kReportEvery = 5, kTickEvery = 0.25;

@class Player;

@interface PagesController : UIViewController <AVPlayerViewControllerDelegate>
@property(nonatomic) BloodSurface *surface;
@property(nonatomic) NSOperationQueue *work;
// The events that came while the app was in the background.
@property(nonatomic) NSMutableArray<BOOL (^)(void)> *late;
@property(nonatomic) Player *player;
@property(nonatomic) BOOL small;
@property(nonatomic) UILabel *note;
- (void)closed;
@end

@interface Player : AVPlayerViewController
@property(nonatomic, weak) PagesController *pages;
@property(nonatomic) id timer;
@end

@implementation Player
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed && !self.pages.small) [self.pages closed];
}
@end

static __weak PagesController *shown;

uint64_t blood_ui_font(uint64_t h, uint64_t face, const uint8_t *name, uint64_t length, uint64_t weight) {
    BloodSurface *s = surface(h);
    if (!s || !s.renderer || face > 255) return 0;
    return ui_metal_register_face(s.renderer, (uint32_t)face, name, length, (uint32_t)MIN(weight, 3u));
}

static int32_t milliseconds(CMTime t) {
    double s = CMTimeGetSeconds(t);
    return isfinite(s) && s > 0 ? (int32_t)MIN(s * 1000, INT32_MAX) : 0;
}

@implementation PagesController

- (void)viewDidLoad {
    [super viewDidLoad];
    _work = [NSOperationQueue new];
    _work.maxConcurrentOperationCount = 4;
    _work.qualityOfService = NSQualityOfServiceUserInitiated;
    _late = [NSMutableArray new];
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
        else if (++quiet % 20 == 0 && UIApplication.sharedApplication.applicationState == UIApplicationStateActive)
            [ticked.surface send:PhoneTick mods:0 a:-1 b:0 text:nil];
    }];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(flush)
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
- (void)tell:(uint32_t)kind at:(int32_t)ms text:(NSData *)text {
    __weak typeof(self) me = self;
    [_late addObject:^BOOL { return [me.surface send:kind mods:0 a:ms b:0 text:text]; }];
    [self flush];
}

// The place, the speed and the state of the player. An old tick has no value, thus it does not wait.
- (void)tick {
    AVPlayer *p = _player.player;
    AVPlayerItem *item = p.currentItem;
    int32_t about = (int32_t)(p.rate * 100 + 0.5f) & 0xffff;
    if (item.status == AVPlayerItemStatusReadyToPlay && item.playbackLikelyToKeepUp) about |= 1 << 16;
    if (p.timeControlStatus == AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate) about |= 1 << 17;
    [_surface send:PhoneTick mods:0 a:milliseconds(p.currentTime) b:about text:nil];
}

- (void)steer:(float)rate to:(int64_t)ms {
    AVPlayer *p = _player.player;
    if (ms >= 0) {
        CMTime near = CMTimeMake(100, 1000);
        [p seekToTime:CMTimeMake(ms, 1000) toleranceBefore:near toleranceAfter:near];
    }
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
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    NSDictionary *options = nil;
    if (cookie.length) {
        NSArray *cookies = [NSHTTPCookie cookiesWithResponseHeaderFields:@{ @"Set-Cookie": cookie } forURL:address];
        options = @{ AVURLAssetHTTPCookiesKey: cookies };
    }
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:[AVURLAsset URLAssetWithURL:address options:options]];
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

- (void)closed {
    Player *p = _player;
    if (!p) return;
    _player = nil;
    int32_t at = milliseconds(p.player.currentTime);
    [p.player removeTimeObserver:p.timer];
    [p.player pause];
    [self tell:PhoneClosed at:at text:nil];
    [AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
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
    NSURL *url = [NSURL URLWithString:text(address, address_length)];
    NSString *proof = text(cookie, cookie_length), *name = text(title, title_length);
    dispatch_async(dispatch_get_main_queue(), ^{ if (url) [shown play:url cookie:proof title:name from:from_ms go:go]; });
}

void media_phone_steer(float rate, int64_t to_ms) { dispatch_async(dispatch_get_main_queue(), ^{ [shown steer:rate to:to_ms]; }); }

bool media_phone_is_tablet(void) { return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad; }

void media_phone_note(const uint8_t *words, size_t length) {
    NSString *note = text(words, length);
    dispatch_async(dispatch_get_main_queue(), ^{ [shown show:note]; });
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

uint64_t media_phone_cookies(uint32_t question, uint8_t *out, size_t length) {
    @autoreleasepool {
        NSHTTPURLResponse *head = reply(question).head;
        if (!head) return 0;
        NSMutableString *lines = [NSMutableString new];
        for (NSHTTPCookie *c in [NSHTTPCookie cookiesWithResponseHeaderFields:head.allHeaderFields forURL:head.URL])
            [lines appendFormat:@"%@=%@\n", c.name, c.value];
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

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    (void)session; (void)options;
    _window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    _window.rootViewController = [PagesController new];
    [_window makeKeyAndVisible];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}

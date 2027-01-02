// The button of Apple for AirPlay. Only the system can show the list of its TVs, thus this button is a part of the
// system that lies over the controls of the film.
#import <AVKit/AVKit.h>
#import <AppKit/AppKit.h>

extern void *blood_mac_nswindow(uint64_t host);

@interface AirButton : AVRoutePickerView <AVRoutePickerViewDelegate>
@property(nonatomic) BOOL open;
@end
@implementation AirButton
- (void)routePickerViewWillBeginPresentingRoutes:(AVRoutePickerView *)v { (void)v; _open = YES; }
- (void)routePickerViewDidEndPresentingRoutes:(AVRoutePickerView *)v { (void)v; _open = NO; }
@end

static AirButton *button;

// Puts the button in the window, with its right side this far from the edge. The result is true while its list is open.
bool media_air_show(uint64_t host, AVPlayer *player, double right, double bottom, double size) {
    NSWindow *window = (__bridge NSWindow *)blood_mac_nswindow(host);
    NSView *root = window.contentView;
    if (!root) return false;
    if (!button) {
        button = [[AirButton alloc] initWithFrame:NSZeroRect];
        button.delegate = button;
        button.routePickerButtonBordered = NO;
        [button setRoutePickerButtonColor:NSColor.whiteColor forState:AVRoutePickerViewButtonStateNormal];
        [button setRoutePickerButtonColor:NSColor.whiteColor forState:AVRoutePickerViewButtonStateNormalHighlighted];
        button.toolTip = @"AirPlay";
    }
    if (button.superview != root) [root addSubview:button];
    if (button.player != player) button.player = player;
    double high = root.bounds.size.height;
    NSRect place = NSMakeRect(root.bounds.size.width - right - size, root.isFlipped ? high - bottom - size : bottom, size, size);
    if (!NSEqualRects(place, button.frame)) button.frame = place;
    button.hidden = NO;
    return button.open;
}

// The button goes away with the controls.
void media_air_hide(bool over) {
    button.hidden = YES;
    if (over) button.player = nil;
}

bool media_air_plays(AVPlayer *player) { return player.externalPlaybackActive; }

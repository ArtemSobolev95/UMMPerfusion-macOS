//
//  UMMPMainWindowController.m — the one UMMPerfusion window with tabs (IsiX port).
//
//  Copyright (c) 2026 Artem Sobolev. BSD 3-Clause licence (see LICENSE).
//

#import "UMMPMainWindowController.h"
#import "UMMPPanelController.h"
#import "UMMPCurvesController.h"
#import "UMMPDSCToolsController.h"
#import "UMMPDeltaT1Controller.h"

static UMMPMainWindowController *UMMPMainShared = nil;

// Document view of the scrolling tabs: content starts at the top.
@interface UMMPFlippedView : NSView
@end
@implementation UMMPFlippedView
- (BOOL)isFlipped { return YES; }
@end
static const CGFloat UMMPHeaderHeight = 40.0;   // segmented control and margins above the tab
static const NSInteger UMMPTabCount = 4;
static const CGFloat UMMPPerfusionHeaderHeight = 32.0;

// Size of a tab (below the header) until the user resizes the window on it. Compact: the window floats
// above the viewers. Parameters and ΔT1 scroll. Order: UMMPTab; the Perfusion tab follows its panel.
static const NSSize UMMPDefaultTabSizes[4] = { {0, 0}, {640, 430}, {640, 460}, {640, 460} };

static NSString *UMMPTabSizeKey(NSInteger tab)   // preferences of the viewer application
{
    return [NSString stringWithFormat:@"UMMPTabSize%ld", (long)tab];
}

@interface UMMPMainWindowController (Hosting)
- (BOOL)hostsController:(id)controller;
@end

NSWindow *UMMPHostWindow(NSWindowController *controller)
{
    // Only asks the existing window: must not create controllers (they call this while being set up).
    if (UMMPMainShared && controller && [UMMPMainShared hostsController:controller])
        return [UMMPMainShared window];
    return [controller window];
}

@interface UMMPMainWindowController ()
{
    NSSegmentedControl *_segment;
    NSTabView *_tabs;
    NSSize _sizes[4];        // content size of each tab (below the header)
    NSSize _minSizes[4];
    id _controllers[4];      // not retained: shared controllers / the perfusion panel
    UMMPPanelController *_panel;   // not retained; it releases itself when its window closes
    NSView *_perfusionView;        // the panel's current view, shown in the first tab
    NSView *_placeholder;
    NSView *_perfusionHeader;      // the panel's toolbar controls: algorithm menu, settings button
    BOOL _drawerWasOpen;
    BOOL _closing;
    CGFloat _minWidth;
}
@end

@implementation UMMPMainWindowController

+ (UMMPMainWindowController *)sharedController
{
    if (!UMMPMainShared) UMMPMainShared = [[UMMPMainWindowController alloc] init];
    return UMMPMainShared;
}

- (id)init
{
    NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 480, 560)
                                                 styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                           NSWindowStyleMaskResizable | NSWindowStyleMaskUtilityWindow
                                                   backing:NSBackingStoreBuffered defer:YES] autorelease];
    self = [super initWithWindow:panel];
    if (!self) return nil;

    NSString *version = [[[NSBundle bundleForClass:[self class]] infoDictionary] valueForKey:@"CFBundleShortVersionString"];
    [panel setTitle:[NSString stringWithFormat:@"UMMPerfusion %@", version ?: @""]];
    // Like the windows it replaces: stays above the viewers, hidden while IsiX is in the background.
    [panel setFloatingPanel:YES];
    [panel setLevel:NSFloatingWindowLevel];
    [panel setHidesOnDeactivate:YES];
    [panel setBecomesKeyOnlyIfNeeded:NO];
    [panel setCollectionBehavior:NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorMoveToActiveSpace];
    [panel setReleasedWhenClosed:NO];
    [panel setDelegate:self];

    NSView *content = [panel contentView];
    _segment = [NSSegmentedControl segmentedControlWithLabels:@[@"DSC/DCE Perfusion", @"Time Curves", @"Parameters", @"ΔT1"]
                                                 trackingMode:NSSegmentSwitchTrackingSelectOne
                                                       target:self action:@selector(segmentChanged:)];
    [_segment setControlSize:NSControlSizeSmall];
    [_segment setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
    [_segment setSegmentStyle:NSSegmentStyleRounded];
    [_segment setToolTip:@"DSC/DCE Perfusion: maps of the 4D series · Time Curves: curves of the ROIs · "
                         @"Parameters: calculation options, ROI statistics, sRCBV, AIF check · ΔT1: ΔT1 map and tumour burden"];
    [_segment setTranslatesAutoresizingMaskIntoConstraints:NO];
    [_segment sizeToFit];
    _minWidth = MAX(400.0, [_segment fittingSize].width + 24.0);

    _tabs = [[[NSTabView alloc] init] autorelease];
    [_tabs setTabViewType:NSNoTabsNoBorder];
    [_tabs setTranslatesAutoresizingMaskIntoConstraints:NO];
    for (NSInteger i = 0; i < UMMPTabCount; i++) {
        NSTabViewItem *item = [[[NSTabViewItem alloc] initWithIdentifier:@(i)] autorelease];
        [item setView:[[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 520)] autorelease]];
        [_tabs addTabViewItem:item];
    }
    [content addSubview:_segment];
    [content addSubview:_tabs];
    [NSLayoutConstraint activateConstraints:@[
        [[_segment topAnchor] constraintEqualToAnchor:[content topAnchor] constant:8],
        [[_segment centerXAnchor] constraintEqualToAnchor:[content centerXAnchor]],
        [[_tabs topAnchor] constraintEqualToAnchor:[content topAnchor] constant:UMMPHeaderHeight],
        [[_tabs leadingAnchor] constraintEqualToAnchor:[content leadingAnchor]],
        [[_tabs trailingAnchor] constraintEqualToAnchor:[content trailingAnchor]],
        [[_tabs bottomAnchor] constraintEqualToAnchor:[content bottomAnchor]]]];

    // First tab without a 4D viewer
    NSTextField *note = [NSTextField wrappingLabelWithString:
        @"DSC/DCE perfusion maps are calculated on a 4D series.\n\n"
        @"Open the DSC or DCE series in a viewer, make it the active viewer, then click the UMMPerfusion "
        @"toolbar button (or Plugins › Image Filters › UMMPerfusion).\n\n"
        @"Time Curves, Parameters and ΔT1 work on any viewer."];
    [note setTextColor:[NSColor secondaryLabelColor]];
    [note setTranslatesAutoresizingMaskIntoConstraints:NO];
    _placeholder = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 220)];
    [_placeholder addSubview:note];
    [NSLayoutConstraint activateConstraints:@[
        [[note leadingAnchor] constraintEqualToAnchor:[_placeholder leadingAnchor] constant:20],
        [[note trailingAnchor] constraintEqualToAnchor:[_placeholder trailingAnchor] constant:-20],
        [[note topAnchor] constraintEqualToAnchor:[_placeholder topAnchor] constant:16]]];
    _sizes[UMMPTabPerfusion] = NSMakeSize(_minWidth, 200);
    _minSizes[UMMPTabPerfusion] = _sizes[UMMPTabPerfusion];
    [self placePerfusionContent:_placeholder];

    UMMPMainShared = self;   // the hosted controllers ask UMMPHostWindow() while being set up
    [self host:[UMMPCurvesController sharedController] inTab:UMMPTabCurves scroll:NO];
    // Parameters and ΔT1 are taller than many screens: they scroll inside the tab.
    [self host:[UMMPDSCToolsController sharedController] inTab:UMMPTabParameters scroll:YES];
    [self host:[UMMPDeltaT1Controller sharedController] inTab:UMMPTabDeltaT1 scroll:YES];

    [_segment setSelectedSegment:UMMPTabPerfusion];
    [_tabs selectTabViewItemAtIndex:UMMPTabPerfusion];
    [self resizeForTab:UMMPTabPerfusion];
    [panel center];
    return self;
}

- (void)dealloc
{
    [_placeholder release];
    [_perfusionHeader release];
    [super dealloc];
}

#pragma mark - Hosting

// Moves the content view of a controller's own window into a tab; the window itself is never shown.
- (void)host:(NSWindowController *)controller inTab:(UMMPTab)tab scroll:(BOOL)scroll
{
    NSWindow *w = [controller window];
    NSView *v = [[w contentView] retain];
    NSRect minRect = [w contentRectForFrameRect:NSMakeRect(0, 0, [w minSize].width, [w minSize].height)];
    [w setContentView:[[[NSView alloc] initWithFrame:[v frame]] autorelease]];
    NSView *container = [[_tabs tabViewItemAtIndex:tab] view];
    if (scroll) {
        // The content keeps at least its old minimum height and scrolls when the tab is lower.
        CGFloat natural = MAX(minRect.size.height, 200.0);
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame:[container bounds]] autorelease];
        [sv setHasVerticalScroller:YES];
        [sv setHasHorizontalScroller:NO];
        [sv setAutohidesScrollers:YES];
        [sv setDrawsBackground:NO];
        [sv setBorderType:NSNoBorder];
        [sv setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        UMMPFlippedView *doc = [[[UMMPFlippedView alloc] initWithFrame:NSMakeRect(0, 0, [container bounds].size.width, natural)] autorelease];
        [doc setTranslatesAutoresizingMaskIntoConstraints:NO];
        [v setTranslatesAutoresizingMaskIntoConstraints:NO];
        [doc addSubview:v];
        [sv setDocumentView:doc];
        NSClipView *clip = [sv contentView];
        NSLayoutConstraint *fill = [[doc heightAnchor] constraintEqualToAnchor:[clip heightAnchor]];
        [fill setPriority:NSLayoutPriorityDefaultLow];
        [NSLayoutConstraint activateConstraints:@[
            [[v leadingAnchor] constraintEqualToAnchor:[doc leadingAnchor]],
            [[v trailingAnchor] constraintEqualToAnchor:[doc trailingAnchor]],
            [[v topAnchor] constraintEqualToAnchor:[doc topAnchor]],
            [[v bottomAnchor] constraintEqualToAnchor:[doc bottomAnchor]],
            [[doc leadingAnchor] constraintEqualToAnchor:[clip leadingAnchor]],
            [[doc topAnchor] constraintEqualToAnchor:[clip topAnchor]],
            [[doc widthAnchor] constraintEqualToAnchor:[clip widthAnchor]],
            [[doc heightAnchor] constraintGreaterThanOrEqualToConstant:natural],
            fill]];
        [container addSubview:sv];
        minRect.size.height = 300.0;   // the window may be lower than the content now
    } else {
        [v setTranslatesAutoresizingMaskIntoConstraints:YES];
        [v setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [v setFrame:[container bounds]];
        [container addSubview:v];
    }
    [v release];
    _controllers[tab] = controller;
    // The size the user last gave this tab, else the compact default.
    _sizes[tab] = UMMPDefaultTabSizes[tab];
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:UMMPTabSizeKey(tab)];
    if (saved) {
        NSSize size = NSSizeFromString(saved);
        if (size.width > 0 && size.height > 0) _sizes[tab] = size;
    }
    _minSizes[tab] = NSMakeSize(MAX(minRect.size.width, _minWidth), minRect.size.height);
    if (_sizes[tab].width < _minSizes[tab].width) _sizes[tab].width = _minSizes[tab].width;
    if (_sizes[tab].height < _minSizes[tab].height) _sizes[tab].height = _minSizes[tab].height;
}

- (void)placePerfusionContent:(NSView *)view
{
    NSView *container = [[_tabs tabViewItemAtIndex:UMMPTabPerfusion] view];
    for (NSView *sub in [[[container subviews] copy] autorelease]) [sub removeFromSuperview];
    if (!view) return;
    NSSize containerSize = _sizes[UMMPTabPerfusion];
    [container setFrameSize:containerSize];
    if (view == _placeholder) {
        [view setTranslatesAutoresizingMaskIntoConstraints:YES];
        [view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [view setFrame:NSMakeRect(0, 0, containerSize.width, containerSize.height)];
    } else {
        // The panel's views have fixed sizes: centred at the top of the tab, below the algorithm menu.
        CGFloat top = containerSize.height;
        if (_perfusionHeader) {
            [_perfusionHeader setFrame:NSMakeRect(0, top - UMMPPerfusionHeaderHeight, containerSize.width, UMMPPerfusionHeaderHeight)];
            [_perfusionHeader setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
            [container addSubview:_perfusionHeader];
            top -= UMMPPerfusionHeaderHeight;
        }
        NSSize s = [view frame].size;
        [view setTranslatesAutoresizingMaskIntoConstraints:YES];
        [view setAutoresizingMask:NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin];
        [view setFrameOrigin:NSMakePoint(floor((containerSize.width - s.width) / 2.0), top - s.height)];
    }
    [container addSubview:view];
}

- (void)attachPerfusionPanel:(UMMPPanelController *)panel
{
    _panel = panel;
    _controllers[UMMPTabPerfusion] = panel;
    _drawerWasOpen = NO;
    // The ROI curve chart is a drawer of the panel window: attach it to this window.
    [[panel drawer] setParentWindow:[self window]];
    // The algorithm menu and the settings button are toolbar items of the panel window: shown in a
    // row at the top of the tab instead.
    [_perfusionHeader release];
    _perfusionHeader = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, _minWidth, UMMPPerfusionHeaderHeight)];
    // The panel window is never shown, so its toolbar never builds its items: take the algorithm menu
    // from the panel's outlet and make an equivalent settings button.
    NSView *left = [panel algorithmPopUpButton];
    [left removeFromSuperview];
    NSButton *prefs = [NSButton buttonWithImage:[NSImage imageNamed:NSImageNameActionTemplate]
                                         target:panel action:@selector(pushPrefButton:)];
    [prefs setBezelStyle:NSBezelStyleTexturedRounded];
    [prefs setControlSize:NSControlSizeSmall];
    [prefs setToolTip:@"Presets and settings: open the preset window, change settings and create your own profile"];
    [prefs setFrame:NSMakeRect(0, 0, 30, 24)];
    NSView *right = prefs;
    if (left) {
        NSRect f = [left frame];
        [left setFrame:NSMakeRect(12, floor((UMMPPerfusionHeaderHeight - f.size.height) / 2.0), 230, f.size.height)];
        [left setAutoresizingMask:NSViewMaxXMargin];
        [_perfusionHeader addSubview:left];
    }
    if (right) {
        NSRect f = [right frame];
        [right setFrame:NSMakeRect(_minWidth - 12 - f.size.width, floor((UMMPPerfusionHeaderHeight - f.size.height) / 2.0), f.size.width, f.size.height)];
        [right setAutoresizingMask:NSViewMinXMargin];
        [_perfusionHeader addSubview:right];
    }
}

- (void)setPerfusionView:(NSView *)view size:(NSSize)size
{
    if (!view) return;
    _perfusionView = view;
    NSSize s = size;
    if (s.width <= 0 || s.height <= 0) s = [view frame].size;
    _sizes[UMMPTabPerfusion] = NSMakeSize(MAX(s.width, _minWidth), s.height + (_perfusionHeader ? UMMPPerfusionHeaderHeight : 0));
    _minSizes[UMMPTabPerfusion] = _sizes[UMMPTabPerfusion];
    [self placePerfusionContent:view];
    if ([self selectedTab] == UMMPTabPerfusion) [self resizeForTab:UMMPTabPerfusion];
}

- (void)perfusionPanelWillClose:(UMMPPanelController *)panel
{
    if (panel != _panel) return;
    NSDrawer *drawer = [panel drawer];
    [drawer close];
    [drawer setParentWindow:nil];
    _drawerWasOpen = NO;
    _panel = nil;
    _perfusionView = nil;
    [_perfusionHeader removeFromSuperview];
    [_perfusionHeader autorelease];   // owns the panel's algorithm menu: keep it until the panel has finished closing
    _perfusionHeader = nil;
    _controllers[UMMPTabPerfusion] = nil;
    _sizes[UMMPTabPerfusion] = NSMakeSize(_minWidth, 200);
    _minSizes[UMMPTabPerfusion] = _sizes[UMMPTabPerfusion];
    [self placePerfusionContent:_placeholder];
    if ([self selectedTab] == UMMPTabPerfusion && [[self window] isVisible] && !_closing)
        [self resizeForTab:UMMPTabPerfusion];
}

- (void)openPerfusionChart
{
    NSDrawer *drawer = [_panel drawer];
    if (!drawer) return;
    if ([self selectedTab] == UMMPTabPerfusion) [drawer open];
    else _drawerWasOpen = YES;
}

- (void)closePerfusionChart
{
    _drawerWasOpen = NO;
    [[_panel drawer] close];
}

- (void)prepareTabsForViewer:(ViewerController *)viewer filter:(UMMPerfusionFilter *)filter
{
    [[UMMPCurvesController sharedController] prepareForViewer:viewer];
    [[UMMPDSCToolsController sharedController] prepareForViewer:viewer filter:filter];
    [[UMMPDeltaT1Controller sharedController] prepareWithFilter:filter];
}

- (BOOL)hostsController:(id)controller
{
    for (NSInteger i = UMMPTabCurves; i < UMMPTabCount; i++) if (_controllers[i] == controller) return YES;
    return NO;
}

#pragma mark - Tabs

- (UMMPTab)selectedTab
{
    return (UMMPTab)[_tabs indexOfTabViewItem:[_tabs selectedTabViewItem]];
}

- (void)segmentChanged:(id)sender
{
    [self selectTab:(UMMPTab)[_segment selectedSegment]];
}

- (void)showTab:(UMMPTab)tab
{
    [self selectTab:tab];
    [self showWindow:nil];
    [[self window] makeKeyAndOrderFront:nil];
}

- (void)selectTab:(UMMPTab)tab
{
    if (tab < 0 || tab >= UMMPTabCount) return;
    UMMPTab old = [self selectedTab];
    NSWindow *w = [self window];
    if (old != tab && old != UMMPTabPerfusion && [w isVisible]) {
        // keep the size the user gave the tab he leaves
        _sizes[old] = [self currentTabSize];
    }
    NSDrawer *drawer = [_panel drawer];
    if (old == UMMPTabPerfusion && tab != UMMPTabPerfusion && drawer &&
        ([drawer state] == NSDrawerOpenState || [drawer state] == NSDrawerOpeningState)) {
        _drawerWasOpen = YES;
        [drawer close];
    }
    [_tabs selectTabViewItemAtIndex:tab];
    [_segment setSelectedSegment:tab];
    [self resizeForTab:tab];
    if (tab == UMMPTabPerfusion && _drawerWasOpen && drawer) {
        _drawerWasOpen = NO;
        [drawer open];
    }
    id controller = _controllers[tab];
    if (tab != UMMPTabPerfusion && [controller respondsToSelector:@selector(windowDidBecomeKey:)])
        [controller windowDidBecomeKey:[NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:w]];   // e.g. Parameters re-reads its settings and the open viewers
}

// Size of the window content below the header.
- (NSSize)currentTabSize
{
    NSSize s = [[self window] contentRectForFrameRect:[[self window] frame]].size;
    return NSMakeSize(s.width, s.height - UMMPHeaderHeight);
}

// Window size for a tab; the top-left corner stays where it is.
- (void)resizeForTab:(UMMPTab)tab
{
    NSWindow *w = [self window];
    NSSize s = _sizes[tab];
    NSSize contentSize = NSMakeSize(MAX(s.width, _minWidth), s.height + UMMPHeaderHeight);
    NSSize minContent = NSMakeSize(MAX(_minSizes[tab].width, _minWidth), _minSizes[tab].height + UMMPHeaderHeight);
    // never taller or wider than the screen (the title bar included)
    NSRect screenRect = [[w screen] ?: [NSScreen mainScreen] visibleFrame];
    NSSize chrome = [w frameRectForContentRect:NSMakeRect(0, 0, 100, 100)].size;
    CGFloat maxH = screenRect.size.height - (chrome.height - 100), maxW = screenRect.size.width - (chrome.width - 100);
    contentSize = NSMakeSize(MIN(contentSize.width, maxW), MIN(contentSize.height, maxH));
    minContent = NSMakeSize(MIN(minContent.width, maxW), MIN(minContent.height, maxH));
    if (tab == UMMPTabPerfusion) {
        [w setContentMinSize:contentSize];
        [w setContentMaxSize:contentSize];
    } else {
        [w setContentMinSize:minContent];
        [w setContentMaxSize:NSMakeSize(FLT_MAX, FLT_MAX)];
    }
    NSRect oldContent = [w contentRectForFrameRect:[w frame]];
    NSRect newContent = NSMakeRect(NSMinX(oldContent), NSMaxY(oldContent) - contentSize.height,
                                   contentSize.width, contentSize.height);
    NSRect frame = [w frameRectForContentRect:newContent];
    // keep the window on its screen
    NSRect visible = [[w screen] ?: [NSScreen mainScreen] visibleFrame];
    if (NSMinY(frame) < NSMinY(visible)) frame.origin.y = NSMinY(visible);
    if (NSMaxY(frame) > NSMaxY(visible)) frame.origin.y = MAX(NSMinY(visible), NSMaxY(visible) - frame.size.height);
    if (NSMaxX(frame) > NSMaxX(visible)) frame.origin.x = MAX(NSMinX(visible), NSMaxX(visible) - frame.size.width);
    [w setFrame:frame display:YES animate:NO];
}

#pragma mark - Window

// Resized by the user: this tab opens with this size from now on, also after a restart.
- (void)windowDidEndLiveResize:(NSNotification *)note
{
    UMMPTab tab = [self selectedTab];
    if (tab == UMMPTabPerfusion) return;   // fixed size
    _sizes[tab] = [self currentTabSize];
    [[NSUserDefaults standardUserDefaults] setObject:NSStringFromSize(_sizes[tab]) forKey:UMMPTabSizeKey(tab)];
}

- (void)windowDidBecomeKey:(NSNotification *)note
{
    UMMPTab tab = [self selectedTab];
    id controller = _controllers[tab];
    if (tab != UMMPTabPerfusion && [controller respondsToSelector:@selector(windowDidBecomeKey:)])
        [controller windowDidBecomeKey:note];
}

- (void)windowWillClose:(NSNotification *)note
{
    if ([note object] != [self window]) return;
    // Closing the window ends the perfusion panel of the 4D viewer, as closing its own window did.
    if (_panel) {
        _closing = YES;
        [[_panel window] close];   // its cleanup calls -perfusionPanelWillClose:
        _closing = NO;
    }
}

@end

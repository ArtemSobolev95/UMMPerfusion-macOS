//
//  UMMPMainWindowController.h — the one UMMPerfusion window (IsiX port).
//
//  The plugin used to open three separate windows from three menu items (UMMPerfusion,
//  UMMPerfusion DSC Tools, UMMPerfusion Time Curves) plus a fourth for ΔT1. This window hosts them
//  as tabs: "DSC/DCE Perfusion" (the original UMMPerfusion panel of the 4D viewer), "Time Curves",
//  "Parameters" (formerly DSC Tools) and "ΔT1" (ΔT1 & Tumour Burden).
//
//  The controllers of the tabs are unchanged: their content views are moved into the tabs, and
//  sheets and alerts they show go to this window (UMMPHostWindow). Their own panels are never shown.
//
//  Copyright (c) 2026 Artem Sobolev. BSD 3-Clause licence (see LICENSE).
//

#import <Cocoa/Cocoa.h>

@class ViewerController;
@class UMMPerfusionFilter;
@class UMMPPanelController;

typedef NS_ENUM(NSInteger, UMMPTab) {
    UMMPTabPerfusion = 0,
    UMMPTabCurves = 1,
    UMMPTabParameters = 2,
    UMMPTabDeltaT1 = 3
};

@interface UMMPMainWindowController : NSWindowController <NSWindowDelegate>

+ (UMMPMainWindowController *)sharedController;

// Selects a tab and brings the window to the front.
- (void)showTab:(UMMPTab)tab;

// The Time Curves, Parameters and ΔT1 tabs work on this viewer (any viewer, not only 4D).
- (void)prepareTabsForViewer:(ViewerController *)viewer filter:(UMMPerfusionFilter *)filter;

// The UMMPerfusion panel of a 4D viewer (one at a time) shows its views in the first tab.
- (void)attachPerfusionPanel:(UMMPPanelController *)panel;
- (void)setPerfusionView:(NSView *)view size:(NSSize)size;
- (void)perfusionPanelWillClose:(UMMPPanelController *)panel;

// The ROI curve chart (drawer) of the perfusion panel: shown only while the DSC/DCE Perfusion tab is
// selected; asked for on another tab, it opens when that tab is selected again.
- (void)openPerfusionChart;
- (void)closePerfusionChart;

@end

// The window that sheets and alerts of a tab's controller should use: the UMMPerfusion window when
// the controller is hosted in it, else the controller's own window.
NSWindow *UMMPHostWindow(NSWindowController *controller);

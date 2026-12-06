//
//  UMMPerfusionFilter.m
//  UMMPerfusion
//
//  Copyright (c) 2012, Marcel Reich & Sven Kaiser & Markus Daab & Patrick Schülein & Engin Aslan
//  All rights reserved.
//

#import "UMMPerfusionFilter.h"
#import "UMMPPanelController.h"
#import <OsiriXAPI/Notifications.h>
//#import <OsiriXAPI/AppController.h>
#import "UMMPUserDefaults.h"
#import "UMMPDSCToolsController.h"
#import "UMMPCurvesController.h"
#import "UMMPDeltaT1Controller.h"
#import "UMMPMainWindowController.h"

@implementation UMMPerfusionFilter

- (void) initPlugin
{
    
}


- (long) filterImage:(NSString*) menuName
{
    // IsiX port: one window with tabs (UMMPMainWindowController) and one menu item / toolbar button.
    // The Time Curves, Parameters and dT1 tabs work on any viewer; the DSC/DCE Perfusion tab needs a 4D
    // viewer. The old menu titles are still accepted (toolbar items saved by an earlier version).
    UMMPMainWindowController *main = [UMMPMainWindowController sharedController];
    [main prepareTabsForViewer:viewerController filter:self];

    if ([menuName isEqualToString:@"UMMPerfusion Time Curves"]) { [main showTab:UMMPTabCurves]; return 0; }
    if ([menuName isEqualToString:@"UMMPerfusion DSC Tools"]) { [main showTab:UMMPTabParameters]; return 0; }
    if ([menuName isEqualToString:@"UMMPerfusion \u0394T1 & Tumour Burden"]) { [main showTab:UMMPTabDeltaT1]; return 0; }

    if ([viewerController maxMovieIndex] <= 1) {
        // not a 4D viewer (maps, T1 series ...): Parameters; the Perfusion tab explains what it needs
        [main showTab:[UMMPPanelController isOpen] ? UMMPTabPerfusion : UMMPTabParameters];
        return 0;
    }
    if (![UMMPPanelController isOpen]) {
        id wait = [viewerController startWaitWindow:@"Loading contents..."];
        [viewerController setROIToolTag:tOval]; // Usual oval ROITool used
        panel = [[UMMPPanelController alloc] initWithFilter:self andViewer:viewerController];
        [viewerController endWaitWindow:wait];
    }
    [main showTab:UMMPTabPerfusion];
    return 0;
}

/* Method by Andreas Klein @ Aycan 2011-08-02 */
- (ViewerController*) duplicateViewer:(ViewerController *)vc deleteROIs:(BOOL)deleteROIs
{
	long							i;
	NSInteger						x, y, z;
	ViewerController				*new2DViewer;
	unsigned char					*fVolumePtr;
	
	// We will read our current series, and duplicate it by creating a new series!
	
	// First calculate the amount of memory needed for the new serie
	NSArray		*pixList = [vc pixList];
	DCMPix		*curPix;
	long		mem = 0;
	
	for( i = 0; i < [pixList count]; i++)
	{
		curPix = [pixList objectAtIndex: i];
		mem += [curPix pheight] * [curPix pwidth] * 4;		// each pixel contains either a 32-bit float or a 32-bit ARGB value
	}
	
	fVolumePtr = malloc( mem);	// ALWAYS use malloc for allocating memory !
	if( fVolumePtr)
	{
		// Copy the source series in the new one !
		memcpy( fVolumePtr, [vc volumePtr], mem);
		
		// Create a NSData object to control the new pointer
		NSData		*volumeData = [[[NSData alloc] initWithBytesNoCopy:fVolumePtr length:mem freeWhenDone:YES] autorelease];
		
		// Now copy the DCMPix with the new fVolumePtr
		NSMutableArray *newPixList = [NSMutableArray arrayWithCapacity:0];
		for( i = 0; i < [pixList count]; i++)
		{
			curPix = [[[pixList objectAtIndex: i] copy] autorelease];
			[curPix setfImage: (float*) (fVolumePtr + [curPix pheight] * [curPix pwidth] * 4 * i)];
			[newPixList addObject: curPix];
		}
		
		// We don't need to duplicate the DicomFile array, because it is identical!
		
		// A 2D Viewer window needs 3 things:
		// A mutable array composed of DCMPix objects
		// A mutable array composed of DicomFile objects
		// Number of DCMPix and DicomFile has to be EQUAL !
		// NSData volumeData contains the images, represented in the DCMPix objects
		new2DViewer = [vc newWindow:newPixList :[vc fileList] :volumeData];
		
		//[new2DViewer roiDeleteAll:self];
		[new2DViewer addToUndoQueue: @"roi"];
		
		if (deleteROIs) {
			DCMView *imageView = [new2DViewer imageView];
			[imageView stopROIEditingForce: YES];
			
			for( y = 0; y < [new2DViewer maxMovieIndex]; y++)
			{
				NSMutableArray *pixList = [new2DViewer pixList:y];
				NSMutableArray *roiList = [new2DViewer roiList:y];
				
				for( x = 0; x < [pixList count]; x++)
				{
					for( z = [roiList count]-1; z >= 0 ; z--)
					{
						ROI *curROI = [roiList objectAtIndex:z];
						
						if(curROI.locked == NO)
						{
							[[NSNotificationCenter defaultCenter] postNotificationName: OsirixRemoveROINotification object:curROI userInfo: nil];
							[roiList removeObject: curROI];
						}
					}
				}
			}
			
			[imageView setIndex: [imageView curImage]];
		}
		return new2DViewer;
	}
	
	return nil;
}

@end

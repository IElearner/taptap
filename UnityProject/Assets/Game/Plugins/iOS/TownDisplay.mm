// SPDX-License-Identifier: AGPL-3.0-only
#import <UIKit/UIKit.h>

// Unity UI and input call this on the main thread. Read the actual screen scale;
// do not infer a device pixel ratio from a device model or its reported DPI.
extern "C" double mk_town_ios_pixel_ratio(void)
{
    return (double)[UIScreen mainScreen].scale;
}

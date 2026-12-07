#import <UIKit/UIKit.h>

// UILabel on the iPod's iOS 6 runtime paints an opaque white rectangle behind
// its text unless a background color is set explicitly. Every label in this app
// is meant to sit on a card, so SLLabel clears the background once at creation.
// Labels that need a real background (chips, toasts) still assign one after.
@interface SLLabel : UILabel
@end

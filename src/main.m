#import <UIKit/UIKit.h>
#import "SLAppDelegate.h"

int main(int argc, char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSLog(@"SLEEPY_PROBE main before UIApplicationMain");
    int ret = UIApplicationMain(argc, argv, nil, NSStringFromClass([SLAppDelegate class]));
    NSLog(@"SLEEPY_PROBE main after UIApplicationMain");
    [pool release];
    return ret;
}

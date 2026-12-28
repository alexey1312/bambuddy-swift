// A helper of store_pictures_mac.sh. It runs only on a CI machine: it adds a display and makes it the main one.
//   mac_pictures display                 adds a display of 1440 x 900 points at 2x, until the process ends
//   mac_pictures window PID              the number of the largest usual window of a process
//   mac_pictures frame IN OUT            puts the picture of a window on a page of 2880 x 1800 pixels
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>

// CoreGraphics has these classes, but no public header.
@interface CGVirtualDisplayDescriptor : NSObject
@property(strong) dispatch_queue_t queue;
@property(copy) NSString *name;
@property uint32_t maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(uint32_t)width height:(uint32_t)height refreshRate:(double)rate;
@end
@interface CGVirtualDisplaySettings : NSObject
@property uint32_t hiDPI;
@property(copy) NSArray *modes;
@end
@interface CGVirtualDisplay : NSObject
@property(readonly) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

static int addDisplay(void) {
  CGVirtualDisplayDescriptor *descriptor = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
  descriptor.queue = dispatch_get_main_queue();
  descriptor.name = @"Layerbay";
  descriptor.maxPixelsWide = 2880;
  descriptor.maxPixelsHigh = 1800;
  descriptor.sizeInMillimeters = CGSizeMake(330, 206);
  descriptor.vendorID = 0x1234;
  descriptor.productID = 0x1234;
  descriptor.serialNum = 1;
  CGVirtualDisplay *display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
  CGVirtualDisplaySettings *settings = [NSClassFromString(@"CGVirtualDisplaySettings") new];
  settings.hiDPI = 1;
  settings.modes = @[ [[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:1440 height:900 refreshRate:60] ];
  if (!display || ![display applySettings:settings]) return 1;
  [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3]];
  CGDirectDisplayID old = CGMainDisplayID();
  CGDisplayConfigRef change;
  CGBeginDisplayConfiguration(&change);
  CGConfigureDisplayOrigin(change, display.displayID, 0, 0);
  if (old != display.displayID) CGConfigureDisplayOrigin(change, old, 1440, 0);
  CGCompleteDisplayConfiguration(change, kCGConfigureForSession);
  CGDisplayModeRef mode = CGDisplayCopyDisplayMode(display.displayID);
  printf("display %u main %u, %zu points, %zu pixels\n", display.displayID, CGMainDisplayID(),
         CGDisplayModeGetWidth(mode), CGDisplayModeGetPixelWidth(mode));
  fflush(stdout);
  [NSRunLoop.mainRunLoop run];
  while (true) sleep(60);
}

static int findWindow(int process) {
  NSArray *windows = CFBridgingRelease(
      CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID));
  double largest = 0;
  int number = 0;
  for (NSDictionary *window in windows) {
    if ([window[@"kCGWindowOwnerPID"] intValue] != process || [window[@"kCGWindowLayer"] intValue] != 0) continue;
    double size = [window[@"kCGWindowBounds"][@"Width"] doubleValue] * [window[@"kCGWindowBounds"][@"Height"] doubleValue];
    if (size > largest) {
      largest = size;
      number = [window[@"kCGWindowNumber"] intValue];
    }
  }
  if (number) printf("%d\n", number);
  return number ? 0 : 1;
}

static int frame(NSString *from, NSString *to) {
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:from], NULL);
  CGImageRef window = source ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;
  if (!window) return 1;
  double width = CGImageGetWidth(window), height = CGImageGetHeight(window);
  double scale = MIN(1, MIN(2720 / width, 1640 / height));
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  // The App Store refuses a picture with transparency.
  CGContextRef page = CGBitmapContextCreate(NULL, 2880, 1800, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
  CGFloat colors[] = {0.10, 0.36, 0.40, 1, 0.05, 0.17, 0.22, 1};
  CGGradientRef gradient = CGGradientCreateWithColorComponents(space, colors, NULL, 2);
  CGContextDrawLinearGradient(page, gradient, CGPointMake(0, 1800), CGPointMake(2880, 0), 0);
  CGContextSetShadowWithColor(page, CGSizeMake(0, -24), 70, [NSColor colorWithWhite:0 alpha:0.5].CGColor);
  CGContextSetInterpolationQuality(page, kCGInterpolationHigh);
  CGRect place = CGRectMake((2880 - width * scale) / 2, (1800 - height * scale) / 2, width * scale, height * scale);
  CGContextDrawImage(page, CGRectIntegral(place), window);
  CGImageDestinationRef file = CGImageDestinationCreateWithURL(
      (__bridge CFURLRef)[NSURL fileURLWithPath:to], CFSTR("public.png"), 1, NULL);
  CGImageDestinationAddImage(file, CGBitmapContextCreateImage(page), NULL);
  printf("window %.0f x %.0f\n", width, height);
  return CGImageDestinationFinalize(file) ? 0 : 1;
}

int main(int count, char **values) {
  @autoreleasepool {
    if (count == 2 && !strcmp(values[1], "display")) return addDisplay();
    if (count == 3 && !strcmp(values[1], "window")) return findWindow(atoi(values[2]));
    if (count == 4 && !strcmp(values[1], "frame")) return frame(@(values[2]), @(values[3]));
    return 2;
  }
}

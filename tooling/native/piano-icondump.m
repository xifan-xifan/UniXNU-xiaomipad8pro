// What IconServices actually hands the Dock, written to a PNG with no Dock and no window in the way.
//
// The dock tile for 联系人 (com.apple.AddressBook) carries a blue/orange/green strip along its right edge on the panel, and the
// panel is pixel-identical to WindowServer's own composition, so the question is one level up: does the icon itself come back
// striped? `NSWorkspace iconForFile:` is exactly the call the Dock makes, and it needs no GUI session, so this answers it over ssh.
//
//   piano-icondump /System/Applications/Contacts.app /tmp/contacts.png 128
//
// It writes one file and changes nothing.
#import <AppKit/AppKit.h>

int main(int argc, const char **argv) {
  @autoreleasepool {
    if (argc < 3) { fprintf(stderr, "usage: piano-icondump APP.png-or-APP.app OUTPUT.PNG [side]\n"); return 2; }
    CGFloat side = (argc > 3) ? atof(argv[3]) : 128;
    NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:[NSString stringWithUTF8String:argv[1]]];
    if (!icon) { fprintf(stderr, "iconForFile returned nothing\n"); return 1; }
    NSRect r = NSMakeRect(0, 0, side, side);
    [icon setSize:NSMakeSize(side, side)];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)side pixelsHigh:(NSInteger)side
                     bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                   colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    [icon drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
    [NSGraphicsContext restoreGraphicsState];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    BOOL ok = [png writeToFile:[NSString stringWithUTF8String:argv[2]] atomically:YES];
    NSSize natural = [icon size];
    printf("%s: %ldx%ld representations=%ld natural=%.0fx%.0f written=%d\n", argv[1],
           (long)[rep pixelsWide], (long)[rep pixelsHigh], (long)[icon representations].count,
           natural.width, natural.height, ok);
    for (NSUInteger i = 0; i < [icon representations].count; i++) {
      NSImageRep *ir = [icon representations][i];
      printf("  rep %lu %ldx%ld alpha=%d\n", (unsigned long)i, (long)[ir pixelsWide], (long)[ir pixelsHigh], (int)[ir hasAlpha]);
    }
    return ok ? 0 : 1;
  }
}

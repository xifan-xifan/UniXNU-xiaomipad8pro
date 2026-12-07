// piano-wifi-scan: list what CoreWLAN reports for one interface, unfiltered, so a zero-candidate boot join
// can be told apart from a redacted SSID (the kernel's own list is a separate count: docs/drivers/wifi.md).
// Built on the host against the macOS SDK, run as root on the board.
//   piano-wifi-scan [-i en0] [-n rounds]
#import <Foundation/Foundation.h>
#import <CoreWLAN/CoreWLAN.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString *StringField(id object, NSString *name) {
  SEL selector = NSSelectorFromString(name);
  if (![object respondsToSelector:selector]) return nil;
  id value = ((id (*)(id, SEL))objc_msgSend)(object, selector);
  return [value isKindOfClass:[NSString class]] ? value : nil;
}

int main(int argc, const char **argv) {
  @autoreleasepool {
    NSString *ifaceName = @"en0";
    int rounds = 1;
    for (int i = 1; i < argc; ++i) {
      if (!strcmp(argv[i], "-i") && i + 1 < argc) ifaceName = @(argv[++i]);
      else if (!strcmp(argv[i], "-n") && i + 1 < argc) rounds = atoi(argv[++i]);
    }
    CWInterface *iface = [[CWWiFiClient sharedWiFiClient] interfaceWithName:ifaceName];
    if (!iface) { fprintf(stderr, "no interface %s\n", ifaceName.UTF8String); return 2; }
    NSString *own = StringField(iface, @"ssid");
    NSString *country = StringField(iface, @"countryCode");
    printf("interface=%s ssid=%s country=%s\n", ifaceName.UTF8String,
           own.length ? own.UTF8String : "(none)", country.length ? country.UTF8String : "(none)");
    for (int round = 1; round <= rounds; ++round) {
      NSError *error = nil;
      NSSet<CWNetwork *> *found = [iface scanForNetworksWithSSID:nil error:&error];
      if (error) printf("round=%d error=%s code=%ld\n", round,
                        error.localizedDescription.UTF8String, (long)error.code);
      printf("round=%d networks=%lu\n", round, (unsigned long)found.count);
      NSMutableArray *rows = [NSMutableArray array];
      for (CWNetwork *net in found) {
        NSNumber *rssi = [net valueForKey:@"rssi"];
        id channel = [net valueForKey:@"wlanChannel"];
        NSNumber *number = [channel isKindOfClass:[NSObject class]] ? [channel valueForKey:@"channelNumber"] : nil;
        NSString *ssid = StringField(net, @"ssidString");
        [rows addObject:[NSString stringWithFormat:@"rssi=%@ ch=%@ \"%@\"",
                         rssi ?: @"?", number ?: @"?", ssid ?: @"(nil)"]];
      }
      for (NSString *row in [rows sortedArrayUsingSelector:@selector(compare:)]) {
        printf("  %s\n", row.UTF8String);
      }
      if (round < rounds) [NSThread sleepForTimeInterval:5];
    }
    return 0;
  }
}

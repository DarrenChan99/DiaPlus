// Hardware video (specs/006-hardware-video): Macs without an AV1 decoder play AV1 on the CPU
// (measured: 40% of a core and 100 MB more than VP9 for the same 1080p60 video). YouTube asks the browser
// what it can play, so a tiny bundled extension answers "not AV1" there and it sends VP9 or H.264.
// YouTube only: it offers other formats for its videos, which other sites may not.
#import "Common.h"
#import <VideoToolbox/VideoToolbox.h>

NSString *const TweakKeyHardwareVideo = @"daypatch.hardwareVideo";

static NSString *const kManifest = @"{\"manifest_version\":3,\"name\":\"DiaPlus Hardware Video\",\"version\":\"1.0\","
    "\"description\":\"Asks YouTube for video this Mac can decode in hardware.\",\"content_scripts\":[{"
    "\"matches\":[\"https://*.youtube.com/*\",\"https://*.youtube-nocookie.com/*\"],\"js\":[\"video.js\"],"
    "\"run_at\":\"document_start\",\"world\":\"MAIN\",\"all_frames\":true}]}\n";
static NSString *const kScript = @"(() => {\n"
    "  const av1 = t => /av01|av1/i.test(t || '');\n"
    "  if (window.MediaSource) { const f = MediaSource.isTypeSupported.bind(MediaSource); MediaSource.isTypeSupported = t => !av1(t) && f(t); }\n"
    "  const can = HTMLMediaElement.prototype.canPlayType;\n"
    "  HTMLMediaElement.prototype.canPlayType = function (t) { return av1(t) ? '' : can.call(this, t); };\n"
    "  const mc = navigator.mediaCapabilities;\n"
    "  if (mc) { const f = mc.decodingInfo.bind(mc); mc.decodingInfo = c => av1(c?.video?.contentType) ? Promise.resolve({supported: false, smooth: false, powerEfficient: false}) : f(c); }\n"
    "})();\n";

NSString *TweakHardwareVideoSwitch(void) {
    if (![TweakSettings boolForKey:TweakKeyHardwareVideo] || VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)) return nil;
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/diaplus/hardware-video"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    BOOL ok = [kManifest writeToFile:[dir stringByAppendingPathComponent:@"manifest.json"] atomically:YES encoding:NSUTF8StringEncoding error:nil] &&
        [kScript writeToFile:[dir stringByAppendingPathComponent:@"video.js"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return ok ? [@"--load-extension=" stringByAppendingString:dir] : nil;
}

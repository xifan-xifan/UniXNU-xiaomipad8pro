// Render one local page in WebKit off the screen and write a PNG of the web content, so the ink ladder has a reference
// line from a real Mac: what does WebKit plus the macOS compositor put in each cell, measured the same way the panel shot
// is measured. No display and no window are needed, which is the point - the same tool has to run over ssh, where
// screencapture says "could not create image from display".
//
//   swiftc -O mac-ink-reference.swift -o mac-ink-reference
//   ./mac-ink-reference tooling/native/assets/ink-ladder.html out.png 1600 1068 4
import AppKit
import WebKit

let a = CommandLine.arguments
guard a.count >= 3 else {
    FileHandle.standardError.write("usage: mac-ink-reference <page.html> <out.png> [width] [height] [settleSeconds]\n".data(using: .utf8)!)
    exit(2)
}
let page = URL(fileURLWithPath: a[1])
let outPath = a[2]
let width = a.count > 3 ? (Int(a[3]) ?? 1600) : 1600
let height = a.count > 4 ? (Int(a[4]) ?? 1068) : 1068
let settle = a.count > 5 ? (Double(a[5]) ?? 4.0) : 4.0

_ = NSApplication.shared            // WebKit wants an application object even with no window
let frame = NSRect(x: 0, y: 0, width: width, height: height)
let view = WKWebView(frame: frame, configuration: WKWebViewConfiguration())

final class Load: NSObject, WKNavigationDelegate {
    var done = false
    var failed = ""
    func webView(_ wv: WKWebView, didFinish n: WKNavigation!) { done = true }
    func webView(_ wv: WKWebView, didFail n: WKNavigation!, withError e: Error) { failed = e.localizedDescription; done = true }
    func webView(_ wv: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { failed = e.localizedDescription; done = true }
}
let load = Load()
view.navigationDelegate = load
view.load(URLRequest(url: page))

func pump(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
let deadline = Date().addingTimeInterval(30)
while !load.done && Date() < deadline { pump(0.1) }
if load.failed != "" { FileHandle.standardError.write("load failed: \(load.failed)\n".data(using: .utf8)!) ; exit(3) }
if !load.done { FileHandle.standardError.write("the page never finished loading\n".data(using: .utf8)!); exit(3) }
// The animated #live bar keeps the compositor producing frames, which is what the panel legs ask for as well.
pump(settle)

var png: Data? = nil
var snapError = ""
let config = WKSnapshotConfiguration()
config.rect = frame
config.afterScreenUpdates = true
view.takeSnapshot(with: config) { image, error in
    if let error = error { snapError = error.localizedDescription; return }
    guard let image = image, let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff) else { snapError = "no bitmap"; return }
    png = rep.representation(using: .png, properties: [:])
}
let snapDeadline = Date().addingTimeInterval(30)
while png == nil && snapError == "" && Date() < snapDeadline { pump(0.1) }
if let png = png {
    do {
        try png.write(to: URL(fileURLWithPath: outPath))
        print("wrote \(outPath) content \(width)x\(height)")
        exit(0)
    } catch {
        FileHandle.standardError.write("cannot write \(outPath): \(error)\n".data(using: .utf8)!)
        exit(4)
    }
}
FileHandle.standardError.write("no snapshot: \(snapError)\n".data(using: .utf8)!)
exit(5)
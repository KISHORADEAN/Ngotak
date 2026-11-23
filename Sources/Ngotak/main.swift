import AppKit
import Darwin

// Diagnostics print to a pipe; flush everything immediately so `exit(0)` never drops output.
setvbuf(stdout, nil, _IONBF, 0)

if CommandLine.arguments.contains("--snap-test") {
    Diagnostics.runSnapTest()
    exit(0)
}

if CommandLine.arguments.contains("--frames") {
    Diagnostics.runFrameDump()
    exit(0)
}

if CommandLine.arguments.contains("--layout-dump") {
    Diagnostics.runLayoutDump()
    exit(0)
}

if CommandLine.arguments.contains("--shortcut-collisions") {
    Diagnostics.runShortcutCollisions()
    exit(0)
}

if CommandLine.arguments.contains("--spaces-dump") {
    Diagnostics.runSpacesDump()
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--snapshot-ui"),
   index + 1 < CommandLine.arguments.count {
    var size = NSSize(width: 1000, height: 700)
    if let sizeIndex = CommandLine.arguments.firstIndex(of: "--size"),
       sizeIndex + 1 < CommandLine.arguments.count {
        let parts = CommandLine.arguments[sizeIndex + 1].split(separator: "x").compactMap { Double($0) }
        if parts.count == 2 { size = NSSize(width: parts[0], height: parts[1]) }
    }
    Diagnostics.runUISnapshot(path: CommandLine.arguments[index + 1],
                              dark: CommandLine.arguments.contains("--dark"),
                              tab: CommandLine.arguments.firstIndex(of: "--settings-tab").flatMap {
                                  $0 + 1 < CommandLine.arguments.count ? Int(CommandLine.arguments[$0 + 1]) : nil
                              },
                              size: size)
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--set-frame"),
   index + 4 < CommandLine.arguments.count,
   let x = Double(CommandLine.arguments[index + 1]),
   let y = Double(CommandLine.arguments[index + 2]),
   let w = Double(CommandLine.arguments[index + 3]),
   let h = Double(CommandLine.arguments[index + 4]) {
    let app = index + 5 < CommandLine.arguments.count ? CommandLine.arguments[index + 5] : nil
    Diagnostics.runSetFrame(CGRect(x: x, y: y, width: w, height: h), appName: app)
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--perform"),
   index + 1 < CommandLine.arguments.count {
    let action = CommandLine.arguments[index + 1]
    let app = index + 2 < CommandLine.arguments.count ? CommandLine.arguments[index + 2] : nil
    Diagnostics.runPerform(actionName: action, appName: app)
    exit(0)
}

if CommandLine.arguments.contains("--area-test") {    let index = CommandLine.arguments.firstIndex(of: "--area-test")!
    let app = index + 1 < CommandLine.arguments.count ? CommandLine.arguments[index + 1] : nil
    Diagnostics.runAreaTest(appName: app)
    exit(0)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()

import AppKit

// The packaging check reaches this point only if dyld can load Sparkle.
if CommandLine.arguments == [CommandLine.arguments[0], "--verify-packaged-launch"] {
    print("Kairos loader check passed")
    exit(EXIT_SUCCESS)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()

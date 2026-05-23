import Cocoa

// Disable buffering on stdout to ensure logs are flushed immediately
setbuf(stdout, nil)
print("MacDisplay starting up...")

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

// Set the app's activation policy to accessory so it does not show in the Dock
app.setActivationPolicy(.accessory)

// Start the event loop
app.run()

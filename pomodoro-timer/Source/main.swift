import AppKit

let app = NSApplication.shared
let delegate = Application()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()

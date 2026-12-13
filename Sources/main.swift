import AppKit
import ServiceManagement

let spotifyID = "com.spotify.client"

/// Spotify reports ads with a "spotify:ad:" URI; real tracks/episodes never use it.
func isAd(_ uri: String) -> Bool { uri.hasPrefix("spotify:ad:") }

final class Mutify: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let defaults = UserDefaults.standard
    let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let countLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let enabledItem = NSMenuItem(title: "Mute Ads", action: #selector(toggleEnabled), keyEquivalent: "")
    let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    var note = ""
    var showUntil = Date.distantPast  // icon stays visible briefly after the user reopens the app
    var poll: Timer?

    // Volume to put back after the ad. Stored in defaults so a crash mid-ad doesn't leave Spotify silent forever.
    var savedVolume: Int? {
        get { defaults.object(forKey: "savedVolume") as? Int }
        set { defaults.set(newValue, forKey: "savedVolume") }
    }
    // True when the ad was muted with Spotify's own Mute button (needed for Connect devices like an Echo Dot).
    var mutedByButton: Bool {
        get { defaults.bool(forKey: "mutedByButton") }
        set { defaults.set(newValue, forKey: "mutedByButton") }
    }
    var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }
    var mutedCount: Int {
        get { defaults.integer(forKey: "mutedCount") }
        set { defaults.set(newValue, forKey: "mutedCount") }
    }

    let readScript = NSAppleScript(source: """
        tell application "Spotify"
            if player state is not playing then return "idle"
            return (spotify url of current track) & "|" & (sound volume as string)
        end tell
        """)!

    func applicationDidFinishLaunching(_ n: Notification) {
        readScript.compileAndReturnError(nil)
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        countLine.isEnabled = false
        enabledItem.target = self
        loginItem.target = self
        [statusLine, countLine, .separator(), enabledItem, loginItem, .separator()].forEach(menu.addItem)
        menu.addItem(NSMenuItem(title: "Quit Mutify", action: #selector(NSApp.terminate), keyEquivalent: "q"))
        item.menu = menu
        item.isVisible = false

        // Event-driven: Spotify broadcasts every play/pause/track change, so idle cost is ~zero.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(check), name: .init("com.spotify.client.PlaybackStateChanged"), object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(appsChanged), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appsChanged), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        appsChanged()
        // Accessibility lets Mutify press Spotify's Mute button, which also silences Connect devices.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    // Reopening the app (Spotlight, Finder, Dock) reveals the hidden icon so settings and Quit stay reachable.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showUntil = Date().addingTimeInterval(15)
        updateIcon(muted: savedVolume != nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15.5) { [self] in updateIcon(muted: savedVolume != nil) }
        return false
    }

    func applicationWillTerminate(_ n: Notification) {
        if spotifyRunning { unmute() }
    }

    var spotifyRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: spotifyID).isEmpty
    }

    // Safety-net poll runs only while Spotify is open. Spotify doesn't always broadcast track changes
    // when it plays on a Connect device, so this is what catches those ads.
    @objc func appsChanged() {
        if spotifyRunning, poll == nil {
            poll = Timer.scheduledTimer(timeInterval: 2, target: self, selector: #selector(check), userInfo: nil, repeats: true)
            poll?.tolerance = 0.5
            check()
        } else if !spotifyRunning {
            poll?.invalidate(); poll = nil
            note = "Spotify isn't running"
            updateIcon(muted: false)
        }
    }

    @objc func check() {
        // Never use `tell application "Spotify"` unless it's running, or AppleScript would launch it.
        guard spotifyRunning else { return }
        var err: NSDictionary?
        let out = readScript.executeAndReturnError(&err).stringValue ?? ""
        if err != nil {
            note = "Allow Mutify to control Spotify in System Settings › Privacy › Automation"
            return updateIcon(muted: false, problem: true)
        }
        let parts = out.split(separator: "|").map(String.init)
        let ad = parts.count == 2 && isAd(parts[0])

        if ad && enabled && savedVolume == nil, let volume = Int(parts[1]) {
            savedVolume = max(volume, 1)  // never "restore" to 0
            // The Mute button works on whatever device Spotify plays on, Echo Dot included.
            // AppleScript volume only reaches this Mac's output, so it's the fallback.
            mutedByButton = pressSpotifyButton("Mute")
            if !mutedByButton { setVolume(0) }
            mutedCount += 1
        } else if (!ad || !enabled) && out != "idle" {  // paused mid-ad: stay muted
            unmute()
        }
        note = out == "idle" ? "Spotify is paused" : ad ? (enabled ? "Ad playing — muted" : "Ad playing") : "Listening"
        updateIcon(muted: savedVolume != nil)
    }

    func unmute() {
        guard let v = savedVolume else { return }
        if mutedByButton { _ = pressSpotifyButton("Unmute") } else { setVolume(v) }
        savedVolume = nil
        mutedByButton = false
    }

    /// Presses the Spotify button labelled exactly `label` ("Mute"/"Unmute") through Accessibility.
    /// shortcut: matches Spotify's English labels only; add other languages if users need them.
    func pressSpotifyButton(_ label: String) -> Bool {
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: spotifyID).first?.processIdentifier
        else { return false }
        let app = AXUIElementCreateApplication(pid)
        // Spotify only builds its accessibility tree once asked; the first ask can take a moment.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        for attempt in 0..<4 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.25) }
            if let button = findButton(app, label.lowercased()) {
                return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
            }
        }
        return false
    }

    func findButton(_ root: AXUIElement, _ label: String) -> AXUIElement? {
        func attr(_ e: AXUIElement, _ a: String) -> String? {
            var v: AnyObject?
            AXUIElementCopyAttributeValue(e, a as CFString, &v)
            return v as? String
        }
        var queue = [root], seen = 0
        while !queue.isEmpty && seen < 5000 {  // bounded breadth-first walk
            let e = queue.removeFirst(); seen += 1
            if attr(e, kAXRoleAttribute) == kAXButtonRole,
               [kAXDescriptionAttribute, kAXTitleAttribute].contains(where: { attr(e, $0)?.lowercased() == label }) {
                return e
            }
            var kids: AnyObject?
            AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &kids)
            queue += (kids as? [AXUIElement]) ?? []
        }
        return nil
    }

    func setVolume(_ v: Int) {
        // Reaches whatever this Mac plays through: speakers, Bluetooth, AirPlay.
        NSAppleScript(source: "tell application \"Spotify\" to set sound volume to \(v)")?.executeAndReturnError(nil)
    }

    func updateIcon(muted: Bool, problem: Bool = false) {
        let visible = muted || problem || Date() < showUntil
        item.isVisible = visible
        guard visible else { return }
        item.button?.image = NSImage(systemSymbolName: problem ? "exclamationmark.triangle.fill" : "speaker.slash.fill",
                                     accessibilityDescription: problem ? "Mutify needs permission" : "Mutify: ad muted")
        item.button?.image?.isTemplate = true
    }

    // Menu text is only built when someone actually opens the menu.
    func menuWillOpen(_ menu: NSMenu) {
        statusLine.title = note
        countLine.title = "Ads muted: \(mutedCount)"
        enabledItem.state = enabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func toggleEnabled() { enabled.toggle(); check() }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert(); a.messageText = "Couldn't change login item"; a.informativeText = error.localizedDescription; a.runModal()
        }
    }
}

// Diagnostic: `open -n -a Mutify --args --probe` lists Spotify's buttons, then tries Mute → 4 s → Unmute.
// Writes $TMPDIR/mutify-probe.txt. Run it while Spotify plays on the device you want to test.
if CommandLine.arguments.contains("--probe") {
    _ = NSApplication.shared
    let m = Mutify()
    var lines = ["trusted=\(AXIsProcessTrusted())"]
    if let pid = NSRunningApplication.runningApplications(withBundleIdentifier: spotifyID).first?.processIdentifier {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        Thread.sleep(forTimeInterval: 1.5)
        func attr(_ e: AXUIElement, _ a: String) -> String {
            var v: AnyObject?; AXUIElementCopyAttributeValue(e, a as CFString, &v); return (v as? String) ?? (v.map { "\($0)" } ?? "")
        }
        var queue = [root], seen = 0
        while !queue.isEmpty && seen < 8000 {
            let e = queue.removeFirst(); seen += 1
            let role = attr(e, kAXRoleAttribute)
            if role == kAXButtonRole || role == kAXSliderRole {
                lines.append("\(role) desc=\(attr(e, kAXDescriptionAttribute)) title=\(attr(e, kAXTitleAttribute)) value=\(attr(e, kAXValueAttribute))")
            }
            var kids: AnyObject?; AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &kids)
            queue += (kids as? [AXUIElement]) ?? []
        }
        lines.append("nodes=\(seen)")
    }
    let muted = m.pressSpotifyButton("Mute")
    Thread.sleep(forTimeInterval: 4)
    let unmuted = muted && m.pressSpotifyButton("Unmute")
    lines.append("muted=\(muted) unmuted=\(unmuted)")
    try? lines.joined(separator: "\n").write(toFile: NSTemporaryDirectory() + "mutify-probe.txt", atomically: true, encoding: .utf8)
    exit(0)
}

if CommandLine.arguments.contains("--selftest") {
    precondition(isAd("spotify:ad:000000012c6b3f4e00000020a4f2e65c"))
    precondition(!isAd("spotify:track:4uLU6hMCjMI75M1A2tKUQC"))
    precondition(!isAd("spotify:episode:512ojhOuo1ktJprKbVcKyQ"))
    precondition(!isAd(""))
    print("selftest ok")
    exit(0)
}

let app = NSApplication.shared
let delegate = Mutify()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

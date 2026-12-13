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
    }

    // Reopening the app (Spotlight, Finder, Dock) reveals the hidden icon so settings and Quit stay reachable.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showUntil = Date().addingTimeInterval(15)
        updateIcon(muted: savedVolume != nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15.5) { [self] in updateIcon(muted: savedVolume != nil) }
        return false
    }

    func applicationWillTerminate(_ n: Notification) {
        if let v = savedVolume, spotifyRunning { setVolume(v); savedVolume = nil }
    }

    var spotifyRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: spotifyID).isEmpty
    }

    // Slow safety-net poll (for Connect devices or a missed notification) runs only while Spotify is open.
    @objc func appsChanged() {
        if spotifyRunning, poll == nil {
            poll = Timer.scheduledTimer(timeInterval: 5, target: self, selector: #selector(check), userInfo: nil, repeats: true)
            poll?.tolerance = 2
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
            setVolume(0)
            mutedCount += 1
        } else if (!ad || !enabled) && out != "idle", let v = savedVolume {  // paused mid-ad: stay muted
            setVolume(v)
            savedVolume = nil
        }
        note = out == "idle" ? "Spotify is paused" : ad ? (enabled ? "Ad playing — muted" : "Ad playing") : "Listening"
        updateIcon(muted: savedVolume != nil)
    }

    func setVolume(_ v: Int) {
        // Spotify's volume drives whatever it's playing on: Mac speakers, Bluetooth, AirPlay, or a Connect device.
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

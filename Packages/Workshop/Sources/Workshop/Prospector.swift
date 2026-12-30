import Foundation

/// Walks the disk for sounds that shipped inside something else. Read-only.
public struct Prospector: Sendable {
    public static let extensions: Set<String> = ["aif", "aiff", "aifc", "wav", "caf", "m4a", "m4r", "mp3", "aac", "flac"]

    /// Recorded speech, voice models and music libraries: thousands of files, none of them a part.
    static let excluded = [
        "TTS", "SpeechObjects", "TextToSpeech", "SpeakerRecognition", "Speech/Voices", "SpeechBase",
        "Language Chooser", "VoiceBanking", "com_apple_MobileAsset", "UAF_Siri", "Apple Loops",
    ]

    public struct Found: Sendable { public var path: String; public var bytes: Int }

    public static func isExcluded(_ path: String) -> Bool { excluded.contains { path.contains($0) } }

    /// Roots in the order they should be stripped: small and famous first, so parts arrive at once.
    public static func roots() -> [String] {
        var r = [
            "/System/Library/Sounds",
            "/System/Library/PrivateFrameworks/ToneLibrary.framework",
            "/System/Library/PrivateFrameworks/ScreenReader.framework",
            "/Library/Sounds",
        ]
        let fm = FileManager.default
        for dir in ["/Applications", "/System/Applications", "/Applications/Utilities",
                    "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
            for item in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where item.hasSuffix(".app") {
                r.append(dir + "/" + item)
            }
            // One level of vendor folders, such as /Applications/Utilities or a suite's own folder.
            if dir == "/Applications" {
                for item in (try? fm.contentsOfDirectory(atPath: dir)) ?? []
                where !item.hasSuffix(".app") && !item.hasPrefix(".") && item != "Utilities" {
                    r.append(dir + "/" + item)
                }
            }
        }
        r += ["/System/Library/CoreServices", "/System/Library/PrivateFrameworks",
              "/System/Library/Frameworks", "/System/Library/Components",
              "/System/Library/AccessibilityBundles", "/System/Library/PreferencePanes",
              "/System/Library/ExtensionKit", "/System/Library/Photos",
              "/System/iOSSupport/System/Library"]
        return r.filter { fm.fileExists(atPath: $0) }
    }

    /// Lists every sound below one root.
    public static func list(_ root: String) -> [Found] {
        // The enumerator will not descend from a root that is itself a link.
        let root = (root as NSString).resolvingSymlinksInPath
        var out: [Found] = []
        guard let cpath = strdup(root) else { return [] }
        defer { free(cpath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cpath, nil]
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return [] }
        defer { fts_close(fts) }
        while let e = fts_read(fts) {
            if Task.isCancelled { break }
            guard Int32(e.pointee.fts_info) == FTS_F else { continue }
            let path = String(cString: e.pointee.fts_path)
            guard let dot = path.lastIndex(of: "."),
                  path.distance(from: dot, to: path.endIndex) <= 5,
                  extensions.contains(path[path.index(after: dot)...].lowercased()) else { continue }
            let bytes = Int(e.pointee.fts_statp.pointee.st_size)
            guard bytes > 200, bytes < 24_000_000, !isExcluded(path) else { continue }
            out.append(Found(path: path, bytes: bytes))
        }
        return out
    }

    private static let friendly: [String: String] = [
        "ScreenReader": "VoiceOver", "ToneLibrary": "Ringtones", "AccessibilitySharedSupport": "Accessibility",
        "TelephonyUtilities": "Phone Calls", "AssistantServices": "Siri", "SiriUI": "Siri", "SiriVOX": "Siri Setup",
        "HearingUtilities": "Hearing", "ConversationKit": "FaceTime Calls", "IMDaemonCore": "iMessage",
        "ChatKit": "Messages Effects", "AXMediaUtilities": "Sound Actions", "UIKitCore": "Keyboard and Power", "UIKit": "Keyboard and Power",
        "AudioPasscode": "Audio Passcode", "PowerChime": "Power Chime", "HeadGestures": "Head Gestures",
        "SecurityInterface": "Security", "Slideshows": "Slideshows",
        "PhotosUICore": "Photos", "SiriMessagesUICommon": "Siri", "HomeKitDaemon": "Home", "PersonalAudio": "Personal Audio",
        "SafetyMonitor": "Check In", "HeadphoneSettingsUI": "Headphones", "CallIntelligenceRuntime": "Call Screening",
        "WorkoutAnnouncements": "Workouts", "FindMyDevice": "Find My", "ActionKit": "Shortcuts", "SSMenuAgent": "Screen Sharing",
        "ScreensharingAgent": "Screen Sharing", "Sharing": "AirDrop", "HearingModeService_Private": "Hearing",
        "AXImageExplorerServer": "Image Descriptions", "_JetEngine_SwiftUI": "App Store", "AccessibilitySupport": "Accessibility", "WorkflowEditor": "Shortcuts",
        "FaceTimeNotificationUI": "FaceTime Calls", "HeadphoneCommonUIKit": "Headphones", "PHASE": "Spatial Audio", "Quartz": "Image Kit",
    ]

    /// Where sounds went whose app was renamed or moved: the same file, at the same place inside another of the `roots`.
    /// The answer goes by the old path. Costs nothing while every file is where it was.
    public static func moved(_ parts: [Part], roots: () -> [String]) -> [String: Part] {
        let fm = FileManager.default
        let gone = parts.filter { $0.path.hasPrefix($0.source.path + "/") && !fm.fileExists(atPath: $0.path) }
        guard !gone.isEmpty else { return [:] }
        let roots = roots()
        var out: [String: Part] = [:]
        for p in gone {
            let inside = p.path.dropFirst(p.source.path.count)
            // The app may have a new name, or be in a folder now that is one of the roots.
            let nested = "/" + (p.source.path as NSString).lastPathComponent + inside
            guard let now = (roots.map { $0 + inside } + roots.map { $0 + nested }).first(where: { ((try? fm.attributesOfItem(atPath: $0))?[.size] as? Int) == p.bytes }) else { continue }
            var q = p; q.path = now; q.source = source(of: now); out[p.path] = q
        }
        return out
    }

    /// Names the outermost bundle a file lives in.
    public static func source(of path: String) -> Source {
        if path.hasPrefix("/System/Library/Sounds/") {
            return Source(name: "Alert Sounds", path: "/System/Library/Sounds", isApp: false)
        }
        if path.hasPrefix("/System/Library/Photos/") {
            return Source(name: "Photos Memories", path: "/System/Library/Photos", isApp: false)
        }
        if path.contains("/CoreAudio.component/") {
            return Source(name: "Core Audio", path: "/System/Library/Components/CoreAudio.component", isApp: false)
        }
        let comps = path.split(separator: "/", omittingEmptySubsequences: true)
        var acc = ""
        for c in comps.dropLast() {
            acc += "/" + c
            guard let dot = c.lastIndex(of: ".") else { continue }
            let ext = c[c.index(after: dot)...]
            let base = String(c[..<dot])
            if ext == "app" { return Source(name: path.hasPrefix("/System/Library/") ? friendly[base] ?? base : base, path: acc, isApp: true) }
            if ["framework", "bundle", "component", "prefPane", "appex", "axuiservice", "xpc", "plugin"].contains(ext) {
                return Source(name: friendly[base] ?? base, path: acc, isApp: false)
            }
        }
        let folder = (path as NSString).deletingLastPathComponent
        if path.hasPrefix("/System/") || path.hasPrefix("/Library/") { return Source(name: "macOS", path: folder, isApp: false) }
        return Source(name: (folder as NSString).lastPathComponent, path: folder, isApp: false)
    }
}

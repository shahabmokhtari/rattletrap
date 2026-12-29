import Workshop

/// Turns labels meant for machines into something a person would say.
enum Plain {
    private static let special = [
        "keyboard musical": "a keyboard", "plucked string instrument": "a plucked string", "bowed string instrument": "a bowed string",
        "violin fiddle": "a violin", "whoosh swoosh swish": "a whoosh", "slap smack": "a slap", "thump thud": "a thump", "tick tock": "a clock",
        "mosquito buzz": "a mosquito", "telephone bell ringing": "a phone ringing", "person shuffling": "someone shuffling", "person walking": "someone walking",
        "person running": "someone running", "disc scratching": "a record scratching", "rail transport": "a train", "boiling": "boiling water",
        "engine accelerating revving": "an engine revving", "vehicle skidding": "skidding tyres", "stream burbling": "a stream", "traffic noise": "traffic",
        "whale vocalization": "a whale", "bird vocalization": "a bird", "fire crackle": "a crackling fire", "horse clip clop": "a horse", "tearing": "something tearing",
        "power windows": "a car window", "rope skipping": "a skipping rope", "artillery fire": "artillery", "duck quack": "a duck", "sheep bleat": "a sheep",
        "goose honk": "a goose", "crow caw": "a crow", "mechanical fan": "a fan", "fowl": "a chicken", "babble": "a crowd", "belly laugh": "laughter", "door bell": "a doorbell", "bird squawk": "a parrot",
    ]
    private static let uncounted: Set<String> = ["percussion", "timpani", "laughter", "water", "wind", "rain", "fire", "thunder", "chatter", "traffic", "applause", "static"]

    /// Every word a person might type for a label. A search for "bell" should not find a belly laugh.
    static func searchable(_ label: String) -> String { label == "belly laugh" ? "laughter" : "\(label) \(words(label))" }

    /// "a bell", "rain", "someone walking".
    static func words(_ label: String) -> String {
        if let s = special[label] { return s }
        if uncounted.contains(label) || label.hasSuffix("ing") || (label.hasSuffix("s") && !label.hasSuffix("ss")) { return label }
        return ("aeiou".contains(label.prefix(1)) ? "an " : "a ") + label
    }

    /// The picture on the plate of a part of macOS, which has no icon of its own.
    static func glyph(for source: Source) -> String {
        switch source.name {
        case "Alert Sounds", "Ringtones": "bell.fill"
        case "Phone Calls", "FaceTime Calls", "Call Screening", "FaceTimeNotificationUI": "phone.fill"
        case "Photos", "Photos Memories", "Slideshows": "photo.on.rectangle.fill"
        case "VoiceOver", "Accessibility", "AccessibilitySupport", "AXImageExplorerServer": "accessibility"
        case "Hearing": "ear.fill"
        case "Headphones", "Personal Audio", "Head Gestures", "HeadphoneCommonUIKit": "headphones"
        case "Siri", "Siri Setup": "mic.fill"
        case "Core Audio", "PHASE", "Sound Actions": "waveform"
        case "Navigation", "Find My", "Check In": "location.fill"
        case "Messages Effects", "iMessage", "Social": "bubble.fill"
        case "Home": "house.fill"
        case "AirDrop", "Screen Sharing": "dot.radiowaves.left.and.right"
        case "Security", "Audio Passcode": "lock.fill"
        case "Workouts": "figure.run"
        case "Shortcuts", "WorkflowEditor": "square.stack.fill"
        default: "gearshape.2.fill"
        }
    }
}

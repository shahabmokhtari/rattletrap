import Foundation
import Workshop

/// Turns labels meant for machines into something a person would say.
enum Plain {
    static let special = [
        "keyboard musical": "a keyboard", "plucked string instrument": "a plucked string", "bowed string instrument": "a bowed string",
        "violin fiddle": "a violin", "whoosh swoosh swish": "a whoosh", "slap smack": "a slap", "thump thud": "a thump", "tick tock": "a clock",
        "mosquito buzz": "a mosquito", "telephone bell ringing": "a phone ringing", "person shuffling": "someone shuffling", "person walking": "someone walking",
        "person running": "someone running", "disc scratching": "a record scratching", "rail transport": "a train", "boiling": "boiling water",
        "engine accelerating revving": "an engine revving", "vehicle skidding": "skidding tyres", "stream burbling": "a stream", "traffic noise": "traffic",
        "whale vocalization": "a whale", "bird vocalization": "a bird", "fire crackle": "a crackling fire", "horse clip clop": "a horse", "tearing": "something tearing",
        "power windows": "a car window", "rope skipping": "a skipping rope", "artillery fire": "artillery", "duck quack": "a duck", "sheep bleat": "a sheep",
        "goose honk": "a goose", "crow caw": "a crow", "mechanical fan": "a fan", "fowl": "a chicken", "babble": "a crowd", "belly laugh": "laughter", "door bell": "a doorbell", "bird squawk": "a parrot",
        "baby laughter": "a laughing baby", "baby crying": "a crying baby", "basketball bounce": "a basketball", "bee buzz": "a bee", "bird chirp tweet": "a chirping bird",
        "bird flapping": "flapping wings", "boat water vehicle": "a boat", "bowling impact": "bowling", "cat meow": "a cat", "cat purr": "a purring cat", "chicken cluck": "a chicken",
        "chopping food": "chopping food", "chopping wood": "chopping wood", "frying food": "frying food", "chuckle chortle": "a chuckle", "civil defense siren": "an air raid siren",
        "cow moo": "a cow", "coyote howl": "a coyote", "cricket chirp": "a cricket", "cutlery silverware": "cutlery", "dog bark": "a barking dog", "dog bow wow": "a dog",
        "dog growl": "a growling dog", "dog howl": "a howling dog", "dog whimper": "a whimpering dog", "door slam": "a slamming door", "door sliding": "a sliding door",
        "drawer open close": "a drawer", "fly buzz": "a fly", "french horn": "a French horn", "frog croak": "a frog", "glass clink": "clinking glasses", "glass breaking": "breaking glass",
        "gunshot gunfire": "a gunshot", "hammond organ": "a Hammond organ", "hi hat": "a hi-hat", "horse neigh": "a horse", "lion roar": "a lion", "pig oink": "a pig",
        "liquid filling container": "a filling glass", "liquid trickle dribble": "trickling water", "liquid dripping": "dripping water", "liquid pouring": "pouring water",
        "liquid sloshing": "sloshing water", "liquid splashing": "splashing water", "liquid spraying": "a spray", "liquid squishing": "something squishy", "mallet percussion": "mallet percussion",
        "marimba xylophone": "a marimba", "motorboat speedboat": "a motorboat", "music": "music", "silence": "silence", "speech": "speech", "pigeon dove coo": "a pigeon",
        "playing badminton": "badminton", "playing hockey": "hockey", "playing squash": "squash", "playing volleyball": "volleyball", "playing table tennis": "table tennis", "playing tennis": "tennis",
        "railroad car": "a railway car", "ratchet and pawl": "a ratchet", "rattle instrument": "a rattle", "rooster crow": "a rooster", "rowboat canoe kayak": "a rowing boat",
        "snake hiss": "a hissing snake", "snake rattle": "a rattlesnake", "steel guitar slide guitar": "a slide guitar", "subway metro": "a subway train", "turkey gobble": "a turkey",
        "toilet flush": "a flushing toilet", "typing computer keyboard": "typing", "water tap faucet": "a running tap", "wind noise microphone": "wind on a microphone",
        "wind rustling leaves": "rustling leaves", "dishes pots pans": "pots and pans", "bathtub filling washing": "a filling bath", "sink filling washing": "a filling sink",
        "crumpling crinkling": "crinkling paper", "crying sobbing": "crying", "bus": "a bus", "engine idling": "an idling engine", "engine knocking": "a knocking engine",
        "engine starting": "an engine starting", "keys jangling": "jangling keys", "coin dropping": "a dropped coin", "children shouting": "shouting children", "choir singing": "a choir",
        "finger snapping": "snapping fingers", "guitar tapping": "a tapped guitar", "reverse beeps": "a reversing truck", "wood cracking": "cracking wood", "owl hoot": "an owl",
        "elk bugle": "an elk", "ocean": "the ocean", "train wheels squealing": "squealing train wheels", "ukulele": "a ukulele", "eruption": "a volcano",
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
        case "VoiceOver": "person.wave.2.fill"
        case "Accessibility", "AccessibilitySupport", "AXImageExplorerServer": "accessibility"
        case "Hearing": "ear.fill"
        case "Headphones", "Personal Audio", "Head Gestures", "HeadphoneCommonUIKit": "headphones"
        case "Siri", "Siri Setup": "sparkles"   // a microphone would look as if the app were listening
        case "Core Audio", "PHASE", "Sound Actions": "waveform"
        case "Navigation", "Find My", "Check In": "location.fill"
        case "Messages Effects", "iMessage", "Social": "bubble.fill"
        case "Home": "house.fill"
        case "AirDrop", "Screen Sharing": "dot.radiowaves.left.and.right"
        case "Security", "Audio Passcode": "lock.fill"
        case "Workouts": "figure.run"
        case "Shortcuts", "WorkflowEditor": "square.stack.fill"
        // A folder somebody dropped. Parts of the system have a kind, like .framework.
        default: (source.path as NSString).pathExtension.isEmpty && source.name != "macOS" ? "folder.fill" : "gearshape.2.fill"
        }
    }
}

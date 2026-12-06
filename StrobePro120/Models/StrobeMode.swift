import Foundation
import Metal
import SwiftUI

enum StrobePreset: String, CaseIterable, Identifiable {
    case hz60 = "60hz_120"
    case hz30Standard = "30hz_standard"
    case hz30ShortPulse = "30hz_short"
    case custom = "custom"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hz60:
            return "60 Hz Max Strobe"
        case .hz30Standard:
            return "30 Hz Standard"
        case .hz30ShortPulse:
            return "30 Hz High-Shutter"
        case .custom:
            return "Custom Frame Pattern"
        }
    }

    var badgeText: String {
        switch self {
        case .hz60:
            return "120 Hz ONLY"
        case .hz30Standard:
            return "60 / 120 Hz"
        case .hz30ShortPulse:
            return "120 Hz ONLY"
        case .custom:
            return "CUSTOM"
        }
    }

    var requires120Hz: Bool {
        switch self {
        case .hz60, .hz30ShortPulse:
            return true
        case .hz30Standard, .custom:
            return false
        }
    }

    var subtitle: String {
        switch self {
        case .hz60:
            return "1 white, 1 black @ 120 Hz (60W + 60B/sec)"
        case .hz30Standard:
            return "50% duty cycle: 2W / 2B @ 120 Hz (or 1W / 1B @ 60 Hz)"
        case .hz30ShortPulse:
            return "25% duty cycle: 1 white, 3 black @ 120 Hz (crisp 1/120s pulse)"
        case .custom:
            return "Pick exact white ON and black OFF frame counts"
        }
    }
}

enum FlashColorPreset: String, CaseIterable, Identifiable {
    case white = "White"
    case warmWhite = "Warm"
    case red = "Red"
    case green = "Green"
    case blue = "Blue"

    var id: String { rawValue }

    var swiftUIColor: Color {
        switch self {
        case .white: return .white
        case .warmWhite: return Color(red: 1.0, green: 0.92, blue: 0.80)
        case .red: return .red
        case .green: return .green
        case .blue: return Color(red: 0.2, green: 0.55, blue: 1.0)
        }
    }

    func clearColor(intensity: Double) -> MTLClearColor {
        let clamped = max(0.05, min(1.0, intensity))
        switch self {
        case .white:
            return MTLClearColor(red: clamped, green: clamped, blue: clamped, alpha: 1.0)
        case .warmWhite:
            return MTLClearColor(red: clamped, green: clamped * 0.92, blue: clamped * 0.80, alpha: 1.0)
        case .red:
            return MTLClearColor(red: clamped, green: 0.0, blue: 0.0, alpha: 1.0)
        case .green:
            return MTLClearColor(red: 0.0, green: clamped, blue: 0.0, alpha: 1.0)
        case .blue:
            return MTLClearColor(red: 0.0, green: clamped * 0.45, blue: clamped, alpha: 1.0)
        }
    }
}

struct StrobeConfiguration: Equatable {
    var preset: StrobePreset = .hz60
    var customWhiteFrames: Int = 1
    var customBlackFrames: Int = 3
    var prefer120HzFor30Standard: Bool = true
    var customBaseRefreshRate: Int = 120
    var intensity: Double = 1.0
    var colorPreset: FlashColorPreset = .white
    var boostBrightnessToMax: Bool = true
    var invertPolarity: Bool = false

    func effectiveRefreshRate(hardwareMaxFPS: Int) -> Int {
        let supports120 = hardwareMaxFPS >= 120
        switch preset {
        case .hz60, .hz30ShortPulse:
            return supports120 ? 120 : 60
        case .hz30Standard:
            if supports120 && prefer120HzFor30Standard {
                return 120
            }
            return 60
        case .custom:
            return (customBaseRefreshRate >= 120 && supports120) ? 120 : 60
        }
    }

    func whiteFrames(hardwareMaxFPS: Int) -> Int {
        let refresh = effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS)
        switch preset {
        case .hz60:
            return 1
        case .hz30Standard:
            return refresh >= 120 ? 2 : 1
        case .hz30ShortPulse:
            return 1
        case .custom:
            return max(1, customWhiteFrames)
        }
    }

    func blackFrames(hardwareMaxFPS: Int) -> Int {
        let refresh = effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS)
        switch preset {
        case .hz60:
            return 1
        case .hz30Standard:
            return refresh >= 120 ? 2 : 1
        case .hz30ShortPulse:
            return 3
        case .custom:
            return max(1, customBlackFrames)
        }
    }

    func totalCycleFrames(hardwareMaxFPS: Int) -> Int {
        whiteFrames(hardwareMaxFPS: hardwareMaxFPS) + blackFrames(hardwareMaxFPS: hardwareMaxFPS)
    }

    func strobeFrequencyHz(hardwareMaxFPS: Int) -> Double {
        let refresh = Double(effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS))
        let cycle = Double(totalCycleFrames(hardwareMaxFPS: hardwareMaxFPS))
        return refresh / cycle
    }

    func dutyCyclePercent(hardwareMaxFPS: Int) -> Double {
        let on = Double(whiteFrames(hardwareMaxFPS: hardwareMaxFPS))
        let total = Double(totalCycleFrames(hardwareMaxFPS: hardwareMaxFPS))
        return (on / total) * 100.0
    }

    func pulseDurationMs(hardwareMaxFPS: Int) -> Double {
        let refresh = Double(effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS))
        let on = Double(whiteFrames(hardwareMaxFPS: hardwareMaxFPS))
        return (on / refresh) * 1000.0
    }

    func shutterDenominator(hardwareMaxFPS: Int) -> Int {
        let refresh = Double(effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS))
        let on = Double(whiteFrames(hardwareMaxFPS: hardwareMaxFPS))
        return max(1, Int((refresh / on).rounded()))
    }

    func framePattern(hardwareMaxFPS: Int) -> [Bool] {
        let w = whiteFrames(hardwareMaxFPS: hardwareMaxFPS)
        let b = blackFrames(hardwareMaxFPS: hardwareMaxFPS)
        let pattern = Array(repeating: true, count: w) + Array(repeating: false, count: b)
        return invertPolarity ? pattern.map { !$0 } : pattern
    }
}

import CoreGraphics
import Foundation

public enum MacVirtualKeyCodes {
    public static func code(for key: KeyboardKey) -> CGKeyCode {
        switch key {
        case .a: 0
        case .s: 1
        case .d: 2
        case .f: 3
        case .h: 4
        case .g: 5
        case .z: 6
        case .x: 7
        case .c: 8
        case .v: 9
        case .b: 11
        case .q: 12
        case .w: 13
        case .e: 14
        case .r: 15
        case .y: 16
        case .t: 17
        case .u: 32
        case .j: 38
        case .n: 45
        case .m: 46
        case .i: 34
        case .k: 40
        case .l: 37
        case .o: 31
        case .p: 35
        case .one: 18
        case .two: 19
        case .three: 20
        case .four: 21
        case .five: 23
        case .six: 22
        case .seven: 26
        case .eight: 28
        case .nine: 25
        case .zero: 29
        case .returnKey: 36
        case .minus: 27
        case .equals: 24
        case .leftBracket: 33
        case .rightBracket: 30
        case .semicolon: 41
        case .apostrophe: 39
        }
    }

    public static func code(for modifier: KeyModifier, side: ModifierKeySide = .left) -> CGKeyCode? {
        switch modifier {
        case .none: nil
        case .shift: side == .left ? 56 : 60
        case .control: side == .left ? 59 : 62
        }
    }

    public static var escape: CGKeyCode { 53 }
}

public enum ModifierKeySide: String, Codable, Equatable {
    case left
    case right
}

public extension KeyModifier {
    var cgEventFlags: CGEventFlags {
        switch self {
        case .none: []
        case .shift: .maskShift
        case .control: .maskControl
        }
    }
}

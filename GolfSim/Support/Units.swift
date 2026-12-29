import Foundation

enum Units {
    static func mph(_ metersPerSecond: Double) -> Double { metersPerSecond / 0.44704 }
    static func yards(_ meters: Double) -> Double { meters / 0.9144 }
    static func feet(_ meters: Double) -> Double { meters / 0.3048 }
}

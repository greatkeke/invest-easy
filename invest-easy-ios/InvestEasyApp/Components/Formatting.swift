import Foundation
import SwiftUI

enum Fmt {
    static func number(_ value: Double?) -> String {
        guard let value else { return "--" }
        return String(format: "%.2f", value)
    }

    static func money(_ value: Double?, ccy: String? = nil) -> String {
        let text = number(value)
        if let ccy, !ccy.isEmpty {
            return "\(text) \(ccy)"
        }
        return text
    }

    static func signed(_ value: Double?) -> String {
        guard let value else { return "--" }
        return String(format: "%+.2f", value)
    }

    static func percent(_ value: Double?) -> String {
        guard let value else { return "--" }
        return String(format: "%+.2f%%", value)
    }

    /// Chinese market convention: red for gains, green for losses.
    static func color(for value: Double?) -> Color {
        guard let value else { return .secondary }
        if value > 0 { return .red }
        if value < 0 { return .green }
        return .secondary
    }
}

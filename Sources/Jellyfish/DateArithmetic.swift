import Foundation

// MARK: - Unit

enum DateArithmeticUnit: String, CaseIterable {
    case year   = "Jahr"
    case month  = "Monat"
    case day    = "Tag"
    case hour   = "Stunde"
    case minute = "Minute"
    case second = "Sekunde"

    var calendarComponent: Calendar.Component {
        switch self {
        case .year:   return .year
        case .month:  return .month
        case .day:    return .day
        case .hour:   return .hour
        case .minute: return .minute
        case .second: return .second
        }
    }

    var menuLabel: String {
        switch self {
        case .year:   return "Jahr(e)"
        case .month:  return "Monat(e)"
        case .day:    return "Tag(e)"
        case .hour:   return "Stunde(n)"
        case .minute: return "Minute(n)"
        case .second: return "Sekunde(n)"
        }
    }
}

// MARK: - Placeholder resolution
// Format: {RECHNUNG|+1|Tag|TT.MM.JJJJ}  (signed amount | unit.rawValue | ph.displayName)

struct DateArithmetic {
    private static let tag = "{RECHNUNG|"

    static func resolve(in text: String, at date: Date = Date()) -> String {
        guard text.contains(tag) else { return text }
        guard let regex = try? NSRegularExpression(pattern: #"\{RECHNUNG\|([^}]+)\}"#) else { return text }
        var result = text
        let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let innerRange = Range(match.range(at: 1), in: result) else { continue }
            let parts = result[innerRange].split(separator: "|", maxSplits: 2).map(String.init)
            guard parts.count == 3,
                  let amount = Int(parts[0]),
                  let unit = DateArithmeticUnit(rawValue: parts[1]),
                  let ph = DatePlaceholder.allCases.first(where: { $0.displayName == parts[2] }),
                  let newDate = Calendar.current.date(byAdding: unit.calendarComponent, value: amount, to: date)
            else { continue }
            result.replaceSubrange(fullRange, with: ph.resolve(at: newDate))
        }
        return result
    }
}

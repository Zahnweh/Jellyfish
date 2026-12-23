import Cocoa

/// Was ein Chip zeigt: Symbol, Text, Farbe und bei verknüpften Teilen die Gruppennummer.
struct ChipAppearance {
    let icon: LucideIcon?
    let title: String
    let tint: ChipTint
    let badge: Int?

    /// - Parameter options: Optionen der zugehörigen Auswahl, um Bedingungen beim Namen zu nennen.
    init(_ placeholder: Placeholder, options: [String]? = nil, at date: Date = Date()) {
        badge = placeholder.groupId
        switch placeholder {
        case .date(let format):
            icon = format.category == .date ? .calendar : .clock
            title = "\(format.friendlyName) · \(format.resolve(at: date))"
            tint = .date
        case .arithmetic(let amount, let unit, _):
            icon = .calculator
            let base = [.hour, .minute, .second].contains(unit) ? "Jetzt" : "Heute"
            title = "\(base) \(amount < 0 ? "−" : "+") \(unit.counted(abs(amount))) · "
                + DateArithmetic.resolve(in: placeholder.rawValue, at: date)
            tint = .date
        case .clipboard:
            icon = .clipboardPaste
            title = "Zwischenablage"
            tint = .clipboard
        case .dropdown(let options, let groupId):
            icon = .squareChevronDown
            title = Self.summary(options)
            tint = groupId.map(ChipTint.group) ?? .choice
        case .optionalStart(let header), .optionalInline(let header):
            icon = header.binding != nil ? .split : header.defaultEnabled ? .toggleRight : .toggleLeft
            var text = PlaceholderParser.readable(header.label).replacingOccurrences(of: "\n", with: " ")
            if text.isEmpty { text = "Ohne Bezeichnung" }
            if text.count > 40 { text = text.prefix(38) + "…" }
            title = header.binding.map { "\(text) · \(Self.condition($0, options: options))" } ?? text
            tint = header.binding.map { ChipTint.group($0.groupId) } ?? .optional
        case .optionalEnd(let header):
            icon = nil
            title = "Ende"
            tint = header.binding.map { ChipTint.group($0.groupId) } ?? .optional
        }
    }

    /// "Herr / Frau", bei vielen Optionen "Herr / Frau / Divers +4"
    static func summary(_ options: [String]) -> String {
        var shown: [String] = []
        for option in options.map({ PlaceholderParser.readable($0) }) {
            guard shown.isEmpty || (shown + [option]).joined(separator: " / ").count <= 32 else { break }
            shown.append(option.count > 32 ? option.prefix(30) + "…" : option)
        }
        let rest = options.count - shown.count
        return shown.joined(separator: " / ") + (rest > 0 ? " +\(rest)" : "")
    }

    static func condition(_ binding: GroupBinding, options: [String]?) -> String {
        guard let options else { return "Auswahl fehlt" }
        let names = binding.includedIndices.sorted().compactMap { options[safe: $0] }
        if names.isEmpty { return "nie" }
        return names.count == options.count ? "immer" : "bei \(summary(names))"
    }
}

extension DateArithmeticUnit {
    /// "1 Tag", "14 Tage", "2 Stunden"
    func counted(_ n: Int) -> String {
        guard n != 1 else { return "1 \(rawValue)" }
        return "\(n) \(rawValue)\([.year, .month, .day].contains(self) ? "e" : "n")"
    }
}

extension DatePlaceholder {
    /// Verständlicher Name statt des Formatkürzels.
    var friendlyName: String {
        switch self {
        case .yyyymmddhhmmss, .ddmmyyyyhhmmss, .ddmmyyyyhhmm: return "Datum & Uhrzeit"
        case .ddmmyyyy, .ddmmyy, .yyyymmdd, .yymmdd, .mmddyyyy, .mmddyy: return "Datum"
        case .hhmm12, .hhmmss, .hhmm: return "Uhrzeit"
        case .weekdayName, .weekdayShort: return "Wochentag"
        case .monthName, .monthShort, .month2, .month1: return "Monat"
        case .year4, .year2: return "Jahr"
        case .calendarWeek: return "KW"
        case .day2, .day1: return "Tag"
        case .hour2: return "Stunde"
        case .minute2: return "Minute"
        case .second2: return "Sekunde"
        case .quarter: return "Quartal"
        }
    }

    /// Vollständige Angaben stehen im Editor vor Einzelteilen wie "Monat".
    var isComplete: Bool {
        ["Datum & Uhrzeit", "Datum", "Uhrzeit"].contains(friendlyName)
    }
}

import Foundation

/// Ein Platzhalter im Text eines Bausteins, wie ihn der Editor als Chip zeigt.
/// Gespeichert wird weiterhin die Textform (`rawValue`), damit Team-Ordner und
/// ältere Versionen dieselben Dateien lesen können.
enum Placeholder: Equatable {
    case date(DatePlaceholder)
    case arithmetic(amount: Int, unit: DateArithmeticUnit, format: DatePlaceholder)
    case clipboard
    case dropdown(options: [String], groupId: Int?)
    /// Anfang und Ende eines optionalen Blocks. Der Inhalt dazwischen bleibt normaler Text.
    case optionalStart(OptionalHeader)
    case optionalEnd(OptionalHeader)
    /// Block ohne eigenen Inhalt: Die Beschriftung ist zugleich der Text.
    case optionalInline(OptionalHeader)

    static let clipboardTag = "{ZWISCHENABLAGE}"

    var rawValue: String {
        switch self {
        case .date(let format):
            return format.rawValue
        case .arithmetic(let amount, let unit, let format):
            return "{RECHNUNG|\(amount >= 0 ? "+" : "")\(amount)|\(unit.rawValue)|\(format.displayName)}"
        case .clipboard:
            return Self.clipboardTag
        case .dropdown(let options, let groupId):
            return DropdownPlaceholder.make(options: options, groupId: groupId)
        case .optionalStart(let header):
            return OptionalPlaceholder.openPrefix + header.rawValue + "}"
        case .optionalEnd:
            return OptionalPlaceholder.closeTag
        case .optionalInline(let header):
            return OptionalPlaceholder.openPrefix + header.rawValue + "}" + OptionalPlaceholder.closeTag
        }
    }

    var groupId: Int? {
        switch self {
        case .dropdown(_, let groupId): return groupId
        case .optionalStart(let h), .optionalEnd(let h), .optionalInline(let h): return h.binding?.groupId
        default: return nil
        }
    }

    var optionalHeader: OptionalHeader? {
        switch self {
        case .optionalStart(let h), .optionalEnd(let h), .optionalInline(let h): return h
        default: return nil
        }
    }
}

/// Findet Platzhalter nach denselben Regeln, nach denen sie beim Einfügen aufgelöst werden.
enum PlaceholderParser {
    struct Token {
        let range: NSRange
        let placeholder: Placeholder
        /// Verbindet Anfang und Ende desselben Blocks.
        var pairID: UUID?
    }

    static func tokens(in text: String) -> [Token] {
        guard text.contains("{") else { return [] }
        let ns = text as NSString
        var tokens: [Token] = []
        var openBlock: (header: OptionalHeader, close: NSRange, id: UUID)?
        var i = 0

        while i < ns.length {
            if let block = openBlock, i >= block.close.location {
                tokens.append(Token(range: block.close, placeholder: .optionalEnd(block.header), pairID: block.id))
                i = NSMaxRange(block.close)
                openBlock = nil
                continue
            }
            guard ns.character(at: i) == brace.open else { i += 1; continue }

            if let token = automatic(at: i, in: ns) ?? dropdown(at: i, in: ns) {
                tokens.append(token)
                i = NSMaxRange(token.range)
            } else if openBlock == nil, let block = optional(at: i, in: ns) {
                if block.contentIsEmpty {
                    let range = NSRange(location: i, length: NSMaxRange(block.close) - i)
                    tokens.append(Token(range: range, placeholder: .optionalInline(block.header)))
                    i = NSMaxRange(range)
                } else {
                    let id = UUID()
                    tokens.append(Token(range: block.open, placeholder: .optionalStart(block.header), pairID: id))
                    openBlock = (block.header, block.close, id)
                    i = NSMaxRange(block.open)
                }
            } else {
                i += 1
            }
        }
        return tokens
    }

    /// Text, wie er in Listen und Suchergebnissen lesbar ist: ohne geschweifte Klammern.
    static func readable(_ text: String) -> String {
        let ns = text as NSString
        var result = ""
        var position = 0
        for token in tokens(in: text) {
            result += ns.substring(with: NSRange(location: position, length: token.range.location - position))
            switch token.placeholder {
            case .date(let format): result += format.resolve()
            case .arithmetic: result += DateArithmetic.resolve(in: ns.substring(with: token.range))
            case .clipboard: result += "[Zwischenablage]"
            case .dropdown(let options, _): result += options.map(readable).joined(separator: "/")
            case .optionalInline(let header): result += readable(header.label)
            case .optionalStart, .optionalEnd: break
            }
            position = NSMaxRange(token.range)
        }
        return result + ns.substring(from: position)
    }

    /// Teilt an `|`, aber nicht innerhalb eingebetteter Datumsangaben wie `{RECHNUNG|+1|Tag|TT}`.
    static func splitOptions(_ text: String) -> [String] {
        let ns = text as NSString
        var parts: [String] = []
        var start = 0
        var i = 0
        while i < ns.length {
            if let nested = automatic(at: i, in: ns) {
                i = NSMaxRange(nested.range)
            } else {
                if ns.character(at: i) == 0x7C {
                    parts.append(ns.substring(with: NSRange(location: start, length: i - start)))
                    start = i + 1
                }
                i += 1
            }
        }
        parts.append(ns.substring(from: start))
        return parts
    }

    /// Ersetzt Zeichen, die in der Textform eine Bedeutung haben. Eingebettete
    /// Datums- und Zwischenablage-Platzhalter bleiben erhalten.
    static func sanitized(_ text: String, isOption: Bool = false) -> String {
        let ns = text as NSString
        var result = ""
        var i = 0
        while i < ns.length {
            if let nested = automatic(at: i, in: ns) {
                result += ns.substring(with: nested.range)
                i = NSMaxRange(nested.range)
                continue
            }
            let range = ns.rangeOfComposedCharacterSequence(at: i)
            switch ns.substring(with: range) {
            case "{": result += "("
            case "}": result += ")"
            case "|" where isOption: result += "/"
            case let other: result += other
            }
            i = NSMaxRange(range)
        }
        return result
    }

    // MARK: - Einzelne Arten

    private static let brace = (open: unichar(0x7B), close: unichar(0x7D))
    private static let dates = Dictionary(uniqueKeysWithValues: DatePlaceholder.allCases.map { ($0.displayName, $0) })

    /// Datum, Datumsrechnung und Zwischenablage. Sie werden vor allem anderen aufgelöst
    /// und dürfen deshalb auch in Auswahloptionen und Beschriftungen stehen.
    private static func automatic(at i: Int, in ns: NSString) -> Token? {
        guard ns.character(at: i) == brace.open else { return nil }
        let rest = NSRange(location: i + 1, length: ns.length - i - 1)
        let close = ns.range(of: "}", range: rest)
        guard close.location != NSNotFound else { return nil }
        let inner = ns.substring(with: NSRange(location: i + 1, length: close.location - i - 1))
        let range = NSRange(location: i, length: close.location - i + 1)

        if "{\(inner)}" == Placeholder.clipboardTag { return Token(range: range, placeholder: .clipboard) }
        if let format = dates[inner] { return Token(range: range, placeholder: .date(format)) }

        let parts = inner.components(separatedBy: "|")
        guard parts.count == 4, parts[0] == "RECHNUNG",
              let amount = Int(parts[1]),
              let unit = DateArithmeticUnit(rawValue: parts[2]),
              let format = dates[parts[3]] else { return nil }
        return Token(range: range, placeholder: .arithmetic(amount: amount, unit: unit, format: format))
    }

    private static func dropdown(at i: Int, in ns: NSString) -> Token? {
        guard let (inner, end) = inner(after: DropdownPlaceholder.openTag, at: i, in: ns) else { return nil }
        let (options, groupId) = DropdownPlaceholder.parseInner(inner)
        guard !options.isEmpty else { return nil }
        return Token(range: NSRange(location: i, length: end - i),
                     placeholder: .dropdown(options: options, groupId: groupId))
    }

    private static func optional(at i: Int, in ns: NSString)
        -> (header: OptionalHeader, open: NSRange, close: NSRange, contentIsEmpty: Bool)? {
        guard let (inner, end) = inner(after: OptionalPlaceholder.openPrefix, at: i, in: ns) else { return nil }
        let close = ns.range(of: OptionalPlaceholder.closeTag, range: NSRange(location: end, length: ns.length - end))
        guard close.location != NSNotFound else { return nil }
        return (OptionalHeader(parsing: inner), NSRange(location: i, length: end - i), close, close.location == end)
    }

    /// Text nach `tag` bis zur schließenden Klammer und die Position dahinter.
    private static func inner(after tag: String, at i: Int, in ns: NSString) -> (String, end: Int)? {
        let start = i + (tag as NSString).length
        guard start <= ns.length,
              ns.compare(tag, options: .literal, range: NSRange(location: i, length: start - i)) == .orderedSame
        else { return nil }
        var j = start
        while j < ns.length {
            if let nested = automatic(at: j, in: ns) {
                j = NSMaxRange(nested.range)
            } else if ns.character(at: j) == brace.close {
                return (ns.substring(with: NSRange(location: start, length: j - start)), j + 1)
            } else {
                j += 1
            }
        }
        return nil
    }
}

extension Snippet {
    /// Titel und Vorschau für Listen. Ohne Namen steht der Text selbst als Titel.
    var listTexts: (title: String, preview: String) {
        let text = PlaceholderParser.readable(String(expansion.prefix(400)))
            .split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard name.isEmpty else { return (name, text) }
        return (text.isEmpty ? "Neuer Textbaustein" : text, "")
    }
}

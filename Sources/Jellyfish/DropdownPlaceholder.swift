import Cocoa

struct DropdownPlaceholder {
    let rawValue: String   // e.g. "{AUSWAHL:Herr|Frau}" or "{AUSWAHL:G1:Herr|Frau}"
    let options: [String]
    let groupId: Int?      // nil = ungrouped

    // MARK: - Syntax helpers

    static let openTag = "{AUSWAHL:"

    /// Build a placeholder string from options and an optional group ID.
    static func make(options: [String], groupId: Int?) -> String {
        let gid = groupId ?? (needsGroup(options) ? 1 : nil)
        return "{AUSWAHL:\(gid.map { "G\($0):" } ?? "")\(options.joined(separator: "|"))}"
    }

    /// Eine erste Option wie "10:00 Uhr" sieht aus wie eine Gruppennummer und würde beim
    /// Lesen abgeschnitten. Mit ausdrücklicher Gruppe davor bleibt sie heil.
    /// Das gilt auch für "{HH:MM} Uhr", das erst beim Einfügen zu "10:00 Uhr" wird.
    static func needsGroup(_ options: [String]) -> Bool {
        let text = DateArithmetic.resolve(in: DatePlaceholder.resolve(in: options.joined(separator: "|")))
        return parseInner(text).groupId != nil
    }

    // MARK: - Parsing

    /// Splits the part between `{AUSWAHL:` and `}` into group and options.
    static func parseInner(_ inner: String) -> (options: [String], groupId: Int?) {
        // Detect optional group prefix: "G<digits>:" or plain "<digits>:"
        var groupId: Int? = nil
        var optionsStr = inner
        if let colonIdx = inner.firstIndex(of: ":") {
            let prefix = inner[inner.startIndex..<colonIdx]
            let digits = prefix.hasPrefix("G") ? String(prefix.dropFirst()) : String(prefix)
            if !digits.isEmpty, digits.allSatisfy(\.isNumber), let gid = Int(digits) {
                groupId = gid
                optionsStr = String(inner[inner.index(after: colonIdx)...])
            }
        }
        return (PlaceholderParser.splitOptions(optionsStr).filter { !$0.isEmpty }, groupId)
    }

    /// Returns all dropdown placeholders in `text`, in order of appearance.
    static func parse(in text: String) -> [DropdownPlaceholder] {
        var results: [DropdownPlaceholder] = []
        var searchStart = text.startIndex
        while searchStart < text.endIndex,
              let tagRange = text.range(of: openTag, range: searchStart..<text.endIndex),
              let closeIdx = text[tagRange.upperBound...].firstIndex(of: "}") {
            let (opts, groupId) = parseInner(String(text[tagRange.upperBound..<closeIdx]))
            if !opts.isEmpty {
                let raw = String(text[tagRange.lowerBound...closeIdx])
                results.append(DropdownPlaceholder(rawValue: raw, options: opts, groupId: groupId))
            }
            let next = text.index(after: closeIdx)
            guard next < text.endIndex else { break }
            searchStart = next
        }
        return results
    }

    static func hasPlaceholders(in text: String) -> Bool {
        text.contains(openTag)
    }

    /// Hat die gewählte Option einen eigenen bedingten Text, steht nur dieser im Ergebnis.
    static func isReplaced(_ selection: String, of options: [String], groupId: Int?, by bound: [Int: Set<Int>]) -> Bool {
        guard let groupId, let index = options.firstIndex(of: selection) else { return false }
        return bound[groupId]?.contains(index) == true
    }

    /// Replaces each `{AUSWAHL:…}` with the corresponding element from `selections`.
    static func resolve(text: String, selections: [String]) -> String {
        let result = NSMutableAttributedString(string: text)
        resolve(in: result, selections: selections, linksURLs: false)
        return result.string
    }

    /// Ersetzt Stelle für Stelle: Dieselbe Auswahl kann mehrfach vorkommen und
    /// jeweils anders beantwortet sein.
    static func resolve(in text: NSMutableAttributedString, selections: [String], linksURLs: Bool = true) {
        let bound = OptionalPlaceholder.boundOptions(in: text.string)
        var position = 0
        for (i, placeholder) in parse(in: text.string).enumerated() {
            let found = (text.string as NSString).range(
                of: placeholder.rawValue, options: .literal, range: NSRange(location: position, length: text.length - position))
            guard found.location != NSNotFound else { continue }
            let selection = selections[safe: i] ?? placeholder.options.first ?? ""
            if isReplaced(selection, of: placeholder.options, groupId: placeholder.groupId, by: bound) {
                position = text.deleteLeavingNoEmptyLine(in: found)
                continue
            }
            guard linksURLs, let url = URL(string: selection), url.scheme == "https" || url.scheme == "http" else {
                text.replaceCharacters(in: found, with: selection)
                position = found.location + (selection as NSString).length
                continue
            }
            // Lesbaren Anzeige-Text aus dem URL-Pfad ableiten.
            // Wichtig: Anzeige-Text muss sich von der href-URL unterscheiden,
            // damit RTF-Leser (z.B. TinyMCE) den Link korrekt als Hyperlink erkennen.
            let slug = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }.last ?? ""
            let title = slug.isEmpty ? selection : slug.replacingOccurrences(of: "-", with: " ")
            text.replaceCharacters(in: found, with: title)
            let range = NSRange(location: found.location, length: (title as NSString).length)
            text.addAttributes([
                .link: url,
                .foregroundColor: NSColor.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ], range: range)
            position = NSMaxRange(range)
        }
    }
}

extension NSMutableAttributedString {
    /// Löscht den Bereich. Stand er allein in seinen Zeilen, verschwindet auch der Zeilenumbruch.
    /// - Returns: Position hinter der Lücke.
    func deleteLeavingNoEmptyLine(in range: NSRange) -> Int {
        let ns = string as NSString
        var start = 0, end = 0, contentsEnd = 0
        ns.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: range)
        var gap = range
        if start == range.location, contentsEnd == NSMaxRange(range) {
            if end == contentsEnd, start > 0 {  // letzte Zeile: den Umbruch davor nehmen
                ns.getLineStart(nil, end: nil, contentsEnd: &start, for: NSRange(location: start - 1, length: 0))
            }
            gap = NSRange(location: start, length: end - start)
        }
        deleteCharacters(in: gap)
        return gap.location
    }
}

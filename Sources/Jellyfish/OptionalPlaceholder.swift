import Foundation

struct GroupBinding: Equatable {
    var groupId: Int
    var includedIndices: Set<Int>
}

/// Der Teil zwischen `{optional:` und `}`:
/// "<Text>", "off:<Text>" oder "G<Gruppe>:<Index>,<Index>:<Text>"
struct OptionalHeader: Equatable {
    var label: String
    var binding: GroupBinding?
    var defaultEnabled = true

    init(label: String, binding: GroupBinding? = nil, defaultEnabled: Bool = true) {
        self.label = label
        self.binding = binding
        self.defaultEnabled = defaultEnabled
    }

    init(parsing header: String) {
        label = header
        if header.hasPrefix("off:") {
            defaultEnabled = false
            label = String(header.dropFirst(4))
        } else if header.hasPrefix("G") {
            let parts = header.dropFirst().split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
            if parts.count == 3, let groupId = Int(parts[0]) {
                let indices = parts[1].split(separator: ",").compactMap { Int($0) }
                binding = GroupBinding(groupId: groupId, includedIndices: Set(indices))
                label = String(parts[2])
            }
        }
    }

    var rawValue: String {
        if let binding {
            let indices = binding.includedIndices.sorted().map(String.init).joined(separator: ",")
            return "G\(binding.groupId):\(indices):\(label)"
        }
        return defaultEnabled ? label : "off:\(label)"
    }
}

struct OptionalBlock {
    let label: String
    let content: String
    let rawValue: String  // full "{optional:...}content{/optional}"
    let groupBinding: GroupBinding?
    let defaultEnabled: Bool
    /// Ohne eigenen Inhalt wird die Beschriftung eingefügt.
    let isInline: Bool
}

struct OptionalPlaceholder {
    static let openPrefix = "{optional:"
    static let closeTag   = "{/optional}"

    static func hasPlaceholders(in text: String) -> Bool {
        text.contains(openPrefix)
    }

    static func parse(in text: String) -> [OptionalBlock] {
        var results: [OptionalBlock] = []
        var searchStart = text.startIndex
        while searchStart < text.endIndex {
            guard let openRange = text.range(of: openPrefix, range: searchStart..<text.endIndex) else { break }
            guard let closeBrace = text[openRange.upperBound...].firstIndex(of: "}") else { break }
            let header = String(text[openRange.upperBound..<closeBrace])
            let contentStart = text.index(after: closeBrace)
            guard contentStart <= text.endIndex else { break }
            guard let closeRange = text.range(of: closeTag, range: contentStart..<text.endIndex) else { break }
            let content = String(text[contentStart..<closeRange.lowerBound])
            let rawValue = String(text[openRange.lowerBound..<closeRange.upperBound])

            let parsed = OptionalHeader(parsing: header)
            let effectiveContent = content.isEmpty ? parsed.label : content
            results.append(OptionalBlock(label: parsed.label, content: effectiveContent, rawValue: rawValue,
                                         groupBinding: parsed.binding, defaultEnabled: parsed.defaultEnabled, isInline: content.isEmpty))
            searchStart = closeRange.upperBound
        }
        return results
    }

    /// Je Gruppe die Optionen, zu denen es einen bedingten Text gibt.
    static func boundOptions(in text: String) -> [Int: Set<Int>] {
        parse(in: text).compactMap(\.groupBinding).reduce(into: [:]) {
            $0[$1.groupId, default: []].formUnion($1.includedIndices)
        }
    }

    /// Included indices → keep content; excluded → remove entire block.
    static func resolve(text: String, included: Set<Int>) -> String {
        let result = NSMutableAttributedString(string: text)
        resolve(in: result, included: included)
        return result.string
    }

    /// Behält die Formatierung des Inhalts und ersetzt Stelle für Stelle,
    /// damit gleichlautende Blöcke unabhängig voneinander bleiben.
    static func resolve(in text: NSMutableAttributedString, included: Set<Int>) {
        let blocks = parse(in: text.string)
        let answeredGroups = Set(included.compactMap { blocks[safe: $0]?.groupBinding?.groupId })
        var position = 0
        for (i, block) in blocks.enumerated() {
            let found = (text.string as NSString).range(
                of: block.rawValue, options: .literal, range: NSRange(location: position, length: text.length - position))
            guard found.location != NSNotFound else { continue }
            let contentLength = (block.content as NSString).length
            if !included.contains(i), let group = block.groupBinding?.groupId, answeredGroups.contains(group) {
                // Ein anderer Text der Gruppe erscheint: keine leere Zeile zurücklassen.
                position = text.deleteLeavingNoEmptyLine(in: found)
                continue
            }
            if !included.contains(i) {
                text.deleteCharacters(in: found)
                position = found.location
                continue
            }
            if block.isInline {
                text.replaceCharacters(in: found, with: block.content)
            } else {
                let closeLength = (closeTag as NSString).length
                text.deleteCharacters(in: NSRange(location: NSMaxRange(found) - closeLength, length: closeLength))
                text.deleteCharacters(in: NSRange(location: found.location, length: found.length - closeLength - contentLength))
            }
            position = found.location + contentLength
        }
    }
}

import Foundation

/// Source-level coverage guard for bare SF Symbols used as control labels.
/// The native app build separately validates SwiftUI types and modifiers.
@main struct IconHelpSmoke {
    static func main() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let sources = root.appendingPathComponent("Sources")
        let pattern = #"label:\s*\{\s*Image\(systemName:|SettingsLink\s*\{\s*Image\(systemName:"#
        let bareIcon = try NSRegularExpression(pattern: pattern)
        let nextLabel = try NSRegularExpression(pattern: #"label\s*:\s*\{"#)
        var covered = 0
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            let code = try String(contentsOf: file, encoding: .utf8)
            let ns = code as NSString
            for match in bareIcon.matches(in: code, range: NSRange(location: 0, length: ns.length)) {
                let start = NSMaxRange(match.range)
                let rest = ns.substring(from: start)
                let lines = rest.components(separatedBy: .newlines)
                var mods = lines[0]
                // Follow immediately attached, multiline SwiftUI modifiers.
                for line in lines.dropFirst() {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard trimmed.hasPrefix(".") || trimmed.hasPrefix("}.") else { break }
                    mods += "\n" + line
                }
                let length = (mods as NSString).length
                if let next = nextLabel.firstMatch(in: mods, range: NSRange(location: 0, length: length)) {
                    mods = (mods as NSString).substring(to: next.range.location)
                }
                guard mods.contains(".iconHelp(") else {
                    let line = ns.substring(to: match.range.location).components(separatedBy: .newlines).count
                    fatalError("Missing iconHelp at \(file.lastPathComponent):\(line)")
                }
                covered += 1
            }
        }
        guard covered >= 40 else { fatalError("Unexpectedly incomplete icon inventory") }
        print("PASS \(covered) bare icon controls have discoverable native help")
        let helper = try String(contentsOf: sources.appendingPathComponent("IconHelp.swift"), encoding: .utf8)
        guard helper.contains(".help(Text(tooltip))"), helper.contains(".accessibilityLabel(Text(title))") else {
            fatalError("The shared icon control must provide help and an accessible name")
        }
        print("PASS shared icon help provides native help and accessible names")
    }
}

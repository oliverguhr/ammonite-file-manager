import Foundation

enum FileNames {
    /// Finds a free name in the style of Finder.
    ///
    /// Without a suffix the results are "name 2", "name 3"; with the suffix "copy" they are
    /// "name copy", "name copy 2". The extension of files is kept at the end.
    static func free(_ name: String, suffix: String? = nil, isFolder: Bool, exists: (String) -> Bool) -> String {
        let fileExtension = isFolder ? "" : (name as NSString).pathExtension
        var base = fileExtension.isEmpty ? name : (name as NSString).deletingPathExtension
        if let suffix {
            // The copy of "name copy" is called "name copy 2".
            let escaped = NSRegularExpression.escapedPattern(for: suffix)
            base = base.replacingOccurrences(of: "(?<=.) \(escaped)( [0-9]+)?$", with: "", options: .regularExpression)
            base += " " + suffix
        }
        var number = suffix == nil ? 2 : 1
        while true {
            let numbered = number == 1 ? base : "\(base) \(number)"
            let candidate = fileExtension.isEmpty ? numbered : numbered + "." + fileExtension
            if !exists(candidate) { return candidate }
            number += 1
        }
    }

    static func isValid(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\0")
            && name.utf8.count <= 255
    }
}

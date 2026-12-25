import AmmoniteCore
import AppKit
import UniformTypeIdentifiers

/// Provides file icons without touching the disk on the main thread.
enum IconProvider {
    private static let cache = NSCache<NSString, NSImage>()

    /// Sets the icon of an entry. A generic icon is shown until the individual one is loaded.
    static func setIcon(of entry: FileEntry, on view: NSImageView, size: CGFloat) {
        view.identifier = .init(entry.path)
        let fileExtension = (entry.name as NSString).pathExtension.lowercased()
        // Files with an extension share the icon of their type; everything else can look different.
        let isIndividual = entry.isDirectory || entry.isSymbolicLink || fileExtension.isEmpty
        let key = (isIndividual ? entry.path : "." + fileExtension) as NSString
        if let known = cache.object(forKey: key) {
            view.image = resized(known, size)
            return
        }
        let type: UTType = entry.isDirectory ? .folder : UTType(filenameExtension: fileExtension) ?? .data
        let generic = NSWorkspace.shared.icon(for: type)
        view.image = resized(generic, size)
        guard isIndividual else {
            cache.setObject(generic, forKey: key)
            return
        }
        Task { [weak view] in
            let path = entry.path
            let icon = await Task.detached { SendableImage(image: NSWorkspace.shared.icon(forFile: path)) }.value.image
            cache.setObject(icon, forKey: key)
            if let view, view.identifier?.rawValue == path { view.image = resized(icon, size) }
        }
    }

    private static func resized(_ image: NSImage, _ size: CGFloat) -> NSImage {
        let copy = image.copy() as! NSImage
        copy.size = NSSize(width: size, height: size)
        return copy
    }
}

/// Carries an image that is not modified after its creation between threads.
struct SendableImage: @unchecked Sendable {
    let image: NSImage
}

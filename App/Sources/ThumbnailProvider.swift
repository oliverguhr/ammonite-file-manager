import AmmoniteCore
import AppKit
import QuickLookThumbnailing

/// Generates previews of file contents for the icon view.
enum ThumbnailProvider {
    private static let cache = NSCache<NSString, NSImage>()

    /// Replaces the icon in the view as soon as a thumbnail is available.
    static func load(_ entry: FileEntry, size: CGFloat, into view: NSImageView) -> Task<Void, Never>? {
        guard !entry.isDirectory, !entry.isSymbolicLink else { return nil }
        // A changed file needs a new thumbnail.
        let key = "\(entry.path)|\(size)|\(entry.modified?.timeIntervalSince1970 ?? 0)" as NSString
        if let known = cache.object(forKey: key) {
            view.image = known
            return nil
        }
        return Task { [weak view] in
            // Entries that only fly by while scrolling are not worth a thumbnail.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            let request = QLThumbnailGenerator.Request(
                fileAt: entry.url, size: NSSize(width: size, height: size),
                scale: view?.window?.backingScaleFactor ?? 2, representationTypes: .thumbnail
            )
            // Adds the frame of a page; the preview of a text file would be white on white.
            request.iconMode = true
            let image = await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { result, _ in
                        continuation.resume(returning: result.map { SendableImage(image: $0.nsImage) })
                    }
                }
            } onCancel: {
                QLThumbnailGenerator.shared.cancel(request)
            }
            guard let image = image?.image else { return }
            cache.setObject(image, forKey: key)
            if !Task.isCancelled { view?.image = image }
        }
    }
}

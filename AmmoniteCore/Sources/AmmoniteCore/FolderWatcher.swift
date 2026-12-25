import CoreServices
import Foundation

/// Reports changes in a folder and everything below it.
@MainActor
public final class FolderWatcher {
    private var stream: FSEventStreamRef?
    private let handler: Handler

    @MainActor
    private final class Handler {
        let root: String
        let realRoot: String
        let onChange: @MainActor (Set<String>?) -> Void

        init(root: String, onChange: @escaping @MainActor (Set<String>?) -> Void) {
            self.root = root
            self.onChange = onChange
            // FSEvents reports paths without symbolic links.
            let resolved = realpath(root, nil)
            realRoot = resolved.map { String(cString: $0) } ?? root
            free(resolved)
        }

        func handle(_ paths: [String], flags: [FSEventStreamEventFlags]) {
            let mustRescan = flags.contains { $0 & UInt32(kFSEventStreamEventFlagMustScanSubDirs) != 0 }
            let changed = Set(paths.map { path in
                let path = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
                guard realRoot != root, path.hasPrefix(realRoot) else { return path }
                return root + path.dropFirst(realRoot.count)
            })
            onChange(mustRescan ? nil : changed)
        }
    }

    /// `onChange` receives the folders whose contents changed, or `nil` when everything may have changed.
    public init(path: String, onChange: @escaping @MainActor (Set<String>?) -> Void) {
        handler = Handler(root: path, onChange: onChange)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(handler).toOpaque(), retain: nil, release: nil,
            copyDescription: nil
        )
        stream = FSEventStreamCreate(
            nil,
            { _, info, count, paths, flags, _ in
                nonisolated(unsafe) let info = info!
                let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as! [String]
                let flags = Array(UnsafeBufferPointer(start: flags, count: count))
                // The stream delivers its events on the main queue.
                MainActor.assumeIsolated {
                    Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue().handle(paths, flags: flags)
                }
            },
            &context, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot)
        )
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    isolated deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}

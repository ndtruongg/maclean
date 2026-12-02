import CoreServices
import Foundation

/// Lightweight macOS `FSEvents` directory watcher that coalesces filesystem changes
/// and reports affected directories without polling or noticeable CPU usage.
final class DirectoryWatcher: @unchecked Sendable {
    private var streamRef: FSEventStreamRef?
    private let queue = DispatchQueue(label: "com.truong.maclean.fsevents", qos: .utility)
    private let onChangedPaths: @Sendable ([String]) -> Void

    private static let ignoredSubstrings = [
        "/Library/Application Support/Maclean",
        "/.Trash/",
        "/.DS_Store",
        "/Library/Saved Application State/"
    ]

    init(onChangedPaths: @escaping @Sendable ([String]) -> Void) {
        self.onChangedPaths = onChangedPaths
    }

    deinit {
        stop()
    }

    func start(watching path: String) {
        stop()

        let pathsToWatch = [path] as CFArray
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, clientCallBackInfo, numEvents, eventPaths, _, _ in
            guard let info = clientCallBackInfo else { return }
            let watcher = Unmanaged<DirectoryWatcher>.fromOpaque(info).takeUnretainedValue()
            let cfPaths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
            var filtered: [String] = []
            filtered.reserveCapacity(numEvents)

            for i in 0..<numEvents {
                if let rawPtr = CFArrayGetValueAtIndex(cfPaths, i) {
                    let cfStr = Unmanaged<CFString>.fromOpaque(rawPtr).takeUnretainedValue()
                    let pathStr = cfStr as String
                    if !DirectoryWatcher.ignoredSubstrings.contains(where: { pathStr.contains($0) }) {
                        filtered.append(pathStr)
                    }
                }
            }

            if !filtered.isEmpty {
                watcher.onChangedPaths(filtered)
            }
        }

        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            2.0, // Coalesce bursts every 2 seconds
            flags
        ) else {
            return
        }

        streamRef = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    func stop() {
        guard let stream = streamRef else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        streamRef = nil
    }
}

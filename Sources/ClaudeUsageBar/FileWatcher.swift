import CoreServices
import Foundation

/// Calls back on the main actor when any file in a folder changes, however it was written.
@MainActor
final class FileWatcher {
    private var stream: FSEventStreamRef?
    private let onChange: @MainActor () -> Void

    init(folder: URL, onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        // The app keeps its watcher until it quits, so the unretained pointer stays valid.
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.onChange() }
        }
        stream = FSEventStreamCreate(
            nil, callback, &context, [folder.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents)
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }
}

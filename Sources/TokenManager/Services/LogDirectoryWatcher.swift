import CoreServices
import Foundation

/// Watches local Coding Agent log directories via macOS FSEvents and triggers a debounced callback on changes.
final class LogDirectoryWatcher {
    private var streamRef: FSEventStreamRef?
    private let queue = DispatchQueue(label: "com.ryanqiao.TokenManager.fsevents", qos: .utility)
    private var debounceWorkItem: DispatchWorkItem?
    private let debounceSeconds: TimeInterval
    private let onChange: @Sendable () -> Void

    init(debounceSeconds: TimeInterval = 2.0, onChange: @escaping @Sendable () -> Void) {
        self.debounceSeconds = debounceSeconds
        self.onChange = onChange
    }

    func start(paths: [String]) {
        stop()
        let existingPaths = paths.filter { FileManager.default.fileExists(atPath: $0) }
        guard !existingPaths.isEmpty else { return }

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, clientCallBackInfo, _, _, _, _ in
            guard let clientCallBackInfo else { return }
            let watcher = Unmanaged<LogDirectoryWatcher>.fromOpaque(clientCallBackInfo).takeUnretainedValue()
            watcher.scheduleDebouncedTrigger()
        }

        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes |
            kFSEventStreamCreateFlagNoDefer |
            kFSEventStreamCreateFlagFileEvents
        )

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            existingPaths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1.0,
            flags
        ) else {
            return
        }

        self.streamRef = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    private func scheduleDebouncedTrigger() {
        debounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.onChange()
        }
        debounceWorkItem = item
        queue.asyncAfter(deadline: .now() + debounceSeconds, execute: item)
    }

    func stop() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        if let stream = streamRef {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            streamRef = nil
        }
    }

    deinit {
        stop()
    }
}

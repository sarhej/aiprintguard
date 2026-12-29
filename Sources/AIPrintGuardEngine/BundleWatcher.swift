import CoreServices
import Foundation

public final class BundleWatcher: @unchecked Sendable {
    private static let streamRetain: CFAllocatorRetainCallBack = { info in
        guard let info else { return nil }
        let retained = Unmanaged<BundleWatcher>.fromOpaque(info).retain()
        return UnsafeRawPointer(retained.toOpaque())
    }

    private static let streamRelease: CFAllocatorReleaseCallBack = { info in
        Unmanaged<BundleWatcher>.fromOpaque(info!).release()
    }

    public var onChange: (@Sendable () -> Void)?

    private var stream: FSEventStreamRef?
    private let paths: [String]
    private let queue = DispatchQueue(label: "app.aiprintguard.watcher")

    public init(paths: [String]) {
        self.paths = paths
    }

    public func start() {
        queue.sync {
            stopLocked()
            var context = FSEventStreamContext(
                version: 0,
                info: Unmanaged.passRetained(self).toOpaque(),
                retain: BundleWatcher.streamRetain,
                release: BundleWatcher.streamRelease,
                copyDescription: nil
            )
            let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
                guard let info else { return }
                let watcher = Unmanaged<BundleWatcher>.fromOpaque(info).takeUnretainedValue()
                watcher.onChange?()
            }
            let cfPaths = paths as CFArray
            stream = FSEventStreamCreate(
                kCFAllocatorDefault,
                callback,
                &context,
                cfPaths,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                0.4,
                FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
            )
            if let stream {
                FSEventStreamSetDispatchQueue(stream, queue)
                FSEventStreamStart(stream)
            } else {
                Unmanaged<BundleWatcher>.fromOpaque(context.info!).release()
            }
        }
    }

    public func stop() {
        queue.sync {
            stopLocked()
        }
    }

    private func stopLocked() {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }

    deinit {
        stop()
    }
}
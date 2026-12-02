import Foundation
import Network

protocol ConnectivityMonitoring: AnyObject {
    func start(onChange: @escaping @Sendable (Bool) -> Void)
    func cancel()
}

final class NWPathConnectivityMonitor: ConnectivityMonitoring {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "ScoutCapture.connectivityMonitor")

    func start(onChange: @escaping @Sendable (Bool) -> Void) {
        monitor.pathUpdateHandler = { path in
            onChange(path.status == .satisfied)
        }
        monitor.start(queue: queue)
    }

    func cancel() {
        monitor.cancel()
    }
}

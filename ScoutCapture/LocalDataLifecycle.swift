import Foundation

/// Local storage lifecycle operations, including the explicit diagnostic reset.
protocol LocalDataLifecycleManaging {
    func shutdown()
    func wipeAllLocalData() throws
}

struct LocalStoreDataLifecycleManager: LocalDataLifecycleManaging {
    let store: LocalStore

    func shutdown() {
        store.shutdown()
    }

    func wipeAllLocalData() throws {
        try store.wipeAllLocalData()
    }
}

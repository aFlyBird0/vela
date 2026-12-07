import Dispatch

enum DisplayConfigurationQueue {
    private static let queue = DispatchQueue(label: "app.aiomni.awakepet.display-configuration")

    static func perform<Value: Sendable>(_ configure: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result(catching: configure))
            }
        }
    }
}

import CoreGraphics

/// Holds WindowServer's black output blend across display configuration commits.
@MainActor
public struct BlackoutDisplayFade {
    private let token: CGDisplayFadeReservationToken

    public static func begin() async -> Self? {
        for _ in 0..<16 {
            var token = CGDisplayFadeReservationToken()
            let result = CGAcquireDisplayFadeReservation(15, &token)
            if result == .success {
                let fade = Self(token: token)
                if fade.cover() { return fade }
                fade.release()
                return nil
            }
            guard result == .noneAvailable else { return nil }
            do { try await Task.sleep(for: .milliseconds(50)) }
            catch { return nil }
        }
        return nil
    }

    @discardableResult
    public func cover() -> Bool {
        CGDisplayFade(token, 0, Float(kCGDisplayBlendNormal), Float(kCGDisplayBlendSolidColor),
                      0, 0, 0, 1) == .success
    }

    public func release() {
        _ = CGReleaseDisplayFadeReservation(token)
    }
}

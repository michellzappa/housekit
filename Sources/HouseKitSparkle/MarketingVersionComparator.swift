import Foundation
@preconcurrency import Sparkle

/// Compares two builds by their marketing version (`CFBundleShortVersionString`)
/// first. Sparkle alone compares only the build number (`CFBundleVersion`).
///
/// The apps take the build number from `git rev-list --count HEAD` in the
/// checkout that built them. A local build installed in /Applications can come
/// from a checkout that is ahead of or behind the release commit. Its build
/// number then does not follow the releases, and Sparkle gets two things wrong:
///
/// - It offers "2.4.2 to 2.4.2" when the local 2.4.2 has a lower build number
///   than the released 2.4.2.
/// - It calls a local 2.4.1 "the latest version" when its build number is
///   higher than the released 2.4.2.
///
/// The rule here: a higher marketing version is newer, and the same marketing
/// version is the same version. The build number decides only when a marketing
/// version is unknown.
///
/// Sparkle gives the comparator only build numbers. The comparator learns the
/// marketing version of each build from the running app and from the appcast,
/// which Sparkle hands to the delegate before it compares anything.
final class MarketingVersionComparator: NSObject, SUVersionComparison, @unchecked Sendable {
    private let lock = NSLock()
    private var marketingByBuild: [String: String] = [:]
    private let standard = SUStandardVersionComparator.default

    /// - Parameters:
    ///   - build: The running app's `CFBundleVersion`.
    ///   - marketing: The running app's `CFBundleShortVersionString`.
    init(build: String?, marketing: String?) {
        if let build, let marketing {
            marketingByBuild[build] = marketing
        }
    }

    /// Records the marketing version of each item in a loaded appcast. An
    /// item's entry replaces the running app's when the build numbers match.
    func learn(_ items: [SUAppcastItem]) {
        lock.lock()
        defer { lock.unlock() }
        for item in items {
            marketingByBuild[item.versionString] = item.displayVersionString
        }
    }

    func marketingVersion(forBuild build: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return marketingByBuild[build]
    }

    func compareVersion(_ versionA: String, toVersion versionB: String) -> ComparisonResult {
        if versionA == versionB { return .orderedSame }
        guard let marketingA = marketingVersion(forBuild: versionA),
              let marketingB = marketingVersion(forBuild: versionB)
        else {
            return standard.compareVersion(versionA, toVersion: versionB)
        }
        return standard.compareVersion(marketingA, toVersion: marketingB)
    }
}

import Foundation

// The pacing engine for the unfiltered native store rating prompt.
// Rules: michellzappa/factory `standards/ratings.md`.
//
// No sentiment gate, no "5 stars" copy, no gated feature. The engine only decides WHEN to ask.
// `HouseKitUI` holds the StoreKit call. An app names its satisfaction moment and calls
// `recordSatisfaction()` there, and calls `recordError()` where it shows a user-facing error.

/// Pacing defaults. An app may tune `minEvents` and records the change in its own code.
public struct RatingPromptConfig: Sendable, Equatable {
    public let minInstallDays: Int
    public let minEvents: Int
    public let minActiveDays: Int
    public let cooldownDays: Int
    public let errorQuietHours: Int
    /// Seconds to wait after the last satisfaction event. A new event restarts the wait.
    public let settleDelay: TimeInterval

    public init(
        minInstallDays: Int = 3,
        minEvents: Int = 5,
        minActiveDays: Int = 2,
        cooldownDays: Int = 60,
        errorQuietHours: Int = 24,
        settleDelay: TimeInterval = 1.5
    ) {
        self.minInstallDays = minInstallDays
        self.minEvents = minEvents
        self.minActiveDays = minActiveDays
        self.cooldownDays = cooldownDays
        self.errorQuietHours = errorQuietHours
        self.settleDelay = settleDelay
    }

    public static let houseDefault = RatingPromptConfig()
}

/// Device-local pacing state. It needs no backend sync.
public protocol RatingPromptStore: AnyObject, Sendable {
    var firstLaunchAt: Date? { get set }
    var eventCount: Int { get set }
    var activeDayKeys: Set<String> { get set }
    var lastPromptAt: Date? { get set }
    var lastErrorAt: Date? { get set }
}

/// `UserDefaults`-backed store. `prefix` keeps the keys of two apps in one app group apart.
public final class UserDefaultsRatingPromptStore: RatingPromptStore, @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix: String

    public init(defaults: UserDefaults = .standard, prefix: String = "houseKit.ratingPrompt") {
        self.defaults = defaults
        self.prefix = prefix
    }

    private func key(_ name: String) -> String { "\(prefix).\(name)" }

    public var firstLaunchAt: Date? {
        get { defaults.object(forKey: key("firstLaunchAt")) as? Date }
        set { defaults.set(newValue, forKey: key("firstLaunchAt")) }
    }

    public var eventCount: Int {
        get { defaults.integer(forKey: key("eventCount")) }
        set { defaults.set(newValue, forKey: key("eventCount")) }
    }

    public var activeDayKeys: Set<String> {
        get { Set(defaults.stringArray(forKey: key("activeDayKeys")) ?? []) }
        set { defaults.set(Array(newValue).sorted(), forKey: key("activeDayKeys")) }
    }

    public var lastPromptAt: Date? {
        get { defaults.object(forKey: key("lastPromptAt")) as? Date }
        set { defaults.set(newValue, forKey: key("lastPromptAt")) }
    }

    public var lastErrorAt: Date? {
        get { defaults.object(forKey: key("lastErrorAt")) as? Date }
        set { defaults.set(newValue, forKey: key("lastErrorAt")) }
    }
}

/// In-memory store for unit tests.
public final class InMemoryRatingPromptStore: RatingPromptStore, @unchecked Sendable {
    public var firstLaunchAt: Date?
    public var eventCount: Int = 0
    public var activeDayKeys: Set<String> = []
    public var lastPromptAt: Date?
    public var lastErrorAt: Date?

    public init() {}
}

/// Decides when to ask the OS for a rating. The OS owns the sheet and its yearly quota.
public final class RatingPromptController: @unchecked Sendable {
    private let lock = NSLock()
    private let store: any RatingPromptStore
    private let config: RatingPromptConfig
    private let calendar: Calendar
    private let isSuppressed: @Sendable () -> Bool
    private let requestHandler: @Sendable () -> Void
    private var pending = false
    private var settleTask: Task<Void, Never>?

    /// - Parameters:
    ///   - isSuppressed: true in demo mode, UI tests, screenshot capture and any build outside the
    ///     store. The default suppresses XCTest and every macOS build; a Mac App Store app passes
    ///     its own closure (for example `{ DemoMode.isOn }`).
    ///   - requestHandler: asks the OS for the sheet. `HouseKitUI` supplies the StoreKit call.
    public init(
        store: any RatingPromptStore = UserDefaultsRatingPromptStore(),
        config: RatingPromptConfig = .houseDefault,
        calendar: Calendar = Calendar(identifier: .gregorian),
        isSuppressed: @escaping @Sendable () -> Bool = { RatingPromptController.environmentSuppressed },
        requestHandler: @escaping @Sendable () -> Void
    ) {
        self.store = store
        self.config = config
        self.calendar = calendar
        self.isSuppressed = isSuppressed
        self.requestHandler = requestHandler
    }

    /// Stamps the first launch once.
    public func noteLaunch(now: Date = Date()) {
        lock.withLock {
            if store.firstLaunchAt == nil { store.firstLaunchAt = now }
        }
    }

    /// Records a user-facing error. It starts the quiet window and drops a pending request.
    public func recordError(now: Date = Date()) {
        lock.withLock {
            store.lastErrorAt = now
            cancelPendingLocked()
        }
    }

    /// Drops a request that waits for the settle delay (undo, delete, or other friction).
    public func cancelPending() {
        lock.withLock { cancelPendingLocked() }
    }

    /// Records one satisfaction event. When every pacing rule passes, it asks the OS after
    /// `settleDelay`. Returns true when this event passed pacing.
    @discardableResult
    public func recordSatisfaction(now: Date = Date(), suppressed: Bool? = nil) -> Bool {
        let blocked = suppressed ?? isSuppressed()
        let eligible: Bool = lock.withLock {
            if store.firstLaunchAt == nil { store.firstLaunchAt = now }
            store.eventCount += 1

            var days = store.activeDayKeys
            days.insert(dayKey(for: now))
            if days.count > 14 { days = Set(days.sorted().suffix(14)) }
            store.activeDayKeys = days

            guard !blocked, isEligibleLocked(now: now) else { return false }
            store.lastPromptAt = now
            pending = true
            return true
        }
        scheduleIfPending()
        return eligible
    }

    // MARK: Settle delay

    /// Waits `settleDelay` after the latest event, then asks the OS. Each new event restarts the wait.
    private func scheduleIfPending() {
        let delay = config.settleDelay
        lock.lock()
        guard pending else {
            lock.unlock()
            return
        }
        settleTask?.cancel()
        if delay <= 0 {
            pending = false
            settleTask = nil
            lock.unlock()
            requestHandler()
            return
        }
        settleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.firePending()
        }
        lock.unlock()
    }

    private func firePending() {
        let fire: Bool = lock.withLock {
            guard pending else { return false }
            pending = false
            settleTask = nil
            return true
        }
        if fire { requestHandler() }
    }

    private func cancelPendingLocked() {
        pending = false
        settleTask?.cancel()
        settleTask = nil
    }

    // MARK: Pacing

    private func isEligibleLocked(now: Date) -> Bool {
        guard let firstLaunchAt = store.firstLaunchAt else { return false }
        guard now.timeIntervalSince(firstLaunchAt) >= TimeInterval(config.minInstallDays) * 86_400 else { return false }
        guard store.eventCount >= config.minEvents else { return false }
        guard store.activeDayKeys.count >= config.minActiveDays else { return false }

        if let lastPromptAt = store.lastPromptAt,
            now.timeIntervalSince(lastPromptAt) < TimeInterval(config.cooldownDays) * 86_400
        {
            return false
        }
        if let lastErrorAt = store.lastErrorAt,
            now.timeIntervalSince(lastErrorAt) < TimeInterval(config.errorQuietHours) * 3_600
        {
            return false
        }
        return true
    }

    private func dayKey(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// XCTest and Swift Testing runs never ask. A macOS build never asks by default, because a
    /// direct download has no store page to rate.
    public static var environmentSuppressed: Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return true }
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }
}

import Combine
import Foundation

enum TimerSound: String, CaseIterable {
    case warmChime = "WarmChime", woodTap = "WoodTap", bell = "Bell", silent = "Silent"

    var label: String {
        switch self {
        case .warmChime: return "Warm chime"
        case .woodTap: return "Wood tap"
        case .bell: return "Original bell"
        case .silent: return "Silent"
        }
    }

    static var saved: Self {
        get { UserDefaults.standard.string(forKey: "timerSound").flatMap(Self.init(rawValue:)) ?? .warmChime }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "timerSound") }
    }
}

enum IntervalKind: String, Codable {
    case focus, rest
}

struct Session: Codable, Equatable {
    let kind: IntervalKind
    let minutes: Int
    let end: Date
}

enum Phase: Codable, Equatable {
    case idle
    case running(Session)
    case paused(Session, remaining: TimeInterval)
    case finished(Session)

    var isActive: Bool {
        switch self {
        case .running, .paused: return true
        default: return false
        }
    }
}

// All mutations run on the application run loop. One deadline drives both the
// reminder and the optional countdown, including after a sleep or relaunch.
final class FocusClock: ObservableObject {
    @Published private(set) var phase: Phase
    @Published private(set) var defaultMinutes: Int
    var onChange: ((Phase, Phase) -> Void)?
    private let defaults: UserDefaults
    private var alarm: Timer?
    private var activity: NSObjectProtocol?
    static let allowedMinutes = 1...180

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.integer(forKey: "defaultMinutes")
        defaultMinutes = Self.allowedMinutes.contains(saved) ? saved : 25
        phase = defaults.data(forKey: "session").flatMap {
            try? JSONDecoder().decode(Phase.self, from: $0)
        } ?? .idle
    }

    func setDefault(_ minutes: Int) {
        guard Self.allowedMinutes.contains(minutes) else { return }
        defaultMinutes = minutes
        defaults.set(minutes, forKey: "defaultMinutes")
    }

    func start(_ kind: IntervalKind, minutes: Int, now: Date = Date()) {
        guard Self.allowedMinutes.contains(minutes) else { return }
        guard !phase.isActive else { return }
        let end = now.addingTimeInterval(Double(minutes) * 60)
        change(to: .running(Session(kind: kind, minutes: minutes, end: end)))
        reconcile(at: now)
    }

    func togglePause(at now: Date = Date()) {
        switch phase {
        case let .running(session):
            let remaining = session.end.timeIntervalSince(now)
            if remaining > 0 {
                change(to: .paused(session, remaining: remaining))
            } else {
                reconcile(at: now)
            }
        case let .paused(session, remaining):
            change(to: .running(Session(kind: session.kind, minutes: session.minutes,
                                        end: now.addingTimeInterval(remaining))))
            reconcile(at: now)
        default: break
        }
    }

    func clear() {
        change(to: .idle)
    }

    func reconcile(at now: Date = Date()) {
        guard case let .running(session) = phase else { return }
        if session.end <= now {
            change(to: .finished(session))
            return
        }
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Deliver the timer reminder"
            )
        }
        alarm?.invalidate()
        let timer = Timer(fire: session.end, interval: 0, repeats: false) { [weak self] _ in
            self?.reconcile()
        }
        RunLoop.main.add(timer, forMode: .common)
        alarm = timer
    }

    private func change(to newPhase: Phase) {
        alarm?.invalidate()
        alarm = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        let previous = phase
        phase = newPhase
        if case .idle = phase {
            defaults.removeObject(forKey: "session")
        } else if let data = try? JSONEncoder().encode(phase) {
            defaults.set(data, forKey: "session")
        }
        onChange?(previous, newPhase)
    }
}

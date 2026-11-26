import Foundation
import Combine
import SwiftUI

@Observable
final class TimerManager {

    // MARK: - Published State

    var phase: TimerPhase = .idle
    var sessionType: TimerSessionType = .work
    var remainingSeconds: TimeInterval = 25 * 60
    var totalSeconds: TimeInterval = 25 * 60
    var completedWorkSessions: Int = 0
    /// True while a one-time duration override is pending for the next start.
    private(set) var hasCustomDuration = false

    /// Text typed into the time field but not yet confirmed with Enter.
    /// Applied automatically if the user starts the timer first.
    var draftDuration: String?

    var canEditDuration: Bool { phase == .idle || phase == .finished }

    // MARK: - Computed

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1.0 - (remainingSeconds / totalSeconds)
    }

    var formattedTime: String {
        let minutes = Int(remainingSeconds) / 60
        let seconds = Int(remainingSeconds) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var menuBarText: String {
        guard phase == .running || phase == .paused else { return "" }
        return formattedTime
    }

    var isRunning: Bool { phase == .running }

    // MARK: - Dependencies

    private let settings: PomidorSettings
    private let notificationManager: NotificationManager
    private let soundManager: SoundManager
    private var timerCancellable: AnyCancellable?
    private var settingsCancellable: AnyCancellable?

    init(
        settings: PomidorSettings = .shared,
        notificationManager: NotificationManager = .shared,
        soundManager: SoundManager = .shared
    ) {
        self.settings = settings
        self.notificationManager = notificationManager
        self.soundManager = soundManager
        resetToSession(.work)
        observeSettings()
    }

    private func observeSettings() {
        settingsCancellable = settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if (self.phase == .idle || self.phase == .finished) && !self.hasCustomDuration {
                    let newDuration = self.settings.duration(for: self.sessionType)
                    self.totalSeconds = newDuration
                    self.remainingSeconds = newDuration
                }
            }
    }

    // MARK: - Controls

    func start() {
        if let draft = draftDuration {
            setCustomDuration(from: draft)
            draftDuration = nil
        }
        guard phase == .idle || phase == .paused || phase == .finished else { return }

        if (phase == .idle || phase == .finished) && !hasCustomDuration {
            resetToSession(sessionType)
        }
        // The override applies to this run only; later sessions use settings.
        hasCustomDuration = false

        phase = .running
        startTicking()
    }

    func pause() {
        guard phase == .running else { return }
        phase = .paused
        stopTicking()
    }

    func togglePlayPause() {
        if phase == .running {
            pause()
        } else {
            start()
        }
    }

    func skip() {
        stopTicking()
        if sessionType == .work {
            completedWorkSessions += 1
        }
        let next = nextSessionType()
        sessionType = next
        resetToSession(next)
        phase = .idle
    }

    func reset() {
        stopTicking()
        phase = .idle
        completedWorkSessions = 0
        resetToSession(.work)
    }

    /// One-time override of the current session length, before it starts.
    /// Accepts "mm" or "mm:ss". Returns false if the input is invalid.
    @discardableResult
    func setCustomDuration(from text: String) -> Bool {
        guard canEditDuration, let seconds = Self.parseDuration(text) else { return false }
        totalSeconds = seconds
        remainingSeconds = seconds
        hasCustomDuration = true
        return true
    }

    static func parseDuration(_ text: String) -> TimeInterval? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        var seconds: Int
        switch parts.count {
        case 1:
            guard let m = Int(parts[0]) else { return nil }
            seconds = m * 60
        case 2:
            guard let m = Int(parts[0]), let s = Int(parts[1]), s >= 0, s < 60 else { return nil }
            seconds = m * 60 + s
        default:
            return nil
        }
        guard seconds >= 1, seconds <= 180 * 60 else { return nil }
        return TimeInterval(seconds)
    }

    // MARK: - Timer Engine

    private func startTicking() {
        timerCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.tick()
            }
    }

    private func stopTicking() {
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    private func tick() {
        guard remainingSeconds > 0 else { return }
        remainingSeconds -= 1

        if remainingSeconds <= 0 {
            onSessionComplete()
        }
    }

    // MARK: - Session Management

    private func onSessionComplete() {
        stopTicking()
        phase = .finished

        if sessionType == .work {
            completedWorkSessions += 1
        }

        if settings.playSoundOnComplete {
            soundManager.playCompletionSound()
        }

        if settings.showNotifications {
            notificationManager.sendSessionComplete(sessionType: sessionType)
        }

        let nextSession = nextSessionType()
        let shouldAutoStart = (nextSession == .work && settings.autoStartWork)
            || (nextSession != .work && settings.autoStartBreaks)

        sessionType = nextSession
        resetToSession(nextSession)

        if shouldAutoStart {
            start()
        }
    }

    private func nextSessionType() -> TimerSessionType {
        switch sessionType {
        case .work:
            if completedWorkSessions >= settings.sessionsBeforeLongBreak {
                return .longBreak
            }
            return .shortBreak
        case .shortBreak, .longBreak:
            if sessionType == .longBreak {
                completedWorkSessions = 0
            }
            return .work
        }
    }

    private func resetToSession(_ session: TimerSessionType) {
        sessionType = session
        hasCustomDuration = false
        draftDuration = nil
        let duration = settings.duration(for: session)
        totalSeconds = duration
        remainingSeconds = duration
    }
}

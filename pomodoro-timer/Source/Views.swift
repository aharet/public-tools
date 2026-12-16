import SwiftUI

private let mint = Color(red: 0.57, green: 0.85, blue: 0.76)
private let ink = Color(red: 0.08, green: 0.15, blue: 0.13)
private let secondaryInk = Color(white: 0.76)
private let surface = LinearGradient(
    colors: [Color(red: 0.17, green: 0.16, blue: 0.16), Color(red: 0.11, green: 0.14, blue: 0.13)],
    startPoint: .topLeading, endPoint: .bottomTrailing
)

struct DialMark: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = side * 0.35
            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: .degrees(-90),
                       endAngle: .degrees(209), clockwise: false)
            context.stroke(arc, with: .color(mint), style: StrokeStyle(lineWidth: side * 0.086, lineCap: .round))
            let angle = 4.18
            let dot = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            let d = side * 0.105
            context.fill(Path(ellipseIn: CGRect(x: dot.x - d/2, y: dot.y - d/2, width: d, height: d)),
                         with: .color(.white))
        }
        .accessibilityHidden(true)
    }
}

private struct MintButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .foregroundStyle(ink)
            .background(mint.opacity(configuration.isPressed ? 0.78 : 1),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private func durationText(_ seconds: Int) -> String {
    String(format: "%02d:%02d", seconds / 60, seconds % 60)
}

private struct BreakChoices: View {
    var isSecondary = false
    let choose: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach([10, 15, 30], id: \.self) { minutes in
                Button { choose(minutes) } label: {
                    Text("\(minutes) min")
                        .font(.system(size: 12, weight: isSecondary ? .regular : .medium))
                        .frame(width: 56, height: 24)
                        .foregroundStyle(isSecondary ? secondaryInk : mint)
                        .background(isSecondary ? Color.white.opacity(0.035) : mint.opacity(0.12), in: Capsule())
                        .overlay {
                            if isSecondary { Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.75) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Start \(minutes)-minute break")
            }
        }
    }
}

private final class ControlsForm: ObservableObject {
    @Published var settings = false
    @Published var countdownHovered = false
    @Published var selected: Int
    @Published var entry = ""
    @Published var invalid = false
    @Published var showIcon = true
    @Published var sound = TimerSound.saved

    init(selected: Int) { self.selected = selected }
}

private extension Phase {
    var pausedRemaining: TimeInterval? {
        if case let .paused(_, remaining) = self { return remaining }
        return nil
    }

    var offersBreak: Bool {
        if case let .finished(session) = self { return session.kind == .focus }
        return false
    }
}

struct ControlsView: View {
    static func timerSize(for phase: Phase) -> CGSize {
        CGSize(width: 294, height: phase.offersBreak ? 256 : 224)
    }
    static let settingsSize = CGSize(width: 348, height: 276)
    @ObservedObject var clock: FocusClock
    let start: (IntervalKind, Int) -> Void
    let cancel: () -> Void
    let preview: (TimerSound?) -> Void
    let listen: (TimerSound) -> Void
    let quit: () -> Void
    let showsMenuIcon: Bool
    let setIconVisibility: (Bool) -> Void
    let settingsChanged: (Bool) -> Void

    @ObservedObject private var form: ControlsForm

    init(clock: FocusClock, start: @escaping (IntervalKind, Int) -> Void,
         cancel: @escaping () -> Void,
         preview: @escaping (TimerSound?) -> Void, listen: @escaping (TimerSound) -> Void, quit: @escaping () -> Void,
         showsMenuIcon: Bool, setIconVisibility: @escaping (Bool) -> Void, settingsChanged: @escaping (Bool) -> Void) {
        self.clock = clock
        self.start = start
        self.cancel = cancel
        self.listen = listen
        self.preview = preview
        self.showsMenuIcon = showsMenuIcon
        self.settingsChanged = settingsChanged
        self.setIconVisibility = setIconVisibility
        self.quit = quit
        form = ControlsForm(selected: clock.defaultMinutes)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                DialMark().frame(width: 22, height: 22)
                Text(form.settings ? "Settings" : "Pomodoro Timer")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                if form.settings {
                    Button("Cancel") { form.settings = false }
                        .buttonStyle(.plain).foregroundStyle(secondaryInk)
                } else {
                    if !clock.phase.isActive {
                        Button(action: quit) {
                            Image(systemName: "power")
                                .frame(width: 26, height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).foregroundStyle(secondaryInk)
                        .accessibilityLabel("Quit app").help("Quit app")
                    }
                    Button {
                        form.entry = String(clock.defaultMinutes)
                        form.sound = .saved
                        form.showIcon = showsMenuIcon
                        form.invalid = false
                        form.settings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 28, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settings")
                    .help("Settings")
                    .contextMenu {
                        Button("Preview reminder") { preview(nil) }
                    }
                }
            }
            .frame(height: 26)
            if form.settings {
                settingsBody
            } else {
                switch clock.phase {
                case .idle, .finished:
                    Spacer(minLength: 2)
                    Text(durationText(form.selected * 60)).modifier(Digits(size: clock.phase.offersBreak ? 46 : 61))
                        .accessibilityLabel("\(form.selected) minutes")
                    HStack(spacing: 6) {
                        ForEach(Array(Set([15, 25, clock.defaultMinutes])).sorted(), id: \.self) { minutes in
                            Button {
                                form.selected = minutes
                            } label: {
                                Text("\(minutes) min")
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(minWidth: 52, minHeight: 26)
                                    .foregroundStyle(form.selected == minutes ? mint : secondaryInk)
                                    .background(form.selected == minutes ? mint.opacity(0.13) : .clear, in: Capsule())
                                    .overlay(Capsule().strokeBorder(form.selected == minutes ? mint.opacity(0.38) : .white.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(minutes) minutes")
                            .accessibilityAddTraits(form.selected == minutes ? .isSelected : [])
                        }
                    }
                    .padding(.top, clock.phase.offersBreak ? 6 : 0)
                    Spacer(minLength: clock.phase.offersBreak ? 13 : 2)
                    Button { start(.focus, form.selected) } label: {
                        Label("Start focus", systemImage: "play.fill")
                    }.buttonStyle(MintButton())
                    if clock.phase.offersBreak {
                        HStack(spacing: 10) {
                            Text("Break").font(.system(size: 12)).foregroundStyle(secondaryInk)
                            BreakChoices(isSecondary: true) { start(.rest, $0) }
                        }
                        .padding(.top, 24)
                    }
                case let .running(session), let .paused(session, _):
                    Spacer()
                    SessionCountdown(session: session, pausedRemaining: clock.phase.pausedRemaining,
                                     hovered: $form.countdownHovered) {
                        clock.togglePause()
                    }
                    Text(clock.phase.pausedRemaining != nil
                         ? (session.kind == .focus ? "Focus paused" : "Break paused")
                         : (session.kind == .focus ? "Focus in progress" : "Taking a break"))
                        .font(.callout).foregroundStyle(secondaryInk)
                    Spacer()
                    HStack(spacing: 20) {
                        Button("End early", action: cancel)
                            .help("End this session and choose a new duration")
                        Divider().frame(height: 13)
                        Button(action: quit) {
                            Label("Quit app", systemImage: "power")
                        }
                        .help("End this session and quit Pomodoro Timer")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(secondaryInk)
                    .frame(height: 32)
                }
            }
        }
        .padding(18)
        .frame(width: panelSize.width, height: panelSize.height)
        .onChange(of: form.settings) { _, editing in
            form.countdownHovered = false
            settingsChanged(editing)
        }
        .foregroundStyle(Color(white: 0.95))
        .background(surface)
        .preferredColorScheme(.dark)
    }

    private var panelSize: CGSize {
        form.settings ? Self.settingsSize : Self.timerSize(for: clock.phase)
    }

    private var settingsBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 14) {
                GridRow {
                    Text("Default duration")
                    HStack(spacing: 7) {
                        TextField("25", text: $form.entry)
                            .textFieldStyle(.roundedBorder).multilineTextAlignment(.center).frame(width: 48)
                            .onSubmit(save).accessibilityLabel("Default duration in minutes")
                        Text("min").foregroundStyle(secondaryInk)
                    }
                }
                GridRow {
                    Text("Sound")
                    HStack(spacing: 6) {
                        Picker("Sound", selection: Binding(get: { form.sound }, set: { sound in
                            form.sound = sound
                            listen(sound)
                        })) {
                            ForEach(TimerSound.allCases, id: \.self) { Text($0.label).tag($0) }
                        }.pickerStyle(.menu).labelsHidden().frame(width: 121)
                        Button { listen(form.sound) } label: {
                            Image(systemName: "speaker.wave.2").frame(width: 24, height: 24)
                        }.buttonStyle(.plain).disabled(form.sound == .silent)
                            .accessibilityLabel("Replay sound").help("Replay sound")
                    }
                }
                GridRow {
                    Text("Show menu bar icon")
                    Toggle("Show menu bar icon", isOn: $form.showIcon)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.top, 19)
            Text(form.invalid ? "Enter a whole number from 1 to 180." :
                    (form.showIcon ? "Click the menu bar icon to choose a duration." : "Reopen Pomodoro Timer from Spotlight for controls."))
                .font(.system(size: 12)).foregroundStyle(form.invalid ? Color.orange : secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 13)
            Spacer(minLength: 10)
            Divider().padding(.bottom, 11)
            HStack {
                Button("Preview reminder") { preview(form.sound) }.buttonStyle(.plain)
                Spacer()
                Button("Save", action: save).buttonStyle(MintButton()).frame(width: 112)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save() {
        guard let minutes = Int(form.entry.trimmingCharacters(in: .whitespacesAndNewlines)),
              FocusClock.allowedMinutes.contains(minutes) else {
            form.invalid = true
            return
        }
        TimerSound.saved = form.sound
        clock.setDefault(minutes)
        form.selected = minutes
        form.settings = false
        setIconVisibility(form.showIcon)
    }

    private struct SessionCountdown: View {
        let session: Session
        let pausedRemaining: TimeInterval?
        @Binding var hovered: Bool
        let toggle: () -> Void

        var body: some View {
            let action = pausedRemaining == nil ? "Pause timer" : "Resume timer"
            Button(action: toggle) {
                Group {
                    if let pausedRemaining {
                        Text(durationText(Int(ceil(pausedRemaining))))
                    } else {
                        TimelineView(.periodic(from: .now, by: 1)) { tick in
                            Text(durationText(max(0, Int(ceil(session.end.timeIntervalSince(tick.date))))))
                        }
                    }
                }
                    .modifier(Digits())
                    .frame(minWidth: 176)
                    .opacity(hovered ? 0.40 : 1)
                    .overlay {
                        if hovered {
                            Image(systemName: pausedRemaining == nil ? "pause.fill" : "play.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(mint)
                                .frame(width: 41, height: 41)
                                .background(.black.opacity(0.64), in: Circle())
                                .overlay(Circle().strokeBorder(mint.opacity(0.42)))
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active: if !hovered { hovered = true }
                case .ended: if hovered { hovered = false }
                }
            }
            .accessibilityLabel(Text(action))
            .accessibilityValue(pausedRemaining.map { Text(durationText(Int(ceil($0)))) }
                                ?? Text(timerInterval: Date.distantPast...session.end, countsDown: true, showsHours: false))
            .help(action)
        }
    }

    private struct Digits: ViewModifier {
        var size: CGFloat = 61
        func body(content: Content) -> some View {
            content.font(.system(size: size, weight: .light, design: .rounded))
                .monospacedDigit().tracking(-2)
        }
    }
}

struct ReminderView: View {
    let session: Session
    let defaultMinutes: Int
    let isPreview: Bool
    let start: (IntervalKind, Int) -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            DialMark().frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(isPreview ? "Reminder preview" : (session.kind == .focus ? "Time for a break" : "Break complete"))
                    .font(.system(size: 16, weight: .semibold))
                Text(isPreview ? "Sample break options" :
                        "\(session.minutes) \(session.minutes == 1 ? "minute" : "minutes") of \(session.kind == .focus ? "focus" : "rest") complete.")
                    .font(.system(size: 12)).foregroundStyle(secondaryInk)
                if session.kind == .focus {
                    BreakChoices { start(.rest, $0) }
                } else {
                    Button("Start \(defaultMinutes) minutes") { start(.focus, defaultMinutes) }
                        .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(mint).padding(.top, 3)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                    .frame(width: 22, height: 22)
                    .background(.white.opacity(0.08), in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Dismiss reminder").help("Dismiss")
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(Color(white: 0.95))
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.16)))
        .preferredColorScheme(.dark)
    }
}

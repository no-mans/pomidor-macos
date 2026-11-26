import SwiftUI

struct CircularProgressView: View {

    let progress: Double
    let accentColor: Color
    let formattedTime: String
    let sessionLabel: String
    var isEditable: Bool = false
    var onCommitTime: (String) -> Bool = { _ in false }
    var onDraftChange: (String?) -> Void = { _ in }

    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var fieldFocused: Bool

    private var clampedProgress: CGFloat {
        CGFloat(min(max(progress, 0), 1.0))
    }

    private var progressAngle: Angle {
        .degrees(360 * Double(clampedProgress) - 90)
    }

    var body: some View {
        ZStack {
            // Track ring
            Circle()
                .stroke(
                    accentColor.opacity(PomidorTheme.progressRingTrackOpacity),
                    style: StrokeStyle(
                        lineWidth: PomidorTheme.progressRingLineWidth,
                        lineCap: .round
                    )
                )

            // Progress ring
            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    accentColor,
                    style: StrokeStyle(
                        lineWidth: PomidorTheme.progressRingLineWidth,
                        lineCap: .round
                    )
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: accentColor.opacity(0.35), radius: 8)
                .animation(PomidorTheme.ringAnimation, value: progress)

            // Leading edge dot
            if clampedProgress > 0.01 {
                Circle()
                    .fill(accentColor)
                    .frame(width: PomidorTheme.progressRingLineWidth + 2,
                           height: PomidorTheme.progressRingLineWidth + 2)
                    .shadow(color: accentColor.opacity(0.5), radius: 4)
                    .offset(y: -PomidorTheme.progressRingSize / 2)
                    .rotationEffect(progressAngle + .degrees(90))
                    .animation(PomidorTheme.ringAnimation, value: progress)
            }

            // Center content
            VStack(spacing: PomidorTheme.spacing4) {
                Text(sessionLabel)
                    .font(PomidorTheme.captionFont)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.5)

                if isEditing && isEditable {
                    TextField("mm:ss", text: $draft)
                        .textFieldStyle(.plain)
                        .font(PomidorTheme.timerFont)
                        .multilineTextAlignment(.center)
                        .monospacedDigit()
                        .frame(width: PomidorTheme.progressRingSize * 0.6)
                        .focused($fieldFocused)
                        .onSubmit { commit() }
                        .onExitCommand { isEditing = false; onDraftChange(nil) }
                        .onChange(of: draft) { _, new in onDraftChange(new) }
                        .onChange(of: fieldFocused) { _, focused in
                            if !focused { commit() }
                        }
                } else {
                    Text(formattedTime)
                        .font(PomidorTheme.timerFont)
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                        .monospacedDigit()
                        .contentShape(Rectangle())
                        .onTapGesture { if isEditable { beginEditing() } }
                        .onHover { inside in
                            if isEditable && inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                        }
                        .help(isEditable ? "Click to set the time for this round" : "")
                }
            }
        }
        .frame(
            width: PomidorTheme.progressRingSize,
            height: PomidorTheme.progressRingSize
        )
        .onChange(of: isEditable) { _, editable in
            if !editable { isEditing = false }
        }
    }

    private func beginEditing() {
        draft = formattedTime
        isEditing = true
        onDraftChange(nil)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { fieldFocused = true }
    }

    private func commit() {
        guard isEditing else { return }
        isEditing = false
        _ = onCommitTime(draft)
        onDraftChange(nil)
    }
}

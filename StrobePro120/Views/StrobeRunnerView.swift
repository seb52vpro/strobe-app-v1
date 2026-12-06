import SwiftUI
import UIKit

struct StrobeRunnerView: View {
    @Binding var configuration: StrobeConfiguration
    let hardwareMaxFPS: Int
    let onDismiss: () -> Void

    @State private var isRunning: Bool = true
    @State private var showHUD: Bool = true
    @State private var telemetry = StrobeTelemetry()
    @State private var originalBrightness: CGFloat?
    @State private var hideHUDTask: Task<Void, Never>?

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            StrobeMetalRepresentable(
                configuration: configuration,
                hardwareMaxFPS: hardwareMaxFPS,
                isRunning: isRunning,
                onTelemetry: { newTelemetry in
                    telemetry = newTelemetry
                }
            )
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                stopAndExit()
            }
            .onTapGesture(count: 1) {
                withAnimation(.easeOut(duration: 0.15)) {
                    showHUD.toggle()
                }
                if showHUD {
                    scheduleAutoHideHUD()
                }
            }

            if showHUD {
                VStack {
                    topTelemetryBar
                    Spacer()
                    bottomControlsBar
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 24)
                .transition(.opacity)
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if configuration.boostBrightnessToMax {
                let screen = ScreenHelper.activeScreen
                originalBrightness = screen.brightness
                screen.brightness = 1.0
            }
            scheduleAutoHideHUD()
        }
        .onDisappear {
            cleanupSession()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                isRunning = false
                restoreBrightness()
            }
        }
    }

    private var topTelemetryBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(configuration.preset.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(
                    String(
                        format: "Display: %.1f Hz  •  Strobe: %.1f Hz  •  Drops: %d",
                        telemetry.measuredRefreshHz,
                        telemetry.effectiveStrobeHz,
                        telemetry.droppedFrames
                    )
                )
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.85))
            }

            Spacer()

            Button {
                showHUD = false
            } label: {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .accessibilityLabel("Hide Overlay")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
    }

    private var bottomControlsBar: some View {
        VStack(spacing: 12) {
            // Quick live preset switcher
            HStack(spacing: 8) {
                quickPresetButton(.hz60, label: "60 Hz")
                quickPresetButton(.hz30Standard, label: "30 Hz 50%")
                quickPresetButton(.hz30ShortPulse, label: "30 Hz 25%")
                quickPresetButton(.custom, label: "Custom")
            }

            HStack(spacing: 12) {
                Button {
                    isRunning.toggle()
                    scheduleAutoHideHUD()
                } label: {
                    Label(isRunning ? "Pause" : "Resume", systemImage: isRunning ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)
                }

                Button {
                    stopAndExit()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.red, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)
                }
            }

            Text("Tap once to hide/show controls  •  Double-tap anywhere to stop")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(14)
        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
    }

    private func quickPresetButton(_ preset: StrobePreset, label: String) -> some View {
        let disabled = preset.requires120Hz && hardwareMaxFPS < 120
        let selected = configuration.preset == preset
        return Button {
            configuration.preset = preset
            scheduleAutoHideHUD()
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    selected ? Color.white : Color.white.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .foregroundStyle(selected ? .black : .white)
        }
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
    }

    private func scheduleAutoHideHUD() {
        hideHUDTask?.cancel()
        hideHUDTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled && isRunning {
                withAnimation(.easeOut(duration: 0.2)) {
                    showHUD = false
                }
            }
        }
    }

    private func stopAndExit() {
        cleanupSession()
        onDismiss()
    }

    private func cleanupSession() {
        hideHUDTask?.cancel()
        isRunning = false
        UIApplication.shared.isIdleTimerDisabled = false
        restoreBrightness()
    }

    private func restoreBrightness() {
        if let saved = originalBrightness {
            ScreenHelper.activeScreen.brightness = saved
            originalBrightness = nil
        }
    }
}

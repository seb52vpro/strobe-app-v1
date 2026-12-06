import SwiftUI

struct ContentView: View {
    @State private var configuration = StrobeConfiguration()
    @State private var isStrobeActive = false
    @State private var hardwareMaxFPS: Int = 120
    @State private var isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var showSafetyAlert = false
    @AppStorage("hasAcknowledgedStrobeSafety") private var hasAcknowledgedSafety = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    hardwareStatusBanner

                    if isLowPowerMode {
                        lowPowerWarningBanner
                    }

                    modeSelectionSection

                    frameTimelinePreviewCard

                    if configuration.preset == .custom {
                        customPatternControls
                    }

                    customizationSection

                    startStrobeButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Strobe 120")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .preferredColorScheme(.dark)
            .onAppear {
                refreshHardwareStatus()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                refreshHardwareStatus()
            }
            .fullScreenCover(isPresented: $isStrobeActive) {
                StrobeRunnerView(
                    configuration: $configuration,
                    hardwareMaxFPS: hardwareMaxFPS,
                    onDismiss: { isStrobeActive = false }
                )
            }
            .alert("Photosensitive Seizure Warning", isPresented: $showSafetyAlert) {
                Button("Cancel", role: .cancel) {}
                Button("I Understand — Start Strobe") {
                    hasAcknowledgedSafety = true
                    isStrobeActive = true
                }
            } message: {
                Text(
                    "This app generates high-contrast 30 Hz and 60 Hz full-screen strobe flashes at up to 120 FPS. " +
                    "Do not use if you or anyone nearby has photosensitive epilepsy or sensitivity to flashing lights. " +
                    "Double-tap anywhere on the screen to stop immediately."
                )
            }
        }
    }

    // MARK: - Sections

    private var hardwareStatusBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: hardwareMaxFPS >= 120 ? "bolt.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(hardwareMaxFPS >= 120 ? .green : .orange)

            VStack(alignment: .leading, spacing: 2) {
                Text(hardwareMaxFPS >= 120 ? "ProMotion 120 Hz Unlocked" : "60 Hz Display Detected")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)

                Text(
                    hardwareMaxFPS >= 120
                    ? "Hardware maximum: \(hardwareMaxFPS) FPS • Direct Metal CAMetalDisplayLink active"
                    : "120 Hz-only modes require ProMotion (and Limit Frame Rate OFF)"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(14)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(hardwareMaxFPS >= 120 ? Color.green.opacity(0.35) : Color.orange.opacity(0.4), lineWidth: 1)
        )
    }

    private var lowPowerWarningBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "battery.25percent")
                .font(.title3)
                .foregroundStyle(.yellow)
            Text("Low Power Mode is ON. iOS caps ProMotion screens to 60 Hz until Low Power Mode is turned off.")
                .font(.caption)
                .foregroundStyle(.yellow)
            Spacer()
        }
        .padding(12)
        .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.yellow.opacity(0.35), lineWidth: 1)
        )
    }

    private var modeSelectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("STROBE MODE")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            ForEach(StrobePreset.allCases) { preset in
                let isSelected = configuration.preset == preset
                let isLocked = preset.requires120Hz && hardwareMaxFPS < 120

                Button {
                    configuration.preset = preset
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? .white : .secondary)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(preset.title)
                                    .font(.headline)
                                    .foregroundStyle(.white)

                                Text(preset.badgeText)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(
                                        preset.requires120Hz ? Color.cyan.opacity(0.22) : Color.white.opacity(0.14),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(preset.requires120Hz ? .cyan : .white.opacity(0.85))
                            }

                            Text(preset.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }

                        Spacer()
                    }
                    .padding(14)
                    .background(
                        isSelected ? Color(white: 0.17) : Color(white: 0.09),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isSelected ? Color.white.opacity(0.75) : Color.white.opacity(0.1), lineWidth: isSelected ? 1.5 : 1)
                    )
                }
                .disabled(isLocked)
                .opacity(isLocked ? 0.45 : 1.0)
            }
        }
    }

    private var frameTimelinePreviewCard: some View {
        let pattern = configuration.framePattern(hardwareMaxFPS: hardwareMaxFPS)
        let refresh = configuration.effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS)
        let freq = configuration.strobeFrequencyHz(hardwareMaxFPS: hardwareMaxFPS)
        let duty = configuration.dutyCyclePercent(hardwareMaxFPS: hardwareMaxFPS)
        let pulseMs = configuration.pulseDurationMs(hardwareMaxFPS: hardwareMaxFPS)
        let shutter = configuration.shutterDenominator(hardwareMaxFPS: hardwareMaxFPS)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("FRAME CADENCE")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(refresh) Hz Display Clock")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.cyan)
            }

            // Visual per-frame strip showing exact ON (white) vs OFF (black) frames
            HStack(spacing: 4) {
                ForEach(0..<min(pattern.count, 16), id: \.self) { idx in
                    let isOn = pattern[idx]
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isOn ? configuration.colorPreset.swiftUIColor.opacity(configuration.intensity) : Color.black)
                        .frame(height: 28)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(Color.white.opacity(0.28), lineWidth: 1)
                        )
                        .overlay(
                            Text(isOn ? "W" : "B")
                                .font(.caption2.bold())
                                .foregroundStyle(isOn ? .black : .white.opacity(0.5))
                        )
                }
            }

            HStack(spacing: 0) {
                metricColumn(title: "Strobe Rate", value: String(format: "%.1f Hz", freq))
                metricColumn(title: "Duty Cycle", value: String(format: "%.0f%%", duty))
                metricColumn(title: "Flash Pulse", value: String(format: "%.2f ms", pulseMs))
                metricColumn(title: "Shutter Eq.", value: "1/\(shutter)s")
            }
        }
        .padding(14)
        .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private func metricColumn(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var customPatternControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("CUSTOM FRAME TIMING")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            if hardwareMaxFPS >= 120 {
                Picker("Display Clock", selection: $configuration.customBaseRefreshRate) {
                    Text("120 Hz (8.33 ms/frame)").tag(120)
                    Text("60 Hz (16.67 ms/frame)").tag(60)
                }
                .pickerStyle(.segmented)
            }

            Stepper(value: $configuration.customWhiteFrames, in: 1...12) {
                HStack {
                    Text("White (ON) Frames")
                    Spacer()
                    Text("\(configuration.customWhiteFrames)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.white)
                }
            }

            Stepper(value: $configuration.customBlackFrames, in: 1...24) {
                HStack {
                    Text("Black (OFF) Frames")
                    Spacer()
                    Text("\(configuration.customBlackFrames)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(14)
        .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private var customizationSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("CUSTOMIZATION")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            // Flash intensity slider
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Flash Intensity")
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int((configuration.intensity * 100).rounded()))%")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                }
                Slider(value: $configuration.intensity, in: 0.1...1.0, step: 0.05)
                    .tint(.white)
            }

            // Flash color picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Flash Color")
                    .font(.subheadline)
                HStack(spacing: 8) {
                    ForEach(FlashColorPreset.allCases) { colorPreset in
                        let selected = configuration.colorPreset == colorPreset
                        Button {
                            configuration.colorPreset = colorPreset
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(colorPreset.swiftUIColor)
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .stroke(selected ? Color.cyan : Color.white.opacity(0.25), lineWidth: selected ? 2.5 : 1)
                                    )
                                Text(colorPreset.rawValue)
                                    .font(.caption2)
                                    .foregroundStyle(selected ? .white : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                selected ? Color.white.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                }
            }

            Divider().background(Color.white.opacity(0.12))

            Toggle("Auto-Boost Screen Brightness to 100%", isOn: $configuration.boostBrightnessToMax)
                .font(.subheadline)
                .tint(.cyan)

            if configuration.preset == .hz30Standard && hardwareMaxFPS >= 120 {
                Toggle("Drive 30 Hz Standard at 120 Hz (2W / 2B)", isOn: $configuration.prefer120HzFor30Standard)
                    .font(.subheadline)
                    .tint(.cyan)
            }

            Toggle("Invert Phase (Start on Black Frame)", isOn: $configuration.invertPolarity)
                .font(.subheadline)
                .tint(.cyan)
        }
        .padding(14)
        .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private var startStrobeButton: some View {
        Button {
            if hasAcknowledgedSafety {
                isStrobeActive = true
            } else {
                showSafetyAlert = true
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill")
                    .font(.title3.weight(.bold))
                Text("Start Stroboscope")
                    .font(.headline.weight(.bold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .foregroundStyle(.black)
        }
        .padding(.top, 4)
    }

    private func refreshHardwareStatus() {
        hardwareMaxFPS = ScreenHelper.hardwareMaxFPS
        isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        if hardwareMaxFPS < 120 && configuration.preset.requires120Hz {
            configuration.preset = .hz30Standard
        }
    }
}

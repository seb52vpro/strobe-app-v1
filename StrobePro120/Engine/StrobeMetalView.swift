import Foundation
import Metal
import QuartzCore
import SwiftUI
import UIKit

struct StrobeTelemetry: Equatable {
    var measuredRefreshHz: Double = 0
    var effectiveStrobeHz: Double = 0
    var droppedFrames: Int = 0
    var totalFramesRendered: UInt64 = 0
    var targetRefreshHz: Int = 120
}

final class StrobeMetalUIView: UIView, CAMetalDisplayLinkDelegate {
    override class var layerClass: AnyClass {
        CAMetalLayer.self
    }

    private var metalLayer: CAMetalLayer {
        layer as! CAMetalLayer
    }

    private var device: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var displayLink: CAMetalDisplayLink?

    private var isRunning: Bool = false
    private var frameIndex: UInt64 = 0
    private var framePattern: [Bool] = [true, false]
    private var targetRefreshRate: Int = 120
    private var flashClearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)
    private let blackClearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)

    // Telemetry tracking
    private var lastPresentationTimestamp: CFTimeInterval = 0
    private var smoothedDelta: CFTimeInterval = 1.0 / 120.0
    private var droppedFrameCount: Int = 0
    private var lastTelemetryReportTime: CFTimeInterval = 0
    private var onTelemetryUpdate: ((StrobeTelemetry) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        stopDisplayLink()
    }

    private func commonInit() {
        backgroundColor = .black
        isOpaque = true

        guard let mtlDevice = MTLCreateSystemDefaultDevice(),
              let queue = mtlDevice.makeCommandQueue() else {
            return
        }

        device = mtlDevice
        commandQueue = queue

        metalLayer.device = mtlDevice
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount = 3
        metalLayer.presentsWithTransaction = false
        metalLayer.isOpaque = true
        // Flat solid-color frames need no Retina supersampling; 1x scale minimizes GPU bandwidth
        // and guarantees <0.1ms GPU frame times for zero-drop 120Hz ProMotion lock.
        metalLayer.contentsScale = 1.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = max(1, bounds.width)
        let height = max(1, bounds.height)
        metalLayer.drawableSize = CGSize(width: width, height: height)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopDisplayLink()
        } else if isRunning {
            startDisplayLink()
        }
    }

    func configure(
        configuration: StrobeConfiguration,
        hardwareMaxFPS: Int,
        running: Bool,
        onTelemetry: @escaping (StrobeTelemetry) -> Void
    ) {
        self.onTelemetryUpdate = onTelemetry
        let newTargetRate = configuration.effectiveRefreshRate(hardwareMaxFPS: hardwareMaxFPS)
        let newPattern = configuration.framePattern(hardwareMaxFPS: hardwareMaxFPS)
        self.flashClearColor = configuration.colorPreset.clearColor(intensity: configuration.intensity)

        let rateChanged = newTargetRate != self.targetRefreshRate
        let patternChanged = newPattern != self.framePattern

        self.targetRefreshRate = newTargetRate
        self.framePattern = newPattern.isEmpty ? [true, false] : newPattern

        if patternChanged {
            self.frameIndex = 0
        }

        if running {
            if !isRunning {
                isRunning = true
                frameIndex = 0
                droppedFrameCount = 0
                lastPresentationTimestamp = 0
                smoothedDelta = 1.0 / Double(newTargetRate)
                startDisplayLink()
            } else if rateChanged {
                applyFrameRateRange()
            }
        } else {
            if isRunning {
                isRunning = false
                stopDisplayLink()
                renderSolidBlackOnce()
            }
        }
    }

    private func startDisplayLink() {
        guard window != nil else { return }
        stopDisplayLink()

        let link = CAMetalDisplayLink(metalLayer: metalLayer)
        link.delegate = self
        // Lowest latency pacing for tight frame-by-frame strobe synchronization
        link.preferredFrameLatency = 1
        let rate = Float(targetRefreshRate)
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: rate,
            maximum: rate,
            preferred: rate
        )
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    private func applyFrameRateRange() {
        guard let link = displayLink else { return }
        let rate = Float(targetRefreshRate)
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: rate,
            maximum: rate,
            preferred: rate
        )
    }

    private func stopDisplayLink() {
        displayLink?.isPaused = true
        displayLink?.invalidate()
        displayLink = nil
    }

    private func renderSolidBlackOnce() {
        guard let commandQueue = commandQueue,
              let drawable = metalLayer.nextDrawable() else { return }
        encodeSolidColor(blackClearColor, to: drawable, commandQueue: commandQueue)
    }

    private func encodeSolidColor(
        _ color: MTLClearColor,
        to drawable: CAMetalDrawable,
        commandQueue: MTLCommandQueue
    ) {
        let passDescriptor = MTLRenderPassDescriptor()
        passDescriptor.colorAttachments[0].texture = drawable.texture
        passDescriptor.colorAttachments[0].loadAction = .clear
        passDescriptor.colorAttachments[0].storeAction = .store
        passDescriptor.colorAttachments[0].clearColor = color

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else {
            return
        }
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - CAMetalDisplayLinkDelegate

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard isRunning, let commandQueue = commandQueue else { return }

        let patternCount = UInt64(framePattern.count)
        let isFlashFrame = framePattern[Int(frameIndex % patternCount)]
        frameIndex &+= 1

        let color = isFlashFrame ? flashClearColor : blackClearColor
        let drawable = update.drawable

        // Measure actual display cadence via presentation timestamps
        let targetPresent = update.targetPresentationTimestamp
        if lastPresentationTimestamp > 0 {
            let delta = targetPresent - lastPresentationTimestamp
            if delta > 0.001 && delta < 0.25 {
                let expected = 1.0 / Double(targetRefreshRate)
                if delta > expected * 1.45 {
                    let missed = max(1, Int((delta / expected).rounded()) - 1)
                    droppedFrameCount += missed
                }
                smoothedDelta = (smoothedDelta * 0.9) + (delta * 0.1)
            }
        }
        lastPresentationTimestamp = targetPresent

        encodeSolidColor(color, to: drawable, commandQueue: commandQueue)

        // Throttle SwiftUI telemetry updates to ~4 Hz so UI overlays never disturb 120 Hz pacing
        let now = CACurrentMediaTime()
        if now - lastTelemetryReportTime >= 0.25 {
            lastTelemetryReportTime = now
            let measuredHz = smoothedDelta > 0 ? (1.0 / smoothedDelta) : Double(targetRefreshRate)
            let cycleLen = Double(max(1, framePattern.count))
            let telemetry = StrobeTelemetry(
                measuredRefreshHz: measuredHz,
                effectiveStrobeHz: measuredHz / cycleLen,
                droppedFrames: droppedFrameCount,
                totalFramesRendered: frameIndex,
                targetRefreshHz: targetRefreshRate
            )
            onTelemetryUpdate?(telemetry)
        }
    }
}

struct StrobeMetalRepresentable: UIViewRepresentable {
    let configuration: StrobeConfiguration
    let hardwareMaxFPS: Int
    let isRunning: Bool
    let onTelemetry: (StrobeTelemetry) -> Void

    func makeUIView(context: Context) -> StrobeMetalUIView {
        let view = StrobeMetalUIView()
        view.configure(
            configuration: configuration,
            hardwareMaxFPS: hardwareMaxFPS,
            running: isRunning,
            onTelemetry: onTelemetry
        )
        return view
    }

    func updateUIView(_ uiView: StrobeMetalUIView, context: Context) {
        uiView.configure(
            configuration: configuration,
            hardwareMaxFPS: hardwareMaxFPS,
            running: isRunning,
            onTelemetry: onTelemetry
        )
    }
}

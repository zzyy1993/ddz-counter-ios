import ReplayKit
import CoreMedia
import CoreVideo
import QuartzCore
import OSLog

/// 第一阶段：只验证“屏幕广播 -> 电脑端本地服务”的链路。
/// 它每秒把帧数、画面宽高和方向发给电脑；下一阶段会在这里接 Vision OCR。
final class SampleHandler: RPBroadcastSampleHandler {
    private let logger = Logger(subsystem: "com.zzyy1993.ddzcounter.broadcast", category: "broadcast")
    private let link = BroadcastServerLink()
    private let gate = NSLock()
    private var active = false
    private var frames = 0
    private var lastHeartbeat: CFTimeInterval = 0

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        gate.lock()
        active = true
        frames = 0
        lastHeartbeat = 0
        gate.unlock()
        link.send([
            "state": "started",
            "frames": 0,
            "version": SharedConfig.apiVersion
        ])
        logger.notice("broadcast started")
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let now = CACurrentMediaTime()
        gate.lock()
        guard active else { gate.unlock(); return }
        frames += 1
        let shouldSend = now - lastHeartbeat >= 1.0
        if shouldSend { lastHeartbeat = now }
        let frameNumber = frames
        gate.unlock()
        guard shouldSend else { return }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let rawOrientation = (CMGetAttachment(
            sampleBuffer,
            key: RPVideoSampleOrientationKey as CFString,
            attachmentModeOut: nil
        ) as? NSNumber)?.intValue ?? 1

        link.send([
            "state": "running",
            "frames": frameNumber,
            "width": width,
            "height": height,
            "orientation": rawOrientation,
            "version": SharedConfig.apiVersion
        ])
    }

    override func broadcastPaused() {
        link.send(["state": "paused", "frames": currentFrames()])
    }

    override func broadcastResumed() {
        link.send(["state": "running", "frames": currentFrames()])
    }

    override func broadcastFinished() {
        gate.lock()
        active = false
        let total = frames
        gate.unlock()
        link.send(["state": "finished", "frames": total])
        logger.notice("broadcast finished; frames=\(total, privacy: .public)")
    }

    private func currentFrames() -> Int {
        gate.lock()
        defer { gate.unlock() }
        return frames
    }
}

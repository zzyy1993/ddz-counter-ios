import ReplayKit
import CoreMedia
import CoreVideo
import QuartzCore
import ImageIO
import OSLog

/// 接收系统“屏幕广播”的视频帧，做本地 Vision OCR，并把文字/位置/心跳发给电脑端。
/// 它不会保存图片、上传图片或控制游戏；只做只读的牌面识别。
final class SampleHandler: RPBroadcastSampleHandler {
    private let logger = Logger(subsystem: "com.zzyy1993.ddzcounter.broadcast", category: "broadcast")
    private let link = BroadcastServerLink()
    private let gate = NSLock()
    private let workQueue = DispatchQueue(label: "com.zzyy1993.ddz.broadcast-ocr", qos: .utility)
    private var active = false
    private var frames = 0
    private var lastHeartbeat: CFTimeInterval = 0
    private var busy = false
    private var ocr: ScreenOCR?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        gate.lock()
        active = true
        frames = 0
        lastHeartbeat = 0
        busy = false
        gate.unlock()

        ocr = try? ScreenOCR()
        if ocr == nil {
            logger.error("ScreenOCR init failed")
        }
        link.send([
            "state": "started",
            "frames": 0,
            "version": SharedConfig.apiVersion,
            "ocrReady": ocr != nil
        ])
        logger.notice("broadcast started; ocr=\(self.ocr != nil, privacy: .public)")
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let now = CACurrentMediaTime()
        gate.lock()
        guard active else { gate.unlock(); return }
        frames += 1
        let shouldSend = !busy && now - lastHeartbeat >= 1.0
        if shouldSend {
            lastHeartbeat = now
            busy = true
        }
        let frameNumber = frames
        gate.unlock()
        guard shouldSend else { return }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            gate.lock()
            busy = false
            gate.unlock()
            return
        }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let rawOrientation = (CMGetAttachment(
            sampleBuffer,
            key: RPVideoSampleOrientationKey as CFString,
            attachmentModeOut: nil
        ) as? NSNumber)?.uint32Value ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: rawOrientation) ?? .up
        let currentOCR = ocr
        let link = self.link
        let gate = self.gate

        // 只保留一个正在处理的帧。Vision 较慢时自动跳帧，不积压内存。
        workQueue.async { [weak self] in
            var payload: [String: Any] = [
                "state": "running",
                "frames": frameNumber,
                "width": width,
                "height": height,
                "orientation": rawOrientation,
                "version": SharedConfig.apiVersion
            ]
            if let currentOCR {
                payload["ocr"] = currentOCR.recognize(pixelBuffer: pixelBuffer, orientation: orientation)
            }
            link.send(payload)
            gate.lock()
            self?.busy = false
            gate.unlock()
        }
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

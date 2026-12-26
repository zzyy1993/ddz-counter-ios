import AVKit
import Combine
import UIKit
import CoreMedia

final class SampleBufferView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}

/// 使用系统画中画显示电脑端返回的记牌与 AI 建议。
/// 画面完全由 FrameRenderer 在本地合成，不往 PiP 里放录屏内容。
final class PiPController: NSObject, ObservableObject,
    AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {

    @Published private(set) var possible = false
    @Published private(set) var active = false
    @Published private(set) var status = "正在准备画中画…"

    private var layer: AVSampleBufferDisplayLayer?
    private var controller: AVPictureInPictureController?
    private var observation: NSKeyValueObservation?
    private var timer: Timer?
    private var tick = 0
    private var paused = false
    private var currentSnapshot: SnapshotDTO?
    private var linkText = "正在寻找电脑 AI 服务…"

    func update(snapshot: SnapshotDTO?, linkText: String) {
        self.currentSnapshot = snapshot
        self.linkText = linkText
    }

    func attach(to view: SampleBufferView) {
        guard controller == nil else { return }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            status = "此设备不支持画中画"
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
        } catch {
            status = "音频会话失败：\(error.localizedDescription)"
            return
        }

        let display = view.displayLayer
        display.videoGravity = .resizeAspect
        var timebase: CMTimebase?
        let result = CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault,
                                                     sourceClock: CMClockGetHostTimeClock(),
                                                     timebaseOut: &timebase)
        guard result == noErr, let timebase else {
            status = "无法创建视频时钟（\(result)）"
            return
        }
        CMTimebaseSetTime(timebase, time: .zero)
        CMTimebaseSetRate(timebase, rate: 1)
        display.controlTimebase = timebase
        layer = display

        let pip = AVPictureInPictureController(contentSource: .init(
            sampleBufferDisplayLayer: display, playbackDelegate: self))
        pip.delegate = self
        pip.requiresLinearPlayback = true
        pip.canStartPictureInPictureAutomaticallyFromInline = false
        controller = pip

        observation = pip.observe(\.isPictureInPicturePossible, options: [.initial, .new]) {
            [weak self] pip, _ in
            let ready = pip.isPictureInPicturePossible
            DispatchQueue.main.async {
                guard let self else { return }
                self.possible = ready
                if !self.active {
                    self.status = ready ? "画中画已就绪" : "正在等待画中画就绪…"
                }
            }
        }

        render()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.render() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func render() {
        guard !paused, let layer, let timebase = layer.controlTimebase else { return }
        if layer.status == .failed { layer.flush() }
        guard layer.isReadyForMoreMediaData else { return }
        do {
            let frame = try FrameRenderer.makeFrame(at: CMTimebaseGetTime(timebase),
                                                    tick: tick,
                                                    snapshot: currentSnapshot,
                                                    linkText: linkText)
            layer.enqueue(frame)
            tick += 1
        } catch {
            status = "渲染失败：\(error)"
        }
    }

    func start() {
        guard possible else {
            status = "画中画还没准备好，请稍等一下"
            return
        }
        status = "正在开启画中画…"
        controller?.startPictureInPicture()
    }

    func stop() {
        controller?.stopPictureInPicture()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        active = true
        status = "画中画已开启"
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        active = false
        status = possible ? "画中画已关闭" : "画中画已关闭"
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   failedToStartPictureInPictureWithError error: Error) {
        active = false
        status = "画中画失败：\(error.localizedDescription)"
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        paused = !playing
        if let timebase = layer?.controlTimebase {
            CMTimebaseSetRate(timebase, rate: playing ? 1 : 0)
        }
        controller.invalidatePlaybackState()
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        paused
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   didTransitionToRenderSize newRenderSize: CMVideoDimensions) {
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   skipByInterval skipInterval: CMTime,
                                   completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    deinit { timer?.invalidate() }
}

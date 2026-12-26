import SwiftUI
import ReplayKit

/// iOS 官方的“直播屏幕”选择器。它只能由用户点击，不能由 App 代码偷偷开始广播。
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 72, height: 72))
        picker.preferredExtension = SharedConfig.broadcastExtensionBundleID
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = SharedConfig.broadcastExtensionBundleID
    }
}

/// 挂载系统 AVSampleBufferDisplayLayer；PiPController 会把合成好的建议画面送进来。
struct PiPView: UIViewRepresentable {
    let pip: PiPController

    func makeUIView(context: Context) -> SampleBufferView {
        let view = SampleBufferView()
        DispatchQueue.main.async {
            pip.attach(to: view)
        }
        return view
    }

    func updateUIView(_ uiView: SampleBufferView, context: Context) {
    }
}

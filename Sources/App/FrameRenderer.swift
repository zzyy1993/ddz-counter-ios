import UIKit
import AVFoundation
import CoreMedia

/// 把电脑端返回的快照画成 960x540 的视频帧，交给画中画显示。
/// 只表示建议与记牌结果，不包含任何截屏画面，也不做自动点击。
enum FrameRenderer {
    enum Failure: Error { case pixelBuffer, context, format, sampleBuffer }

    static let width = 960
    static let height = 540
    static let ranks = ["王", "2", "A", "K", "Q", "J", "10", "9", "8", "7", "6", "5", "4", "3"]

    static let bg = UIColor(red: 0.055, green: 0.082, blue: 0.112, alpha: 1)
    static let panel = UIColor(red: 0.095, green: 0.135, blue: 0.175, alpha: 1)
    static let white = UIColor(red: 0.93, green: 0.95, blue: 0.96, alpha: 1)
    static let muted = UIColor(red: 0.62, green: 0.69, blue: 0.74, alpha: 1)
    static let orange = UIColor(red: 0.84, green: 0.57, blue: 0.40, alpha: 1)
    static let mint = UIColor(red: 0.49, green: 0.83, blue: 0.77, alpha: 1)
    static let teal = UIColor(red: 0.035, green: 0.42, blue: 0.39, alpha: 1)
    static let divider = UIColor(white: 1, alpha: 0.13)

    static func makeFrame(at time: CMTime, tick: Int, snapshot: SnapshotDTO?, linkText: String) throws -> CMSampleBuffer {
        var optionalBuffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:]
        ]
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                  kCVPixelFormatType_32BGRA, attributes as CFDictionary,
                                  &optionalBuffer) == kCVReturnSuccess,
              let buffer = optionalBuffer else { throw Failure.pixelBuffer }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                      width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue |
                                        CGImageAlphaInfo.premultipliedFirst.rawValue)
        else { throw Failure.context }

        context.setFillColor(bg.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }

        let broadcast = snapshot?.broadcast
        let connected = broadcast?.connected == true
        drawText("地主参谋 · 不洗牌", x: 22, y: 13, w: 430, h: 36,
                 size: 27, weight: .heavy, color: white)
        let status = connected
            ? "● 广播中 · \(broadcast?.frames ?? 0) 帧"
            : "○ 等待屏幕广播"
        drawText(status, x: 600, y: 17, w: 338, h: 30, size: 18, weight: .semibold,
                 color: connected ? mint : orange, align: .right)
        line(y: 49, x1: 20, x2: 940)

        if let game = snapshot?.game, game.active != false {
            drawGame(game, tick: tick)
        } else {
            drawWaiting(snapshot: snapshot, linkText: linkText)
        }

        // Small pulsing dot; also makes it obvious the PiP video is live.
        if tick % 2 == 0 {
            drawText("●", x: 20, y: 503, w: 20, h: 22, size: 14, weight: .bold, color: mint)
        }

        var format: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                           imageBuffer: buffer,
                                                           formatDescriptionOut: &format) == noErr,
              let format else { throw Failure.format }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 4),
                                        presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                       imageBuffer: buffer,
                                                       formatDescription: format,
                                                       sampleTiming: &timing,
                                                       sampleBufferOut: &sample) == noErr,
              let sample else { throw Failure.sampleBuffer }
        return sample
    }

    // MARK: - Waiting screen

    private static func drawWaiting(snapshot: SnapshotDTO?, linkText: String) {
        drawText("等待牌局数据", x: 0, y: 130, w: CGFloat(width), h: 62,
                 size: 42, weight: .heavy, color: white, align: .center)
        drawText("不洗牌专家 · 只给建议 · 自己出牌", x: 0, y: 202, w: CGFloat(width), h: 34,
                 size: 21, weight: .medium, color: muted, align: .center)

        let b = snapshot?.broadcast
        let broadcastLine: String
        if b?.connected == true {
            broadcastLine = "屏幕广播已连接 · \(b?.width ?? 0)×\(b?.height ?? 0) · \(b?.frames ?? 0) 帧"
        } else if b?.status == "started" {
            broadcastLine = "屏幕广播已启动，等待画面…"
        } else {
            broadcastLine = "屏幕广播未连接"
        }
        drawText(linkText, x: 0, y: 270, w: CGFloat(width), h: 30,
                 size: 21, weight: .medium, color: broadcastLine.contains("已连接") ? mint : muted, align: .center)
        drawText(broadcastLine, x: 0, y: 305, w: CGFloat(width), h: 30,
                 size: 20, weight: .regular, color: muted, align: .center)

        line(y: 348, x1: 170, x2: 790)
        drawText("① 本页开启画中画    ② 点屏幕广播图标    ③ 回到斗地主", x: 0, y: 367,
                 w: CGFloat(width), h: 34, size: 19, weight: .medium, color: white, align: .center)
        drawText("广播选择「地主参谋·屏幕广播」", x: 0, y: 402, w: CGFloat(width), h: 30,
                 size: 18, weight: .regular, color: muted, align: .center)
        drawText("当前是链路测试版：电脑端先运行 server/ddz_server.py --demo",
                 x: 0, y: 456, w: CGFloat(width), h: 26, size: 15, weight: .regular, color: muted, align: .center)
    }

    // MARK: - Game screen

    private static func drawGame(_ game: GameDTO, tick: Int) {
        var byRank: [String: RowDTO] = [:]
        for row in game.rows ?? [] { byRank[row.rank] = row }

        let col = (CGFloat(width) - 40) / 14
        for (index, rank) in ranks.enumerated() {
            let row = byRank[rank]
            let left = row?.left ?? 0
            let hot = row?.hot ?? false
            let cx = 20 + col * CGFloat(index)
            drawText(rank, x: cx - 3, y: 50, w: col + 6, h: 36,
                     size: rank == "10" ? 24 : 27, weight: .bold,
                     color: hot ? orange : white, align: .center)
            if left > 0 {
                drawText(String(left), x: cx - 3, y: 86, w: col + 6, h: 34,
                         size: 26, weight: .regular,
                         color: hot ? orange : white, align: .center)
            }
        }
        line(y: 124, x1: 20, x2: 940)

        drawHistory("上", game.up, y: 133)
        drawHistory("下", game.down, y: 178)
        line(y: 221, x1: 20, x2: 940)

        drawText("AI 出牌建议", x: 22, y: 230, w: 220, h: 32,
                 size: 24, weight: .heavy, color: white)
        if let landlord = game.landlordWin, let peasant = game.peasantWin {
            drawText("地主胜率 \(Int((landlord * 100).rounded()))%  ·  农民胜率 \(Int((peasant * 100).rounded()))%",
                     x: 400, y: 232, w: 538, h: 30, size: 18, weight: .medium, color: muted, align: .right)
        }

        let suggestions = Array((game.suggestions ?? []).prefix(3))
        if suggestions.isEmpty {
            drawText(game.message ?? "等待下一步的出牌建议…", x: 22, y: 285,
                     w: 916, h: 52, size: 26, weight: .medium, color: muted, align: .center)
        } else {
            for (index, suggestion) in suggestions.enumerated() {
                drawSuggestion(suggestion, index: index, y: 269 + CGFloat(index) * 69)
            }
        }

        let footer: String
        if game.mode == "demo" {
            footer = "演示数据 · 用于验证画中画布局"
        } else if let message = game.message, !message.isEmpty {
            footer = message
        } else {
            footer = "只给建议 · 自己手动出牌 · 不会自动点击"
        }
        drawText(footer, x: 42, y: 500, w: 896, h: 28, size: 16, weight: .medium, color: muted)
    }

    private static func drawHistory(_ title: String, _ history: HistoryDTO?, y: CGFloat) {
        fillRounded(CGRect(x: 20, y: y, width: 40, height: 38), radius: 5, color: teal)
        drawText(title, x: 20, y: y + 5, w: 40, h: 28, size: 21, weight: .medium,
                 color: UIColor(red: 0.75, green: 0.91, blue: 0.88, alpha: 1), align: .center)
        drawText(String(history?.total ?? 0), x: 62, y: y + 5, w: 48, h: 28,
                 size: 22, weight: .semibold, color: orange, align: .center)
        let text = (history?.groups ?? []).joined(separator: "  |  ")
        drawText(text.isEmpty ? "—" : text, x: 116, y: y + 4, w: 824, h: 30,
                 size: 22, weight: .bold, color: text.isEmpty ? muted : white)
    }

    private static func drawSuggestion(_ suggestion: SuggestionDTO, index: Int, y: CGFloat) {
        let box = CGRect(x: 20, y: y, width: 920, height: 58)
        fillRounded(box, radius: 10, color: index == 0 ? panel : bg)
        if index == 0 {
            fillRounded(CGRect(x: 20, y: y, width: 5, height: 58), radius: 2.5, color: orange)
        }
        drawText(String(index + 1), x: 30, y: y + 12, w: 36, h: 34,
                 size: 25, weight: .heavy, color: orange)
        drawText(suggestion.label, x: 72, y: y + 6, w: 250, h: 44,
                 size: 34, weight: .heavy, color: white)

        if let rate = suggestion.winRate {
            drawText("胜率 \(Int((rate * 100).rounded()))%", x: 330, y: y + 14, w: 150, h: 30,
                     size: 21, weight: .semibold, color: mint)
        }
        if let note = suggestion.note, !note.isEmpty {
            drawText(note, x: 498, y: y + 15, w: 424, h: 28,
                     size: 18, weight: .medium, color: muted, align: .right)
        }
    }

    // MARK: - Drawing helpers

    private static func drawText(_ text: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                                 size: CGFloat, weight: UIFont.Weight, color: UIColor,
                                 align: NSTextAlignment = .left,
                                 lineBreak: NSLineBreakMode = .byTruncatingTail) {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        style.lineBreakMode = lineBreak
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        (text as NSString).draw(in: CGRect(x: x, y: y, width: w, height: h),
                                withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    private static func fillRounded(_ rect: CGRect, radius: CGFloat, color: UIColor) {
        color.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
    }

    private static func line(y: CGFloat, x1: CGFloat, x2: CGFloat) {
        divider.setFill()
        UIBezierPath(rect: CGRect(x: x1, y: y, width: x2 - x1, height: 1)).fill()
    }
}

import Foundation
import Vision
import CoreImage
import CoreVideo
import CoreGraphics
import ImageIO

/// 对屏幕广播的视频帧做 Vision OCR，按游戏画面区域返回文字与位置。
///
/// 当前只把识别结果发给电脑，电脑端会先保存下来用于校准；
/// 真正的不洗牌牌局状态解析和 AI 决策在后续步骤接入。
final class ScreenOCR {
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let request: VNRecognizeTextRequest

    // 坐标都是“已经转为横屏正向”的整屏归一化坐标，原点在左上角。
    // 数值对照 2736x1260 的同类欢乐斗地主画面测量。
    private let regions: [(name: String, rect: CGRect)] = [
        ("hand", CGRect(x: 0.155, y: 0.600, width: 0.700, height: 0.170)),
        ("upPlay", CGRect(x: 0.135, y: 0.185, width: 0.325, height: 0.310)),
        ("downPlay", CGRect(x: 0.665, y: 0.170, width: 0.245, height: 0.330)),
        ("selfPlay", CGRect(x: 0.350, y: 0.350, width: 0.330, height: 0.260)),
        ("bottom", CGRect(x: 0.420, y: 0.010, width: 0.160, height: 0.120)),
        ("leftAvatar", CGRect(x: 0.020, y: 0.200, width: 0.160, height: 0.240)),
        ("rightAvatar", CGRect(x: 0.820, y: 0.200, width: 0.160, height: 0.240))
    ]

    init() throws {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.006
        request.preferBackgroundProcessing = true
        request.customWords = ["JOKER", "10", "地主", "不出", "提示", "出牌"]
        self.request = request
    }

    /// 返回可直接 JSON 序列化的观察结果。
    func recognize(pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> [String: Any] {
        let source = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        let extent = source.extent
        guard extent.width > 1, extent.height > 1 else { return [:] }

        var regionOutput: [String: [[String: Any]]] = [:]
        for item in regions {
            let nr = item.rect
            let cropRect = CGRect(
                x: extent.minX + nr.minX * extent.width,
                y: extent.minY + (1.0 - nr.maxY) * extent.height,
                width: nr.width * extent.width,
                height: nr.height * extent.height
            ).integral.intersection(extent)
            if cropRect.width < 2 || cropRect.height < 2 {
                regionOutput[item.name] = []
                continue
            }

            let cropped = source.cropped(to: cropRect)
                .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))
            let factor = min(1.0, 1280.0 / max(cropped.extent.width, cropped.extent.height))
            let resized = factor < 0.999
                ? cropped.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
                : cropped
            let integral = resized.extent.integral
            guard !integral.isEmpty,
                  let cgImage = context.createCGImage(resized, from: integral) else {
                regionOutput[item.name] = []
                continue
            }

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
            do {
                try handler.perform([request])
            } catch {
                regionOutput[item.name] = []
                continue
            }

            let imageW = CGFloat(cgImage.width)
            let imageH = CGFloat(cgImage.height)
            var tokens: [[String: Any]] = []
            for observation in request.results ?? [] {
                guard let candidate = observation.topCandidates(1).first,
                      candidate.confidence >= 0.15 else { continue }
                let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty { continue }
                let box = observation.boundingBox
                let stats = Self.imageStats(cgImage: cgImage, box: box)
                tokens.append([
                    "t": text,
                    "c": Double(candidate.confidence),
                    "x": Double(nr.minX + box.minX * nr.width),
                    "y": Double(nr.minY + (1.0 - box.maxY) * nr.height),
                    "w": Double(box.width * nr.width),
                    "h": Double(box.height * nr.height),
                    "bg": Double(stats.white),
                    "red": Double(stats.red)
                ])
            }
            tokens.sort {
                let ax = ($0["x"] as? Double) ?? 0
                let bx = ($1["x"] as? Double) ?? 0
                if abs(ax - bx) > 0.01 { return ax < bx }
                return (($0["y"] as? Double) ?? 0) < (($1["y"] as? Double) ?? 0)
            }
            regionOutput[item.name] = tokens
        }

        return [
            "screenWidth": Int(extent.width.rounded()),
            "screenHeight": Int(extent.height.rounded()),
            "orientation": Int(orientation.rawValue),
            "regions": regionOutput
        ]
    }

    /// 对一个 OCR 文本框：统计白色背景比例、红色文字比例。
    /// box 是 Vision 的归一化坐标（原点在左下角）。我们裁剪整个框来统计，方向不影响比例。
    private static func imageStats(cgImage: CGImage, box: CGRect) -> (white: CGFloat, red: CGFloat) {
        let W = CGFloat(cgImage.width)
        let H = CGFloat(cgImage.height)
        let x0 = max(0, Int((box.minX * W).rounded(.down)))
        let x1 = min(cgImage.width, Int((box.maxX * W).rounded(.up)))
        let y0 = max(0, Int(((1.0 - box.maxY) * H).rounded(.down)))
        let y1 = min(cgImage.height, Int(((1.0 - box.minY) * H).rounded(.up)))
        let cropRect = CGRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
        guard let crop = cgImage.cropping(to: cropRect), crop.width > 0, crop.height > 0 else {
            return (0, 0)
        }

        let width = crop.width
        let height = crop.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = data.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return (0, 0) }

        let stride = max(1, min(width, height) / 28)
        var total = 0
        var white = 0
        var red = 0
        var y = 0
        while y < height {
            var x = 0
            while x < width {
                let index = (y * width + x) * 4
                let r = Int(data[index])
                let g = Int(data[index + 1])
                let b = Int(data[index + 2])
                total += 1
                let maxChannel = max(r, max(g, b))
                let minChannel = min(r, min(g, b))
                if minChannel >= 150 && (maxChannel - minChannel) <= 62 {
                    white += 1
                }
                if r > 110 && r > g + 25 && r > b + 25 {
                    red += 1
                }
                x += stride
            }
            y += stride
        }
        guard total > 0 else { return (0, 0) }
        return (CGFloat(white) / CGFloat(total), CGFloat(red) / CGFloat(total))
    }
}

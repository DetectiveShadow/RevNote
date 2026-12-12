import UIKit
@preconcurrency import Vision

/// Extracts a likely total, date and vendor from a receipt image with on-device Vision OCR.
enum ReceiptOCR {
    struct Result {
        var total: Double?
        var date: Date?
        var vendor: String?
        var lines: [String] = []
    }

    static func scan(_ image: UIImage) async -> Result {
        guard let cg = image.cgImage else { return Result() }
        let lines: [String] = await withCheckedContinuation { cont in
            let request = VNRecognizeTextRequest { req, _ in
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                // Sort top-to-bottom (Vision's origin is bottom-left).
                let sorted = obs.sorted { $0.boundingBox.midY > $1.boundingBox.midY }
                cont.resume(returning: sorted.compactMap { $0.topCandidates(1).first?.string })
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cg, orientation: image.cgOrientation)
            DispatchQueue.global(qos: .userInitiated).async {
                do { try handler.perform([request]) } catch { cont.resume(returning: []) }
            }
        }
        return parse(lines)
    }

    static func parse(_ lines: [String]) -> Result {
        var result = Result(lines: lines)
        let amountRegex = try! NSRegularExpression(pattern: #"(?<![\d.])\$?\s?(\d{1,6}(?:,\d{3})*[.,]\d{2})(?!\d)"#)
        func amounts(in s: String) -> [Double] {
            amountRegex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
                guard let r = Range(m.range(at: 1), in: s) else { return nil }
                var t = String(s[r])
                if t.range(of: #",\d{2}$"#, options: .regularExpression) != nil && !t.contains(".") {
                    t = t.replacingOccurrences(of: ",", with: ".")
                } else {
                    t = t.replacingOccurrences(of: ",", with: "")
                }
                return Double(t)
            }
        }
        // Prefer an amount on a line mentioning a total (but not "subtotal").
        let totalKeywords = ["grand total", "total due", "amount due", "balance due", "total", "amount", "paid"]
        outer: for kw in totalKeywords {
            for (i, line) in lines.enumerated() {
                let l = line.lowercased()
                guard l.contains(kw), !l.contains("subtotal"), !l.contains("sub total") else { continue }
                if let v = amounts(in: line).last { result.total = v; break outer }
                if i + 1 < lines.count, let v = amounts(in: lines[i + 1]).first { result.total = v; break outer }
            }
        }
        if result.total == nil { result.total = lines.flatMap(amounts(in:)).max() }

        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            for line in lines {
                if let m = detector.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)), let d = m.date,
                   d < Date.now.addingTimeInterval(86400 * 2), d > Date.now.addingTimeInterval(-86400 * 365 * 15) {
                    result.date = d
                    break
                }
            }
        }
        result.vendor = lines.first { line in
            let letters = line.filter(\.isLetter).count
            return letters >= 3 && amounts(in: line).isEmpty
        }
        return result
    }
}

extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }

    /// Downscaled JPEG suitable for storing as an attachment.
    func jpegForStorage(maxDimension: CGFloat = 2000) -> Data? {
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return img.jpegData(compressionQuality: 0.75)
    }
}

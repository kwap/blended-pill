import Foundation

extension MenuBarAnalysis {
    /// One line per check, for the report: the check, PASS, FAIL or SKIP,
    /// and the measurements behind it.
    public var reportLines: [String] {
        [stripLine, cornerLine, textLine]
    }

    private static func verdict(_ passed: Bool) -> String {
        passed ? "PASS" : "FAIL"
    }

    private var stripLine: String {
        let bands = strip.edgeRows.map { "\($0.lowerBound)..<\($0.upperBound)" }.joined(separator: " and ")
        var line =
            "strip    \(Self.verdict(strip.passed))  \(percent(strip.blackShare)) of \(strip.pixels) px #000000 "
            + "(min \(percent(Limits.minimumBlackShare, digits: 0)))"
        if strip.mostCommon != .black {
            line += ", most common \(strip.mostCommon)"
        }
        if let first = strip.firstOffender {
            line +=
                "; \(strip.edgeOffenders) px in rows \(bands) not #000000, first \(first.color) at \(position(first))"
        } else {
            line += "; rows \(bands) all #000000"
        }
        return line
    }

    private var cornerLine: String {
        guard !corners.isEmpty else {
            return "corners  SKIP  fillet radius 0"
        }
        let sides = corners.map { corner in
            let hasRest = corner.innerRadius < layout.filletRadius
            var text =
                "\(corner.side.rawValue): \(hasRest ? "inner \(number(corner.innerRadius)) pt" : "whole fillet") "
                + "\(percent(corner.inner.darkShare)) dark"
            if !corner.passed, let pixel = corner.inner.brightest {
                text += ", brightest \(pixel.color) at \(position(pixel))"
            } else if corner.passed, hasRest {
                text += ", rest of the fillet \(percent(corner.rest.darkShare)) dark"
                if !corner.rest.isDark {
                    text += ", not checked (a window's corner may cover it)"
                }
            }
            return text
        }
        let passed = corners.allSatisfy(\.passed)
        let dark = "channels <= \(Limits.cornerDarkMaximum), min \(percent(Limits.minimumCornerDarkShare, digits: 0))"
        var line =
            "corners  \(Self.verdict(passed))  \(sides.joined(separator: "; ")) "
            + "(\(number(layout.filletRadius)) pt fillets, dark: \(dark))"
        if !passed {
            line += "; a desktop icon, or a window with a smaller corner, in the screen corner also fails this"
        }
        return line
    }

    private var textLine: String {
        let limit = "min \(number(Limits.minimumContrast)):1"
        let contrast = String(format: "%.1f", text.contrast)
        guard text.contrast >= 1.1 else {
            return "text     FAIL  no visible menu text, contrast \(contrast):1 (\(limit))"
        }
        let luminance = String(format: "luminance %.3f on %.3f", text.textLuminance, text.backgroundLuminance)
        return
            "text     \(Self.verdict(text.passed))  \(text.isLight ? "light" : "dark") text, \(luminance), "
            + "contrast \(contrast):1 (\(limit))"
    }

    private func position(_ pixel: PixelSample) -> String {
        "x \(pixel.column), y \(pixel.row)"
    }
}

/// `12.3 %`.
func percent(_ share: Double, digits: Int = 1) -> String {
    String(format: "%.\(digits)f %%", share * 100)
}

/// A number without trailing zeros: `45`, `838.5`.
func number(_ value: Double) -> String {
    String(format: "%g", value)
}

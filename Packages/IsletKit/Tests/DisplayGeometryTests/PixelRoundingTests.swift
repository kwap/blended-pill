import Testing

@testable import DisplayGeometry

/// Smoke test for the package: proves the test pipeline runs real code, and
/// pins the rule that a strip covers every pixel row the menu bar touches.
@Suite("Pixel rounding")
struct PixelRoundingTests {
    @Test(
        "Whole-pixel products are kept exactly",
        arguments: [
            (points: 45.0, scale: 2.0, pixels: 90),  // built-in display, measured in the spike
            (points: 45.0, scale: 1.0, pixels: 45),
            (points: 24.0, scale: 3.0, pixels: 72),
        ])
    func wholePixels(points: Double, scale: Double, pixels: Int) {
        #expect(PixelRounding.pixelsCovering(points: points, scale: scale) == pixels)
    }

    @Test("A partly covered pixel row counts as a full row")
    func roundsUp() {
        #expect(PixelRounding.pixelsCovering(points: 44.3, scale: 2.0) == 89)
        #expect(PixelRounding.pixelsCovering(points: 0.1, scale: 1.0) == 1)
    }

    @Test("Floating-point noise does not add a spurious row")
    func ignoresNoise() {
        // 45 * 2.2 is 99.00000000000001 in Double arithmetic.
        #expect(45.0 * 2.2 > 99)
        #expect(PixelRounding.pixelsCovering(points: 45, scale: 2.2) == 99)
    }

    @Test(
        "Empty or invalid input covers no pixels",
        arguments: [
            (points: 0.0, scale: 2.0),
            (points: -5.0, scale: 2.0),
            (points: 45.0, scale: 0.0),
            (points: 45.0, scale: -2.0),
            (points: .nan, scale: 2.0),
            (points: 45.0, scale: .infinity),
            (points: 1e300, scale: 1e300),  // product overflows to infinity
            (points: 3e9, scale: 1.0),  // larger than any real screen
        ])
    func invalidInput(points: Double, scale: Double) {
        #expect(PixelRounding.pixelsCovering(points: points, scale: scale) == 0)
    }
}

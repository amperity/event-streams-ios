import Foundation

struct ScreenPixels: Equatable {
    let width: Int
    let height: Int
    let density: Double

    static let sanityLimit = 100_000.0

    static func make(widthPoints: Double, heightPoints: Double, scale: Double) -> ScreenPixels? {
        guard widthPoints.isFinite, heightPoints.isFinite, scale.isFinite,
              widthPoints > 0, heightPoints > 0, scale > 0 else { return nil }
        let w = (widthPoints * scale).rounded()
        let h = (heightPoints * scale).rounded()
        guard w.isFinite, h.isFinite, w >= 1, h >= 1,
              w <= sanityLimit, h <= sanityLimit else { return nil }
        return ScreenPixels(width: Int(w), height: Int(h), density: scale)
    }
}

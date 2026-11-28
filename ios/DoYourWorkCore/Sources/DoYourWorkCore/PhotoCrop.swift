import Foundation

/// The "Move and scale" screen's maths: which square of a photo ends up in the circle. The same on
/// Android.
///
/// The photo is `width` × `height` pixels and the circle `circle` points across. At zoom 1 the
/// photo's short side fills the circle; `offset` is how far the photo has been dragged from centred,
/// in points.
public struct PhotoCrop: Equatable, Sendable {
    public static let minZoom: Double = 1
    public static let maxZoom: Double = 4

    public let width: Double
    public let height: Double
    public let circle: Double

    public init(width: Double, height: Double, circle: Double) {
        self.width = width; self.height = height; self.circle = circle
    }

    /// Points on screen per pixel of the photo, at this zoom.
    public func scale(zoom: Double) -> Double {
        guard width > 0, height > 0 else { return 1 }
        return circle / min(width, height) * Self.clampZoom(zoom)
    }

    public static func clampZoom(_ zoom: Double) -> Double { min(max(zoom, minZoom), maxZoom) }

    /// The offset moved back so the photo still covers the whole circle.
    public func clamp(offset: (x: Double, y: Double), zoom: Double) -> (x: Double, y: Double) {
        let s = scale(zoom: zoom)
        let maxX = max(0, (width * s - circle) / 2), maxY = max(0, (height * s - circle) / 2)
        return (min(max(offset.x, -maxX), maxX), min(max(offset.y, -maxY), maxY))
    }

    /// The square of the photo, in pixels, that shows in the circle: x, y of its top left corner,
    /// and its side.
    public func crop(zoom: Double, offset: (x: Double, y: Double)) -> (x: Double, y: Double, side: Double) {
        let s = scale(zoom: zoom)
        let o = clamp(offset: offset, zoom: zoom)
        let side = circle / s
        let cx = width / 2 - o.x / s, cy = height / 2 - o.y / s
        return (cx - side / 2, cy - side / 2, side)
    }
}

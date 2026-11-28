import XCTest
@testable import DoYourWorkCore

final class PhotoCropTests: XCTestCase {
    func testZoomOneCentredIsTheMiddleSquare() {
        let c = PhotoCrop(width: 4000, height: 3000, circle: 300).crop(zoom: 1, offset: (0, 0))
        XCTAssertEqual(c.side, 3000, accuracy: 0.01)
        XCTAssertEqual(c.x, 500, accuracy: 0.01)
        XCTAssertEqual(c.y, 0, accuracy: 0.01)
    }

    func testAPortraitPhoto() {
        let c = PhotoCrop(width: 3000, height: 4000, circle: 300).crop(zoom: 1, offset: (0, 0))
        XCTAssertEqual(c.side, 3000, accuracy: 0.01)
        XCTAssertEqual(c.x, 0, accuracy: 0.01)
        XCTAssertEqual(c.y, 500, accuracy: 0.01)
    }

    func testZoomTwoHalvesTheSide() {
        let c = PhotoCrop(width: 2000, height: 2000, circle: 200).crop(zoom: 2, offset: (0, 0))
        XCTAssertEqual(c.side, 1000, accuracy: 0.01)
        XCTAssertEqual(c.x, 500, accuracy: 0.01)
        XCTAssertEqual(c.y, 500, accuracy: 0.01)
    }

    func testDraggingRightShowsTheLeftOfThePhoto() {
        // Landscape 4000×3000 in a 300-point circle: 0.1 points a pixel, 400 × 300 points on
        // screen, so it can move 50 points sideways and not at all up or down.
        let p = PhotoCrop(width: 4000, height: 3000, circle: 300)
        let o = p.clamp(offset: (500, 80), zoom: 1)
        XCTAssertEqual(o.x, 50, accuracy: 0.01)
        XCTAssertEqual(o.y, 0, accuracy: 0.01)
        let c = p.crop(zoom: 1, offset: (500, 80))
        XCTAssertEqual(c.x, 0, accuracy: 0.01, "dragged all the way right, the crop is at the left edge")
        XCTAssertEqual(c.y, 0, accuracy: 0.01)
    }

    func testZoomStaysBetweenOneAndFour() {
        let p = PhotoCrop(width: 1000, height: 1000, circle: 100)
        XCTAssertEqual(p.crop(zoom: 0.2, offset: (0, 0)).side, 1000, accuracy: 0.01)
        XCTAssertEqual(p.crop(zoom: 9, offset: (0, 0)).side, 250, accuracy: 0.01)
    }
}

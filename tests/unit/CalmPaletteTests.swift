import XCTest
@testable import StateOfMind

final class CalmPaletteTests: XCTestCase {
    func testSoftPinkOpacityIsSubtle() {
        XCTAssertEqual(CalmPalette.softPinkOpacity, 0.22, accuracy: 0.001)
        XCTAssertLessThan(CalmPalette.softPinkOpacity, 0.35)
    }

    func testCatalogColorsetsExistOnDisk() throws {
        let assets = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // tests/unit
            .deletingLastPathComponent() // tests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("src/resources/Assets.xcassets")

        for name in ["CalmTeal", "CalmPink", "CalmBlue", "AccentColor"] {
            let contents = assets.appendingPathComponent("\(name).colorset/Contents.json")
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: contents.path),
                "missing \(name).colorset/Contents.json")
            let data = try Data(contentsOf: contents)
            let json = try XCTUnwrap(
                JSONSerialization.jsonObject(with: data) as? [String: Any])
            let colors = try XCTUnwrap(json["colors"] as? [[String: Any]])
            XCTAssertFalse(colors.isEmpty, "\(name) has no color entries")
            // Every entry must define concrete sRGB components (not an empty colorset).
            for entry in colors {
                let color = try XCTUnwrap(entry["color"] as? [String: Any])
                let components = try XCTUnwrap(color["components"] as? [String: Any])
                XCTAssertNotNil(components["red"], "\(name) missing red")
                XCTAssertNotNil(components["green"], "\(name) missing green")
                XCTAssertNotNil(components["blue"], "\(name) missing blue")
            }
        }
    }
}

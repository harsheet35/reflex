import AppKit
import XCTest
@testable import Reflex

final class ScreenLabelTests: XCTestCase {
  func testScope() {
    XCTAssertEqual(ScreenLabel.query("Locate Search"), "Search")
    XCTAssertNil(ScreenLabel.query("Click Search"))
    XCTAssertNil(ScreenLabel.query("Locate  "))
    XCTAssertEqual(ControlSequence("Steps: press A; click B")?.requests.count, 2)
    XCTAssertNil(ControlSequence("Steps: click A; open Finder"))
    XCTAssertNil(ControlSequence("Steps: click A;"))
    XCTAssertNil(ControlSequence("Steps: " + Array(repeating: "click A", count: 7).joined(separator: ";")))
  }

  func testWindowCapture() throws {
    guard let cases = ProcessInfo.processInfo.environment["REFLEX_LABEL_CASES"] else {
      throw XCTSkip("Provide labeled local window captures")
    }
    struct Sample: Decodable {
      let path: String
      let label: String
      let bounds: [Double]
    }
    for sample in try JSONDecoder().decode([Sample].self, from: Data(contentsOf: URL(fileURLWithPath: cases))) {
      let url = URL(fileURLWithPath: sample.path)
      let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
      let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
      let start = DispatchTime.now().uptimeNanoseconds
      let result = try ScreenLabel.locate(sample.label, in: image,
        bounds: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
      let b = sample.bounds
      guard b.count == 4 else { XCTFail("Expected four coordinates"); return }
      let hit = result.map { (b[0]..<b[2]).contains($0.midX) && (b[1]..<b[3]).contains($0.midY) } ?? false
      print("VISION", sample.label, ms, hit)
      XCTAssertTrue(hit, sample.label)
    }
  }
}

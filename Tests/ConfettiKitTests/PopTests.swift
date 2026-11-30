import XCTest
@testable import ConfettiKit

final class PopTests: XCTestCase {

    func testPopPresetExists() throws {
        let pop = try XCTUnwrap(ConfettiConfig.preset(named: "pop"))
        XCTAssertEqual(pop.emissionStyle, .pop)
        XCTAssertTrue(ConfettiConfig.presetNames.contains("pop"))
    }

    func testStyles() {
        XCTAssertEqual(PopStyle.allCases.map(\.rawValue), ["party", "glint", "streak"])
    }

    func testEveryStyleFiresUpward() {
        for style in PopStyle.allCases {
            for _ in 0..<50 {
                let look = PopLook.of(style)
                XCTAssertTrue((62...118).contains(look.aimDegrees), "\(style) aimed at \(look.aimDegrees)°")
                XCTAssertGreaterThan(look.speedMax, look.speedMin)
                XCTAssertLessThanOrEqual(look.coneDegrees, 46)
            }
        }
    }

    /// A pop's burst is short. If a cell is asked for less than one piece in it, the emitter
    /// rounds down and emits nothing at all (the pop rendered blank). Keep ≥ 1.5 per cell.
    func testEachCellEmitsAtLeastOnePiece() {
        let p = BurstParameters(config: .pop, angles: .default, intensity: 1, burstWindow: 0.08)
        let cells = p.colors.count * p.shapes.count   // pop uses a single flip-speed group
        XCTAssertGreaterThanOrEqual(Double(p.perCannon) / Double(cells), 1.5)
    }

    func testPopFiresOneSmallWindowAtTheOriginAndCompletes() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let controller = ConfettiController(config: .pop, emissionDuration: 0.08)
        controller.popOrigin = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        let done = expectation(description: "onComplete")
        controller.onComplete = { done.fulfill() }
        controller.fire(on: NSScreen.screens)
        XCTAssertEqual(controller.duration, ConfettiController.popLead + 0.08 + 2.0, accuracy: 1e-3)
        let windows = NSApplication.shared.windows.filter { $0 is ConfettiWindow && $0.isVisible }
        if let w = windows.last {
            XCTAssertTrue(screen.frame.contains(w.frame), "pop window must stay on the cursor's screen")
            XCTAssertLessThan(w.frame.width, screen.frame.width + 1)
        }
        wait(for: [done], timeout: controller.duration + 2)
        controller.cleanup()
    }

    func testPopWindowStaysOnScreenAtACorner() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let controller = ConfettiController(config: .pop, emissionDuration: 0.08)
        controller.popOrigin = CGPoint(x: screen.frame.maxX - 2, y: screen.frame.maxY - 2)
        controller.fire(on: [screen])
        let w = try XCTUnwrap(NSApplication.shared.windows.last { $0 is ConfettiWindow && $0.isVisible })
        XCTAssertTrue(screen.frame.contains(w.frame))
        controller.cleanup()
    }
}

import XCTest
@testable import ConfettiKit

final class FlurryTests: XCTestCase {

    func testFlurryPresetExists() throws {
        let flurry = try XCTUnwrap(ConfettiConfig.preset(named: "flurry"))
        XCTAssertEqual(flurry.emissionStyle, .flurry)
    }

    func testEmitterHasThreeDepthLayersThatFadeInAndOut() {
        let e = FlurryEffect.makeEmitter(at: CGPoint(x: 290, y: 440), in: CGRect(x: 0, y: 0, width: 580, height: 690), scale: 2)
        let cells = e.emitterCells ?? []
        XCTAssertEqual(cells.count, 3)
        for c in cells {
            XCTAssertLessThan(c.emissionLongitude, 0, "falls down")
            let own = c.value(forKey: "emitterBehaviors") as? [NSObject] ?? []
            if EmitterBurst.isAvailable {
                XCTAssertTrue(own.contains { ($0.value(forKey: "keyPath") as? String) == "color.alpha" }, "fades in and out")
            }
        }
    }

    func testRunsUntilStoppedThenFadesOutAndCompletes() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let controller = ConfettiController(config: .flurry, emissionDuration: 0)
        controller.popOrigin = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        var completions = 0
        let done = expectation(description: "onComplete")
        controller.onComplete = { completions += 1; done.fulfill() }
        controller.fire(on: [screen])
        XCTAssertEqual(controller.duration, .infinity)
        let w = try XCTUnwrap(NSApplication.shared.windows.last { $0 is ConfettiWindow && $0.isVisible })
        XCTAssertTrue(screen.frame.contains(w.frame))

        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        controller.stopGracefully(fade: 0.2)
        controller.stopGracefully(fade: 0.2)        // second call is ignored
        wait(for: [done], timeout: 2)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(completions, 1)
        controller.cleanup()
    }

    func testStopWithNothingOnScreenStillCompletes() {
        let controller = ConfettiController(config: .flurry, emissionDuration: 0, intensity: 0)
        let done = expectation(description: "onComplete")
        controller.onComplete = { done.fulfill() }
        controller.fire(on: NSScreen.screens)
        controller.stopGracefully()
        wait(for: [done], timeout: 1)
    }

    func testPopupCardStaysOnScreenNearACorner() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let corner = CGPoint(x: screen.frame.maxX - 3, y: screen.frame.minY + 3)
        let card = PopupCard(title: "Claude has a question",
                             message: String(repeating: "A long question that wraps. ", count: 12), near: corner)
        card.show()
        let panel = try XCTUnwrap(NSApplication.shared.windows.last { $0 is NSPanel && $0.isVisible })
        XCTAssertTrue(screen.frame.contains(panel.frame))
        XCTAssertFalse(panel.canBecomeKey, "must never steal keyboard focus")
        XCTAssertLessThan(panel.frame.height, 140, "message is capped at three lines")
        let gone = expectation(description: "dismissed")
        card.dismiss { gone.fulfill() }
        wait(for: [gone], timeout: 2)
    }
}

import XCTest
@testable import ConfettiKit

final class FlurryTests: XCTestCase {

    func testFlurryPresetExists() throws {
        let flurry = try XCTUnwrap(ConfettiConfig.preset(named: "flurry"))
        XCTAssertEqual(flurry.emissionStyle, .flurry)
    }

    func testSnowCannonFiresUpwardAndFades() {
        let e = FlurryEffect.makeCannon(at: CGPoint(x: 260, y: 300), in: CGRect(x: 0, y: 0, width: 520, height: 580), scale: 2)
        let cells = e.emitterCells ?? []
        XCTAssertEqual(cells.count, 2)
        for c in cells {
            XCTAssertTrue((65...115).contains(c.emissionLongitude * 180 / .pi), "fires upward")
            // A short burst emits nothing from a cell asked for < 1 particle
            XCTAssertGreaterThanOrEqual(c.birthRate * FlurryEffect.burstWindow, 1.5)
            if EmitterBurst.isAvailable {
                let own = c.value(forKey: "emitterBehaviors") as? [NSObject] ?? []
                XCTAssertTrue(own.contains { ($0.value(forKey: "keyPath") as? String) == "color.alpha" }, "fades out")
            }
        }
    }

    func testFinishesOnItsOwn() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let controller = ConfettiController(config: .flurry, emissionDuration: 0.08)
        controller.popOrigin = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        let done = expectation(description: "onComplete")
        controller.onComplete = { done.fulfill() }
        controller.fire(on: [screen])
        XCTAssertEqual(controller.duration, ConfettiController.popLead + 0.08 + 3.8, accuracy: 1e-3)
        let w = try XCTUnwrap(NSApplication.shared.windows.last { $0 is ConfettiWindow && $0.isVisible })
        XCTAssertTrue(screen.frame.contains(w.frame))
        wait(for: [done], timeout: controller.duration + 2)
        controller.cleanup()
    }

    func testStopGracefullyMidShotCompletesOnce() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let controller = ConfettiController(config: .flurry, emissionDuration: 0.08)
        controller.popOrigin = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        var completions = 0
        let done = expectation(description: "onComplete")
        controller.onComplete = { completions += 1; done.fulfill() }
        controller.fire(on: [screen])
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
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

    func testToastSitsAtTheTopCenterOfItsScreen() throws {
        for screen in NSScreen.screens {
            let g = IslandGeometry(screen: screen, hasSubtitle: true)
            XCTAssertEqual(g.windowFrame.midX, screen.frame.midX, accuracy: 0.5)
            XCTAssertLessThanOrEqual(g.windowFrame.maxY, screen.frame.maxY + 0.5)
            XCTAssertGreaterThan(g.windowFrame.minY, screen.frame.maxY - 200)
            let box = CGRect(origin: .zero, size: g.windowFrame.size)
            XCTAssertTrue(box.contains(g.end))
            XCTAssertTrue(box.contains(g.start))
            if g.notched {
                XCTAssertEqual(g.end.maxY, g.windowFrame.height, accuracy: 0.5, "flush with the top, out of the notch")
            }
        }
    }

    func testToastShowsWithoutTakingFocusAndDismisses() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("no display") }
        let toast = IslandToast(kind: .waiting, title: "Claude has a question",
                                subtitle: String(repeating: "A long question that wraps. ", count: 8),
                                near: CGPoint(x: screen.frame.midX, y: screen.frame.midY))
        toast.show()
        let panel = try XCTUnwrap(NSApplication.shared.windows.last { $0 is NSPanel && $0.isVisible })
        XCTAssertFalse(panel.canBecomeKey, "must never steal keyboard focus")
        XCTAssertTrue(screen.frame.contains(panel.frame))
        let gone = expectation(description: "dismissed")
        toast.dismiss { gone.fulfill() }
        wait(for: [gone], timeout: 2)
    }
}

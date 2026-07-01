import XCTest

/// Drives the app and saves full-screen screenshots as attachments for App Store
/// marketing frames: a zoomed-in map (provider variety) and a selected scooter's
/// detail card. Run on a 6.9" simulator with a Zürich simulated location.
final class ScreenshotTests: XCTestCase {
    func testCaptureScreens() {
        let app = XCUIApplication()
        app.launch()

        // Grant location at the system prompt (map centres on Zürich + shows the puck).
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for l in ["Allow While Using App", "Allow Once", "Allow"] {
            let b = sb.buttons[l]; if b.waitForExistence(timeout: 8) { b.tap(); break }
        }
        sleep(15)   // let the live GBFS feed load

        // Zoom in to reveal the variety of provider-coloured vehicles (less PubliBike-station clutter).
        app.pinch(withScale: 3.0, velocity: 1.0)
        sleep(1)
        app.pinch(withScale: 1.8, velocity: 1.0)
        sleep(3)
        snap("01-map")

        // Select a scooter → detail card ("Open in <provider>" + kind "E-Scooter").
        let openBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open in'")).firstMatch
        let candidates: [(CGFloat, CGFloat)] = [
            (0.50,0.46),(0.42,0.42),(0.58,0.50),(0.46,0.56),(0.62,0.44),(0.38,0.50),
            (0.54,0.40),(0.50,0.52),(0.44,0.48),(0.60,0.56),(0.48,0.40),(0.56,0.60),
            (0.40,0.58),(0.52,0.58),(0.50,0.50),(0.36,0.46),(0.64,0.52),
        ]
        var captured = false
        for (dx, dy) in candidates {
            app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy)).tap()
            if openBtn.waitForExistence(timeout: 2), app.staticTexts["E-Scooter"].exists {
                sleep(1); snap("02-vehicle"); captured = true; break
            }
        }
        if !captured && openBtn.exists { sleep(1); snap("02-vehicle") }   // fallback: any selected vehicle
    }

    private func snap(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }
}

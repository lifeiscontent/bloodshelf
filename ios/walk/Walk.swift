import XCTest

/// Uses the app as a person does, and keeps a picture of each page. The app starts without settings.
/// The server at localhost:8666 must have a show and a film.
final class Walk: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "app.bootleg.phone")

    func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func part(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    /// A tap at the middle of an element. Blood draws the element, thus XCTest does not know if it is above others.
    func touch(_ label: String, whole: Bool = false) {
        let it = whole ? app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch : part(label)
        XCTAssertTrue(it.waitForExistence(timeout: 10), label)
        it.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func drag(_ from: (Double, Double), _ to: (Double, Double)) {
        app.coordinate(withNormalizedOffset: CGVector(dx: from.0, dy: from.1))
            .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: to.0, dy: to.1)))
        sleep(2)
    }

    func testWalk() {
        app.launch()
        touch("For example")
        sleep(1)
        picture("start")
        app.typeText("localhost\n")
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 15))
        sleep(3)
        picture("home")

        // A finger moves the page, and then the row of the films.
        app.swipeUp()
        sleep(2)
        picture("racks")
        drag((0.8, 0.8), (0.2, 0.8))
        picture("slid")

        // The second episode follows the first one.
        touch("The Wire", whole: true)
        sleep(2)
        picture("show")
        touch("Episode 1")
        sleep(2)
        picture("episode")
        touch("Play")
        sleep(6)
        picture("player")
        sleep(22)
        app.tap()
        XCTAssertTrue(part("The Wire S01E02").waitForExistence(timeout: 3))
        picture("next")
        touch("Close")
        sleep(2)
        drag((0.01, 0.5), (0.8, 0.5))
        drag((0.01, 0.5), (0.8, 0.5))
        XCTAssertTrue(part("Keep watching").exists)

        for _ in 0..<2 { app.swipeDown() }
        sleep(1)
        touch("Search")
        sleep(1)
        app.typeText("al")
        sleep(2)
        picture("search")
        touch("Alien")
        sleep(2)
        picture("details")
        app.swipeUp()
        sleep(1)
        picture("more")

        // The app remembers the server.
        app.terminate()
        app.launch()
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 15))
        touch("People")
        sleep(1)
        picture("people")
    }

    /// The server at localhost:8667 must have the password `a test vial`.
    func testPassword() {
        app.launch()
        if part("People").waitForExistence(timeout: 5) {
            touch("People")
            touch("Use a different server")
        }
        touch("For example")
        if app.staticTexts["http://localhost:8666"].exists { app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30)) }
        app.typeText("localhost:8667\n")
        XCTAssertTrue(part("Password").waitForExistence(timeout: 10))
        sleep(1)
        app.typeText("wrong\n")
        XCTAssertTrue(part("That password is not correct.").waitForExistence(timeout: 10))
        sleep(1)
        picture("wrong")
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + "a test vial\n")
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 15))

        // The player must also have the proof of the password.
        touch("Resume at")
        sleep(6)
        app.tap()
        XCTAssertTrue(part("Close").waitForExistence(timeout: 3))
        picture("private")
    }
}

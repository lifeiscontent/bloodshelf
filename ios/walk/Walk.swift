import XCTest

/// Uses the app as a person does, and keeps a picture of each page. The app starts without settings.
/// The server at localhost:8666 must have a show and a film.
final class Walk: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "com.seriouslyseriousllc.bloodshelf")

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

    /// A button of the player of Apple. The buttons go away after some time. A tap above the film brings them back.
    func press(_ name: String) {
        let it = app.buttons[name]
        if !it.exists || !it.isHittable { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap() }
        XCTAssertTrue(it.waitForExistence(timeout: 3), name)
        it.tap()
    }

    func drag(_ from: (Double, Double), _ to: (Double, Double)) {
        app.coordinate(withNormalizedOffset: CGVector(dx: from.0, dy: from.1))
            .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: to.0, dy: to.1)))
        sleep(2)
    }

    /// The variable `SERVER` can have a different address.
    func testWalk() {
        app.launch()
        touch("For example")
        sleep(1)
        picture("start")
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 15))
        sleep(3)
        picture("tonight")

        // A finger moves the shelf. A tap on a name shows a different shelf.
        touch("Everything")
        sleep(2)
        picture("shelf")
        drag((0.8, 0.9), (0.2, 0.9))
        picture("slid")

        // The second episode follows the first one.
        touch("Library")
        sleep(2)
        picture("library")
        touch("Search")
        sleep(1)
        app.typeText("the wire")
        sleep(2)
        picture("search")
        touch("The Wire", whole: true)
        sleep(2)
        picture("show")
        drag((0.5, 0.85), (0.5, 0.3))
        picture("episodes")
        sleep(1)
        touch("Play episode 1")
        sleep(6)
        picture("player")
        sleep(22)
        app.tap()
        XCTAssertTrue(part("The Wire S01E02").waitForExistence(timeout: 3))
        picture("next")
        touch("Close")
        sleep(2)
        drag((0.01, 0.5), (0.8, 0.5))
        touch("Tonight")
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 5))

        touch("Search")
        sleep(1)
        app.typeText("alien")
        sleep(2)
        touch("Alien", whole: true)
        sleep(2)
        picture("details")
        // The finger starts on the button.
        drag((0.5, 0.62), (0.5, 0.2))
        XCTAssertTrue(part("Ridley Scott").exists)
        sleep(1)
        picture("more")

        // The app remembers the server.
        app.terminate()
        app.launch()
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 15))
        touch("You", whole: true)
        sleep(1)
        picture("you")
    }

    /// The pages on an iPad, upright and on its side. The server is the one of `testWalk`.
    func testTablet() {
        app.launch()
        touch("For example")
        sleep(1)
        picture("pad-start")
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        XCTAssertTrue(part("Keep watching").waitForExistence(timeout: 15))
        for (name, side) in [("upright", UIDeviceOrientation.portrait), ("side", .landscapeLeft)] {
            XCUIDevice.shared.orientation = side
            sleep(3)
            touch("Tonight")
            sleep(2)
            picture("pad-\(name)-1-tonight")
            drag((0.8, 0.93), (0.3, 0.93))
            picture("pad-\(name)-2-slid")
            touch("Library")
            sleep(2)
            picture("pad-\(name)-3-library")
            touch("The Wire", whole: true)
            sleep(2)
            picture("pad-\(name)-4-show")
            drag((0.5, 0.85), (0.5, 0.3))
            picture("pad-\(name)-5-episodes")
            touch("Play episode 1")
            sleep(6)
            picture("pad-\(name)-6-player")
            press("Close Button")
            sleep(2)
            drag((0.005, 0.5), (0.6, 0.5))
            touch("You", whole: true)
            sleep(1)
            picture("pad-\(name)-7-you")
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// The music goes on, and goes to the next song, while the person uses a different app.
    /// Without this, the music of a test goes on after it.
    override func tearDown() { app.terminate() }

    func testMusic() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Music")
        sleep(3)
        picture("music")
        touch("Salt, ")
        sleep(3)
        picture("album")
        touch("Play", whole: true)
        sleep(4)
        picture("plays")
        touch("Show what plays")
        sleep(2)
        picture("now")
        // Near the end of the song.
        let line = part("Place in the song")
        line.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        sleep(1)
        picture("end")
        XCUIDevice.shared.press(.home)
        sleep(14)
        app.activate()
        sleep(2)
        picture("next")
        touch("Pause", whole: true)
        sleep(1)
        touch("Next song")
        sleep(3)
        touch("Back")
        sleep(2)
        picture("strip")
        touch("Back")
        touch("Tonight")
        sleep(2)
        picture("tonight-music")
    }

    /// The server must have an album "Salt" with two or more songs, and no playlists.
    func testLists() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Music")
        sleep(3)
        touch("Salt, ")
        sleep(3)
        picture("album")
        touch("Add to playlist")
        sleep(1)
        picture("sheet")
        app.typeText("Evening\n")
        sleep(1)
        picture("added")
        touch("Back")
        sleep(2)
        picture("music")
        touch("Playlist Evening")
        sleep(2)
        picture("list")
        touch("Edit", whole: true)
        sleep(1)
        touch("Move Ember up")
        sleep(1)
        picture("edit")
        touch("Done", whole: true)
        sleep(1)
        touch("Play", whole: true)
        sleep(3)
        touch("Show what plays")
        sleep(1)
        touch("Repeat is off")
        touch("All songs repeat")
        sleep(1)
        picture("repeat")
        // The same song starts again while the app is away.
        part("Place in the song").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCUIDevice.shared.press(.home)
        sleep(8)
        app.activate()
        sleep(2)
        picture("again")
        XCTAssertTrue(part("This song repeats").exists)
        touch("Shuffle is off")
        sleep(2)
        picture("mixed")
        touch("Next song")
        sleep(2)
        picture("next")
    }

    /// Plays one film of each format. The variable `FILMS` has the names, with a comma between them.
    func testFormats() throws {
        let films = try XCTUnwrap(ProcessInfo.processInfo.environment["FILMS"]).split(separator: ",").map(String.init)
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        for film in films {
            touch("Search")
            sleep(1)
            // The field keeps the last name.
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + film.lowercased())
            sleep(2)
            touch(film, whole: true)
            sleep(2)
            touch("Play", whole: true)
            sleep(7)
            picture(film)
            press("Close Button")
            sleep(2)
            touch("Back")
            sleep(1)
        }
    }

    /// Each film of `FILMS` must have subtitles that are pictures, and they must be on the screen most of the time.
    func testWords() throws {
        let films = try XCTUnwrap(ProcessInfo.processInfo.environment["FILMS"]).split(separator: ",").map(String.init)
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        for film in films {
            touch("Search")
            sleep(1)
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + film.lowercased())
            sleep(2)
            touch(film, whole: true)
            sleep(2)
            picture("\(film) page")
            touch("Play", whole: true)
            // The first buttons go away in this time, thus the tap brings new ones.
            sleep(8)
            // The iPad has a button for the subtitles, and the iPhone has a menu. A tap can also send the buttons away.
            let menu = app.buttons["Overflow Menu"]
            let words = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subtitles'")).firstMatch
            for _ in 0..<3 where !menu.exists && !words.exists {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
                _ = menu.waitForExistence(timeout: 1)
            }
            if menu.exists { menu.tap() }
            words.tap()
            sleep(1)
            picture("\(film) choices")
            app.buttons["On"].firstMatch.tap()
            sleep(1)
            if app.buttons["On"].exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap() }
            sleep(2)
            picture("\(film) words")
            sleep(4)
            picture("\(film) later")
            press("Close Button")
            sleep(2)
            touch("Back")
            sleep(1)
        }
    }

    /// The server must have the film "Long Beach" with a chapter "Low tide" that starts at 20 seconds.
    func testChapters() {
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Details")
        sleep(3)
        for _ in 0..<2 where !part("Play from").isHittable { drag((0.5, 0.8), (0.5, 0.35)) }
        picture("chapters")
        touch("Play from Low tide")
        sleep(5)
        let menu = app.buttons["More Controls"]
        for _ in 0..<3 where !menu.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap(); sleep(1) }
        picture("from a chapter")
        menu.tap()
        sleep(1)
        picture("menu")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    /// The server must have the show "Low Tide" with two episodes. Each has a chapter "Opening" from 12 to 50 seconds, and
    /// then a long chapter before the credits.
    func testSkips() throws {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Play", whole: true)
        let skip = app.buttons["Skip intro"]
        XCTAssertTrue(skip.waitForExistence(timeout: 25))
        picture("intro")
        skip.tap()
        sleep(2)
        XCTAssertFalse(skip.exists)
        picture("after the intro")
        // The credits are in the last part of the line.
        for _ in 0..<3 where !app.sliders.firstMatch.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap(); sleep(1) }
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.87)
        let next = app.buttons["Next episode"]
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        picture("credits")
        next.tap()
        sleep(3)
        XCTAssertFalse(next.exists)
        picture("next episode")
    }

    /// Downloads the film "Long Beach". Then the server must stop, and the app must stay for `testAway`.
    func testDownloads() throws {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Library", whole: true)
        sleep(1)
        touch("Long Beach")
        sleep(2)
        picture("film")
        touch("Download")
        sleep(2)
        touch("480p", whole: true)
        sleep(1)
        picture("wish")
        touch("Download", whole: true)
        sleep(3)
        picture("goes")
        XCTAssertTrue(part("Downloaded").waitForExistence(timeout: 90))
        picture("done")
    }

    /// Gets subtitles from a stand-in for OpenSubtitles that takes the key "right". The library has the film "Harbour" and
    /// the show "Lantern".
    func testFinds() throws {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("You", whole: true)
        sleep(1)
        app.swipeUp()
        sleep(1)
        picture("keys")
        touch("Add key", whole: true)
        sleep(1)
        app.typeText("right\n")
        sleep(2)
        picture("keys on")
        touch("Library", whole: true)
        sleep(1)
        touch("Harbour")
        sleep(2)
        picture("finds film")
        touch("More", whole: true)
        sleep(1)
        touch("Find subtitles", whole: true)
        sleep(1)
        picture("finds languages")
        touch("Arabic", whole: true)
        sleep(2)
        picture("finds found")
        touch("Add Harbour")
        sleep(2)
        picture("finds got")
        touch("Done", whole: true)
        sleep(1)
        touch("Play", whole: true)
        sleep(7)
        press("Close Button")
        sleep(2)
        picture("finds again")
        touch("Back", whole: true)
        sleep(1)
        sleep(1)
        touch("Lantern")
        sleep(2)
        picture("finds show")
        touch("More", whole: true)
        sleep(1)
        touch("Find subtitles", whole: true)
        sleep(2)
        picture("finds episode")
    }

    /// Goes to the main pages with `bloodshelf --demo` as the server, to examine the design.
    func testTour() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        XCTAssertTrue(part("Details").waitForExistence(timeout: 20))
        sleep(3)
        picture("tonight")
        touch("Details", whole: true)
        sleep(2)
        picture("show")
        touch("More", whole: true)
        sleep(1)
        picture("menu")
        touch("Wrong age?", whole: true)
        sleep(2)
        picture("age")
        touch("Back", whole: true)
        sleep(1)
        touch("Back", whole: true)
        sleep(1)
        touch("Library", whole: true)
        sleep(2)
        picture("library")
        touch("Music", whole: true)
        sleep(2)
        picture("music")
        touch("Photos", whole: true)
        sleep(2)
        picture("photos")
    }

    /// The server is away, and the phone has the film of `testDownloads`.
    func testAway() throws {
        app.launch()
        XCTAssertTrue(part("No server").waitForExistence(timeout: 20))
        sleep(2)
        picture("away")
        touch("Play", whole: true)
        sleep(6)
        picture("away film")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        sleep(1)
        picture("away player")
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.6)
        sleep(2)
        press("Close Button")
        sleep(2)
        picture("away after")
        touch("Downloads", whole: true)
        sleep(1)
        picture("away list")
    }

    /// Plays a film on a stand-in for a TV with the name "Test TV". The person "Ada" has the password in `PASSWORD`.
    func testCast() throws {
        let password = try XCTUnwrap(ProcessInfo.processInfo.environment["PASSWORD"])
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        XCTAssertTrue(part("Sign in").waitForExistence(timeout: 20))
        sleep(2)
        app.typeText("Ada\n")
        sleep(1)
        app.typeText(password + "\n")
        XCTAssertTrue(part("Details").waitForExistence(timeout: 20))
        touch("Details", whole: true)
        sleep(2)
        touch("Play on a TV")
        XCTAssertTrue(part("Play on Test TV").waitForExistence(timeout: 20))
        sleep(1)
        picture("cast list")
        touch("Play on Test TV")
        sleep(6)
        picture("cast remote")
        touch("Skip 30 seconds")
        sleep(2)
        touch("Pause")
        sleep(2)
        picture("cast pause")
        touch("Back")
        sleep(2)
        picture("cast strip")
        touch("Show the remote control")
        sleep(1)
        touch("Stop the TV")
        sleep(2)
        picture("cast end")
        // The player of the phone still plays films. Its address is now also good for a TV.
        touch("Resume", whole: true)
        sleep(6)
        picture("cast phone")
    }

    /// Plays the album "Low Tide", with songs of 20 seconds, on a stand-in for a TV. The TV goes on while the phone sleeps.
    func testCastMusic() throws {
        let password = try XCTUnwrap(ProcessInfo.processInfo.environment["PASSWORD"])
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        XCTAssertTrue(part("Sign in").waitForExistence(timeout: 20))
        sleep(2)
        app.typeText("Ada\n")
        sleep(1)
        app.typeText(password + "\n")
        touch("Low Tide, ")
        sleep(2)
        touch("Play", whole: true)
        sleep(2)
        touch("Show what plays")
        sleep(2)
        picture("song here")
        touch("Play on a TV")
        XCTAssertTrue(part("Play on Test TV").waitForExistence(timeout: 20))
        picture("song list")
        touch("Play on Test TV")
        sleep(4)
        picture("song tv")
        XCUIDevice.shared.press(.home)
        sleep(40)
        app.activate()
        sleep(3)
        picture("song later")
        touch("Back")
        sleep(1)
        picture("song strip")
        touch("Show what plays")
        sleep(1)
        touch("Stop the TV")
        sleep(1)
        picture("song off")
        touch("Play", whole: true)
        sleep(3)
        picture("song back")
    }

    /// The server must have an album "Long beach" that starts with a home video.
    func testClips() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Photos")
        sleep(3)
        touch("Albums")
        sleep(2)
        touch("Long beach, ")
        sleep(3)
        picture("clips-album")
        touch("Video of ")
        sleep(3)
        picture("clips-view")
        touch("Play")
        sleep(5)
        picture("clips-plays")
        app.terminate()
        app.launch()
        sleep(3)
        touch("Photos")
        sleep(2)
        touch("Albums")
        sleep(2)
        touch("Long beach, ")
        sleep(2)
        touch("Video of ")
        sleep(1)
        touch("About this video")
        sleep(3)
        picture("clips-about")
    }

    /// The server must have an album "Long beach" with five or more photos.
    func testPhotos() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Photos")
        sleep(4)
        picture("photos")
        app.swipeUp()
        sleep(2)
        picture("photos-down")
        app.swipeDown()
        app.swipeDown()
        touch("Albums")
        sleep(3)
        picture("albums")
        touch("Long beach, ")
        sleep(3)
        picture("album")
        touch("Photo of ")
        sleep(3)
        picture("photo")
        app.swipeLeft()
        sleep(2)
        picture("photo-next")
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        picture("photo-bare")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        touch("Slideshow")
        sleep(7)
        picture("photo-slides")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        touch("Back")
        sleep(1)
        picture("album-again")
    }

    /// A person uses an invitation, signs out and signs in again. The server at localhost:8668 must have an
    /// owner, and the variable `INVITE` must have the code of an invitation to the home. The variable
    /// `SERVER` can have a different address, for example `https://localhost:8790`.
    /// The server must have a tuner with five channels and a guide.
    func testTv() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("TV", whole: true)
        sleep(3)
        picture("now")
        touch("Guide")
        sleep(3)
        picture("guide")
        drag((0.8, 0.4), (0.3, 0.4))
        picture("guide-later")
        touch("The Lighthouse Keepers")
        sleep(2)
        picture("program")
        touch("Record the series")
        sleep(2)
        picture("series")
        touch("Cancel")
        sleep(1)
        touch("Back")
        sleep(1)
        touch("Recordings")
        sleep(2)
        picture("recordings")
        touch("On now")
        sleep(1)
        touch("Watch Harbour One HD")
        sleep(1)
        picture("tuning")
        sleep(14)
        picture("plays")
        app.tap()
        sleep(1)
        picture("controls")
        sleep(25)
        picture("later")
        touch("Close")
        sleep(3)
        picture("closed")
    }

    func testAccount() throws {
        let code = try XCTUnwrap(ProcessInfo.processInfo.environment["INVITE"])
        app.launch()
        touch("For example")
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost:8668") + "\n")
        touch("I have an invitation")
        sleep(1)
        picture("invited")
        app.typeText(code.lowercased() + "\n")
        sleep(1)
        app.typeText("Bo\n")
        sleep(1)
        app.typeText("a test shelf\n")
        XCTAssertTrue(part("Play").waitForExistence(timeout: 15))

        touch("You", whole: true)
        XCTAssertTrue(part("iPhone app").waitForExistence(timeout: 5))
        sleep(1)
        picture("account")
        touch("Sign out")
        touch("Connect")
        XCTAssertTrue(part("Sign in").waitForExistence(timeout: 10))
        sleep(1)
        app.typeText("bo\n")
        sleep(1)
        app.typeText("wrong\n")
        XCTAssertTrue(part("The name or the password is not correct.").waitForExistence(timeout: 10))
        sleep(1)
        picture("wrong")
        app.typeText("a test shelf\n")
        XCTAssertTrue(part("Play").waitForExistence(timeout: 15))

        // The player must also have the proof of the sign-in.
        touch("Play", whole: true)
        sleep(6)
        app.tap()
        XCTAssertTrue(part("Close").waitForExistence(timeout: 3))
        picture("private")
    }

    /// A person in a different home opens the link of an invitation, which is in the variable `LINK`. The phone reaches the
    /// server only over the meeting place in the link.
    func testInvited() throws {
        let link = try XCTUnwrap(ProcessInfo.processInfo.environment["LINK"])
        app.open(try XCTUnwrap(URL(string: link)))
        XCTAssertTrue(part("Invitation code").waitForExistence(timeout: 30))
        sleep(1)
        picture("link")
        app.typeText("Bo\n")
        sleep(1)
        app.typeText("a test shelf\n")
        XCTAssertTrue(part("Play").waitForExistence(timeout: 30))
        sleep(3)
        picture("link home")
        touch("Play", whole: true)
        sleep(8)
        app.tap()
        XCTAssertTrue(part("Close").waitForExistence(timeout: 3))
        picture("link film")
        press("Close Button")
        sleep(2)

        // The app finds the server again after a new start.
        app.terminate()
        app.launch()
        XCTAssertTrue(part("Play").waitForExistence(timeout: 30))
        sleep(2)
        picture("link again")
        touch("You", whole: true)
        sleep(2)
        picture("link account")
        // A link to a different server asks first.
        app.open(try XCTUnwrap(URL(string: "bloodshelf://join?at=\(String(repeating: "ab", count: 32))&code=K7QF29XMT4BW")))
        XCTAssertTrue(part("Use a different server?").waitForExistence(timeout: 10))
        sleep(1)
        picture("link other")
    }

    /// A person with the phone watches together with Ada, who uses the Mac app. They use the buttons of the player
    /// of Apple. The server must have the person Bo, and Ada must wait in a viewing: see `SHOTS_TOGETHER`.
    func testTogether() {
        app.launch()
        touch("For example")
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost:8676") + "\n")
        XCTAssertTrue(part("Sign in").waitForExistence(timeout: 10))
        sleep(1)
        app.typeText("bo\n")
        sleep(1)
        app.typeText("correct-horse\n")
        XCTAssertTrue(part("Watch with Ada").waitForExistence(timeout: 30))
        picture("someone")
        touch("Watch with Ada")
        sleep(2)
        picture("together-page")
        touch("Watch with Ada")
        sleep(10)
        picture("together")
        press("Play/Pause")
        sleep(5)
        picture("together-pause")
        press("Play/Pause")
        sleep(6)
        press("Skip Forward")
        sleep(8)
        picture("together-skip")
        press("Close Button")
        sleep(3)
    }

    /// A person on a different device says yes to the code of the phone. Then the phone says yes to a new
    /// device, whose code is in the variable `SHORT`. The server is the one of `testAccount`.
    func testShortCode() throws {
        let short = try XCTUnwrap(ProcessInfo.processInfo.environment["SHORT"])
        app.launch()
        touch("For example")
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost:8668") + "\n")
        touch("Sign in with another device")
        sleep(3)
        picture("code")
        XCTAssertTrue(part("Play").waitForExistence(timeout: 90))

        touch("You", whole: true)
        let add = part("Add a device")
        for _ in 0..<4 { if !add.exists || add.frame.maxY > app.frame.maxY - 40 { drag((0.5, 0.8), (0.5, 0.3)) } }
        picture("devices")
        touch("Add a device")
        sleep(1)
        app.typeText(short.lowercased() + "\n")
        XCTAssertTrue(part("Is this your device?").waitForExistence(timeout: 10))
        sleep(1)
        picture("ask")
        touch("Sign it in")
        sleep(3)
        picture("added")
    }

    /// The server must run with `--demo`.
    func testLater() {
        app.launch()
        touch("For example")
        sleep(1)
        app.typeText((ProcessInfo.processInfo.environment["SERVER"] ?? "localhost") + "\n")
        touch("Library", whole: true)
        sleep(1)
        touch("Glass Harbour")
        touch("Save for later", whole: true)
        XCTAssertTrue(part("Saved for later.").waitForExistence(timeout: 5))
        sleep(1)
        picture("later saved")
        touch("Saved", whole: true)
        XCTAssertTrue(part("Not saved for later any more.").waitForExistence(timeout: 5))
        touch("Save for later", whole: true)
        sleep(1)
        touch("Back", whole: true)
        touch("Tonight", whole: true)
        touch("Saved for later", whole: true)
        sleep(2)
        picture("later shelf")
    }
}

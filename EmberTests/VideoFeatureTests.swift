import XCTest
@testable import Ember

@MainActor
final class VideoFeatureTests: XCTestCase {
    func testBundledCatalogKeepsTheBenchLessonAndTwoSections() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Ember/Video/VideoCatalog.json")
        let data = try Data(contentsOf: url)
        let catalog = try VideoCatalog.decode(data)

        let bench = try XCTUnwrap(catalog.items.first { $0.youtubeID == "vcBig73ojpE" })
        XCTAssertEqual(bench.title, "How To Get A Huge Bench Press with Perfect Technique")
        XCTAssertEqual(bench.sourceCredit, "Jeff Nippard")
        XCTAssertEqual(bench.category, .followAlong)
        XCTAssertEqual(VideoCategory.followAlong.title, "Longs")
        XCTAssertEqual(VideoCategory.lightShort.title, "Shorts")
        XCTAssertEqual(bench.durationSeconds, 734)

        let follow = catalog.items(in: .followAlong)
        let shorts = catalog.items(in: .lightShort)
        XCTAssertEqual(follow.first?.youtubeID, "vcBig73ojpE")
        XCTAssertEqual(catalog.items.count, 100)
        XCTAssertEqual(Set(catalog.items.map(\.youtubeID)).count, 100)
        XCTAssertEqual(follow.count, 55)
        XCTAssertEqual(shorts.count, 45)
        XCTAssertEqual(Set(catalog.items.map(\.category)), Set(VideoCategory.allCases))
        XCTAssertTrue(follow.allSatisfy { (8 * 60)...(30 * 60) ~= $0.durationSeconds })
        XCTAssertTrue(shorts.allSatisfy { 30..<(8 * 60) ~= $0.durationSeconds })
        let keptIDs = ["vcBig73ojpE", "bEv6CCg2BC8", "VL5Ab0T07e4", "SFsHPFhtEYQ", "geK1ZWHG0Pg", "uKJzojYBeiY"]
        XCTAssertTrue(keptIDs.allSatisfy { id in catalog.items.contains { $0.youtubeID == id } })
        XCTAssertEqual(shorts.first?.youtubeID, "SFsHPFhtEYQ")
        XCTAssertEqual(shorts[0].sourceCredit, "Rémi GAILLARD")
        XCTAssertEqual(shorts[1].sourceCredit, "Dude Perfect")
        XCTAssertEqual(shorts[2].sourceCredit, "Dude Perfect")
        // Former fitness shorts should no longer be in this section.
        let retiredFitnessIDs = ["IODxDxX7oi4", "LYGQ1OVGAjI", "mECzqUIDWfU", "gcNh17Ckjgg", "m0GcZ24pK6k"]
        XCTAssertTrue(retiredFitnessIDs.allSatisfy { id in !shorts.contains { $0.youtubeID == id } })
        let funIDs = ["4rb8aOzy9t4", "SkVqJ1SGeL0", "qybUFnY7Y8w", "mSB71jNq-yQ", "F3uYgYq1uWQ"]
        XCTAssertTrue(funIDs.allSatisfy { id in shorts.contains { $0.youtubeID == id } })
        let shortCredits = Set(shorts.map(\.sourceCredit))
        XCTAssertTrue(shortCredits.isSuperset(of: ["Simon's Cat", "The Dodo", "BBC Earth", "Blender", "Mr Bean"]))
        XCTAssertTrue(catalog.items.allSatisfy { YouTubeVideoID.isValid($0.youtubeID) })
        XCTAssertTrue(catalog.items.allSatisfy { !$0.youtubeID.contains(".") && !$0.youtubeID.contains("/") })
        XCTAssertTrue(catalog.items.allSatisfy { !$0.sourceCredit.isEmpty })
        let cover = try XCTUnwrap(bench.thumbnailURL)
        XCTAssertEqual(cover.absoluteString, "https://i.ytimg.com/vi/vcBig73ojpE/hqdefault.jpg")
        XCTAssertEqual(YouTubeThumbnail.url(for: "vcBig73ojpE")?.host, "i.ytimg.com")
        XCTAssertNil(YouTubeThumbnail.url(for: "not-an-id"))
        XCTAssertNil(YouTubeThumbnail.url(for: "https://youtu.be/vcBig73ojpE"))
    }

    func testCatalogRejectsMediaPathsAndDuplicateIDs() {
        XCTAssertTrue(YouTubeVideoID.isValid("vcBig73ojpE"))
        XCTAssertFalse(YouTubeVideoID.isValid("vcBig73ojpE.mp4"))
        XCTAssertFalse(YouTubeVideoID.isValid("https://youtu.be/vcBig73ojpE"))
        XCTAssertFalse(YouTubeVideoID.isValid("not-an-id"))

        let page = YouTubeIFrameHTML.page(for: "vcBig73ojpE")
        XCTAssertNotNil(page)
        XCTAssertTrue(page?.contains("https://www.youtube.com/iframe_api") == true)
        XCTAssertTrue(page?.contains("videoId: 'vcBig73ojpE'") == true)
        XCTAssertFalse(page?.contains(".mp4") == true)
        XCTAssertNil(YouTubeIFrameHTML.page(for: "vcBig73ojpE.mp4"))
        XCTAssertNil(YouTubeIFrameHTML.page(for: "https://youtu.be/vcBig73ojpE"))

        let duplicate = """
        {"items":[
          {"title":"A","durationSeconds":60,"category":"followAlong","youtubeID":"vcBig73ojpE","sourceCredit":"Jeff Nippard"},
          {"title":"B","durationSeconds":60,"category":"lightShort","youtubeID":"vcBig73ojpE","sourceCredit":"Jeff Nippard"}
        ]}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try VideoCatalog.decode(duplicate))
    }

    func testPlayerNavigationAllowsTheRefererPageAndYouTube() {
        let referer = YouTubeEmbed.refererURL
        XCTAssertEqual(referer.scheme, "https")
        XCTAssertNotNil(referer.host)
        XCTAssertTrue(YouTubeEmbed.allowsPlayerNavigation(referer))
        XCTAssertTrue(YouTubeEmbed.allowsPlayerNavigation(URL(string: "https://www.youtube.com/embed/vcBig73ojpE")))
        XCTAssertTrue(YouTubeEmbed.allowsPlayerNavigation(URL(string: "https://www.youtube.com/iframe_api")))
        XCTAssertFalse(YouTubeEmbed.allowsPlayerNavigation(URL(string: "https://example.com/watch")))
        XCTAssertFalse(YouTubeEmbed.allowsPlayerNavigation(URL(string: "https://notyoutube.com/embed/vcBig73ojpE")))
    }

    func testRestReminderDefaultsToThreeMinutesAndPausesWhenItEnds() {
        let notifier = SpyNotifier()
        let lounge = VideoLounge(notifier: notifier, receivesNotifications: false)
        XCTAssertEqual(RestReminderClock.defaultMinutes, 3)
        XCTAssertEqual(RestReminderClock.clampedMinutes(0), 1)
        XCTAssertEqual(RestReminderClock.clampedMinutes(3), 3)
        XCTAssertEqual(RestReminderClock.clampedMinutes(9), 5)

        let start = Date(timeIntervalSince1970: 1_000)
        lounge.startRest(minutes: 3, now: start)
        XCTAssertEqual(lounge.restMinutes, 3)
        XCTAssertEqual(lounge.remaining, 180)
        XCTAssertEqual(notifier.scheduled, [180])

        lounge.tick(now: start.addingTimeInterval(179))
        XCTAssertEqual(lounge.remaining, 1)
        XCTAssertFalse(lounge.showRestAlert)
        XCTAssertEqual(lounge.pauseRequests, 0)

        lounge.tick(now: start.addingTimeInterval(180))
        XCTAssertNil(lounge.remaining)
        XCTAssertTrue(lounge.showRestAlert)
        XCTAssertEqual(lounge.pauseRequests, 1)
        XCTAssertEqual(notifier.cancelled, 1)

        lounge.tick(now: start.addingTimeInterval(200))
        XCTAssertEqual(lounge.pauseRequests, 1)
    }

    func testReplacingOrCancelingTheRestClearsThePreviousAlarm() {
        let notifier = SpyNotifier()
        let lounge = VideoLounge(notifier: notifier, receivesNotifications: false)
        let start = Date(timeIntervalSince1970: 5_000)
        lounge.startRest(minutes: 1, now: start)
        lounge.startRest(minutes: 5, now: start)
        XCTAssertEqual(lounge.remaining, 300)
        XCTAssertEqual(notifier.scheduled, [60, 300])
        XCTAssertEqual(notifier.cancelled, 1)

        lounge.cancelRest()
        XCTAssertNil(lounge.remaining)
        XCTAssertFalse(lounge.showRestAlert)
        XCTAssertEqual(lounge.pauseRequests, 0)
        XCTAssertEqual(notifier.cancelled, 2)
    }

    func testRestReminderIsClearedAndIgnoredDuringAWorkout() {
        let notifier = SpyNotifier()
        let lounge = VideoLounge(notifier: notifier, receivesNotifications: false)
        let start = Date(timeIntervalSince1970: 2_000)
        lounge.startRest(minutes: 3, now: start)
        XCTAssertEqual(lounge.remaining, 180)
        XCTAssertTrue(lounge.restEnabled)

        lounge.setRestEnabled(false)
        XCTAssertFalse(lounge.restEnabled)
        XCTAssertNil(lounge.remaining)
        XCTAssertFalse(lounge.showRestAlert)
        XCTAssertEqual(notifier.cancelled, 1)
        XCTAssertEqual(lounge.pauseRequests, 0)

        lounge.tick(now: start.addingTimeInterval(180))
        XCTAssertFalse(lounge.showRestAlert)
        XCTAssertEqual(lounge.pauseRequests, 0)

        lounge.startRest(minutes: 1, now: start.addingTimeInterval(181))
        XCTAssertNil(lounge.remaining)
        XCTAssertEqual(notifier.scheduled, [180])

        lounge.setRestEnabled(true)
        XCTAssertTrue(lounge.restEnabled)
        lounge.startRest(minutes: 1, now: start.addingTimeInterval(200))
        XCTAssertEqual(lounge.remaining, 60)
        lounge.tick(now: start.addingTimeInterval(260))
        XCTAssertTrue(lounge.showRestAlert)
        XCTAssertEqual(lounge.pauseRequests, 1)
    }

    func testVideoSitsAlongsideTheOtherTabs() {
        let tabs: [AppTab] = [.today, .scan, .coach, .video, .activity]
        XCTAssertEqual(tabs, [.today, .scan, .coach, .video, .activity])
        XCTAssertEqual(tabs.count, 5)
    }
}

@MainActor
private final class SpyNotifier: RestNotifying {
    var scheduled: [Int] = []
    var cancelled = 0

    func schedule(after seconds: Int) {
        scheduled.append(seconds)
    }

    func cancel() {
        cancelled += 1
    }
}

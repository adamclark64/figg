import FiggAudio
import Foundation
import Testing

@Suite struct MeetingDetectorTests {
    let t0 = Date(timeIntervalSince1970: 1_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    @Test func promptsAfterStartDelayOnce() {
        var d = MeetingDetector(startDelay: 3)
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(0)) == nil)
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(2)) == nil)
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(3)) == .started(app: "us.zoom.xos"))
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(10)) == nil)  // "not now" sticks
    }

    @Test func blipsDoNotPrompt() {
        var d = MeetingDetector(startDelay: 3)
        _ = d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(0))
        _ = d.update(apps: [], isRecording: false, now: at(2))
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(4)) == nil)  // timer restarted
    }

    @Test func offersAgainAfterAppReleasesMic() {
        var d = MeetingDetector(startDelay: 3)
        _ = d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(0))
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(3)) != nil)
        _ = d.update(apps: [], isRecording: false, now: at(5))
        _ = d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(60))
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: false, now: at(63)) == .started(app: "us.zoom.xos"))
    }

    @Test func ignoresDictationAndFigg() {
        var d = MeetingDetector(startDelay: 3)
        let noise: Set<String> = ["com.FluidApp.app", "com.apple.CoreSpeech", "dev.adamclark.figg", "dev.adamclark.figg.dev"]
        _ = d.update(apps: noise, isRecording: false, now: at(0))
        #expect(d.update(apps: noise, isRecording: false, now: at(30)) == nil)
    }

    @Test func noPromptWhileRecording() {
        var d = MeetingDetector(startDelay: 3)
        _ = d.update(apps: ["com.microsoft.teams2"], isRecording: true, now: at(0))
        #expect(d.update(apps: ["com.microsoft.teams2"], isRecording: true, now: at(10)) == nil)
    }

    @Test func endsWhenMeetingAppReleasesMic() {
        var d = MeetingDetector(startDelay: 3, endDelay: 10)
        _ = d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(0))
        _ = d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(30))
        #expect(d.update(apps: [], isRecording: true, now: at(35)) == nil)
        #expect(d.update(apps: [], isRecording: true, now: at(40)) == .ended(app: "us.zoom.xos", canAutoStop: false))
        #expect(d.update(apps: [], isRecording: true, now: at(50)) == nil)  // once
    }

    @Test func briefMicDropDoesNotEnd() {
        var d = MeetingDetector(endDelay: 10)
        _ = d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(0))
        _ = d.update(apps: [], isRecording: true, now: at(5))
        _ = d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(8))
        #expect(d.update(apps: [], isRecording: true, now: at(15)) == nil)
    }

    @Test func browserHelpersMapToBrowser() {
        #expect(MeetingDetector.parentBundleID("com.google.Chrome.helper") == "com.google.Chrome")
        #expect(MeetingDetector.parentBundleID("com.microsoft.edgemac.helper.renderer") == "com.microsoft.edgemac")
        #expect(MeetingDetector.parentBundleID("us.zoom.xos") == "us.zoom.xos")
    }
}

@Suite struct MeetingDetectorPauseTests {
    let t0 = Date(timeIntervalSince1970: 1_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    @Test func noEndOfferWhilePausedAndAFreshDelayAfterResume() {
        var d = MeetingDetector(startDelay: 3, endDelay: 10)
        _ = d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(0))
        // Zoom lets go of the mic during the break: nothing is offered.
        #expect(d.update(apps: [], isRecording: true, isPaused: true, now: at(5)) == nil)
        #expect(d.update(apps: [], isRecording: true, isPaused: true, now: at(120)) == nil)
        // Resumed: Zoom gets the usual delay to come back.
        #expect(d.update(apps: [], isRecording: true, now: at(125)) == nil)
        #expect(d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(128)) == nil)
        #expect(d.update(apps: [], isRecording: true, now: at(135)) == nil)
        #expect(d.update(apps: [], isRecording: true, now: at(138)) == .ended(app: "us.zoom.xos", canAutoStop: false))
    }

    @Test func noNewMeetingOfferedWhilePaused() {
        var d = MeetingDetector(startDelay: 3)
        _ = d.update(apps: ["us.zoom.xos"], isRecording: true, now: at(0))
        #expect(d.update(apps: ["us.zoom.xos", "com.microsoft.teams2"], isRecording: true, isPaused: true, now: at(1)) == nil)
        #expect(d.update(apps: ["us.zoom.xos", "com.microsoft.teams2"], isRecording: true, isPaused: true, now: at(30)) == nil)
    }
}

@Suite struct MeetingDetectorAutoStopTests {
    let zoom = "us.zoom.xos"
    let t0 = Date(timeIntervalSince1970: 1_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    @Test func aRealCallCanStopByItself() {
        var d = MeetingDetector(endDelay: 10, autoStopAfter: 60)
        _ = d.update(apps: [zoom], isRecording: true, now: at(0))
        _ = d.update(apps: [zoom], isRecording: true, now: at(28))
        _ = d.update(apps: [], isRecording: true, now: at(30))  // a short drop does not break the call
        _ = d.update(apps: [zoom], isRecording: true, now: at(35))
        _ = d.update(apps: [zoom], isRecording: true, now: at(60))
        #expect(d.update(apps: [], isRecording: true, now: at(70)) == .ended(app: zoom, canAutoStop: true))
    }

    /// Two voice messages during a meeting in a room, minutes apart.
    @Test func briefMicUseOnlyOffers() {
        var d = MeetingDetector(endDelay: 10, autoStopAfter: 60)
        _ = d.update(apps: ["chat"], isRecording: true, now: at(0))
        #expect(d.update(apps: [], isRecording: true, now: at(10)) == .ended(app: "chat", canAutoStop: false))
        #expect(d.update(apps: ["chat"], isRecording: true, now: at(300)) == .returned(app: "chat"))
        #expect(d.update(apps: [], isRecording: true, now: at(310)) == .ended(app: "chat", canAutoStop: false))
    }

    @Test func anotherAppOnTheMicOnlyOffers() {
        var d = MeetingDetector(endDelay: 10, autoStopAfter: 60)
        _ = d.update(apps: [zoom], isRecording: true, now: at(0))
        _ = d.update(apps: [zoom, "other"], isRecording: true, now: at(90))
        #expect(d.update(apps: ["other"], isRecording: true, now: at(100)) == .ended(app: zoom, canAutoStop: false))
    }

    @Test func resumingWithoutTheAppOnlyOffers() {
        var d = MeetingDetector(endDelay: 10, autoStopAfter: 60)
        _ = d.update(apps: [zoom], isRecording: true, now: at(0))
        _ = d.update(apps: [zoom], isRecording: true, now: at(600))
        _ = d.update(apps: [], isRecording: true, isPaused: true, now: at(610))
        #expect(d.update(apps: [], isRecording: true, now: at(620)) == .ended(app: zoom, canAutoStop: false))
    }

    @Test func rejoiningIsReportedOnceAndCanEndAgain() {
        var d = MeetingDetector(endDelay: 10, autoStopAfter: 60)
        _ = d.update(apps: [zoom], isRecording: true, now: at(0))
        _ = d.update(apps: [zoom], isRecording: true, now: at(100))
        #expect(d.update(apps: [], isRecording: true, now: at(110)) == .ended(app: zoom, canAutoStop: true))
        #expect(d.update(apps: [zoom], isRecording: true, now: at(115)) == .returned(app: zoom))
        #expect(d.update(apps: [zoom], isRecording: true, now: at(200)) == nil)
        #expect(d.update(apps: [], isRecording: true, now: at(210)) == .ended(app: zoom, canAutoStop: true))
    }
}

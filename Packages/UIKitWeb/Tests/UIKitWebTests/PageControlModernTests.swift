// UIPageControl's later members (Controls/MoreControls.swift): the background styles' platter
// and the interaction state, iOS 16's directions, and the progress shown in the current
// indicator, set by hand or by a timer on the frame clock. Modelled on Apple's documentation,
// not measured on a device.
import Testing
@testable import UIKitWebCore
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@MainActor private final class ProgressLog: UIPageControlTimerProgressDelegate {
    var visibility = 0, running: [Bool] = []
    var initial: Float = 0
    var refuse: Int?
    func pageControlProgress(_ progress: UIPageControlProgress, initialProgressForPage page: Int) -> Float { initial }
    func pageControlProgressVisibilityDidChange(_ progress: UIPageControlProgress) { visibility += 1 }
    func pageControlTimerProgressDidChange(_ progress: UIPageControlTimerProgress) { running.append(progress.isRunning) }
    func pageControlTimerProgress(_ progress: UIPageControlTimerProgress, shouldAdvanceToPage page: Int) -> Bool { page != refuse }
}

@Suite(.serialized) @MainActor struct PageControlModernTests {
    private func host(_ pages: UIPageControl) -> UIKitScene {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        pages.sizeToFit()
        pages.frame.origin = CGPoint(x: 16, y: 16)
        window.addSubview(pages)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 200))
        return scene
    }

    private func platters(_ scene: UIKitScene) -> Int {
        scene.render(scale: 2, background: false).commands.filter { if case .fillRRect(_, let r, _) = $0 { return r == 13 } else { return false } }.count
    }

    @Test func thePlatterFollowsTheBackgroundStyleAndTheFinger() {
        let pages = UIPageControl()
        pages.numberOfPages = 4
        let scene = host(pages)
        let frame = pages.frame
        #expect(pages.backgroundStyle == .automatic && pages.interactionState == .none && platters(scene) == 0)
        scene.pointerDown(at: CGPoint(x: frame.minX + 5, y: frame.midY), type: .touch, time: 0)
        #expect(pages.interactionState == .discrete && platters(scene) == 1)
        scene.pointerMoved(to: CGPoint(x: frame.maxX - 2, y: frame.midY), time: 0.1)
        #expect(pages.interactionState == .continuous)
        scene.pointerUp(at: CGPoint(x: frame.maxX - 2, y: frame.midY), time: 0.2)
        #expect(pages.interactionState == .none && platters(scene) == 0)
        pages.backgroundStyle = .prominent
        #expect(platters(scene) == 1)
        pages.backgroundStyle = .minimal
        scene.pointerDown(at: CGPoint(x: frame.minX + 5, y: frame.midY), type: .touch, time: 1)
        #expect(platters(scene) == 0)
        scene.pointerUp(at: CGPoint(x: frame.minX + 5, y: frame.midY), time: 1.1)
        scene.removeAllWindows()
    }

    @Test func directionsLayTheDotsOut() {
        let pages = UIPageControl()
        pages.numberOfPages = 4
        #expect(pages.direction == .natural && pages.size(forNumberOfPages: 4) == CGSize(width: 92, height: 26))
        pages.direction = .topToBottom
        #expect(pages.size(forNumberOfPages: 4) == CGSize(width: 26, height: 92))
        #expect(pages.dotFrame(forPage: 0) == CGRect(x: 8, y: 14, width: 10, height: 10))
        pages.direction = .bottomToTop
        #expect(pages.dotFrame(forPage: 0) == CGRect(x: 8, y: 68, width: 10, height: 10))
        pages.direction = .rightToLeft
        #expect(pages.dotFrame(forPage: 0) == CGRect(x: 68, y: 8, width: 10, height: 10))
        pages.direction = .natural
        pages.semanticContentAttribute = .forceRightToLeft
        #expect(pages.dotFrame(forPage: 0).minX == 68, "natural follows a right-to-left layout")

        // A tap on a vertical control's lower half goes forward; reversed, back.
        let vertical = UIPageControl()
        vertical.numberOfPages = 4
        vertical.currentPage = 1
        vertical.direction = .topToBottom
        let scene = host(vertical)
        let frame = vertical.frame
        #expect(frame.size == CGSize(width: 26, height: 92))
        scene.pointerDown(at: CGPoint(x: frame.midX, y: frame.maxY - 5), type: .touch, time: 0)
        scene.pointerUp(at: CGPoint(x: frame.midX, y: frame.maxY - 5), time: 0.1)
        #expect(vertical.currentPage == 2)
        vertical.direction = .bottomToTop
        scene.pointerDown(at: CGPoint(x: frame.midX, y: frame.maxY - 5), type: .touch, time: 1)
        scene.pointerUp(at: CGPoint(x: frame.midX, y: frame.maxY - 5), time: 1.1)
        #expect(vertical.currentPage == 1)
        scene.removeAllWindows()
    }

    @Test func progressFillsTheCurrentIndicator() {
        let pages = UIPageControl()
        pages.numberOfPages = 3
        let log = ProgressLog()
        let progress = UIPageControlProgress()
        progress.delegate = log
        pages.progress = progress
        let scene = host(pages)
        #expect(!progress.isProgressVisible)
        progress.currentProgress = 0.5
        #expect(progress.isProgressVisible && log.visibility == 1)
        let commands = scene.render(scale: 2, background: false).commands
        #expect(commands.contains { if case .clipRect(let r) = $0 { return abs(r.width - 5) < 0.01 } else { return false } }, "half of the 10 pt dot")
        progress.currentProgress = 2
        #expect(progress.currentProgress == 1)
        // A new page starts from where the delegate says.
        log.initial = 0.25
        pages.currentPage = 1
        #expect(progress.currentProgress == 0.25)
        log.initial = 0
        pages.currentPage = 2
        #expect(progress.currentProgress == 0 && !progress.isProgressVisible && log.visibility == 2)
        scene.removeAllWindows()
    }

    @Test func aTimerMovesThroughThePages() {
        let pages = UIPageControl()
        pages.numberOfPages = 3
        var changes: [Int] = []
        pages.addAction(UIAction { _ in changes.append(pages.currentPage) }, for: .valueChanged)
        let timer = UIPageControlTimerProgress(preferredDuration: 1)
        let log = ProgressLog()
        timer.delegate = log
        timer.setDuration(2, forPage: 1)
        #expect(timer.duration(forPage: 1) == 2 && timer.duration(forPage: 0) == 1)
        pages.progress = timer
        let scene = host(pages)
        timer.resumeTimer()
        #expect(timer.isRunning && log.running == [true])
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(timer.currentProgress - 0.5) < 0.01 && pages.currentPage == 0)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(pages.currentPage == 1 && changes == [1] && timer.currentProgress == 0)
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs(timer.currentProgress - 0.5) < 0.01, "page 1 lasts 2 s")
        timer.pauseTimer()
        _ = scene.advanceFrame(elapsed: 5)
        #expect(pages.currentPage == 1 && log.running == [true, false])
        timer.resumeTimer()
        _ = scene.advanceFrame(elapsed: 1.1)
        _ = scene.advanceFrame(elapsed: 1.1)
        // After the last page it stops, full, unless it starts over.
        #expect(pages.currentPage == 2 && changes == [1, 2])
        _ = scene.advanceFrame(elapsed: 1.1)
        #expect(!timer.isRunning && timer.currentProgress == 1 && pages.currentPage == 2)
        timer.resetsToInitialPageAfterEnd = true
        timer.currentProgress = 0
        log.refuse = 0
        timer.resumeTimer()
        _ = scene.advanceFrame(elapsed: 1.1)
        #expect(pages.currentPage == 2 && timer.currentProgress == 0, "the delegate kept it from starting over")
        log.refuse = nil
        _ = scene.advanceFrame(elapsed: 1.1)
        #expect(pages.currentPage == 0 && changes == [1, 2, 0])
        timer.pauseTimer()
        scene.removeAllWindows()
    }
}

// PencilKit (Sources/PencilKit): a canvas in a window draws a stroke where the pointer drags,
// paints it, tells its delegate, erases what an eraser crosses, ignores fingers when only a
// pen may draw, and undoes a stroke as one step; a drawing saves to data and reads back.
import Testing
import PencilKit
import WebGraphics

@Suite @MainActor struct PencilKitTests {
    final class Listener: NSObject, PKCanvasViewDelegate {
        var changes = 0
        var began = 0
        var ended = 0
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { changes += 1 }
        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) { began += 1 }
        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) { ended += 1 }
    }

    /// A canvas filling a 300 × 300 window.
    private func canvas() -> (PKCanvasView, UIWindow) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 300, height: 300), scale: 2)
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.rootViewController = controller
        let canvas = PKCanvasView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        controller.view.addSubview(canvas)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 300, height: 300))
        return (canvas, window)
    }

    private func drag(_ points: [CGPoint], type: PointerType = .touch, start: Double = 0) {
        let scene = UIKitScene.shared
        guard let first = points.first, let last = points.last else { return }
        scene.pointerDown(at: first, type: type, time: start)
        var time = start
        for point in points.dropFirst() {
            time += 0.05
            scene.pointerMoved(to: point, time: time)
        }
        scene.pointerUp(at: last, time: time + 0.05)
    }

    private func strokesPainted() -> Int {
        UIKitScene.shared.layout(in: CGSize(width: 300, height: 300))
        return UIKitScene.shared.render(scale: 2, background: false).commands.filter { command in
            if case .strokePath = command { return true }
            return false
        }.count
    }

    @Test func aDragDrawsAStrokeThatPaintsAndTellsTheDelegate() {
        let (canvas, _) = canvas()
        let listener = Listener()
        canvas.delegate = listener
        canvas.tool = PKInkingTool(.pen, color: .red, width: 6)
        let before = strokesPainted()
        drag([CGPoint(x: 50, y: 50), CGPoint(x: 100, y: 60), CGPoint(x: 150, y: 80)])

        #expect(canvas.drawing.strokes.count == 1)
        let stroke = canvas.drawing.strokes[0]
        #expect(stroke.ink.inkType == .pen)
        #expect(stroke.path.count == 3)
        #expect(stroke.path.first?.location == CGPoint(x: 50, y: 50))
        #expect(stroke.path.last?.location == CGPoint(x: 150, y: 80))
        #expect(stroke.path.first?.size == CGSize(width: 6, height: 6))
        #expect(abs(stroke.renderBounds.minX - 47) < 0.01 && abs(stroke.renderBounds.maxX - 153) < 0.01)
        #expect(listener.changes == 1 && listener.began == 1 && listener.ended == 1)
        #expect(strokesPainted() == before + 1)
        #expect(canvas.contentOffset == .zero)
    }

    @Test func theEraserRemovesOnlyTheStrokesItCrosses() {
        let (canvas, _) = canvas()
        let ink = PKInk(.pencil, color: .blue)
        func line(y: CGFloat) -> PKStroke {
            let points = [CGPoint(x: 20, y: y), CGPoint(x: 280, y: y)].map {
                PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 4, height: 4), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            return PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: Date()))
        }
        canvas.drawing = PKDrawing(strokes: [line(y: 100), line(y: 200)])
        canvas.tool = PKEraserTool(.vector)
        drag([CGPoint(x: 150, y: 60), CGPoint(x: 150, y: 120), CGPoint(x: 150, y: 140)])
        #expect(canvas.drawing.strokes.count == 1)
        #expect(canvas.drawing.strokes.first?.path.first?.location.y == 200)
    }

    // SwiftUIExperiments' drawing workspace erases with PKEraserTool(.bitmap, width: 24).
    @Test func aBitmapEraserCutsOnlyWhatItCrossesAndUndoesWhole() throws {
        let (canvas, _) = canvas()
        let undo = try #require(canvas.undoManager)
        undo.groupsByEvent = false
        undo.removeAllActions()
        let points = [CGPoint(x: 20, y: 100), CGPoint(x: 280, y: 100)].map {
            PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 4, height: 4), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let line = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date()))
        canvas.drawing = PKDrawing(strokes: [line])
        canvas.tool = PKEraserTool(.bitmap, width: 24)
        undo.beginUndoGrouping()
        drag([CGPoint(x: 150, y: 64), CGPoint(x: 150, y: 100), CGPoint(x: 150, y: 136)])
        undo.endUndoGrouping()

        // The 24-point circle at (150, 100) cuts the line from x 138 to 162.
        let pieces = canvas.drawing.strokes
        #expect(pieces.count == 2)
        #expect(pieces.first?.path.first?.location == CGPoint(x: 20, y: 100))
        #expect(pieces.first.map { abs($0.path[$0.path.count - 1].location.x - 138) < 0.01 } == true)
        #expect(pieces.last.map { abs($0.path[0].location.x - 162) < 0.01 } == true)
        #expect(pieces.last?.path.last?.location == CGPoint(x: 280, y: 100))
        #expect(pieces.allSatisfy { $0.ink.inkType == .pen && $0.path.allSatisfy { $0.location.y == 100 } })

        undo.undo()
        #expect(canvas.drawing.strokes == [line])

        // A vector eraser takes the whole line.
        canvas.tool = PKEraserTool(.vector)
        undo.beginUndoGrouping()
        drag([CGPoint(x: 150, y: 60), CGPoint(x: 150, y: 140)], start: 2)
        undo.endUndoGrouping()
        #expect(canvas.drawing.strokes.isEmpty)
        undo.groupsByEvent = true
    }

    @Test func aPencilOnlyCanvasIgnoresFingersButTakesAPen() {
        let (canvas, _) = canvas()
        canvas.drawingPolicy = .pencilOnly
        #expect(!canvas.allowsFingerDrawing)
        drag([CGPoint(x: 50, y: 50), CGPoint(x: 120, y: 90)])
        #expect(canvas.drawing.strokes.isEmpty)
        drag([CGPoint(x: 50, y: 50), CGPoint(x: 120, y: 90)], type: .pen, start: 2)
        #expect(canvas.drawing.strokes.count == 1)
    }

    @Test func aStrokeUndoesAndRedoesAsOneStep() throws {
        let (canvas, _) = canvas()
        let undo = try #require(canvas.undoManager)
        undo.groupsByEvent = false
        undo.removeAllActions()
        undo.beginUndoGrouping()
        drag([CGPoint(x: 40, y: 40), CGPoint(x: 90, y: 40), CGPoint(x: 140, y: 40)])
        undo.endUndoGrouping()
        #expect(canvas.drawing.strokes.count == 1)
        #expect(undo.canUndo)
        undo.undo()
        #expect(canvas.drawing.strokes.isEmpty)
        undo.redo()
        #expect(canvas.drawing.strokes.count == 1)
        undo.removeAllActions()
        undo.groupsByEvent = true
    }

    @Test func aDrawingSavesToDataAndReadsBack() throws {
        let points = [CGPoint(x: 10, y: 20), CGPoint(x: 30, y: 25)].enumerated().map { index, location in
            PKStrokePoint(location: location, timeOffset: Double(index) / 10, size: CGSize(width: 15, height: 15), opacity: 1, force: 1, azimuth: 0, altitude: 1)
        }
        let stroke = PKStroke(ink: PKInk(.marker, color: UIColor(red: 1, green: 0.5, blue: 0, alpha: 1)),
                              path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSinceReferenceDate: 1000)),
                              transform: CGAffineTransform(translationX: 5, y: 0))
        let drawing = PKDrawing(strokes: [stroke])
        let copy = try PKDrawing(data: drawing.dataRepresentation())
        #expect(copy == drawing)
        #expect(copy.strokes[0].transform.tx == 5)
        #expect(abs(drawing.bounds.minX - 7.5) < 0.01 && abs(drawing.bounds.maxX - 42.5) < 0.01)
        #expect(PKDrawing().bounds == .zero)
        #expect(throws: (any Error).self) { try PKDrawing(data: Data()) }
    }

    @Test func toolsKeepTheirWidthsWithinTheirInksRange() {
        #expect(PKInkingTool(.marker, color: .black, width: 1).width == PKInkingTool.minimumWidth(forInkType: .marker))
        #expect(PKInkingTool(.pen, color: .black, width: 500).width == PKInkingTool.maximumWidth(forInkType: .pen))
        #expect(PKInkingTool(.pencil).width == PKInk.InkType.pencil.defaultWidth)
        #expect(PKEraserTool(.bitmap, width: 20).width == 20)
        #expect(PKEraserTool(.vector).eraserType == .vector)
        #expect(PKInk(.pen, color: .red) == PKInk(.pen, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1)))
    }
}

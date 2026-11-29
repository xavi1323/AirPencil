import SwiftUI
import UIKit

struct PencilTelemetry: Equatable {
    var isPencil = false
    var force: CGFloat = 0
    var maxForce: CGFloat = 0
    var altitudeDegrees: CGFloat = 0
    var azimuthDegrees: CGFloat = 0
    var touchCount: Int = 0
}

struct PencilCanvasView: UIViewRepresentable {
    @Binding var telemetry: PencilTelemetry
    @Binding var clearToken: Int

    func makeUIView(context: Context) -> PencilDrawingUIView {
        let view = PencilDrawingUIView()
        view.onTelemetry = { t in
            Task { @MainActor in telemetry = t }
        }
        return view
    }

    func updateUIView(_ uiView: PencilDrawingUIView, context: Context) {
        if uiView.lastClearToken != clearToken {
            uiView.lastClearToken = clearToken
            uiView.clear()
        }
    }
}

final class PencilDrawingUIView: UIView {
    var onTelemetry: ((PencilTelemetry) -> Void)?
    var lastClearToken = 0
    private var strokes: [[(CGPoint, CGFloat)]] = []
    private var currentStroke: [(CGPoint, CGFloat)] = []
    private var touchCount = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        isMultipleTouchEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func clear() {
        strokes.removeAll()
        currentStroke.removeAll()
        touchCount = 0
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        currentStroke = []
        record(touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        record(touch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if !currentStroke.isEmpty {
            strokes.append(currentStroke)
            currentStroke = []
        }
        setNeedsDisplay()
    }

    private func record(_ touch: UITouch, event: UIEvent?) {
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        for t in coalesced {
            let p = t.location(in: self)
            let w = t.type == .pencil ? max(1.5, t.force * 3.0) : 2.5
            currentStroke.append((p, w))
            touchCount += 1
        }
        let altDeg = touch.altitudeAngle * 180 / .pi
        let azDeg = touch.azimuthAngle(in: self) * 180 / .pi
        onTelemetry?(PencilTelemetry(
            isPencil: touch.type == .pencil,
            force: touch.force,
            maxForce: touch.maximumPossibleForce,
            altitudeDegrees: altDeg,
            azimuthDegrees: azDeg,
            touchCount: touchCount
        ))
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        UIColor.label.setStroke()
        for stroke in strokes + [currentStroke] {
            guard stroke.count > 1 else { continue }
            for i in 1..<stroke.count {
                ctx.setLineWidth(stroke[i].1)
                ctx.beginPath()
                ctx.move(to: stroke[i - 1].0)
                ctx.addLine(to: stroke[i].0)
                ctx.strokePath()
            }
        }
    }
}

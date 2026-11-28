import SpriteKit

class PitchNode: SKNode {

    // Full landscape pitch — goals on left and right
    static let pitchWidth:    CGFloat = 1400   // x: -700 to +700
    static let pitchHeight:   CGFloat = 820    // y: -410 to +410
    static let halfWidth:     CGFloat = 700
    static let halfHeight:    CGFloat = 410
    static let goalHalfHeight: CGFloat = 120   // goal opening ±120 (240 total)
    static let goalDepth:     CGFloat = 55

    override init() {
        super.init()
        drawStripes()
        drawMarkings()
        drawGoals()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Pitch surface

    private func drawStripes() {
        let count = 10
        let w = PitchNode.pitchWidth / CGFloat(count)
        let dark  = UIColor(red: 0.33, green: 0.48, blue: 0.10, alpha: 1)
        let light = UIColor(red: 0.38, green: 0.55, blue: 0.12, alpha: 1)
        for i in 0..<count {
            let stripe = SKSpriteNode(
                color: i.isMultiple(of: 2) ? dark : light,
                size: CGSize(width: w, height: PitchNode.pitchHeight)
            )
            stripe.position = CGPoint(
                x: -PitchNode.halfWidth + w * CGFloat(i) + w / 2,
                y: 0
            )
            addChild(stripe)
        }
    }

    // MARK: - Pitch markings

    private func drawMarkings() {
        let line = UIColor(white: 1, alpha: 0.75)
        let dim  = UIColor(white: 1, alpha: 0.35)
        let hw = PitchNode.halfWidth
        let hh = PitchNode.halfHeight
        let gH = PitchNode.goalHalfHeight

        // Boundary
        addRect(CGRect(x: -hw, y: -hh, width: PitchNode.pitchWidth, height: PitchNode.pitchHeight),
                color: line, lw: 1.5)

        // Halfway line
        addLine(from: CGPoint(x: 0, y: -hh), to: CGPoint(x: 0, y: hh), color: line, lw: 1.5)

        // Centre circle + spot
        let centreCircle = SKShapeNode(circleOfRadius: 90)
        centreCircle.fillColor = .clear
        centreCircle.strokeColor = line
        centreCircle.lineWidth = 1.5
        addChild(centreCircle)
        addDot(at: .zero, color: line, r: 3)

        // Corner arcs
        addArc(c: CGPoint(x: -hw, y: -hh), r: 10, start: 0,        end: .pi/2,       cw: false, color: line)
        addArc(c: CGPoint(x:  hw, y: -hh), r: 10, start: .pi/2,    end: .pi,         cw: false, color: line)
        addArc(c: CGPoint(x:  hw, y:  hh), r: 10, start: .pi,      end: .pi * 1.5,   cw: false, color: line)
        addArc(c: CGPoint(x: -hw, y:  hh), r: 10, start: .pi * 1.5, end: .pi * 2,   cw: false, color: line)

        // Penalty areas (left and right)
        let penW: CGFloat = 220
        let penH: CGFloat = 180  // half-height of penalty area
        for side: CGFloat in [-1, 1] {
            let x = side > 0 ? hw - penW : -hw
            addRect(CGRect(x: x, y: -penH, width: penW, height: penH * 2), color: line, lw: 1.5)

            // Six-yard box
            let sixW: CGFloat = 65; let sixH: CGFloat = 130
            let sx = side > 0 ? hw - sixW : -hw
            addRect(CGRect(x: sx, y: -sixH, width: sixW, height: sixH * 2), color: line, lw: 1.5)

            // Penalty spot
            let spotX = side * (hw - 165)
            addDot(at: CGPoint(x: spotX, y: 0), color: line, r: 3)

            // D arc — portion of radius-90 circle outside the penalty area
            // arc tangent distance from spot to penalty area edge = penW - 165 = 55
            // half-angle = acos(55/90) ≈ 0.913 rad
            let halfAngle: CGFloat = 0.913
            if side > 0 {
                // right D: faces left (inward), centred at (hw-165, 0)
                addArc(c: CGPoint(x: hw - 165, y: 0), r: 90,
                       start: .pi - halfAngle, end: .pi + halfAngle, cw: false, color: line)
            } else {
                // left D: faces right (inward)
                addArc(c: CGPoint(x: -(hw - 165), y: 0), r: 90,
                       start: -halfAngle, end: halfAngle, cw: false, color: line)
            }
        }

        // Kick-off circle overlay (inside centre circle, dim reminder)
        addDot(at: .zero, color: dim, r: 2)
    }

    // MARK: - Goals

    private func drawGoals() {
        for side: CGFloat in [-1, 1] {
            drawGoal(side: side)
        }
    }

    private func drawGoal(side: CGFloat) {
        let gx = side * PitchNode.halfWidth
        let gH = PitchNode.goalHalfHeight
        let gD = PitchNode.goalDepth
        let net = UIColor(white: 1, alpha: 0.14)
        let netLine = UIColor(white: 1, alpha: 0.28)
        let post = UIColor(white: 0.93, alpha: 1)

        // Net rectangle (extends past goal line)
        let netX = side < 0 ? gx - gD : gx
        let netRect = SKShapeNode(rect: CGRect(x: netX, y: -gH, width: gD, height: gH * 2))
        netRect.fillColor = net
        netRect.strokeColor = .clear
        addChild(netRect)

        // Net grid — vertical
        for i in 0...5 {
            let x = netX + gD / 5 * CGFloat(i)
            addLine(from: CGPoint(x: x, y: -gH), to: CGPoint(x: x, y: gH), color: netLine, lw: 0.5)
        }
        // Net grid — horizontal
        for i in 0...4 {
            let y = -gH + (gH * 2) / 4 * CGFloat(i)
            addLine(from: CGPoint(x: netX, y: y), to: CGPoint(x: netX + gD, y: y), color: netLine, lw: 0.5)
        }

        // Crossbar — vertical line segment on goal line between posts
        addLine(from: CGPoint(x: gx, y: -gH), to: CGPoint(x: gx, y: gH), color: post, lw: 4)

        // Posts — circles at the two corners
        for ys: CGFloat in [-1, 1] {
            let p = SKShapeNode(circleOfRadius: 3.5)
            p.position = CGPoint(x: gx, y: ys * gH)
            p.fillColor = post
            p.strokeColor = .clear
            p.zPosition = 2
            addChild(p)
        }
    }

    // MARK: - Drawing helpers

    private func addLine(from: CGPoint, to: CGPoint, color: UIColor, lw: CGFloat) {
        let path = CGMutablePath()
        path.move(to: from); path.addLine(to: to)
        let n = SKShapeNode(path: path)
        n.strokeColor = color; n.lineWidth = lw
        addChild(n)
    }

    private func addRect(_ rect: CGRect, color: UIColor, lw: CGFloat) {
        let n = SKShapeNode(rect: rect)
        n.fillColor = .clear; n.strokeColor = color; n.lineWidth = lw
        addChild(n)
    }

    private func addDot(at p: CGPoint, color: UIColor, r: CGFloat) {
        let n = SKShapeNode(circleOfRadius: r)
        n.position = p; n.fillColor = color; n.strokeColor = .clear
        addChild(n)
    }

    private func addArc(c: CGPoint, r: CGFloat, start: CGFloat, end: CGFloat,
                        cw: Bool, color: UIColor) {
        let path = CGMutablePath()
        path.addArc(center: c, radius: r, startAngle: start, endAngle: end, clockwise: cw)
        let n = SKShapeNode(path: path)
        n.fillColor = .clear; n.strokeColor = color; n.lineWidth = 1.5
        addChild(n)
    }

    // MARK: - Goal detection (world coordinates)

    static func goalCheck(_ pos: CGPoint) -> Int? {
        guard abs(pos.y) < goalHalfHeight else { return nil }
        if pos.x >  halfWidth { return 0 }   // home scores (in right goal)
        if pos.x < -halfWidth { return 1 }   // away scores (in left goal)
        return nil
    }
}

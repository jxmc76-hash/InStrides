import SpriteKit

class PlayerNode: SKNode {

    enum Role { case goalkeeper, defender, midfielder, forward }

    static let pixelScale  = 3
    static let spriteWidth:  CGFloat = CGFloat(8  * pixelScale)   // 24 pt
    static let spriteHeight: CGFloat = CGFloat(14 * pixelScale)   // 42 pt

    let team: Int       // 0 = home, 1 = away
    let role: Role
    let jerseyNumber: Int

    var velocity: CGVector = .zero
    var kickCooldown: TimeInterval = 0
    var targetPosition: CGPoint = .zero
    var isControlled = false

    var maxSpeed: CGFloat {
        switch role {
        case .goalkeeper: return 185
        case .defender:   return 225
        case .midfielder: return 240
        case .forward:    return 260
        }
    }

    private let sprite: SKSpriteNode
    private var facingRight = true

    init(team: Int, role: Role, jerseyNumber: Int,
         kitColor: UIColor,
         shortsColor: UIColor = UIColor(red: 0.10, green: 0.10, blue: 0.28, alpha: 1),
         sockColor:   UIColor = .white,
         skinColor:   UIColor = UIColor(red: 0.78, green: 0.59, blue: 0.42, alpha: 1),
         hairColor:   UIColor = UIColor(red: 0.10, green: 0.05, blue: 0.00, alpha: 1)) {

        self.team = team
        self.role = role
        self.jerseyNumber = jerseyNumber

        let pixels: [[UIColor?]] = role == .goalkeeper
            ? PlayerSprites.goalkeeper(skin: skinColor, hair: hairColor)
            : PlayerSprites.fieldPlayer(kit: kitColor, shorts: shortsColor,
                                        socks: sockColor, skin: skinColor, hair: hairColor)

        let texture = PixelRenderer.render(pixels, scale: PlayerNode.pixelScale)
        sprite = SKSpriteNode(texture: texture)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.07)

        super.init()

        let shadow = SKShapeNode(ellipseOf: CGSize(width: PlayerNode.spriteWidth * 0.9,
                                                   height: PlayerNode.spriteWidth * 0.3))
        shadow.fillColor = UIColor(white: 0, alpha: 0.22)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: 1)
        shadow.zPosition = -0.1
        addChild(shadow)

        addChild(sprite)

        let label = SKLabelNode(text: "\(jerseyNumber)")
        label.fontName = "HelveticaNeue-Bold"
        label.fontSize = 8
        label.fontColor = .white
        label.position = CGPoint(x: 0, y: PlayerNode.spriteHeight + 2)
        label.name = "kitNumber"
        addChild(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Per-frame update

    func update(deltaTime: TimeInterval) {
        position.x += velocity.dx * CGFloat(deltaTime)
        position.y += velocity.dy * CGFloat(deltaTime)

        // Clamp to pitch
        position.x = max(-PitchNode.halfWidth,  min(PitchNode.halfWidth,  position.x))
        position.y = max(-PitchNode.halfHeight, min(PitchNode.halfHeight, position.y))

        // Face direction of movement
        if abs(velocity.dx) > 20 {
            let r = velocity.dx > 0
            if r != facingRight {
                facingRight = r
                sprite.xScale = r ? 1.0 : -1.0
            }
        }

        // Friction
        velocity.dx *= 0.78
        velocity.dy *= 0.78
        if abs(velocity.dx) < 2 { velocity.dx = 0 }
        if abs(velocity.dy) < 2 { velocity.dy = 0 }

        if kickCooldown > 0 { kickCooldown -= deltaTime }
    }

    func canKick(ball: BallNode) -> Bool {
        kickCooldown <= 0 && position.distance(to: ball.position) < 26
    }

    // MARK: - Control indicator (▼ above player)

    func showControlIndicator() {
        guard children.first(where: { $0.name == "ctrl" }) == nil else { return }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -5, y: 0))
        path.addLine(to: CGPoint(x:  5, y: 0))
        path.addLine(to: CGPoint(x:  0, y: -7))
        path.closeSubpath()
        let arrow = SKShapeNode(path: path)
        arrow.fillColor = UIColor(red: 1, green: 0.84, blue: 0, alpha: 1)
        arrow.strokeColor = .clear
        arrow.position = CGPoint(x: 0, y: PlayerNode.spriteHeight + 16)
        arrow.name = "ctrl"
        addChild(arrow)
    }

    func hideControlIndicator() {
        children.filter { $0.name == "ctrl" }.forEach { $0.removeFromParent() }
    }
}

// MARK: - CGVector helpers

extension CGVector {
    var length: CGFloat { sqrt(dx * dx + dy * dy) }
    var normalized: CGVector {
        let l = length
        guard l > 0 else { return .zero }
        return CGVector(dx: dx / l, dy: dy / l)
    }
}

// MARK: - CGPoint helpers

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        sqrt((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y))
    }
}

// MARK: - UIColor helper

extension UIColor {
    func darker(by amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: max(r - amount, 0), green: max(g - amount, 0),
                       blue: max(b - amount, 0), alpha: a)
    }
}

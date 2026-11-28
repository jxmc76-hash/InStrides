import SpriteKit

class BallNode: SKNode {

    var velocity: CGVector = .zero
    var afterTouchVector: CGVector = .zero
    var afterTouchDuration: TimeInterval = 0

    private let sprite: SKSpriteNode

    override init() {
        let texture = PixelRenderer.render(PlayerSprites.ball(), scale: 2)  // 16×16 pt
        sprite = SKSpriteNode(texture: texture)
        super.init()

        let shadow = SKShapeNode(ellipseOf: CGSize(width: 14, height: 5))
        shadow.fillColor = UIColor(white: 0, alpha: 0.20)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 1, y: -9)
        shadow.zPosition = -0.1
        addChild(shadow)

        addChild(sprite)
    }

    required init?(coder: NSCoder) { fatalError() }

    var isMoving: Bool { velocity.length > 8 }

    // MARK: - Kick

    func kick(direction: CGVector, power: CGFloat, kicker: PlayerNode?) {
        guard direction.length > 0 else { return }
        velocity = CGVector(dx: direction.normalized.dx * power,
                            dy: direction.normalized.dy * power)
        kicker?.kickCooldown = 0.35
    }

    func activateAfterTouch() {
        afterTouchDuration = 1.0
    }

    // MARK: - Per-frame update

    func update(deltaTime: TimeInterval) {
        // After-touch curve (joystick steers ball mid-flight)
        if afterTouchDuration > 0 && afterTouchVector.length > 0.1 {
            velocity.dx += afterTouchVector.dx * 130 * CGFloat(deltaTime)
            velocity.dy += afterTouchVector.dy * 130 * CGFloat(deltaTime)
            afterTouchDuration -= deltaTime
        }

        position.x += velocity.dx * CGFloat(deltaTime)
        position.y += velocity.dy * CGFloat(deltaTime)

        let friction = pow(0.986, CGFloat(deltaTime * 60))
        velocity.dx *= friction
        velocity.dy *= friction

        if isMoving {
            sprite.zRotation += velocity.length * CGFloat(deltaTime) * 0.08
        }
    }

    func stop() {
        velocity = .zero
        afterTouchDuration = 0
    }

    func reset(to point: CGPoint) {
        position = point
        stop()
        sprite.zRotation = 0
    }
}

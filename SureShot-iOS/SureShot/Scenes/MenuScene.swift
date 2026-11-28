import SpriteKit

class MenuScene: SKScene {

    static func make() -> MenuScene {
        let s = MenuScene(size: CGSize(width: 390, height: 844))
        s.scaleMode = .resizeFill
        return s
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.08, green: 0.22, blue: 0.09, alpha: 1)
        layoutUI()
    }

    private func layoutUI() {
        let cx = frame.midX, cy = frame.midY

        // Pitch background
        let pitch = PitchNode()
        pitch.position = CGPoint(x: cx, y: cy - 60)
        pitch.alpha = 0.25
        pitch.setScale(0.55)
        addChild(pitch)

        // Title
        let title = SKLabelNode(text: "SURE SHOT")
        title.fontName = "HelveticaNeue-Bold"
        title.fontSize = 52
        title.fontColor = .white
        title.position  = CGPoint(x: cx, y: cy + 130)
        title.zPosition = 10
        addChild(title)

        let sub = SKLabelNode(text: "An Arcade Football Game")
        sub.fontName  = "HelveticaNeue"
        sub.fontSize  = 16
        sub.fontColor = UIColor(white: 1, alpha: 0.55)
        sub.position  = CGPoint(x: cx, y: cy + 95)
        sub.zPosition = 10
        addChild(sub)

        // Instructions
        let instructions = [
            "Joystick ← move  ●  shoot → Kick",
            "Steer joystick after shot to curl the ball"
        ]
        for (i, text) in instructions.enumerated() {
            let lbl = SKLabelNode(text: text)
            lbl.fontName  = "HelveticaNeue"
            lbl.fontSize  = 13
            lbl.fontColor = UIColor(white: 1, alpha: 0.4)
            lbl.position  = CGPoint(x: cx, y: cy + 40 - CGFloat(i) * 22)
            lbl.zPosition = 10
            addChild(lbl)
        }

        // Kick-off button
        let btn = SKShapeNode(rectOf: CGSize(width: 200, height: 56), cornerRadius: 28)
        btn.fillColor   = UIColor(red: 1, green: 0.84, blue: 0, alpha: 1)
        btn.strokeColor = .clear
        btn.position    = CGPoint(x: cx, y: cy - 20)
        btn.name        = "play"
        btn.zPosition   = 10
        addChild(btn)

        let btnLabel = SKLabelNode(text: "KICK OFF")
        btnLabel.fontName = "HelveticaNeue-Bold"
        btnLabel.fontSize = 22
        btnLabel.fontColor = UIColor(red: 0.08, green: 0.22, blue: 0.09, alpha: 1)
        btnLabel.verticalAlignmentMode = .center
        btnLabel.position  = CGPoint(x: cx, y: cy - 20)
        btnLabel.name      = "play"
        btnLabel.zPosition = 11
        addChild(btnLabel)

        // Player previews
        let homeP = PlayerNode(team: 0, role: .forward, jerseyNumber: 9,
                               kitColor: UIColor(red: 0.10, green: 0.27, blue: 0.80, alpha: 1))
        homeP.position = CGPoint(x: cx - 35, y: cy - 130)
        homeP.zPosition = 10
        addChild(homeP)

        let awayP = PlayerNode(team: 1, role: .goalkeeper, jerseyNumber: 1,
                               kitColor: UIColor(red: 0.85, green: 0.10, blue: 0.10, alpha: 1))
        awayP.position = CGPoint(x: cx + 35, y: cy - 130)
        awayP.zPosition = 10
        addChild(awayP)

        let ball = BallNode()
        ball.position  = CGPoint(x: cx, y: cy - 115)
        ball.zPosition = 11
        addChild(ball)

        // Duration
        let duration = SKLabelNode(text: "3 minute match")
        duration.fontName  = "HelveticaNeue"
        duration.fontSize  = 13
        duration.fontColor = UIColor(white: 1, alpha: 0.4)
        duration.position  = CGPoint(x: cx, y: cy - 185)
        duration.zPosition = 10
        addChild(duration)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        if nodes(at: touch.location(in: self)).contains(where: { $0.name == "play" }) {
            view?.presentScene(GameScene.make(), transition: SKTransition.fade(withDuration: 0.4))
        }
    }
}

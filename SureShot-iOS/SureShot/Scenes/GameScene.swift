import SpriteKit

class GameScene: SKScene {

    static func make() -> GameScene {
        let s = GameScene(size: CGSize(width: 390, height: 844))
        s.scaleMode = .resizeFill
        return s
    }

    // MARK: - Nodes
    private var pitchNode: PitchNode!
    private var ball: BallNode!
    private var cameraNode: SKCameraNode!
    private var homePlayers: [PlayerNode] = []
    private var awayPlayers: [PlayerNode] = []

    // MARK: - Match state
    private let match = MatchState()

    // MARK: - AI
    private var aiTimer: TimeInterval = 0
    private let aiInterval: TimeInterval = 0.15

    // MARK: - Input
    private var joystickTouch: UITouch?
    private var shootTouch: UITouch?
    private var joystickVector: CGVector = .zero

    // Camera-space constants (updated after first frame)
    private let joystickCenter = CGPoint(x: -330, y: -145)
    private let joystickRadius: CGFloat = 55
    private let shootCenter = CGPoint(x: 330, y: -145)
    private let shootRadius: CGFloat = 42

    // MARK: - HUD nodes (children of cameraNode)
    private var scoreLabel: SKLabelNode!
    private var timerLabel: SKLabelNode!
    private var joystickBase: SKShapeNode!
    private var joystickThumb: SKShapeNode!
    private var kickOffLabel: SKLabelNode!

    // MARK: - Controlled player
    private var controlledPlayer: PlayerNode?

    // MARK: - Timing
    private var lastUpdateTime: TimeInterval = 0

    // MARK: - Kick-off positions

    private let homeKickoff: [(CGFloat, CGFloat)] = [
        (-670,    0),   // 0 GK
        (-450, -180),   // 1 LB
        (-450,  180),   // 2 RB
        (-220, -150),   // 3 LM
        (-220,  150),   // 4 RM
        ( -50,  -70),   // 5 LF
        (   0,    0),   // 6 RF ← center, kicks off
    ]
    private let awayKickoff: [(CGFloat, CGFloat)] = [
        ( 670,    0),   // 0 GK
        ( 450, -180),   // 1 LB
        ( 450,  180),   // 2 RB
        ( 220, -150),   // 3 LM
        ( 220,  150),   // 4 RM
        (  50,  -70),   // 5 LF
        (  50,   70),   // 6 RF
    ]

    // MARK: - Kit colours
    private let homeKit  = UIColor(red: 0.10, green: 0.27, blue: 0.80, alpha: 1)
    private let awayKit  = UIColor(red: 0.85, green: 0.10, blue: 0.10, alpha: 1)

    private let skinTones: [UIColor] = [
        UIColor(red: 0.78, green: 0.59, blue: 0.42, alpha: 1),
        UIColor(red: 0.88, green: 0.72, blue: 0.56, alpha: 1),
        UIColor(red: 0.52, green: 0.35, blue: 0.22, alpha: 1),
    ]
    private let hairColors: [UIColor] = [
        UIColor(red: 0.10, green: 0.05, blue: 0.00, alpha: 1),
        UIColor(red: 0.44, green: 0.28, blue: 0.10, alpha: 1),
        UIColor(red: 0.78, green: 0.62, blue: 0.22, alpha: 1),
    ]

    // MARK: - Setup

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.33, green: 0.48, blue: 0.10, alpha: 1)

        pitchNode = PitchNode()
        pitchNode.zPosition = 0
        addChild(pitchNode)

        ball = BallNode()
        ball.zPosition = 5
        ball.position = .zero
        addChild(ball)

        setupPlayers()
        setupCamera()
        setupHUD()
        setupKickOff(team: 0)
    }

    private func setupPlayers() {
        for i in 0..<7 {
            let role = roleFor(index: i)
            let skin = skinTones[Int.random(in: 0..<3)]
            let hair = hairColors[Int.random(in: 0..<3)]
            let p = PlayerNode(team: 0, role: role, jerseyNumber: i + 1,
                               kitColor: homeKit, skinColor: skin, hairColor: hair)
            p.zPosition = 2
            addChild(p)
            homePlayers.append(p)

            let p2 = PlayerNode(team: 1, role: role, jerseyNumber: i + 1,
                                kitColor: awayKit, skinColor: skin, hairColor: hair)
            p2.zPosition = 2
            addChild(p2)
            awayPlayers.append(p2)
        }
    }

    private func setupCamera() {
        cameraNode = SKCameraNode()
        addChild(cameraNode)
        camera = cameraNode
    }

    private func setupHUD() {
        // Score
        scoreLabel = SKLabelNode(text: "HOME 0 - 0 AWAY")
        scoreLabel.fontName = "HelveticaNeue-Bold"
        scoreLabel.fontSize = 16
        scoreLabel.fontColor = .white
        scoreLabel.position = CGPoint(x: 0, y: 175)
        scoreLabel.zPosition = 20
        cameraNode.addChild(scoreLabel)

        // Timer
        timerLabel = SKLabelNode(text: "0:00")
        timerLabel.fontName = "HelveticaNeue-Bold"
        timerLabel.fontSize = 14
        timerLabel.fontColor = UIColor(white: 1, alpha: 0.75)
        timerLabel.position = CGPoint(x: 360, y: 175)
        timerLabel.zPosition = 20
        cameraNode.addChild(timerLabel)

        // Kick-off label
        kickOffLabel = SKLabelNode(text: "TAP  ●  TO KICK OFF")
        kickOffLabel.fontName = "HelveticaNeue-Bold"
        kickOffLabel.fontSize = 15
        kickOffLabel.fontColor = UIColor(red: 1, green: 0.84, blue: 0, alpha: 0.9)
        kickOffLabel.position = CGPoint(x: 0, y: 140)
        kickOffLabel.zPosition = 20
        kickOffLabel.name = "kickOffLabel"
        cameraNode.addChild(kickOffLabel)

        // Virtual joystick
        joystickBase = SKShapeNode(circleOfRadius: joystickRadius)
        joystickBase.fillColor   = UIColor(white: 1, alpha: 0.12)
        joystickBase.strokeColor = UIColor(white: 1, alpha: 0.25)
        joystickBase.lineWidth   = 1.5
        joystickBase.position    = joystickCenter
        joystickBase.zPosition   = 20
        cameraNode.addChild(joystickBase)

        joystickThumb = SKShapeNode(circleOfRadius: 22)
        joystickThumb.fillColor   = UIColor(white: 1, alpha: 0.35)
        joystickThumb.strokeColor = .clear
        joystickThumb.position    = joystickCenter
        joystickThumb.zPosition   = 21
        cameraNode.addChild(joystickThumb)

        // Shoot button
        let shootBtn = SKShapeNode(circleOfRadius: shootRadius)
        shootBtn.fillColor   = UIColor(red: 1, green: 0.84, blue: 0, alpha: 0.25)
        shootBtn.strokeColor = UIColor(red: 1, green: 0.84, blue: 0, alpha: 0.5)
        shootBtn.lineWidth   = 1.5
        shootBtn.position    = shootCenter
        shootBtn.zPosition   = 20
        cameraNode.addChild(shootBtn)

        let shootIcon = SKLabelNode(text: "●")
        shootIcon.fontName  = "HelveticaNeue-Bold"
        shootIcon.fontSize  = 20
        shootIcon.fontColor = UIColor(red: 1, green: 0.84, blue: 0, alpha: 0.8)
        shootIcon.verticalAlignmentMode = .center
        shootIcon.position  = shootCenter
        shootIcon.zPosition = 21
        cameraNode.addChild(shootIcon)
    }

    // MARK: - Kick-off

    private func setupKickOff(team: Int) {
        ball.reset(to: .zero)

        for (i, p) in homePlayers.enumerated() {
            p.position = CGPoint(x: homeKickoff[i].0, y: homeKickoff[i].1)
            p.velocity = .zero
            p.isControlled = false
            p.hideControlIndicator()
        }
        for (i, p) in awayPlayers.enumerated() {
            p.position = CGPoint(x: awayKickoff[i].0, y: awayKickoff[i].1)
            p.velocity = .zero
        }

        // Assign control to kicking team's forward (index 6)
        let kickPlayer = team == 0 ? homePlayers[6] : homePlayers[6]
        kickPlayer.isControlled = true
        kickPlayer.showControlIndicator()
        controlledPlayer = kickPlayer

        match.startKickOff(team: team)
        updateHUD()
        kickOffLabel.isHidden = false
    }

    // MARK: - Game loop

    override func update(_ currentTime: TimeInterval) {
        let dt: TimeInterval
        if lastUpdateTime == 0 { dt = 0 } else { dt = min(currentTime - lastUpdateTime, 1.0 / 30.0) }
        lastUpdateTime = currentTime

        switch match.phase {
        case .kickOff:
            updateAllPlayers(dt: dt)
        case .inPlay:
            updateInPlay(dt: dt)
        case .goalScored:
            ball.update(deltaTime: dt)
            updateCamera()
        case .fullTime:
            break
        }
    }

    private func updateInPlay(dt: TimeInterval) {
        ball.update(deltaTime: dt)
        ball.afterTouchVector = joystickVector    // joystick steers after kick

        checkBallBounds()

        guard case .inPlay = match.phase else { return }   // goal might have fired

        updateAllPlayers(dt: dt)

        // Joystick drives controlled player
        if let p = controlledPlayer {
            if joystickVector.length > 0.05 {
                p.velocity = CGVector(dx: joystickVector.dx * p.maxSpeed,
                                      dy: joystickVector.dy * p.maxSpeed)
            }
        }

        // AI
        aiTimer += dt
        if aiTimer >= aiInterval { aiTimer = 0; updateAI() }

        // Kick check
        checkKicking()

        // Switch controlled player
        updateControlledPlayer()

        // Timer
        match.timeElapsed += dt
        timerLabel.text = match.timeString
        if match.timeElapsed >= MatchState.matchDuration {
            match.endMatch()
            showFullTimeOverlay()
        }

        updateCamera()
    }

    private func updateAllPlayers(dt: TimeInterval) {
        for p in homePlayers + awayPlayers { p.update(deltaTime: dt) }
        updateCamera()
    }

    // MARK: - AI

    private func updateAI() {
        let bp = ball.position

        let nearestHome = homePlayers.min { $0.position.distance(to: bp) < $1.position.distance(to: bp) }
        let nearestAway = awayPlayers.min { $0.position.distance(to: bp) < $1.position.distance(to: bp) }

        for (i, p) in awayPlayers.enumerated() {
            let target = (p === nearestAway) ? bp : idealPos(index: i, team: 1, ball: bp)
            moveAI(player: p, toward: target)
        }

        for (i, p) in homePlayers.enumerated() where !p.isControlled {
            let isNearest = p === nearestHome && nearestHome !== controlledPlayer
            let target = isNearest ? bp : idealPos(index: i, team: 0, ball: bp)
            moveAI(player: p, toward: target)
        }
    }

    private func moveAI(player: PlayerNode, toward target: CGPoint) {
        let dx = target.x - player.position.x
        let dy = target.y - player.position.y
        let dist = hypot(dx, dy)
        guard dist > 15 else { player.velocity = .zero; return }
        let speed = min(dist * 4, player.maxSpeed)
        player.velocity = CGVector(dx: dx / dist * speed, dy: dy / dist * speed)
    }

    private func idealPos(index: Int, team: Int, ball bp: CGPoint) -> CGPoint {
        // flip=1 for home (attacks right), flip=-1 for away (attacks left)
        let flip: CGFloat = team == 0 ? 1 : -1
        let bx = bp.x * flip   // positive = toward own attack direction
        let by = bp.y
        let hw = PitchNode.halfWidth, hh = PitchNode.halfHeight
        let gH = PitchNode.goalHalfHeight

        func clampY(_ v: CGFloat) -> CGFloat { max(-hh + 20, min(hh - 20, v)) }

        switch index {
        case 0:  // GK
            let gkX = -flip * (hw - 30)
            return CGPoint(x: gkX, y: max(-gH * 1.5, min(gH * 1.5, by * 0.5)))
        case 1:  // LB
            return CGPoint(x: flip * max(-500, bx * 0.25 - 320), y: clampY(by - 180))
        case 2:  // RB
            return CGPoint(x: flip * max(-500, bx * 0.25 - 320), y: clampY(by + 180))
        case 3:  // LM
            return CGPoint(x: flip * max(-300, min(150, bx * 0.5 - 50)), y: clampY(by - 150))
        case 4:  // RM
            return CGPoint(x: flip * max(-300, min(150, bx * 0.5 - 50)), y: clampY(by + 150))
        case 5:  // LF
            return CGPoint(x: flip * max(-50, min(620, bx * 0.7 + 100)), y: clampY(by - 80))
        default: // RF
            return CGPoint(x: flip * max(-50, min(620, bx * 0.7 + 100)), y: clampY(by + 80))
        }
    }

    // MARK: - Kicking

    private func checkKicking() {
        guard case .inPlay = match.phase else { return }

        // Away team first
        for (i, p) in awayPlayers.enumerated() {
            if p.canKick(ball: ball) {
                ball.kick(direction: aiKickDir(for: p, index: i), power: aiPower(p, i), kicker: p)
                return
            }
        }
        // Uncontrolled home players
        for (i, p) in homePlayers.enumerated() where !p.isControlled {
            if p.canKick(ball: ball) {
                ball.kick(direction: aiKickDir(for: p, index: i), power: aiPower(p, i), kicker: p)
                return
            }
        }
    }

    private func aiKickDir(for player: PlayerNode, index: Int) -> CGVector {
        let attackRight = player.team == 0
        let goalX: CGFloat = attackRight ? PitchNode.halfWidth : -PitchNode.halfWidth

        if index == 0 {
            // GK: clear toward opposite end
            let tx = attackRight ? PitchNode.halfWidth * 0.5 : -PitchNode.halfWidth * 0.5
            return CGVector(dx: tx - ball.position.x,
                            dy: CGFloat.random(in: -120...120)).normalized
        }

        let distToGoal = abs(ball.position.x - goalX)
        if distToGoal < 520 {
            let ty = CGFloat.random(in: -90...90)
            return CGVector(dx: goalX - ball.position.x, dy: ty - ball.position.y).normalized
        } else {
            let dir: CGFloat = attackRight ? 1 : -1
            return CGVector(dx: dir * 2 + CGFloat.random(in: -0.3...0.3),
                            dy: CGFloat.random(in: -0.6...0.6)).normalized
        }
    }

    private func aiPower(_ player: PlayerNode, _ index: Int) -> CGFloat {
        if index == 0 { return CGFloat.random(in: 400...520) }
        let attackRight = player.team == 0
        let goalX: CGFloat = attackRight ? PitchNode.halfWidth : -PitchNode.halfWidth
        let inRange = abs(ball.position.x - goalX) < 520
        return CGFloat.random(in: inRange ? 520...640 : 350...450)
    }

    private func humanShoot() {
        guard let player = controlledPlayer else { return }

        if case .kickOff(let team) = match.phase {
            guard team == 0 else { return }
            ball.kick(direction: CGVector(dx: 1, dy: 0), power: 180, kicker: player)
            match.startPlay()
            kickOffLabel.isHidden = true
            return
        }

        guard case .inPlay = match.phase else { return }
        guard player.canKick(ball: ball) else { return }

        let dir: CGVector
        if joystickVector.length > 0.15 {
            dir = joystickVector.normalized
        } else {
            let gx = PitchNode.halfWidth
            dir = CGVector(dx: gx - ball.position.x, dy: -ball.position.y * 0.3).normalized
        }

        ball.kick(direction: dir, power: 600, kicker: player)
        ball.activateAfterTouch()
        player.velocity.dx -= dir.dx * 80
        player.velocity.dy -= dir.dy * 80
    }

    // MARK: - Ball bounds & goals

    private func checkBallBounds() {
        let bx = ball.position.x
        let by = ball.position.y

        if bx > PitchNode.halfWidth {
            if abs(by) < PitchNode.goalHalfHeight {
                handleGoal(team: 0); return
            }
            ball.velocity.dx *= -0.5
            ball.position.x = PitchNode.halfWidth
        } else if bx < -PitchNode.halfWidth {
            if abs(by) < PitchNode.goalHalfHeight {
                handleGoal(team: 1); return
            }
            ball.velocity.dx *= -0.5
            ball.position.x = -PitchNode.halfWidth
        }

        if abs(by) > PitchNode.halfHeight {
            ball.velocity.dy *= -0.5
            ball.position.y = by > 0 ? PitchNode.halfHeight : -PitchNode.halfHeight
        }
    }

    private func handleGoal(team: Int) {
        match.goal(byTeam: team)
        updateHUD()

        flashMessage("GOAL!", color: UIColor(red: 1, green: 0.84, blue: 0, alpha: 1))

        // Freeze all players briefly
        for p in homePlayers + awayPlayers { p.velocity = .zero }

        let kickOffTeam = team == 0 ? 1 : 0
        run(SKAction.sequence([
            SKAction.wait(forDuration: 2.2),
            SKAction.run { [weak self] in self?.setupKickOff(team: kickOffTeam) }
        ]))
    }

    // MARK: - Controlled player switching

    private func updateControlledPlayer() {
        guard !homePlayers.isEmpty else { return }
        guard let nearest = homePlayers.min(by: {
            $0.position.distance(to: ball.position) < $1.position.distance(to: ball.position)
        }) else { return }

        guard nearest !== controlledPlayer else { return }

        controlledPlayer?.isControlled = false
        controlledPlayer?.hideControlIndicator()
        nearest.isControlled = true
        nearest.showControlIndicator()
        controlledPlayer = nearest
        joystickVector = .zero
        updateJoystickThumb()
    }

    // MARK: - Camera

    private func updateCamera() {
        let hw = PitchNode.halfWidth, hh = PitchNode.halfHeight
        let sw = size.width / 2,     sh = size.height / 2

        let minX = min(-hw + sw, 0); let maxX = max(hw - sw, 0)
        let minY = min(-hh + sh, 0); let maxY = max(hh - sh, 0)

        let tx = max(minX, min(maxX, ball.position.x))
        let ty = max(minY, min(maxY, ball.position.y))

        cameraNode.position.x += (tx - cameraNode.position.x) * 0.1
        cameraNode.position.y += (ty - cameraNode.position.y) * 0.1
    }

    // MARK: - HUD helpers

    private func updateHUD() {
        scoreLabel.text = "HOME \(match.homeScore) - \(match.awayScore) AWAY"
        scoreLabel.run(SKAction.sequence([SKAction.scale(to: 1.2, duration: 0.07),
                                          SKAction.scale(to: 1.0, duration: 0.07)]))
    }

    private func updateJoystickThumb() {
        let off = CGPoint(x: joystickVector.dx * joystickRadius * 0.75,
                          y: joystickVector.dy * joystickRadius * 0.75)
        joystickThumb.position = CGPoint(x: joystickCenter.x + off.x,
                                          y: joystickCenter.y + off.y)
    }

    private func flashMessage(_ text: String, color: UIColor) {
        let lbl = SKLabelNode(text: text)
        lbl.fontName  = "HelveticaNeue-Bold"
        lbl.fontSize  = 44
        lbl.fontColor = color
        lbl.position  = CGPoint(x: 0, y: 50)
        lbl.zPosition = 30
        lbl.alpha     = 0
        lbl.setScale(0.5)
        cameraNode.addChild(lbl)
        lbl.run(SKAction.sequence([
            SKAction.group([SKAction.fadeIn(withDuration: 0.12),
                            SKAction.scale(to: 1.0, duration: 0.12)]),
            SKAction.wait(forDuration: 0.7),
            SKAction.group([SKAction.fadeOut(withDuration: 0.25),
                            SKAction.moveBy(x: 0, y: 20, duration: 0.25)]),
            SKAction.removeFromParent()
        ]))
    }

    // MARK: - Full-time

    private func showFullTimeOverlay() {
        let overlay = SKSpriteNode(color: UIColor(white: 0, alpha: 0.80),
                                   size: CGSize(width: 2000, height: 2000))
        overlay.zPosition = 50
        overlay.name = "ftOverlay"
        cameraNode.addChild(overlay)

        let ftLbl = SKLabelNode(text: "FULL TIME")
        ftLbl.fontName  = "HelveticaNeue-Bold"
        ftLbl.fontSize  = 26
        ftLbl.fontColor = UIColor(red: 1, green: 0.84, blue: 0, alpha: 1)
        ftLbl.position  = CGPoint(x: 0, y: 55)
        ftLbl.zPosition = 51
        cameraNode.addChild(ftLbl)

        let scoreLbl = SKLabelNode(text: "\(match.homeScore) — \(match.awayScore)")
        scoreLbl.fontName  = "HelveticaNeue-Bold"
        scoreLbl.fontSize  = 80
        scoreLbl.fontColor = .white
        scoreLbl.position  = CGPoint(x: 0, y: -20)
        scoreLbl.zPosition = 51
        cameraNode.addChild(scoreLbl)

        let subLbl = SKLabelNode(text: "HOME          AWAY")
        subLbl.fontName  = "HelveticaNeue"
        subLbl.fontSize  = 15
        subLbl.fontColor = UIColor(white: 1, alpha: 0.5)
        subLbl.position  = CGPoint(x: 0, y: -72)
        subLbl.zPosition = 51
        cameraNode.addChild(subLbl)

        let tapLbl = SKLabelNode(text: "TAP TO CONTINUE")
        tapLbl.fontName  = "HelveticaNeue"
        tapLbl.fontSize  = 14
        tapLbl.fontColor = UIColor(white: 1, alpha: 0.4)
        tapLbl.position  = CGPoint(x: 0, y: -130)
        tapLbl.zPosition = 51
        cameraNode.addChild(tapLbl)
    }

    // MARK: - Touch input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }

        if case .fullTime = match.phase {
            view?.presentScene(MenuScene.make(), transition: SKTransition.fade(withDuration: 0.5))
            return
        }

        let wp = touch.location(in: self)
        let sp = CGPoint(x: wp.x - cameraNode.position.x, y: wp.y - cameraNode.position.y)

        if joystickTouch == nil && sp.distance(to: joystickCenter) < joystickRadius * 1.6 {
            joystickTouch = touch
            updateJoystickInput(sp)
        } else if shootTouch == nil && sp.distance(to: shootCenter) < shootRadius * 1.6 {
            shootTouch = touch
            humanShoot()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches where touch === joystickTouch {
            let wp = touch.location(in: self)
            let sp = CGPoint(x: wp.x - cameraNode.position.x, y: wp.y - cameraNode.position.y)
            updateJoystickInput(sp)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch === joystickTouch { joystickTouch = nil; joystickVector = .zero; updateJoystickThumb() }
            if touch === shootTouch    { shootTouch = nil }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    private func updateJoystickInput(_ sp: CGPoint) {
        let dx = sp.x - joystickCenter.x
        let dy = sp.y - joystickCenter.y
        let dist = hypot(dx, dy)
        if dist < 1 {
            joystickVector = .zero
        } else {
            let len = min(dist, joystickRadius)
            let a = atan2(dy, dx)
            joystickVector = CGVector(dx: cos(a) * len / joystickRadius,
                                      dy: sin(a) * len / joystickRadius)
        }
        updateJoystickThumb()
    }

    // MARK: - Helpers

    private func roleFor(index: Int) -> PlayerNode.Role {
        switch index {
        case 0:    return .goalkeeper
        case 1, 2: return .defender
        case 3, 4: return .midfielder
        default:   return .forward
        }
    }
}

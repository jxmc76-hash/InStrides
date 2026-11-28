import GameController
import SpriteKit

struct InputState {
    var aim: CGVector = .zero        // -1...1 on each axis
    var shootPressed: Bool = false
    var shootJustPressed: Bool = false
}

class InputController {
    static let shared = InputController()

    private(set) var state = InputState()
    private var previousShoot = false

    private init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(controllerConnected),
            name: .GCControllerDidConnect,
            object: nil
        )
        GCController.startWirelessControllerDiscovery()
    }

    @objc private func controllerConnected(_ note: Notification) {}

    func update() {
        var aim = CGVector.zero
        var shoot = false

        if let controller = GCController.controllers().first,
           let gamepad = controller.extendedGamepad {
            let lx = CGFloat(gamepad.leftThumbstick.xAxis.value)
            let ly = CGFloat(gamepad.leftThumbstick.yAxis.value)
            aim = CGVector(dx: lx, dy: ly)

            // Also allow d-pad
            if abs(aim.dx) < 0.1 && abs(aim.dy) < 0.1 {
                let dx = CGFloat(gamepad.dpad.xAxis.value)
                let dy = CGFloat(gamepad.dpad.yAxis.value)
                aim = CGVector(dx: dx, dy: dy)
            }

            shoot = gamepad.buttonA.isPressed
                 || gamepad.rightShoulder.isPressed
                 || gamepad.buttonX.isPressed
        }

        state.aim = aim
        state.shootPressed = shoot
        state.shootJustPressed = shoot && !previousShoot
        previousShoot = shoot
    }

    // Called by touch handling in GameScene
    func touchShoot() {
        state.shootJustPressed = true
        state.shootPressed = true
    }

    func clearShoot() {
        state.shootJustPressed = false
        state.shootPressed = false
    }

    func setTouchAim(_ aim: CGVector) {
        state.aim = aim
    }
}

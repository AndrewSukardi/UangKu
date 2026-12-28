import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  static let privacyKey = "privacyScreen"
  private var cover: UIView?

  // Presenting Files, Photos or an alert only changes the presented controller.
  // Cover the whole window when the scene actually enters the background.
  override func sceneDidEnterBackground(_ scene: UIScene) {
    super.sceneDidEnterBackground(scene)
    guard UserDefaults.standard.bool(forKey: Self.privacyKey),
          cover == nil, let window = window else { return }
    let background = UIView(frame: window.bounds)
    background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    background.backgroundColor = .systemBackground
    let logo = UIImageView(image: UIImage(named: "LaunchImage"))
    logo.contentMode = .scaleAspectFit
    logo.frame.size = CGSize(width: 180, height: 180)
    logo.center = CGPoint(x: background.bounds.midX, y: background.bounds.midY)
    logo.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin,
                             .flexibleTopMargin, .flexibleBottomMargin]
    background.addSubview(logo)
    window.addSubview(background)
    cover = background
  }

  override func sceneWillEnterForeground(_ scene: UIScene) {
    super.sceneWillEnterForeground(scene)
    cover?.removeFromSuperview()
    cover = nil
  }
}

import AVFoundation
import AudioToolbox
import UserNotifications
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private let rest = RestAlert()

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    UNUserNotificationCenter.current().delegate = rest
    let channel = FlutterMethodChannel(
      name: "my_lifts/rest", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler(rest.handle)
  }
}

private final class RestAlert: NSObject, UNUserNotificationCenterDelegate, AVAudioPlayerDelegate {
  private let center = UNUserNotificationCenter.current()
  private let id = "rest-complete"
  private var generation = 0
  private var deadline: Date?
  private var player: AVAudioPlayer?

  private func playChime() {
    let session = AVAudioSession.sharedInstance()
    do {
      guard let url = Bundle.main.url(forResource: "Rest", withExtension: "wav") else {
        AudioServicesPlaySystemSound(1005)
        return
      }
      let audio = try AVAudioPlayer(contentsOf: url)
      try session.setCategory(.playback, options: [.mixWithOthers])
      try session.setActive(true)
      audio.delegate = self
      player = audio
      if audio.play() { return }
    } catch {
      NSLog("Rest chime failed: %@", error.localizedDescription)
    }
    endPlayback()
    AudioServicesPlaySystemSound(1005)
  }

  private func endPlayback() {
    player = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    if player === self.player { endPlayback() }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "keepAwake" {
      UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool ?? false
      result(nil)
      return
    }
    if call.method == "settings" {
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
      return
    }
    if call.method == "chime" {
      // Ignore delayed ticks after returning from the lock screen.
      if let end = deadline, end.timeIntervalSinceNow > -2,
         UIApplication.shared.applicationState != .background {
        playChime()
      }
      deadline = nil
      result(nil)
      return
    }
    generation += 1
    let token = generation
    center.removePendingNotificationRequests(withIdentifiers: [id])
    center.removeDeliveredNotifications(withIdentifiers: [id])
    deadline = nil
    guard call.method == "start", let args = call.arguments as? [String: Any],
          let millis = args["end"] as? NSNumber else {
      result(nil)
      return
    }
    let end = Date(timeIntervalSince1970: millis.doubleValue / 1000)
    deadline = end
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
      DispatchQueue.main.async {
        guard token == self.generation, end.timeIntervalSinceNow > 0 else {
          result(nil)
          return
        }
        guard granted else {
          result("Allow notifications for rest alerts when your phone is locked.")
          return
        }
        let content = UNMutableNotificationContent()
        content.title = "Rest complete"
        content.body = args["prompt"] as? String ?? "Time for your next set."
        content.sound = UNNotificationSound(named: UNNotificationSoundName("Rest.wav"))
        let trigger = UNTimeIntervalNotificationTrigger(
          timeInterval: max(0.1, end.timeIntervalSinceNow), repeats: false)
        self.center.add(UNNotificationRequest(identifier: self.id, content: content, trigger: trigger)) { error in
          self.center.getNotificationSettings { settings in
            DispatchQueue.main.async {
              guard token == self.generation else { result(nil); return }
              if error != nil {
                result("Could not schedule the rest notification.")
              } else if settings.lockScreenSetting != .enabled || settings.soundSetting != .enabled {
                result("Enable Lock Screen and Sounds under My Lifts notifications for rest alerts.")
              } else {
                result(nil)
              }
            }
          }
        }
      }
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    // The in-app player handles foreground alerts.
    completionHandler(notification.request.identifier == id ? [] : [.sound])
  }
}

import AuthenticationServices
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate,
  ASWebAuthenticationPresentationContextProviding
{
  private var webAuthSession: ASWebAuthenticationSession?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "blog.quizapp.app/auth_browser",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      if call.method == "openUrl" {
        guard
          let args = call.arguments as? [String: Any],
          let urlStr = args["url"] as? String,
          urlStr.hasPrefix("https://"),
          let authUrl = URL(string: urlStr),
          let scheme = args["callbackScheme"] as? String,
          !scheme.isEmpty
        else {
          result(
            FlutterError(
              code: "INVALID_URL",
              message: "Expected an HTTPS authorization URL and callback scheme.",
              details: nil
            )
          )
          return
        }

        DispatchQueue.main.async {
          let session = ASWebAuthenticationSession(
            url: authUrl,
            callbackURLScheme: scheme
          ) { [weak self] callbackURL, error in
            self?.webAuthSession = nil
            if let callbackURL = callbackURL {
              result(callbackURL.absoluteString)
            } else if let err = error as? ASWebAuthenticationSessionError,
              err.code == .canceledLogin
            {
              result(nil)
            } else {
              result(
                FlutterError(
                  code: "AUTH_FAILED",
                  message: error?.localizedDescription ?? "Sign-in cancelled.",
                  details: nil
                )
              )
            }
          }
          session.presentationContextProvider = self
          session.prefersEphemeralWebBrowserSession = false
          self.webAuthSession = session
          if !session.start() {
            self.webAuthSession = nil
            result(
              FlutterError(
                code: "OPEN_FAILED",
                message: "Could not start authentication session.",
                details: nil
              )
            )
          }
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes {
      if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
        return keyWindow
      }
    }
    return scenes.first?.windows.first ?? ASPresentationAnchor()
  }
}

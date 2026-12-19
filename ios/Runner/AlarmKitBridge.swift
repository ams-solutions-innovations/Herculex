import Flutter
import Foundation
import SwiftUI
#if canImport(AlarmKit)
import AlarmKit
import AppIntents
#endif

/// The wake-up alarm on iOS 26 and later, through Apple's AlarmKit: it rings
/// with the phone on silent and over a Focus. Dart side:
/// `lib/services/platform/alarm_kit_alarm_service.dart`.
///
/// Before iOS 26 every method answers "not supported" (or nothing) and the
/// app falls back to a plain notification.
final class AlarmKitBridge {
    static let shared = AlarmKitBridge()
    /// Where the Stop or Open button leaves the sleep check-in payload until
    /// Dart picks it up (`takeOpenedPayload`).
    static let payloadKey = "herculex.alarmkit.openedPayload"
    private static let alarmIdKey = "herculex.alarmkit.alarmId"
    private var channel: FlutterMethodChannel?

    func attach(_ messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "herculex/alarmkit", binaryMessenger: messenger)
        self.channel = channel
        channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result: result) }
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        if call.method == "takeOpenedPayload" {
            let defaults = UserDefaults.standard
            let payload = defaults.string(forKey: AlarmKitBridge.payloadKey)
            defaults.removeObject(forKey: AlarmKitBridge.payloadKey)
            result(payload)
            return
        }
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            AlarmKitScheduler.handle(call, result: result)
            return
        }
        #endif
        result(call.method == "isSupported" ? false : nil)
    }

    /// One alarm at a time, so one id, kept across launches.
    static func alarmId() -> UUID {
        let defaults = UserDefaults.standard
        if let text = defaults.string(forKey: alarmIdKey), let id = UUID(uuidString: text) {
            return id
        }
        let id = UUID()
        defaults.set(id.uuidString, forKey: alarmIdKey)
        return id
    }
}

#if canImport(AlarmKit)

@available(iOS 26.0, *)
struct HerculexAlarmMetadata: AlarmMetadata {}

/// Runs when the person stops the alarm or taps its Open button: brings the
/// app forward and leaves the check-in payload for Dart.
@available(iOS 26.0, *)
struct OpenSleepCheckInIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open sleep check-in"
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Check-in")
    var payload: String

    init() {
        payload = ""
    }

    init(payload: String) {
        self.payload = payload
    }

    func perform() async throws -> some IntentResult {
        if !payload.isEmpty {
            UserDefaults.standard.set(payload, forKey: AlarmKitBridge.payloadKey)
        }
        return .result()
    }
}

@available(iOS 26.0, *)
enum AlarmKitScheduler {
    static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let manager = AlarmManager.shared
        switch call.method {
        case "isSupported":
            result(true)
        case "authorizationStatus":
            result(name(manager.authorizationState))
        case "requestAuthorization":
            Task { @MainActor in
                do {
                    result(name(try await manager.requestAuthorization()))
                } catch {
                    result("denied")
                }
            }
        case "schedule":
            let args = call.arguments as? [String: Any] ?? [:]
            Task { @MainActor in result(await schedule(args)) }
        case "cancel":
            try? manager.cancel(id: AlarmKitBridge.alarmId())
            result(true)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private static func name(_ state: AlarmManager.AuthorizationState) -> String {
        switch state {
        case .authorized: return "authorized"
        case .denied: return "denied"
        case .notDetermined: return "notDetermined"
        @unknown default: return "denied"
        }
    }

    @MainActor
    private static func schedule(_ args: [String: Any]) async -> Bool {
        guard let epochMs = (args["epochMs"] as? NSNumber)?.doubleValue,
              let title = args["title"] as? String else { return false }
        let openLabel = args["openLabel"] as? String ?? ""
        let payload = args["payload"] as? String ?? ""
        let date = Date(timeIntervalSince1970: epochMs / 1000)
        guard date > Date() else { return false }

        let manager = AlarmManager.shared
        let id = AlarmKitBridge.alarmId()
        try? manager.cancel(id: id)

        let openButton = AlarmButton(
            text: LocalizedStringResource(stringLiteral: openLabel),
            textColor: .white,
            systemImageName: "moon.zzz.fill"
        )
        let alert = makeAlert(title: title, openButton: openButton)
        let attributes = AlarmAttributes<HerculexAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            tintColor: color(args["tintHex"] as? String)
        )
        let intent = OpenSleepCheckInIntent(payload: payload)
        let configuration = AlarmManager.AlarmConfiguration<HerculexAlarmMetadata>.alarm(
            schedule: .fixed(date),
            attributes: attributes,
            stopIntent: intent,
            secondaryIntent: intent
        )
        do {
            _ = try await manager.schedule(id: id, configuration: configuration)
            return true
        } catch {
            return false
        }
    }

    /// iOS 26.1 added the form without a stop button (the system supplies it);
    /// 26.0 needs the button spelled out.
    private static func makeAlert(title: String, openButton: AlarmButton) -> AlarmPresentation.Alert {
        let resource = LocalizedStringResource(stringLiteral: title)
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(
                title: resource,
                secondaryButton: openButton,
                secondaryButtonBehavior: .custom
            )
        }
        return AlarmPresentation.Alert(
            title: resource,
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: openButton,
            secondaryButtonBehavior: .custom
        )
    }

    /// `#RRGGBB` from Dart, so the alarm wears the app's accent. The colour
    /// itself is decided in the theme, not here.
    private static func color(_ hex: String?) -> Color {
        let digits = (hex ?? "").replacingOccurrences(of: "#", with: "")
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return .accentColor }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

#endif

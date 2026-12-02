import Flutter
import UIKit
import EventKit

final class LiveCalendarPlugin: NSObject, FlutterPlugin {
  private let store = EKEventStore()
  private let queue = DispatchQueue(label: "com.max.piliplus.live-calendar")

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "com.max.piliplus/live_calendar", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(LiveCalendarPlugin(), channel: channel)
  }

  private var hasAccess: Bool {
    let status = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, *) { return status == .fullAccess }
    return status == .authorized
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "requestAccess" {
      if hasAccess { result(true); return }
      let completion: (Bool, Error?) -> Void = { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
      if #available(iOS 17.0, *) {
        store.requestFullAccessToEvents(completion: completion)
      } else {
        store.requestAccess(to: .event, completion: completion)
      }
      return
    }
    guard call.method == "upsert" || call.method == "delete" else {
      result(FlutterMethodNotImplemented); return
    }
    guard hasAccess else {
      result(FlutterError(code: "permission", message: "Calendar access denied", details: nil)); return
    }
    guard let args = call.arguments as? [String: Any], let key = args["key"] as? String,
          key.range(of: "^[0-9]+:[0-9]+$", options: .regularExpression) != nil else {
      result(FlutterError(code: "arguments", message: "Missing reservation key", details: nil)); return
    }
    queue.async {
      do {
        let marker = "[PiliPlus-Max live reservation \(key)]"
        let mappingKey = "liveCalendarEvent:" + key
        let identifier = args["eventId"] as? String ?? UserDefaults.standard.string(forKey: mappingKey)
        let candidate = identifier.flatMap { self.store.event(withIdentifier: $0) }
        var existing = candidate?.notes?.components(separatedBy: "\n").contains(marker) == true ? candidate : nil
        // EventKit identifiers may change after account/calendar synchronization.
        // Recover by our marker around the persisted start, not by event title.
        let startKey = mappingKey + ":start"
        let savedStart = UserDefaults.standard.object(forKey: startKey) as? NSNumber
        if existing == nil, let reference = savedStart ?? (args["start"] as? NSNumber) {
          let date = Date(timeIntervalSince1970: reference.doubleValue / 1000)
          let predicate = self.store.predicateForEvents(withStart: date.addingTimeInterval(-86400),
            end: date.addingTimeInterval(86400), calendars: nil)
          existing = self.store.events(matching: predicate).first {
            $0.notes?.components(separatedBy: "\n").contains(marker) == true
          }
        }
        if call.method == "delete" {
          if let event = existing { try self.store.remove(event, span: .thisEvent, commit: true) }
          UserDefaults.standard.removeObject(forKey: mappingKey)
          UserDefaults.standard.removeObject(forKey: startKey)
          DispatchQueue.main.async { result(nil) }
          return
        }
        guard let start = args["start"] as? NSNumber, let end = args["end"] as? NSNumber,
              end.doubleValue > start.doubleValue, start.doubleValue > Date().timeIntervalSince1970 * 1000 else {
          throw NSError(domain: "LiveCalendar", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid start time"])
        }
        let event = existing ?? EKEvent(eventStore: self.store)
        if existing == nil { event.calendar = self.store.defaultCalendarForNewEvents }
        guard let calendar = event.calendar, calendar.allowsContentModifications else {
          throw NSError(domain: "LiveCalendar", code: 2, userInfo: [NSLocalizedDescriptionKey: "No writable calendar"])
        }
        event.title = args["title"] as? String
        event.notes = (args["description"] as? String ?? "") + "\n" + marker
        if let link = args["url"] as? String { event.url = URL(string: link) }
        event.startDate = Date(timeIntervalSince1970: start.doubleValue / 1000)
        event.endDate = Date(timeIntervalSince1970: end.doubleValue / 1000)
        event.timeZone = TimeZone.current
        event.alarms = [EKAlarm(relativeOffset: -600)]
        try self.store.save(event, span: .thisEvent, commit: true)
        guard let id = event.eventIdentifier else {
          throw NSError(domain: "LiveCalendar", code: 3, userInfo: [NSLocalizedDescriptionKey: "Missing event identifier"])
        }
        UserDefaults.standard.set(id, forKey: mappingKey)
        UserDefaults.standard.set(start, forKey: startKey)
        DispatchQueue.main.async { result(id) }
      } catch {
        DispatchQueue.main.async { result(FlutterError(code: "calendar", message: error.localizedDescription, details: nil)) }
      }
    }
  }
}


@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    application.applicationSupportsShakeToEdit = false // Disable shake to undo
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LiveCalendarPlugin") {
      LiveCalendarPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PipPlugin") {
      PipPlugin.register(with: registrar)
    }
  }
}

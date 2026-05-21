import Flutter
import NetworkExtension

final class NativeVpnController: NSObject {
  private static let shared = NativeVpnController()
  private static let channelName = "vpn/native"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      shared.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      currentStatus(result: result)
    case "start":
      guard let arguments = call.arguments as? [String: Any],
            let rawLink = arguments["rawLink"] as? String,
            let nodeName = arguments["nodeName"] as? String,
            let protocolName = arguments["protocol"] as? String,
            let singBoxConfig = arguments["singBoxConfig"] as? String else {
        result(FlutterError(code: "bad_args", message: "Missing VPN node arguments", details: nil))
        return
      }

      let server = arguments["server"] as? String ?? ""
      let port = arguments["port"] as? Int
      start(
        nodeName: nodeName,
        rawLink: rawLink,
        protocolName: protocolName,
        server: server,
        port: port,
        singBoxConfig: singBoxConfig,
        result: result
      )
    case "stop":
      stop(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func start(
    nodeName: String,
    rawLink: String,
    protocolName: String,
    server: String,
    port: Int?,
    singBoxConfig: String,
    result: @escaping FlutterResult
  ) {
    loadOrCreateManager { manager, error in
      if let error {
        result(Self.flutterError(error, code: "load_failed"))
        return
      }
      guard let manager else {
        result(FlutterError(code: "load_failed", message: "Unable to load VPN manager", details: nil))
        return
      }

      let tunnelProtocol = NETunnelProviderProtocol()
      tunnelProtocol.providerBundleIdentifier = Self.providerBundleIdentifier()
      tunnelProtocol.serverAddress = server.isEmpty ? nodeName : server
      var providerConfiguration: [String: Any] = [
        "nodeName": nodeName,
        "rawLink": rawLink,
        "protocol": protocolName,
        "server": server,
        "singBoxConfig": singBoxConfig,
      ]
      if let port {
        providerConfiguration["port"] = port
      }
      tunnelProtocol.providerConfiguration = providerConfiguration

      manager.localizedDescription = "VPN Parser"
      manager.protocolConfiguration = tunnelProtocol
      manager.isEnabled = true
      manager.saveToPreferences { saveError in
        if let saveError {
          result(Self.flutterError(saveError, code: "save_failed"))
          return
        }

        manager.loadFromPreferences { loadError in
          if let loadError {
            result(Self.flutterError(loadError, code: "reload_failed"))
            return
          }

          do {
            try manager.connection.startVPNTunnel()
            result(nil)
          } catch {
            result(Self.flutterError(error, code: "start_failed"))
          }
        }
      }
    }
  }

  private func stop(result: @escaping FlutterResult) {
    loadManager { manager, error in
      if let error {
        result(Self.flutterError(error, code: "load_failed"))
        return
      }

      manager?.connection.stopVPNTunnel()
      result(nil)
    }
  }

  private func currentStatus(result: @escaping FlutterResult) {
    loadManager { manager, error in
      if let error {
        result(Self.flutterError(error, code: "load_failed"))
        return
      }

      guard let manager else {
        result("invalid")
        return
      }

      result(Self.statusName(manager.connection.status))
    }
  }

  private func loadOrCreateManager(
    completion: @escaping (NETunnelProviderManager?, Error?) -> Void
  ) {
    loadManager { manager, error in
      if let error {
        completion(nil, error)
        return
      }

      completion(manager ?? NETunnelProviderManager(), nil)
    }
  }

  private func loadManager(completion: @escaping (NETunnelProviderManager?, Error?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { managers, error in
      if let error {
        completion(nil, error)
        return
      }

      let providerIdentifier = Self.providerBundleIdentifier()
      let manager = managers?.first { manager in
        guard let tunnelProtocol = manager.protocolConfiguration as? NETunnelProviderProtocol else {
          return false
        }
        return tunnelProtocol.providerBundleIdentifier == providerIdentifier
      }
      completion(manager, nil)
    }
  }

  private static func providerBundleIdentifier() -> String {
    let hostIdentifier = Bundle.main.bundleIdentifier ?? "com.example.vpn"
    return "\(hostIdentifier).PacketTunnel"
  }

  private static func statusName(_ status: NEVPNStatus) -> String {
    switch status {
    case .invalid:
      return "invalid"
    case .disconnected:
      return "disconnected"
    case .connecting:
      return "connecting"
    case .connected:
      return "connected"
    case .reasserting:
      return "reasserting"
    case .disconnecting:
      return "disconnecting"
    @unknown default:
      return "unknown"
    }
  }

  private static func flutterError(_ error: Error, code: String) -> FlutterError {
    FlutterError(code: code, message: error.localizedDescription, details: nil)
  }
}

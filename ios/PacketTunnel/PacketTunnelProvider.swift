import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider {
  private var core: PacketTunnelCore?

  override func startTunnel(
    options: [String: NSObject]?,
    completionHandler: @escaping (Error?) -> Void
  ) {
    guard let tunnelProtocol = protocolConfiguration as? NETunnelProviderProtocol,
          let providerConfiguration = tunnelProtocol.providerConfiguration,
          let singBoxConfig = providerConfiguration["singBoxConfig"] as? String,
          let nodeName = providerConfiguration["nodeName"] as? String else {
      completionHandler(PacketTunnelError.missingConfiguration)
      return
    }

    let core = PacketTunnelCoreFactory.make(provider: self)
    self.core = core
    core.start(nodeName: nodeName, singBoxConfig: singBoxConfig, completionHandler: completionHandler)
  }

  override func stopTunnel(
    with reason: NEProviderStopReason,
    completionHandler: @escaping () -> Void
  ) {
    core?.stop(reason: reason) {
      self.core = nil
      completionHandler()
    }
  }

  override func handleAppMessage(
    _ messageData: Data,
    completionHandler: ((Data?) -> Void)?
  ) {
    completionHandler?(messageData)
  }
}

enum PacketTunnelError: LocalizedError {
  case missingConfiguration
  case missingCore

  var errorDescription: String? {
    switch self {
    case .missingConfiguration:
      return "VPN profile is missing the selected node configuration."
    case .missingCore:
      return "Packet tunnel is configured, but no proxy core is linked. Add sing-box Libbox.xcframework to the PacketTunnel target and replace MissingPacketTunnelCore."
    }
  }
}

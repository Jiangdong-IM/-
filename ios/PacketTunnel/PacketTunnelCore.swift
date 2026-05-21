import NetworkExtension

protocol PacketTunnelCore {
  func start(
    nodeName: String,
    singBoxConfig: String,
    completionHandler: @escaping (Error?) -> Void
  )

  func stop(reason: NEProviderStopReason, completionHandler: @escaping () -> Void)
}

enum PacketTunnelCoreFactory {
  static func make(provider: NEPacketTunnelProvider) -> PacketTunnelCore {
    MissingPacketTunnelCore()
  }
}

final class MissingPacketTunnelCore: PacketTunnelCore {
  func start(
    nodeName: String,
    singBoxConfig: String,
    completionHandler: @escaping (Error?) -> Void
  ) {
    completionHandler(PacketTunnelError.missingCore)
  }

  func stop(reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
    completionHandler()
  }
}

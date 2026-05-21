# Packet Tunnel target

This target is the native iOS VPN extension. The host app creates a
`NETunnelProviderManager` profile and passes the selected node plus a generated
sing-box JSON config into this extension.

Current state:

- `PacketTunnelProvider` receives the VPN start and stop lifecycle.
- `PacketTunnelCore` defines the core boundary.
- `MissingPacketTunnelCore` deliberately fails startup until a real proxy core is
  linked.

To make the VPN actually carry traffic:

1. Build or add a sing-box `Libbox.xcframework` for iOS.
2. Link it to the `PacketTunnel` target in Xcode.
3. Replace `PacketTunnelCoreFactory.make(provider:)` with a core implementation
   that starts sing-box using the `singBoxConfig` string.
4. Sign both `Runner` and `PacketTunnel` with a paid Apple Developer team whose
   provisioning profiles include the Network Extension packet tunnel entitlement.
5. Test on a real iPhone. Packet Tunnel behavior cannot be fully validated from
   Flutter tests or Windows.

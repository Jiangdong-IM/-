import 'package:flutter/services.dart';

import 'sing_box_config_builder.dart';
import 'subscription_parser.dart';

enum NativeVpnStatus {
  invalid,
  disconnected,
  connecting,
  connected,
  reasserting,
  disconnecting,
  unsupported,
  unknown,
}

class NativeVpnController {
  const NativeVpnController({
    MethodChannel channel = const MethodChannel('vpn/native'),
  }) : _channel = channel;

  final MethodChannel _channel;

  Future<NativeVpnStatus> status() async {
    try {
      final value = await _channel.invokeMethod<String>('status');
      return NativeVpnStatusMapper.fromNative(value);
    } on MissingPluginException {
      return NativeVpnStatus.unsupported;
    }
  }

  Future<void> start(VpnNode node) async {
    await _channel.invokeMethod<void>('start', {
      'nodeName': node.name,
      'rawLink': node.rawLink,
      'protocol': node.protocol,
      'server': node.server,
      'port': node.port,
      'singBoxConfig': SingBoxConfigBuilder.build(node),
    });
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      return;
    }
  }
}

extension NativeVpnStatusMapper on NativeVpnStatus {
  static NativeVpnStatus fromNative(String? value) {
    return switch (value) {
      'invalid' => NativeVpnStatus.invalid,
      'disconnected' => NativeVpnStatus.disconnected,
      'connecting' => NativeVpnStatus.connecting,
      'connected' => NativeVpnStatus.connected,
      'reasserting' => NativeVpnStatus.reasserting,
      'disconnecting' => NativeVpnStatus.disconnecting,
      'unsupported' => NativeVpnStatus.unsupported,
      _ => NativeVpnStatus.unknown,
    };
  }

  String get label {
    return switch (this) {
      NativeVpnStatus.invalid => '未配置',
      NativeVpnStatus.disconnected => '未连接',
      NativeVpnStatus.connecting => '连接中',
      NativeVpnStatus.connected => '已连接',
      NativeVpnStatus.reasserting => '重连中',
      NativeVpnStatus.disconnecting => '断开中',
      NativeVpnStatus.unsupported => '当前平台不支持',
      NativeVpnStatus.unknown => '未知状态',
    };
  }

  bool get isActive {
    return switch (this) {
      NativeVpnStatus.connecting ||
      NativeVpnStatus.connected ||
      NativeVpnStatus.reasserting => true,
      _ => false,
    };
  }
}

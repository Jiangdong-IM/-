import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vpn/sing_box_config_builder.dart';
import 'package:vpn/subscription_parser.dart';

void main() {
  test('builds sing-box config for VLESS websocket node', () {
    final node = SubscriptionParser.parseNodeLink(
      'vless://uuid@example.com:443?security=tls&type=ws&path=%2Fedge'
      '&host=cdn.example.com&sni=server.example.com#Test',
    );

    final config =
        jsonDecode(SingBoxConfigBuilder.build(node)) as Map<String, Object?>;
    final outbounds = config['outbounds'] as List<Object?>;
    final proxy = outbounds.first as Map<String, Object?>;
    final tls = proxy['tls'] as Map<String, Object?>;
    final transport = proxy['transport'] as Map<String, Object?>;

    expect(proxy['type'], 'vless');
    expect(proxy['server'], 'example.com');
    expect(proxy['server_port'], 443);
    expect(tls['enabled'], isTrue);
    expect(tls['server_name'], 'server.example.com');
    expect(transport['type'], 'ws');
    expect(transport['path'], '/edge');
  });
}

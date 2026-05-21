import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vpn/default_subscription.dart';
import 'package:vpn/subscription_parser.dart';

void main() {
  test('resolves sub URL into HTTPS subscription URL', () {
    final uri = SubscriptionParser.resolveSubscriptionUri(
      defaultSubscriptionUrl,
    );

    expect(uri.scheme, 'https');
    expect(uri.host, 'b.bbydy.org');
    expect(uri.path, '/api/bby/client/subscribe');
    expect(uri.queryParameters.containsKey('token'), isTrue);
  });

  test('parses base64 subscription content into multiple node types', () {
    final vmessJson = jsonEncode({
      'ps': 'VMess 香港 01',
      'add': 'vmess.example.com',
      'port': '443',
      'net': 'ws',
      'tls': 'tls',
      'scy': 'auto',
    });
    final vmess = 'vmess://${base64Encode(utf8.encode(vmessJson))}';
    final vless =
        'vless://uuid@example.com:443?security=tls&type=ws#VLESS%20香港%2002';
    final trojan =
        'trojan://password@trojan.example.com:443?sni=example.com'
        '#Trojan%20香港%2003';
    final encodedSubscription = base64Encode(
      utf8.encode('$vmess\n$vless\n$trojan\nSTATUS=traffic:ok'),
    );

    final parsed = SubscriptionParser.parse(encodedSubscription);

    expect(parsed.nodes, hasLength(3));
    expect(parsed.ignoredLineCount, 1);
    expect(parsed.nodes.map((node) => node.protocol), [
      'VMess',
      'VLESS',
      'Trojan',
    ]);
    expect(parsed.nodes[0].endpoint, 'vmess.example.com:443');
    expect(parsed.nodes[1].name, 'VLESS 香港 02');
    expect(parsed.nodes[2].security, 'tls');
  });
}

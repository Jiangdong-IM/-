import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vpn/main.dart';
import 'package:vpn/subscription_client.dart';
import 'package:vpn/subscription_parser.dart';

void main() {
  testWidgets('loads subscription and renders imported nodes', (tester) async {
    final loader = _FakeSubscriptionLoader(
      SubscriptionResult(
        sourceUri: Uri.parse('https://example.com/subscription'),
        nodes: const [
          VpnNode(
            protocol: 'VLESS',
            name: '香港 01',
            server: 'edge.example.com',
            port: 443,
            rawLink: 'vless://uuid@edge.example.com:443#香港%2001',
            transport: 'ws',
            security: 'tls',
          ),
        ],
        ignoredLineCount: 1,
      ),
    );

    await tester.pumpWidget(MyApp(loader: loader));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('subscription-url-field')),
      findsOneWidget,
    );
    expect(find.text('已识别 1 个节点'), findsOneWidget);
    expect(find.text('香港 01'), findsOneWidget);
    expect(find.text('edge.example.com:443'), findsOneWidget);
    expect(find.text('VLESS'), findsOneWidget);
  });
}

class _FakeSubscriptionLoader implements SubscriptionLoader {
  _FakeSubscriptionLoader(this.result);

  final SubscriptionResult result;

  @override
  Future<SubscriptionResult> load(String input) async => result;
}

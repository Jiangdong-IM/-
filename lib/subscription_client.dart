import 'package:http/http.dart' as http;

import 'subscription_parser.dart';

abstract class SubscriptionLoader {
  Future<SubscriptionResult> load(String input);
}

class SubscriptionResult {
  const SubscriptionResult({
    required this.sourceUri,
    required this.nodes,
    required this.ignoredLineCount,
  });

  final Uri sourceUri;
  final List<VpnNode> nodes;
  final int ignoredLineCount;
}

class SubscriptionLoadException implements Exception {
  const SubscriptionLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

class HttpSubscriptionLoader implements SubscriptionLoader {
  HttpSubscriptionLoader({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<SubscriptionResult> load(String input) async {
    final sourceUri = SubscriptionParser.resolveSubscriptionUri(input);
    final response = await _client.get(
      sourceUri,
      headers: const {
        'Accept': 'text/plain, application/octet-stream, */*',
        'User-Agent': 'Shadowrocket/1948 CFNetwork/1496.0.7 Darwin/23.5.0',
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SubscriptionLoadException('订阅请求失败，状态码 ${response.statusCode}');
    }

    final parsed = SubscriptionParser.parse(response.body);
    if (parsed.nodes.isEmpty) {
      throw const SubscriptionLoadException('订阅内容中没有识别到节点');
    }

    return SubscriptionResult(
      sourceUri: sourceUri,
      nodes: parsed.nodes,
      ignoredLineCount: parsed.ignoredLineCount,
    );
  }
}

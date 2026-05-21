import 'dart:convert';

import 'subscription_parser.dart';

class SingBoxConfigBuilder {
  const SingBoxConfigBuilder._();

  static String build(VpnNode node) {
    final outbound = _buildOutbound(node);

    return const JsonEncoder.withIndent('  ').convert({
      'log': {'level': 'info', 'timestamp': true},
      'dns': {
        'servers': [
          {'tag': 'remote', 'address': 'tls://1.1.1.1'},
          {'tag': 'local', 'address': 'local'},
        ],
        'final': 'remote',
      },
      'inbounds': [
        {
          'type': 'tun',
          'tag': 'tun-in',
          'address': ['172.19.0.1/30'],
          'mtu': 9000,
          'auto_route': true,
          'strict_route': true,
          'sniff': true,
        },
      ],
      'outbounds': [
        outbound,
        {'type': 'direct', 'tag': 'direct'},
        {'type': 'block', 'tag': 'block'},
      ],
      'route': {'auto_detect_interface': true, 'final': 'proxy'},
    });
  }

  static Map<String, Object?> _buildOutbound(VpnNode node) {
    return switch (node.protocol.toLowerCase()) {
      'vless' => _buildVless(node),
      'vmess' => _buildVmess(node),
      'trojan' => _buildTrojan(node),
      _ => throw UnsupportedError('暂不支持连接 ${node.protocol} 节点'),
    };
  }

  static Map<String, Object?> _buildVless(VpnNode node) {
    final uri = Uri.parse(node.rawLink);
    final params = uri.queryParameters;
    final security = params['security'] ?? '';

    return _withoutNulls({
      'type': 'vless',
      'tag': 'proxy',
      'server': uri.host,
      'server_port': uri.hasPort ? uri.port : 443,
      'uuid': uri.userInfo,
      'flow': _emptyToNull(params['flow']),
      'tls': _buildTls(params, security),
      'transport': _buildTransport(params),
    });
  }

  static Map<String, Object?> _buildTrojan(VpnNode node) {
    final uri = Uri.parse(node.rawLink);
    final params = uri.queryParameters;

    return _withoutNulls({
      'type': 'trojan',
      'tag': 'proxy',
      'server': uri.host,
      'server_port': uri.hasPort ? uri.port : 443,
      'password': uri.userInfo,
      'tls': _buildTls(params, params['security'] ?? 'tls'),
      'transport': _buildTransport(params),
    });
  }

  static Map<String, Object?> _buildVmess(VpnNode node) {
    final encoded = node.rawLink.substring('vmess://'.length);
    final decoded = utf8.decode(base64.decode(_normalizeBase64(encoded)));
    final data = jsonDecode(decoded) as Map<String, Object?>;
    final params = <String, String>{
      'type': (data['net'] ?? '').toString(),
      'host': (data['host'] ?? '').toString(),
      'path': (data['path'] ?? '').toString(),
      'serviceName': (data['path'] ?? '').toString(),
      'security': (data['tls'] ?? '').toString(),
      'sni': (data['sni'] ?? '').toString(),
    };

    return _withoutNulls({
      'type': 'vmess',
      'tag': 'proxy',
      'server': (data['add'] ?? '').toString(),
      'server_port': int.tryParse((data['port'] ?? '443').toString()) ?? 443,
      'uuid': (data['id'] ?? '').toString(),
      'security': _emptyToNull((data['scy'] ?? '').toString()),
      'alter_id': int.tryParse((data['aid'] ?? '0').toString()) ?? 0,
      'tls': _buildTls(params, params['security'] ?? ''),
      'transport': _buildTransport(params),
    });
  }

  static Map<String, Object?>? _buildTls(
    Map<String, String> params,
    String security,
  ) {
    final normalized = security.toLowerCase();
    final enabled =
        normalized == 'tls' ||
        normalized == 'reality' ||
        (params['sni'] ?? '').isNotEmpty;
    if (!enabled) {
      return null;
    }

    return _withoutNulls({
      'enabled': true,
      'server_name': _emptyToNull(params['sni'] ?? params['peer']),
      'utls': {'enabled': true, 'fingerprint': params['fp'] ?? 'chrome'},
      'reality': normalized == 'reality'
          ? _withoutNulls({
              'enabled': true,
              'public_key': _emptyToNull(params['pbk']),
              'short_id': _emptyToNull(params['sid']),
            })
          : null,
    });
  }

  static Map<String, Object?>? _buildTransport(Map<String, String> params) {
    final type = (params['type'] ?? params['net'] ?? '').toLowerCase();

    return switch (type) {
      'ws' => _withoutNulls({
        'type': 'ws',
        'path': _emptyToNull(params['path']),
        'headers': _emptyToNull(params['host']) == null
            ? null
            : {'Host': params['host']},
      }),
      'grpc' => _withoutNulls({
        'type': 'grpc',
        'service_name': _emptyToNull(params['serviceName'] ?? params['path']),
      }),
      'http' => _withoutNulls({
        'type': 'http',
        'host': _emptyToNull(params['host']),
        'path': _emptyToNull(params['path']),
      }),
      'httpupgrade' => _withoutNulls({
        'type': 'httpupgrade',
        'host': _emptyToNull(params['host']),
        'path': _emptyToNull(params['path']),
      }),
      '' || 'tcp' => null,
      _ => {'type': type},
    };
  }

  static String _normalizeBase64(String value) {
    var normalized = value.trim().replaceAll('-', '+').replaceAll('_', '/');
    final remainder = normalized.length % 4;
    if (remainder > 0) {
      normalized = normalized.padRight(normalized.length + 4 - remainder, '=');
    }
    return normalized;
  }

  static String? _emptyToNull(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  static Map<String, Object?> _withoutNulls(Map<String, Object?> value) {
    return {
      for (final entry in value.entries)
        if (entry.value != null) entry.key: entry.value,
    };
  }
}

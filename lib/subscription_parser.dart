import 'dart:convert';

class VpnNode {
  const VpnNode({
    required this.protocol,
    required this.name,
    required this.server,
    required this.port,
    required this.rawLink,
    this.transport = '',
    this.security = '',
    this.method = '',
  });

  final String protocol;
  final String name;
  final String server;
  final int? port;
  final String rawLink;
  final String transport;
  final String security;
  final String method;

  String get endpoint {
    if (server.isEmpty) {
      return '';
    }
    if (port == null) {
      return server;
    }
    return '$server:$port';
  }
}

class ParsedSubscription {
  const ParsedSubscription({
    required this.nodes,
    required this.ignoredLineCount,
    required this.decodedContent,
  });

  final List<VpnNode> nodes;
  final int ignoredLineCount;
  final String decodedContent;
}

class SubscriptionParser {
  const SubscriptionParser._();

  static final RegExp _nodeLinkStart = RegExp(
    r'^(ss|ssr|vmess|vless|trojan|hysteria2|hy2)://',
    caseSensitive: false,
  );

  static final RegExp _nodeLinkInline = RegExp(
    r'(ssr|ss|vmess|vless|trojan|hysteria2|hy2)://\S+',
    caseSensitive: false,
  );

  static Uri resolveSubscriptionUri(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('请输入订阅 URL');
    }

    final resolved = trimmed.toLowerCase().startsWith('sub://')
        ? _decodeBase64Required(trimmed.substring('sub://'.length)).trim()
        : trimmed;
    final uri = Uri.tryParse(resolved);

    if (uri == null || !uri.hasScheme) {
      throw const FormatException('订阅 URL 格式不正确');
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw FormatException('不支持的订阅协议: ${uri.scheme}');
    }

    return uri;
  }

  static ParsedSubscription parse(String content) {
    final decodedContent = decodeSubscriptionContent(content);
    final nodes = <VpnNode>[];
    var ignoredLineCount = 0;

    for (final line in const LineSplitter().convert(decodedContent)) {
      final trimmed = _stripBom(line).trim();
      if (trimmed.isEmpty) {
        continue;
      }

      if (_nodeLinkStart.hasMatch(trimmed)) {
        nodes.add(parseNodeLink(trimmed));
        continue;
      }

      final matches = _nodeLinkInline.allMatches(trimmed).toList();
      if (matches.isNotEmpty) {
        nodes.addAll(matches.map((match) => parseNodeLink(match.group(0)!)));
      } else {
        ignoredLineCount++;
      }
    }

    return ParsedSubscription(
      nodes: nodes,
      ignoredLineCount: ignoredLineCount,
      decodedContent: decodedContent,
    );
  }

  static String decodeSubscriptionContent(String content) {
    var current = _stripBom(content.trim());

    for (var i = 0; i < 2; i++) {
      final decoded = _tryDecodeBase64Text(current);
      if (decoded == null) {
        break;
      }

      final cleaned = _stripBom(decoded.trim());
      if (!_looksLikeSubscription(cleaned)) {
        break;
      }
      current = cleaned;
    }

    return current;
  }

  static VpnNode parseNodeLink(String rawLink) {
    final schemeEnd = rawLink.indexOf('://');
    final scheme = schemeEnd == -1
        ? 'unknown'
        : rawLink.substring(0, schemeEnd).toLowerCase();

    return switch (scheme) {
      'ss' => _parseShadowsocks(rawLink),
      'ssr' => _parseShadowsocksR(rawLink),
      'vmess' => _parseVmess(rawLink),
      'vless' => _parseUriNode(rawLink, 'VLESS'),
      'trojan' => _parseUriNode(rawLink, 'Trojan', defaultSecurity: 'tls'),
      'hysteria2' || 'hy2' => _parseUriNode(rawLink, 'Hysteria2'),
      _ => VpnNode(
        protocol: scheme.toUpperCase(),
        name: scheme.toUpperCase(),
        server: '',
        port: null,
        rawLink: rawLink,
      ),
    };
  }

  static bool _looksLikeSubscription(String value) {
    return _nodeLinkInline.hasMatch(value) ||
        value.contains('proxies:') ||
        value.contains('STATUS=');
  }

  static VpnNode _parseVmess(String rawLink) {
    final encoded = rawLink.substring('vmess://'.length);
    final decoded = _tryDecodeBase64Text(encoded);

    if (decoded != null && decoded.trimLeft().startsWith('{')) {
      try {
        final data = jsonDecode(decoded) as Map<String, Object?>;
        final name = _firstNonEmpty([
          _asString(data['ps']),
          _asString(data['remarks']),
          _asString(data['name']),
        ]);
        final server = _asString(data['add']);
        final port = int.tryParse(_asString(data['port']));
        final transport = _asString(data['net']);
        final security = _firstNonEmpty([
          _asString(data['tls']),
          _asString(data['security']),
          _asString(data['scy']),
        ]);

        return VpnNode(
          protocol: 'VMess',
          name: _fallbackName(name, 'VMess', server, port),
          server: server,
          port: port,
          rawLink: rawLink,
          transport: transport,
          security: security,
          method: _asString(data['scy']),
        );
      } on FormatException {
        return _parseUriNode(rawLink, 'VMess');
      } on TypeError {
        return _parseUriNode(rawLink, 'VMess');
      }
    }

    return _parseUriNode(rawLink, 'VMess');
  }

  static VpnNode _parseUriNode(
    String rawLink,
    String protocol, {
    String defaultSecurity = '',
  }) {
    final uri = Uri.tryParse(rawLink);
    if (uri == null) {
      return VpnNode(
        protocol: protocol,
        name: protocol,
        server: '',
        port: null,
        rawLink: rawLink,
      );
    }

    final params = uri.queryParameters;
    final transport = _firstNonEmpty([
      params['type'] ?? '',
      params['transport'] ?? '',
      params['network'] ?? '',
    ]);
    final security = _firstNonEmpty([
      params['security'] ?? '',
      params['tls'] ?? '',
      defaultSecurity,
    ]);
    final name = _friendlyName(uri.fragment);

    return VpnNode(
      protocol: protocol,
      name: _fallbackName(
        name,
        protocol,
        uri.host,
        uri.hasPort ? uri.port : null,
      ),
      server: uri.host,
      port: uri.hasPort ? uri.port : null,
      rawLink: rawLink,
      transport: transport,
      security: security,
      method: uri.userInfo,
    );
  }

  static VpnNode _parseShadowsocks(String rawLink) {
    final name = _friendlyName(_fragmentFromRawLink(rawLink));
    final withoutScheme = rawLink.substring('ss://'.length);
    final withoutFragment = _beforeFragment(withoutScheme);

    final atIndex = withoutFragment.indexOf('@');
    if (atIndex != -1) {
      final uri = Uri.tryParse(rawLink);
      final userInfo = uri == null
          ? withoutFragment.substring(0, atIndex)
          : uri.userInfo;
      final decodedUserInfo =
          _tryDecodeBase64Text(userInfo) ?? _decodeComponent(userInfo);
      final method = decodedUserInfo.split(':').first;
      final server = uri?.host ?? '';
      final port = uri != null && uri.hasPort ? uri.port : null;

      return VpnNode(
        protocol: 'Shadowsocks',
        name: _fallbackName(name, 'Shadowsocks', server, port),
        server: server,
        port: port,
        rawLink: rawLink,
        method: method,
      );
    }

    final encoded = _beforeQuery(withoutFragment);
    final decoded = _tryDecodeBase64Text(encoded);
    if (decoded != null) {
      final parsed = _parseCredentialEndpoint(decoded);
      return VpnNode(
        protocol: 'Shadowsocks',
        name: _fallbackName(name, 'Shadowsocks', parsed.host, parsed.port),
        server: parsed.host,
        port: parsed.port,
        rawLink: rawLink,
        method: parsed.method,
      );
    }

    return VpnNode(
      protocol: 'Shadowsocks',
      name: _fallbackName(name, 'Shadowsocks', '', null),
      server: '',
      port: null,
      rawLink: rawLink,
    );
  }

  static VpnNode _parseShadowsocksR(String rawLink) {
    final encoded = rawLink.substring('ssr://'.length);
    final decoded = _tryDecodeBase64Text(encoded);
    if (decoded == null) {
      return VpnNode(
        protocol: 'SSR',
        name: 'SSR',
        server: '',
        port: null,
        rawLink: rawLink,
      );
    }

    final split = decoded.split('/?');
    final main = split.first;
    final params = split.length > 1
        ? _parseQuery(split[1])
        : <String, String>{};
    final pieces = main.split(':');

    if (pieces.length < 6) {
      return VpnNode(
        protocol: 'SSR',
        name: 'SSR',
        server: '',
        port: null,
        rawLink: rawLink,
      );
    }

    final server = pieces[0];
    final port = int.tryParse(pieces[1]);
    final name = _tryDecodeBase64Text(params['remarks'] ?? '') ?? '';

    return VpnNode(
      protocol: 'SSR',
      name: _fallbackName(name, 'SSR', server, port),
      server: server,
      port: port,
      rawLink: rawLink,
      transport: pieces[2],
      method: pieces[3],
      security: pieces[4],
    );
  }

  static _CredentialEndpoint _parseCredentialEndpoint(String value) {
    final trimmed = _beforeQuery(_beforeFragment(value.trim()));
    final atIndex = trimmed.lastIndexOf('@');
    if (atIndex == -1) {
      return const _CredentialEndpoint(host: '', port: null, method: '');
    }

    final credential = trimmed.substring(0, atIndex);
    final endpoint = _parseEndpoint(trimmed.substring(atIndex + 1));
    return _CredentialEndpoint(
      host: endpoint.host,
      port: endpoint.port,
      method: credential.split(':').first,
    );
  }

  static _Endpoint _parseEndpoint(String value) {
    final endpoint = value.trim();
    if (endpoint.startsWith('[')) {
      final closeIndex = endpoint.indexOf(']');
      if (closeIndex != -1) {
        final host = endpoint.substring(1, closeIndex);
        final rest = endpoint.substring(closeIndex + 1);
        return _Endpoint(
          host: host,
          port: rest.startsWith(':') ? int.tryParse(rest.substring(1)) : null,
        );
      }
    }

    final portSeparator = endpoint.lastIndexOf(':');
    if (portSeparator == -1) {
      return _Endpoint(host: endpoint, port: null);
    }

    return _Endpoint(
      host: endpoint.substring(0, portSeparator),
      port: int.tryParse(endpoint.substring(portSeparator + 1)),
    );
  }

  static Map<String, String> _parseQuery(String query) {
    final params = <String, String>{};
    for (final piece in query.split('&')) {
      final equalsIndex = piece.indexOf('=');
      if (equalsIndex == -1) {
        continue;
      }
      params[piece.substring(0, equalsIndex)] = piece.substring(
        equalsIndex + 1,
      );
    }
    return params;
  }

  static String _fallbackName(
    String name,
    String protocol,
    String server,
    int? port,
  ) {
    final cleaned = name.trim();
    if (cleaned.isNotEmpty) {
      return cleaned;
    }
    if (server.isEmpty) {
      return '$protocol 节点';
    }
    if (port == null) {
      return '$protocol $server';
    }
    return '$protocol $server:$port';
  }

  static String _firstNonEmpty(Iterable<String> values) {
    for (final value in values) {
      if (value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return '';
  }

  static String _asString(Object? value) {
    if (value == null) {
      return '';
    }
    return value.toString();
  }

  static String _fragmentFromRawLink(String rawLink) {
    final fragmentIndex = rawLink.indexOf('#');
    if (fragmentIndex == -1) {
      return '';
    }
    return rawLink.substring(fragmentIndex + 1);
  }

  static String _friendlyName(String value) {
    return _decodeComponent(value).trim();
  }

  static String _decodeComponent(String value) {
    try {
      return Uri.decodeComponent(value);
    } on FormatException {
      return value;
    }
  }

  static String _beforeFragment(String value) {
    final fragmentIndex = value.indexOf('#');
    if (fragmentIndex == -1) {
      return value;
    }
    return value.substring(0, fragmentIndex);
  }

  static String _beforeQuery(String value) {
    final queryIndex = value.indexOf('?');
    if (queryIndex == -1) {
      return value;
    }
    return value.substring(0, queryIndex);
  }

  static String _stripBom(String value) {
    if (value.startsWith('\uFEFF')) {
      return value.substring(1);
    }
    return value;
  }

  static String _decodeBase64Required(String value) {
    final decoded = _tryDecodeBase64Text(value);
    if (decoded == null) {
      throw const FormatException('sub:// 后面的内容不是有效 Base64');
    }
    return decoded;
  }

  static String? _tryDecodeBase64Text(String value) {
    final normalized = _normalizeBase64(value);
    if (normalized == null) {
      return null;
    }

    try {
      return utf8.decode(base64.decode(normalized), allowMalformed: true);
    } on FormatException {
      return null;
    }
  }

  static String? _normalizeBase64(String value) {
    var normalized = value.trim().replaceAll(RegExp(r'\s+'), '');
    if (normalized.isEmpty ||
        !RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(normalized)) {
      return null;
    }

    normalized = normalized.replaceAll('-', '+').replaceAll('_', '/');
    final remainder = normalized.length % 4;
    if (remainder == 1) {
      return null;
    }
    if (remainder > 0) {
      normalized = normalized.padRight(
        normalized.length + (4 - remainder),
        '=',
      );
    }
    return normalized;
  }
}

class _Endpoint {
  const _Endpoint({required this.host, required this.port});

  final String host;
  final int? port;
}

class _CredentialEndpoint extends _Endpoint {
  const _CredentialEndpoint({
    required super.host,
    required super.port,
    required this.method,
  });

  final String method;
}

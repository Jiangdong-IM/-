import 'package:flutter/material.dart';

import 'default_subscription.dart';
import 'native_vpn_controller.dart';
import 'subscription_client.dart';
import 'subscription_parser.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    SubscriptionLoader? loader,
    NativeVpnController? vpnController,
  }) : _loader = loader,
       _vpnController = vpnController;

  final SubscriptionLoader? _loader;
  final NativeVpnController? _vpnController;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VPN 节点解析',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF17212B),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFD8DEE6)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFD8DEE6)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.4),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(112, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(96, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
      home: SubscriptionHomePage(
        loader: _loader ?? HttpSubscriptionLoader(),
        vpnController: _vpnController ?? const NativeVpnController(),
      ),
    );
  }
}

class SubscriptionHomePage extends StatefulWidget {
  const SubscriptionHomePage({
    super.key,
    required this.loader,
    required this.vpnController,
  });

  final SubscriptionLoader loader;
  final NativeVpnController vpnController;

  @override
  State<SubscriptionHomePage> createState() => _SubscriptionHomePageState();
}

class _SubscriptionHomePageState extends State<SubscriptionHomePage> {
  late final TextEditingController _controller;
  var _nodes = <VpnNode>[];
  Uri? _sourceUri;
  String? _error;
  String? _vpnError;
  String? _activeRawLink;
  var _ignoredLineCount = 0;
  var _isLoading = false;
  var _vpnStatus = NativeVpnStatus.unknown;
  var _vpnBusy = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: defaultSubscriptionUrl);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshVpnStatus();
      _loadSubscription();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadSubscription() async {
    final input = _controller.text.trim();
    if (input.isEmpty || _isLoading) {
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await widget.loader.load(input);
      if (!mounted) {
        return;
      }

      setState(() {
        _nodes = result.nodes;
        _sourceUri = result.sourceUri;
        _ignoredLineCount = result.ignoredLineCount;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _nodes = [];
        _sourceUri = null;
        _ignoredLineCount = 0;
        _error = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _refreshVpnStatus() async {
    final status = await widget.vpnController.status();
    if (!mounted) {
      return;
    }

    setState(() {
      _vpnStatus = status;
      if (!status.isActive) {
        _activeRawLink = null;
      }
    });
  }

  Future<void> _toggleVpn(VpnNode node) async {
    if (_vpnBusy) {
      return;
    }

    setState(() {
      _vpnBusy = true;
      _vpnError = null;
    });

    try {
      if (_vpnStatus.isActive && _activeRawLink == node.rawLink) {
        await widget.vpnController.stop();
        _activeRawLink = null;
      } else {
        await widget.vpnController.start(node);
        _activeRawLink = node.rawLink;
      }
      await _refreshVpnStatus();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _vpnError = error.toString();
      });
      await _refreshVpnStatus();
    } finally {
      if (mounted) {
        setState(() {
          _vpnBusy = false;
        });
      }
    }
  }

  void _clear() {
    setState(() {
      _controller.clear();
      _nodes = [];
      _sourceUri = null;
      _error = null;
      _ignoredLineCount = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('VPN 节点解析')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('subscription-url-field'),
                controller: _controller,
                minLines: 2,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: '订阅 URL',
                  prefixIcon: const Icon(Icons.link),
                  suffixIcon: IconButton(
                    tooltip: '恢复默认',
                    onPressed: () {
                      _controller.text = defaultSubscriptionUrl;
                    },
                    icon: const Icon(Icons.restart_alt),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('parse-subscription-button'),
                      onPressed: _isLoading ? null : _loadSubscription,
                      icon: _isLoading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_download_outlined),
                      label: Text(_isLoading ? '解析中' : '解析'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _clear,
                    icon: const Icon(Icons.clear),
                    label: const Text('清空'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _StatusPanel(
                nodeCount: _nodes.length,
                sourceUri: _sourceUri,
                ignoredLineCount: _ignoredLineCount,
                error: _error,
                vpnStatus: _vpnStatus,
                vpnError: _vpnError,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _buildBody(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return _MessageState(
        key: const ValueKey('error-state'),
        icon: Icons.error_outline,
        title: '解析失败',
        detail: _error!,
      );
    }

    if (_nodes.isEmpty) {
      return const _MessageState(
        key: ValueKey('empty-state'),
        icon: Icons.dns_outlined,
        title: '等待解析订阅',
        detail: '节点会显示在这里',
      );
    }

    return ListView.separated(
      key: const ValueKey('node-list'),
      itemCount: _nodes.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final node = _nodes[index];
        return _NodeTile(
          node: node,
          isActive: _activeRawLink == node.rawLink && _vpnStatus.isActive,
          isBusy: _vpnBusy,
          onToggle: () => _toggleVpn(node),
        );
      },
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.nodeCount,
    required this.sourceUri,
    required this.ignoredLineCount,
    required this.error,
    required this.vpnStatus,
    required this.vpnError,
  });

  final int nodeCount;
  final Uri? sourceUri;
  final int ignoredLineCount;
  final String? error;
  final NativeVpnStatus vpnStatus;
  final String? vpnError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = error == null
        ? const Color(0xFF0F766E)
        : theme.colorScheme.error;
    final host = sourceUri?.host ?? '-';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFD8DEE6)),
      ),
      child: Row(
        children: [
          Icon(
            error == null ? Icons.check_circle_outline : Icons.warning_amber,
            color: statusColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error == null ? '已识别 $nodeCount 个节点' : '未完成解析',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: const Color(0xFF17212B),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '来源 $host · VPN ${vpnStatus.label} · 忽略 $ignoredLineCount 行元数据',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF5D6875),
                  ),
                ),
                if (vpnError != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    vpnError!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({
    required this.node,
    required this.isActive,
    required this.isBusy,
    required this.onToggle,
  });

  final VpnNode node;
  final bool isActive;
  final bool isBusy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFD8DEE6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProtocolBadge(protocol: node.protocol),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF17212B),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  node.endpoint.isEmpty ? '未解析到服务器' : node.endpoint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF5D6875),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (node.transport.isNotEmpty)
                      _MetaChip(
                        icon: Icons.route_outlined,
                        label: node.transport,
                      ),
                    if (node.security.isNotEmpty)
                      _MetaChip(icon: Icons.lock_outline, label: node.security),
                    if (node.method.isNotEmpty)
                      _MetaChip(icon: Icons.tune, label: node.method),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: isActive ? '断开' : '连接',
            onPressed: isBusy ? null : onToggle,
            icon: Icon(isActive ? Icons.stop : Icons.power_settings_new),
          ),
        ],
      ),
    );
  }
}

class _ProtocolBadge extends StatelessWidget {
  const _ProtocolBadge({required this.protocol});

  final String protocol;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 66,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE7F5F2),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFFB9DDD6)),
      ),
      child: Text(
        protocol,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: const Color(0xFF0F5F58),
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F7),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF4B5563)),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: const Color(0xFF4B5563),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: const Color(0xFF8A96A3)),
          const SizedBox(height: 10),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF17212B),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              detail,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF5D6875),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

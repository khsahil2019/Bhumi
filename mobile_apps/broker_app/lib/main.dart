import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/theme.dart';
import 'screens/assigned_properties_screen.dart';
import 'screens/broker_auth_screen.dart';
import 'screens/broker_dashboard_screen.dart';
import 'screens/broker_splash_screen.dart';
import 'screens/earnings_referrals_screen.dart';
import 'screens/leads_screen.dart';

void main() {
  runApp(const PropertyNetworkBrokerApp());
}

class PropertyNetworkBrokerApp extends StatelessWidget {
  final BrokerApiClient? apiClient;
  final bool showSplash;

  const PropertyNetworkBrokerApp({
    super.key,
    this.apiClient,
    this.showSplash = true,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bhumi Partner',
      debugShowCheckedModeBanner: false,
      theme: BrokerTheme.lightTheme,
      home: BrokerRootShell(
        api: apiClient ?? BrokerApiClient(),
        showSplash: showSplash,
      ),
    );
  }
}

class BrokerRootShell extends StatefulWidget {
  final BrokerApiClient api;
  final bool showSplash;

  const BrokerRootShell({
    super.key,
    required this.api,
    this.showSplash = true,
  });

  @override
  State<BrokerRootShell> createState() => _BrokerRootShellState();
}

class _BrokerRootShellState extends State<BrokerRootShell> {
  late bool _showingSplash;
  int _index = 0;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _showingSplash = widget.showSplash;
  }

  Future<void> _refreshUnread() async {
    if (widget.api.accessToken == null) return;
    try {
      final raw = await widget.api.getRaw('/notifications') as Map<String, dynamic>;
      if (mounted) setState(() => _unread = (raw['unreadCount'] as num?)?.toInt() ?? 0);
    } catch (_) {}
  }

  Future<void> _openNotifications() async {
    try {
      final items = await widget.api.get('/notifications') as List<dynamic>;
      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Partner Alerts',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
                    ),
                    TextButton(
                      onPressed: () async {
                        await widget.api.post('/notifications/read-all', {});
                        if (ctx.mounted) Navigator.pop(ctx);
                        _refreshUnread();
                      },
                      child: const Text('Mark All Read', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: items.isEmpty
                      ? const Center(child: Text('No notifications yet.', style: TextStyle(color: BrokerTheme.mutedText)))
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final n = items[idx] as Map<String, dynamic>;
                            final isRead = n['is_read'] == true;
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isRead ? BrokerTheme.lightGrey : BrokerTheme.goldSoft,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isRead ? BrokerTheme.border : BrokerTheme.gold.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    isRead ? Icons.notifications_none : Icons.notifications_active,
                                    color: isRead ? BrokerTheme.mutedText : BrokerTheme.navy,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          n['title']?.toString() ?? '',
                                          style: const TextStyle(fontWeight: FontWeight.w700, color: BrokerTheme.navy),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          n['body']?.toString() ?? '',
                                          style: const TextStyle(fontSize: 12.5, color: BrokerTheme.slateText),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
      _refreshUnread();
    } catch (_) {}
  }

  Future<void> _logout() async {
    await widget.api.logout();
    if (!mounted) return;
    setState(() {
      _index = 0;
      _unread = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showingSplash) {
      return BhumiPartnerSplashScreen(
        onComplete: () {
          if (mounted) setState(() => _showingSplash = false);
        },
      );
    }

    if (widget.api.accessToken == null || widget.api.currentUser?['mustChangePassword'] == true) {
      return BrokerAuthScreen(
        api: widget.api,
        onAuthenticated: () {
          setState(() {});
          _refreshUnread();
        },
      );
    }

    final pages = [
      BrokerDashboardScreen(
        api: widget.api,
        onNavigateTab: (i) => setState(() => _index = i),
      ),
      AssignedPropertiesScreen(api: widget.api),
      BrokerLeadsScreen(api: widget.api),
      EarningsAndReferralsScreen(api: widget.api, onLogout: _logout),
    ];

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: const Row(
          children: [
            BhumiPartnerLogoMark(size: 32),
            SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BHUMI PARTNER',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 1.8,
                  ),
                ),
                Text(
                  'Authorized Broker Workspace',
                  style: TextStyle(fontSize: 10, color: BrokerTheme.goldBright, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton(
              onPressed: _openNotifications,
              style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.1)),
              icon: Badge(
                isLabelVisible: _unread > 0,
                backgroundColor: BrokerTheme.goldBright,
                textColor: BrokerTheme.navyDeep,
                label: Text('$_unread'),
                child: const Icon(Icons.notifications_outlined, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
      body: pages[_index],
      bottomNavigationBar: _BhumiPartnerFloatingBottomNav(
        selectedIndex: _index,
        onSelect: (i) => setState(() => _index = i),
      ),
    );
  }
}

class _BhumiPartnerFloatingBottomNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _BhumiPartnerFloatingBottomNav({
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.dashboard_outlined, Icons.dashboard_rounded, 'Dashboard'),
      (Icons.apartment_outlined, Icons.apartment_rounded, 'Assigned'),
      (Icons.people_outline_rounded, Icons.people_rounded, 'Leads'),
      (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Earnings'),
    ];

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: BrokerTheme.border),
          boxShadow: [
            BoxShadow(
              color: BrokerTheme.navyDeep.withValues(alpha: 0.14),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: List.generate(items.length, (i) {
            final item = items[i];
            final active = i == selectedIndex;
            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration: BoxDecoration(
                    gradient: active ? BrokerTheme.heroGradient : null,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        active ? item.$2 : item.$1,
                        size: 21,
                        color: active ? BrokerTheme.goldBright : BrokerTheme.mutedText,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                          color: active ? Colors.white : BrokerTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

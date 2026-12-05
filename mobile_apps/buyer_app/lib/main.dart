import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/theme.dart';
import 'screens/auth_screen.dart';
import 'screens/enquiries_screen.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/wishlist_screen.dart';

void main() {
  runApp(const PropertyNetworkBuyerApp());
}

class PropertyNetworkBuyerApp extends StatelessWidget {
  final BuyerApiClient? apiClient;
  final bool showSplash;

  const PropertyNetworkBuyerApp({
    super.key,
    this.apiClient,
    this.showSplash = true,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bhumi',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: BuyerRootShell(
        api: apiClient ?? BuyerApiClient(),
        showSplash: showSplash,
      ),
    );
  }
}

class BuyerRootShell extends StatefulWidget {
  final BuyerApiClient api;
  final bool showSplash;

  const BuyerRootShell({
    super.key,
    required this.api,
    this.showSplash = true,
  });

  @override
  State<BuyerRootShell> createState() => _BuyerRootShellState();
}

class _BuyerRootShellState extends State<BuyerRootShell> {
  late bool _showingSplash;
  int _index = 0;
  String? _searchCategory;
  String? _searchQuery;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _showingSplash = widget.showSplash;
  }

  Future<void> _refreshUnread() async {
    if (widget.api.accessToken == null) return;
    try {
      final raw = await widget.api.getRaw('/notifications') as Map<String, dynamic>;
      if (mounted) {
        setState(() => _unreadNotifications = (raw['unreadCount'] as num?)?.toInt() ?? 0);
      }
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
                      'Notifications & Price Alerts',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.navy),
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
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.notifications_none_rounded, size: 48, color: AppTheme.mutedText),
                              SizedBox(height: 10),
                              Text('No notifications yet.', style: TextStyle(color: AppTheme.mutedText)),
                            ],
                          ),
                        )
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
                                color: isRead ? AppTheme.lightGrey : AppTheme.goldSoft,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isRead ? AppTheme.border : AppTheme.gold.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    isRead ? Icons.notifications_none : Icons.notifications_active,
                                    color: isRead ? AppTheme.mutedText : AppTheme.navy,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          n['title']?.toString() ?? '',
                                          style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.navy),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          n['body']?.toString() ?? '',
                                          style: const TextStyle(fontSize: 12.5, color: AppTheme.slateText),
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
      _unreadNotifications = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showingSplash) {
      return BhumiSplashScreen(
        onComplete: () {
          if (mounted) setState(() => _showingSplash = false);
        },
      );
    }

    if (widget.api.accessToken == null) {
      return BuyerAuthScreen(
        api: widget.api,
        onAuthenticated: () {
          setState(() {});
          _refreshUnread();
        },
      );
    }

    final pages = [
      BuyerHomeScreen(
        api: widget.api,
        onOpenSearch: (cat, q) => setState(() {
          _searchCategory = cat;
          _searchQuery = q;
          _index = 1;
        }),
      ),
      BuyerSearchScreen(
        key: ValueKey('$_searchCategory-$_searchQuery'),
        api: widget.api,
        initialCategory: _searchCategory,
        initialQuery: _searchQuery,
      ),
      WishlistScreen(api: widget.api),
      BuyerEnquiriesScreen(api: widget.api),
      BuyerProfileScreen(api: widget.api, onLogout: _logout),
    ];

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: const Row(
          children: [
            BhumiLogoMark(size: 32, showBorder: true),
            SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BHUMI',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 2.2,
                  ),
                ),
                Text(
                  'Verified Real Estate',
                  style: TextStyle(fontSize: 10, color: AppTheme.goldBright, fontWeight: FontWeight.w600),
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
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.1),
              ),
              icon: Badge(
                isLabelVisible: _unreadNotifications > 0,
                backgroundColor: AppTheme.goldBright,
                textColor: AppTheme.navyDeep,
                label: Text('$_unreadNotifications'),
                child: const Icon(Icons.notifications_outlined, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
      body: pages[_index],
      bottomNavigationBar: _BhumiFloatingBottomNav(
        selectedIndex: _index,
        onSelect: (i) => setState(() => _index = i),
      ),
    );
  }
}

class _BhumiFloatingBottomNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _BhumiFloatingBottomNav({
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
      (Icons.search_rounded, Icons.search_rounded, 'Search'),
      (Icons.favorite_outline_rounded, Icons.favorite_rounded, 'Wishlist'),
      (Icons.forum_outlined, Icons.forum_rounded, 'Enquiries'),
      (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
    ];

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTheme.border),
          boxShadow: [
            BoxShadow(
              color: AppTheme.navyDeep.withValues(alpha: 0.14),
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
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  decoration: BoxDecoration(
                    gradient: active ? AppTheme.heroGradient : null,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        active ? item.$2 : item.$1,
                        size: 21,
                        color: active ? AppTheme.goldBright : AppTheme.mutedText,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                          color: active ? Colors.white : AppTheme.mutedText,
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

import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/theme.dart';
import 'screens/auth_screen.dart';
import 'screens/enquiries_kyc_screen.dart';
import 'screens/home_screen.dart';
import 'screens/search_screen.dart';
import 'screens/wishlist_screen.dart';

void main() {
  runApp(const PropertyNetworkBuyerApp());
}

class PropertyNetworkBuyerApp extends StatelessWidget {
  final BuyerApiClient? apiClient;
  const PropertyNetworkBuyerApp({super.key, this.apiClient});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Property Network - Buyer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: BuyerRootShell(api: apiClient ?? BuyerApiClient()),
    );
  }
}

class BuyerRootShell extends StatefulWidget {
  final BuyerApiClient api;
  const BuyerRootShell({super.key, required this.api});

  @override
  State<BuyerRootShell> createState() => _BuyerRootShellState();
}

class _BuyerRootShellState extends State<BuyerRootShell> {
  int _index = 0;
  String? _searchCategory;
  String? _searchQuery;

  @override
  Widget build(BuildContext context) {
    if (widget.api.accessToken == null) {
      return BuyerAuthScreen(
        api: widget.api,
        onAuthenticated: () => setState(() {}),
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
      EnquiriesAndKycScreen(
        api: widget.api,
        showKycMode: false,
        onLogout: _logout,
      ),
      EnquiriesAndKycScreen(
        api: widget.api,
        showKycMode: true,
        onLogout: _logout,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Property Network')),
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore), label: 'Explore'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.favorite_outline), label: 'Wishlist'),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), label: 'Enquiries'),
          NavigationDestination(icon: Icon(Icons.verified_user_outlined), label: 'Profile'),
        ],
      ),
    );
  }

  void _logout() {
    widget.api.accessToken = null;
    widget.api.currentUser = null;
    setState(() => _index = 0);
  }
}

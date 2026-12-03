import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/theme.dart';
import 'screens/assigned_properties_screen.dart';
import 'screens/broker_auth_screen.dart';
import 'screens/broker_dashboard_screen.dart';
import 'screens/earnings_referrals_screen.dart';
import 'screens/leads_screen.dart';

void main() {
  runApp(const PropertyNetworkBrokerApp());
}

class PropertyNetworkBrokerApp extends StatelessWidget {
  final BrokerApiClient? apiClient;
  const PropertyNetworkBrokerApp({super.key, this.apiClient});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Property Network - Broker',
      debugShowCheckedModeBanner: false,
      theme: BrokerTheme.lightTheme,
      home: BrokerRootShell(api: apiClient ?? BrokerApiClient()),
    );
  }
}

class BrokerRootShell extends StatefulWidget {
  final BrokerApiClient api;
  const BrokerRootShell({super.key, required this.api});

  @override
  State<BrokerRootShell> createState() => _BrokerRootShellState();
}

class _BrokerRootShellState extends State<BrokerRootShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.api.accessToken == null ||
        widget.api.currentUser?['mustChangePassword'] == true) {
      return BrokerAuthScreen(
        api: widget.api,
        onAuthenticated: () => setState(() {}),
      );
    }

    final pages = [
      BrokerDashboardScreen(api: widget.api),
      AssignedPropertiesScreen(api: widget.api),
      BrokerLeadsScreen(api: widget.api),
      EarningsAndReferralsScreen(
        api: widget.api,
        onLogout: () {
          widget.api.accessToken = null;
          widget.api.currentUser = null;
          setState(() => _index = 0);
        },
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Property Network • Broker')),
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.apartment), label: 'Assigned'),
          NavigationDestination(icon: Icon(Icons.people_alt), label: 'Leads'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet), label: 'Earnings'),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class BrokerDashboardScreen extends StatefulWidget {
  final BrokerApiClient api;
  const BrokerDashboardScreen({super.key, required this.api});

  @override
  State<BrokerDashboardScreen> createState() => _BrokerDashboardScreenState();
}

class _BrokerDashboardScreenState extends State<BrokerDashboardScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.get('/brokers/dashboard') as Map<String, dynamic>;
      setState(() => _data = res);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final kpis = (_data?['kpis'] as Map<String, dynamic>?) ?? {};
    final profile = (_data?['profile'] as Map<String, dynamic>?) ?? {};
    final monthly = (_data?['monthlyPerformance'] as List<dynamic>?) ?? [];

    final cards = [
      ('Assigned Properties', '${kpis['totalAssignedProperties'] ?? 0}', Icons.apartment),
      ('New Leads', '${kpis['newLeads'] ?? 0}', Icons.fiber_new),
      ('Pending Enquiries', '${kpis['pendingEnquiries'] ?? 0}', Icons.pending_actions),
      ('Follow-Ups', '${kpis['followUps'] ?? 0}', Icons.alarm),
      ('Site Visits', '${kpis['siteVisits'] ?? 0}', Icons.directions_walk),
      ('Negotiations', '${kpis['negotiations'] ?? 0}', Icons.handshake),
      ('Successful Deals', '${kpis['successfulDeals'] ?? 0}', Icons.verified),
      ('Commission Earned', formatINR(kpis['totalCommissionEarned']), Icons.account_balance_wallet),
      ('Pending Commission', formatINR(kpis['pendingCommission']), Icons.hourglass_top),
      ('Paid Commission', formatINR(kpis['paidCommission']), Icons.payments),
      ('Referral Earnings', formatINR(kpis['referralEarnings']), Icons.hub),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: BrokerTheme.navy,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 26,
                    backgroundColor: BrokerTheme.gold,
                    child: Icon(Icons.workspace_premium, color: BrokerTheme.navy),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${profile['broker_code'] ?? ''} • ${profile['rank_name'] ?? 'Bronze'} Rank',
                          style: const TextStyle(color: BrokerTheme.gold, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'KYC: ${profile['kyc_status'] ?? 'pending'} | Bonus: ${profile['commission_bonus_pct'] ?? 0}%',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 1.55,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: cards.length,
            itemBuilder: (_, idx) {
              final (title, val, icon) = cards[idx];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(icon, size: 20, color: BrokerTheme.navy),
                      Text(val,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
                      Text(title, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          const Text('Monthly Performance',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
          const SizedBox(height: 8),
          if (monthly.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No closed deals recorded yet.')))
          else
            ...monthly.map((m) => Card(
                  child: ListTile(
                    title: Text(m['month'].toString()),
                    subtitle: Text('${m['deals']} deals'),
                    trailing: Text(formatINR(m['sales_volume']),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
                  ),
                )),
        ],
      ),
    );
  }
}

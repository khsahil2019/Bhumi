import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class EarningsAndReferralsScreen extends StatefulWidget {
  final BrokerApiClient api;
  final VoidCallback onLogout;
  const EarningsAndReferralsScreen({super.key, required this.api, required this.onLogout});

  @override
  State<EarningsAndReferralsScreen> createState() => _EarningsAndReferralsScreenState();
}

class _EarningsAndReferralsScreenState extends State<EarningsAndReferralsScreen> {
  Map<String, dynamic>? _commData;
  Map<String, dynamic>? _refData;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.get('/commissions/broker'),
        widget.api.get('/brokers/referrals/my'),
      ]);
      setState(() {
        _commData = results[0] as Map<String, dynamic>;
        _refData = results[1] as Map<String, dynamic>;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final summary = (_commData?['summary'] as Map<String, dynamic>?) ?? {};
    final direct = (_commData?['directCommissions'] as List<dynamic>?) ?? [];
    final referrals = (_commData?['referralEarnings'] as List<dynamic>?) ?? [];
    final downline = (_refData?['downline'] as List<dynamic>?) ?? [];
    final upline = (_refData?['upline'] as List<dynamic>?) ?? [];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              title: Text(widget.api.currentUser?['fullName']?.toString() ?? 'Broker'),
              subtitle: Text('Code: ${widget.api.currentUser?['brokerCode'] ?? ''}'),
              trailing: TextButton(onPressed: widget.onLogout, child: const Text('Logout')),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: BrokerTheme.navy,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Commission & Referral Summary',
                      style: TextStyle(color: BrokerTheme.gold, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('Total Direct Earned: ${formatINR(summary['total_earned'])}',
                      style: const TextStyle(color: Colors.white)),
                  Text('Pending Payout: ${formatINR(summary['pending_commission'])}',
                      style: const TextStyle(color: Colors.white70)),
                  Text('Referral Earned: ${formatINR(summary['referral_earned'])}',
                      style: const TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Direct Commission Ledger',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
          ...direct.map((c) => Card(
                child: ListTile(
                  title: Text('${c['transaction_code']} • ${c['property_title']}'),
                  subtitle: Text(
                    'Gross Diff: ${formatINR(c['gross_price_difference'])} | Pool: ${formatINR(c['commission_pool'])} | TDS: ${formatINR(c['tax_deduction_tds'])}',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(formatINR(c['direct_broker_net_payable']),
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                      Text(c['status'].toString(), style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 16),
          const Text('3-Level Referral Network (Admin Approved)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
          if (upline.isNotEmpty)
            ...upline.map((u) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.arrow_upward, color: BrokerTheme.navy),
                    title: Text('Upline Referrer: ${u['full_name']}'),
                    subtitle: Text('${u['broker_code']} • Status: ${u['status']}'),
                  ),
                )),
          if (downline.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('No referred brokers in downline.')))
          else
            ...downline.map((d) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: BrokerTheme.gold,
                      child: Text('L${d['earning_level']}', style: const TextStyle(color: BrokerTheme.navy)),
                    ),
                    title: Text(d['full_name'].toString()),
                    subtitle: Text('${d['broker_code']} • Rank: ${d['rank_name'] ?? 'Bronze'}'),
                    trailing: Text(d['status'].toString()),
                  ),
                )),
          if (referrals.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Referral Payout History',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
            ...referrals.map((r) => Card(
                  child: ListTile(
                    title: Text('L${r['referral_level']} from ${r['source_broker_name']}'),
                    subtitle: Text(r['transaction_code'].toString()),
                    trailing: Text(formatINR(r['net_amount']),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class BrokerDashboardScreen extends StatefulWidget {
  final BrokerApiClient api;
  final ValueChanged<int>? onNavigateTab;

  const BrokerDashboardScreen({
    super.key,
    required this.api,
    this.onNavigateTab,
  });

  @override
  State<BrokerDashboardScreen> createState() => _BrokerDashboardScreenState();
}

class _BrokerDashboardScreenState extends State<BrokerDashboardScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.get('/brokers/dashboard') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 42, color: BrokerTheme.crimson),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: BrokerTheme.crimson)),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final kpis = (_data?['kpis'] as Map<String, dynamic>?) ?? {};
    final profile = (_data?['profile'] as Map<String, dynamic>?) ?? {};
    final monthly = (_data?['monthlyPerformance'] as List<dynamic>?) ?? [];
    final partnerName = widget.api.currentUser?['fullName']?.toString() ?? 'Partner';

    final pipelineCards = [
      ('Assigned Estates', '${kpis['totalAssignedProperties'] ?? 0}', Icons.apartment_rounded, BrokerTheme.navy, 1),
      ('New Leads', '${kpis['newLeads'] ?? 0}', Icons.fiber_new_rounded, BrokerTheme.emerald, 2),
      ('Pending Enquiries', '${kpis['pendingEnquiries'] ?? 0}', Icons.pending_actions_rounded, BrokerTheme.amber, 2),
      ('Follow-Ups', '${kpis['followUps'] ?? 0}', Icons.alarm_on_rounded, BrokerTheme.navySoft, 2),
      ('Site Visits', '${kpis['siteVisits'] ?? 0}', Icons.directions_walk_rounded, BrokerTheme.emerald, 2),
      ('Negotiations', '${kpis['negotiations'] ?? 0}', Icons.handshake_rounded, BrokerTheme.amber, 2),
      ('Closed Deals', '${kpis['successfulDeals'] ?? 0}', Icons.verified_rounded, BrokerTheme.gold, 3),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 102),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: BrokerTheme.heroGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        gradient: BrokerTheme.goldGradient,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.workspace_premium_rounded, color: BrokerTheme.navyDeep, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            partnerName,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${profile['broker_code'] ?? ''} • ${profile['rank_name'] ?? 'Bronze'} Rank',
                            style: const TextStyle(
                                color: BrokerTheme.goldBright, fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    BrokerStatusPill(
                      label: 'KYC ${(profile['kyc_status'] ?? 'pending').toString().toUpperCase()}',
                      color: profile['kyc_status'] == 'verified' ? BrokerTheme.emerald : BrokerTheme.navyDeep,
                      background: profile['kyc_status'] == 'verified'
                          ? BrokerTheme.emeraldSoft
                          : BrokerTheme.goldBright,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _HeroMetric('Direct Commission', formatINR(kpis['totalCommissionEarned'])),
                          _HeroMetric('Pending Payout', formatINR(kpis['pendingCommission'])),
                        ],
                      ),
                      const Divider(color: Colors.white12, height: 18),
                      Row(
                        children: [
                          _HeroMetric('Paid Commission', formatINR(kpis['paidCommission'])),
                          _HeroMetric('Referral Earnings', formatINR(kpis['referralEarnings'])),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Rank Bonus Tier: ${profile['commission_bonus_pct'] ?? 0}% additional bonus eligible on targets',
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Pipeline & Activity Overview',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 1.72,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: pipelineCards.length,
            itemBuilder: (_, idx) {
              final (title, val, icon, accent, targetTab) = pipelineCards[idx];
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onNavigateTab != null ? () => widget.onNavigateTab!(targetTab) : null,
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(icon, size: 18, color: accent),
                            ),
                            Text(
                              val,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: BrokerTheme.navy,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BrokerTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          const Text(
            'Monthly Closing Performance',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
          ),
          const SizedBox(height: 10),
          if (monthly.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Row(
                  children: [
                    Icon(Icons.trending_up_rounded, color: BrokerTheme.mutedText),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'No closed deals recorded yet. Close your first assigned property lead to populate monthly volume.',
                        style: TextStyle(color: BrokerTheme.mutedText, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...monthly.map(
              (m) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: BrokerTheme.goldSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.bar_chart_rounded, color: BrokerTheme.navy),
                  ),
                  title: Text(m['month'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${m['deals']} closed ${m['deals'] == 1 ? 'deal' : 'deals'}'),
                  trailing: Text(
                    formatINR(m['sales_volume']),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: BrokerTheme.navy),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HeroMetric(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

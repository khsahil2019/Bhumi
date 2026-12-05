import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class AssignedPropertiesScreen extends StatefulWidget {
  final BrokerApiClient api;
  const AssignedPropertiesScreen({super.key, required this.api});

  @override
  State<AssignedPropertiesScreen> createState() => _AssignedPropertiesScreenState();
}

class _AssignedPropertiesScreenState extends State<AssignedPropertiesScreen> {
  List<dynamic> _props = [];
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
      final data = await widget.api.get('/properties/assigned') as List<dynamic>;
      if (!mounted) return;
      setState(() => _props = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDetail(String propertyId) async {
    try {
      final detail = await widget.api.get('/properties/assigned/$propertyId') as Map<String, dynamic>;
      if (!mounted) return;
      final docs = (detail['authorized_documents'] as List<dynamic>? ?? []);
      final slabs = (detail['slabs'] as List<dynamic>? ?? []);
      final gifts = (detail['gift_eligibility'] as List<dynamic>? ?? []);
      final owner = detail['owner_details'] as Map<String, dynamic>?;
      final locationUnlocked = detail['exact_location_unlocked'] == true;

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.84,
          builder: (_, ctrl) => ListView(
            controller: ctrl,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  BrokerStatusPill(
                    label: detail['property_code']?.toString() ?? '',
                    color: BrokerTheme.navy,
                    background: BrokerTheme.goldSoft,
                  ),
                  BrokerStatusPill(
                    label: (detail['availability_status'] ?? 'available').toString().toUpperCase(),
                    color: BrokerTheme.emerald,
                    background: BrokerTheme.emeraldSoft,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                detail['title']?.toString() ?? '',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
              ),
              const SizedBox(height: 6),
              Text(
                locationUnlocked
                    ? 'Exact Address: ${detail['exact_address'] ?? detail['locality'] ?? '-'}'
                    : 'Exact Address: Locked until Admin approves a site visit (${detail['locality']}, ${detail['city']})',
                style: TextStyle(
                  color: locationUnlocked ? BrokerTheme.emerald : BrokerTheme.mutedText,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                locationUnlocked
                    ? 'Plot / Unit No: ${detail['exact_plot_number'] ?? '-'}'
                    : 'Plot / Unit No: Locked until site visit approval',
                style: const TextStyle(color: BrokerTheme.mutedText, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: BrokerTheme.heroGradient,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _DetailPriceCell('Customer Display', formatINR(detail['public_display_price'])),
                        _DetailPriceCell('Broker Base Price', formatINR(detail['broker_base_price']), highlight: true),
                      ],
                    ),
                    const Divider(color: Colors.white12, height: 18),
                    Row(
                      children: [
                        _DetailPriceCell('Min Acceptable', formatINR(detail['min_acceptable_price'])),
                        _DetailPriceCell('Negotiation Limit', formatINR(detail['max_negotiation_limit'])),
                      ],
                    ),
                  ],
                ),
              ),
              if (owner != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: BrokerTheme.emeraldSoft,
                      child: Icon(Icons.verified_user, color: BrokerTheme.emerald),
                    ),
                    title: Text('Authorized Owner: ${owner['full_name'] ?? 'Granted Access'}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    subtitle: Text([
                      if (owner['phone'] != null) owner['phone'].toString(),
                      if (owner['email'] != null) owner['email'].toString(),
                      if (detail['owner_grant_expires_at'] != null)
                        'Expires: ${detail['owner_grant_expires_at'].toString().substring(0, 10)}',
                    ].where((e) => e.isNotEmpty).join(' • ')),
                    trailing: owner['phone'] != null
                        ? IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: owner['phone'].toString()));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Copied ${owner['phone']}')),
                              );
                            },
                          )
                        : null,
                  ),
                ),
              ],
              if (slabs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Admin Commission Slabs (Read-Only)',
                            style: TextStyle(fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
                        const SizedBox(height: 8),
                        ...slabs.map((s) {
                          final m = s as Map<String, dynamic>;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${formatINR(m['min_price'])} – ${m['max_price'] != null ? formatINR(m['max_price']) : 'Above'}',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                BrokerStatusPill(label: '${m['rate_pct']}%', color: BrokerTheme.navy),
                              ],
                            ),
                          );
                        }),
                        if (detail['direct_broker_share_pct'] != null) ...[
                          const Divider(height: 14),
                          Text(
                            'Splits: Direct ${detail['direct_broker_share_pct']}% • L1 Ref ${detail['level2_referrer_share_pct'] ?? 0}% • L2 Ref ${detail['level3_referrer_share_pct'] ?? 0}% • Admin ${detail['company_reserve_pct'] ?? 0}%',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: BrokerTheme.navy),
                          ),
                        ],
                        if (detail['payment_conditions'] != null) ...[
                          const Divider(height: 16),
                          Text('Conditions: ${detail['payment_conditions']}',
                              style: const TextStyle(fontSize: 12, color: BrokerTheme.mutedText)),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              if (gifts.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Gift Eligibility Rules',
                            style: TextStyle(fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
                        const SizedBox(height: 8),
                        ...gifts.map((g) {
                          final m = g as Map<String, dynamic>;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.card_giftcard, color: BrokerTheme.gold),
                            title: Text(m['gift_name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('Closing ≥ ${formatINR(m['min_closing_price'])}'),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
              if (docs.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Authorized Documents',
                    style: TextStyle(fontWeight: FontWeight.w800, color: BrokerTheme.navy, fontSize: 15)),
                const SizedBox(height: 8),
                ...docs.map((d) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.description_outlined, color: BrokerTheme.navy),
                        title: Text((d as Map<String, dynamic>)['title'].toString(),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(d['document_type'].toString().replaceAll('_', ' ')),
                      ),
                    )),
              ],
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _simulateCommission(Map<String, dynamic> prop) async {
    final priceCtrl = TextEditingController(text: prop['public_display_price'].toString());
    final expensesCtrl = TextEditingController(text: '0');
    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Commission Simulator (${prop['property_code']})',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
            ),
            const SizedBox(height: 6),
            Text(
              'Broker Base / Owner Net Price: ${formatINR(prop['broker_base_price'])}',
              style: const TextStyle(fontSize: 13, color: BrokerTheme.mutedText),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Expected Closing Price (₹)',
                prefixIcon: Icon(Icons.currency_rupee),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: expensesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Approved Deal Expenses (₹, Optional)',
                prefixIcon: Icon(Icons.receipt_long_outlined),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () async {
                try {
                  final data = await widget.api.post('/commissions/simulate', {
                    'propertyId': prop['id'],
                    'closingPrice': double.tryParse(priceCtrl.text) ?? 0,
                    'approvedExpenses': double.tryParse(expensesCtrl.text) ?? 0,
                  });
                  if (ctx.mounted) Navigator.pop(ctx, data as Map<String, dynamic>);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                  }
                }
              },
              child: const Text('Calculate Transparent Breakdown'),
            ),
          ],
        ),
      ),
    );
    if (res != null && mounted) {
      showModalBottomSheet(
        context: context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Auditable Commission Breakdown',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
              ),
              const SizedBox(height: 14),
              _BreakdownRow('Gross Price Difference', formatINR(res['grossPriceDifference'])),
              if (num.tryParse(res['approvedExpenses']?.toString() ?? '0') != null &&
                  num.parse(res['approvedExpenses'].toString()) > 0)
                _BreakdownRow('Approved Expenses', '- ${formatINR(res['approvedExpenses'])}'),
              _BreakdownRow('Distributable Pool', formatINR(res['distributablePool'] ?? res['commissionPool'])),
              _BreakdownRow('Eligible Commission Pool', formatINR(res['commissionPool'])),
              _BreakdownRow('Direct Broker Gross', formatINR(res['directBrokerGross'])),
              _BreakdownRow('TDS Deduction (${res['tdsPct']}%)', '- ${formatINR(res['directTaxTds'])}'),
              const Divider(height: 18),
              _BreakdownRow('Direct Net Payable', formatINR(res['directBrokerNetPayable']), bold: true),
              const SizedBox(height: 6),
              _BreakdownRow('Referral Pool (L1+L2)', formatINR(res['referralRewardsTotal'])),
              _BreakdownRow('Admin Share', formatINR(res['companyRevenue'])),
              if (num.tryParse(res['unallocatedReserve']?.toString() ?? '0') != null &&
                  num.parse(res['unallocatedReserve'].toString()) > 0)
                _BreakdownRow('Unallocated Reserve', formatINR(res['unallocatedReserve'])),
              if (num.tryParse(res['ownerBrokerageAmount']?.toString() ?? '0') != null &&
                  num.parse(res['ownerBrokerageAmount'].toString()) > 0)
                _BreakdownRow('Separate Owner Brokerage', formatINR(res['ownerBrokerageAmount'])),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _props.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: BrokerTheme.crimson)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_props.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text('No properties currently assigned to your broker account.'),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 102),
        itemCount: _props.length + 1,
        itemBuilder: (_, idx) {
          if (idx == 0) {
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: BrokerTheme.heroGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  const Icon(Icons.apartment_rounded, color: BrokerTheme.goldBright, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_props.length} Assigned Properties',
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        const Text(
                          'Base prices & slabs are locked by Admin.',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          final p = _props[idx - 1] as Map<String, dynamic>;
          final owner = p['owner_details'] as Map<String, dynamic>?;
          final imgs = (p['images'] as List<dynamic>? ?? []);
          final coverUrl = imgs.isNotEmpty ? (imgs.first as Map<String, dynamic>)['image_url']?.toString() : null;

          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    SizedBox(
                      height: 136,
                      width: double.infinity,
                      child: coverUrl != null
                          ? Image.network(
                              coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                decoration: const BoxDecoration(gradient: BrokerTheme.heroGradient),
                                child: const Icon(Icons.apartment, size: 42, color: BrokerTheme.goldBright),
                              ),
                            )
                          : Container(
                              decoration: const BoxDecoration(gradient: BrokerTheme.heroGradient),
                              child: const Icon(Icons.apartment_rounded, size: 46, color: BrokerTheme.goldBright),
                            ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          BrokerStatusPill(
                            label: p['property_code'].toString(),
                            color: BrokerTheme.navyDeep,
                            background: BrokerTheme.goldBright,
                          ),
                          BrokerStatusPill(
                            label: p['availability_status'].toString().toUpperCase(),
                            color: Colors.white,
                            background: Colors.black.withValues(alpha: 0.56),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p['title'].toString(),
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: BrokerTheme.slateText),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        p['exact_location_unlocked'] == true
                            ? '${p['exact_address'] ?? p['locality']} • Plot: ${p['exact_plot_number'] ?? '-'}'
                            : '${p['locality'] ?? p['city']} • Exact address & plot locked until Admin approves visit',
                        style: const TextStyle(fontSize: 12.5, color: BrokerTheme.mutedText),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: BrokerTheme.lightGrey,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: BrokerTheme.border),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _PricePair('Customer Display', formatINR(p['public_display_price']), false),
                                _PricePair('Broker Base Price', formatINR(p['broker_base_price']), true),
                              ],
                            ),
                            const Divider(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Min: ${formatINR(p['min_acceptable_price'])}',
                                    style: const TextStyle(fontSize: 11.5, color: BrokerTheme.mutedText)),
                                Text('Neg. Limit: ${formatINR(p['max_negotiation_limit'])}',
                                    style: const TextStyle(fontSize: 11.5, color: BrokerTheme.mutedText)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (owner != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: BrokerTheme.emeraldSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.verified_user_outlined, size: 16, color: BrokerTheme.emerald),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Owner: ${owner['full_name'] ?? 'Authorized'}${owner['phone'] != null ? ' (${owner['phone']})' : (owner['email'] != null ? ' (${owner['email']})' : '')}',
                                  style: const TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w700, color: BrokerTheme.emerald),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _openDetail(p['id'].toString()),
                              icon: const Icon(Icons.visibility_outlined, size: 17),
                              label: const Text('Specs & Docs'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: BrokerTheme.goldBright,
                                foregroundColor: BrokerTheme.navyDeep,
                              ),
                              onPressed: () => _simulateCommission(p),
                              icon: const Icon(Icons.calculate_outlined, size: 17),
                              label: const Text('Simulate'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DetailPriceCell extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _DetailPriceCell(this.label, this.value, {this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: highlight ? BrokerTheme.goldBright : Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _PricePair extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _PricePair(this.label, this.value, this.highlight);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: BrokerTheme.mutedText)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: highlight ? BrokerTheme.navy : BrokerTheme.slateText,
          ),
        ),
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _BreakdownRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 15 : 13.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: bold ? BrokerTheme.navy : BrokerTheme.mutedText,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 16 : 14,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: bold ? BrokerTheme.emerald : BrokerTheme.slateText,
            ),
          ),
        ],
      ),
    );
  }
}

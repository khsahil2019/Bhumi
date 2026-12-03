import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.get('/properties/assigned') as List<dynamic>;
      setState(() => _props = data);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _simulateCommission(Map<String, dynamic> prop) async {
    final priceCtrl = TextEditingController(text: prop['public_display_price'].toString());
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Simulate Commission (${prop['property_code']})'),
        content: TextField(
          controller: priceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Expected Closing Price (₹)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton(
            onPressed: () async {
              final data = await widget.api.post('/commissions/simulate', {
                'propertyId': prop['id'],
                'closingPrice': double.tryParse(priceCtrl.text) ?? 0,
              });
              if (ctx.mounted) Navigator.pop(ctx, data as Map<String, dynamic>);
            },
            child: const Text('Calculate'),
          ),
        ],
      ),
    );
    if (res != null && mounted) {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Transparent Commission Breakdown'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Gross Price Difference: ${formatINR(res['grossPriceDifference'])}'),
              Text('Eligible Commission Pool: ${formatINR(res['commissionPool'])}'),
              Text('Direct Broker Gross: ${formatINR(res['directBrokerGross'])}'),
              Text('TDS Deduction (${res['tdsPct']}%): ${formatINR(res['directTaxTds'])}'),
              Text('Direct Broker Net Payable: ${formatINR(res['directBrokerNetPayable'])}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const Divider(),
              Text('Referral Pool (L2+L3): ${formatINR(res['referralRewardsTotal'])}'),
              Text('Company Revenue: ${formatINR(res['companyRevenue'])}'),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_props.isEmpty) {
      return const Center(child: Text('No properties currently assigned to your account.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _props.length,
        itemBuilder: (_, idx) {
          final p = _props[idx] as Map<String, dynamic>;
          final owner = p['owner_details'] as Map<String, dynamic>?;
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(p['property_code'].toString(),
                          style: const TextStyle(fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
                      Chip(label: Text(p['availability_status'].toString().toUpperCase())),
                    ],
                  ),
                  Text(p['title'].toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('Exact Location: ${p['exact_address'] ?? p['locality']} (${p['exact_plot_number'] ?? '-'})',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Display: ${formatINR(p['public_display_price'])}'),
                      Text('Base: ${formatINR(p['broker_base_price'])}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
                    ],
                  ),
                  Text('Min Acceptable: ${formatINR(p['min_acceptable_price'])} | Max Neg. Limit: ${formatINR(p['max_negotiation_limit'])}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  if (owner != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('Authorized Owner: ${owner['full_name']} (${owner['phone']})',
                          style: const TextStyle(fontSize: 12, color: Colors.teal)),
                    ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: BrokerTheme.gold, foregroundColor: BrokerTheme.navy),
                    onPressed: () => _simulateCommission(p),
                    icon: const Icon(Icons.calculate, size: 18),
                    label: const Text('Simulate Commission'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

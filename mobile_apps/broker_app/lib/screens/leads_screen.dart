import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class BrokerLeadsScreen extends StatefulWidget {
  final BrokerApiClient api;
  const BrokerLeadsScreen({super.key, required this.api});

  @override
  State<BrokerLeadsScreen> createState() => _BrokerLeadsScreenState();
}

class _BrokerLeadsScreenState extends State<BrokerLeadsScreen> {
  List<dynamic> _leads = [];
  bool _loading = true;

  static const _statuses = [
    'new',
    'contacted',
    'interested',
    'site_visit_scheduled',
    'site_visit_completed',
    'negotiation',
    'booking_pending',
    'lost',
    'follow_up_required',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.get('/leads/broker') as List<dynamic>;
      setState(() => _leads = data);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addFollowUp(Map<String, dynamic> lead) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add Follow-Up (${lead['lead_code']})'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Follow-up Note'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || noteCtrl.text.trim().isEmpty) return;

    await widget.api.post('/leads/${lead['id']}/followups', {
      'note': noteCtrl.text.trim(),
      'reminderAt': DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String(),
    });
    _load();
  }

  Future<void> _requestBooking(Map<String, dynamic> lead) async {
    final priceCtrl = TextEditingController(text: lead['public_display_price'].toString());
    final tokenCtrl = TextEditingController(text: '200000');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Submit Booking (${lead['lead_code']})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Agreed Sale Price (₹)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: tokenCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Token Amount (₹)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit to Admin')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.post('/bookings', {
        'propertyId': lead['property_id'],
        'buyerId': lead['buyer_id'],
        'leadId': lead['id'],
        'agreedSalePrice': double.tryParse(priceCtrl.text) ?? 0,
        'bookingAmount': double.tryParse(tokenCtrl.text) ?? 0,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Booking submitted for Admin verification')),
        );
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_leads.isEmpty) return const Center(child: Text('No assigned leads yet.'));

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _leads.length,
        itemBuilder: (_, idx) {
          final l = _leads[idx] as Map<String, dynamic>;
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
                      Text('${l['lead_code']} • ${l['buyer_name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: BrokerTheme.navy)),
                      DropdownButton<String>(
                        value: _statuses.contains(l['status']) ? l['status'].toString() : null,
                        hint: Text(l['status'].toString()),
                        items: _statuses
                            .map((s) => DropdownMenuItem(value: s, child: Text(s.replaceAll('_', ' '))))
                            .toList(),
                        onChanged: (v) async {
                          if (v != null) {
                            await widget.api.patch('/leads/${l['id']}/status', {'status': v});
                            _load();
                          }
                        },
                      ),
                    ],
                  ),
                  Text('${l['property_code']} - ${l['property_title']}'),
                  Text('Phone: ${l['buyer_phone']}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.note_add, size: 16),
                        label: const Text('Add Follow-Up'),
                        onPressed: () => _addFollowUp(l),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: BrokerTheme.navy, foregroundColor: Colors.white),
                        icon: const Icon(Icons.book_online, size: 16),
                        label: const Text('Request Booking'),
                        onPressed: () => _requestBooking(l),
                      ),
                    ],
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

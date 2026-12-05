import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import 'property_detail_screen.dart';

class BuyerEnquiriesScreen extends StatefulWidget {
  final BuyerApiClient api;

  const BuyerEnquiriesScreen({super.key, required this.api});

  @override
  State<BuyerEnquiriesScreen> createState() => _BuyerEnquiriesScreenState();
}

class _BuyerEnquiriesScreenState extends State<BuyerEnquiriesScreen> {
  List<dynamic> _enquiries = [];
  bool _loading = true;
  String? _error;
  bool _onlyVisits = false;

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
      final data = await widget.api.get('/enquiries/my') as List<dynamic>;
      if (!mounted) return;
      setState(() => _enquiries = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'deal_closed':
      case 'won':
        return AppTheme.emerald;
      case 'lost':
      case 'duplicate':
        return AppTheme.crimson;
      case 'new_admin_review':
      case 'assigned':
      case 'site_visit_scheduled':
      case 'site_visit_completed':
      case 'negotiation':
      case 'booking_pending':
        return AppTheme.amber;
      default:
        return AppTheme.navy;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _enquiries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: AppTheme.crimson)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final filtered = _onlyVisits
        ? _enquiries.where((e) => ((e as Map<String, dynamic>)['site_visits'] as List<dynamic>? ?? []).isNotEmpty).toList()
        : _enquiries;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppTheme.heroGradient,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enquiries & Site Visits',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Track your ${_enquiries.length} submitted property leads and assigned Bhumi advisors.',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _FilterTab(
                      label: 'All Leads (${_enquiries.length})',
                      selected: !_onlyVisits,
                      onTap: () => setState(() => _onlyVisits = false),
                    ),
                    const SizedBox(width: 8),
                    _FilterTab(
                      label: 'Site Visits',
                      selected: _onlyVisits,
                      onTap: () => setState(() => _onlyVisits = true),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 64),
              child: Column(
                children: [
                  Icon(Icons.forum_outlined, size: 54, color: AppTheme.mutedText),
                  SizedBox(height: 12),
                  Text(
                    'No enquiries match this filter yet.',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.navy),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Open any verified property and tap Enquire Now or Schedule Site Visit.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.mutedText),
                  ),
                ],
              ),
            )
          else
            ...filtered.map((raw) {
              final e = raw as Map<String, dynamic>;
              final visits = (e['site_visits'] as List<dynamic>? ?? []);
              final status = e['lead_status']?.toString() ?? 'new';
              final statusColor = _statusColor(status);
              final brokerName = e['assigned_broker_name']?.toString();
              final brokerPhone = e['assigned_broker_phone']?.toString();
              final propId = e['property_id']?.toString();

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          BhumiStatusPill(
                            label: e['lead_code']?.toString() ?? 'LEAD',
                            color: AppTheme.navy,
                            background: AppTheme.goldSoft,
                          ),
                          const Spacer(),
                          BhumiStatusPill(
                            label: status.replaceAll('_', ' ').toUpperCase(),
                            color: statusColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: propId == null
                            ? null
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PropertyDetailScreen(api: widget.api, propertyId: propId),
                                  ),
                                ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e['property_title']?.toString() ?? 'Property',
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.slateText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Request: ${(e['enquiry_type'] ?? '').toString().replaceAll('_', ' ')}',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
                                  ),
                                ],
                              ),
                            ),
                            if (propId != null)
                              const Icon(Icons.arrow_forward_ios, size: 14, color: AppTheme.navy),
                          ],
                        ),
                      ),
                      if (e['message'] != null && e['message'].toString().trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.lightGrey,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '"${e['message']}"',
                            style: const TextStyle(fontSize: 12.5, color: AppTheme.slateText, fontStyle: FontStyle.italic),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: AppTheme.navy.withValues(alpha: 0.08),
                              child: const Icon(Icons.support_agent, size: 18, color: AppTheme.navy),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Assigned Advisor',
                                      style: TextStyle(fontSize: 10.5, color: AppTheme.mutedText)),
                                Text(
                                    brokerName ?? 'Pending Admin Review & Assignment',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.navy),
                                  ),
                                  if (brokerPhone != null && brokerPhone.isNotEmpty)
                                    Text(brokerPhone, style: const TextStyle(fontSize: 12, color: AppTheme.mutedText)),
                                ],
                              ),
                            ),
                            if (brokerPhone != null && brokerPhone.isNotEmpty)
                              IconButton(
                                tooltip: 'Copy Phone',
                                icon: const Icon(Icons.copy_rounded, size: 18, color: AppTheme.navy),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: brokerPhone));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Copied $brokerPhone')),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      if (visits.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...visits.take(2).map((rawVisit) {
                          final sv = rawVisit as Map<String, dynamic>;
                          final svStatus = (sv['status'] ?? 'requested').toString().toLowerCase();
                          final released = sv['exact_location_released'] == true;
                          final loc = sv['approved_location'] as Map<String, dynamic>?;
                          final adminNotes = sv['admin_notes']?.toString();
                          final dateStr = (sv['approved_date'] ?? sv['scheduled_at'] ?? sv['requested_date'])?.toString();
                          final isRejected = svStatus == 'rejected' || svStatus == 'cancelled';
                          final isApproved = svStatus == 'approved' || svStatus == 'rescheduled' || svStatus == 'confirmed' || svStatus == 'completed';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: isRejected
                                  ? AppTheme.crimson.withValues(alpha: 0.08)
                                  : isApproved
                                      ? AppTheme.emerald.withValues(alpha: 0.08)
                                      : AppTheme.goldSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isRejected
                                    ? AppTheme.crimson.withValues(alpha: 0.35)
                                    : isApproved
                                        ? AppTheme.emerald.withValues(alpha: 0.35)
                                        : AppTheme.gold.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      released ? Icons.location_on : Icons.event_available,
                                      size: 17,
                                      color: isRejected ? AppTheme.crimson : (isApproved ? AppTheme.emerald : AppTheme.navy),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Site Visit: ${svStatus.replaceAll('_', ' ').toUpperCase()}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: isRejected ? AppTheme.crimson : (isApproved ? AppTheme.emerald : AppTheme.navy),
                                        ),
                                      ),
                                    ),
                                    if (dateStr != null && dateStr.length >= 16)
                                      Text(
                                        dateStr.substring(0, 16).replaceAll('T', ' '),
                                        style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
                                      ),
                                  ],
                                ),
                                if (adminNotes != null && adminNotes.trim().isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Admin Note: $adminNotes',
                                    style: const TextStyle(fontSize: 11.5, color: AppTheme.slateText),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                if (released && loc != null)
                                  Text(
                                    'Approved Exact Location: ${loc['exact_address'] ?? ''}${loc['exact_plot_number'] != null ? ' (Plot ${loc['exact_plot_number']})' : ''}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.emerald,
                                    ),
                                  )
                                else if (!isRejected)
                                  const Text(
                                    'Exact property address & plot remain locked until Admin approves your site visit.',
                                    style: TextStyle(fontSize: 11.5, color: AppTheme.mutedText),
                                  ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterTab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.goldBright : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? AppTheme.navyDeep : Colors.white,
          ),
        ),
      ),
    );
  }
}

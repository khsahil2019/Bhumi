import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  String? _error;
  String? _filterStatus;

  static const _statuses = [
    'assigned',
    'new',
    'contacted',
    'interested',
    'site_visit_scheduled',
    'site_visit_completed',
    'negotiation',
    'booking_pending',
    'won',
    'lost',
    'duplicate',
    'follow_up_required',
  ];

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
      final path = _filterStatus == null
          ? '/leads/broker'
          : '/leads/broker?status=$_filterStatus';
      final data = await widget.api.get(path) as List<dynamic>;
      if (!mounted) return;
      setState(() => _leads = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addFollowUp(Map<String, dynamic> lead) async {
    final noteCtrl = TextEditingController();
    final reqCtrl = TextEditingController();
    DateTime reminder = DateTime.now().add(const Duration(days: 1));
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add Follow-Up (${lead['lead_code']})',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: BrokerTheme.navy,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Follow-up Note'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reqCtrl,
                decoration: const InputDecoration(
                  labelText: 'Customer Requirements (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: reminder,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 90)),
                  );
                  if (picked != null) setSheetState(() => reminder = picked);
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: BrokerTheme.lightGrey,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: BrokerTheme.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.alarm,
                        size: 18,
                        color: BrokerTheme.navy,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Reminder: ${reminder.day}/${reminder.month}/${reminder.year}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: BrokerTheme.navy,
                          ),
                        ),
                      ),
                      const Text(
                        'Change',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: BrokerTheme.navy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (noteCtrl.text.trim().isEmpty) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Save Follow-Up'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.post('/leads/${lead['id']}/followups', {
        'note': noteCtrl.text.trim(),
        'reminderAt': reminder.toUtc().toIso8601String(),
        if (reqCtrl.text.trim().isNotEmpty)
          'customerRequirements': {'notes': reqCtrl.text.trim()},
      });
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _createCustomerLead() async {
    List<dynamic> props = [];
    try {
      props = await widget.api.get('/properties/assigned') as List<dynamic>;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
      return;
    }
    if (!mounted) return;
    if (props.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No properties are currently assigned to your broker account.')),
      );
      return;
    }

    String selectedPropId = (props.first as Map<String, dynamic>)['id'].toString();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    bool requestVisit = false;
    DateTime visitDate = DateTime.now().add(const Duration(days: 1));

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Add Walk-In Customer Lead',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BrokerTheme.navy),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Submit leads only for properties assigned to your broker ID.',
                  style: TextStyle(fontSize: 12, color: BrokerTheme.mutedText),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedPropId,
                  decoration: const InputDecoration(labelText: 'Assigned Property'),
                  items: props.map((raw) {
                    final p = raw as Map<String, dynamic>;
                    return DropdownMenuItem(
                      value: p['id'].toString(),
                      child: Text(
                        '${p['property_code']} - ${p['title']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => selectedPropId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Customer Full Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Customer Mobile Number *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Customer Email (Optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: msgCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Requirements / Notes'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Also request Admin Site Visit approval', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  value: requestVisit,
                  onChanged: (v) async {
                    setSheetState(() => requestVisit = v);
                    if (v) {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: visitDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 90)),
                      );
                      if (picked != null) setSheetState(() => visitDate = picked);
                    }
                  },
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    if (nameCtrl.text.trim().length < 2 || phoneCtrl.text.trim().length < 8) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Please enter valid customer name & phone.')),
                      );
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Submit Customer Lead'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.post('/leads/broker', {
        'propertyId': selectedPropId,
        'buyerName': nameCtrl.text.trim(),
        'buyerPhone': phoneCtrl.text.trim(),
        if (emailCtrl.text.trim().isNotEmpty) 'buyerEmail': emailCtrl.text.trim(),
        if (msgCtrl.text.trim().isNotEmpty) 'message': msgCtrl.text.trim(),
        if (requestVisit) 'preferredVisitDate': visitDate.toUtc().toIso8601String(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Customer lead added to your pipeline.')),
        );
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _scheduleVisit(Map<String, dynamic> lead) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked == null) return;
    try {
      await widget.api.post('/leads/${lead['id']}/site-visits', {
        'scheduledAt': picked.toUtc().toIso8601String(),
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Site visit request sent for Admin approval.')));
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _completeVisit(String visitId) async {
    final fbCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Complete Site Visit',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: BrokerTheme.navy,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: fbCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Visit Feedback / Client Sentiment',
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Mark Visit Completed'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.patch('/site-visits/$visitId', {
        'status': 'completed',
        if (fbCtrl.text.trim().isNotEmpty) 'feedback': fbCtrl.text.trim(),
      });
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _requestBooking(Map<String, dynamic> lead) async {
    final priceCtrl = TextEditingController(
      text: lead['public_display_price'].toString(),
    );
    final tokenCtrl = TextEditingController(text: '200000');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Submit Booking (${lead['lead_code']})',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: BrokerTheme.navy,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Agreed Sale Price (₹)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: tokenCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Booking Token Amount (₹)',
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit Booking to Admin'),
            ),
          ],
        ),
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
          const SnackBar(
            content: Text('Booking submitted for Admin verification'),
          ),
        );
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _filterStatus == null,
                        checkmarkColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _filterStatus == null
                              ? Colors.white
                              : BrokerTheme.slateText,
                        ),
                        onSelected: (_) {
                          setState(() => _filterStatus = null);
                          _load();
                        },
                      ),
                      const SizedBox(width: 6),
                      ..._statuses.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(s.replaceAll('_', ' ')),
                            selected: _filterStatus == s,
                            checkmarkColor: Colors.white,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _filterStatus == s
                                  ? Colors.white
                                  : BrokerTheme.slateText,
                            ),
                            onSelected: (_) {
                              setState(() => _filterStatus = s);
                              _load();
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: BrokerTheme.navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onPressed: _createCustomerLead,
                icon: const Icon(Icons.person_add_alt_1, size: 16),
                label: const Text('Add Lead', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(10),
            child: Text(
              _error!,
              style: const TextStyle(color: BrokerTheme.crimson),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _leads.isEmpty
              ? const Center(
                  child: Text('No assigned leads match this filter.'),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 102),
                    itemCount: _leads.length,
                    itemBuilder: (_, idx) {
                      final l = _leads[idx] as Map<String, dynamic>;
                      final followups =
                          (l['followups'] as List<dynamic>? ?? []);
                      final visits = (l['site_visits'] as List<dynamic>? ?? []);
                      final buyerPhone = l['buyer_phone']?.toString() ?? '';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 14),
                        child: Padding(
                          padding: const EdgeInsets.all(15),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  BrokerStatusPill(
                                    label: l['lead_code'].toString(),
                                    color: BrokerTheme.navy,
                                    background: BrokerTheme.goldSoft,
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: BrokerTheme.lightGrey,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: BrokerTheme.border,
                                      ),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        isDense: true,
                                        value: _statuses.contains(l['status'])
                                            ? l['status'].toString()
                                            : null,
                                        hint: Text(
                                          l['status'].toString(),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: BrokerTheme.navy,
                                        ),
                                        items: _statuses
                                            .map(
                                              (s) => DropdownMenuItem(
                                                value: s,
                                                child: Text(
                                                  s.replaceAll('_', ' '),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (v) async {
                                          if (v != null) {
                                            await widget.api.patch(
                                              '/leads/${l['id']}/status',
                                              {'status': v},
                                            );
                                            _load();
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l['buyer_name']?.toString() ??
                                              'Buyer',
                                          style: const TextStyle(
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w800,
                                            color: BrokerTheme.slateText,
                                          ),
                                        ),
                                        Text(
                                          '${l['property_code']} • ${l['property_title']}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: BrokerTheme.mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (buyerPhone.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Copy Buyer Phone',
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 18,
                                        color: BrokerTheme.navy,
                                      ),
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: buyerPhone),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text('Copied $buyerPhone'),
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                              if (buyerPhone.isNotEmpty)
                                Text(
                                  'Phone: $buyerPhone',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: BrokerTheme.navy,
                                  ),
                                ),
                              if (l['initial_message'] != null &&
                                  l['initial_message']
                                      .toString()
                                      .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: BrokerTheme.lightGrey,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '"${l['initial_message']}"',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: BrokerTheme.slateText,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                              ],
                              if (followups.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Latest Follow-Up: ${(followups.first as Map<String, dynamic>)['note']}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: BrokerTheme.slateText,
                                  ),
                                ),
                              ],
                              if (visits.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Builder(builder: (_) {
                                  final v = visits.first as Map<String, dynamic>;
                                  final vStatus = (v['status'] ?? 'requested').toString().toLowerCase();
                                  final released = v['exact_location_released'] == true;
                                  final loc = v['approved_location'] as Map<String, dynamic>?;
                                  final adminNotes = v['admin_notes']?.toString();
                                  final canComplete = ['approved', 'rescheduled', 'confirmed', 'scheduled'].contains(vStatus);
                                  final isRejected = vStatus == 'rejected' || vStatus == 'cancelled';
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isRejected
                                          ? BrokerTheme.crimson.withValues(alpha: 0.08)
                                          : released
                                              ? BrokerTheme.emeraldSoft
                                              : BrokerTheme.goldSoft,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'Site Visit: ${vStatus.toUpperCase()}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: isRejected
                                                    ? BrokerTheme.crimson
                                                    : (released ? BrokerTheme.emerald : BrokerTheme.navy),
                                              ),
                                            ),
                                            if (canComplete)
                                              TextButton(
                                                style: TextButton.styleFrom(
                                                  padding: EdgeInsets.zero,
                                                  minimumSize: Size.zero,
                                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                ),
                                                onPressed: () => _completeVisit(v['id'].toString()),
                                                child: const Text(
                                                  'Mark Completed',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (adminNotes != null && adminNotes.trim().isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 4),
                                            child: Text(
                                              'Admin Note: $adminNotes',
                                              style: const TextStyle(fontSize: 11.5, color: BrokerTheme.slateText),
                                            ),
                                          ),
                                        if (released && loc != null)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 4),
                                            child: Text(
                                              'Unlocked: ${loc['exact_address'] ?? ''}${loc['exact_plot_number'] != null ? ' (Plot ${loc['exact_plot_number']})' : ''}',
                                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: BrokerTheme.emerald),
                                            ),
                                          )
                                        else if (!isRejected && vStatus != 'completed')
                                          const Padding(
                                            padding: EdgeInsets.only(top: 4),
                                            child: Text(
                                              'Awaiting Admin approval (exact location locked).',
                                              style: TextStyle(fontSize: 11.5, color: BrokerTheme.mutedText),
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.note_add_outlined,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Follow-Up',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      onPressed: () => _addFollowUp(l),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.calendar_today_outlined,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Req. Visit',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      onPressed: () => _scheduleVisit(l),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: BrokerTheme.navy,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                          horizontal: 6,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.book_online,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Book',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      onPressed: () => _requestBooking(l),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

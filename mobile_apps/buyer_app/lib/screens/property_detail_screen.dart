import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';

class PropertyDetailScreen extends StatefulWidget {
  final BuyerApiClient api;
  final String propertyId;

  const PropertyDetailScreen({
    super.key,
    required this.api,
    required this.propertyId,
  });

  @override
  State<PropertyDetailScreen> createState() => _PropertyDetailScreenState();
}

class _PropertyDetailScreenState extends State<PropertyDetailScreen> {
  PublicProperty? _prop;
  bool _loading = true;
  bool _saved = false;
  String? _error;
  int _imgIndex = 0;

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
      final data = await widget.api.get('/properties/public/${widget.propertyId}') as Map<String, dynamic>;
      bool isSaved = false;
      try {
        final wl = await widget.api.get('/properties/wishlist') as List<dynamic>;
        isSaved = wl.any((w) => (w as Map<String, dynamic>)['id'] == data['id']);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _prop = PublicProperty.fromJson(data);
        _saved = isSaved;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleWishlist() async {
    if (_prop == null) return;
    try {
      if (_saved) {
        await widget.api.delete('/properties/wishlist/${_prop!.id}');
      } else {
        await widget.api.post('/properties/wishlist/${_prop!.id}', {});
      }
      if (!mounted) return;
      setState(() => _saved = !_saved);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_saved ? 'Saved to Bhumi wishlist' : 'Removed from wishlist')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _submitEnquiry(String type, String label) async {
    if (_prop == null) return;
    final msgCtrl = TextEditingController();
    DateTime visitDate = DateTime.now().add(const Duration(days: 2));

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.navy),
                  ),
                  BhumiStatusPill(label: _prop!.propertyCode, color: AppTheme.navy, background: AppTheme.goldSoft),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _prop!.title,
                style: const TextStyle(fontSize: 13.5, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 16),
              if (type == 'schedule_site_visit') ...[
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: visitDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 90)),
                    );
                    if (picked != null) {
                      setDlgState(() => visitDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.lightGrey,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_month, color: AppTheme.navy),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Preferred Site Visit Date',
                                  style: TextStyle(fontSize: 11.5, color: AppTheme.mutedText)),
                              Text(
                                '${visitDate.day}/${visitDate.month}/${visitDate.year}',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.navy),
                              ),
                            ],
                          ),
                        ),
                        const Text('Change', style: TextStyle(color: AppTheme.navy, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: msgCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Message / preferred callback timing',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Submit $label'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;

    try {
      final payload = <String, dynamic>{
        'propertyId': _prop!.id,
        'enquiryType': type,
        'message': msgCtrl.text.trim().isEmpty ? '$label request' : msgCtrl.text.trim(),
        if (type == 'schedule_site_visit') 'preferredVisitDate': visitDate.toUtc().toIso8601String(),
      };
      final res = await widget.api.post('/enquiries', payload) as Map<String, dynamic>;
      final leadCode = (res['lead'] as Map<String, dynamic>)['lead_code'];
      if (mounted) {
        final note = type == 'schedule_site_visit'
            ? '$label submitted for Admin approval! Lead ID: $leadCode. Exact location unlocks after visit approval.'
            : '$label received for Admin review! Lead ID: $leadCode.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(note)),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_prop == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Property Details')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error ?? 'Property not available', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }

    final p = _prop!;
    final rateText = pricePerSqftText(p);

    return Scaffold(
      backgroundColor: AppTheme.lightGrey,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 290,
            pinned: true,
            backgroundColor: AppTheme.navyDeep,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                backgroundColor: Colors.black.withValues(alpha: 0.48),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new, size: 17, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: CircleAvatar(
                  backgroundColor: Colors.black.withValues(alpha: 0.48),
                  child: IconButton(
                    icon: Icon(
                      _saved ? Icons.favorite : Icons.favorite_border,
                      color: _saved ? AppTheme.goldBright : Colors.white,
                    ),
                    onPressed: _toggleWishlist,
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (p.imageUrls.isNotEmpty)
                    PageView.builder(
                      itemCount: p.imageUrls.length,
                      onPageChanged: (i) => setState(() => _imgIndex = i),
                      itemBuilder: (_, idx) => Image.network(
                        p.imageUrls[idx],
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: AppTheme.navy,
                          child: Icon(Icons.apartment, size: 54, color: AppTheme.goldBright),
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
                      child: const Icon(Icons.apartment_rounded, size: 70, color: AppTheme.goldBright),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.25),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.52),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (p.imageUrls.isNotEmpty)
                    Positioned(
                      bottom: 16,
                      left: 16,
                      right: 16,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (p.imageUrls.length > 1)
                            Row(
                              children: List.generate(
                                p.imageUrls.length,
                                (i) => AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: i == _imgIndex ? 20 : 7,
                                  height: 7,
                                  margin: const EdgeInsets.only(right: 5),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: i == _imgIndex ? AppTheme.goldBright : Colors.white60,
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.56),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${_imgIndex + 1} / ${p.imageUrls.length}',
                              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              BhumiStatusPill(
                                label: p.propertyCode,
                                color: AppTheme.navy,
                                background: AppTheme.goldSoft,
                              ),
                              BhumiStatusPill(
                                label: categoryLabel(p.category),
                                color: AppTheme.navy,
                              ),
                              BhumiStatusPill(
                                label: p.availabilityStatus.toUpperCase(),
                                color: AppTheme.emerald,
                                background: AppTheme.emeraldSoft,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                formatINR(p.askingPrice),
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.navy,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  p.isNegotiable ? '• Negotiable' : '• Fixed Price',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.gold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (rateText != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Approx. $rateText',
                              style: const TextStyle(fontSize: 12, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Text(
                            p.title,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.slateText),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.location_on_outlined, size: 17, color: AppTheme.gold),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  '${p.approximateLocation} • ${p.locality}, ${p.city}, ${p.state} - ${p.pinCode}',
                                  style: const TextStyle(color: AppTheme.mutedText, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    childAspectRatio: 2.35,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    children: [
                      if (p.plotSizeSqft != null)
                        _MetricTile(Icons.landscape_outlined, 'Plot Area', '${p.plotSizeSqft!.toStringAsFixed(0)} sq.ft'),
                      if (p.builtUpAreaSqft != null)
                        _MetricTile(Icons.square_foot, 'Built-up Area', '${p.builtUpAreaSqft!.toStringAsFixed(0)} sq.ft'),
                      if (p.dimensions != null) _MetricTile(Icons.straighten, 'Dimensions', p.dimensions!),
                      if (p.facingDirection != null)
                        _MetricTile(Icons.explore_outlined, 'Facing', p.facingDirection!),
                      if (p.roadWidthFt != null)
                        _MetricTile(Icons.add_road, 'Road Width', '${p.roadWidthFt!.toStringAsFixed(0)} ft'),
                      _MetricTile(
                        Icons.verified_outlined,
                        'Status',
                        p.constructionStatus == 'ready_to_move' ? 'Ready to Move' : 'Under Construction',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'About Property',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.navy),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            p.description.isNotEmpty ? p.description : 'Admin-verified Bhumi property listing.',
                            style: const TextStyle(color: AppTheme.slateText, height: 1.5, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (p.amenities.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Amenities & Features',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.navy),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: p.amenities
                                  .map(
                                    (a) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                      decoration: BoxDecoration(
                                        color: AppTheme.lightGrey,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppTheme.border),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.check_circle, size: 14, color: AppTheme.emerald),
                                          const SizedBox(width: 6),
                                          Text(a, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (p.nearbyFacilities.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Nearby Landmarks',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.navy),
                            ),
                            const SizedBox(height: 8),
                            ...p.nearbyFacilities.map(
                              (f) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    const Icon(Icons.near_me_outlined, size: 17, color: AppTheme.navy),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text(f, style: const TextStyle(fontSize: 13.5))),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: AppTheme.navy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.gold.withValues(alpha: 0.5)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.shield_outlined, color: AppTheme.navy, size: 22),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Bhumi Privacy Shield: Owner phone/email, exact plot number, private ownership records, and internal brokerage margins remain protected and hidden from buyers.',
                            style: TextStyle(fontSize: 12, color: AppTheme.slateText, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.phone_callback_outlined, size: 18),
                          label: const Text('Callback'),
                          onPressed: () => _submitEnquiry('request_callback', 'Request Callback'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.info_outline, size: 18),
                          label: const Text('More Info'),
                          onPressed: () => _submitEnquiry('more_info', 'Ask for More Info'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: AppTheme.border)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _submitEnquiry('enquire_now', 'Enquire Now'),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('Enquire Now'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.gold,
                    foregroundColor: AppTheme.navyDeep,
                  ),
                  onPressed: () => _submitEnquiry('schedule_site_visit', 'Schedule Site Visit'),
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: const Text('Site Visit'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String val;

  const _MetricTile(this.icon, this.label, this.val);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.lightGrey,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppTheme.navy),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                Text(
                  val,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.navy),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

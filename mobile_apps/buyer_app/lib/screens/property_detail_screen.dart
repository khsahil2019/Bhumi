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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/properties/public/${widget.propertyId}') as Map<String, dynamic>;
      setState(() => _prop = PublicProperty.fromJson(data));
    } catch (_) {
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
      setState(() => _saved = !_saved);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_saved ? 'Added to wishlist' : 'Removed from wishlist')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _submitEnquiry(String type, String label) async {
    if (_prop == null) return;
    final msgCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: msgCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Your message / preferred time',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final payload = <String, dynamic>{
        'propertyId': _prop!.id,
        'enquiryType': type,
        'message': msgCtrl.text.trim(),
        if (type == 'schedule_site_visit')
          'preferredVisitDate': DateTime.now().add(const Duration(days: 2)).toUtc().toIso8601String(),
      };
      final res = await widget.api.post('/enquiries', payload) as Map<String, dynamic>;
      final leadCode = (res['lead'] as Map<String, dynamic>)['lead_code'];
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label submitted! Lead ID: $leadCode')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_prop == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Property')),
        body: const Center(child: Text('Property not available')),
      );
    }
    final p = _prop!;

    return Scaffold(
      appBar: AppBar(
        title: Text(p.propertyCode),
        actions: [
          IconButton(
            icon: Icon(_saved ? Icons.favorite : Icons.favorite_border, color: AppTheme.gold),
            onPressed: _toggleWishlist,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p.imageUrls.isNotEmpty)
            SizedBox(
              height: 210,
              child: PageView(
                children: p.imageUrls
                    .map((u) => ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(u, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.image)),
                        ))
                    .toList(),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatINR(p.askingPrice),
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.navy)),
              Chip(
                label: Text(p.isNegotiable ? 'Negotiable' : 'Fixed Price'),
                backgroundColor: AppTheme.gold.withValues(alpha: 0.2),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(p.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${p.approximateLocation} • ${p.locality}, ${p.city}, ${p.state} - ${p.pinCode}',
              style: const TextStyle(color: Colors.black54)),
          const Divider(height: 24),
          Text(p.description),
          const SizedBox(height: 16),
          _specRow('Property ID', p.propertyCode),
          _specRow('Category', p.category.replaceAll('_', ' ')),
          if (p.plotSizeSqft != null) _specRow('Plot Area', '${p.plotSizeSqft} sq.ft'),
          if (p.builtUpAreaSqft != null) _specRow('Built-up Area', '${p.builtUpAreaSqft} sq.ft'),
          if (p.dimensions != null) _specRow('Dimensions', p.dimensions!),
          if (p.facingDirection != null) _specRow('Facing', p.facingDirection!),
          if (p.roadWidthFt != null) _specRow('Road Width', '${p.roadWidthFt} ft'),
          _specRow('Status', p.availabilityStatus.toUpperCase()),
          const SizedBox(height: 16),
          if (p.amenities.isNotEmpty) ...[
            const Text('Amenities', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: p.amenities.map((a) => Chip(label: Text(a))).toList(),
            ),
            const SizedBox(height: 16),
          ],
          if (p.nearbyFacilities.isNotEmpty) ...[
            const Text('Nearby Facilities', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            ...p.nearbyFacilities.map((f) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.place, size: 18, color: AppTheme.navy),
                  title: Text(f),
                )),
          ],
          const SizedBox(height: 16),
          const Text(
            'Protected Privacy: Owner contact details and exact plot numbers are safeguarded by Property Network until verified transaction stages.',
            style: TextStyle(fontSize: 12, color: Colors.black54, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.navy, foregroundColor: Colors.white),
                icon: const Icon(Icons.chat),
                label: const Text('Enquire Now'),
                onPressed: () => _submitEnquiry('enquire_now', 'Enquire Now'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.phone_callback),
                label: const Text('Request Callback'),
                onPressed: () => _submitEnquiry('request_callback', 'Request Callback'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.gold, foregroundColor: AppTheme.navy),
                icon: const Icon(Icons.calendar_today),
                label: const Text('Schedule Site Visit'),
                onPressed: () => _submitEnquiry('schedule_site_visit', 'Schedule Site Visit'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.info_outline),
                label: const Text('Ask for More Info'),
                onPressed: () => _submitEnquiry('more_info', 'Ask for More Info'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _specRow(String label, String val) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Colors.black54)),
            Text(val, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

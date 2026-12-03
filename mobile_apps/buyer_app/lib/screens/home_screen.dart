import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
import 'property_detail_screen.dart';

class BuyerHomeScreen extends StatefulWidget {
  final BuyerApiClient api;
  final void Function(String? category, String? query) onOpenSearch;

  const BuyerHomeScreen({
    super.key,
    required this.api,
    required this.onOpenSearch,
  });

  @override
  State<BuyerHomeScreen> createState() => _BuyerHomeScreenState();
}

class _BuyerHomeScreenState extends State<BuyerHomeScreen> {
  bool _loading = true;
  List<PublicProperty> _featured = [];
  List<PublicProperty> _latest = [];
  List<PublicProperty> _recentlyViewed = [];
  List<Map<String, dynamic>> _locations = [];
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.get('/properties/home') as Map<String, dynamic>;
      setState(() {
        _featured = (data['featured'] as List<dynamic>? ?? [])
            .map((e) => PublicProperty.fromJson(e as Map<String, dynamic>))
            .toList();
        _latest = (data['latest'] as List<dynamic>? ?? [])
            .map((e) => PublicProperty.fromJson(e as Map<String, dynamic>))
            .toList();
        _recentlyViewed = (data['recentlyViewed'] as List<dynamic>? ?? [])
            .map((e) => PublicProperty.fromJson(e as Map<String, dynamic>))
            .toList();
        _locations = (data['popularLocations'] as List<dynamic>? ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = const [
      ('residential_plot', 'Residential Plots', Icons.landscape),
      ('flat_apartment', 'Flats & Apartments', Icons.apartment),
      ('independent_house', 'Independent Houses', Icons.home_work),
      ('commercial', 'Commercial', Icons.business),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Search city, locality, PIN code, or property ID...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => widget.onOpenSearch(null, _searchCtrl.text.trim()),
              ),
            ),
            onSubmitted: (val) => widget.onOpenSearch(null, val.trim()),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final (key, label, icon) = categories[idx];
                return ActionChip(
                  avatar: Icon(icon, size: 18, color: AppTheme.navy),
                  label: Text(label),
                  onPressed: () => widget.onOpenSearch(key, null),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else ...[
            _sectionHeader('Featured Properties'),
            const SizedBox(height: 8),
            SizedBox(
              height: 230,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _featured.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _propertyCard(_featured[i], width: 270),
              ),
            ),
            const SizedBox(height: 20),
            if (_locations.isNotEmpty) ...[
              _sectionHeader('Popular Locations'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _locations
                    .map(
                      (loc) => ActionChip(
                        label: Text('${loc['city']} (${loc['property_count']})'),
                        onPressed: () => widget.onOpenSearch(null, loc['city'].toString()),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 20),
            ],
            if (_recentlyViewed.isNotEmpty) ...[
              _sectionHeader('Recently Viewed'),
              const SizedBox(height: 8),
              ..._recentlyViewed.take(3).map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _propertyCard(p),
                  )),
              const SizedBox(height: 12),
            ],
            _sectionHeader('Latest Verified Listings'),
            const SizedBox(height: 8),
            ..._latest.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _propertyCard(p),
                )),
          ],
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) => Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.navy),
      );

  Widget _propertyCard(PublicProperty p, {double? width}) {
    final img = p.imageUrls.isNotEmpty ? p.imageUrls.first : null;
    return SizedBox(
      width: width,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PropertyDetailScreen(api: widget.api, propertyId: p.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 115,
                width: double.infinity,
                color: Colors.blueGrey.shade100,
                child: img != null
                    ? Image.network(img, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.apartment, size: 42))
                    : const Icon(Icons.apartment, size: 42),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(formatINR(p.askingPrice),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.navy)),
                        if (p.isFeatured)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.gold,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('FEATURED',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text('${p.locality}, ${p.city}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

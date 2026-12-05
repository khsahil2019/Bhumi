import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
import '../widgets/property_card.dart';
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
  String? _error;
  List<PublicProperty> _featured = [];
  List<PublicProperty> _latest = [];
  List<PublicProperty> _recentlyViewed = [];
  List<Map<String, dynamic>> _locations = [];
  Set<String> _wishlistIds = {};
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final homeFuture = widget.api.get('/properties/home');
      final wlFuture = widget.api.get('/properties/wishlist').catchError((_) => <dynamic>[]);
      final results = await Future.wait([homeFuture, wlFuture]);
      final data = results[0] as Map<String, dynamic>;
      final wl = results[1] as List<dynamic>;

      if (!mounted) return;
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
        _wishlistIds = wl.map((w) => (w as Map<String, dynamic>)['id'].toString()).toSet();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleWishlist(PublicProperty p) async {
    final currentlySaved = _wishlistIds.contains(p.id);
    setState(() {
      if (currentlySaved) {
        _wishlistIds.remove(p.id);
      } else {
        _wishlistIds.add(p.id);
      }
    });
    try {
      if (currentlySaved) {
        await widget.api.delete('/properties/wishlist/${p.id}');
      } else {
        await widget.api.post('/properties/wishlist/${p.id}', {});
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(currentlySaved ? 'Removed from wishlist' : 'Saved to Bhumi wishlist')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (currentlySaved) {
          _wishlistIds.add(p.id);
        } else {
          _wishlistIds.remove(p.id);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _openDetail(PublicProperty p) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PropertyDetailScreen(api: widget.api, propertyId: p.id)),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final firstName = (widget.api.currentUser?['fullName']?.toString() ??
            widget.api.currentUser?['full_name']?.toString() ??
            'Buyer')
        .split(' ')
        .first;

    const categories = [
      ('residential_plot', 'Plots', Icons.landscape_rounded, Color(0xFF0F9D58)),
      ('flat_apartment', 'Flats', Icons.apartment_rounded, Color(0xFF2563EB)),
      ('independent_house', 'Houses', Icons.home_work_rounded, Color(0xFFD97706)),
      ('commercial', 'Commercial', Icons.business_rounded, Color(0xFF7C3AED)),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            decoration: const BoxDecoration(
              gradient: AppTheme.heroGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hello, $firstName',
                  style: const TextStyle(color: AppTheme.goldBright, fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Discover Your Next\nVerified Property',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.2,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Search city, locality, PIN, Bhumi ID...',
                            prefixIcon: Icon(Icons.search, color: AppTheme.navy),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          ),
                          onSubmitted: (val) => widget.onOpenSearch(null, val.trim()),
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.goldSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.tune, color: AppTheme.navy),
                          tooltip: 'Search & Filters',
                          onPressed: () => widget.onOpenSearch(null, _searchCtrl.text.trim()),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    childAspectRatio: 0.94,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: categories.length,
                  itemBuilder: (_, idx) {
                    final (key, label, icon, accent) = categories[idx];
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => widget.onOpenSearch(key, null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(icon, size: 22, color: accent),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.navy),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 22),
                if (_loading)
                  const Center(child: Padding(padding: EdgeInsets.all(36), child: CircularProgressIndicator()))
                else if (_error != null && _featured.isEmpty && _latest.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(Icons.wifi_off_rounded, size: 38, color: AppTheme.crimson),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.crimson)),
                          const SizedBox(height: 12),
                          FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                else ...[
                  if (_featured.isNotEmpty) ...[
                    BhumiSectionHeader(
                      title: 'Featured Showcase',
                      subtitle: 'Handpicked verified listings',
                      actionLabel: 'Explore All',
                      onAction: () => widget.onOpenSearch(null, null),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 260,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _featured.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final p = _featured[i];
                          return SizedBox(
                            width: 280,
                            child: BhumiPropertyCard(
                              property: p,
                              compact: true,
                              isSaved: _wishlistIds.contains(p.id),
                              onToggleSave: () => _toggleWishlist(p),
                              onTap: () => _openDetail(p),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (_locations.isNotEmpty) ...[
                    const BhumiSectionHeader(
                      title: 'Popular Destinations',
                      subtitle: 'High-demand verified corridors',
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _locations
                          .map(
                            (loc) => InkWell(
                              borderRadius: BorderRadius.circular(24),
                              onTap: () => widget.onOpenSearch(null, loc['city'].toString()),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.place, size: 15, color: AppTheme.gold),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${loc['city']}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.navy),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.lightGrey,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${loc['property_count']}',
                                        style: const TextStyle(
                                            fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.mutedText),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (_recentlyViewed.isNotEmpty) ...[
                    const BhumiSectionHeader(
                      title: 'Continue Exploring',
                      subtitle: 'Properties you recently viewed',
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 256,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _recentlyViewed.take(5).length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final p = _recentlyViewed[i];
                          return SizedBox(
                            width: 265,
                            child: BhumiPropertyCard(
                              property: p,
                              compact: true,
                              isSaved: _wishlistIds.contains(p.id),
                              onToggleSave: () => _toggleWishlist(p),
                              onTap: () => _openDetail(p),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  BhumiSectionHeader(
                    title: 'Latest Verified Listings',
                    subtitle: '${_latest.length} approved properties ready to inspect',
                    actionLabel: 'Filter',
                    onAction: () => widget.onOpenSearch(null, null),
                  ),
                  const SizedBox(height: 12),
                  ..._latest.map(
                    (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: BhumiPropertyCard(
                        property: p,
                        isSaved: _wishlistIds.contains(p.id),
                        onToggleSave: () => _toggleWishlist(p),
                        onTap: () => _openDetail(p),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppTheme.heroGradient,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Row(
                      children: [
                        BhumiLogoMark(size: 46),
                        SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bhumi Buyer Privacy Shield',
                                style: TextStyle(color: AppTheme.goldBright, fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'All properties are vetted by admins. Owner contacts and plot details stay protected until booking.',
                                style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

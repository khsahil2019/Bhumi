import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
import '../widgets/property_card.dart';
import 'compare_screen.dart';
import 'property_detail_screen.dart';

class WishlistScreen extends StatefulWidget {
  final BuyerApiClient api;
  const WishlistScreen({super.key, required this.api});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  List<PublicProperty> _items = [];
  final Set<String> _selectedForCompare = {};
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
      final data = await widget.api.get('/properties/wishlist') as List<dynamic>;
      if (!mounted) return;
      final loaded = data.map((e) => PublicProperty.fromJson(e as Map<String, dynamic>)).toList();
      final validIds = loaded.map((e) => e.id).toSet();
      setState(() {
        _items = loaded;
        _selectedForCompare.removeWhere((id) => !validIds.contains(id));
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(PublicProperty p) async {
    try {
      await widget.api.delete('/properties/wishlist/${p.id}');
      if (!mounted) return;
      setState(() {
        _items.removeWhere((x) => x.id == p.id);
        _selectedForCompare.remove(p.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed ${p.propertyCode} from wishlist')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _openCompareScreen() {
    if (_items.length < 2) return;
    final picked = _selectedForCompare.length >= 2
        ? _items.where((p) => _selectedForCompare.contains(p.id)).take(4).toList()
        : _items.take(4).toList();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CompareScreen(api: widget.api, initialProperties: picked),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) {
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

    final compareCount = _selectedForCompare.length >= 2
        ? _selectedForCompare.length
        : (_items.length > 4 ? 4 : _items.length);

    return RefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(28),
              children: const [
                SizedBox(height: 90),
                Icon(Icons.favorite_outline_rounded, size: 64, color: AppTheme.mutedText),
                SizedBox(height: 16),
                Center(
                  child: Text(
                    'Your Bhumi Shortlist is Empty',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.navy),
                  ),
                ),
                SizedBox(height: 8),
                Center(
                  child: Text(
                    'Tap the heart icon on any verified property to save it, receive price alerts, and compare specs side by side.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.mutedText, height: 1.4),
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
              itemCount: _items.length + 1,
              itemBuilder: (_, idx) {
                if (idx == 0) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppTheme.heroGradient,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_items.length} Shortlisted ${_items.length == 1 ? 'Property' : 'Properties'}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                            const BhumiStatusPill(
                              label: 'Price Alerts On',
                              color: AppTheme.navyDeep,
                              background: AppTheme.goldBright,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _items.length >= 2
                              ? 'Tap "Compare" badges on cards to pick 2–4 properties or compare all right now.'
                              : 'Save at least 2 properties to unlock the side-by-side Compare view.',
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                        if (_items.length >= 2) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.goldBright,
                                foregroundColor: AppTheme.navyDeep,
                              ),
                              onPressed: _openCompareScreen,
                              icon: const Icon(Icons.compare_arrows),
                              label: Text('Open Compare Screen ($compareCount)'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                final p = _items[idx - 1];
                final isSelected = _selectedForCompare.contains(p.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: BhumiPropertyCard(
                    property: p,
                    isSaved: true,
                    onToggleSave: () => _remove(p),
                    selectedForCompare: isSelected,
                    onSelectCompare: _items.length >= 2
                        ? (_) {
                            setState(() {
                              if (isSelected) {
                                _selectedForCompare.remove(p.id);
                              } else if (_selectedForCompare.length < 4) {
                                _selectedForCompare.add(p.id);
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Maximum 4 properties can be compared at once.')),
                                );
                              }
                            });
                          }
                        : null,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PropertyDetailScreen(api: widget.api, propertyId: p.id),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

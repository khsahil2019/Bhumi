import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
import '../widgets/property_card.dart';
import 'property_detail_screen.dart';

class BuyerSearchScreen extends StatefulWidget {
  final BuyerApiClient api;
  final String? initialCategory;
  final String? initialQuery;

  const BuyerSearchScreen({
    super.key,
    required this.api,
    this.initialCategory,
    this.initialQuery,
  });

  @override
  State<BuyerSearchScreen> createState() => _BuyerSearchScreenState();
}

class _BuyerSearchScreenState extends State<BuyerSearchScreen> {
  final _qCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _localityCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _minBudgetCtrl = TextEditingController();
  final _maxBudgetCtrl = TextEditingController();
  final _minPlotCtrl = TextEditingController();
  final _minBuiltCtrl = TextEditingController();

  String? _category;
  String? _facing;
  String? _constructionStatus;
  String? _negotiable;
  String _sort = 'featured';
  bool _loading = false;
  String? _error;
  List<PublicProperty> _results = [];
  Set<String> _wishlistIds = {};

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    if (widget.initialQuery != null) _qCtrl.text = widget.initialQuery!;
    _search();
  }

  @override
  void dispose() {
    _qCtrl.dispose();
    _stateCtrl.dispose();
    _cityCtrl.dispose();
    _localityCtrl.dispose();
    _areaCtrl.dispose();
    _pinCtrl.dispose();
    _minBudgetCtrl.dispose();
    _maxBudgetCtrl.dispose();
    _minPlotCtrl.dispose();
    _minBuiltCtrl.dispose();
    super.dispose();
  }

  int get _activeFilterCount {
    int count = 0;
    for (final c in [
      _stateCtrl,
      _cityCtrl,
      _localityCtrl,
      _areaCtrl,
      _pinCtrl,
      _minBudgetCtrl,
      _maxBudgetCtrl,
      _minPlotCtrl,
      _minBuiltCtrl,
    ]) {
      if (c.text.trim().isNotEmpty) count++;
    }
    if (_category != null && _category!.isNotEmpty) count++;
    if (_facing != null && _facing!.isNotEmpty) count++;
    if (_constructionStatus != null && _constructionStatus!.isNotEmpty) count++;
    if (_negotiable != null && _negotiable!.isNotEmpty) count++;
    return count;
  }

  void _clearAllFilters() {
    for (final c in [
      _qCtrl,
      _stateCtrl,
      _cityCtrl,
      _localityCtrl,
      _areaCtrl,
      _pinCtrl,
      _minBudgetCtrl,
      _maxBudgetCtrl,
      _minPlotCtrl,
      _minBuiltCtrl,
    ]) {
      c.clear();
    }
    setState(() {
      _category = null;
      _facing = null;
      _constructionStatus = null;
      _negotiable = null;
      _sort = 'featured';
    });
    _search();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, String>{'sort': _sort};
      if (_qCtrl.text.trim().isNotEmpty) params['q'] = _qCtrl.text.trim();
      if (_stateCtrl.text.trim().isNotEmpty) params['state'] = _stateCtrl.text.trim();
      if (_cityCtrl.text.trim().isNotEmpty) params['city'] = _cityCtrl.text.trim();
      if (_localityCtrl.text.trim().isNotEmpty) params['locality'] = _localityCtrl.text.trim();
      if (_areaCtrl.text.trim().isNotEmpty) params['areaName'] = _areaCtrl.text.trim();
      if (_pinCtrl.text.trim().isNotEmpty) params['pinCode'] = _pinCtrl.text.trim();
      if (_minBudgetCtrl.text.trim().isNotEmpty) params['minBudget'] = _minBudgetCtrl.text.trim();
      if (_maxBudgetCtrl.text.trim().isNotEmpty) params['maxBudget'] = _maxBudgetCtrl.text.trim();
      if (_minPlotCtrl.text.trim().isNotEmpty) params['minPlotSize'] = _minPlotCtrl.text.trim();
      if (_minBuiltCtrl.text.trim().isNotEmpty) params['minBuiltUpArea'] = _minBuiltCtrl.text.trim();
      if (_category != null && _category!.isNotEmpty) params['category'] = _category!;
      if (_facing != null && _facing!.isNotEmpty) params['facingDirection'] = _facing!;
      if (_constructionStatus != null && _constructionStatus!.isNotEmpty) {
        params['constructionStatus'] = _constructionStatus!;
      }
      if (_negotiable != null && _negotiable!.isNotEmpty) params['isNegotiable'] = _negotiable!;

      final results = await Future.wait([
        widget.api.get('/properties/public', query: params),
        widget.api.get('/properties/wishlist').catchError((_) => <dynamic>[]),
      ]);
      final data = results[0] as List<dynamic>;
      final wl = results[1] as List<dynamic>;

      if (!mounted) return;
      setState(() {
        _results = data.map((e) => PublicProperty.fromJson(e as Map<String, dynamic>)).toList();
        _wishlistIds = wl.map((w) => (w as Map<String, dynamic>)['id'].toString()).toSet();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleWishlist(PublicProperty p) async {
    final saved = _wishlistIds.contains(p.id);
    setState(() {
      if (saved) {
        _wishlistIds.remove(p.id);
      } else {
        _wishlistIds.add(p.id);
      }
    });
    try {
      if (saved) {
        await widget.api.delete('/properties/wishlist/${p.id}');
      } else {
        await widget.api.post('/properties/wishlist/${p.id}', {});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (saved) {
          _wishlistIds.add(p.id);
        } else {
          _wishlistIds.remove(p.id);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          builder: (_, ctrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Filter Properties',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.navy),
                    ),
                    TextButton(
                      onPressed: () {
                        for (final c in [
                          _stateCtrl,
                          _cityCtrl,
                          _localityCtrl,
                          _areaCtrl,
                          _pinCtrl,
                          _minBudgetCtrl,
                          _maxBudgetCtrl,
                          _minPlotCtrl,
                          _minBuiltCtrl,
                        ]) {
                          c.clear();
                        }
                        setSheetState(() {
                          _category = null;
                          _facing = null;
                          _constructionStatus = null;
                          _negotiable = null;
                        });
                      },
                      child: const Text('Reset All'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: ctrl,
                  padding: const EdgeInsets.all(18),
                  children: [
                    const Text('Location', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.navy)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: _stateCtrl, decoration: const InputDecoration(labelText: 'State'))),
                        const SizedBox(width: 10),
                        Expanded(child: TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City'))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: _localityCtrl, decoration: const InputDecoration(labelText: 'Locality'))),
                        const SizedBox(width: 10),
                        Expanded(child: TextField(controller: _areaCtrl, decoration: const InputDecoration(labelText: 'Area / Zone'))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _pinCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'PIN Code'),
                    ),
                    const SizedBox(height: 18),
                    const Text('Category', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.navy)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in const [
                          (null, 'All'),
                          ('residential_plot', 'Plot'),
                          ('flat_apartment', 'Apartment'),
                          ('independent_house', 'House'),
                          ('commercial', 'Commercial'),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: _category == entry.$1,
                            labelStyle: TextStyle(
                              color: _category == entry.$1 ? Colors.white : AppTheme.slateText,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setSheetState(() => _category = entry.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text('Budget & Dimensions', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.navy)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minBudgetCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Min Budget (₹)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _maxBudgetCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Max Budget (₹)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minPlotCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Min Plot (sq.ft)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _minBuiltCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Min Built-up (sq.ft)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    DropdownButtonFormField<String?>(
                      initialValue: _facing,
                      decoration: const InputDecoration(labelText: 'Facing Direction'),
                      items: const [
                        DropdownMenuItem(value: null, child: Text('Any Facing')),
                        DropdownMenuItem(value: 'North', child: Text('North')),
                        DropdownMenuItem(value: 'South', child: Text('South')),
                        DropdownMenuItem(value: 'East', child: Text('East')),
                        DropdownMenuItem(value: 'West', child: Text('West')),
                        DropdownMenuItem(value: 'North-East', child: Text('North-East')),
                        DropdownMenuItem(value: 'North-West', child: Text('North-West')),
                      ],
                      onChanged: (v) => setSheetState(() => _facing = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _constructionStatus,
                            decoration: const InputDecoration(labelText: 'Readiness'),
                            items: const [
                              DropdownMenuItem(value: null, child: Text('Any')),
                              DropdownMenuItem(value: 'ready_to_move', child: Text('Ready to Move')),
                              DropdownMenuItem(value: 'under_construction', child: Text('Under Construction')),
                            ],
                            onChanged: (v) => setSheetState(() => _constructionStatus = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _negotiable,
                            decoration: const InputDecoration(labelText: 'Price Type'),
                            items: const [
                              DropdownMenuItem(value: null, child: Text('Any')),
                              DropdownMenuItem(value: 'true', child: Text('Negotiable')),
                              DropdownMenuItem(value: 'false', child: Text('Fixed Price')),
                            ],
                            onChanged: (v) => setSheetState(() => _negotiable = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppTheme.border)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _search();
                    },
                    child: const Text('Apply Filters & Show Results'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filterCount = _activeFilterCount;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qCtrl,
                      decoration: InputDecoration(
                        hintText: 'City, locality, PIN or Bhumi ID...',
                        prefixIcon: const Icon(Icons.search, color: AppTheme.navy),
                        suffixIcon: _qCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _qCtrl.clear();
                                  _search();
                                },
                              )
                            : null,
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _openFilterSheet,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: filterCount > 0 ? AppTheme.navy : AppTheme.lightGrey,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: filterCount > 0 ? AppTheme.navy : AppTheme.border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.tune, size: 19, color: filterCount > 0 ? AppTheme.goldBright : AppTheme.navy),
                          if (filterCount > 0) ...[
                            const SizedBox(width: 5),
                            Text(
                              '$filterCount',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    PopupMenuButton<String>(
                      initialValue: _sort,
                      onSelected: (v) {
                        setState(() => _sort = v);
                        _search();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'featured', child: Text('Sort: Featured')),
                        PopupMenuItem(value: 'latest', child: Text('Sort: Latest')),
                        PopupMenuItem(value: 'price_asc', child: Text('Sort: Lowest Price')),
                        PopupMenuItem(value: 'price_desc', child: Text('Sort: Highest Price')),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppTheme.goldSoft,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.sort, size: 15, color: AppTheme.navy),
                            const SizedBox(width: 4),
                            Text(
                              switch (_sort) {
                                'latest' => 'Latest',
                                'price_asc' => 'Low to High',
                                'price_desc' => 'High to Low',
                                _ => 'Featured',
                              },
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.navy),
                            ),
                            const Icon(Icons.arrow_drop_down, size: 16, color: AppTheme.navy),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final c in const [
                      ('residential_plot', 'Plots'),
                      ('flat_apartment', 'Flats'),
                      ('independent_house', 'Houses'),
                      ('commercial', 'Commercial'),
                    ]) ...[
                      ChoiceChip(
                        label: Text(c.$2),
                        selected: _category == c.$1,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _category == c.$1 ? Colors.white : AppTheme.slateText,
                        ),
                        onSelected: (sel) {
                          setState(() => _category = sel ? c.$1 : null);
                          _search();
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    FilterChip(
                      label: const Text('Ready to Move'),
                      selected: _constructionStatus == 'ready_to_move',
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _constructionStatus == 'ready_to_move' ? Colors.white : AppTheme.slateText,
                      ),
                      onSelected: (sel) {
                        setState(() => _constructionStatus = sel ? 'ready_to_move' : null);
                        _search();
                      },
                    ),
                    const SizedBox(width: 6),
                    FilterChip(
                      label: const Text('Negotiable'),
                      selected: _negotiable == 'true',
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _negotiable == 'true' ? Colors.white : AppTheme.slateText,
                      ),
                      onSelected: (sel) {
                        setState(() => _negotiable = sel ? 'true' : null);
                        _search();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (filterCount > 0 || _qCtrl.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_results.length} matching properties',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.mutedText),
                ),
                TextButton(
                  onPressed: _clearAllFilters,
                  style: TextButton.styleFrom(minimumSize: Size.zero, padding: EdgeInsets.zero),
                  child: const Text('Clear All', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!, style: const TextStyle(color: AppTheme.crimson)),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.search_off_rounded, size: 48, color: AppTheme.mutedText),
                            const SizedBox(height: 12),
                            const Text(
                              'No matching verified properties found.',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.navy),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Try adjusting your budget, locality, or property category filters.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.mutedText),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton(onPressed: _clearAllFilters, child: const Text('Reset Filters')),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _search,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 100),
                        itemCount: _results.length,
                        itemBuilder: (_, idx) {
                          final p = _results[idx];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: BhumiPropertyCard(
                              property: p,
                              isSaved: _wishlistIds.contains(p.id),
                              onToggleSave: () => _toggleWishlist(p),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => PropertyDetailScreen(api: widget.api, propertyId: p.id),
                                ),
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

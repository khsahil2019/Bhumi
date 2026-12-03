import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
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
  final _cityCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _minBudgetCtrl = TextEditingController();
  final _maxBudgetCtrl = TextEditingController();
  String? _category;
  String? _facing;
  String? _constructionStatus;
  String? _negotiable;
  String _sort = 'featured';
  bool _loading = false;
  List<PublicProperty> _results = [];

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    if (widget.initialQuery != null) _qCtrl.text = widget.initialQuery!;
    _search();
  }

  Future<void> _search() async {
    setState(() => _loading = true);
    try {
      final params = <String, String>{'sort': _sort};
      if (_qCtrl.text.trim().isNotEmpty) params['q'] = _qCtrl.text.trim();
      if (_cityCtrl.text.trim().isNotEmpty) params['city'] = _cityCtrl.text.trim();
      if (_pinCtrl.text.trim().isNotEmpty) params['pinCode'] = _pinCtrl.text.trim();
      if (_minBudgetCtrl.text.trim().isNotEmpty) params['minBudget'] = _minBudgetCtrl.text.trim();
      if (_maxBudgetCtrl.text.trim().isNotEmpty) params['maxBudget'] = _maxBudgetCtrl.text.trim();
      if (_category != null && _category!.isNotEmpty) params['category'] = _category!;
      if (_facing != null && _facing!.isNotEmpty) params['facingDirection'] = _facing!;
      if (_constructionStatus != null && _constructionStatus!.isNotEmpty) {
        params['constructionStatus'] = _constructionStatus!;
      }
      if (_negotiable != null && _negotiable!.isNotEmpty) params['isNegotiable'] = _negotiable!;

      final data = await widget.api.get('/properties/public', query: params) as List<dynamic>;
      setState(() {
        _results = data.map((e) => PublicProperty.fromJson(e as Map<String, dynamic>)).toList();
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Keyword, locality, title...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: _sort,
                    items: const [
                      DropdownMenuItem(value: 'featured', child: Text('Featured')),
                      DropdownMenuItem(value: 'latest', child: Text('Latest')),
                      DropdownMenuItem(value: 'price_asc', child: Text('Lowest Price')),
                      DropdownMenuItem(value: 'price_desc', child: Text('Highest Price')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _sort = v);
                        _search();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: _cityCtrl,
                        decoration: const InputDecoration(labelText: 'City', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: _pinCtrl,
                        decoration: const InputDecoration(labelText: 'PIN', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String?>(
                      hint: const Text('Category'),
                      value: _category,
                      items: const [
                        DropdownMenuItem(value: null, child: Text('All Categories')),
                        DropdownMenuItem(value: 'residential_plot', child: Text('Plot')),
                        DropdownMenuItem(value: 'flat_apartment', child: Text('Apartment')),
                        DropdownMenuItem(value: 'independent_house', child: Text('House')),
                        DropdownMenuItem(value: 'commercial', child: Text('Commercial')),
                      ],
                      onChanged: (v) => setState(() => _category = v),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String?>(
                      hint: const Text('Facing'),
                      value: _facing,
                      items: const [
                        DropdownMenuItem(value: null, child: Text('Any Facing')),
                        DropdownMenuItem(value: 'North', child: Text('North')),
                        DropdownMenuItem(value: 'East', child: Text('East')),
                        DropdownMenuItem(value: 'North-East', child: Text('North-East')),
                        DropdownMenuItem(value: 'West', child: Text('West')),
                      ],
                      onChanged: (v) => setState(() => _facing = v),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.navy, foregroundColor: Colors.white),
                      onPressed: _search,
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _results.isEmpty
                  ? const Center(child: Text('No matching approved properties found.'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: _results.length,
                      itemBuilder: (_, idx) {
                        final p = _results[idx];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.navy,
                              child: const Icon(Icons.home, color: AppTheme.gold),
                            ),
                            title: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${p.propertyCode} • ${p.locality}, ${p.city}'),
                            trailing: Text(formatINR(p.askingPrice),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, color: AppTheme.navy)),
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
      ],
    );
  }
}

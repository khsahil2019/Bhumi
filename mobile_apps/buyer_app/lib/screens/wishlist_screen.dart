import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
import 'property_detail_screen.dart';

class WishlistScreen extends StatefulWidget {
  final BuyerApiClient api;
  const WishlistScreen({super.key, required this.api});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  List<PublicProperty> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.get('/properties/wishlist') as List<dynamic>;
      setState(() {
        _items = data.map((e) => PublicProperty.fromJson(e as Map<String, dynamic>)).toList();
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openCompare() {
    if (_items.length < 2) return;
    final selected = _items.take(3).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              const DataColumn(label: Text('Attribute')),
              ...selected.map((p) => DataColumn(label: Text(p.propertyCode))),
            ],
            rows: [
              DataRow(cells: [const DataCell(Text('Price')), ...selected.map((p) => DataCell(Text(formatINR(p.askingPrice))))]),
              DataRow(cells: [const DataCell(Text('City')), ...selected.map((p) => DataCell(Text(p.city)))]),
              DataRow(cells: [const DataCell(Text('Facing')), ...selected.map((p) => DataCell(Text(p.facingDirection ?? '-')))]),
              DataRow(cells: [const DataCell(Text('Negotiable')), ...selected.map((p) => DataCell(Text(p.isNegotiable ? 'Yes' : 'No')))]),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        if (_items.length >= 2)
          Padding(
            padding: const EdgeInsets.all(12),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.gold, foregroundColor: AppTheme.navy),
              onPressed: _openCompare,
              icon: const Icon(Icons.compare_arrows),
              label: const Text('Compare Shortlisted Properties'),
            ),
          ),
        Expanded(
          child: _items.isEmpty
              ? const Center(child: Text('Your wishlist is empty.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _items.length,
                  itemBuilder: (_, idx) {
                    final p = _items[idx];
                    return Card(
                      child: ListTile(
                        title: Text(p.title),
                        subtitle: Text('${p.city} • ${formatINR(p.askingPrice)}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () async {
                            await widget.api.delete('/properties/wishlist/${p.id}');
                            _load();
                          },
                        ),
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

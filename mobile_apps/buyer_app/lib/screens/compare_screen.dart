import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/property.dart';
import 'property_detail_screen.dart';

class CompareScreen extends StatefulWidget {
  final BuyerApiClient api;
  final List<PublicProperty> initialProperties;

  const CompareScreen({
    super.key,
    required this.api,
    required this.initialProperties,
  });

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  late List<PublicProperty> _items;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _items = widget.initialProperties.take(4).toList();
    _fetchLatest();
  }

  Future<void> _fetchLatest() async {
    if (_items.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final ids = _items.map((p) => p.id).join(',');
      final data = await widget.api.get('/properties/compare', query: {'ids': ids}) as List<dynamic>;
      if (!mounted) return;
      if (data.isNotEmpty) {
        setState(() {
          _items = data.map((e) => PublicProperty.fromJson(e as Map<String, dynamic>)).take(4).toList();
        });
      }
    } catch (e) {
      if (mounted && _items.isEmpty) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final minPrice = _items.isEmpty
        ? null
        : _items.map((e) => e.askingPrice).reduce((a, b) => a < b ? a : b);
    final maxArea = _items.isEmpty
        ? null
        : _items
            .map((e) => e.builtUpAreaSqft ?? e.plotSizeSqft ?? 0)
            .reduce((a, b) => a > b ? a : b);

    final specRows = <({String label, String Function(PublicProperty) value})>[
      (label: 'Asking Price', value: (p) => formatINR(p.askingPrice)),
      (label: 'Est. Rate', value: (p) => pricePerSqftText(p) ?? '-'),
      (label: 'Category', value: (p) => categoryLabel(p.category)),
      (label: 'Locality', value: (p) => '${p.locality}, ${p.city}'),
      (label: 'PIN Code', value: (p) => p.pinCode.isNotEmpty ? p.pinCode : '-'),
      (
        label: 'Plot Area',
        value: (p) => p.plotSizeSqft != null ? '${p.plotSizeSqft!.toStringAsFixed(0)} sq.ft' : '-',
      ),
      (
        label: 'Built-up Area',
        value: (p) => p.builtUpAreaSqft != null ? '${p.builtUpAreaSqft!.toStringAsFixed(0)} sq.ft' : '-',
      ),
      (label: 'Dimensions', value: (p) => p.dimensions ?? '-'),
      (label: 'Facing', value: (p) => p.facingDirection ?? '-'),
      (
        label: 'Road Width',
        value: (p) => p.roadWidthFt != null ? '${p.roadWidthFt!.toStringAsFixed(0)} ft' : '-',
      ),
      (
        label: 'Readiness',
        value: (p) => p.constructionStatus == 'ready_to_move' ? 'Ready to Move' : 'Under Construction',
      ),
      (label: 'Pricing Type', value: (p) => p.isNegotiable ? 'Negotiable' : 'Fixed Price'),
      (
        label: 'Amenities',
        value: (p) => p.amenities.isEmpty ? 'None listed' : p.amenities.take(3).join(', '),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('Compare (${_items.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchLatest,
          ),
        ],
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? Center(child: Text(_error!, style: const TextStyle(color: AppTheme.crimson)))
              : _items.length < 2
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Select at least 2 shortlisted properties to compare specs side by side.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: AppTheme.heroGradient,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.compare_arrows_rounded, color: AppTheme.goldBright, size: 28),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Side-by-Side Bhumi Comparison',
                                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                                      ),
                                      Text(
                                        'Evaluating ${_items.length} shortlisted properties on price, dimensions, and location.',
                                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: 130 + (_items.length * 165.0),
                              child: Column(
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(
                                        width: 122,
                                        child: Padding(
                                          padding: EdgeInsets.only(top: 12),
                                          child: Text(
                                            'Properties',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.navy,
                                            ),
                                          ),
                                        ),
                                      ),
                                      ..._items.map((p) {
                                        final isBestPrice = minPrice != null && p.askingPrice == minPrice;
                                        final area = p.builtUpAreaSqft ?? p.plotSizeSqft ?? 0;
                                        final isLargest = maxArea != null && maxArea > 0 && area == maxArea;
                                        final img = p.imageUrls.isNotEmpty ? p.imageUrls.first : null;
                                        return Container(
                                          width: 158,
                                          margin: const EdgeInsets.only(left: 7),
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
                                                  SizedBox(
                                                    height: 88,
                                                    width: double.infinity,
                                                    child: img != null
                                                        ? Image.network(
                                                            img,
                                                            fit: BoxFit.cover,
                                                            errorBuilder: (_, _, _) => const ColoredBox(
                                                              color: AppTheme.navy,
                                                              child: Icon(Icons.apartment, color: AppTheme.goldBright),
                                                            ),
                                                          )
                                                        : const ColoredBox(
                                                            color: AppTheme.navy,
                                                            child: Icon(Icons.apartment, color: AppTheme.goldBright),
                                                          ),
                                                  ),
                                                  Padding(
                                                    padding: const EdgeInsets.all(10),
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        if (isBestPrice)
                                                          const BhumiStatusPill(
                                                            label: 'Best Price',
                                                            color: AppTheme.emerald,
                                                            background: AppTheme.emeraldSoft,
                                                          )
                                                        else if (isLargest)
                                                          const BhumiStatusPill(
                                                            label: 'Largest',
                                                            color: AppTheme.navy,
                                                            background: AppTheme.goldSoft,
                                                          ),
                                                        if (isBestPrice || isLargest) const SizedBox(height: 5),
                                                        Text(
                                                          p.propertyCode,
                                                          style: const TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight: FontWeight.w800,
                                                            color: AppTheme.navy,
                                                          ),
                                                        ),
                                                        const SizedBox(height: 2),
                                                        Text(
                                                          p.title,
                                                          maxLines: 2,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                                        ),
                                                        const SizedBox(height: 4),
                                                        Text(
                                                          formatINR(p.askingPrice),
                                                          style: const TextStyle(
                                                            fontSize: 14,
                                                            fontWeight: FontWeight.w900,
                                                            color: AppTheme.navy,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      children: List.generate(specRows.length, (rowIdx) {
                                        final row = specRows[rowIdx];
                                        final bg = rowIdx.isEven ? Colors.white : AppTheme.lightGrey;
                                        return Container(
                                          color: bg,
                                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              SizedBox(
                                                width: 112,
                                                child: Text(
                                                  row.label,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppTheme.mutedText,
                                                  ),
                                                ),
                                              ),
                                              ..._items.map((p) {
                                                final highlight =
                                                    (row.label == 'Asking Price' && minPrice == p.askingPrice);
                                                return Container(
                                                  width: 158,
                                                  padding: const EdgeInsets.only(left: 10),
                                                  child: Text(
                                                    row.value(p),
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                                                      color: highlight ? AppTheme.emerald : AppTheme.slateText,
                                                    ),
                                                  ),
                                                );
                                              }),
                                            ],
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
    );
  }
}

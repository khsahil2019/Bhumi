import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/property.dart';

class BhumiPropertyCard extends StatelessWidget {
  final PublicProperty property;
  final VoidCallback onTap;
  final bool? isSaved;
  final VoidCallback? onToggleSave;
  final bool compact;
  final bool selectedForCompare;
  final ValueChanged<bool?>? onSelectCompare;

  const BhumiPropertyCard({
    super.key,
    required this.property,
    required this.onTap,
    this.isSaved,
    this.onToggleSave,
    this.compact = false,
    this.selectedForCompare = false,
    this.onSelectCompare,
  });

  @override
  Widget build(BuildContext context) {
    final img = property.imageUrls.isNotEmpty ? property.imageUrls.first : null;
    final areaValue = property.builtUpAreaSqft ?? property.plotSizeSqft;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                SizedBox(
                  height: compact ? 136 : 184,
                  width: double.infinity,
                  child: img != null
                      ? Image.network(
                          img,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _PlaceholderBanner(category: property.category),
                        )
                      : _PlaceholderBanner(category: property.category),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.25),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.55),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Row(
                    children: [
                      if (property.isFeatured)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            gradient: AppTheme.goldGradient,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'FEATURED',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.navyDeep,
                              letterSpacing: 0.5,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            categoryLabel(property.category),
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white),
                          ),
                        ),
                      const Spacer(),
                      if (onSelectCompare != null)
                        GestureDetector(
                          onTap: () => onSelectCompare!(!selectedForCompare),
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: selectedForCompare ? AppTheme.goldBright : Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  selectedForCompare ? Icons.check_circle : Icons.compare_arrows,
                                  size: 14,
                                  color: selectedForCompare ? AppTheme.navyDeep : Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  selectedForCompare ? 'Added' : 'Compare',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: selectedForCompare ? AppTheme.navyDeep : Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (onToggleSave != null)
                        GestureDetector(
                          onTap: onToggleSave,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isSaved == true ? Icons.favorite : Icons.favorite_border,
                              size: 18,
                              color: isSaved == true ? AppTheme.goldBright : Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 12,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatINR(property.askingPrice),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          property.isNegotiable ? 'Negotiable' : 'Fixed Price',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.navy,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.all(compact ? 11 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    property.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 14.5 : 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.slateText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: AppTheme.mutedText),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${property.locality}, ${property.city}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: AppTheme.mutedText),
                        ),
                      ),
                      Text(
                        property.propertyCode,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.navy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (areaValue != null)
                        _SpecChip(icon: Icons.square_foot, label: '${areaValue.toStringAsFixed(0)} sq.ft'),
                      if (property.facingDirection != null && property.facingDirection!.isNotEmpty)
                        _SpecChip(icon: Icons.explore_outlined, label: '${property.facingDirection} Facing'),
                      _SpecChip(
                        icon: Icons.verified_outlined,
                        label: property.constructionStatus == 'ready_to_move' ? 'Ready to Move' : 'Under Const.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpecChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SpecChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.lightGrey,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppTheme.navy),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.slateText)),
        ],
      ),
    );
  }
}

class _PlaceholderBanner extends StatelessWidget {
  final String category;
  const _PlaceholderBanner({required this.category});

  @override
  Widget build(BuildContext context) {
    final icon = switch (category) {
      'residential_plot' => Icons.landscape_rounded,
      'flat_apartment' => Icons.apartment_rounded,
      'independent_house' => Icons.home_work_rounded,
      _ => Icons.business_rounded,
    };
    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
      alignment: Alignment.center,
      child: Icon(icon, size: 46, color: AppTheme.goldBright),
    );
  }
}

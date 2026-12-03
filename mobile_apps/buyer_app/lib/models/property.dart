class PublicProperty {
  final String id;
  final String propertyCode;
  final String title;
  final String description;
  final String category;
  final String status;
  final String availabilityStatus;
  final String state;
  final String city;
  final String locality;
  final String? areaName;
  final String pinCode;
  final String approximateLocation;
  final double? plotSizeSqft;
  final double? builtUpAreaSqft;
  final String? dimensions;
  final String? facingDirection;
  final double? roadWidthFt;
  final String constructionStatus;
  final List<String> amenities;
  final List<String> nearbyFacilities;
  final double askingPrice;
  final bool isNegotiable;
  final bool isFeatured;
  final List<String> imageUrls;

  PublicProperty({
    required this.id,
    required this.propertyCode,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    required this.availabilityStatus,
    required this.state,
    required this.city,
    required this.locality,
    this.areaName,
    required this.pinCode,
    required this.approximateLocation,
    this.plotSizeSqft,
    this.builtUpAreaSqft,
    this.dimensions,
    this.facingDirection,
    this.roadWidthFt,
    required this.constructionStatus,
    required this.amenities,
    required this.nearbyFacilities,
    required this.askingPrice,
    required this.isNegotiable,
    required this.isFeatured,
    required this.imageUrls,
  });

  factory PublicProperty.fromJson(Map<String, dynamic> json) {
    final imgs = (json['images'] as List<dynamic>? ?? [])
        .map((e) => (e as Map<String, dynamic>)['image_url']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();

    return PublicProperty(
      id: json['id'].toString(),
      propertyCode: json['property_code']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      availabilityStatus: json['availability_status']?.toString() ?? 'available',
      state: json['state']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      locality: json['locality']?.toString() ?? '',
      areaName: json['area_name']?.toString(),
      pinCode: json['pin_code']?.toString() ?? '',
      approximateLocation: json['approximate_location']?.toString() ?? '',
      plotSizeSqft: double.tryParse(json['plot_size_sqft']?.toString() ?? ''),
      builtUpAreaSqft: double.tryParse(json['built_up_area_sqft']?.toString() ?? ''),
      dimensions: json['dimensions']?.toString(),
      facingDirection: json['facing_direction']?.toString(),
      roadWidthFt: double.tryParse(json['road_width_ft']?.toString() ?? ''),
      constructionStatus: json['construction_status']?.toString() ?? 'ready_to_move',
      amenities: (json['amenities'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      nearbyFacilities: (json['nearby_facilities'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      askingPrice: double.tryParse(json['asking_price']?.toString() ?? '0') ?? 0,
      isNegotiable: json['is_negotiable'] == true,
      isFeatured: json['is_featured'] == true,
      imageUrls: imgs,
    );
  }
}

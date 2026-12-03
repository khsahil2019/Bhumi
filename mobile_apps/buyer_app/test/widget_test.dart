import 'package:flutter_test/flutter_test.dart';
import 'package:buyer_app/main.dart';
import 'package:buyer_app/models/property.dart';

void main() {
  testWidgets('Buyer app renders sign-in screen', (WidgetTester tester) async {
    await tester.pumpWidget(const PropertyNetworkBuyerApp());
    expect(find.text('PROPERTY NETWORK'), findsOneWidget);
    expect(find.text('Buyer Sign In'), findsOneWidget);
  });

  test('PublicProperty parses privacy-filtered fields cleanly', () {
    final prop = PublicProperty.fromJson({
      'id': 'p-1',
      'property_code': 'PN-PROP-1001',
      'title': 'Corner Plot',
      'description': 'Approved layout',
      'category': 'residential_plot',
      'status': 'active',
      'availability_status': 'available',
      'state': 'Karnataka',
      'city': 'Bengaluru',
      'locality': 'Whitefield',
      'pin_code': '560066',
      'approximate_location': 'Near Hope Farm',
      'construction_status': 'ready_to_move',
      'asking_price': 10000000,
      'is_negotiable': true,
      'is_featured': true,
    });
    expect(prop.propertyCode, 'PN-PROP-1001');
    expect(prop.askingPrice, 10000000);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:broker_app/main.dart';
import 'package:broker_app/core/theme.dart';

void main() {
  testWidgets('Broker app renders authorized broker login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const PropertyNetworkBrokerApp());
    expect(find.text('PROPERTY NETWORK'), findsOneWidget);
    expect(find.text('Authorized Broker Partner Portal'), findsOneWidget);
  });

  test('formatINR formats Lakhs and Crores accurately', () {
    expect(formatINR(9500000), '₹95.00 L');
    expect(formatINR(10000000), '₹1.00 Cr');
  });
}

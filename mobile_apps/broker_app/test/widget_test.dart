import 'package:flutter_test/flutter_test.dart';
import 'package:broker_app/core/api_client.dart';
import 'package:broker_app/main.dart';
import 'package:broker_app/core/theme.dart';

void main() {
  test('BrokerApiClient defaults to live production API URL', () {
    expect(BrokerApiClient.defaultBaseUrl, 'https://nisfddugu.in/api/v1');
  });

  testWidgets('Bhumi Partner app renders broker login screen when splash skipped',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PropertyNetworkBrokerApp(showSplash: false));
    expect(find.text('BHUMI PARTNER'), findsOneWidget);
    expect(find.text('Broker Sign In'), findsOneWidget);
  });

  test('formatINR formats Lakhs and Crores accurately', () {
    expect(formatINR(9500000), '₹95.00 L');
    expect(formatINR(10000000), '₹1.00 Cr');
  });
}

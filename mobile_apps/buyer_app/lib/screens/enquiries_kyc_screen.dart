import 'package:flutter/material.dart';
import '../core/api_client.dart';
import 'enquiries_screen.dart';
import 'profile_screen.dart';

class EnquiriesAndKycScreen extends StatelessWidget {
  final BuyerApiClient api;
  final bool showKycMode;
  final VoidCallback onLogout;

  const EnquiriesAndKycScreen({
    super.key,
    required this.api,
    this.showKycMode = false,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    if (showKycMode) {
      return BuyerProfileScreen(api: api, onLogout: onLogout);
    }
    return BuyerEnquiriesScreen(api: api);
  }
}

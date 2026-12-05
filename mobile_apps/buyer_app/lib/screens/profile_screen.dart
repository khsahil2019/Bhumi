import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import 'otp_verify_screen.dart';

class BuyerProfileScreen extends StatefulWidget {
  final BuyerApiClient api;
  final VoidCallback onLogout;

  const BuyerProfileScreen({
    super.key,
    required this.api,
    required this.onLogout,
  });

  @override
  State<BuyerProfileScreen> createState() => _BuyerProfileScreenState();
}

class _BuyerProfileScreenState extends State<BuyerProfileScreen> {
  Map<String, dynamic>? _profile;
  List<dynamic> _kycDocs = [];
  List<dynamic> _bookings = [];
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;
  int _section = 0; // 0: KYC Vault, 1: Bookings, 2: Support

  bool _consentAccepted = false;
  String _docType = 'pan_card';
  final _docNumCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _docNumCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        widget.api.get('/auth/me'),
        widget.api.get('/kyc/my'),
        widget.api.get('/bookings'),
        widget.api.get('/support/my'),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = res[0] as Map<String, dynamic>;
        _kycDocs = res[1] as List<dynamic>;
        _bookings = res[2] as List<dynamic>;
        _tickets = res[3] as List<dynamic>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editProfile() async {
    final nameCtrl = TextEditingController(text: _profile?['full_name']?.toString() ?? '');
    final cityCtrl = TextEditingController(text: _profile?['city']?.toString() ?? '');
    final stateCtrl = TextEditingController(text: _profile?['state']?.toString() ?? '');
    final pinCtrl = TextEditingController(text: _profile?['pin_code']?.toString() ?? '');
    final addressCtrl = TextEditingController(text: _profile?['address_line']?.toString() ?? '');

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Edit Bhumi Profile',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.navy),
              ),
              const SizedBox(height: 14),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
              const SizedBox(height: 10),
              TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Address Line')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State'))),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'PIN Code'),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.patch('/auth/profile', {
        if (nameCtrl.text.trim().isNotEmpty) 'fullName': nameCtrl.text.trim(),
        if (addressCtrl.text.trim().isNotEmpty) 'addressLine': addressCtrl.text.trim(),
        if (cityCtrl.text.trim().isNotEmpty) 'city': cityCtrl.text.trim(),
        if (stateCtrl.text.trim().isNotEmpty) 'state': stateCtrl.text.trim(),
        if (pinCtrl.text.trim().isNotEmpty) 'pinCode': pinCtrl.text.trim(),
      });
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated successfully')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _changePassword() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Update Account Password',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.navy),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: currentCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Current Password'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New Password (min 8 chars)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm New Password'),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                if (newCtrl.text.length < 8 || newCtrl.text != confirmCtrl.text) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Ensure new passwords match and are at least 8 characters.')),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Update Password'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.post('/auth/change-password', {
        'currentPassword': currentCtrl.text,
        'newPassword': newCtrl.text,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed successfully')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _verifyPhoneOtp() async {
    final phone = _profile?['phone']?.toString() ?? '';
    if (phone.isEmpty) return;
    try {
      final res = await widget.api.post('/auth/otp/send', {
        'target': phone,
        'channel': 'sms',
        'purpose': 'register',
      }) as Map<String, dynamic>;
      if (!mounted) return;
      final verified = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => OtpVerifyScreen(
            api: widget.api,
            mode: OtpFlowMode.phoneVerify,
            target: phone,
            initialDevOtp: res['devOtp']?.toString(),
          ),
        ),
      );
      if (verified == true) _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _submitKyc() async {
    if (!_consentAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please accept encrypted document consent first.')),
      );
      return;
    }
    if (_docNumCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid document number.')),
      );
      return;
    }
    try {
      await widget.api.post('/kyc/submit', {
        'documentType': _docType,
        'documentNumber': _docNumCtrl.text.trim(),
        'consentAccepted': true,
        'purpose': 'Buyer transaction verification per Bhumi & Property Network policy',
        'simulatedContent': 'KYC:$_docType:${_docNumCtrl.text.trim()}',
      });
      _docNumCtrl.clear();
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('KYC encrypted & submitted for compliance review')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _createSupportTicket() async {
    final subjCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Raise Support Ticket',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.navy),
            ),
            const SizedBox(height: 14),
            TextField(controller: subjCtrl, decoration: const InputDecoration(labelText: 'Subject')),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Describe your question or issue'),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                if (subjCtrl.text.trim().isEmpty || descCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Submit Ticket'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.post('/support', {
        'subject': subjCtrl.text.trim(),
        'description': descCtrl.text.trim(),
      });
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: AppTheme.crimson)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final user = _profile ?? widget.api.currentUser ?? {};
    final fullName = user['full_name']?.toString() ?? user['fullName']?.toString() ?? 'Buyer';
    final initials = fullName
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final isPhoneVerified = user['is_phone_verified'] == true;
    final kycStatus = (user['buyer_kyc_status'] ?? 'not_submitted').toString();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppTheme.heroGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: AppTheme.goldGradient,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Text(
                        initials.isEmpty ? 'B' : initials,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.navyDeep),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fullName,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${user['buyer_code'] ?? 'BHUMI BUYER'} • ${user['city'] ?? 'India'}',
                            style: const TextStyle(color: AppTheme.goldBright, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${user['email'] ?? ''} • ${user['phone'] ?? ''}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: _editProfile,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit Profile', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: _changePassword,
                        icon: const Icon(Icons.lock_outline, size: 16),
                        label: const Text('Password', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    if (!isPhoneVerified) ...[
                      const SizedBox(width: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.goldBright,
                          foregroundColor: AppTheme.navyDeep,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        onPressed: _verifyPhoneOtp,
                        child: const Text('Verify OTP', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _StatBox(label: 'KYC Status', value: kycStatus.replaceAll('_', ' ').toUpperCase()),
              const SizedBox(width: 8),
              _StatBox(label: 'Bookings', value: '${_bookings.length}'),
              const SizedBox(width: 8),
              _StatBox(label: 'Tickets', value: '${_tickets.length}'),
            ],
          ),
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, icon: Icon(Icons.shield_outlined, size: 17), label: Text('KYC Vault')),
              ButtonSegment(value: 1, icon: Icon(Icons.receipt_long_outlined, size: 17), label: Text('Bookings')),
              ButtonSegment(value: 2, icon: Icon(Icons.help_outline, size: 17), label: Text('Support')),
            ],
            selected: {_section},
            onSelectionChanged: (s) => setState(() => _section = s.first),
          ),
          const SizedBox(height: 16),
          if (_section == 0) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Encrypted KYC Compliance Vault',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.navy),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Documents are encrypted and kept hidden from ordinary brokers unless authorized.',
                      style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _docType,
                      decoration: const InputDecoration(labelText: 'Document Type'),
                      items: const [
                        DropdownMenuItem(value: 'pan_card', child: Text('PAN Card')),
                        DropdownMenuItem(value: 'identity_proof', child: Text('Identity Proof (Aadhaar / Passport)')),
                        DropdownMenuItem(value: 'address_proof', child: Text('Address Proof')),
                        DropdownMenuItem(value: 'financial_eligibility', child: Text('Financial Eligibility')),
                      ],
                      onChanged: (v) => setState(() => _docType = v ?? 'pan_card'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _docNumCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Document Number',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                    const SizedBox(height: 6),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _consentAccepted,
                      onChanged: (v) => setState(() => _consentAccepted = v ?? false),
                      title: const Text(
                        'I consent to encrypted KYC storage strictly for verified property transactions.',
                        style: TextStyle(fontSize: 12, color: AppTheme.slateText),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _submitKyc,
                      icon: const Icon(Icons.lock_outline, size: 18),
                      label: const Text('Submit Encrypted KYC'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ..._kycDocs.map(
              (k) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppTheme.lightGrey,
                    child: Icon(Icons.verified_user_outlined, color: AppTheme.navy),
                  ),
                  title: Text(k['document_type'].toString().replaceAll('_', ' ').toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  subtitle: Text('Masked ID: ${k['document_number_masked'] ?? '****'}'),
                  trailing: BhumiStatusPill(
                    label: k['verification_status'].toString().toUpperCase(),
                    color: k['verification_status'] == 'verified' ? AppTheme.emerald : AppTheme.amber,
                  ),
                ),
              ),
            ),
          ] else if (_section == 1) ...[
            if (_bookings.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(Icons.home_work_outlined, size: 42, color: AppTheme.mutedText),
                      SizedBox(height: 10),
                      Text('No property bookings recorded yet.', style: TextStyle(color: AppTheme.mutedText)),
                    ],
                  ),
                ),
              )
            else
              ..._bookings.map(
                (b) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text('${b['booking_code']} • ${b['property_title']}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Agreed: ${formatINR(b['agreed_sale_price'])}'),
                    trailing: BhumiStatusPill(label: b['status'].toString().toUpperCase()),
                  ),
                ),
              ),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Support Tickets',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.navy)),
                FilledButton.icon(
                  onPressed: _createSupportTicket,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New Ticket'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_tickets.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('No support tickets raised yet.', style: TextStyle(color: AppTheme.mutedText)),
                  ),
                ),
              )
            else
              ..._tickets.map(
                (t) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text('${t['ticket_code']} • ${t['subject']}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(t['description']?.toString() ?? ''),
                    trailing: BhumiStatusPill(label: t['status'].toString().toUpperCase()),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.crimson,
              side: BorderSide(color: AppTheme.crimson.withValues(alpha: 0.4)),
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out of Bhumi'),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;

  const _StatBox({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.navy),
            ),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.mutedText)),
          ],
        ),
      ),
    );
  }
}

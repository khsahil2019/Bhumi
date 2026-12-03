import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class BuyerAuthScreen extends StatefulWidget {
  final BuyerApiClient api;
  final VoidCallback onAuthenticated;

  const BuyerAuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  @override
  State<BuyerAuthScreen> createState() => _BuyerAuthScreenState();
}

class _BuyerAuthScreenState extends State<BuyerAuthScreen> {
  bool _isRegister = false;
  bool _loading = false;
  String? _error;
  String? _otpHint;

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController(text: '+919876543210');
  final _emailCtrl = TextEditingController(text: 'vikram.patel@example.com');
  final _pwCtrl = TextEditingController(text: 'Buyer@1234');
  final _otpCtrl = TextEditingController();

  Future<void> _sendOtp() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.post('/auth/otp/send', {
        'target': _phoneCtrl.text.trim(),
        'channel': 'sms',
        'purpose': 'register',
      }) as Map<String, dynamic>;
      setState(() {
        _otpHint = res['devOtp'] != null ? 'OTP sent (Demo: ${res['devOtp']})' : 'OTP sent to mobile';
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_isRegister) {
        final data = await widget.api.post('/auth/register/buyer', {
          'fullName': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'email': _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
          'password': _pwCtrl.text,
          if (_otpCtrl.text.trim().isNotEmpty) 'otpCode': _otpCtrl.text.trim(),
        }) as Map<String, dynamic>;
        widget.api.accessToken = data['accessToken']?.toString();
        widget.api.currentUser = data['user'] as Map<String, dynamic>;
      } else {
        final data = await widget.api.post('/auth/login', {
          'identifier': _emailCtrl.text.trim().isNotEmpty
              ? _emailCtrl.text.trim()
              : _phoneCtrl.text.trim(),
          'password': _pwCtrl.text,
          'portal': 'buyer',
        }) as Map<String, dynamic>;
        widget.api.accessToken = data['accessToken']?.toString();
        widget.api.currentUser = data['user'] as Map<String, dynamic>;
      }
      widget.onAuthenticated();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'PROPERTY NETWORK',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isRegister ? 'Create Buyer Account' : 'Buyer Sign In',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 20),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(_error!, style: const TextStyle(color: Colors.red)),
                      ),
                    if (_isRegister) ...[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(labelText: 'Full Name'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _phoneCtrl,
                              decoration: const InputDecoration(labelText: 'Mobile Number'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: _loading ? null : _sendOtp,
                            child: const Text('Send OTP'),
                          ),
                        ],
                      ),
                      if (_otpHint != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(_otpHint!, style: const TextStyle(color: Colors.green, fontSize: 12)),
                        ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _otpCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '6-Digit OTP'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailCtrl,
                      decoration: InputDecoration(
                        labelText: _isRegister ? 'Email (Optional)' : 'Email or Mobile',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pwCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password'),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(_isRegister ? 'Register & Continue' : 'Sign In'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _isRegister = !_isRegister;
                        _error = null;
                      }),
                      child: Text(
                        _isRegister
                            ? 'Already have an account? Sign In'
                            : 'New Buyer? Register with Mobile OTP',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

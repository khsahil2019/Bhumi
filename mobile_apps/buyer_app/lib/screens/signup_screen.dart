import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import 'otp_verify_screen.dart';

class SignupScreen extends StatefulWidget {
  final BuyerApiClient api;
  final VoidCallback onAuthenticated;

  const SignupScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController(text: '+91');
  final _emailCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();

  bool _loading = false;
  bool _obscurePw = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pwCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  double _pwStrength() {
    final p = _pwCtrl.text;
    if (p.isEmpty) return 0;
    double score = 0.25;
    if (p.length >= 8) score += 0.25;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[0-9]').hasMatch(p)) score += 0.25;
    if (RegExp(r'[!@#\$%^&*(),.?":{}|<>]').hasMatch(p)) score += 0.25;
    return score;
  }

  Future<void> _sendOtpAndProceed() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final city = _cityCtrl.text.trim();
    final state = _stateCtrl.text.trim();
    final pw = _pwCtrl.text;

    if (name.length < 2) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }
    if (phone.length < 10) {
      setState(() => _error = 'Please enter a valid mobile number with country code (e.g. +9198...).');
      return;
    }
    if (email.isNotEmpty && !email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }
    if (pw.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters long.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.api.post('/auth/otp/send', {
        'target': phone,
        'channel': 'sms',
        'purpose': 'register',
      }) as Map<String, dynamic>;

      if (!mounted) return;
      final payload = <String, dynamic>{
        'fullName': name,
        'phone': phone,
        if (email.isNotEmpty) 'email': email,
        if (city.isNotEmpty) 'city': city,
        if (state.isNotEmpty) 'state': state,
        'password': pw,
      };

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OtpVerifyScreen(
            api: widget.api,
            mode: OtpFlowMode.register,
            target: phone,
            initialDevOtp: res['devOtp']?.toString(),
            registerPayload: payload,
            onSuccess: widget.onAuthenticated,
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strength = _pwStrength();
    final strengthColor = strength >= 0.75
        ? AppTheme.emerald
        : strength >= 0.5
            ? AppTheme.amber
            : AppTheme.crimson;
    final strengthLabel = strength == 0
        ? ''
        : strength >= 0.75
            ? 'Strong password'
            : strength >= 0.5
                ? 'Good password'
                : 'Weak password';

    return Scaffold(
      backgroundColor: AppTheme.lightGrey,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
              decoration: const BoxDecoration(
                gradient: AppTheme.heroGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: 0.12),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                        ),
                        const Spacer(),
                        const BhumiLogoMark(size: 38),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.gold.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'STEP 1 OF 2 • ACCOUNT DETAILS',
                        style: TextStyle(
                          color: AppTheme.goldBright,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Join Bhumi',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Create a verified buyer profile to shortlist homes, book site visits, and protect your privacy.',
                      style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverToBoxAdapter(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: AppTheme.crimson.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.crimson.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline, color: AppTheme.crimson, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(_error!, style: const TextStyle(color: AppTheme.crimson, fontSize: 13)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      TextField(
                        controller: _nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Mobile Number (with +91)',
                          prefixIcon: Icon(Icons.phone_android),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Address (Optional)',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _cityCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'City',
                                prefixIcon: Icon(Icons.location_city_outlined),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _stateCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'State',
                                prefixIcon: Icon(Icons.map_outlined),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _pwCtrl,
                        obscureText: _obscurePw,
                        decoration: InputDecoration(
                          labelText: 'Create Password (min 8 chars)',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePw ? Icons.visibility : Icons.visibility_off),
                            onPressed: () => setState(() => _obscurePw = !_obscurePw),
                          ),
                        ),
                      ),
                      if (strength > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: strength,
                                  minHeight: 5,
                                  backgroundColor: AppTheme.border,
                                  valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              strengthLabel,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: strengthColor),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),
                      ElevatedButton.icon(
                        onPressed: _loading ? null : _sendOtpAndProceed,
                        icon: _loading
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                              )
                            : const Icon(Icons.sms_outlined, size: 19),
                        label: Text(_loading ? 'Sending OTP...' : 'Continue & Verify OTP'),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('Already registered?', style: TextStyle(color: AppTheme.mutedText)),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Sign In', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

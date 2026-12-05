import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';
import 'forgot_password_screen.dart';
import 'signup_screen.dart';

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
  final _identifierCtrl = TextEditingController(text: 'vikram.patel@example.com');
  final _pwCtrl = TextEditingController(text: 'Buyer@1234');
  bool _loading = false;
  bool _obscurePw = true;
  String? _error;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final id = _identifierCtrl.text.trim();
    if (id.isEmpty || _pwCtrl.text.isEmpty) {
      setState(() => _error = 'Please enter both email/mobile and password.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await widget.api.post('/auth/login', {
        'identifier': id,
        'password': _pwCtrl.text,
        'portal': 'buyer',
      }) as Map<String, dynamic>;
      widget.api.accessToken = data['accessToken']?.toString();
      widget.api.refreshToken = data['refreshToken']?.toString();
      widget.api.currentUser = data['user'] as Map<String, dynamic>;
      widget.onAuthenticated();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.lightGrey,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 34),
              decoration: const BoxDecoration(
                gradient: AppTheme.heroGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const BhumiLogoMark(size: 52),
                        const SizedBox(width: 14),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'BHUMI',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 3,
                              ),
                            ),
                            Text(
                              'By Property Network',
                              style: TextStyle(color: AppTheme.goldBright, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Find Your Space,\nVerified & Private.',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.18,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Explore approved plots, luxury homes, and commercial investments across India.',
                      style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Buyer Sign In',
                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.navy),
                              ),
                              InkWell(
                                onTap: () {
                                  _identifierCtrl.text = 'vikram.patel@example.com';
                                  _pwCtrl.text = 'Buyer@1234';
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: const BhumiStatusPill(
                                  label: 'Demo Account',
                                  color: AppTheme.navy,
                                  background: AppTheme.goldSoft,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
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
                            controller: _identifierCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email or Mobile Number',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _pwCtrl,
                            obscureText: _obscurePw,
                            onSubmitted: (_) => _signIn(),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(_obscurePw ? Icons.visibility : Icons.visibility_off),
                                onPressed: () => setState(() => _obscurePw = !_obscurePw),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ForgotPasswordScreen(api: widget.api),
                                  ),
                                );
                              },
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ElevatedButton(
                            onPressed: _loading ? null : _signIn,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                                  )
                                : const Text('Sign In to Bhumi'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SignupScreen(
                            api: widget.api,
                            onAuthenticated: widget.onAuthenticated,
                          ),
                        ),
                      );
                    },
                    child: const Text('New to Bhumi? Create Account'),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.navy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.verified_user, color: AppTheme.gold, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Bhumi protects your identity and hides private owner contacts until verified deal stages.',
                            style: TextStyle(fontSize: 12, color: AppTheme.mutedText, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

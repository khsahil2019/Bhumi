import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class BrokerAuthScreen extends StatefulWidget {
  final BrokerApiClient api;
  final VoidCallback onAuthenticated;

  const BrokerAuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  @override
  State<BrokerAuthScreen> createState() => _BrokerAuthScreenState();
}

class _BrokerAuthScreenState extends State<BrokerAuthScreen> {
  final _idCtrl = TextEditingController(text: 'broker_c');
  final _pwCtrl = TextEditingController(text: 'Broker@1234');
  final _newPwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  final _resetTargetCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  bool _loading = false;
  bool _mustChangePw = false;
  bool _forgotMode = false;
  bool _otpSent = false;
  bool _obscurePw = true;
  String? _error;
  String? _info;
  String? _devOtp;

  @override
  void initState() {
    super.initState();
    _otpCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _pwCtrl.dispose();
    _newPwCtrl.dispose();
    _confirmPwCtrl.dispose();
    _resetTargetCtrl.dispose();
    _otpCtrl.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      final data = await widget.api.post('/auth/login', {
        'identifier': _idCtrl.text.trim(),
        'password': _pwCtrl.text,
        'portal': 'broker',
      }) as Map<String, dynamic>;
      widget.api.accessToken = data['accessToken']?.toString();
      widget.api.refreshToken = data['refreshToken']?.toString();
      widget.api.currentUser = data['user'] as Map<String, dynamic>;

      if (widget.api.currentUser?['mustChangePassword'] == true) {
        setState(() => _mustChangePw = true);
      } else {
        widget.onAuthenticated();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeTempPassword() async {
    if (_newPwCtrl.text.length < 8) {
      setState(() => _error = 'New password must be at least 8 characters.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.post('/auth/change-password', {
        'currentPassword': _pwCtrl.text,
        'newPassword': _newPwCtrl.text,
      });
      widget.api.currentUser?['mustChangePassword'] = false;
      widget.onAuthenticated();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendResetOtp() async {
    if (_resetTargetCtrl.text.trim().length < 5) {
      setState(() => _error = 'Enter your registered email or mobile number.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.post('/auth/forgot-password', {
        'target': _resetTargetCtrl.text.trim(),
      }) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _devOtp = res['devOtp']?.toString();
        _info = '6-digit verification code sent to ${_resetTargetCtrl.text.trim()}';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_otpCtrl.text.trim().length != 6) {
      setState(() => _error = 'Enter the complete 6-digit OTP.');
      return;
    }
    if (_newPwCtrl.text.length < 8 || _newPwCtrl.text != _confirmPwCtrl.text) {
      setState(() => _error = 'Ensure new passwords match and are at least 8 characters.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.post('/auth/reset-password', {
        'target': _resetTargetCtrl.text.trim(),
        'otpCode': _otpCtrl.text.trim(),
        'newPassword': _newPwCtrl.text,
      });
      if (!mounted) return;
      setState(() {
        _forgotMode = false;
        _otpSent = false;
        _devOtp = null;
        _otpCtrl.clear();
        _newPwCtrl.clear();
        _confirmPwCtrl.clear();
        _info = 'Password updated! Sign in with your new credentials.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _mustChangePw
        ? 'Activate your broker workspace with a personal password.'
        : _forgotMode
            ? 'Recover access securely using an admin-verified OTP code.'
            : 'Manage assigned estates, leads, visits, and transparent slabs.';

    return Scaffold(
      backgroundColor: BrokerTheme.lightGrey,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 34),
              decoration: const BoxDecoration(
                gradient: BrokerTheme.heroGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const BhumiPartnerLogoMark(size: 52),
                        const SizedBox(width: 14),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'BHUMI PARTNER',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 2.2,
                              ),
                            ),
                            Text(
                              'Authorized Broker Portal',
                              style: TextStyle(
                                color: BrokerTheme.goldBright,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      _mustChangePw
                          ? 'Mandatory Password\nActivation'
                          : _forgotMode
                              ? 'Reset Partner\nCredentials'
                              : 'Executive Partner\nWorkspace.',
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.18,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.45),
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
                          if (!_mustChangePw && !_forgotMode)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Broker Sign In',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: BrokerTheme.navy,
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    _idCtrl.text = 'broker_c';
                                    _pwCtrl.text = 'Broker@1234';
                                  },
                                  borderRadius: BorderRadius.circular(20),
                                  child: const BrokerStatusPill(
                                    label: 'Demo Broker',
                                    color: BrokerTheme.navy,
                                    background: BrokerTheme.goldSoft,
                                  ),
                                ),
                              ],
                            ),
                          if (!_mustChangePw && !_forgotMode) const SizedBox(height: 18),
                          if (_error != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: BrokerTheme.crimson.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: BrokerTheme.crimson.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline, color: BrokerTheme.crimson, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(_error!, style: const TextStyle(color: BrokerTheme.crimson, fontSize: 13)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_info != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: BrokerTheme.emeraldSoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: BrokerTheme.emerald.withValues(alpha: 0.35)),
                              ),
                              child: Text(_info!, style: const TextStyle(color: BrokerTheme.emerald, fontSize: 13, fontWeight: FontWeight.w600)),
                            ),
                          ],
                          if (_mustChangePw) ...[
                            const Text(
                              'You signed in with an admin-issued temporary password. Set a secure password (min 8 chars) to continue.',
                              style: TextStyle(fontSize: 13, color: BrokerTheme.slateText, height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _newPwCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'New Permanent Password',
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: BrokerTheme.goldBright,
                                foregroundColor: BrokerTheme.navyDeep,
                              ),
                              onPressed: _loading ? null : _changeTempPassword,
                              child: const Text('Update Password & Enter'),
                            ),
                          ] else if (_forgotMode) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _resetTargetCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Registered Email or Phone',
                                      prefixIcon: Icon(Icons.alternate_email),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: BrokerTheme.gold,
                                    foregroundColor: BrokerTheme.navyDeep,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                                  ),
                                  onPressed: _loading ? null : _sendResetOtp,
                                  child: Text(_otpSent ? 'Resend' : 'Send OTP'),
                                ),
                              ],
                            ),
                            if (_devOtp != null && _devOtp!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              InkWell(
                                onTap: () {
                                  _otpCtrl.text = _devOtp!;
                                  setState(() {});
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: BrokerTheme.goldSoft,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: BrokerTheme.gold.withValues(alpha: 0.6)),
                                  ),
                                  child: Text(
                                    'Demo OTP: $_devOtp — Tap to auto-fill',
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: BrokerTheme.navy, fontSize: 12.5),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            const Text('6-Digit Verification OTP',
                                style: TextStyle(fontWeight: FontWeight.w700, color: BrokerTheme.navy, fontSize: 13)),
                            const SizedBox(height: 10),
                            GestureDetector(
                              onTap: () => _otpFocus.requestFocus(),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: List.generate(6, (idx) {
                                      final code = _otpCtrl.text;
                                      final char = idx < code.length ? code[idx] : '';
                                      final filled = char.isNotEmpty;
                                      final active = idx == code.length && _otpFocus.hasFocus;
                                      return AnimatedContainer(
                                        duration: const Duration(milliseconds: 160),
                                        width: 44,
                                        height: 52,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: filled ? BrokerTheme.navy.withValues(alpha: 0.04) : BrokerTheme.lightGrey,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: active
                                                ? BrokerTheme.gold
                                                : filled
                                                    ? BrokerTheme.navy
                                                    : BrokerTheme.border,
                                            width: active || filled ? 1.8 : 1.1,
                                          ),
                                        ),
                                        child: Text(
                                          char,
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                            color: BrokerTheme.navy,
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                  Opacity(
                                    opacity: 0.0,
                                    child: TextField(
                                      controller: _otpCtrl,
                                      focusNode: _otpFocus,
                                      keyboardType: TextInputType.number,
                                      maxLength: 6,
                                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                      decoration: const InputDecoration(counterText: ''),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _newPwCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'New Password (min 8 chars)',
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _confirmPwCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Confirm Password',
                                prefixIcon: Icon(Icons.lock_reset),
                              ),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton(
                              onPressed: _loading ? null : _resetPassword,
                              child: const Text('Verify OTP & Update Password'),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => setState(() {
                                _forgotMode = false;
                                _error = null;
                              }),
                              child: const Text('Back to Partner Sign In'),
                            ),
                          ] else ...[
                            TextField(
                              controller: _idCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Broker Username or Email',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _pwCtrl,
                              obscureText: _obscurePw,
                              onSubmitted: (_) => _login(),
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
                                onPressed: () => setState(() {
                                  _forgotMode = true;
                                  _error = null;
                                  _info = null;
                                }),
                                child: const Text('Forgot Password?'),
                              ),
                            ),
                            const SizedBox(height: 6),
                            ElevatedButton(
                              onPressed: _loading ? null : _login,
                              child: _loading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                                    )
                                  : const Text('Sign In to Bhumi Partner'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: BrokerTheme.navy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: BrokerTheme.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.admin_panel_settings_outlined, color: BrokerTheme.gold, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Broker partner accounts, property assignments, and commission slabs are centrally authorized by Admin.',
                            style: TextStyle(fontSize: 12, color: BrokerTheme.mutedText, height: 1.35),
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

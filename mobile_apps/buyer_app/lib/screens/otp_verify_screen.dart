import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

enum OtpFlowMode { register, resetPassword, phoneVerify }

class OtpVerifyScreen extends StatefulWidget {
  final BuyerApiClient api;
  final OtpFlowMode mode;
  final String target;
  final String? initialDevOtp;
  final Map<String, dynamic>? registerPayload;
  final VoidCallback? onSuccess;

  const OtpVerifyScreen({
    super.key,
    required this.api,
    required this.mode,
    required this.target,
    this.initialDevOtp,
    this.registerPayload,
    this.onSuccess,
  });

  @override
  State<OtpVerifyScreen> createState() => _OtpVerifyScreenState();
}

class _OtpVerifyScreenState extends State<OtpVerifyScreen> {
  final _otpCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  bool _loading = false;
  bool _resending = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  String? _error;
  String? _devOtp;
  int _secondsLeft = 45;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    _devOtp = widget.initialDevOtp;
    _startTimer();
    _otpCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  void _startTimer() {
    _countdown?.cancel();
    setState(() => _secondsLeft = 45);
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _otpCtrl.dispose();
    _newPwCtrl.dispose();
    _confirmPwCtrl.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  Future<void> _resendOtp() async {
    if (_secondsLeft > 0 || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      Map<String, dynamic> res;
      if (widget.mode == OtpFlowMode.resetPassword) {
        res = await widget.api.post('/auth/forgot-password', {
          'target': widget.target,
        }) as Map<String, dynamic>;
      } else {
        res = await widget.api.post('/auth/otp/send', {
          'target': widget.target,
          'channel': widget.target.contains('@') ? 'email' : 'sms',
          'purpose': 'register',
        }) as Map<String, dynamic>;
      }
      if (!mounted) return;
      setState(() => _devOtp = res['devOtp']?.toString());
      _startTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Verification code re-sent to ${widget.target}')),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _verifyAndContinue() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = 'Please enter the complete 6-digit verification code.');
      return;
    }

    if (widget.mode == OtpFlowMode.resetPassword) {
      if (_newPwCtrl.text.length < 8) {
        setState(() => _error = 'New password must be at least 8 characters.');
        return;
      }
      if (_newPwCtrl.text != _confirmPwCtrl.text) {
        setState(() => _error = 'Passwords do not match.');
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (widget.mode == OtpFlowMode.register) {
        final payload = Map<String, dynamic>.from(widget.registerPayload ?? {});
        payload['otpCode'] = otp;
        final data = await widget.api.post('/auth/register/buyer', payload) as Map<String, dynamic>;
        widget.api.accessToken = data['accessToken']?.toString();
        widget.api.refreshToken = data['refreshToken']?.toString();
        widget.api.currentUser = data['user'] as Map<String, dynamic>;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Welcome to Bhumi! Your account is verified.')),
        );
        widget.onSuccess?.call();
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else if (widget.mode == OtpFlowMode.resetPassword) {
        await widget.api.post('/auth/reset-password', {
          'target': widget.target,
          'otpCode': otp,
          'newPassword': _newPwCtrl.text,
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password reset successful! Sign in with your new password.')),
        );
        widget.onSuccess?.call();
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        await widget.api.post('/auth/otp/verify', {
          'target': widget.target,
          'purpose': 'register',
          'otpCode': otp,
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mobile number verified successfully!')),
        );
        widget.onSuccess?.call();
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isReset = widget.mode == OtpFlowMode.resetPassword;
    final title = isReset
        ? 'Verify & Reset Password'
        : widget.mode == OtpFlowMode.register
            ? 'Verify Your Number'
            : 'Verify Mobile OTP';

    return Scaffold(
      backgroundColor: AppTheme.lightGrey,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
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
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.gold.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        widget.mode == OtpFlowMode.register ? 'STEP 2 OF 2 • OTP CHECK' : 'SECURITY VERIFICATION',
                        style: const TextStyle(
                          color: AppTheme.goldBright,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Enter the 6-digit verification code sent to\n${widget.target}',
                      style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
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
                      if (_devOtp != null && _devOtp!.isNotEmpty) ...[
                        InkWell(
                          onTap: () {
                            _otpCtrl.text = _devOtp!;
                            setState(() {});
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.goldSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.gold.withValues(alpha: 0.6)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.auto_awesome, size: 18, color: AppTheme.navy),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Demo OTP: $_devOtp — Tap here to auto-fill',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.navy,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 16),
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
                      const Text(
                        '6-Digit OTP Code',
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.navy, fontSize: 14),
                      ),
                      const SizedBox(height: 12),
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
                                final isCurrent = idx == code.length && _otpFocus.hasFocus;
                                final isFilled = char.isNotEmpty;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  width: 46,
                                  height: 56,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isFilled ? AppTheme.navy.withValues(alpha: 0.04) : AppTheme.lightGrey,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isCurrent
                                          ? AppTheme.gold
                                          : isFilled
                                              ? AppTheme.navy
                                              : AppTheme.border,
                                      width: isCurrent || isFilled ? 1.8 : 1.1,
                                    ),
                                  ),
                                  child: Text(
                                    char,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.navy,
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
                                autofocus: true,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(counterText: ''),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _secondsLeft > 0
                                ? 'Resend code in 00:${_secondsLeft.toString().padLeft(2, '0')}'
                                : 'Didn’t receive the code?',
                            style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
                          ),
                          TextButton(
                            onPressed: _secondsLeft == 0 && !_resending ? _resendOtp : null,
                            child: Text(
                              _resending ? 'Sending...' : 'Resend OTP',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      if (isReset) ...[
                        const Divider(height: 24),
                        TextField(
                          controller: _newPwCtrl,
                          obscureText: _obscureNew,
                          decoration: InputDecoration(
                            labelText: 'New Password (min 8 chars)',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscureNew ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _obscureNew = !_obscureNew),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmPwCtrl,
                          obscureText: _obscureConfirm,
                          decoration: InputDecoration(
                            labelText: 'Confirm New Password',
                            prefixIcon: const Icon(Icons.lock_reset),
                            suffixIcon: IconButton(
                              icon: Icon(_obscureConfirm ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      ElevatedButton(
                        onPressed: _loading ? null : _verifyAndContinue,
                        child: _loading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                              )
                            : Text(
                                isReset
                                    ? 'Verify OTP & Update Password'
                                    : widget.mode == OtpFlowMode.register
                                        ? 'Verify & Complete Sign Up'
                                        : 'Verify Mobile OTP',
                              ),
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

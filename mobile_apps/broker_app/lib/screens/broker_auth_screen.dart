import 'package:flutter/material.dart';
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
  bool _loading = false;
  bool _mustChangePw = false;
  String? _error;

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.post('/auth/login', {
        'identifier': _idCtrl.text.trim(),
        'password': _pwCtrl.text,
        'portal': 'broker',
      }) as Map<String, dynamic>;
      widget.api.accessToken = data['accessToken']?.toString();
      widget.api.currentUser = data['user'] as Map<String, dynamic>;

      if (widget.api.currentUser?['mustChangePassword'] == true) {
        setState(() => _mustChangePw = true);
      } else {
        widget.onAuthenticated();
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _changeTempPassword() async {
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
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrokerTheme.navy,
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
                        color: BrokerTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _mustChangePw
                          ? 'Mandatory Password Update'
                          : 'Authorized Broker Partner Portal',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(_error!, style: const TextStyle(color: Colors.red)),
                      ),
                    if (!_mustChangePw) ...[
                      TextField(
                        controller: _idCtrl,
                        decoration: const InputDecoration(labelText: 'Broker Username or Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _pwCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password'),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BrokerTheme.navy,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _loading ? null : _login,
                        child: _loading
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Sign In'),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Note: Broker accounts are provisioned and approved centrally by Property Network Admin.',
                        style: TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                    ] else ...[
                      const Text(
                        'You signed in with an admin-issued temporary password. Set a new password (min 8 chars) to activate access.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _newPwCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'New Password'),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BrokerTheme.gold,
                          foregroundColor: BrokerTheme.navy,
                        ),
                        onPressed: _loading ? null : _changeTempPassword,
                        child: const Text('Update Password & Enter'),
                      ),
                    ],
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

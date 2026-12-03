import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class EnquiriesAndKycScreen extends StatefulWidget {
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
  State<EnquiriesAndKycScreen> createState() => _EnquiriesAndKycScreenState();
}

class _EnquiriesAndKycScreenState extends State<EnquiriesAndKycScreen> {
  List<dynamic> _enquiries = [];
  List<dynamic> _kycDocs = [];
  bool _loading = true;
  bool _consentAccepted = false;
  String _docType = 'pan_card';
  final _docNumCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      if (widget.showKycMode) {
        _kycDocs = await widget.api.get('/kyc/my') as List<dynamic>;
      } else {
        _enquiries = await widget.api.get('/enquiries/my') as List<dynamic>;
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitKyc() async {
    if (!_consentAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please accept encrypted document consent first.')),
      );
      return;
    }
    try {
      await widget.api.post('/kyc/submit', {
        'documentType': _docType,
        'documentNumber': _docNumCtrl.text.trim(),
        'consentAccepted': true,
        'purpose': 'Buyer transaction verification per Property Network policy',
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (widget.showKycMode) {
      final user = widget.api.currentUser ?? {};
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(backgroundColor: AppTheme.navy, child: Icon(Icons.person, color: AppTheme.gold)),
              title: Text(user['fullName']?.toString() ?? 'Buyer'),
              subtitle: Text('${user['email'] ?? ''} • ${user['phone'] ?? ''}'),
              trailing: TextButton(onPressed: widget.onLogout, child: const Text('Logout')),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Buyer KYC Compliance Vault',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.navy)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _docType,
                    items: const [
                      DropdownMenuItem(value: 'pan_card', child: Text('PAN Card')),
                      DropdownMenuItem(value: 'identity_proof', child: Text('Identity Proof')),
                      DropdownMenuItem(value: 'address_proof', child: Text('Address Proof')),
                      DropdownMenuItem(value: 'financial_eligibility', child: Text('Financial Eligibility')),
                    ],
                    onChanged: (v) => setState(() => _docType = v ?? 'pan_card'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _docNumCtrl,
                    decoration: const InputDecoration(labelText: 'Document Number'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _consentAccepted,
                    onChanged: (v) => setState(() => _consentAccepted = v ?? false),
                    title: const Text(
                      'I consent to encrypted KYC storage strictly for verified transaction stages (never shared with ordinary brokers).',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.navy, foregroundColor: Colors.white),
                    onPressed: _submitKyc,
                    child: const Text('Submit Encrypted KYC'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ..._kycDocs.map((k) => Card(
                child: ListTile(
                  title: Text(k['document_type'].toString().toUpperCase()),
                  subtitle: Text('Masked: ${k['document_number_masked'] ?? '****'}'),
                  trailing: Chip(label: Text(k['verification_status'].toString())),
                ),
              )),
        ],
      );
    }

    return _enquiries.isEmpty
        ? const Center(child: Text('No enquiries submitted yet.'))
        : ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: _enquiries.length,
            itemBuilder: (_, idx) {
              final e = _enquiries[idx] as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  title: Text('${e['lead_code']} • ${e['property_title']}'),
                  subtitle: Text(
                    'Type: ${e['enquiry_type']} | Broker: ${e['assigned_broker_name'] ?? 'Pending Assignment'}',
                  ),
                  trailing: Chip(label: Text(e['lead_status'].toString())),
                ),
              );
            },
          );
  }
}

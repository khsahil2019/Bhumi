import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/theme.dart';

class EarningsAndReferralsScreen extends StatefulWidget {
  final BrokerApiClient api;
  final VoidCallback onLogout;
  const EarningsAndReferralsScreen({super.key, required this.api, required this.onLogout});

  @override
  State<EarningsAndReferralsScreen> createState() => _EarningsAndReferralsScreenState();
}

class _EarningsAndReferralsScreenState extends State<EarningsAndReferralsScreen> {
  Map<String, dynamic>? _commData;
  Map<String, dynamic>? _refData;
  List<dynamic> _gifts = [];
  List<dynamic> _kycDocs = [];
  bool _loading = true;
  String? _error;
  int _section = 0; // 0: Commissions, 1: Network & Gifts, 2: KYC Compliance
  bool _consentAccepted = false;
  String _docType = 'rera_certificate';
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
      final results = await Future.wait([
        widget.api.get('/commissions/broker'),
        widget.api.get('/brokers/referrals/my'),
        widget.api.get('/brokers/gifts'),
        widget.api.get('/kyc/my'),
      ]);
      if (!mounted) return;
      setState(() {
        _commData = results[0] as Map<String, dynamic>;
        _refData = results[1] as Map<String, dynamic>;
        _gifts = results[2] as List<dynamic>;
        _kycDocs = results[3] as List<dynamic>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitKyc() async {
    if (!_consentAccepted || _docNumCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Accept consent and enter document number.')),
      );
      return;
    }
    try {
      await widget.api.post('/kyc/submit', {
        'documentType': _docType,
        'documentNumber': _docNumCtrl.text.trim(),
        'consentAccepted': true,
        'purpose': 'Broker compliance & commission payout verification',
        'simulatedContent': 'BROKER-KYC:$_docType:${_docNumCtrl.text.trim()}',
      });
      _docNumCtrl.clear();
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Broker KYC submitted securely')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _commData == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: BrokerTheme.crimson)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final summary = (_commData?['summary'] as Map<String, dynamic>?) ?? {};
    final direct = (_commData?['directCommissions'] as List<dynamic>?) ?? [];
    final referrals = (_commData?['referralEarnings'] as List<dynamic>?) ?? [];
    final downline = (_refData?['downline'] as List<dynamic>?) ?? [];
    final upline = (_refData?['upline'] as List<dynamic>?) ?? [];
    final fullName = widget.api.currentUser?['fullName']?.toString() ?? 'Partner';
    final brokerCode = widget.api.currentUser?['brokerCode']?.toString() ?? '';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: BrokerTheme.heroGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: BrokerTheme.goldBright,
                      child: Text(
                        fullName.isNotEmpty ? fullName[0].toUpperCase() : 'B',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: BrokerTheme.navyDeep),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fullName,
                            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Partner Code: $brokerCode',
                            style: const TextStyle(
                                color: BrokerTheme.goldBright, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      onPressed: widget.onLogout,
                      child: const Text('Logout', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _WalletStat('Total Earned', formatINR(summary['total_earned'])),
                    _WalletStat('Pending Payout', formatINR(summary['pending_commission'])),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _WalletStat('Paid Out', formatINR(summary['paid_commission'])),
                    _WalletStat('Referral Earned', formatINR(summary['referral_earned'])),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, icon: Icon(Icons.account_balance_wallet_outlined, size: 17), label: Text('Ledger')),
              ButtonSegment(value: 1, icon: Icon(Icons.hub_outlined, size: 17), label: Text('Network')),
              ButtonSegment(value: 2, icon: Icon(Icons.shield_outlined, size: 17), label: Text('KYC')),
            ],
            selected: {_section},
            onSelectionChanged: (s) => setState(() => _section = s.first),
          ),
          const SizedBox(height: 16),
          if (_section == 0) ...[
            const Text('Direct Commission Ledger',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
            const SizedBox(height: 8),
            if (direct.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('No direct commissions recorded yet.', style: TextStyle(color: BrokerTheme.mutedText)),
                ),
              )
            else
              ...direct.map(
                (c) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${c['transaction_code']}',
                                style: const TextStyle(fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
                            BrokerStatusPill(
                              label: c['status'].toString().toUpperCase(),
                              color: c['status'] == 'paid' ? BrokerTheme.emerald : BrokerTheme.amber,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(c['property_title'].toString(),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Gross Diff: ${formatINR(c['gross_price_difference'])} • TDS: ${formatINR(c['tax_deduction_tds'])}',
                              style: const TextStyle(fontSize: 11.5, color: BrokerTheme.mutedText),
                            ),
                            Text(
                              formatINR(c['direct_broker_net_payable']),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15.5, color: BrokerTheme.emerald),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (referrals.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Referral Payout History',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
              const SizedBox(height: 8),
              ...referrals.map(
                (r) {
                  final refMap = r as Map<String, dynamic>;
                  final refLevel = (refMap['referral_level'] ?? 2) == 2 ? '1' : '2';
                  final refStatus = (refMap['status'] ?? 'pending').toString();
                  final holdReason = refMap['hold_reason']?.toString();
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: BrokerTheme.goldSoft,
                        child: Text('L$refLevel',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
                      ),
                      title: Text('From ${refMap['source_broker_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${refMap['transaction_code']} • Status: ${refStatus.replaceAll('_', ' ').toUpperCase()}'),
                          if (holdReason != null && holdReason.trim().isNotEmpty)
                            Text('Note: $holdReason', style: const TextStyle(fontSize: 11.5, color: BrokerTheme.crimson)),
                        ],
                      ),
                      trailing: Text(
                        formatINR(refMap['net_amount']),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: refStatus == 'on_hold' ? BrokerTheme.amber : BrokerTheme.navy,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ] else if (_section == 1) ...[
            const Text('2-Level Referral Hierarchy (Admin Approved)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
            const SizedBox(height: 8),
            ...upline.map(
              (u) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: BrokerTheme.goldSoft,
                    child: Icon(Icons.arrow_upward, color: BrokerTheme.navy),
                  ),
                  title: Text('Upline Referrer: ${u['full_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${u['broker_code']} • Status: ${u['status']}'),
                ),
              ),
            ),
            if (downline.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('No referred brokers in downline yet.', style: TextStyle(color: BrokerTheme.mutedText)),
                ),
              )
            else
              ...downline.map(
                (d) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: BrokerTheme.goldBright,
                      child: Text('L${(d['earning_level'] ?? 2) == 2 ? '1' : '2'}',
                          style: const TextStyle(color: BrokerTheme.navyDeep, fontWeight: FontWeight.w900)),
                    ),
                    title: Text(d['full_name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${d['broker_code']} • Rank: ${d['rank_name'] ?? 'Bronze'}'),
                    trailing: BrokerStatusPill(label: d['status'].toString().toUpperCase()),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            const Text('Milestone Gift Rewards',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
            const SizedBox(height: 8),
            if (_gifts.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Close target deals to unlock gift rewards.', style: TextStyle(color: BrokerTheme.mutedText)),
                ),
              )
            else
              ..._gifts.map(
                (g) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.card_giftcard, color: BrokerTheme.gold),
                    title: Text(g['gift_name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(g['eligibility_reason'].toString()),
                    trailing: BrokerStatusPill(label: g['status'].toString().toUpperCase()),
                  ),
                ),
              ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Broker KYC Compliance Vault',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BrokerTheme.navy)),
                    const SizedBox(height: 4),
                    const Text('Keep your RERA & tax identity verified for fast payouts.',
                        style: TextStyle(fontSize: 12, color: BrokerTheme.mutedText)),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _docType,
                      decoration: const InputDecoration(labelText: 'Document Type'),
                      items: const [
                        DropdownMenuItem(value: 'rera_certificate', child: Text('RERA Certificate')),
                        DropdownMenuItem(value: 'pan_card', child: Text('PAN Card')),
                        DropdownMenuItem(value: 'identity_proof', child: Text('Identity Proof')),
                        DropdownMenuItem(value: 'address_proof', child: Text('Address Proof')),
                      ],
                      onChanged: (v) => setState(() => _docType = v ?? 'rera_certificate'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _docNumCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Document / RERA No.',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                    const SizedBox(height: 4),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _consentAccepted,
                      onChanged: (v) => setState(() => _consentAccepted = v ?? false),
                      title: const Text('I consent to encrypted compliance storage.',
                          style: TextStyle(fontSize: 12, color: BrokerTheme.slateText)),
                    ),
                    ElevatedButton.icon(
                      onPressed: _submitKyc,
                      icon: const Icon(Icons.lock_outline, size: 18),
                      label: const Text('Submit Broker KYC'),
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
                    backgroundColor: BrokerTheme.lightGrey,
                    child: Icon(Icons.verified_user_outlined, color: BrokerTheme.navy),
                  ),
                  title: Text(k['document_type'].toString().replaceAll('_', ' ').toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  subtitle: Text('Masked ID: ${k['document_number_masked'] ?? '****'}'),
                  trailing: BrokerStatusPill(
                    label: k['verification_status'].toString().toUpperCase(),
                    color: k['verification_status'] == 'verified' ? BrokerTheme.emerald : BrokerTheme.amber,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: BrokerTheme.crimson,
              side: BorderSide(color: BrokerTheme.crimson.withValues(alpha: 0.4)),
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out of Bhumi Partner'),
          ),
        ],
      ),
    );
  }
}

class _WalletStat extends StatelessWidget {
  final String label;
  final String value;

  const _WalletStat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
            const SizedBox(height: 3),
            Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../db/customer_profile_repository.dart';
import '../models/customer_profile.dart';
import '../utils/field_rules.dart';

/// Customer's profile — shown once, right after their first successful
/// email login (name required, phone optional, email locked), and
/// reachable anytime afterward via "Profil Saya" to view/edit.
///
/// Tanpa foto profil: fiturnya sudah dibuang, dan keterangan yang
/// masih menjanjikannya cuma membuat orang mencari tombol yang tidak
/// ada.
class CustomerProfileScreen extends StatefulWidget {
  final String email;

  const CustomerProfileScreen({super.key, required this.email});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  final _repo = CustomerProfileRepository();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    _nameCtrl.addListener(() => setState(() {}));
    _load();
  }

  Future<void> _load() async {
    final existing = await _repo.getOnce(widget.email);
    if (existing != null) {
      _nameCtrl.text = existing.name;
      _phoneCtrl.text = existing.phone ?? '';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  bool get _canSave => _nameCtrl.text.trim().isNotEmpty && !_saving;

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);

    await _repo.save(CustomerProfile(
      email: widget.email,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
    ));
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lengkapi Profil')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Lengkapi Profil')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Isi data diri kamu supaya pesanan lebih mudah dikenali.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              inputFormatters: nameFormatters,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama',
                hintText: 'Nama lengkap kamu',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              maxLength: kNameMaxLength,
            ),
            const SizedBox(height: 16),
            TextField(
              inputFormatters: batasPanjang(kEmailMaxLength),
              enabled: false,
              controller: TextEditingController(text: widget.email),
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
                filled: true,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              inputFormatters: phoneFormatters,
              decoration: const InputDecoration(
                labelText: 'No. Telepon (opsional)',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              maxLength: kPhoneMaxLength,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

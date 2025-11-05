import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final String _uid;
  late final DocumentReference _userDoc;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('No authenticated user for ProfilePage');
    }
    _uid = user.uid;
    _userDoc = FirebaseFirestore.instance.collection('users').doc(_uid);
  }

  // ---- helpers --------------------------------------------------------------

  int? _calcAgeFromBirthday(dynamic birthday) {
    // Accepts 'MM/DD/YYYY', 'YYYY-MM-DD', or Timestamp
    DateTime? dob;
    if (birthday is Timestamp) {
      dob = birthday.toDate();
    } else if (birthday is String) {
      // try YYYY-MM-DD
      try {
        if (birthday.contains('-')) {
          final p = birthday.split('-').map((e) => int.parse(e)).toList();
          dob = DateTime(p[0], p[1], p[2]);
        } else if (birthday.contains('/')) {
          // MM/DD/YYYY
          final p = birthday.split('/').map((e) => int.parse(e)).toList();
          dob = DateTime(p[2], p[0], p[1]);
        }
      } catch (_) {}
    }
    if (dob == null) return null;
    final now = DateTime.now();
    var age = now.year - dob.year;
    final hadBirthdayThisYear =
        (now.month > dob.month) || (now.month == dob.month && now.day >= dob.day);
    if (!hadBirthdayThisYear) age -= 1;
    return age;
  }

  String _formatBirthday(dynamic birthday) {
    if (birthday is Timestamp) {
      final d = birthday.toDate();
      return '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}/${d.year}';
    }
    if (birthday is String) return birthday;
    return '—';
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.redAccent : Colors.green,
      ),
    );
  }

  Future<void> _openChangePasswordSheet() async {
    final user = FirebaseAuth.instance.currentUser!;
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    bool loading = false;
    bool showOld = false, showNew = false, showConfirm = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        Future<void> submit() async {
          if (loading) return;
          if (!formKey.currentState!.validate()) return;

          loading = true;
          (ctx as Element).markNeedsBuild();

          try {
            final cred = EmailAuthProvider.credential(
              email: user.email!,
              password: oldCtrl.text,
            );
            // re-authenticate
            await user.reauthenticateWithCredential(cred);
            // update password
            await user.updatePassword(newCtrl.text);
            if (mounted) {
              Navigator.pop(ctx);
              _showSnack('Password updated successfully!');
            }
          } on FirebaseAuthException catch (e) {
            String msg = 'Failed to change password.';
            if (e.code == 'wrong-password') msg = 'Old password is incorrect.';
            if (e.code == 'weak-password') msg = 'New password is too weak.';
            if (e.code == 'requires-recent-login') {
              msg = 'Please log out and log back in, then try again.';
            }
            _showSnack(msg, error: true);
          } catch (e) {
            _showSnack('Something went wrong. ${e.toString()}', error: true);
          } finally {
            loading = false;
            (ctx as Element).markNeedsBuild();
          }
        }

        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            top: 16,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Change Password',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),

                // Old password
                TextFormField(
                  controller: oldCtrl,
                  obscureText: !showOld,
                  decoration: InputDecoration(
                    labelText: 'Old Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(showOld ? Icons.visibility_off : Icons.visibility),
                      onPressed: () {
                        showOld = !showOld;
                        (ctx as Element).markNeedsBuild();
                      },
                    ),
                  ),
                  validator: (v) =>
                  (v == null || v.isEmpty) ? 'Enter your old password' : null,
                ),
                const SizedBox(height: 10),

                // New password
                TextFormField(
                  controller: newCtrl,
                  obscureText: !showNew,
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(showNew ? Icons.visibility_off : Icons.visibility),
                      onPressed: () {
                        showNew = !showNew;
                        (ctx as Element).markNeedsBuild();
                      },
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Enter a new password';
                    if (v.length < 6) return 'At least 6 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 10),

                // Confirm password
                TextFormField(
                  controller: confirmCtrl,
                  obscureText: !showConfirm,
                  decoration: InputDecoration(
                    labelText: 'Confirm New Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(showConfirm ? Icons.visibility_off : Icons.visibility),
                      onPressed: () {
                        showConfirm = !showConfirm;
                        (ctx as Element).markNeedsBuild();
                      },
                    ),
                  ),
                  validator: (v) =>
                  (v != newCtrl.text) ? 'Passwords do not match' : null,
                ),
                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: loading
                        ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.lock_reset),
                    label: Text(loading ? 'Updating…' : 'Update Password'),
                    onPressed: loading ? null : submit,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---- UI -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('👤 Profile'),
        backgroundColor: const Color(0xFF2C2A23),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _userDoc.snapshots(),
        builder: (context, snap) {
          final authUser = FirebaseAuth.instance.currentUser;
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          String name = '—';
          String email = authUser?.email ?? '—';
          dynamic birthday; // could be string or Timestamp
          int? age;

          if (snap.hasData && snap.data!.exists) {
            final data = snap.data!.data() as Map<String, dynamic>;
            name = (data['name'] ?? '').toString().trim().isEmpty
                ? (authUser?.email ?? '—')
                : (data['name'] as String);
            email = (data['email'] ?? email).toString();
            birthday = data['birthday'];
            age = (data['age'] is int) ? data['age'] as int : _calcAgeFromBirthday(birthday);
          }

          final birthdayText = _formatBirthday(birthday);
          final ageText = age != null ? '$age' : '—';

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            children: [
              // Big user icon
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFEDEDED),
                  ),
                  child: const Icon(Icons.account_circle, size: 110, color: Colors.black54),
                ),
              ),
              const SizedBox(height: 16),

              // Name
              Center(
                child: Text(
                  name,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 6),

              // Email
              Center(
                child: Text(
                  email,
                  style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                ),
              ),
              const SizedBox(height: 6),

              // Birthday + Age
              Center(
                child: Text(
                  'Birthday: $birthdayText   ·   Age: $ageText',
                  style: TextStyle(fontSize: 14, color: Colors.grey[800]),
                ),
              ),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),

              // Change password button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Change Password'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _openChangePasswordSheet,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

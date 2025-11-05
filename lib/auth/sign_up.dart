import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SignUpPage extends StatefulWidget {
  final Function()? onTap;
  const SignUpPage({super.key, this.onTap});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  // Controllers
  final nameController = TextEditingController();
  final birthdayController = TextEditingController(); // MM/DD/YYYY
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  // Password visibility toggles
  bool _showPassword = false;
  bool _showConfirmPassword = false;

  // Loading state
  bool _isLoading = false;

  @override
  void dispose() {
    nameController.dispose();
    birthdayController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  // ---- Helpers ----

  /// Parse "MM/DD/YYYY" into DateTime. Returns null if invalid.
  DateTime? _parseBirthday(String input) {
    final parts = input.trim().split('/');
    if (parts.length != 3) return null;
    final mm = int.tryParse(parts[0]);
    final dd = int.tryParse(parts[1]);
    final yyyy = int.tryParse(parts[2]);
    if (mm == null || dd == null || yyyy == null) return null;
    if (yyyy < 1900 || yyyy > DateTime.now().year) return null;
    try {
      final dt = DateTime(yyyy, mm, dd);
      if (dt.month != mm || dt.day != dd || dt.year != yyyy) return null;
      return dt;
    } catch (_) {
      return null;
    }
  }

  /// Calculate age in full years.
  int _calculateAge(DateTime birthDate) {
    final now = DateTime.now();
    int age = now.year - birthDate.year;
    final hasHadBirthdayThisYear =
        (now.month > birthDate.month) ||
            (now.month == birthDate.month && now.day >= birthDate.day);
    if (!hasHadBirthdayThisYear) age--;
    return age < 0 ? 0 : age;
  }

  void _showSnack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.redAccent : Colors.green,
      ),
    );
  }

  Future<void> _signUp() async {
    final name = nameController.text.trim();
    final birthdayText = birthdayController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirm = confirmPasswordController.text;

    if (name.isEmpty || birthdayText.isEmpty || email.isEmpty || password.isEmpty || confirm.isEmpty) {
      _showSnack('Please fill in all fields.', error: true);
      return;
    }
    if (password != confirm) {
      _showSnack('Passwords do not match.', error: true);
      return;
    }

    final birthday = _parseBirthday(birthdayText);
    if (birthday == null) {
      _showSnack('Birthday must be in MM/DD/YYYY format.', error: true);
      return;
    }
    final age = _calculateAge(birthday);

    setState(() => _isLoading = true);
    try {
      // 1) Create account in Firebase Auth
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user!.uid;

      // 2) Save profile to Firestore (/users/{uid})
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'uid': uid,
        'name': name,
        'email': email.toLowerCase(),
        'birthday': birthdayText,            // store as entered
        'age': age,                          // computed
        'createdAt': FieldValue.serverTimestamp(),
      });

      _showSnack('Account created successfully!');
      widget.onTap?.call(); // switch to Login page
    } on FirebaseAuthException catch (e) {
      String msg = 'Failed to create account.';
      if (e.code == 'email-already-in-use') msg = 'Email is already in use.';
      else if (e.code == 'invalid-email') msg = 'Invalid email address.';
      else if (e.code == 'weak-password') msg = 'Password is too weak (min 6 chars).';
      _showSnack(msg, error: true);
    } catch (e) {
      _showSnack('Something went wrong. ${e.toString()}', error: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[300],
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 40),
                const Icon(Icons.lock_outline, size: 100),
                const SizedBox(height: 40),

                Text("Let's create your account",
                    style: TextStyle(color: Colors.grey[700], fontSize: 18)),
                const SizedBox(height: 30),

                MyTextField(controller: nameController, hintText: 'Full Name', obscureText: false),
                const SizedBox(height: 10),
                MyTextField(controller: birthdayController, hintText: 'Birthday (MM/DD/YYYY)', obscureText: false),
                const SizedBox(height: 10),
                MyTextField(controller: emailController, hintText: 'Email', obscureText: false),
                const SizedBox(height: 10),

                MyTextField(
                  controller: passwordController,
                  hintText: 'Password',
                  obscureText: !_showPassword,
                  suffixIcon: IconButton(
                    icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Colors.grey),
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                  ),
                ),
                const SizedBox(height: 10),

                MyTextField(
                  controller: confirmPasswordController,
                  hintText: 'Confirm Password',
                  obscureText: !_showConfirmPassword,
                  suffixIcon: IconButton(
                    icon: Icon(_showConfirmPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Colors.grey),
                    onPressed: () => setState(() => _showConfirmPassword = !_showConfirmPassword),
                  ),
                ),

                const SizedBox(height: 25),

                MyButton(text: _isLoading ? "Creating..." : "Sign Up", onTap: _isLoading ? null : _signUp),

                const SizedBox(height: 30),

                // Already have an account? Login
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Already have an account?', style: TextStyle(color: Colors.grey[700])),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: _isLoading ? null : widget.onTap,
                      child: const Text('Login now', style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),

                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------
// Reusable widgets
// ----------------------------

class MyTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final bool obscureText;
  final Widget? suffixIcon;

  const MyTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.obscureText,
    this.suffixIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25.0),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: (!obscureText && hintText.toLowerCase().contains('email'))
            ? TextInputType.emailAddress
            : TextInputType.text,
        decoration: InputDecoration(
          suffixIcon: suffixIcon,
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey.shade400),
            borderRadius: BorderRadius.circular(12),
          ),
          focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Colors.deepPurple),
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          fillColor: Colors.grey[200],
          filled: true,
          hintText: hintText,
          hintStyle: TextStyle(color: Colors.grey[500]),
        ),
      ),
    );
  }
}

class MyButton extends StatelessWidget {
  final Function()? onTap;
  final String text;

  const MyButton({super.key, required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        margin: const EdgeInsets.symmetric(horizontal: 25),
        decoration: BoxDecoration(
          color: Colors.deepPurple,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(text,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
        ),
      ),
    );
  }
}

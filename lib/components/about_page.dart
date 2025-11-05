import 'package:flutter/material.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = const Color(0xFF2C2A23);

    return Scaffold(
      appBar: AppBar(
        title: const Text('About'),
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // Header card
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF8F5E7), Color(0xFFEFEADD)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
            ),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 34,
                  backgroundColor: Color(0xFFE0E0E0),
                  child: Icon(Icons.person, size: 40, color: Colors.black54),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text(
                    'Hello, I am James Louie Dela Cruz, the Developer of this Mobile Application',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // App overview
          _SectionCard(
            title: 'What is this app?',
            child: const Text(
              'This mobile application helps you manage your day in one place. '
                  'It gives you a quick weather snapshot for Capas, Tarlac, keeps a focused to-do list '
                  'with morning/afternoon/evening schedules, and stores your personal diary entries by day. '
                  'Secure sign-in and a simple profile page tie everything together.',
              style: TextStyle(fontSize: 14, height: 1.4),
            ),
          ),

          const SizedBox(height: 12),

          // Key features
          _SectionCard(
            title: 'Key Features',
            child: Column(
              children: const [
                _FeatureTile(
                  icon: Icons.wb_sunny_outlined,
                  title: 'Live Weather',
                  subtitle:
                  'Shows real-time conditions for Capas, Tarlac (powered by Open-Meteo).',
                ),
                Divider(height: 16),
                _FeatureTile(
                  icon: Icons.check_circle_outline,
                  title: 'Smart To-Do',
                  subtitle:
                  'Plan tasks by Morning / Afternoon / Evening, track status (undone, done, missed), and clean up finished tasks per panel.',
                ),
                Divider(height: 16),
                _FeatureTile(
                  icon: Icons.book_outlined,
                  title: 'Daily Diary',
                  subtitle:
                  'Write multiple entries per day. Entries for the same date are grouped in one panel with edit/delete controls.',
                ),
                Divider(height: 16),
                _FeatureTile(
                  icon: Icons.lock_outline,
                  title: 'Auth & Profile',
                  subtitle:
                  'Email/password sign-in, Firestore user profile (name, birthday, age), and a secure password change flow.',
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Tech stack
          _SectionCard(
            title: 'Tech Stack',
            child: const Text(
              '• Flutter (Material Design)\n'
                  '• Firebase Authentication\n'
                  '• Cloud Firestore (users, diaries)\n'
                  '• Firebase Realtime Database (to-dos)\n'
                  '• Open-Meteo API for weather (no API key)',
              style: TextStyle(fontSize: 14, height: 1.5),
            ),
          ),

          const SizedBox(height: 12),

          // Notes
          _SectionCard(
            title: 'Notes & Privacy',
            child: const Text(
              'Your data (to-dos and diaries) is stored in your personal Firebase project. '
                  'Only authenticated users can access their own data. Weather data is fetched '
                  'anonymously from Open-Meteo and is not linked to your identity.',
              style: TextStyle(fontSize: 14, height: 1.4),
            ),
          ),

          const SizedBox(height: 12),

          // Footer / version
          Center(
            child: Text(
              'Version 1.0.0',
              style: TextStyle(color: Colors.grey[600]),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 28, color: Colors.black87),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(color: Colors.grey[700], fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }
}

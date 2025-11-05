import 'package:flutter/material.dart';
import 'package:google_nav_bar/google_nav_bar.dart';

import 'home_content.dart';
import 'weather_page.dart';
import 'diary_page.dart';
import 'todo_list.dart';
import 'profile_page.dart';

import 'about_page.dart';
import 'package:firebase_auth/firebase_auth.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;

  final List<Widget> _pages = const [
    HomeContent(),
    WeatherPage(),
    DiaryPage(),
    TodoListPage(),
  ];

  void _navigateTo(Widget page) {
    Navigator.pop(context); // close drawer
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(['Home', 'Weather', 'Diary', 'To-Do'][_selectedIndex]),
        backgroundColor: const Color(0xFF2C2A23),
        foregroundColor: Colors.white,
      ),

      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: const Color(0xFF2C2A23)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.account_circle, size: 70, color: Colors.white),
                  SizedBox(height: 10),
                  Text('Welcome User',
                      style: TextStyle(color: Colors.white, fontSize: 18)),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profile'),
              onTap: () => _navigateTo(const ProfilePage()),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('About'),
              onTap: () => _navigateTo(const AboutPage()),
            ),


            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Logout'),
              onTap: () async {
                Navigator.pop(context);           // close drawer
                await FirebaseAuth.instance.signOut();
                // AuthGate will detect logout and show AuthPage automatically
              },
            ),
          ],
        ),
      ),

      body: _pages[_selectedIndex],

      // 🔥 Modern GNav bottom bar
      bottomNavigationBar: Container(
        color: const  Color(0xFF2C2A23),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          child: GNav(
            backgroundColor: const Color(0xFF2C2A23),
            color: Colors.white,
            activeColor: Colors.white,
            tabBackgroundColor: const Color(0xFF494949),
            gap: 8,
            padding: const EdgeInsets.all(16),
            selectedIndex: _selectedIndex,
            onTabChange: (index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            tabs: const [
              GButton(
                icon: Icons.home_outlined,
                text: 'Home',
              ),
              GButton(
                icon: Icons.sunny,
                text: 'Weather',
              ),
              GButton(
                icon: Icons.book_outlined,
                text: 'Diary',
              ),
              GButton(
                icon: Icons.check_circle_outline,
                text: 'To-Do',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

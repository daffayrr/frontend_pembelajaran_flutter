import 'package:flutter/material.dart';
import 'package:frontend_pembelajaran_flutter/screens/daftar_cerita_screen.dart';
import 'package:frontend_pembelajaran_flutter/constants/colors.dart';
import 'package:frontend_pembelajaran_flutter/screens/dashboard_screen.dart';
import 'package:frontend_pembelajaran_flutter/screens/akun_screen.dart';
import 'package:frontend_pembelajaran_flutter/screens/bookmark_screen.dart';
import 'package:frontend_pembelajaran_flutter/screens/buat_cerita_screen.dart';

class MainScreen extends StatefulWidget {
  final List preloadedMateri;
  final String? namaUser;
  final String? fotoProfilUrl;
  final bool isLoggedIn;

  const MainScreen({
    super.key,
    this.preloadedMateri = const [],
    this.namaUser,
    this.fotoProfilUrl,
    this.isLoggedIn = false,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  late final List<Widget> _halaman;

  @override
  void initState() {
    super.initState();
    _halaman = [
      DashboardScreen(
        preloadedMateri: widget.preloadedMateri,
        namaUser: widget.namaUser,
        fotoProfilUrl: widget.fotoProfilUrl,
        isLoggedIn: widget.isLoggedIn,
      ),
      const BookmarkScreen(),
      const BuatCeritaScreen(),
      DaftarCeritaScreen(
        preloadedMateri: widget.preloadedMateri,
      ),
      const AkunScreen(),
    ];
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: _halaman[_selectedIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 20,
              spreadRadius: 5,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
          child: BottomNavigationBar(
            type: BottomNavigationBarType.fixed,
            backgroundColor: Colors.white,
            elevation: 0,
            showSelectedLabels: true,
            showUnselectedLabels: true,
            selectedItemColor: warnaTosca,
            unselectedItemColor: Colors.grey[400],
            selectedLabelStyle:
                const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            unselectedLabelStyle:
                const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
            currentIndex: _selectedIndex,
            onTap: _onItemTapped,
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.home_rounded, size: 26),
                activeIcon: Icon(Icons.home_rounded, size: 28),
                label: 'Beranda',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.favorite_outline_rounded, size: 26),
                activeIcon: Icon(Icons.favorite_rounded, size: 28),
                label: 'Favorit',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.add_circle_outline_rounded, size: 38),
                activeIcon: Icon(Icons.add_circle_rounded, size: 42),
                label: 'Buat',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.explore_outlined, size: 26),
                activeIcon: Icon(Icons.explore_rounded, size: 28),
                label: 'Jelajah',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.person_outline_rounded, size: 26),
                activeIcon: Icon(Icons.person_rounded, size: 28),
                label: 'Profil',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:frontend_pembelajaran_flutter/screens/main_screen.dart';
import 'package:frontend_pembelajaran_flutter/constants/colors.dart';
import 'package:frontend_pembelajaran_flutter/constants/api.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  String _statusText = 'Memuat dunia dongeng...';

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
    _animationController.forward();
    _initializeApp();
  }

  void _setStatus(String text) {
    if (mounted) setState(() => _statusText = text);
  }

  /// Fetch rating semua materi secara paralel, inject ke field 'rating_rata_rata'
  Future<List> _fetchAllRatings(List materiList) async {
    final futures = materiList.map((materi) async {
      try {
        final res = await http.get(
          Uri.parse('https://$ipServer/api/materi/rating/${materi['id']}'),
          headers: {'Authorization': staticAuthToken},
        );
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          return {
            ...Map<String, dynamic>.from(materi),
            'rating_rata_rata': data['rating_rata_rata'],
            'total_reviewer': data['total_reviewer'],
          };
        }
      } catch (_) {}
      return materi;
    });
    return await Future.wait(futures);
  }

  Future<void> _initializeApp() async {
    // Pastikan animasi fade-in selesai dulu
    await Future.delayed(const Duration(milliseconds: 1500));

    List materiList = [];
    String? namaUser;
    String? fotoProfilUrl;
    bool isLoggedIn = false;

    // === FASE 1: Cek Auth & Ambil Data Sesi ===
    _setStatus('Memeriksa sesi pengguna...');
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      namaUser = prefs.getString('user_name');
      fotoProfilUrl = prefs.getString('user_foto');
      isLoggedIn = token != null;
    } catch (_) {}

    // === FASE 2: Fetch Materi ===
    _setStatus('Mengunduh konten dongeng...');
    try {
      final response = await http.get(Uri.parse(endpointMateri));
      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        final List rawList = responseData['data'] ?? [];

        // Simpan cache
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cache_materi_dashboard', response.body);
        await prefs.setString('cache_materi_jelajah', response.body);

        // === FASE 3: Fetch Rating semua materi secara paralel ===
        _setStatus('Memuat penilaian materi...');
        materiList = await _fetchAllRatings(rawList);
      }
    } catch (_) {}

    // === FASE 4: Pre-cache Thumbnail & Foto Profil ===
    _setStatus('Mempersiapkan gambar...');
    try {
      final futures = <Future>[];

      for (final materi in materiList) {
        final url = materi['url_sampul'];
        if (url != null && url.toString().isNotEmpty && mounted) {
          futures.add(
            precacheImage(
              CachedNetworkImageProvider(url.toString()),
              context,
            ).catchError((_) {}),
          );
        }
      }

      if (fotoProfilUrl != null && fotoProfilUrl.isNotEmpty && mounted) {
        futures.add(
          precacheImage(
            CachedNetworkImageProvider(fotoProfilUrl),
            context,
          ).catchError((_) {}),
        );
      }

      await Future.wait(futures);
    } catch (_) {}

    // === Navigasi dengan fade transition ===
    if (mounted) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => MainScreen(
            preloadedMateri: materiList,
            namaUser: namaUser,
            fotoProfilUrl: fotoProfilUrl,
            isLoggedIn: isLoggedIn,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 500),
        ),
      );
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Gradasi Pojok Kiri Atas
          Positioned(
            top: -100,
            left: -100,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    warnaTosca.withValues(alpha: 0.15),
                    Colors.transparent,
                  ],
                  stops: const [0.2, 1.0],
                ),
              ),
            ),
          ),
          // Gradasi Pojok Kanan Bawah
          Positioned(
            bottom: -150,
            right: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    warnaTosca.withValues(alpha: 0.15),
                    Colors.transparent,
                  ],
                  stops: const [0.2, 1.0],
                ),
              ),
            ),
          ),
          // Konten Utama
          SafeArea(
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox(),
                    // Logo & Title dengan Fade In
                    FadeTransition(
                      opacity: _fadeAnimation,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset(
                            'assets/icon/app_icon.png',
                            width: 140,
                            height: 140,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.menu_book_rounded,
                                  size: 140,
                                  color: warnaTosca,
                                ),
                          ),
                          const SizedBox(height: 30),
                          Text(
                            'Gumregah Dongeng',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cinzel(
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              color: Colors.black87,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Bawah: Loading Indicator + Status Dinamis + Sponsor
                    Column(
                      children: [
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: warnaTosca,
                          ),
                        ),
                        const SizedBox(height: 16),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: Text(
                            _statusText,
                            key: ValueKey(_statusText),
                            style: GoogleFonts.cinzel(
                              color: Colors.grey[600],
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 40),
                        Image.asset(
                          'assets/images/logo_sponsor.png',
                          height: 40,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              const Text(
                                '[Logo Sponsor Area]',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

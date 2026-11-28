import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfx/pdfx.dart';
import 'package:real_page_flip/real_page_flip.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:frontend_pembelajaran_flutter/constants/colors.dart';

/// Screen pembaca PDF dengan animasi fisik membalik halaman (Realistic Flipbook)
/// serta opsi pembaca standar (Syncfusion) untuk kompatibilitas penuh.
class PdfViewerScreen extends StatefulWidget {
  final String filePath;
  final String judul;

  const PdfViewerScreen({
    super.key,
    required this.filePath,
    required this.judul,
  });

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  // --- State Utama ---
  bool _isReady = false;
  bool _isLoading = true;
  String? _errorMessage;
  bool _isDisposed = false;
  Timer? _initTimer;

  // --- Opsi Mode Pembaca ---
  // true: Animasi Buku Fisik (3D Page Flip)
  // false: Pembaca Standar (Syncfusion Horizontal Scroll)
  bool _isFlipbookMode = true;

  // --- PDFX & Flipbook State ---
  PdfDocument? _pdfDocument;
  int _totalPages = 0;
  int _currentPage = 0;
  final PageFlipController _pageFlipController = PageFlipController();

  // --- Cache & Antrean Rendering ---
  final Map<int, Uint8List> _pageCache = {};
  final Map<int, double> _aspectRatioCache = {};
  final Set<int> _pendingRenders = {};
  Completer<void>? _renderLockCompleter;

  // --- Zoom & Pan State ---
  final TransformationController _transformationController =
      TransformationController();
  bool _isZoomed = false;

  // --- Kontrol & UI Overlay ---
  bool _showControls = true;
  Timer? _autoHideTimer;

  // --- Controller untuk Syncfusion Fallback ---
  late final PdfViewerController _syncfusionController;

  @override
  void initState() {
    super.initState();
    _syncfusionController = PdfViewerController();

    _transformationController.addListener(_handleZoomChange);

    // Tunda render awal agar animasi transisi navigasi layar berjalan mulus
    _initTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted && !_isDisposed) {
        setState(() => _isReady = true);
        _initPdfDocument();
      }
    });

    _resetAutoHideTimer();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _initTimer?.cancel();
    _autoHideTimer?.cancel();
    _transformationController.removeListener(_handleZoomChange);
    _transformationController.dispose();
    _syncfusionController.dispose();
    _pageCache.clear();
    _aspectRatioCache.clear();
    _pdfDocument?.close();
    super.dispose();
  }

  void _handleZoomChange() {
    if (!mounted) return;
    final scale = _transformationController.value.getMaxScaleOnAxis();
    final zoomed = scale > 1.05;
    if (zoomed != _isZoomed) {
      setState(() => _isZoomed = zoomed);
    }
  }

  void _resetAutoHideTimer() {
    _autoHideTimer?.cancel();
    if (_showControls && !_isZoomed) {
      _autoHideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && _showControls && !_isZoomed) {
          setState(() => _showControls = false);
        }
      });
    }
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) {
      _resetAutoHideTimer();
    }
  }

  // --- Inisialisasi Dokumen PDF ---
  Future<void> _initPdfDocument() async {
    try {
      final file = File(widget.filePath);
      if (!file.existsSync()) {
        throw Exception('Berkas dokumen tidak ditemukan di penyimpanan lokal.');
      }

      final doc = await PdfDocument.openFile(widget.filePath);
      if (_isDisposed) {
        await doc.close();
        return;
      }

      if (mounted) {
        setState(() {
          _pdfDocument = doc;
          _totalPages = doc.pagesCount;
          _isLoading = false;
          _errorMessage = null;
        });

        // Pre-render halaman pertama dan kedua di latar belakang
        _prefetchPage(0);
        if (_totalPages > 1) {
          _prefetchPage(1);
        }
      }
    } catch (e) {
      if (mounted && !_isDisposed) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Gagal membuka buku dongeng: ${e.toString().replaceAll('Exception: ', '')}';
        });
      }
    }
  }

  // --- Rendering Antrean Sekuensial (Aman untuk Android PdfRenderer) ---
  Future<Uint8List?> _renderPageInternal(
    int pageIndex,
    double targetW,
    double targetH,
    double pixelRatio,
  ) async {
    if (_pdfDocument == null || _isDisposed) return null;
    if (_pageCache.containsKey(pageIndex)) return _pageCache[pageIndex];

    // Tunggu antrean render sebelumnya agar tidak terjadi akses paralel native Android
    while (_renderLockCompleter != null) {
      await _renderLockCompleter!.future;
      if (_isDisposed || _pdfDocument == null) return null;
      if (_pageCache.containsKey(pageIndex)) return _pageCache[pageIndex];
    }

    final completer = Completer<void>();
    _renderLockCompleter = completer;

    try {
      final pageNumber = pageIndex + 1;
      if (pageNumber < 1 || pageNumber > _totalPages) return null;

      final page = await _pdfDocument!.getPage(
        pageNumber,
        autoCloseAndroid: false,
      );

      final double aspect = (page.width > 0 && page.height > 0)
          ? page.width / page.height
          : (3.0 / 4.0);
      _aspectRatioCache[pageIndex] = aspect;

      // Hitung resolusi rendering yang tajam sesuai DPR layar (dibatasi agar hemat RAM)
      final scaleFactor = min(pixelRatio, 2.2).clamp(1.0, 3.0);
      final renderW = (page.width * scaleFactor).roundToDouble();
      final renderH = (page.height * scaleFactor).roundToDouble();

      final pageImage = await page.render(
        width: renderW,
        height: renderH,
        format: PdfPageImageFormat.jpeg,
        backgroundColor: '#FFFDF8', // Warna dasar ivory paper
        quality: 90,
      );

      await page.close();

      if (pageImage != null && !_isDisposed) {
        _pageCache[pageIndex] = pageImage.bytes;
        _trimPageCache(pageIndex);
        return pageImage.bytes;
      }
    } catch (e) {
      debugPrint('Error render halaman $pageIndex: $e');
    } finally {
      _pendingRenders.remove(pageIndex);
      completer.complete();
      if (_renderLockCompleter == completer) {
        _renderLockCompleter = null;
      }
    }
    return null;
  }

  void _schedulePageRender(int pageIndex, double targetW, double targetH) {
    if (_pageCache.containsKey(pageIndex) ||
        _pendingRenders.contains(pageIndex) ||
        _isDisposed) {
      return;
    }

    _pendingRenders.add(pageIndex);
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final bytes = await _renderPageInternal(
        pageIndex,
        targetW,
        targetH,
        pixelRatio,
      );
      if (bytes != null && mounted && !_isDisposed) {
        setState(() {});
      }
    });
  }

  void _prefetchPage(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= _totalPages) return;
    if (_pageCache.containsKey(pageIndex) ||
        _pendingRenders.contains(pageIndex)) {
      return;
    }

    _pendingRenders.add(pageIndex);
    final size = MediaQuery.of(context).size;
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;

    _renderPageInternal(pageIndex, size.width, size.height, pixelRatio).then((bytes) {
      if (bytes != null && mounted && !_isDisposed) {
        setState(() {});
      }
    });
  }

  void _prefetchAdjacentPages(int current) {
    _prefetchPage(current + 1);
    if (current > 0) _prefetchPage(current - 1);
    if (current + 2 < _totalPages) _prefetchPage(current + 2);
  }

  void _trimPageCache(int currentPage) {
    // Pertahankan maksimal 7 halaman di memori untuk mencegah OOM
    if (_pageCache.length > 7) {
      final keysToRemove = _pageCache.keys
          .where((k) => (k - currentPage).abs() > 3)
          .toList();
      for (final k in keysToRemove) {
        _pageCache.remove(k);
      }
    }
  }

  // --- Navigasi Aman Keluar ---
  void _keluarAman() {
    if (_isReady) {
      setState(() => _isReady = false);
    }
    Future.delayed(const Duration(milliseconds: 50), () {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  void _resetZoom() {
    _transformationController.value = Matrix4.identity();
    setState(() => _isZoomed = false);
  }

  void _handleDoubleTap(TapDownDetails details) {
    if (_isZoomed) {
      _resetZoom();
    } else {
      final pos = details.localPosition;
      final matrix = Matrix4.identity()
        ..translate(-pos.dx * 0.8, -pos.dy * 0.8)
        ..scale(2.0);
      _transformationController.value = matrix;
      setState(() => _isZoomed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _keluarAman();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF3EFE6), // Warm ambient desk background
        extendBodyBehindAppBar: true,
        appBar: _buildAppBar(),
        body: SafeArea(
          top: false,
          child: !_isReady
              ? _buildLoadingState('Membuka buku dongeng...')
              : _errorMessage != null
                  ? _buildErrorState(_errorMessage!)
                  : _buildReaderBody(),
        ),
      ),
    );
  }

  // --- AppBar Transparan / Elegan ---
  PreferredSizeWidget _buildAppBar() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(kToolbarHeight),
      child: AnimatedOpacity(
        opacity: _showControls ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 250),
        child: IgnorePointer(
          ignoring: !_showControls,
          child: AppBar(
            backgroundColor: warnaTosca.withValues(alpha: 0.94),
            foregroundColor: Colors.white,
            elevation: 2,
            shadowColor: Colors.black26,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Kembali',
              onPressed: _keluarAman,
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_totalPages > 0 && _isFlipbookMode)
                  Text(
                    'Halaman ${_currentPage + 1} dari $_totalPages',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.white70,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            actions: [
              // Tombol Reset Zoom jika sedang diperbesar
              if (_isZoomed)
                IconButton(
                  icon: const Icon(Icons.zoom_out_map_rounded),
                  tooltip: 'Reset Zoom (100%)',
                  onPressed: _resetZoom,
                ),

              // Tombol Beralih Mode Flipbook / Standar
              IconButton(
                icon: Icon(
                  _isFlipbookMode
                      ? Icons.menu_book_rounded
                      : Icons.view_carousel_rounded,
                ),
                tooltip: _isFlipbookMode
                    ? 'Beralih ke Pembaca Standar'
                    : 'Beralih ke Animasi Buku Fisik',
                onPressed: () {
                  setState(() {
                    _isFlipbookMode = !_isFlipbookMode;
                    _resetZoom();
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Body Pembaca (Flipbook / Fallback) ---
  Widget _buildReaderBody() {
    if (!_isFlipbookMode) {
      // Fallback Mode: Syncfusion Horizontal Viewer
      return SfPdfViewer.file(
        File(widget.filePath),
        controller: _syncfusionController,
        pageLayoutMode: PdfPageLayoutMode.single,
        scrollDirection: PdfScrollDirection.horizontal,
        enableDoubleTapZooming: true,
        canShowScrollHead: false,
        canShowScrollStatus: false,
        enableDocumentLinkAnnotation: false,
        enableTextSelection: false,
        interactionMode: PdfInteractionMode.pan,
      );
    }

    if (_isLoading) {
      return _buildLoadingState('Memuat halaman buku...');
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            // Gesture Detector untuk deteksi Tap/Double-Tap zoom
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleControls,
              onDoubleTapDown: _handleDoubleTap,
              child: Center(
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: 1.0,
                  maxScale: 3.5,
                  panEnabled: _isZoomed,
                  scaleEnabled: true,
                  clipBehavior: Clip.none,
                  child: PageFlipWidget(
                    controller: _pageFlipController,
                    itemCount: _totalPages,
                    spreadMode: PageFlipSpreadMode.single,
                    initialIndex: _currentPage,
                    readingDirection: PageFlipReadingDirection.ltr,
                    config: const PageFlipConfig(
                      cutoffForward: 0.35,
                      cutoffPrevious: 0.35,
                      thinPaperStrength: 0.35,
                      paperOpacity: 1.0,
                      sensitivity: 0.85,
                      enableHaptics: true,
                      enableKeyboardNavigation: true,
                      enableWheelNavigation: true,
                      performanceProfile: DevicePerformanceProfile.medium,
                    ),
                    onPageChanged: (newIndex) {
                      if (mounted && !_isDisposed) {
                        setState(() {
                          _currentPage = newIndex;
                        });
                        _prefetchAdjacentPages(newIndex);
                        _resetAutoHideTimer();
                      }
                    },
                    itemBuilder: (context, index) {
                      return _buildBookPage(context, index, constraints);
                    },
                  ),
                ),
              ),
            ),

            // Indikator Zoom Floating Badge jika sedang di-zoom
            if (_isZoomed)
              Positioned(
                top: MediaQuery.of(context).padding.top + kToolbarHeight + 10,
                left: 0,
                right: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: _resetZoom,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.zoom_in_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Zoom ${(_transformationController.value.getMaxScaleOnAxis() * 100).toInt()}% • Ketuk untuk Reset',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Bar Kontrol Bawah (Progress Slider, Prev, Next)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedSlide(
                offset: _showControls ? Offset.zero : const Offset(0, 1.2),
                duration: const Duration(milliseconds: 250),
                child: AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 250),
                  child: _buildBottomControls(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // --- Lembaran Kertas Buku Fisik (Realistic Storybook Page) ---
  Widget _buildBookPage(
    BuildContext context,
    int pageIndex,
    BoxConstraints constraints,
  ) {
    final cachedBytes = _pageCache[pageIndex];
    final aspect = _aspectRatioCache[pageIndex] ?? (3.0 / 4.0);

    // Minta render jika belum ada di memori
    if (cachedBytes == null) {
      _schedulePageRender(
        pageIndex,
        constraints.maxWidth,
        constraints.maxHeight,
      );
    }

    return Container(
      width: constraints.maxWidth,
      height: constraints.maxHeight,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: AspectRatio(
        aspectRatio: aspect,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF8), // Ivory paper texture color
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(3),
              bottomLeft: Radius.circular(3),
              topRight: Radius.circular(6),
              bottomRight: Radius.circular(6),
            ),
            boxShadow: [
              // Bayangan fisik lembut di bawah lembaran kertas
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 16,
                spreadRadius: 1,
                offset: const Offset(3, 5),
              ),
              // Bayangan lekukan tipis sisi kiri punggung buku
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 4,
                spreadRadius: 0,
                offset: const Offset(-1, 0),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(3),
              bottomLeft: Radius.circular(3),
              topRight: Radius.circular(6),
              bottomRight: Radius.circular(6),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Konten Gambar Halaman PDF
                if (cachedBytes != null)
                  Image.memory(
                    cachedBytes,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                  )
                else
                  _buildPaperPlaceholder(pageIndex),

                // Gradasi Punggung Buku (Spine shadow pada sisi kiri)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 20,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.black.withValues(alpha: 0.03),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.4, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),

                // Gradasi Kilau Halus Sisi Luar Kertas (Right edge sheen)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 12,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                          colors: [
                            Colors.black.withValues(alpha: 0.04),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Penanda Nomor Halaman di Bawah Lembaran
                Positioned(
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Text(
                        '— ${pageIndex + 1} —',
                        style: TextStyle(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          color: Colors.brown.withValues(alpha: 0.40),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPaperPlaceholder(int pageIndex) {
    return Container(
      color: const Color(0xFFFFFDF8),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: warnaTosca,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Memuat halaman ${pageIndex + 1}...',
              style: TextStyle(
                color: Colors.brown.withValues(alpha: 0.6),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Kontrol Bawah (Prev, Next, Slider) ---
  Widget _buildBottomControls() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Tombol Halaman Sebelumnya
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
            color: _currentPage > 0 ? warnaTosca : Colors.grey[400],
            tooltip: 'Halaman Sebelumnya',
            onPressed: _currentPage > 0
                ? () {
                    _pageFlipController.previousPage();
                    _resetAutoHideTimer();
                  }
                : null,
          ),

          // Slider Pindah Cepat Halaman
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: warnaTosca,
                inactiveTrackColor: warnaTosca.withValues(alpha: 0.2),
                thumbColor: warnaTosca,
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: _currentPage.toDouble().clamp(
                      0.0,
                      max(0.0, (_totalPages - 1).toDouble()),
                    ),
                min: 0.0,
                max: max(0.0, (_totalPages - 1).toDouble()),
                divisions: max(1, _totalPages - 1),
                label: 'Hal ${_currentPage + 1}',
                onChanged: (val) {
                  final target = val.round();
                  if (target != _currentPage) {
                    _pageFlipController.goToPage(target);
                    _resetAutoHideTimer();
                  }
                },
              ),
            ),
          ),

          // Tombol Halaman Selanjutnya
          IconButton(
            icon: const Icon(Icons.arrow_forward_ios_rounded, size: 20),
            color: _currentPage < _totalPages - 1 ? warnaTosca : Colors.grey[400],
            tooltip: 'Halaman Selanjutnya',
            onPressed: _currentPage < _totalPages - 1
                ? () {
                    _pageFlipController.nextPage();
                    _resetAutoHideTimer();
                  }
                : null,
          ),
        ],
      ),
    );
  }

  // --- Tampilan Loading ---
  Widget _buildLoadingState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: warnaTosca),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // --- Tampilan Error & Tombol Coba Lagi ---
  Widget _buildErrorState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 54,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: warnaTosca,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () {
                setState(() {
                  _isLoading = true;
                  _errorMessage = null;
                });
                _initPdfDocument();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

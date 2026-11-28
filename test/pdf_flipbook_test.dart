import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_pembelajaran_flutter/screens/pdf_viewer_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PdfViewerScreen Tests', () {
    testWidgets('PdfViewerScreen builds with initial loading indicator and appbar title', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PdfViewerScreen(
            filePath: 'non_existent_file.pdf',
            judul: 'Kancil dan Buaya',
          ),
        ),
      );

      // Verify Title is displayed
      expect(find.text('Kancil dan Buaya'), findsOneWidget);
      // Verify initial loading indicator
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Pump through the 300ms init delay
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
    });

    testWidgets('PdfViewerScreen displays error state when file is not found', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PdfViewerScreen(
            filePath: 'invalid_path/dummy.pdf',
            judul: 'Cerita Fiktif',
          ),
        ),
      );

      // Advance timer for 300ms initial delay + async file check
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      // Should display error state and Coba Lagi button
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    });

    testWidgets('PdfViewerScreen handles verify_doc/pdf_materi.pdf if file exists', (WidgetTester tester) async {
      final samplePdf = File('verify_doc/pdf_materi.pdf');
      if (samplePdf.existsSync()) {
        await tester.pumpWidget(
          MaterialApp(
            home: PdfViewerScreen(
              filePath: samplePdf.path,
              judul: 'Sampel Materi PDF',
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();

        expect(find.text('Sampel Materi PDF'), findsOneWidget);
      }
    });
  });
}

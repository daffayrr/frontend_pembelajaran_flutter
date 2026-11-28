import 'package:flutter/material.dart';
import 'package:frontend_pembelajaran_flutter/constants/colors.dart';

class QuizResultScreen extends StatelessWidget {
  final Map<String, dynamic> resultData;
  final List<dynamic>? questions;
  final Map<String, String>? userAnswers;

  const QuizResultScreen({
    super.key,
    required this.resultData,
    this.questions,
    this.userAnswers,
  });

  List<_QuizReviewItem> _buildReviewItems() {
    final List<dynamic> koreksiList =
        (resultData['koreksi'] is List) ? resultData['koreksi'] as List<dynamic> : [];

    final Map<String, Map<String, dynamic>> koreksiBySoalId = {};
    for (final entry in koreksiList) {
      if (entry is Map) {
        final mapped = Map<String, dynamic>.from(entry);
        final soalId = mapped['soal_id']?.toString();
        if (soalId != null && soalId.isNotEmpty) {
          koreksiBySoalId[soalId] = mapped;
        }
      }
    }

    if (questions != null && questions!.isNotEmpty) {
      final List<_QuizReviewItem> items = [];
      for (int i = 0; i < questions!.length; i++) {
        final rawQ = questions![i];
        if (rawQ is! Map) continue;
        final question = Map<String, dynamic>.from(rawQ);
        final String soalId = question['id']?.toString() ?? '';
        final Map<String, dynamic>? koreksiItem =
            koreksiBySoalId[soalId] ??
            (i < koreksiList.length && koreksiList[i] is Map
                ? Map<String, dynamic>.from(koreksiList[i] as Map)
                : null);
        items.add(
          _QuizReviewItem.fromSources(
            questionNumber: i + 1,
            question: question,
            koreksi: koreksiItem,
            fallbackUserAnswer: userAnswers?[soalId],
          ),
        );
      }
      return items;
    }

    final List<_QuizReviewItem> items = [];
    for (int i = 0; i < koreksiList.length; i++) {
      final rawItem = koreksiList[i];
      if (rawItem is! Map) continue;
      final koreksiItem = Map<String, dynamic>.from(rawItem);
      final int number = int.tryParse(koreksiItem['nomor']?.toString() ?? '') ?? (i + 1);
      final String soalId = koreksiItem['soal_id']?.toString() ?? '';
      items.add(
        _QuizReviewItem.fromSources(
          questionNumber: number,
          question: null,
          koreksi: koreksiItem,
          fallbackUserAnswer: userAnswers?[soalId],
        ),
      );
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final List<dynamic> koreksiList =
        (resultData['koreksi'] is List) ? resultData['koreksi'] as List<dynamic> : [];
    final List<_QuizReviewItem> reviewItems = _buildReviewItems();
    final bool hasKoreksiEvaluation =
        koreksiList.isNotEmpty && reviewItems.isNotEmpty;

    final int reviewCorrectCount = reviewItems.where((e) => e.isCorrect).length;
    final int reviewWrongCount =
        reviewItems.where((e) => !e.isCorrect && !e.isUnanswered).length;
    final int reviewUnansweredCount =
        reviewItems.where((e) => e.isUnanswered).length;

    final int skorTotal;
    if (resultData['skor_total'] != null) {
      final double rawSkor =
          double.tryParse(resultData['skor_total']?.toString() ?? '0') ?? 0.0;
      skorTotal = rawSkor.round();
    } else if (hasKoreksiEvaluation) {
      skorTotal = ((reviewCorrectCount / reviewItems.length) * 100).round();
    } else {
      skorTotal = 0;
    }

    final int jumlahBenar = hasKoreksiEvaluation
        ? reviewCorrectCount
        : (double.tryParse(resultData['jumlah_benar']?.toString() ?? '0') ?? 0.0)
            .round();
    final int jumlahSalah = hasKoreksiEvaluation
        ? reviewWrongCount
        : (double.tryParse(resultData['jumlah_salah']?.toString() ?? '0') ?? 0.0)
            .round();
    final int jumlahTidakDijawab = hasKoreksiEvaluation
        ? reviewUnansweredCount
        : (double.tryParse(resultData['jumlah_tidak_dijawab']?.toString() ?? '0') ??
                0.0)
            .round();

    final int totalSoal = reviewItems.isNotEmpty
        ? reviewItems.length
        : (jumlahBenar + jumlahSalah);

    final bool isLulus = skorTotal >= 70;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text('Hasil Kuis'),
        automaticallyImplyLeading: false,
        backgroundColor: warnaTosca,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  // --- SECTION SKOR ---
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Text(
                          isLulus ? '🎉 Luar Biasa!' : '💪 Tetap Semangat!',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 15),
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 110,
                              height: 110,
                              child: CircularProgressIndicator(
                                value: (skorTotal.clamp(0, 100)) / 100,
                                strokeWidth: 10,
                                backgroundColor: Colors.grey[200],
                                color: isLulus ? Colors.green : Colors.orange,
                              ),
                            ),
                            Text(
                              '$skorTotal',
                              style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.bold,
                                color: isLulus ? Colors.green : Colors.orange,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            _buildBadge(
                              Icons.quiz_outlined,
                              warnaTosca,
                              '$totalSoal Soal',
                            ),
                            _buildBadge(
                              Icons.check_circle_rounded,
                              Colors.green,
                              '$jumlahBenar Benar',
                            ),
                            _buildBadge(
                              Icons.cancel_rounded,
                              Colors.red,
                              '$jumlahSalah Salah',
                            ),
                            if (jumlahTidakDijawab > 0)
                              _buildBadge(
                                Icons.remove_circle_outline_rounded,
                                Colors.orange.shade800,
                                '$jumlahTidakDijawab Tidak Dijawab',
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // --- SECTION REVIEW DETAIL PER SOAL ---
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                    child: Text(
                      'Pembahasan Jawaban (${reviewItems.length} Soal)',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2C3E50),
                      ),
                    ),
                  ),

                  if (reviewItems.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                      child: Center(
                        child: Text(
                          'Data evaluasi tidak tersedia.',
                          style: TextStyle(color: Colors.grey, fontSize: 16),
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: reviewItems
                            .map((item) => _buildReviewCard(item))
                            .toList(),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),

            // --- SECTION TOMBOL KEMBALI ---
            Container(
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: warnaTosca,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Kembali ke Beranda',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewCard(_QuizReviewItem item) {
    final Color statusColor;
    final IconData statusIcon;
    final String statusLabel;
    final Color borderColor;

    if (item.isCorrect) {
      statusColor = Colors.green;
      statusIcon = Icons.check_circle_rounded;
      statusLabel = 'Benar';
      borderColor = Colors.green.shade200;
    } else if (item.isUnanswered) {
      statusColor = Colors.orange.shade800;
      statusIcon = Icons.remove_circle_outline_rounded;
      statusLabel = 'Tidak Dijawab';
      borderColor = Colors.orange.shade200;
    } else {
      statusColor = Colors.red;
      statusIcon = Icons.cancel_rounded;
      statusLabel = 'Salah';
      borderColor = Colors.red.shade200;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Question Number & Status Pill
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: warnaTosca.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Soal ${item.questionNumber}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: warnaTosca,
                    fontSize: 13,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, color: statusColor, size: 16),
                    const SizedBox(width: 5),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Full Question Text
          if (item.questionText.isNotEmpty) ...[
            Text(
              item.questionText,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // User's Answer Block
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: item.isCorrect
                  ? Colors.green.shade50
                  : item.isUnanswered
                      ? Colors.orange.shade50
                      : Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: item.isCorrect
                    ? Colors.green.shade200
                    : item.isUnanswered
                        ? Colors.orange.shade200
                        : Colors.red.shade200,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Jawaban Kamu',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: item.isCorrect
                        ? Colors.green.shade800
                        : item.isUnanswered
                            ? Colors.orange.shade900
                            : Colors.red.shade800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.isUnanswered
                      ? 'Tidak dijawab'
                      : item.formattedUserAnswer,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: item.isCorrect
                        ? Colors.green.shade900
                        : item.isUnanswered
                            ? Colors.orange.shade900
                            : Colors.red.shade900,
                  ),
                ),
              ],
            ),
          ),

          // Correct Answer Block
          if (item.hasCorrectAnswer) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: Colors.green.shade50.withValues(alpha: item.isCorrect ? 0.55 : 1.0),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: item.isCorrect
                      ? Colors.green.shade200
                      : Colors.green.shade400,
                  width: item.isCorrect ? 1 : 1.4,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: Colors.green.shade700,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Jawaban Benar',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.formattedCorrectAnswer,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade900,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Explanation Block (strictly when provided by existing data)
          if (item.explanation != null && item.explanation!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: Colors.blueGrey.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pembahasan',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2C3E50),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.explanation!,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Colors.black87,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBadge(IconData icon, Color color, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizReviewItem {
  final int questionNumber;
  final String questionText;
  final String? userAnswerLetter;
  final String? userAnswerText;
  final String? correctAnswerLetter;
  final String? correctAnswerText;
  final bool isCorrect;
  final bool isUnanswered;
  final String? explanation;

  const _QuizReviewItem({
    required this.questionNumber,
    required this.questionText,
    required this.userAnswerLetter,
    required this.userAnswerText,
    required this.correctAnswerLetter,
    required this.correctAnswerText,
    required this.isCorrect,
    required this.isUnanswered,
    required this.explanation,
  });

  bool get hasCorrectAnswer =>
      correctAnswerLetter != null && correctAnswerLetter!.isNotEmpty;

  String get formattedUserAnswer {
    if (userAnswerLetter == null || userAnswerLetter!.isEmpty) {
      return 'Tidak dijawab';
    }
    if (userAnswerText != null && userAnswerText!.isNotEmpty) {
      return '$userAnswerLetter. $userAnswerText';
    }
    return userAnswerLetter!;
  }

  String get formattedCorrectAnswer {
    if (correctAnswerLetter == null || correctAnswerLetter!.isEmpty) {
      return '-';
    }
    if (correctAnswerText != null && correctAnswerText!.isNotEmpty) {
      return '$correctAnswerLetter. $correctAnswerText';
    }
    return correctAnswerLetter!;
  }

  static String? _normalizeLetter(dynamic raw) {
    if (raw == null) return null;
    final trimmed = raw.toString().trim().toUpperCase();
    if (trimmed.isEmpty || trimmed == '-' || trimmed == 'NULL') return null;
    return trimmed;
  }

  static String? _optionTextFromSource(
    String? letter,
    Map<String, dynamic>? primary,
    Map<String, dynamic>? secondary,
  ) {
    if (letter == null || letter.isEmpty) return null;
    final key = 'opsi_${letter.toLowerCase()}';
    for (final src in [primary, secondary]) {
      if (src != null && src[key] != null) {
        final txt = src[key].toString().trim();
        if (txt.isNotEmpty) return txt;
      }
    }
    return null;
  }

  static String? _firstNonEmptyString(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c != null) {
        final s = c.toString().trim();
        if (s.isNotEmpty && s.toLowerCase() != 'null') {
          return s;
        }
      }
    }
    return null;
  }

  factory _QuizReviewItem.fromSources({
    required int questionNumber,
    Map<String, dynamic>? question,
    Map<String, dynamic>? koreksi,
    String? fallbackUserAnswer,
  }) {
    final String questionText = _firstNonEmptyString([
          koreksi?['pertanyaan'],
          question?['pertanyaan'],
        ]) ??
        '';

    final String? userLetter = _normalizeLetter(
      koreksi?['jawaban_user'] ?? fallbackUserAnswer,
    );
    final String? correctLetter = _normalizeLetter(
      koreksi?['jawaban_benar'] ??
          koreksi?['correct_answer'] ??
          question?['kunci_jawaban'],
    );

    final String? userText = _firstNonEmptyString([
          koreksi?['jawaban_user_text'],
        ]) ??
        _optionTextFromSource(userLetter, question, koreksi);

    final String? correctText = _firstNonEmptyString([
          koreksi?['jawaban_benar_text'],
        ]) ??
        _optionTextFromSource(correctLetter, question, koreksi);

    final String rawStatus =
        koreksi?['status']?.toString().trim().toLowerCase() ?? '';
    final bool isUnanswered = userLetter == null ||
        koreksi?['is_answered'] == false ||
        rawStatus == 'tidak_dijawab';

    final bool isCorrect = !isUnanswered &&
        (rawStatus == 'benar' ||
            koreksi?['is_correct'] == true ||
            (correctLetter != null && userLetter == correctLetter));

    final String? explanation = _firstNonEmptyString([
      koreksi?['penjelasan'],
      koreksi?['pembahasan'],
      koreksi?['explanation'],
      question?['penjelasan'],
      question?['pembahasan'],
      question?['explanation'],
    ]);

    return _QuizReviewItem(
      questionNumber: questionNumber,
      questionText: questionText,
      userAnswerLetter: userLetter,
      userAnswerText: userText,
      correctAnswerLetter: correctLetter,
      correctAnswerText: correctText,
      isCorrect: isCorrect,
      isUnanswered: isUnanswered,
      explanation: explanation,
    );
  }
}

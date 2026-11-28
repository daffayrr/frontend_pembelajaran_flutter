import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:frontend_pembelajaran_flutter/constants/colors.dart';
import 'package:frontend_pembelajaran_flutter/constants/api.dart';
import 'package:frontend_pembelajaran_flutter/screens/quiz_result_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QuizPlayScreen extends StatefulWidget {
  final String level;
  final String title;
  final http.Client? httpClient;

  const QuizPlayScreen({
    super.key,
    required this.level,
    required this.title,
    this.httpClient,
  });

  @override
  State<QuizPlayScreen> createState() => _QuizPlayScreenState();
}

class _AnswerFeedback {
  final String selectedOption;
  final bool isChecking;
  final bool? isCorrect;
  final String? correctOption;
  final String? correctOptionText;
  final String? explanation;
  final String? errorMessage;

  const _AnswerFeedback({
    required this.selectedOption,
    this.isChecking = false,
    this.isCorrect,
    this.correctOption,
    this.correctOptionText,
    this.explanation,
    this.errorMessage,
  });
}

class _QuizPlayScreenState extends State<QuizPlayScreen> {
  late final http.Client _client;
  List<dynamic> _questions = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _hasSubmitted = false;
  int _currentIndex = 0;
  String? _attemptId;

  // key: soal_id, value: permanently locked selected option ('A' | 'B' | 'C' | 'D')
  final Map<String, String> _answers = {};
  // key: soal_id, value: immediate evaluation feedback
  final Map<String, _AnswerFeedback> _feedbackByQuestion = {};
  // Sequence tracking per question for evaluation requests
  final Map<String, int> _latestRequestSeq = {};
  int _requestSeqCounter = 0;
  final GlobalKey _feedbackCardKey = GlobalKey();

  void _scrollFeedbackIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _feedbackCardKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _client = widget.httpClient ?? http.Client();
    _fetchQuestions();
  }

  @override
  void dispose() {
    if (widget.httpClient == null) {
      _client.close();
    }
    super.dispose();
  }

  Future<void> _fetchQuestions() async {
    setState(() => _isLoading = true);
    try {
      final String encodedLevel = Uri.encodeComponent(widget.level);
      String url = '$endpointQuiz?level=$encodedLevel';
      if (_attemptId != null && _attemptId!.isNotEmpty) {
        url += '&attempt_id=$_attemptId';
      }
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'Authorization': staticAuthToken,
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final decodedData = json.decode(response.body);
        List<dynamic> soalList = [];
        String? attemptId;

        if (decodedData is Map<String, dynamic>) {
          if (decodedData.containsKey('attempt_id')) {
            attemptId = decodedData['attempt_id']?.toString();
          }
          if (decodedData.containsKey('data') && decodedData['data'] is List) {
            soalList = decodedData['data'];
          } else {
            soalList = [decodedData];
          }
        } else if (decodedData is List) {
          soalList = decodedData;
        } else {
          throw Exception("Format JSON tidak sesuai (Bukan List)");
        }

        if (!mounted) return;
        setState(() {
          _questions = soalList;
          if (attemptId != null && attemptId.isNotEmpty) {
            _attemptId = attemptId;
          }
          _isLoading = false;
        });
      } else {
        throw Exception("Gagal mengambil data. Status: ${response.statusCode}");
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error Kuis: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  String? _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c != null) {
        final text = c.toString().trim();
        if (text.isNotEmpty && text.toLowerCase() != 'null') {
          return text;
        }
      }
    }
    return null;
  }

  Map<String, dynamic>? _findQuestionById(String questionId) {
    for (final q in _questions) {
      if (q is Map && q['id'].toString() == questionId) {
        return Map<String, dynamic>.from(q);
      }
    }
    return null;
  }

  void _selectOption(String questionId, String optionValue) {
    if (_isSubmitting || _hasSubmitted) return;
    // Permanently lock answer immediately after the first selection for this question
    if (_answers.containsKey(questionId)) return;

    final int seq = ++_requestSeqCounter;
    _latestRequestSeq[questionId] = seq;

    setState(() {
      _answers[questionId] = optionValue;
      _feedbackByQuestion[questionId] = _AnswerFeedback(
        selectedOption: optionValue,
        isChecking: true,
      );
    });

    _evaluateSelectedAnswer(
      questionId: questionId,
      optionValue: optionValue,
      seq: seq,
    );
  }

  Future<void> _evaluateSelectedAnswer({
    required String questionId,
    required String optionValue,
    required int seq,
  }) async {
    try {
      final int? numericId = int.tryParse(questionId);
      final Map<String, dynamic> payload = {
        'soal_id': numericId ?? questionId,
        'jawaban': optionValue,
        if (_attemptId != null && _attemptId!.isNotEmpty) 'attempt_id': _attemptId,
      };

      final response = await _client.post(
        Uri.parse(endpointQuizCheckAnswer),
        headers: {
          'Authorization': staticAuthToken,
          'Content-Type': 'application/json',
        },
        body: json.encode(payload),
      );

      if (!mounted ||
          _hasSubmitted ||
          _latestRequestSeq[questionId] != seq ||
          _answers[questionId] != optionValue) {
        return;
      }

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw Exception('Format respon evaluasi tidak valid');
        }

        final String hasil =
            decoded['hasil']?.toString().trim().toLowerCase() ??
            decoded['status_jawaban']?.toString().trim().toLowerCase() ??
            '';
        final bool isCorrect = (decoded['is_correct'] is bool)
            ? decoded['is_correct'] as bool
            : (hasil == 'benar');

        String? correctOption = _firstNonEmpty([
          decoded['jawaban_benar'],
          decoded['correct_answer'],
          decoded['kunci_jawaban'],
        ])?.toUpperCase();
        if (correctOption == '-') {
          correctOption = null;
        }

        final questionMap = _findQuestionById(questionId);
        String? correctOptionText = _firstNonEmpty([
          decoded['jawaban_benar_text'],
          decoded['correct_answer_text'],
        ]);
        if (correctOptionText == null &&
            correctOption != null &&
            questionMap != null) {
          correctOptionText = _firstNonEmpty([
            questionMap['opsi_${correctOption.toLowerCase()}'],
          ]);
        }

        final String? explanation = _firstNonEmpty([
          decoded['penjelasan'],
          decoded['pembahasan'],
          decoded['explanation'],
          questionMap?['penjelasan'],
          questionMap?['pembahasan'],
          questionMap?['explanation'],
        ]);

        setState(() {
          _feedbackByQuestion[questionId] = _AnswerFeedback(
            selectedOption: optionValue,
            isChecking: false,
            isCorrect: isCorrect,
            correctOption: correctOption,
            correctOptionText: correctOptionText,
            explanation: explanation,
          );
        });
        _scrollFeedbackIntoView();
      } else {
        setState(() {
          _feedbackByQuestion[questionId] = _AnswerFeedback(
            selectedOption: optionValue,
            isChecking: false,
            errorMessage:
                'Gagal memeriksa jawaban secara langsung (Status ${response.statusCode}). Pilihanmu sudah dikunci dan akan dinilai saat dikumpulkan.',
          );
        });
        _scrollFeedbackIntoView();
      }
    } catch (_) {
      if (!mounted ||
          _hasSubmitted ||
          _latestRequestSeq[questionId] != seq ||
          _answers[questionId] != optionValue) {
        return;
      }
      setState(() {
        _feedbackByQuestion[questionId] = _AnswerFeedback(
          selectedOption: optionValue,
          isChecking: false,
          errorMessage:
              'Tidak dapat memeriksa jawaban saat ini. Pilihanmu sudah dikunci dan akan dinilai saat dikumpulkan.',
        );
      });
      _scrollFeedbackIntoView();
    }
  }

  void _nextQuestion() {
    if (_isSubmitting || _hasSubmitted) return;
    if (_currentIndex < _questions.length - 1) {
      setState(() {
        _currentIndex++;
      });
    }
  }

  Future<void> _submitQuiz() async {
    if (_isSubmitting || _hasSubmitted) return;

    final int unansweredCount = _questions
        .where((q) => (_answers[q['id'].toString()] ?? '').isEmpty)
        .length;

    // Tampilkan dialog konfirmasi
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kumpulkan Kuis?'),
        content: Text(
          unansweredCount > 0
              ? 'Masih ada $unansweredCount dari ${_questions.length} soal yang belum dijawab. Soal yang belum dijawab tidak mendapat poin. Tetap kumpulkan kuis?'
              : 'Apakah kamu yakin semua jawaban sudah benar?',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: warnaTosca),
            child: const Text('Ya, Kumpulkan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _isSubmitting = true;
      _hasSubmitted = true;
    });

    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      final int userId = int.tryParse(prefs.getString('user_id') ?? '0') ?? 0;

      final List<Map<String, dynamic>> jawabanPayload = _questions.map((q) {
        final String qId = q['id'].toString();
        final int? numericId = int.tryParse(qId);
        return {
          'soal_id': numericId ?? qId,
          'jawaban': _answers[qId] ?? '',
        };
      }).toList();

      Map<String, dynamic> payload = {
        "user_id": userId,
        "level": widget.level,
        if (_attemptId != null && _attemptId!.isNotEmpty) "attempt_id": _attemptId,
        "jawaban": jawabanPayload,
      };

      final response = await _client.post(
        Uri.parse(endpointQuizSubmit),
        headers: {
          'Authorization': staticAuthToken,
          'Content-Type': 'application/json',
        },
        body: json.encode(payload),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => QuizResultScreen(
                resultData: data is Map<String, dynamic>
                    ? data
                    : Map<String, dynamic>.from(data as Map),
                questions: List<dynamic>.from(_questions),
                userAnswers: Map<String, String>.from(_answers),
              ),
            ),
          );
        }
      } else {
        if (mounted) {
          setState(() {
            _isSubmitting = false;
            _hasSubmitted = false;
          });
        }
        _showError('Gagal mengirim jawaban');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _hasSubmitted = false;
        });
      }
      _showError('Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(color: Colors.black87)),
        backgroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.black87),
        elevation: 0,
      ),
      body: Stack(
        children: [
          _buildBody(),
          if (_isSubmitting)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: const Center(
                child: CircularProgressIndicator(color: warnaTosca),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: warnaTosca));
    }

    if (_questions.isEmpty) {
      return const Center(
        child: Text(
          'Soal belum tersedia',
          style: TextStyle(fontSize: 16, color: Colors.grey),
        ),
      );
    }

    final question = _questions[_currentIndex];
    final String questionId = question['id'].toString();
    final _AnswerFeedback? feedback = _feedbackByQuestion[questionId];

    // Asumsi opsi dari API: opsi_a, opsi_b, opsi_c, opsi_d
    final options = {
      'A': question['opsi_a'] ?? '',
      'B': question['opsi_b'] ?? '',
      'C': question['opsi_c'] ?? '',
      'D': question['opsi_d'] ?? '',
    };

    return Column(
      children: [
        // Progress Bar
        LinearProgressIndicator(
          value: (_currentIndex + 1) / _questions.length,
          backgroundColor: Colors.grey[300],
          color: warnaTosca,
          minHeight: 6,
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Soal ${_currentIndex + 1} dari ${_questions.length}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[600],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: warnaTosca.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${_answers.length}/${_questions.length} terjawab',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: warnaTosca,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),

                // Question Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Text(
                    question['pertanyaan'] ?? '',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 25),

                // Options
                ...options.entries.map((entry) {
                  final key = entry.key;
                  final value = entry.value.toString();
                  if (value.isEmpty) return const SizedBox.shrink();

                  final bool isQuestionLocked =
                      _answers.containsKey(questionId) ||
                      _isSubmitting ||
                      _hasSubmitted;
                  final bool isSelected = _answers[questionId] == key;
                  final bool hasResult = feedback != null &&
                      !feedback.isChecking &&
                      feedback.isCorrect != null;
                  final bool isRevealedCorrect = hasResult &&
                      feedback.isCorrect == false &&
                      feedback.correctOption == key;

                  Color cardBgColor = Colors.white;
                  Color borderColor = Colors.grey.withValues(alpha: 0.3);
                  double borderWidth = 1;
                  Color badgeBgColor = Colors.grey[100]!;
                  Color badgeTextColor = Colors.black54;
                  Color optionTextColor = Colors.black54;
                  Widget? trailingIcon;

                  if (isSelected) {
                    optionTextColor = Colors.black87;
                    borderWidth = 2;
                    if (hasResult && feedback.isCorrect == true) {
                      cardBgColor = Colors.green.shade50;
                      borderColor = Colors.green;
                      badgeBgColor = Colors.green;
                      badgeTextColor = Colors.white;
                      trailingIcon = const Icon(
                        Icons.check_circle_rounded,
                        color: Colors.green,
                        size: 22,
                      );
                    } else if (hasResult && feedback.isCorrect == false) {
                      cardBgColor = Colors.red.shade50;
                      borderColor = Colors.red;
                      badgeBgColor = Colors.red;
                      badgeTextColor = Colors.white;
                      trailingIcon = const Icon(
                        Icons.cancel_rounded,
                        color: Colors.red,
                        size: 22,
                      );
                    } else {
                      cardBgColor = warnaTosca.withValues(alpha: 0.1);
                      borderColor = warnaTosca;
                      badgeBgColor = warnaTosca;
                      badgeTextColor = Colors.white;
                      if (feedback?.isChecking == true) {
                        trailingIcon = const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: warnaTosca,
                          ),
                        );
                      }
                    }
                  } else if (isRevealedCorrect) {
                    cardBgColor = Colors.green.shade50.withValues(alpha: 0.75);
                    borderColor = Colors.green.shade400;
                    borderWidth = 1.5;
                    badgeBgColor = Colors.green;
                    badgeTextColor = Colors.white;
                    optionTextColor = Colors.green.shade900;
                    trailingIcon = const Icon(
                      Icons.check_circle_outline_rounded,
                      color: Colors.green,
                      size: 22,
                    );
                  } else if (isQuestionLocked) {
                    cardBgColor = Colors.grey.shade100;
                    borderColor = Colors.grey.shade200;
                    badgeBgColor = Colors.grey.shade200;
                    badgeTextColor = Colors.grey.shade500;
                    optionTextColor = Colors.grey.shade500;
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: isQuestionLocked
                        ? null
                        : () => _selectOption(questionId, key),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: cardBgColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: borderColor,
                          width: borderWidth,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 35,
                            height: 35,
                            decoration: BoxDecoration(
                              color: badgeBgColor,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                key,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: badgeTextColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: Text(
                              value,
                              style: TextStyle(
                                fontSize: 15,
                                color: optionTextColor,
                                fontWeight: (isSelected || isRevealedCorrect)
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (trailingIcon != null) ...[
                            const SizedBox(width: 10),
                            trailingIcon,
                          ],
                        ],
                      ),
                    ),
                  );
                }),

                // Immediate Answer Feedback Banner
                if (feedback != null) ...[
                  const SizedBox(height: 8),
                  KeyedSubtree(
                    key: _feedbackCardKey,
                    child: _buildFeedbackCard(questionId, feedback, options),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Footer Navigation (Sequential forward-only flow: no Back/Previous button)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_currentIndex < _questions.length - 1)
                ElevatedButton(
                  onPressed: (_isSubmitting || _hasSubmitted) ? null : _nextQuestion,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: warnaTosca,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Selanjutnya', style: TextStyle(fontWeight: FontWeight.bold)),
                )
              else
                ElevatedButton(
                  onPressed: (_isSubmitting || _hasSubmitted) ? null : _submitQuiz,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Selesai & Kumpulkan', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFeedbackCard(
    String questionId,
    _AnswerFeedback feedback,
    Map<String, dynamic> options,
  ) {
    if (feedback.isChecking) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: warnaTosca.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: warnaTosca.withValues(alpha: 0.3)),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: warnaTosca),
            ),
            SizedBox(width: 12),
            Text(
              'Memeriksa jawaban...',
              style: TextStyle(
                color: warnaTosca,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    if (feedback.errorMessage != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.shade300),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Colors.orange.shade800, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    feedback.errorMessage!,
                    style: TextStyle(color: Colors.orange.shade900, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: (_isSubmitting || _hasSubmitted)
                  ? null
                  : () {
                      final seq = ++_requestSeqCounter;
                      _latestRequestSeq[questionId] = seq;
                      setState(() {
                        _feedbackByQuestion[questionId] = _AnswerFeedback(
                          selectedOption: feedback.selectedOption,
                          isChecking: true,
                        );
                      });
                      _evaluateSelectedAnswer(
                        questionId: questionId,
                        optionValue: feedback.selectedOption,
                        seq: seq,
                      );
                    },
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Coba Periksa Lagi'),
            ),
          ],
        ),
      );
    }

    final bool isCorrect = feedback.isCorrect == true;
    final String selectedText = options[feedback.selectedOption]?.toString() ?? '';
    final String selectedFormatted = selectedText.isNotEmpty
        ? '${feedback.selectedOption}. $selectedText'
        : feedback.selectedOption;

    final String? correctKey = feedback.correctOption;
    final String correctText = (feedback.correctOptionText != null &&
            feedback.correctOptionText!.isNotEmpty)
        ? feedback.correctOptionText!
        : (correctKey != null ? (options[correctKey]?.toString() ?? '') : '');
    final String? correctFormatted = (correctKey != null && correctKey.isNotEmpty)
        ? (correctText.isNotEmpty ? '$correctKey. $correctText' : correctKey)
        : null;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isCorrect ? Colors.green.shade50 : Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCorrect ? Colors.green.shade300 : Colors.red.shade300,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: isCorrect ? Colors.green.shade700 : Colors.red.shade700,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                isCorrect ? 'Jawaban Benar' : 'Jawaban Salah',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: isCorrect ? Colors.green.shade800 : Colors.red.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (isCorrect)
            Text(
              'Bagus! Pilihan $selectedFormatted sudah tepat.',
              style: TextStyle(
                fontSize: 14,
                color: Colors.green.shade900,
                height: 1.4,
              ),
            )
          else ...[
            Text(
              'Pilihanmu: $selectedFormatted',
              style: TextStyle(
                fontSize: 13.5,
                color: Colors.red.shade900,
              ),
            ),
            if (correctFormatted != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      color: Colors.green.shade700,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Jawaban Benar: $correctFormatted',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.green.shade900,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (feedback.explanation != null && feedback.explanation!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pembahasan:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2C3E50),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    feedback.explanation!,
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
}

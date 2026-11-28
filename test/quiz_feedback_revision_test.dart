import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:frontend_pembelajaran_flutter/screens/quiz_play_screen.dart';
import 'package:frontend_pembelajaran_flutter/screens/quiz_result_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<Map<String, dynamic>> sampleQuestionsPayload = [
    {
      'id': 101,
      'level': 'Level 1 — Tokoh Cerita',
      'urutan': 1,
      'pertanyaan': 'Siapakah tokoh utama dalam kisah Desa Donolayan?',
      'opsi_a': 'Kyai Danalaya',
      'opsi_b': 'Ki Ageng Paker',
      'opsi_c': 'Sunan Kalijaga',
      'opsi_d': 'Kyai Jegod',
    },
    {
      'id': 102,
      'level': 'Level 1 — Tokoh Cerita',
      'urutan': 2,
      'pertanyaan': 'Di kabupaten manakah cerita Sendang Kasihan berasal?',
      'opsi_a': 'Kabupaten Sleman',
      'opsi_b': 'Kabupaten Gunungkidul',
      'opsi_c': 'Kabupaten Bantul',
      'opsi_d': 'Kabupaten Kulon Progo',
    },
    {
      'id': 103,
      'level': 'Level 1 — Tokoh Cerita',
      'urutan': 3,
      'pertanyaan': 'Apa pesan moral cerita Situs Warungboto?',
      'opsi_a': 'Mencari kekuasaan semata',
      'opsi_b': 'Berbuat baik secara tulus kepada sesama',
      'opsi_c': 'Menghindari gotong royong',
      'opsi_d': 'Mengutamakan kemewahan pribadi',
    },
  ];

  // Server-side keys (never exposed by GET /api/quiz; evaluated server-side)
  const Map<int, String> serverAnswerKeys = {
    101: 'A',
    102: 'C',
    103: 'B',
  };

  // Q1 has an existing explanation; Q2 and Q3 have none (must not be fabricated)
  const Map<int, String?> serverExplanations = {
    101: 'Kyai Danalaya adalah perintis pembukaan Desa Donolayan.',
    102: null,
    103: null,
  };

  MockClient buildMockBackend({
    List<Map<String, dynamic>>? submittedPayloads,
    List<Map<String, dynamic>>? checkPayloads,
  }) {
    return MockClient((http.Request request) async {
      final path = request.url.path;

      if (request.method == 'GET' && path.endsWith('/api/quiz')) {
        return http.Response(
          json.encode({
            'status': 200,
            'attempt_id': 'att_test_123',
            'data': sampleQuestionsPayload,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }

      if (request.method == 'POST' && path.endsWith('/api/quiz/check-answer')) {
        final body = json.decode(request.body) as Map<String, dynamic>;
        checkPayloads?.add(body);
        final int soalId = int.parse(body['soal_id'].toString());
        final String ans = body['jawaban'].toString().toUpperCase();
        final String correctKey = serverAnswerKeys[soalId]!;
        final question =
            sampleQuestionsPayload.firstWhere((q) => q['id'] == soalId);
        final bool isCorrect = ans == correctKey;

        return http.Response(
          json.encode({
            'status': 200,
            'soal_id': soalId,
            'attempt_id': body['attempt_id'],
            'jawaban_user': ans,
            'jawaban_user_text': question['opsi_${ans.toLowerCase()}'],
            'jawaban_benar': correctKey,
            'jawaban_benar_text': question['opsi_${correctKey.toLowerCase()}'],
            'is_correct': isCorrect,
            'hasil': isCorrect ? 'benar' : 'salah',
            'penjelasan': serverExplanations[soalId],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }

      if (request.method == 'POST' && path.endsWith('/api/quiz/submit')) {
        final body = json.decode(request.body) as Map<String, dynamic>;
        submittedPayloads?.add(body);

        final List<dynamic> rawJawaban = body['jawaban'] as List<dynamic>;
        final Map<int, Map<String, dynamic>> dedup = {};
        for (final item in rawJawaban) {
          final m = item as Map<String, dynamic>;
          final sid = int.parse(m['soal_id'].toString());
          dedup.putIfAbsent(sid, () => m);
        }

        int benar = 0;
        int salah = 0;
        int dijawabSalah = 0;
        int tidakDijawab = 0;
        int nomor = 1;
        final List<Map<String, dynamic>> koreksi = [];

        for (final item in dedup.values) {
          final sid = int.parse(item['soal_id'].toString());
          final ans = item['jawaban'].toString().trim().toUpperCase();
          final correctKey = serverAnswerKeys[sid]!;
          final q = sampleQuestionsPayload.firstWhere((e) => e['id'] == sid);
          final bool isAnswered = ans.isNotEmpty && ans != '-';
          final bool isCorrect = isAnswered && ans == correctKey;

          if (isCorrect) {
            benar++;
          } else {
            salah++;
            if (isAnswered) {
              dijawabSalah++;
            } else {
              tidakDijawab++;
            }
          }

          koreksi.add({
            'nomor': nomor++,
            'soal_id': sid,
            'pertanyaan': q['pertanyaan'],
            'opsi_a': q['opsi_a'],
            'opsi_b': q['opsi_b'],
            'opsi_c': q['opsi_c'],
            'opsi_d': q['opsi_d'],
            'jawaban_user': isAnswered ? ans : '-',
            'jawaban_user_text':
                isAnswered ? q['opsi_${ans.toLowerCase()}'] : null,
            'jawaban_benar': correctKey,
            'jawaban_benar_text': q['opsi_${correctKey.toLowerCase()}'],
            'status': isCorrect ? 'benar' : 'salah',
            'is_correct': isCorrect,
            'is_answered': isAnswered,
            'penjelasan': serverExplanations[sid],
          });
        }

        final int total = dedup.length;
        final int skorTotal = total > 0 ? ((benar / total) * 100).round() : 0;

        return http.Response(
          json.encode({
            'status': 200,
            'attempt_id': body['attempt_id'],
            'total_soal': total,
            'skor_total': skorTotal,
            'jumlah_benar': benar,
            'jumlah_salah': salah,
            'jumlah_dijawab_salah': dijawabSalah,
            'jumlah_tidak_dijawab': tidakDijawab,
            'koreksi': koreksi,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }

      return http.Response('Not found', 404);
    });
  }

  group('Quiz Correct-Answer Feedback, Permanent Locking & Result Review Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'user_id': '3'});
    });

    testWidgets(
      'Reveals correct answer on incorrect pick, permanently locks options, blocks backward navigation, and shows full review on result screen',
      (WidgetTester tester) async {
        final List<Map<String, dynamic>> checkPayloads = [];
        final List<Map<String, dynamic>> submittedPayloads = [];
        final mockClient = buildMockBackend(
          checkPayloads: checkPayloads,
          submittedPayloads: submittedPayloads,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuizPlayScreen(
                          level: 'Level 1 — Tokoh Cerita',
                          title: 'Nama Tokoh',
                          httpClient: mockClient,
                        ),
                      ),
                    );
                  },
                  child: const Text('Start'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Start'));
        await tester.pumpAndSettle();

        // Q1 visible; all 4 options selectable; no Previous button; no PageView
        expect(find.text('Soal 1 dari 3'), findsOneWidget);
        expect(find.text('Sebelumnya'), findsNothing);
        expect(find.text('Selanjutnya'), findsOneWidget);
        expect(find.byType(PageView), findsNothing);

        // 1. User selects INCORRECT option B ('Ki Ageng Paker'); correct key is A ('Kyai Danalaya')
        await tester.ensureVisible(find.text('Ki Ageng Paker'));
        await tester.tap(find.text('Ki Ageng Paker'));
        await tester.pumpAndSettle();

        // Red feedback + user option red icon + revealed correct option green icon + feedback panel with correct answer & explanation
        expect(find.text('Jawaban Salah'), findsOneWidget);
        expect(find.text('Pilihanmu: B. Ki Ageng Paker'), findsOneWidget);
        expect(find.text('Jawaban Benar: A. Kyai Danalaya'), findsOneWidget);
        expect(find.byIcon(Icons.cancel_rounded), findsNWidgets(2)); // option B + feedback header
        expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget); // revealed option A
        expect(find.text('Pembahasan:'), findsOneWidget);
        expect(find.text('Kyai Danalaya adalah perintis pembukaan Desa Donolayan.'), findsOneWidget);

        // Verify selected option card B has red border and revealed option A has green border
        final Container optionBContainer = tester.widget<Container>(
          find.ancestor(
            of: find.text('Ki Ageng Paker'),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).borderRadius == BorderRadius.circular(12),
            ),
          ),
        );
        final BoxDecoration boxB = optionBContainer.decoration as BoxDecoration;
        expect((boxB.border as Border).top.color, Colors.red);

        final Container optionAContainer = tester.widget<Container>(
          find.ancestor(
            of: find.text('Kyai Danalaya'),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).borderRadius == BorderRadius.circular(12),
            ),
          ),
        );
        final BoxDecoration boxA = optionAContainer.decoration as BoxDecoration;
        expect((boxA.border as Border).top.color, Colors.green.shade400);

        // 2. Repeated taps (including tapping revealed green option A or C or B) CANNOT change the locked answer!
        await tester.ensureVisible(find.text('Kyai Danalaya'));
        await tester.tap(find.text('Kyai Danalaya'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sunan Kalijaga'));
        await tester.tap(find.text('Sunan Kalijaga'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Ki Ageng Paker'));
        await tester.tap(find.text('Ki Ageng Paker'));
        await tester.pumpAndSettle();

        expect(checkPayloads.length, 1);
        expect(checkPayloads.single['jawaban'], 'B');
        expect(find.text('Jawaban Salah'), findsOneWidget);
        expect(find.text('Pilihanmu: B. Ki Ageng Paker'), findsOneWidget);

        // 3. Advance to Q2 via Selanjutnya -> selection state reset, options selectable, NO Sebelumnya button
        await tester.tap(find.text('Selanjutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Soal 2 dari 3'), findsOneWidget);
        expect(find.text('Sebelumnya'), findsNothing);
        expect(find.text('Jawaban Benar'), findsNothing);
        expect(find.text('Jawaban Salah'), findsNothing);

        // Select CORRECT option C ('Kabupaten Bantul') on Q2 -> green feedback & locked
        await tester.ensureVisible(find.text('Kabupaten Bantul'));
        await tester.tap(find.text('Kabupaten Bantul'));
        await tester.pumpAndSettle();

        expect(find.text('Jawaban Benar'), findsOneWidget);
        expect(find.text('Bagus! Pilihan C. Kabupaten Bantul sudah tepat.'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2)); // option C + feedback header
        // No fabricated explanation on Q2
        expect(find.text('Pembahasan:'), findsNothing);

        // Attempt to change Q2 from C to D -> permanently locked, ignored!
        await tester.ensureVisible(find.text('Kabupaten Kulon Progo'));
        await tester.tap(find.text('Kabupaten Kulon Progo'));
        await tester.pumpAndSettle();

        expect(checkPayloads.length, 2);
        expect(checkPayloads.last['jawaban'], 'C');
        expect(find.text('Jawaban Benar'), findsOneWidget);
        expect(find.text('Jawaban Salah'), findsNothing);

        // 4. Advance to final Q3 -> no Sebelumnya, displays Selesai & Kumpulkan; leave Q3 unanswered
        await tester.tap(find.text('Selanjutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Soal 3 dari 3'), findsOneWidget);
        expect(find.text('Sebelumnya'), findsNothing);
        expect(find.text('Selanjutnya'), findsNothing);
        expect(find.text('Selesai & Kumpulkan'), findsOneWidget);

        // Submit quiz
        await tester.tap(find.text('Selesai & Kumpulkan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ya, Kumpulkan'));
        await tester.pumpAndSettle();

        // 5. Verify submitted payload recorded locked answers once per question
        expect(submittedPayloads.length, 1);
        final submittedJawaban = submittedPayloads[0]['jawaban'] as List<dynamic>;
        expect(submittedJawaban, [
          {'soal_id': 101, 'jawaban': 'B'},
          {'soal_id': 102, 'jawaban': 'C'},
          {'soal_id': 103, 'jawaban': ''},
        ]);

        // 6. Verify Result Screen renders detailed review with score, statuses, user answer, correct answer & existing explanation
        expect(find.text('Hasil Kuis'), findsOneWidget);
        expect(find.text('33'), findsOneWidget);
        expect(find.text('3 Soal'), findsOneWidget);
        expect(find.text('1 Benar'), findsOneWidget);
        expect(find.text('1 Salah'), findsOneWidget);
        expect(find.text('1 Tidak Dijawab'), findsOneWidget);
        expect(find.text('Pembahasan Jawaban (3 Soal)'), findsOneWidget);

        // Card 1: Incorrect -> shows Question 1, text, red user answer B, green correct answer A, explanation
        expect(find.text('Soal 1'), findsOneWidget);
        expect(find.text('Siapakah tokoh utama dalam kisah Desa Donolayan?'), findsOneWidget);
        expect(find.text('B. Ki Ageng Paker'), findsOneWidget);
        expect(find.text('A. Kyai Danalaya'), findsOneWidget);
        expect(find.text('Kyai Danalaya adalah perintis pembukaan Desa Donolayan.'), findsOneWidget);

        // Card 2: Correct -> shows Question 2, text, green user answer C & correct answer C, no fabricated explanation
        await tester.scrollUntilVisible(find.text('Soal 2'), 200);
        expect(find.text('Soal 2'), findsOneWidget);
        expect(find.text('Di kabupaten manakah cerita Sendang Kasihan berasal?'), findsOneWidget);
        expect(find.text('C. Kabupaten Bantul'), findsNWidgets(2));

        // Card 3: Unanswered -> shows Question 3, text, Tidak dijawab & green correct answer B
        await tester.scrollUntilVisible(find.text('Soal 3'), 200);
        expect(find.text('Soal 3'), findsOneWidget);
        expect(find.text('Apa pesan moral cerita Situs Warungboto?'), findsOneWidget);
        expect(find.text('Tidak dijawab'), findsOneWidget);
        expect(find.text('B. Berbuat baik secara tulus kepada sesama'), findsOneWidget);
      },
    );

    testWidgets(
      'Rapid second tap while first check-answer request is in-flight cannot overwrite locked first choice',
      (WidgetTester tester) async {
        final Completer<http.Response> slowFirstResponse =
            Completer<http.Response>();
        final List<String> checkedOptions = [];

        final client = MockClient((http.Request request) async {
          if (request.method == 'GET' && request.url.path.endsWith('/api/quiz')) {
            return http.Response(
              json.encode({
                'status': 200,
                'attempt_id': 'att_lock_1',
                'data': [sampleQuestionsPayload.first],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }

          if (request.method == 'POST' &&
              request.url.path.endsWith('/api/quiz/check-answer')) {
            final body = json.decode(request.body) as Map<String, dynamic>;
            checkedOptions.add(body['jawaban'].toString());
            return slowFirstResponse.future;
          }

          return http.Response('Not found', 404);
        });

        await tester.pumpWidget(
          MaterialApp(
            home: QuizPlayScreen(
              level: 'Level 1 — Tokoh Cerita',
              title: 'Nama Tokoh',
              httpClient: client,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap wrong B while request is still in-flight, then immediately tap A
        await tester.tap(find.text('Ki Ageng Paker'));
        await tester.pump();
        await tester.tap(find.text('Kyai Danalaya'));
        await tester.pump();

        // Second tap blocked immediately at UI level
        expect(checkedOptions, ['B']);

        // Complete first check response -> displays Jawaban Salah + Jawaban Benar A
        slowFirstResponse.complete(
          http.Response(
            json.encode({
              'status': 200,
              'soal_id': 101,
              'jawaban_user': 'B',
              'jawaban_benar': 'A',
              'jawaban_benar_text': 'Kyai Danalaya',
              'is_correct': false,
              'hasil': 'salah',
            }),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Jawaban Salah'), findsOneWidget);
        expect(find.text('Pilihanmu: B. Ki Ageng Paker'), findsOneWidget);
        expect(find.text('Jawaban Benar: A. Kyai Danalaya'), findsOneWidget);
      },
    );

    testWidgets(
      'QuizResultScreen displays full detailed review for standalone resultData',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: QuizResultScreen(
              resultData: {
                'skor_total': 50,
                'jumlah_benar': 1,
                'jumlah_salah': 1,
                'koreksi': [
                  {
                    'nomor': 1,
                    'soal_id': 10,
                    'pertanyaan': 'Tokoh utama Desa Donolayan?',
                    'jawaban_user': 'A',
                    'jawaban_user_text': 'Kyai Danalaya',
                    'jawaban_benar': 'A',
                    'jawaban_benar_text': 'Kyai Danalaya',
                    'status': 'benar',
                    'is_correct': true,
                    'is_answered': true,
                    'penjelasan': null,
                  },
                  {
                    'nomor': 2,
                    'soal_id': 11,
                    'pertanyaan': 'Asal daerah cerita?',
                    'jawaban_user': 'C',
                    'jawaban_user_text': 'Kabupaten Gunungkidul',
                    'jawaban_benar': 'D',
                    'jawaban_benar_text': 'Kabupaten Kulon Progo',
                    'status': 'salah',
                    'is_correct': false,
                    'is_answered': true,
                    'penjelasan': 'Cerita ini berasal dari Kulon Progo.',
                  },
                ],
              },
            ),
          ),
        );

        expect(find.text('50'), findsOneWidget);
        expect(find.text('2 Soal'), findsOneWidget);
        expect(find.text('1 Benar'), findsOneWidget);
        expect(find.text('1 Salah'), findsOneWidget);

        expect(find.text('Soal 1'), findsOneWidget);
        expect(find.text('Tokoh utama Desa Donolayan?'), findsOneWidget);
        expect(find.text('A. Kyai Danalaya'), findsNWidgets(2));

        await tester.scrollUntilVisible(find.text('Soal 2'), 200);
        expect(find.text('Soal 2'), findsOneWidget);
        expect(find.text('Asal daerah cerita?'), findsOneWidget);
        expect(find.text('C. Kabupaten Gunungkidul'), findsOneWidget);
        expect(find.text('D. Kabupaten Kulon Progo'), findsOneWidget);
        expect(find.text('Cerita ini berasal dari Kulon Progo.'), findsOneWidget);
      },
    );

    testWidgets(
      'Check-answer transient failure keeps answer locked and allows retrying check without unlocking',
      (WidgetTester tester) async {
        bool shouldFailCheck = true;
        final List<String> checkedOptions = [];

        final flakyClient = MockClient((http.Request request) async {
          if (request.method == 'GET' && request.url.path.endsWith('/api/quiz')) {
            return http.Response(
              json.encode({
                'status': 200,
                'attempt_id': 'att_flaky_1',
                'data': [sampleQuestionsPayload.first],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }

          if (request.method == 'POST' &&
              request.url.path.endsWith('/api/quiz/check-answer')) {
            final body = json.decode(request.body) as Map<String, dynamic>;
            checkedOptions.add(body['jawaban'].toString());
            if (shouldFailCheck) {
              return http.Response('Internal Server Error', 500);
            }
            return http.Response(
              json.encode({
                'status': 200,
                'soal_id': 101,
                'jawaban_user': 'B',
                'jawaban_benar': 'A',
                'jawaban_benar_text': 'Kyai Danalaya',
                'is_correct': false,
                'hasil': 'salah',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }

          if (request.method == 'POST' &&
              request.url.path.endsWith('/api/quiz/submit')) {
            return http.Response(
              json.encode({
                'status': 200,
                'skor_total': 0,
                'jumlah_benar': 0,
                'jumlah_salah': 1,
                'koreksi': [
                  {
                    'nomor': 1,
                    'soal_id': 101,
                    'pertanyaan': sampleQuestionsPayload.first['pertanyaan'],
                    'jawaban_user': 'B',
                    'jawaban_user_text': 'Ki Ageng Paker',
                    'jawaban_benar': 'A',
                    'jawaban_benar_text': 'Kyai Danalaya',
                    'status': 'salah',
                    'is_correct': false,
                    'is_answered': true,
                  }
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }

          return http.Response('Not found', 404);
        });

        await tester.pumpWidget(
          MaterialApp(
            home: QuizPlayScreen(
              level: 'Level 1 — Tokoh Cerita',
              title: 'Nama Tokoh',
              httpClient: flakyClient,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap B -> check fails -> still locked; tapping A does nothing
        await tester.tap(find.text('Ki Ageng Paker'));
        await tester.pumpAndSettle();
        expect(find.text('Coba Periksa Lagi'), findsOneWidget);

        await tester.tap(find.text('Kyai Danalaya'));
        await tester.pumpAndSettle();
        expect(checkedOptions, ['B']);

        // Retry after server recovers -> shows Jawaban Salah + Jawaban Benar A
        shouldFailCheck = false;
        await tester.ensureVisible(find.text('Coba Periksa Lagi'));
        await tester.tap(find.text('Coba Periksa Lagi'));
        await tester.pumpAndSettle();

        expect(checkedOptions, ['B', 'B']);
        expect(find.text('Jawaban Salah'), findsOneWidget);
        expect(find.text('Jawaban Benar: A. Kyai Danalaya'), findsOneWidget);

        // Submit cleanly
        await tester.tap(find.text('Selesai & Kumpulkan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ya, Kumpulkan'));
        await tester.pumpAndSettle();

        expect(find.text('Hasil Kuis'), findsOneWidget);
        expect(find.text('0'), findsOneWidget);
        expect(find.text('B. Ki Ageng Paker'), findsOneWidget);
        expect(find.text('A. Kyai Danalaya'), findsOneWidget);
      },
    );
  });
}

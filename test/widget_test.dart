// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadwalin/screens/ai_assistant_screen.dart';
import 'package:jadwalin/widgets/open_scan_schedule_button.dart';

void main() {
  testWidgets('tombol scan membuka halaman tujuan', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenScanScheduleButton(
            destinationBuilder: (_) => const Scaffold(
              body: Center(child: Text('Halaman scan terbuka')),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(OpenScanScheduleButton.buttonKey));
    await tester.pumpAndSettle();

    expect(find.text('Halaman scan terbuka'), findsOneWidget);
  });

  testWidgets('chat berhenti memuat saat layanan AI tidak merespons', (
    tester,
  ) async {
    final neverCompletes = Completer<String>();

    await tester.pumpWidget(
      MaterialApp(home: AiAssistantScreen(askAi: (_) => neverCompletes.future)),
    );

    await tester.enterText(find.byType(TextField), 'Apa itu fotosintesis?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(find.text('JADWALIN AI sedang mengetik jawaban...'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
    await tester.pump();

    expect(find.text('Koneksi ke AI terlalu lama.'), findsOneWidget);
    expect(find.text('JADWALIN AI sedang mengetik jawaban...'), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:debarcode/main.dart';
import 'package:debarcode/services/api_service.dart';

void main() {
  testWidgets('Debarcode app smoke test and back button navigation', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const DebarcodeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Pastikan judul dan tab utama muncul
    expect(find.text('Debarcode'), findsOneWidget);
    expect(find.text('Buat Barcode'), findsOneWidget);
    expect(find.text('Tersimpan'), findsOneWidget);
    expect(find.text('Panduan'), findsOneWidget);

    // Pindah ke tab "Tersimpan"
    await tester.tap(find.text('Tersimpan'));
    await tester.pumpAndSettle();

    // Verifikasi berada di tab Tersimpan
    expect(find.text('Belum Ada Barcode Tersimpan'), findsOneWidget);

    // Simulasikan tombol kembali di ponsel
    final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
    await widgetsAppState.didPopRoute();
    await tester.pumpAndSettle();

    // Pastikan sekarang kembali ke tab utama "Buat Barcode", bukan menutup aplikasi
    expect(find.text('Ubah Berkas Menjadi Barcode'), findsOneWidget);
  });

  test('ApiService image detection and compression helper tests', () {
    expect(ApiService.isImageFile('foto.jpg'), isTrue);
    expect(ApiService.isImageFile('foto.jpeg'), isTrue);
    expect(ApiService.isImageFile('gambar.PNG'), isTrue);
    expect(ApiService.isImageFile('dokumen.pdf'), isFalse);
    expect(ApiService.isImageFile('laporan.docx'), isFalse);
    expect(ApiService.isImageFile('slide.pptx'), isFalse);
  });

  test('ApiService worker config loader handles local config gracefully', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final workerUrl = await ApiService.getCloudflareWorkerUrl();
    expect(workerUrl, isA<String>());
    if (workerUrl.isNotEmpty) {
      expect(workerUrl.startsWith('https://'), isTrue);
    }
  });
}

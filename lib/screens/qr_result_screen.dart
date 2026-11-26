import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/history_item.dart';
import '../theme/app_theme.dart';

class QrResultScreen extends StatefulWidget {
  final HistoryItem item;

  const QrResultScreen({super.key, required this.item});

  @override
  State<QrResultScreen> createState() => _QrResultScreenState();
}

class _QrResultScreenState extends State<QrResultScreen> {
  // Key khusus yang hanya membungkus matriks QR Code murni
  final GlobalKey _pureQrKey = GlobalKey();

  late TextEditingController _labelController;
  bool _isSaving = false;

  // Pilihan Kustomisasi QR
  Color _selectedColor = AppTheme.textPrimary;
  QrEyeShape _selectedEyeShape = QrEyeShape.square;
  QrDataModuleShape _selectedDataShape = QrDataModuleShape.square;

  final List<Map<String, dynamic>> _colorOptions = [
    {'name': 'Charcoal', 'color': const Color(0xFF121212)},
    {'name': 'IM3 Crimson', 'color': const Color(0xFFED1C24)},
    {'name': 'Amber Gold', 'color': const Color(0xFFD97706)},
    {'name': 'Forest Pine', 'color': const Color(0xFF1E5E4B)},
    {'name': 'Navy Blue', 'color': const Color(0xFF1B3B6F)},
  ];

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(
      text: widget.item.customLabel ?? '',
    );
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  /// Menangkap HANYA matriks QR code murni dengan resolusi tinggi
  Future<Uint8List?> _capturePureQrPng() async {
    try {
      final boundary =
          _pureQrKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return null;
      // Rasio 4.0 menghasilkan gambar PNG yang sangat tajam dan jernih
      final image = await boundary.toImage(pixelRatio: 4.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('Gagal merender gambar QR: $e');
      return null;
    }
  }

  /// Menyimpan HANYA gambar QR code murni langsung ke Galeri Foto ponsel
  Future<void> _saveToGallery() async {
    setState(() => _isSaving = true);
    try {
      final pngBytes = await _capturePureQrPng();
      if (pngBytes == null) {
        throw Exception('Gagal membuat gambar QR.');
      }

      if (kIsWeb) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Gambar QR berhasil disiapkan. Klik kanan untuk menyimpan.',
              ),
            ),
          );
        }
      } else {
        // Simpan langsung ke Galeri (Pictures) menggunakan Gal
        final fileName = 'QR_${DateTime.now().millisecondsSinceEpoch}';
        await Gal.putImageBytes(pngBytes, name: fileName);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.success,
              content: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: Colors.white,
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Gambar QR murni berhasil disimpan ke Galeri ponsel!',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Gal error: $e, mencoba fallback temporary...');
      // Fallback penyimpanan sementara jika izin ditolak
      try {
        final pngBytes = await _capturePureQrPng();
        if (pngBytes != null && !kIsWeb) {
          final tempDir = await getTemporaryDirectory();
          final file = File(
            '${tempDir.path}/QR_${DateTime.now().millisecondsSinceEpoch}.png',
          );
          await file.writeAsBytes(pngBytes);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Tersimpan di unduhan: ${file.path}'),
                action: SnackBarAction(
                  label: 'Bagikan',
                  textColor: Colors.white,
                  onPressed: () => _shareQr(file.path),
                ),
              ),
            );
          }
        }
      } catch (err) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Kendala penyimpanan: $e'),
              backgroundColor: AppTheme.error,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _shareQr([String? filePath]) async {
    try {
      final textToShare =
          'Akses berkas: ${widget.item.title}\nTautan: ${widget.item.resultUrl}';

      if (!kIsWeb && filePath != null && File(filePath).existsSync()) {
        await SharePlus.instance.share(
          ShareParams(
            text: textToShare,
            subject: 'QR Code: ${widget.item.title}',
            files: [XFile(filePath)],
          ),
        );
      } else {
        final bytes = await _capturePureQrPng();
        if (bytes != null && !kIsWeb) {
          final tempDir = await getTemporaryDirectory();
          final file = File('${tempDir.path}/debarcode_share.png');
          await file.writeAsBytes(bytes);
          await SharePlus.instance.share(
            ShareParams(
              text: textToShare,
              subject: 'QR Code: ${widget.item.title}',
              files: [XFile(file.path)],
            ),
          );
        } else {
          await SharePlus.instance.share(
            ShareParams(
              text: textToShare,
              subject: 'QR Code: ${widget.item.title}',
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal membagikan: $e')));
      }
    }
  }

  Future<void> _copyUrl() async {
    await Clipboard.setData(ClipboardData(text: widget.item.resultUrl));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan berhasil disalin ke papan klip.')),
      );
    }
  }

  Future<void> _openUrl() async {
    final uri = Uri.tryParse(widget.item.resultUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka tautan.')),
        );
      }
    }
  }

  String _getTypeLabel(String type) {
    switch (type) {
      case 'pdf':
        return 'Berkas PDF';
      case 'image':
        return 'Berkas Foto';
      case 'batch_images':
        return 'Kumpulan Foto';
      case 'document':
        return 'Dokumen Word';
      case 'ppt':
        return 'Presentasi PPT';
      case 'link':
      default:
        return 'Tautan Ringkas';
    }
  }

  @override
  Widget build(BuildContext context) {
    final typeLabel = _getTypeLabel(widget.item.type);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hasil Barcode & QR'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Bagikan QR',
            onPressed: () => _shareQr(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tampilan Layar Pratinjau
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.border, width: 1),
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Badge Tipe Berkas
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      typeLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Judul Berkas
                  Text(
                    widget.item.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 20),

                  // Wadah Murni QR Code (HANYA BAGIAN INI YANG DIUNDUH KE GALERI)
                  Center(
                    child: RepaintBoundary(
                      key: _pureQrKey,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.border, width: 1),
                        ),
                        child: QrImageView(
                          data: widget.item.resultUrl,
                          version: QrVersions.auto,
                          size: 220,
                          gapless: true,
                          errorCorrectionLevel: QrErrorCorrectLevel.M,
                          eyeStyle: QrEyeStyle(
                            eyeShape: _selectedEyeShape,
                            color: _selectedColor,
                          ),
                          dataModuleStyle: QrDataModuleStyle(
                            dataModuleShape: _selectedDataShape,
                            color: _selectedColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_labelController.text.trim().isNotEmpty)
                    Text(
                      _labelController.text.trim(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                      ),
                    )
                  else
                    const Text(
                      'Pindai kamera untuk membuka berkas',
                      style: TextStyle(fontSize: 12, color: AppTheme.textHint),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // KARTU KUSTOMISASI WARNA & MODEL QR
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kustomisasi Tampilan QR',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Pilihan Warna
                    const Text(
                      'Pilihan Warna Barcode:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _colorOptions.map((opt) {
                        final Color c = opt['color'] as Color;
                        final bool isSelected = _selectedColor == c;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedColor = c),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? AppTheme.primary
                                    : Colors.transparent,
                                width: 3,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: c.withValues(alpha: 0.3),
                                        blurRadius: 6,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: isSelected
                                ? const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 20,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Pilihan Model Bentuk
                    const Text(
                      'Bentuk Sudut & Titik:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Kotak Klasik'),
                            selected:
                                _selectedEyeShape == QrEyeShape.square &&
                                _selectedDataShape == QrDataModuleShape.square,
                            selectedColor: AppTheme.accentContainer,
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _selectedEyeShape = QrEyeShape.square;
                                  _selectedDataShape = QrDataModuleShape.square;
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Titik Bulat'),
                            selected:
                                _selectedEyeShape == QrEyeShape.circle &&
                                _selectedDataShape == QrDataModuleShape.circle,
                            selectedColor: AppTheme.accentContainer,
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _selectedEyeShape = QrEyeShape.circle;
                                  _selectedDataShape = QrDataModuleShape.circle;
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Keterangan Label Opsional
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Teks Keterangan di Layar',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _labelController,
                      decoration: const InputDecoration(
                        hintText: 'Contoh: Scan untuk Tugas / Absensi',
                        isDense: true,
                      ),
                      onChanged: (val) => setState(() {}),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Detail Tautan
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tautan Langsung:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      widget.item.resultUrl,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.copy_outlined, size: 18),
                            label: const Text('Salin Link'),
                            onPressed: _copyUrl,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.open_in_new, size: 18),
                            label: const Text('Buka Link'),
                            onPressed: _openUrl,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Tombol Simpan ke Galeri
            ElevatedButton.icon(
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.photo_library_outlined),
              label: Text(
                _isSaving
                    ? 'Menyimpan ke Galeri...'
                    : 'Simpan Gambar QR ke Galeri (Murni QR)',
              ),
              onPressed: _isSaving ? null : _saveToGallery,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.share_outlined),
              label: const Text('Bagikan ke WhatsApp / Lainnya'),
              onPressed: () => _shareQr(),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

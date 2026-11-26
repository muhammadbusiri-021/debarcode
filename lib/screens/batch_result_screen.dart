import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/history_item.dart';
import '../theme/app_theme.dart';
import 'qr_result_screen.dart';

class BatchResultScreen extends StatefulWidget {
  final List<String> fileNames;
  final List<String> uploadedUrls;

  const BatchResultScreen({
    super.key,
    required this.fileNames,
    required this.uploadedUrls,
  });

  @override
  State<BatchResultScreen> createState() => _BatchResultScreenState();
}

class _BatchResultScreenState extends State<BatchResultScreen> {
  int _selectedIndex = 0;

  void _copyAllLinks() {
    final buffer = StringBuffer();
    for (int i = 0; i < widget.uploadedUrls.length; i++) {
      final name = i < widget.fileNames.length ? widget.fileNames[i] : 'Foto ${i + 1}';
      buffer.writeln('${i + 1}. $name: ${widget.uploadedUrls[i]}');
    }
    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.uploadedUrls.length} tautan disalin ke papan klip.'),
      ),
    );
  }

  void _shareAll() {
    final buffer = StringBuffer();
    buffer.writeln('Kumpulan Tautan Foto (${widget.uploadedUrls.length} berkas):');
    for (int i = 0; i < widget.uploadedUrls.length; i++) {
      final name = i < widget.fileNames.length ? widget.fileNames[i] : 'Foto ${i + 1}';
      buffer.writeln('${i + 1}. $name: ${widget.uploadedUrls[i]}');
    }
    SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: 'Daftar Barcode Foto',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.uploadedUrls.length;
    final currentUrl = widget.uploadedUrls[_selectedIndex];
    final currentName = _selectedIndex < widget.fileNames.length
        ? widget.fileNames[_selectedIndex]
        : 'Foto ${_selectedIndex + 1}';

    return Scaffold(
      appBar: AppBar(
        title: Text('Hasil Kumpulan Foto ($total Berkas)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_all_outlined),
            tooltip: 'Salin Semua Link',
            onPressed: _copyAllLinks,
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Bagikan Semua',
            onPressed: _shareAll,
          ),
        ],
      ),
      body: Column(
        children: [
          // Navigasi Pilihan Foto
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(bottom: BorderSide(color: AppTheme.border)),
            ),
            child: SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: total,
                itemBuilder: (context, index) {
                  final isSelected = index == _selectedIndex;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('Foto ${index + 1}'),
                      selected: isSelected,
                      selectedColor: AppTheme.accentContainer,
                      labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                      ),
                      side: BorderSide(
                        color: isSelected ? AppTheme.primary : AppTheme.border,
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          setState(() => _selectedIndex = index);
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          ),

          // Tampilan QR Terpilih
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  currentName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${_selectedIndex + 1} dari $total',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: QrImageView(
                              data: currentUrl,
                              version: QrVersions.auto,
                              size: 200,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: AppTheme.textPrimary,
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SelectableText(
                            currentUrl,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.fullscreen_outlined),
                    label: const Text('Buka Layar Penuh & Simpan Gambar'),
                    onPressed: () {
                      final item = HistoryItem(
                        id: 'batch_${DateTime.now().millisecondsSinceEpoch}_$_selectedIndex',
                        title: currentName,
                        type: 'image',
                        originalUrlOrName: currentName,
                        resultUrl: currentUrl,
                        createdAt: DateTime.now().toIso8601String(),
                      );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => QrResultScreen(item: item),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('Salin Link Ini'),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: currentUrl));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Tautan foto disalin.')),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('Uji Buka'),
                          onPressed: () async {
                            final uri = Uri.tryParse(currentUrl);
                            if (uri != null && await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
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
        ],
      ),
    );
  }
}

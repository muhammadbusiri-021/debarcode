import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/history_item.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'batch_result_screen.dart';
import 'qr_result_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTabIndex = 0;

  // State Input Tautan
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _slugController = TextEditingController();
  bool _isShortening = false;
  String? _urlError;
  HistoryItem? _recentShortenedLink;

  // State Pemilihan Berkas Tunggal
  PlatformFile? _selectedFile;
  String _selectedFileType = 'pdf'; // 'pdf', 'image', 'document', 'ppt'
  bool _isUploadingFile = false;
  String _uploadStatusText = '';

  // Mode Cepat Gambar & Status
  bool _fastImageMode = true;
  String _batchUploadStatus = '';

  // State Pemilihan Berkas Banyak (Batch)
  List<PlatformFile> _selectedBatchFiles = [];
  bool _isUploadingBatch = false;
  int _batchUploadCurrent = 0;
  int _batchUploadTotal = 0;

  // State Riwayat
  List<HistoryItem> _historyItems = [];
  bool _isLoadingHistory = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _slugController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoadingHistory = true);
    final items = await StorageService.getHistory();
    if (mounted) {
      setState(() {
        _historyItems = items;
        _isLoadingHistory = false;
      });
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _pickFile(String type) async {
    try {
      List<String>? extensions;
      FileType fileType = FileType.custom;

      switch (type) {
        case 'pdf':
          extensions = ['pdf'];
          break;
        case 'image':
          fileType = FileType.image;
          break;
        case 'document':
          extensions = ['doc', 'docx', 'txt', 'rtf'];
          break;
        case 'ppt':
          extensions = ['ppt', 'pptx'];
          break;
      }

      final result = await FilePicker.pickFiles(
        type: fileType,
        allowedExtensions: extensions,
      );

      if (result.isNotEmpty) {
        setState(() {
          _selectedFile = result.first;
          _selectedFileType = type;
          _selectedBatchFiles = []; // reset batch
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memilih berkas: $e')));
      }
    }
  }

  Future<void> _pickBatchImages() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.image);

      if (result.isNotEmpty) {
        setState(() {
          _selectedBatchFiles = result;
          _selectedFile = null; // reset single
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memilih foto: $e')));
      }
    }
  }

  Future<void> _uploadAndGenerateSingleQr() async {
    if (_selectedFile == null) return;

    final isImg = ApiService.isImageFile(_selectedFile!.name);
    setState(() {
      _isUploadingFile = true;
      _uploadStatusText = (_fastImageMode && isImg)
          ? 'Mengoptimalkan foto...'
          : 'Sedang mengunggah berkas...';
    });

    try {
      final url = await ApiService.uploadFile(
        _selectedFile!,
        fastMode: _fastImageMode,
        onStatusChange: (status) {
          if (mounted) {
            setState(() => _uploadStatusText = status);
          }
        },
      );

      final item = HistoryItem(
        id: 'file_${DateTime.now().millisecondsSinceEpoch}',
        title: _selectedFile!.name,
        type: _selectedFileType,
        originalUrlOrName: _selectedFile!.name,
        resultUrl: url,
        createdAt: DateTime.now().toIso8601String(),
        customLabel: 'Scan untuk akses ${_selectedFile!.name}',
      );

      await StorageService.saveItem(item);
      await _loadHistory();

      if (mounted) {
        setState(() {
          _selectedFile = null;
          _isUploadingFile = false;
        });

        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => QrResultScreen(item: item)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingFile = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Kendala: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<void> _uploadAndGenerateBatch() async {
    if (_selectedBatchFiles.isEmpty) return;

    setState(() {
      _isUploadingBatch = true;
      _batchUploadCurrent = 0;
      _batchUploadTotal = _selectedBatchFiles.length;
      _batchUploadStatus = 'Memulai proses...';
    });

    try {
      final names = _selectedBatchFiles.map((f) => f.name).toList();
      final urls = await ApiService.uploadMultipleImages(
        _selectedBatchFiles,
        fastMode: _fastImageMode,
        onProgress: (current, total, name, status) {
          if (mounted) {
            setState(() {
              _batchUploadCurrent = current;
              _batchUploadTotal = total;
              _batchUploadStatus = status;
            });
          }
        },
      );

      // Simpan riwayat
      for (int i = 0; i < urls.length; i++) {
        final item = HistoryItem(
          id: 'batch_${DateTime.now().millisecondsSinceEpoch}_$i',
          title: names[i],
          type: 'image',
          originalUrlOrName: names[i],
          resultUrl: urls[i],
          createdAt: DateTime.now().toIso8601String(),
        );
        await StorageService.saveItem(item);
      }
      await _loadHistory();

      if (mounted) {
        setState(() {
          _selectedBatchFiles = [];
          _isUploadingBatch = false;
        });

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                BatchResultScreen(fileNames: names, uploadedUrls: urls),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingBatch = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Kendala: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<void> _shortenLinkOnly() async {
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      setState(() => _urlError = 'Silakan masukkan tautan terlebih dahulu.');
      return;
    }

    setState(() {
      _urlError = null;
      _isShortening = true;
    });

    try {
      final shortUrl = await ApiService.shortenLink(
        rawUrl,
        customSlug: _slugController.text.trim().isNotEmpty
            ? _slugController.text.trim()
            : null,
      );

      final item = HistoryItem(
        id: 'link_${DateTime.now().millisecondsSinceEpoch}',
        title: _slugController.text.trim().isNotEmpty
            ? 'Tautan: ${_slugController.text.trim()}'
            : 'Tautan Ringkas',
        type: 'link',
        originalUrlOrName: rawUrl,
        resultUrl: shortUrl,
        createdAt: DateTime.now().toIso8601String(),
        customLabel: 'Scan untuk Buka Tautan',
      );

      await StorageService.saveItem(item);
      await _loadHistory();

      if (mounted) {
        setState(() {
          _isShortening = false;
          _recentShortenedLink = item;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text(
              'Tautan berhasil dipendekkan! Anda bisa salin atau buatkan barcode.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isShortening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Kendala: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null && data!.text!.isNotEmpty) {
      setState(() {
        _urlController.text = data.text!.trim();
        _urlError = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Navigasi Tombol Kembali: Jika sedang di tab Tersimpan/Panduan, kembali ke Beranda dulu
    return PopScope(
      canPop: _currentTabIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_currentTabIndex != 0) {
          setState(() => _currentTabIndex = 0);
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            // Header Bergaya myIM3 (Kuning Khas dengan Sapaan Hangat)
            _buildMyIm3Header(),

            // Konten Tab
            Expanded(
              child: IndexedStack(
                index: _currentTabIndex,
                children: [
                  _buildCreateTab(),
                  _buildHistoryTab(),
                  _buildGuideTab(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.border, width: 1)),
          ),
          child: NavigationBar(
            selectedIndex: _currentTabIndex,
            backgroundColor: Colors.white,
            indicatorColor: AppTheme.primary,
            elevation: 0,
            onDestinationSelected: (index) {
              setState(() => _currentTabIndex = index);
              if (index == 1) _loadHistory();
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(
                  Icons.add_circle_outline,
                  color: AppTheme.textSecondary,
                ),
                selectedIcon: Icon(
                  Icons.add_circle,
                  color: AppTheme.textPrimary,
                ),
                label: 'Buat Barcode',
              ),
              NavigationDestination(
                icon: Icon(
                  Icons.folder_outlined,
                  color: AppTheme.textSecondary,
                ),
                selectedIcon: Icon(Icons.folder, color: AppTheme.textPrimary),
                label: 'Tersimpan',
              ),
              NavigationDestination(
                icon: Icon(Icons.info_outline, color: AppTheme.textSecondary),
                selectedIcon: Icon(Icons.info, color: AppTheme.textPrimary),
                label: 'Panduan',
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Header Kuning Ikonik Khas myIM3
  Widget _buildMyIm3Header() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 14,
        20,
        18,
      ),
      decoration: const BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/images/app_logo.png',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.qr_code_2,
                    color: AppTheme.textPrimary,
                    size: 26,
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Debarcode',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Bebas Iklan • Mesin Tautan Pribadi',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF4A4400),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.accentRed,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'GRATIS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // TAB 1: Buat Barcode & Link
  Widget _buildCreateTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // BAGIAN 1: Berkas ke Barcode
          const Text(
            'Ubah Berkas Menjadi Barcode',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pilih berkas dari ponsel. Otomatis dibuatkan tautan dan dicetak jadi QR Code siap pindai.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 16),

          // Pilihan Tipe Berkas (Quick Action Grid myIM3 Style)
          Row(
            children: [
              Expanded(
                child: _buildIm3ActionCard(
                  title: 'Berkas PDF',
                  subtitle: '.pdf',
                  icon: Icons.picture_as_pdf_outlined,
                  iconColor: AppTheme.accentRed,
                  iconBgColor: AppTheme.accentRedLight,
                  onTap: () => _pickFile('pdf'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildIm3ActionCard(
                  title: 'Foto (Batch)',
                  subtitle: 'Hingga 10+ foto',
                  icon: Icons.photo_library_outlined,
                  iconColor: const Color(0xFFD97706),
                  iconBgColor: const Color(0xFFFEF3C7),
                  onTap: _pickBatchImages,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildIm3ActionCard(
                  title: 'Dokumen Word',
                  subtitle: '.docx, .doc',
                  icon: Icons.description_outlined,
                  iconColor: const Color(0xFF2563EB),
                  iconBgColor: const Color(0xFFDBEAFE),
                  onTap: () => _pickFile('document'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildIm3ActionCard(
                  title: 'Presentasi PPT',
                  subtitle: '.pptx, .ppt',
                  icon: Icons.slideshow_outlined,
                  iconColor: const Color(0xFFEA580C),
                  iconBgColor: const Color(0xFFFFEDD5),
                  onTap: () => _pickFile('ppt'),
                ),
              ),
            ],
          ),

          // Tampilan Berkas Tunggal Terpilih
          if (_selectedFile != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primary, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceVariant,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.attach_file,
                          color: AppTheme.textPrimary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _selectedFile!.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _selectedFile = null),
                        tooltip: 'Batalkan Berkas',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ukuran: ${_formatFileSize(_selectedFile!.lengthSync() ?? 0)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  if (ApiService.isImageFile(_selectedFile!.name))
                    _buildFastModeSwitch(),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    icon: _isUploadingFile
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: AppTheme.textPrimary,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.qr_code_2),
                    label: Text(
                      _isUploadingFile
                          ? _uploadStatusText
                          : 'Buat Barcode QR dari Berkas Ini',
                    ),
                    onPressed: _isUploadingFile
                        ? null
                        : _uploadAndGenerateSingleQr,
                  ),
                ],
              ),
            ),
          ],

          // Tampilan Kumpulan Foto Terpilih (Batch)
          if (_selectedBatchFiles.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primary, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_selectedBatchFiles.length} Foto Dipilih',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () =>
                            setState(() => _selectedBatchFiles = []),
                        tooltip: 'Batalkan Semua',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Seluruh foto akan diunggah dan dibuatkan barcode masing-masing dalam satu daftar rapi.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  _buildFastModeSwitch(),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    icon: _isUploadingBatch
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: AppTheme.textPrimary,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.photo_library),
                    label: Text(
                      _isUploadingBatch
                          ? (_batchUploadStatus.isNotEmpty
                              ? '$_batchUploadStatus ($_batchUploadCurrent/$_batchUploadTotal)'
                              : 'Mengunggah ($_batchUploadCurrent/$_batchUploadTotal)...')
                          : 'Unggah ${_selectedBatchFiles.length} Foto & Buat Barcode',
                    ),
                    onPressed: _isUploadingBatch
                        ? null
                        : _uploadAndGenerateBatch,
                  ),
                ],
              ),
            ),
          ],

          const Divider(height: 40),

          // BAGIAN 2: Tautan Panjang ke Pendek & Opsi QR
          const Text(
            'Pendekkan Tautan & Buat Barcode',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ubah link Google Form atau link panjang menjadi tautan ringkas. Anda bisa langsung menyalinnya atau mencetaknya jadi barcode.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 16),

          // Jika tautan baru saja dipendekkan, tampilkan kartu hasil
          if (_recentShortenedLink != null) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primary, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Tautan Ringkas Siap Dipakai',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: 'Tutup Kartu',
                        onPressed: () =>
                            setState(() => _recentShortenedLink = null),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SelectableText(
                    _recentShortenedLink!.resultUrl,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Asli: ${_recentShortenedLink!.originalUrlOrName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 16),

                  // Tombol Salin dan Uji Buka
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('Salin Link'),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(
                                text: _recentShortenedLink!.resultUrl,
                              ),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Tautan berhasil disalin!'),
                              ),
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
                            final uri = Uri.tryParse(
                              _recentShortenedLink!.resultUrl,
                            );
                            if (uri != null && await canLaunchUrl(uri)) {
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Tombol Opsi Buat QR
                  ElevatedButton.icon(
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Jadikan Barcode QR dari Link Ini'),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              QrResultScreen(item: _recentShortenedLink!),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Pendekkan Tautan Lain'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                      ),
                      onPressed: () {
                        setState(() {
                          _recentShortenedLink = null;
                          _urlController.clear();
                          _slugController.clear();
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Input URL Panjang
            TextField(
              controller: _urlController,
              decoration: InputDecoration(
                labelText: 'Tautan Asli (URL Panjang)',
                hintText: 'https://docs.google.com/forms/...',
                errorText: _urlError,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.content_paste, size: 20),
                  tooltip: 'Tempel dari papan klip',
                  onPressed: _pasteFromClipboard,
                ),
              ),
              keyboardType: TextInputType.url,
              onChanged: (val) {
                if (_urlError != null) setState(() => _urlError = null);
              },
            ),
            const SizedBox(height: 12),

            // Input Alias Kustom (Opsional)
            TextField(
              controller: _slugController,
              decoration: const InputDecoration(
                labelText: 'Nama Tautan Kustom / Alias (Opsional)',
                hintText: 'Contoh: absen-harian atau form-mbak',
                helperText:
                    'Bisa dikosongkan jika ingin dibuatkan nama acak otomatis.',
              ),
            ),
            const SizedBox(height: 16),

            // Tombol Pendekkan Tautan Saja
            ElevatedButton.icon(
              icon: _isShortening
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: AppTheme.textPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.link),
              label: Text(
                _isShortening ? 'Memproses Tautan...' : 'Pendekkan Tautan Saja',
              ),
              onPressed: _isShortening ? null : _shortenLinkOnly,
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildIm3ActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TAB 2: Riwayat Barcode Tersimpan
  Widget _buildHistoryTab() {
    if (_isLoadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_historyItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.qr_code_2,
                  size: 48,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Belum Ada Barcode Tersimpan',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Setiap berkas atau tautan yang diubah menjadi barcode akan otomatis disimpan di sini agar mudah dibuka kembali tanpa internet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total: ${_historyItems.length} Barcode',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Hapus Semua'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.accentRed,
                ),
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Hapus Semua Riwayat?'),
                      content: const Text(
                        'Semua daftar barcode yang tersimpan di ponsel ini akan dibersihkan.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Batal'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.accentRed,
                          ),
                          child: const Text('Hapus'),
                        ),
                      ],
                    ),
                  );

                  if (confirmed == true) {
                    await StorageService.clearHistory();
                    await _loadHistory();
                  }
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            itemCount: _historyItems.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final item = _historyItems[index];
              return InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => QrResultScreen(item: item),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceVariant,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.qr_code,
                          color: AppTheme.textPrimary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.resultUrl,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: AppTheme.textHint,
                        ),
                        tooltip: 'Hapus Item',
                        onPressed: () async {
                          await StorageService.deleteItem(item.id);
                          await _loadHistory();
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // TAB 3: Panduan & Informasi
  Widget _buildGuideTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Panduan Penggunaan',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 14),
          _buildGuideItem(
            icon: Icons.flash_on_outlined,
            title: 'Bebas Iklan & Biaya Tersembunyi',
            description:
                'Aplikasi ini dirancang murni sebagai alat bantu tanpa iklan pop-up dan tanpa jebakan langganan berbayar saat mengunduh gambar QR.',
          ),
          const SizedBox(height: 12),
          _buildGuideItem(
            icon: Icons.document_scanner_outlined,
            title: 'Bagaimana Cara Orang Lain Membuka Berkas?',
            description:
                'Orang lain cukup membuka kamera bawaan ponsel atau Google Lens, lalu mengarahkan kamera ke gambar QR. Tautan berkas akan otomatis muncul di layar mereka.',
          ),
          const SizedBox(height: 12),
          _buildGuideItem(
            icon: Icons.photo_library_outlined,
            title: 'Tips untuk Banyak Foto (Batch)',
            description:
                'Jika ingin membagikan 10 foto tugas atau dokumentasi, gunakan menu Foto (Batch). Semua foto akan diproses sekaligus dan tautannya bisa disalin langsung.',
          ),
          const SizedBox(height: 12),
          _buildGuideItem(
            icon: Icons.edit_note_outlined,
            title: 'Kustom Teks Label QR',
            description:
                'Di layar hasil, Anda dapat menambahkan tulisan di bawah QR (misalnya: "Scan untuk Materi Pelajaran") agar orang yang menerima QR tahu fungsi berkasnya.',
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text(
              'Debarcode Versi 1.1.0',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textHint,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildGuideItem({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppTheme.textPrimary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFastModeSwitch() {
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _fastImageMode ? AppTheme.accentContainer : AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _fastImageMode ? AppTheme.primary : AppTheme.border,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Icon(
            _fastImageMode ? Icons.bolt : Icons.high_quality,
            color: _fastImageMode ? AppTheme.accentRed : AppTheme.textSecondary,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _fastImageMode ? 'Mode Cepat (Rekomendasi)' : 'Kualitas Asli Mentah',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (_fastImageMode) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.accentRed,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '1-2 Detik',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _fastImageMode
                      ? 'Resolusi 2K jernih, hemat kuota dan unggah kilat.'
                      : 'Ukuran berkas asli tanpa kompresi, unggah lebih lama.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _fastImageMode,
            onChanged: (val) => setState(() => _fastImageMode = val),
            activeThumbColor: AppTheme.accentRed,
            activeTrackColor: AppTheme.primary,
          ),
        ],
      ),
    );
  }
}

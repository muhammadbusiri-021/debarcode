import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

class _CompressImageParams {
  final Uint8List bytes;
  final int maxDimension;
  final int quality;
  final bool isPng;

  _CompressImageParams({
    required this.bytes,
    required this.maxDimension,
    required this.quality,
    required this.isPng,
  });
}

Uint8List _compressImageWorker(_CompressImageParams params) {
  try {
    final image = img.decodeImage(params.bytes);
    if (image == null) return params.bytes;

    final origW = image.width;
    final origH = image.height;

    img.Image processed = image;
    if (origW > params.maxDimension || origH > params.maxDimension) {
      int targetW;
      int targetH;
      if (origW >= origH) {
        targetW = params.maxDimension;
        targetH = (origH * (params.maxDimension / origW)).round();
      } else {
        targetH = params.maxDimension;
        targetW = (origW * (params.maxDimension / origH)).round();
      }
      processed = img.copyResize(
        image,
        width: targetW,
        height: targetH,
        interpolation: img.Interpolation.linear,
      );
    }

    Uint8List outputBytes;
    if (params.isPng && processed.hasAlpha) {
      outputBytes = Uint8List.fromList(img.encodePng(processed, level: 6));
    } else {
      outputBytes = Uint8List.fromList(img.encodeJpg(processed, quality: params.quality));
    }

    if (outputBytes.lengthInBytes < params.bytes.lengthInBytes) {
      return outputBytes;
    }
    return params.bytes;
  } catch (e) {
    debugPrint('Gagal worker kompresi: $e');
    return params.bytes;
  }
}

class ApiService {
  static const int _timeoutSeconds = 60;
  static String? _cachedWorkerUrl;

  /// Mengambil URL Cloudflare Worker dari --dart-define atau local_config.json agar tidak hardcode di Git
  static Future<String> getCloudflareWorkerUrl() async {
    if (_cachedWorkerUrl != null) return _cachedWorkerUrl!;

    const envUrl = String.fromEnvironment('CLOUDFLARE_WORKER_URL');
    if (envUrl.isNotEmpty) {
      _cachedWorkerUrl = envUrl.replaceAll(RegExp(r'/+$'), '');
      return _cachedWorkerUrl!;
    }

    try {
      final raw = await rootBundle.loadString('assets/config/local_config.json');
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final url = (json['cloudflareWorkerUrl'] as String? ?? '').trim();
      if (url.isNotEmpty) {
        _cachedWorkerUrl = url.replaceAll(RegExp(r'/+$'), '');
        return _cachedWorkerUrl!;
      }
    } catch (e) {
      debugPrint('Konfigurasi lokal Cloudflare tidak tersedia: $e');
    }

    _cachedWorkerUrl = '';
    return '';
  }

  /// Memeriksa apakah nama berkas bertipe gambar yang dapat dioptimasi
  static bool isImageFile(String filename) {
    final lower = filename.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  /// Kompresi cerdas gambar di latar belakang tanpa menghambat UI
  static Future<Uint8List> optimizeImageBytes(
    Uint8List bytes,
    String filename, {
    int maxDimension = 2048,
    int quality = 85,
  }) async {
    if (!isImageFile(filename)) {
      return bytes;
    }

    // Jika ukuran berkas sudah di bawah 800 KB, tidak perlu kompresi berlebih
    if (bytes.lengthInBytes < 800 * 1024) {
      return bytes;
    }

    try {
      final isPng = filename.toLowerCase().endsWith('.png');
      final optimized = await compute(
        _compressImageWorker,
        _CompressImageParams(
          bytes: bytes,
          maxDimension: maxDimension,
          quality: quality,
          isPng: isPng,
        ),
      );
      return optimized;
    } catch (e) {
      debugPrint('Gagal optimasi gambar, memakai berkas asli: $e');
      return bytes;
    }
  }

  /// Memendekkan tautan dengan mesin Cloudflare Worker pribadi dan opsi alias kustom
  static Future<String> shortenLink(String longUrl, {String? customSlug}) async {
    final cleanedUrl = longUrl.trim();
    if (cleanedUrl.isEmpty) {
      throw Exception('Tautan tidak boleh kosong.');
    }

    final uri = Uri.tryParse(cleanedUrl);
    if (uri == null || !uri.hasScheme || (!uri.scheme.startsWith('http'))) {
      throw Exception('Format tautan harus diawali http:// atau https://');
    }

    final slug = customSlug?.trim() ?? '';

    // Gunakan Cloudflare Worker pribadi jika terkonfigurasi
    final workerUrl = await getCloudflareWorkerUrl();
    if (workerUrl.isNotEmpty) {
      try {
        final apiUrl = Uri.parse('$workerUrl/api/shorten');
        final payload = <String, dynamic>{
          'url': cleanedUrl,
        };
        if (slug.isNotEmpty) {
          payload['slug'] = slug;
        }

        final response = await http
            .post(
              apiUrl,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: _timeoutSeconds));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['success'] == true && data['shortUrl'] != null) {
            return data['shortUrl'] as String;
          }
        } else {
          final data = jsonDecode(response.body);
          if (data['message'] != null) {
            throw Exception(data['message']);
          }
        }
      } catch (e) {
        debugPrint('Cloudflare Worker kendala: $e');
        if (slug.isNotEmpty) {
          rethrow;
        }
      }
    } else if (slug.isNotEmpty) {
      throw Exception(
        'Alias kustom memerlukan konfigurasi URL Cloudflare Worker di assets/config/local_config.json.',
      );
    }

    // 2. Fallback ke ulvis.net jika tanpa kustom slug
    try {
      final ulvisUri = Uri.https('ulvis.net', '/API/write/get', {'url': cleanedUrl});
      final response = await http.get(ulvisUri).timeout(
        const Duration(seconds: _timeoutSeconds),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] != null) {
          final shortUrl = data['data']['url'] as String?;
          if (shortUrl != null && shortUrl.isNotEmpty) {
            return shortUrl;
          }
        }
      }
    } catch (e) {
      debugPrint('Ulvis fallback kendala: $e');
    }

    throw Exception('Gagal memendekkan tautan. Periksa koneksi internet Anda.');
  }

  /// Mengunggah file tunggal (PDF, Foto, Dokumen, PPT) ke penyimpanan cloud gratis
  static Future<String> uploadFile(
    PlatformFile file, {
    bool fastMode = true,
    Function(String status)? onStatusChange,
  }) async {
    Uint8List bytes = await file.readAsBytes();
    String filename = file.name;

    // Jika mode cepat aktif dan berkas adalah gambar, lakukan kompresi cerdas
    if (fastMode && isImageFile(filename)) {
      onStatusChange?.call('Mengoptimalkan foto...');
      final originalSize = bytes.lengthInBytes;
      bytes = await optimizeImageBytes(bytes, filename);
      // Jika ukuran berhasil dipangkas dan bukan jpg/jpeg
      if (bytes.lengthInBytes < originalSize &&
          !filename.toLowerCase().endsWith('.jpg') &&
          !filename.toLowerCase().endsWith('.jpeg') &&
          !filename.toLowerCase().endsWith('.png')) {
        filename = '${filename.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')}.jpg';
      }
    }

    onStatusChange?.call('Mengunggah ke server cloud...');

    // 1. Coba Litterbox (Catbox), bebas iklan, tanpa registrasi, kapasitas s/d 1GB
    try {
      final litterboxUrl = await _uploadToLitterbox(filename, bytes);
      if (litterboxUrl.isNotEmpty) {
        return litterboxUrl;
      }
    } catch (e) {
      debugPrint('Litterbox gagal, mencoba tmpfiles fallback: $e');
    }

    // 2. Fallback ke tmpfiles.org
    try {
      final tmpfilesUrl = await _uploadToTmpfiles(filename, bytes);
      if (tmpfilesUrl.isNotEmpty) {
        return tmpfilesUrl;
      }
    } catch (e) {
      debugPrint('tmpfiles gagal: $e');
    }

    throw Exception(
      'Gagal mengunggah file. Pastikan perangkat terhubung ke internet dan ukuran file tidak melebihi batas.',
    );
  }

  static Future<String> _uploadToLitterbox(String filename, Uint8List bytes) async {
    final uri = Uri.parse('https://litterbox.catbox.moe/resources/internals/api.php');
    final request = http.MultipartRequest('POST', uri);

    request.fields['reqtype'] = 'fileupload';
    request.fields['time'] = '72h'; // Penyimpanan aktif 72 jam bebas biaya

    request.files.add(
      http.MultipartFile.fromBytes(
        'fileToUpload',
        bytes,
        filename: filename,
      ),
    );

    final streamedResponse = await request.send().timeout(
      const Duration(seconds: _timeoutSeconds),
    );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final body = response.body.trim();
      if (body.startsWith('http')) {
        return body;
      }
    }
    throw Exception('Litterbox mengembalikan status ${response.statusCode}');
  }

  static Future<String> _uploadToTmpfiles(String filename, Uint8List bytes) async {
    final uri = Uri.parse('https://tmpfiles.org/api/v1/upload');
    final request = http.MultipartRequest('POST', uri);

    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: filename,
      ),
    );

    final streamedResponse = await request.send().timeout(
      const Duration(seconds: _timeoutSeconds),
    );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      if (json['status'] == 'success' && json['data'] != null) {
        final pageUrl = json['data']['url'] as String;
        // tmpfiles.org/dl/... untuk tautan unduh langsung
        return pageUrl.replaceFirst('https://tmpfiles.org/', 'https://tmpfiles.org/dl/');
      }
    }
    throw Exception('Tmpfiles mengembalikan status ${response.statusCode}');
  }

  /// Mengunggah kumpulan gambar (batch upload) dengan opsi mode cepat
  static Future<List<String>> uploadMultipleImages(
    List<PlatformFile> files, {
    bool fastMode = true,
    required Function(int current, int total, String currentFileName, String status) onProgress,
  }) async {
    final results = <String>[];
    for (int i = 0; i < files.length; i++) {
      final f = files[i];
      onProgress(i + 1, files.length, f.name, 'Memproses foto ${i + 1}...');
      final url = await uploadFile(
        f,
        fastMode: fastMode,
        onStatusChange: (status) {
          onProgress(i + 1, files.length, f.name, status);
        },
      );
      results.add(url);
    }
    return results;
  }
}


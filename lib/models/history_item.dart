class HistoryItem {
  final String id;
  final String title;
  final String type; // 'pdf', 'image', 'document', 'ppt', 'link', 'batch_images'
  final String originalUrlOrName;
  final String resultUrl;
  final String createdAt;
  final String? customLabel;
  final int? fileCount;

  HistoryItem({
    required this.id,
    required this.title,
    required this.type,
    required this.originalUrlOrName,
    required this.resultUrl,
    required this.createdAt,
    this.customLabel,
    this.fileCount,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'type': type,
      'originalUrlOrName': originalUrlOrName,
      'resultUrl': resultUrl,
      'createdAt': createdAt,
      'customLabel': customLabel,
      'fileCount': fileCount,
    };
  }

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    return HistoryItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Tanpa Judul',
      type: json['type'] as String? ?? 'link',
      originalUrlOrName: json['originalUrlOrName'] as String? ?? '',
      resultUrl: json['resultUrl'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? DateTime.now().toIso8601String(),
      customLabel: json['customLabel'] as String?,
      fileCount: json['fileCount'] as int?,
    );
  }
}

class ImageItem {
  const ImageItem({
    required this.albumId,
    required this.imageId,
    required this.fileName,
    required this.sizeBytes,
    required this.mtime,
    required this.originalUrl,
    required this.thumbnailUrl,
    required this.shareUrl,
    this.caption,
    this.description,
    this.width,
    this.height,
  });

  final String albumId;
  final String imageId;
  final String fileName;
  final int sizeBytes;
  final double mtime;
  final String originalUrl;
  final String thumbnailUrl;
  final String shareUrl;
  final String? caption;
  final String? description;
  final int? width;
  final int? height;

  factory ImageItem.fromJson(Map<String, dynamic> json) {
    return ImageItem(
      albumId: json['album_id'] as String,
      imageId: json['image_id'] as String,
      fileName: json['file_name'] as String,
      sizeBytes: json['size_bytes'] as int,
      mtime: (json['mtime'] as num).toDouble(),
      originalUrl: json['original_url'] as String,
      thumbnailUrl: json['thumbnail_url'] as String,
      shareUrl: json['share_url'] as String,
      caption: json['caption'] as String?,
      description: json['description'] as String?,
      width: json['width'] as int?,
      height: json['height'] as int?,
    );
  }

  String get humanReadableSize {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    double size = sizeBytes.toDouble();
    int unitIndex = 0;
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex++;
    }
    return '${size.toStringAsFixed(1)} ${units[unitIndex]}';
  }
}


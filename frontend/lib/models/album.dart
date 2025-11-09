class AlbumSummary {
  const AlbumSummary({
    required this.id,
    required this.title,
    required this.imageCount,
    required this.updatedAt,
    this.coverImageId,
    this.coverThumbnailUrl,
    this.coverImageUrl,
  });

  final String id;
  final String title;
  final int imageCount;
  final DateTime updatedAt;
  final String? coverImageId;
  final String? coverThumbnailUrl;
  final String? coverImageUrl;

  factory AlbumSummary.fromJson(Map<String, dynamic> json) {
    return AlbumSummary(
      id: json['id'] as String,
      title: json['title'] as String,
      imageCount: json['image_count'] as int,
      updatedAt: DateTime.parse(json['updated_at'] as String),
      coverImageId: json['cover_image_id'] as String?,
      coverThumbnailUrl: json['cover_thumbnail_url'] as String?,
      coverImageUrl: json['cover_image_url'] as String?,
    );
  }
}


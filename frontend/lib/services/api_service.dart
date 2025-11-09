import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_organizer_frontend/models/album.dart';
import 'package:image_organizer_frontend/models/image_item.dart';

class PaginatedImages {
  PaginatedImages({
    required this.album,
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
  });

  final AlbumSummary album;
  final List<ImageItem> items;
  final int page;
  final int pageSize;
  final int total;
}

class SearchResults {
  SearchResults({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.query,
  });

  final List<ImageItem> items;
  final int page;
  final int pageSize;
  final int total;
  final String query;
}

class ApiService {
  ApiService({http.Client? client})
      : _client = client ?? http.Client(),
        baseUrl = _resolveBaseUrl();

  final http.Client _client;
  final String baseUrl;

  static String _resolveBaseUrl() {
    const envUrl = String.fromEnvironment('BACKEND_URL', defaultValue: '');
    if (envUrl.isNotEmpty) {
      return envUrl;
    }

    if (kIsWeb) {
      final base = Uri.base;
      final resolved = Uri(
        scheme: base.scheme.isEmpty ? 'http' : base.scheme,
        host: base.host.isEmpty ? 'localhost' : base.host,
        port: 8000,
      );
      return resolved.toString();
    }
    return 'http://localhost:8000';
  }

  Uri _uri(String path, [Map<String, dynamic>? params]) {
    final uri = Uri.parse(baseUrl).resolve(path);
    if (params == null || params.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: params.map(
      (key, value) => MapEntry(key, value.toString()),
    ));
  }

  Future<List<AlbumSummary>> fetchAlbums() async {
    final response = await _client.get(_uri('/albums'));
    _validate(response);
    final data = jsonDecode(response.body) as List<dynamic>;
    return data.map((json) => AlbumSummary.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<PaginatedImages> fetchAlbum(String albumId, {int page = 1, int pageSize = 60}) async {
    final encodedId = Uri.encodeComponent(albumId);
    final response = await _client.get(_uri('/albums/$encodedId', {
      'page': page,
      'page_size': pageSize,
    }));
    _validate(response);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final album = AlbumSummary.fromJson(json['album'] as Map<String, dynamic>);
    final items = (json['items'] as List<dynamic>)
        .map((item) => ImageItem.fromJson(item as Map<String, dynamic>))
        .toList();
    return PaginatedImages(
      album: album,
      items: items,
      page: json['page'] as int,
      pageSize: json['page_size'] as int,
      total: json['total'] as int,
    );
  }

  Future<SearchResults> searchImages(String query, {int page = 1, int pageSize = 60}) async {
    final response = await _client.get(_uri('/search', {
      'q': query,
      'page': page,
      'page_size': pageSize,
    }));
    _validate(response);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final items = (json['items'] as List<dynamic>)
        .map((item) => ImageItem.fromJson(item as Map<String, dynamic>))
        .toList();
    return SearchResults(
      items: items,
      page: json['page'] as int,
      pageSize: json['page_size'] as int,
      total: json['total'] as int,
      query: json['query'] as String,
    );
  }

  void dispose() {
    _client.close();
  }

  void _validate(http.Response response) {
    if (response.statusCode >= 400) {
      throw ApiException(response.statusCode, response.body);
    }
  }
}

class ApiException implements Exception {
  ApiException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  @override
  String toString() => 'ApiException($statusCode): $body';
}

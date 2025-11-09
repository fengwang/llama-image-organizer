import 'package:flutter/foundation.dart';
import 'package:image_organizer_frontend/models/album.dart';
import 'package:image_organizer_frontend/services/api_service.dart';

class GalleryStore extends ChangeNotifier {
  GalleryStore(this._apiService);

  final ApiService _apiService;

  List<AlbumSummary> _albums = [];
  bool _albumsLoading = false;
  String? _albumsError;

  final Map<String, PaginatedImages> _albumPages = {};
  final Map<String, bool> _albumLoading = {};
  final Map<String, String?> _albumErrors = {};

  List<AlbumSummary> get albums => _albums;
  bool get albumsLoading => _albumsLoading;
  String? get albumsError => _albumsError;

  PaginatedImages? albumPage(String albumId) => _albumPages[albumId];
  bool albumLoading(String albumId) => _albumLoading[albumId] ?? false;
  String? albumError(String albumId) => _albumErrors[albumId];

  Future<void> loadAlbums({bool forceRefresh = false}) async {
    if (_albums.isNotEmpty && !forceRefresh) {
      return;
    }
    _albumsLoading = true;
    _albumsError = null;
    notifyListeners();
    try {
      _albums = await _apiService.fetchAlbums();
    } catch (err) {
      _albumsError = err.toString();
    } finally {
      _albumsLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadAlbum(
    String albumId, {
    int page = 1,
    int pageSize = 60,
    bool append = false,
  }) async {
    _albumLoading[albumId] = true;
    _albumErrors[albumId] = null;
    notifyListeners();
    try {
      final result = await _apiService.fetchAlbum(
        albumId,
        page: page,
        pageSize: pageSize,
      );
      if (append && _albumPages.containsKey(albumId)) {
        final existing = _albumPages[albumId]!;
        final merged = PaginatedImages(
          album: result.album,
          items: [...existing.items, ...result.items],
          page: result.page,
          pageSize: result.pageSize,
          total: result.total,
        );
        _albumPages[albumId] = merged;
      } else {
        _albumPages[albumId] = result;
      }
    } catch (err) {
      _albumErrors[albumId] = err.toString();
    } finally {
      _albumLoading[albumId] = false;
      notifyListeners();
    }
  }

  Future<SearchResults> searchImages(
    String query, {
    int page = 1,
    int pageSize = 60,
  }) {
    return _apiService.searchImages(query, page: page, pageSize: pageSize);
  }

  void clearAlbum(String albumId) {
    _albumPages.remove(albumId);
    _albumErrors.remove(albumId);
    _albumLoading.remove(albumId);
    notifyListeners();
  }

  @override
  void dispose() {
    _apiService.dispose();
    super.dispose();
  }
}

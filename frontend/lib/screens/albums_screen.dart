import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_organizer_frontend/models/album.dart';
import 'package:image_organizer_frontend/models/image_item.dart';
import 'package:image_organizer_frontend/services/gallery_store.dart';
import 'package:image_organizer_frontend/widgets/album_card.dart';
import 'package:image_organizer_frontend/widgets/image_grid_tile.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

class AlbumsScreen extends StatefulWidget {
  const AlbumsScreen({super.key});

  @override
  State<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends State<AlbumsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _searchLoading = false;
  String? _searchError;
  List<ImageItem>? _searchResults;
  List<String> _pathSegments = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<GalleryStore>().loadAlbums();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().length < 2) {
      setState(() {
        _searchResults = null;
        _searchError = 'Enter at least two characters to search.';
      });
      return;
    }
    setState(() {
      _searchLoading = true;
      _searchError = null;
    });
    try {
      final results =
          await context.read<GalleryStore>().searchImages(query.trim());
      setState(() {
        _searchResults = results.items;
        _searchError = results.items.isEmpty ? 'No results found.' : null;
      });
    } catch (err) {
      setState(() {
        _searchError = err.toString();
        _searchResults = null;
      });
    } finally {
      setState(() {
        _searchLoading = false;
      });
    }
  }

  String get _currentPath => _pathSegments.join('/');

  void _setPathSegments(List<String> segments) {
    setState(() {
      _pathSegments = List<String>.from(segments);
    });
  }

  void _navigateUp() {
    if (_pathSegments.isEmpty) {
      return;
    }
    _setPathSegments(_pathSegments.sublist(0, _pathSegments.length - 1));
  }

  List<AlbumSummary> _visibleAlbums(List<AlbumSummary> albums) {
    if (_currentPath.isEmpty) {
      return albums.where((album) => !album.id.contains('/')).toList();
    }
    final prefix = '$_currentPath/';
    return albums
        .where(
          (album) =>
              album.id.startsWith(prefix) &&
              !album.id.substring(prefix.length).contains('/'),
        )
        .toList();
  }

  bool _hasChildAlbums(String albumId, List<AlbumSummary> albums) {
    final prefix = '$albumId/';
    for (final album in albums) {
      if (album.id.startsWith(prefix)) {
        return true;
      }
    }
    return false;
  }

  int _countDirectChildren(String albumId, List<AlbumSummary> albums) {
    final prefix = '$albumId/';
    var count = 0;
    for (final album in albums) {
      if (!album.id.startsWith(prefix)) {
        continue;
      }
      final remainder = album.id.substring(prefix.length);
      if (!remainder.contains('/')) {
        count += 1;
      }
    }
    return count;
  }

  AlbumSummary? _findAlbum(List<AlbumSummary> albums, String id) {
    for (final album in albums) {
      if (album.id == id) {
        return album;
      }
    }
    return null;
  }

  void _openAlbumDetail(String albumId) {
    final encodedAlbumId = Uri.encodeComponent(albumId);
    context.push('/albums/$encodedAlbumId');
  }

  void _handleAlbumTap(AlbumSummary album, List<AlbumSummary> albums) {
    if (_hasChildAlbums(album.id, albums)) {
      _setPathSegments(album.id.split('/'));
    } else {
      _openAlbumDetail(album.id);
    }
  }

  Widget _buildBreadcrumbs(BuildContext context, List<AlbumSummary> albums) {
    final theme = Theme.of(context);
    final textStyle = theme.textTheme.bodyMedium;

    Widget buildItem({
      required String label,
      VoidCallback? onTap,
      bool isActive = false,
    }) {
      final style = textStyle?.copyWith(
        fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
        color:
            isActive ? theme.colorScheme.primary : theme.colorScheme.onSurface,
      );
      if (onTap == null) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(label, style: style),
        );
      }
      return TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: Size.zero,
        ),
        child: Text(label, style: style),
      );
    }

    final items = <Widget>[
      buildItem(
        label: 'All Albums',
        onTap:
            _pathSegments.isEmpty ? null : () => _setPathSegments(<String>[]),
        isActive: _pathSegments.isEmpty,
      ),
    ];

    var runningPath = '';
    for (var i = 0; i < _pathSegments.length; i++) {
      final segment = _pathSegments[i];
      runningPath = runningPath.isEmpty ? segment : '$runningPath/$segment';
      final isLast = i == _pathSegments.length - 1;
      final album = _findAlbum(albums, runningPath);
      final label = album?.title ?? segment;
      items.add(const Icon(Icons.chevron_right, size: 18));
      items.add(
        buildItem(
          label: label,
          onTap: isLast
              ? null
              : () => _setPathSegments(_pathSegments.sublist(0, i + 1)),
          isActive: isLast,
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items
            .map((widget) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: widget,
                ))
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<GalleryStore>();
    final albums = store.albums;
    final isLoading = store.albumsLoading;
    final error = store.albumsError;
    final colorScheme = Theme.of(context).colorScheme;
    final visibleAlbums = _visibleAlbums(albums);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => store.loadAlbums(forceRefresh: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            _buildHeroHeader(context, store, albums),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: _buildSearchPanel(context),
              ),
            ),
            if (_pathSegments.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _buildBreadcrumbs(context, albums),
                ),
              ),
            if (_searchResults != null ||
                (_searchError != null && _searchError!.isNotEmpty))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _SearchResultsList(
                    results: _searchResults ?? const [],
                    error: _searchError,
                    isLoading: _searchLoading,
                    onOpenImage: (item) {
                      final encodedAlbumId = Uri.encodeComponent(item.albumId);
                      context.push(
                          '/albums/$encodedAlbumId?image=${item.imageId}');
                    },
                    onShare: (item) => Share.share(item.shareUrl),
                  ),
                ),
              ),
            if (isLoading && albums.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _StateFeedback.loading(),
              )
            else if (error != null && albums.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _StateFeedback(
                  icon: Icons.cloud_off,
                  title: 'Unable to load albums',
                  message: error,
                  onRetry: store.albumsLoading
                      ? null
                      : () => store.loadAlbums(forceRefresh: true),
                ),
              )
            else if (albums.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _StateFeedback(
                  icon: Icons.photo_album_outlined,
                  title: 'No albums yet',
                  message: 'Create or sync an album to get started.',
                ),
              )
            else if (visibleAlbums.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _StateFeedback(
                  icon: Icons.folder_off_outlined,
                  title: 'No sub-albums here',
                  message:
                      'This folder does not contain any nested albums yet.',
                  onRetry: null,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final album = visibleAlbums[index];
                      final childCount = _countDirectChildren(album.id, albums);
                      return AlbumCard(
                        album: album,
                        childAlbumCount: childCount,
                        onTap: () => _handleAlbumTap(album, albums),
                      );
                    },
                    childCount: visibleAlbums.length,
                  ),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 320,
                    mainAxisSpacing: 20,
                    crossAxisSpacing: 20,
                    childAspectRatio: 0.78,
                  ),
                ),
              ),
            if (isLoading && albums.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 32),
                  child: Center(
                    child: SizedBox(
                      height: 32,
                      width: 32,
                      child: CircularProgressIndicator(
                        color: colorScheme.primary,
                        strokeWidth: 3,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  SliverAppBar _buildHeroHeader(
    BuildContext context,
    GalleryStore store,
    List<AlbumSummary> albums,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentAlbum =
        _currentPath.isEmpty ? null : _findAlbum(albums, _currentPath);
    final displayTitle = currentAlbum?.title ?? 'Image Organizer';
    final hasChildren =
        currentAlbum != null ? _hasChildAlbums(currentAlbum.id, albums) : false;
    final hasImages = (currentAlbum?.imageCount ?? 0) > 0;
    final subtitle = currentAlbum == null
        ? 'Browse, search, and share your curated memories.'
        : hasChildren
            ? 'Browse nested albums inside ${currentAlbum.title}.'
            : 'Open the album to explore its images.';

    return SliverAppBar(
      automaticallyImplyLeading: false,
      floating: true,
      snap: true,
      pinned: true,
      stretch: true,
      expandedHeight: 160,
      collapsedHeight: 72,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 64,
      leading: _pathSegments.isNotEmpty
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: _navigateUp,
              tooltip: 'Up one level',
            )
          : null,
      actions: [
        if (currentAlbum != null && hasImages)
          IconButton(
            icon: const Icon(Icons.open_in_new),
            onPressed: () => _openAlbumDetail(currentAlbum.id),
            tooltip: 'Open album images',
          ),
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: () => store.loadAlbums(forceRefresh: true),
          tooltip: 'Refresh albums',
        ),
      ],
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.biggest.height;
          final t = ((maxHeight - kToolbarHeight) / (160 - kToolbarHeight))
              .clamp(0.0, 1.0);
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colorScheme.primaryContainer.withValues(alpha: 0.85),
                  colorScheme.surface,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayTitle,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: Curves.easeOut.transform(t),
                        child: Text(
                          subtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onPrimaryContainer
                                .withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _searchResults = null;
      _searchError = null;
    });
  }

  Widget _buildSearchPanel(BuildContext context) {
    final theme = Theme.of(context);
    final hasQuery = _searchController.text.trim().isNotEmpty;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Find images fast',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: _performSearch,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search captions or descriptions',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _searchLoading
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : hasQuery
                                ? IconButton(
                                    key: const ValueKey('clear'),
                                    icon: const Icon(Icons.close),
                                    tooltip: 'Clear search',
                                    onPressed: _clearSearch,
                                  )
                                : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.arrow_outward),
                    label: const Text('Search'),
                    onPressed: hasQuery && !_searchLoading
                        ? () => _performSearch(_searchController.text)
                        : null,
                  ),
                ),
              ],
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: (_searchError != null && _searchError!.isNotEmpty)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _searchError!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    )
                  : const SizedBox(height: 12),
            ),
            if (_searchResults != null || hasQuery)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.refresh, size: 18),
                      label: const Text('Refresh albums'),
                      onPressed: _searchLoading
                          ? null
                          : () => context
                              .read<GalleryStore>()
                              .loadAlbums(forceRefresh: true),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.clear, size: 18),
                      label: const Text('Clear search'),
                      onPressed: _searchLoading ? null : _clearSearch,
                    ),
                    if (_searchResults != null)
                      Chip(
                        avatar: const Icon(Icons.collections, size: 18),
                        label: Text('${_searchResults!.length} matches'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  const _SearchResultsList({
    required this.results,
    required this.error,
    required this.isLoading,
    required this.onOpenImage,
    required this.onShare,
  });

  final List<ImageItem> results;
  final String? error;
  final bool isLoading;
  final ValueChanged<ImageItem> onOpenImage;
  final ValueChanged<ImageItem> onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasResults = results.isNotEmpty;

    if (!hasResults && (error == null || error!.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Search results',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (hasResults)
                  Text(
                    '${results.length} found',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.primary),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (hasResults)
              SizedBox(
                height: 220,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: results.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final item = results[index];
                    return SizedBox(
                      width: 210,
                      child: ImageGridTile(
                        item: item,
                        onTap: () => onOpenImage(item),
                        onShare: () => onShare(item),
                      ),
                    );
                  },
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}

class _StateFeedback extends StatelessWidget {
  const _StateFeedback({
    required this.icon,
    required this.title,
    this.message,
    this.onRetry,
  }) : showLoader = false;

  const _StateFeedback.loading()
      : icon = Icons.hourglass_top,
        title = 'Loading albums...',
        message = null,
        onRetry = null,
        showLoader = true;

  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? onRetry;
  final bool showLoader;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor:
                colorScheme.primaryContainer.withValues(alpha: 0.4),
            child: Icon(icon, size: 36, color: colorScheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (showLoader) ...[
            const SizedBox(height: 16),
            const CircularProgressIndicator(),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}

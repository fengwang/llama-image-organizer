import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_organizer_frontend/models/album.dart';
import 'package:image_organizer_frontend/models/image_item.dart';
import 'package:image_organizer_frontend/services/api_service.dart';
import 'package:image_organizer_frontend/services/gallery_store.dart';
import 'package:image_organizer_frontend/widgets/image_grid_tile.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

class AlbumDetailScreen extends StatefulWidget {
  const AlbumDetailScreen({
    required this.albumId,
    this.highlightImageId,
    super.key,
  });

  final String albumId;
  final String? highlightImageId;

  @override
  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends State<AlbumDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  int _currentPage = 1;
  bool _loadingMore = false;
  bool _highlightHandled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refresh();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    _currentPage = 1;
    await context.read<GalleryStore>().loadAlbum(
          widget.albumId,
          page: _currentPage,
          append: false,
        );
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final store = context.read<GalleryStore>();
    final page = store.albumPage(widget.albumId);
    if (page == null || page.items.length >= page.total) {
      return;
    }
    setState(() {
      _loadingMore = true;
      _currentPage += 1;
    });
    try {
      await store.loadAlbum(
        widget.albumId,
        page: _currentPage,
        append: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _loadingMore = false;
        });
      } else {
        _loadingMore = false;
      }
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels > position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<GalleryStore>();
    final page = store.albumPage(widget.albumId);
    final loading = store.albumLoading(widget.albumId);
    final error = store.albumError(widget.albumId);

    _maybeOpenHighlight(page);

    final hasMore = page != null && page.items.length < page.total;
    final showInitialLoader = loading && page == null;
    final showInitialError = error != null && page == null;
    final showInitialEmpty = !loading && error == null && page == null;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics()),
          slivers: [
            _buildHeroAppBar(context, page),
            if (page != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: _AlbumMetadataCard(
                    album: page.album,
                    loadedCount: page.items.length,
                    totalCount: page.total,
                    loading: loading || _loadingMore,
                    onShare: page.album.coverImageUrl != null
                        ? () => Share.share(page.album.coverImageUrl!)
                        : null,
                  ),
                ),
              ),
            if (error != null && page != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _InlineStatusBanner(message: error),
                ),
              ),
            if (showInitialLoader)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _DetailStateFeedback.loading(),
              ),
            if (showInitialError)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _DetailStateFeedback(
                  icon: Icons.error_outline,
                  title: 'Unable to load this album',
                  message: error,
                  actionLabel: 'Try again',
                  onAction: _refresh,
                ),
              ),
            if (showInitialEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _DetailStateFeedback(
                  icon: Icons.photo_library_outlined,
                  title: 'No images yet',
                  message: 'Images you add will appear here automatically.',
                ),
              ),
            if (page != null && page.items.isEmpty && !showInitialLoader)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _DetailStateFeedback(
                  icon: Icons.photo_outlined,
                  title: 'This album is empty',
                  message: 'Upload new images or choose a different album.',
                ),
              ),
            if (page != null && page.items.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = page.items[index];
                      final heroTag =
                          'album-${widget.albumId}-image-${item.imageId}';
                      return ImageGridTile(
                        item: item,
                        onTap: () => _openImage(item, heroTag),
                        onShare: () => Share.share(item.shareUrl),
                        heroTag: heroTag,
                      );
                    },
                    childCount: page.items.length,
                  ),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 260,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 1,
                  ),
                ),
              ),
            if (page != null && page.items.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 32),
                  child: Center(
                    child: hasMore
                        ? FilledButton.icon(
                            onPressed:
                                (_loadingMore || loading) ? null : _loadMore,
                            icon: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              child: _loadingMore
                                  ? const SizedBox(
                                      key: ValueKey('loader'),
                                      height: 16,
                                      width: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(
                                      Icons.expand_more,
                                      key: ValueKey('icon'),
                                    ),
                            ),
                            label:
                                Text(_loadingMore ? 'Loading...' : 'Load more'),
                          )
                        : Text(
                            'End of album',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  SliverAppBar _buildHeroAppBar(BuildContext context, PaginatedImages? page) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final coverUrl = page?.album.coverImageUrl ?? page?.album.coverThumbnailUrl;
    final canPop = Navigator.of(context).canPop();

    return SliverAppBar(
      automaticallyImplyLeading: false,
      leading: canPop
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
            )
          : null,
      floating: true,
      pinned: true,
      stretch: true,
      expandedHeight: 260,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      actions: [
        IconButton(
          icon: const Icon(Icons.share),
          onPressed: page?.album.coverImageUrl != null
              ? () => Share.share(page!.album.coverImageUrl!)
              : null,
          tooltip: 'Share album cover link',
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsetsDirectional.only(start: 16, bottom: 16),
        title: Text(
          page?.album.title ?? widget.albumId,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (coverUrl != null)
              CachedNetworkImage(
                imageUrl: coverUrl,
                fit: BoxFit.cover,
                placeholder: (context, url) =>
                    Container(color: colorScheme.surfaceContainerHigh),
                errorWidget: (context, url, error) =>
                    Container(color: colorScheme.surfaceContainerHigh),
              )
            else
              Container(
                alignment: Alignment.center,
                color: colorScheme.surfaceContainerHigh,
                child: Icon(
                  Icons.photo_album_outlined,
                  color: colorScheme.onSurfaceVariant,
                  size: 72,
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.15),
                    colorScheme.surface,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
        stretchModes: const [
          StretchMode.zoomBackground,
          StretchMode.fadeTitle,
        ],
      ),
    );
  }

  void _openImage(ImageItem item, String heroTag) {
    showDialog<void>(
      context: context,
      builder: (context) => _ImageViewerDialog(
        item: item,
        heroTag: heroTag,
      ),
    );
  }

  void _maybeOpenHighlight(PaginatedImages? page) {
    if (_highlightHandled) return;
    final highlightId = widget.highlightImageId;
    if (highlightId == null || page == null) return;
    final match =
        page.items.where((item) => item.imageId == highlightId).toList();
    if (match.isEmpty) return;
    _highlightHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final heroTag = 'album-${widget.albumId}-image-${match.first.imageId}';
        _openImage(match.first, heroTag);
      }
    });
  }
}

class _ImageViewerDialog extends StatefulWidget {
  const _ImageViewerDialog({
    required this.item,
    required this.heroTag,
  });

  final ImageItem item;
  final String heroTag;

  @override
  State<_ImageViewerDialog> createState() => _ImageViewerDialogState();
}

class _ImageViewerDialogState extends State<_ImageViewerDialog>
    with SingleTickerProviderStateMixin {
  bool _descriptionExpanded = false;

  void _toggleDescription() {
    setState(() {
      _descriptionExpanded = !_descriptionExpanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final description = item.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;
    final showDescriptionToggle = hasDescription &&
        (description.length > 150 || description.contains('\n'));
    final mediaQuery = MediaQuery.of(context);
    final dialogMaxWidth = mediaQuery.size.width * 0.9;
    final dialogMaxHeight = mediaQuery.size.height * 0.9;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogMaxWidth,
          maxHeight: dialogMaxHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.caption ?? item.fileName,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (hasDescription)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                  alignment: Alignment.topLeft,
                                  child: Text(
                                    description,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                    maxLines: _descriptionExpanded ? null : 3,
                                    overflow: _descriptionExpanded
                                        ? TextOverflow.visible
                                        : TextOverflow.ellipsis,
                                  ),
                                ),
                                if (showDescriptionToggle)
                                  TextButton(
                                    onPressed: _toggleDescription,
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(0, 0),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: Text(
                                      _descriptionExpanded
                                          ? 'Show less'
                                          : 'Show more',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            if (item.width != null && item.height != null)
                              _ViewerTag(
                                icon: Icons.aspect_ratio,
                                label: '${item.width} x ${item.height}',
                              ),
                            _ViewerTag(
                              icon: Icons.storage,
                              label: item.humanReadableSize,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Copy direct link',
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      await Clipboard.setData(
                          ClipboardData(text: item.shareUrl));
                      messenger?.showSnackBar(
                        const SnackBar(
                            content: Text('Image link copied to clipboard')),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.share),
                    tooltip: 'Share',
                    onPressed: () => Share.share(item.shareUrl),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(24)),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4,
                    child: Hero(
                      tag: widget.heroTag,
                      child: CachedNetworkImage(
                        imageUrl: item.originalUrl,
                        placeholder: (context, url) =>
                            const Center(child: CircularProgressIndicator()),
                        errorWidget: (context, url, error) => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Failed to load image'),
                          ),
                        ),
                        fit: BoxFit.contain,
                      ),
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
}

class _AlbumMetadataCard extends StatelessWidget {
  const _AlbumMetadataCard({
    required this.album,
    required this.loadedCount,
    required this.totalCount,
    required this.loading,
    this.onShare,
  });

  final AlbumSummary album;
  final int loadedCount;
  final int totalCount;
  final bool loading;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = totalCount > 0 ? loadedCount / totalCount : null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        album.title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Updated ${_relativeTime(album.updatedAt)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onShare != null)
                  IconButton(
                    icon: const Icon(Icons.share),
                    tooltip: 'Share album cover link',
                    onPressed: onShare,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: LinearProgressIndicator(
                value: progress?.clamp(0.0, 1.0),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _MetadataChip(
                  icon: Icons.collections_outlined,
                  label: '$totalCount images',
                ),
                _MetadataChip(
                  icon: Icons.download_outlined,
                  label: '$loadedCount loaded',
                ),
                if (loading)
                  const _MetadataChip(
                    icon: Icons.sync,
                    label: 'Syncing...',
                    showSpinner: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetadataChip extends StatelessWidget {
  const _MetadataChip({
    required this.icon,
    required this.label,
    this.showSpinner = false,
  });

  final IconData icon;
  final String label;
  final bool showSpinner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSpinner)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(icon, size: 16, color: colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            label,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _InlineStatusBanner extends StatelessWidget {
  const _InlineStatusBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: colorScheme.error),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailStateFeedback extends StatelessWidget {
  const _DetailStateFeedback({
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : showLoader = false;

  const _DetailStateFeedback.loading()
      : icon = Icons.hourglass_top,
        title = 'Loading images...',
        message = null,
        actionLabel = null,
        onAction = null,
        showLoader = true;

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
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
            radius: 40,
            backgroundColor:
                colorScheme.primaryContainer.withValues(alpha: 0.35),
            child: Icon(icon, size: 40, color: colorScheme.primary),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          if (message != null) ...[
            const SizedBox(height: 10),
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
          if (onAction != null && actionLabel != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(actionLabel!),
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

class _ViewerTag extends StatelessWidget {
  const _ViewerTag({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String _relativeTime(DateTime value) {
  final now = DateTime.now();
  final diff = now.difference(value);
  if (diff.inDays >= 1) {
    final days = diff.inDays;
    return '$days day${days == 1 ? '' : 's'} ago';
  }
  if (diff.inHours >= 1) {
    final hours = diff.inHours;
    return '$hours hour${hours == 1 ? '' : 's'} ago';
  }
  if (diff.inMinutes >= 1) {
    final minutes = diff.inMinutes;
    return '$minutes minute${minutes == 1 ? '' : 's'} ago';
  }
  return 'moments ago';
}

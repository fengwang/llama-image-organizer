import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_organizer_frontend/screens/album_detail_screen.dart';
import 'package:image_organizer_frontend/screens/albums_screen.dart';
import 'package:image_organizer_frontend/services/api_service.dart';
import 'package:image_organizer_frontend/services/gallery_store.dart';
import 'package:provider/provider.dart';

void main() {
  final apiService = ApiService();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => GalleryStore(apiService)),
      ],
      child: const ImageOrganizerApp(),
    ),
  );
}

class ImageOrganizerApp extends StatefulWidget {
  const ImageOrganizerApp({super.key});

  @override
  State<ImageOrganizerApp> createState() => _ImageOrganizerAppState();
}

class _ImageOrganizerAppState extends State<ImageOrganizerApp> {
  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        name: 'albums',
        builder: (context, state) => const AlbumsScreen(),
      ),
      GoRoute(
        path: '/albums/:albumId',
        name: 'album',
        builder: (context, state) {
          final rawAlbumId = state.pathParameters['albumId']!;
          final albumId = Uri.decodeComponent(rawAlbumId);
          final imageId = state.uri.queryParameters['image'];
          return AlbumDetailScreen(albumId: albumId, highlightImageId: imageId);
        },
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text(
          state.error?.toString() ?? 'Unknown error',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6366F1),
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6366F1),
      brightness: Brightness.dark,
    );

    return MaterialApp.router(
      title: 'Image Organizer',
      themeMode: ThemeMode.system,
      theme: _buildTheme(lightScheme),
      darkTheme: _buildTheme(darkScheme),
      routerConfig: _router,
    );
  }

  ThemeData _buildTheme(ColorScheme colorScheme) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
    );

    return base.copyWith(
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: base.textTheme.apply(
        bodyColor: colorScheme.onSurface,
        displayColor: colorScheme.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: base.cardTheme.copyWith(
        margin: EdgeInsets.zero,
        elevation: 1,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        surfaceTintColor: colorScheme.surfaceTint,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.75),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.4),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      snackBarTheme: base.snackBarTheme.copyWith(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onInverseSurface,
        ),
      ),
      scrollbarTheme: base.scrollbarTheme.copyWith(
        thumbVisibility: const MaterialStatePropertyAll(true),
        thickness: const MaterialStatePropertyAll(6),
        radius: const Radius.circular(12),
      ),
    );
  }
}

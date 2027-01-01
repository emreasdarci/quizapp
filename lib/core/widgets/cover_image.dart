import 'package:flutter/material.dart';
import '../services/demo_backend.dart';
import '../services/ota_content_service.dart';

/// Displays a bundled show/category cover asset when present in the app bundle,
/// or seamlessly falls back to the Supabase Storage CDN URL for newly published
/// OTA shows added without an app store update.
class CoverImage extends StatelessWidget {
  const CoverImage(
    this.assetPath, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.errorBuilder,
  });

  final String assetPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;
  final ImageErrorWidgetBuilder? errorBuilder;

  Widget _fallback(BuildContext context, Object error, StackTrace? stack) {
    if (errorBuilder != null) return errorBuilder!(context, error, stack);
    return const ColoredBox(
      color: Color(0xff1A1A22),
      child: Center(
        child: Icon(Icons.movie_outlined, color: Colors.white54),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bundled = DemoBackend.instance.bundledAssets;
    final isBundled =
        !assetPath.startsWith('https://') &&
        (bundled.isEmpty || bundled.contains(assetPath));

    if (isBundled) {
      return Image.asset(
        assetPath,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: cacheWidth,
        errorBuilder: (ctx, err, stack) {
          final url = OtaContentService.instance.remoteCoverUrl(assetPath);
          if (url == null) return _fallback(ctx, err, stack);
          return Image.network(
            url,
            width: width,
            height: height,
            fit: fit,
            cacheWidth: cacheWidth,
            errorBuilder: _fallback,
          );
        },
      );
    }

    final url = OtaContentService.instance.remoteCoverUrl(assetPath);
    if (url == null) {
      return _fallback(context, StateError('No cover URL'), null);
    }
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      errorBuilder: _fallback,
    );
  }
}

import 'dart:convert';
import 'package:flutter/widgets.dart';

class AvatarHelper {
  /// Format and sanitize remote avatar URLs.
  /// Returns null for empty strings or inline base64 data URIs (use [imageProvider] instead).
  static String? formatUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    String url = rawUrl.trim();

    if (url.startsWith('data:image/')) {
      return null;
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }

    return null;
  }

  /// Build an [ImageProvider] supporting both HTTP(S) URLs and `data:image/...;base64,...` strings.
  static ImageProvider? imageProvider(String? rawSource) {
    if (rawSource == null || rawSource.trim().isEmpty) return null;
    final trimmed = rawSource.trim();

    if (trimmed.startsWith('data:image/')) {
      try {
        final commaIdx = trimmed.indexOf(',');
        final b64 = commaIdx >= 0 ? trimmed.substring(commaIdx + 1) : trimmed;
        return MemoryImage(base64Decode(b64));
      } catch (_) {
        return null;
      }
    }

    final url = formatUrl(trimmed);
    if (url != null) {
      return NetworkImage(url);
    }
    return null;
  }
}

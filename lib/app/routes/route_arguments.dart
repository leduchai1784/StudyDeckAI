/// Typed access to optional in-memory route data. Restored/deep links may have
/// no extra, or an extra with a different shape; never cast those blindly.
class RouteArguments {
  const RouteArguments(this.extra);

  final Object? extra;

  T? value<T>(String key) {
    final data = extra;
    if (data is! Map) return null;
    final result = data[key];
    return result is T ? result : null;
  }

  String? text(String key) {
    final result = value<String>(key);
    return result == null || result.trim().isEmpty ? null : result;
  }

  int index(String key) {
    final result = value<int>(key);
    return result != null && result >= 0 ? result : 0;
  }
}

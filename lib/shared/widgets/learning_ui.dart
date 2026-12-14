import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'custom_button.dart';
import 'app_back_button.dart';

/// Shared page rhythm, flexible content height and bounded tablet reading width.
class LearningPage extends StatelessWidget {
  const LearningPage(
      {super.key,
      required this.title,
      required this.children,
      this.actions,
      this.onRefresh,
      this.showAppBar = true,
      this.showBackButton = false});
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;
  final bool showBackButton;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    Widget body = LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
                child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: AppSpace.pageWidth),
                    child: Padding(
                        padding: EdgeInsets.all(
                            AppSpace.pagePadding(constraints.maxWidth)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children))))));
    if (onRefresh != null) {
      body = RefreshIndicator(onRefresh: onRefresh!, child: body);
    }
    return Scaffold(
        appBar: showAppBar
            ? AppBar(
                title: Text(title),
                actions: actions,
                automaticallyImplyLeading: false,
                leading: showBackButton ? const AppBackButton() : null)
            : null,
        body: SafeArea(top: !showAppBar, child: body));
  }
}

class LearningSection extends StatelessWidget {
  const LearningSection(this.title, {super.key, this.description, this.action});
  final String title;
  final String? description;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s24, bottom: AppSpace.s12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Semantics(
                  header: true,
                  child: Text(title,
                      style: Theme.of(context).textTheme.titleLarge))),
          if (action != null) action!
        ]),
        if (description != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(description!)
        ],
      ]));
}

/// Content determines each row's height; sibling cards share its full height.
class LearningGrid extends StatelessWidget {
  const LearningGrid({super.key, required this.children, this.compact = false});
  final List<Widget> children;
  final bool compact;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final minimum = (compact ? 140 : 280) * scale.clamp(1, 2);
        final columns =
            (constraints.maxWidth / minimum).floor().clamp(1, compact ? 2 : 3);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var start = 0;
                  start < children.length;
                  start += columns) ...[
                if (start > 0) const SizedBox(height: AppSpace.s16),
                if (columns == 1)
                  children[start]
                else
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var column = 0; column < columns; column++) ...[
                          if (column > 0) const SizedBox(width: AppSpace.s16),
                          Expanded(
                            child: start + column < children.length
                                ? children[start + column]
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ]);
      });
}

enum LearningStateKind {
  initial,
  loading,
  refreshing,
  empty,
  offline,
  error,
  unauthorized,
  sessionExpired,
  unavailable,
  permissionDenied
}

class LearningStatePanel extends StatelessWidget {
  const LearningStatePanel(
      {super.key, required this.kind, this.title, this.message, this.onRetry});
  final LearningStateKind kind;
  final String? title;
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final loading = kind == LearningStateKind.loading ||
        kind == LearningStateKind.refreshing;
    final (icon, label, detail) = switch (kind) {
      LearningStateKind.initial => (
          Icons.school_outlined,
          'Sẵn sàng học',
          'Chọn một nội dung để bắt đầu.'
        ),
      LearningStateKind.loading => (
          Icons.hourglass_empty,
          'Đang tải',
          'Đang tải dữ liệu của bạn…'
        ),
      LearningStateKind.refreshing => (
          Icons.refresh,
          'Đang cập nhật',
          'Đang cập nhật dữ liệu của bạn…'
        ),
      LearningStateKind.empty => (
          Icons.menu_book_outlined,
          'Chưa có dữ liệu',
          'Kết quả sẽ xuất hiện sau khi bạn học.'
        ),
      LearningStateKind.offline => (
          Icons.wifi_off,
          'Bạn đang ngoại tuyến',
          'Kiểm tra kết nối rồi thử lại. Dữ liệu đã lưu trên thiết bị vẫn được giữ.'
        ),
      LearningStateKind.error => (
          Icons.error_outline,
          'Chưa thể tải dữ liệu',
          'Vui lòng thử lại. Không có kết quả nào được tạo thay thế.'
        ),
      LearningStateKind.unauthorized => (
          Icons.lock_outline,
          'Cần đăng nhập',
          'Đăng nhập để truy cập dữ liệu của bạn.'
        ),
      LearningStateKind.sessionExpired => (
          Icons.lock_clock_outlined,
          'Phiên đăng nhập đã hết hạn',
          'Đăng nhập lại để tiếp tục.'
        ),
      LearningStateKind.unavailable => (
          Icons.auto_awesome_outlined,
          'AI chưa khả dụng',
          'Bạn vẫn có thể học và luyện tập. Phản hồi AI sẽ được bổ sung khi dịch vụ sẵn sàng.'
        ),
      LearningStateKind.permissionDenied => (
          Icons.mic_off_outlined,
          'Chưa được cấp quyền',
          'Mở cài đặt quyền của thiết bị để tiếp tục.'
        ),
    };
    return Semantics(
        container: true,
        liveRegion: true,
        child: Card(
            child: Padding(
                padding: const EdgeInsets.all(AppSpace.s24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (loading)
                    const CircularProgressIndicator()
                  else
                    Icon(icon,
                        color: Theme.of(context).colorScheme.primary,
                        size: AppDimensions.iconExtraLarge),
                  const SizedBox(height: AppSpace.s16),
                  Text(title ?? label,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center),
                  const SizedBox(height: AppSpace.s8),
                  Text(message ?? detail, textAlign: TextAlign.center),
                  if (onRetry != null && !loading) ...[
                    const SizedBox(height: AppSpace.s16),
                    CustomButton(
                        label: kind == LearningStateKind.unauthorized ||
                                kind == LearningStateKind.sessionExpired
                            ? 'Đăng nhập lại'
                            : 'Thử lại',
                        secondary: true,
                        onPressed: onRetry),
                  ],
                ]))));
  }
}

class LearningStat extends StatelessWidget {
  const LearningStat(
      {super.key,
      required this.label,
      required this.value,
      this.compact = false,
      required this.icon});
  final String label;
  final String value;
  final IconData icon;
  final bool compact;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: EdgeInsets.all(compact ? AppSpace.s16 : AppSpace.s20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (compact) ...[
              Row(children: [
                Icon(icon,
                    size: AppDimensions.iconSmall,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                    child: Text(value,
                        style: Theme.of(context).textTheme.titleLarge)),
              ]),
              const SizedBox(height: AppSpace.s4),
            ] else ...[
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: AppSpace.s12),
              Text(value, style: Theme.of(context).textTheme.headlineMedium),
            ],
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ])));
}

class LearningHero extends StatelessWidget {
  const LearningHero(
      {super.key,
      required this.title,
      required this.description,
      required this.icon,
      this.eyebrow});
  final String title;
  final String description;
  final IconData icon;
  final String? eyebrow;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
        color: colors.primary,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero)),
        child: Padding(
            padding: const EdgeInsets.all(AppSpace.s24),
            child: DefaultTextStyle(
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge!
                    .copyWith(color: colors.onPrimary),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon,
                          color: colors.onPrimary,
                          size: AppDimensions.iconExtraLarge),
                      const SizedBox(height: AppSpace.s20),
                      if (eyebrow != null) ...[
                        Text(eyebrow!),
                        const SizedBox(height: AppSpace.s8)
                      ],
                      Semantics(
                          header: true,
                          child: Text(title,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium!
                                  .copyWith(color: colors.onPrimary))),
                      const SizedBox(height: AppSpace.s8),
                      Text(description),
                    ]))));
  }
}

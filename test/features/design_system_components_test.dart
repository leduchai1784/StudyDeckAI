import 'dart:math' as math;
import 'dart:ui' show Tristate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme_mode_provider.dart';
import 'package:studydeck_ai/shared/widgets/design_system.dart';
import 'package:studydeck_ai/shared/widgets/theme_mode_picker.dart';
import 'package:studydeck_ai/shared/widgets/studydeck_logo_header.dart';
import 'package:studydeck_ai/shared/widgets/survey_progress_header.dart';

double contrast(Color a, Color b) =>
    (math.max(a.computeLuminance(), b.computeLuminance()) + .05) /
    (math.min(a.computeLuminance(), b.computeLuminance()) + .05);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('both palettes have readable semantic foregrounds and bundled type', () {
    expect(AppTheme.lightTheme.colorScheme.primary, const Color(0xFF293344));
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      final c = theme.colorScheme;
      for (final pair in [
        (c.onSurface, c.surface),
        (c.onSurfaceVariant, theme.scaffoldBackgroundColor),
        (c.onPrimary, c.primary),
        (c.onPrimaryContainer, c.primaryContainer),
        (c.onErrorContainer, c.errorContainer)
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      expect(theme.textTheme.bodyLarge!.fontFamily, AppTypography.fontFamily);
    }
    expect(AppTheme.darkTheme.brightness, Brightness.dark);
    expect(AppTheme.darkTheme.scaffoldBackgroundColor,
        isNot(AppTheme.lightTheme.scaffoldBackgroundColor));
  });

  test('saved appearance restores without reading or changing learner keys',
      () async {
    SharedPreferences.setMockInitialValues({
      ThemeModeController.preferenceKey: 'dark',
      'learner_progress_fixture': 'preserved'
    });
    final controller = ThemeModeController();
    addTearDown(controller.dispose);
    await controller.load();
    ThemeMode? loaded;
    controller.addListener((value) => loaded = value);
    expect(loaded, ThemeMode.dark);
    await controller.setMode(ThemeMode.light);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ThemeModeController.preferenceKey), 'light');
    expect(prefs.getString('learner_progress_fixture'), 'preserved');
  });

  testWidgets(
      'appearance picker switches the rendered theme and restores system',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
        child: Consumer(
            builder: (context, ref, _) => MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: ref.watch(themeModeProvider),
                home: const Scaffold(body: ThemeModePicker())))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giao diện'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tối'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(ThemeModePicker))).brightness,
        Brightness.dark);
    await tester.tap(find.text('Giao diện'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theo thiết bị'));
    await tester.pumpAndSettle();
    expect(
        (await SharedPreferences.getInstance())
            .getString(ThemeModeController.preferenceKey),
        'system');
  });

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('resolved control colors contrast dark=$dark width=$width',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        final colors = theme.colorScheme;
        Widget host(Widget child) => MaterialApp(
            theme: theme,
            builder: (context, body) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
                child: body!),
            home: Scaffold(body: child));
        await tester.pumpWidget(host(ListView(children: [
          PrimaryButton(
              key: const ValueKey('loading-primary'), label: 'Đang lưu',
              loading: true, onPressed: () {}),
          SecondaryButton(
              key: const ValueKey('loading-secondary'), label: 'Đang tải',
              loading: true, onPressed: () {}),
          SecondaryButton(
              key: const ValueKey('destructive-active'),
              label: 'Đăng xuất', destructive: true, onPressed: () {}),
          const SecondaryButton(
              key: ValueKey('destructive-disabled'),
              label: 'Chưa khả dụng', destructive: true, onPressed: null),
        ])));
        // Spinners intentionally never settle; advance controls' finite
        // animations while keeping their actual loading states visible.
        await tester.pump(const Duration(milliseconds: 250));
        Finder child(Finder parent, Finder widget) =>
            find.descendant(of: parent, matching: widget);
        Color fill(Finder control) =>
            tester.widget<Material>(child(control, find.byType(Material))).color!;
        for (final key in ['loading-primary', 'loading-secondary']) {
          final control = find.byKey(ValueKey(key));
          final spinner = tester.widget<CircularProgressIndicator>(
              child(control, find.byType(CircularProgressIndicator)));
          expect(fill(control), colors.surfaceContainerHighest);
          expect(spinner.color, colors.onSurfaceVariant);
          expect(contrast(spinner.color!, fill(control)), greaterThanOrEqualTo(3));
        }
        for (final active in [true, false]) {
          final control = find.byKey(ValueKey(
              active ? 'destructive-active' : 'destructive-disabled'));
          final button = tester.widget<OutlinedButton>(
              child(control, find.byType(OutlinedButton)));
          final foreground = tester.widget<RichText>(
              child(control, find.byType(RichText))).text.style!.color!;
          expect(button.onPressed != null, active);
          expect(fill(control),
              active ? colors.errorContainer : colors.surfaceContainerHighest);
          expect(foreground,
              active ? colors.onErrorContainer : colors.onSurfaceVariant);
          expect(contrast(foreground, fill(control)), greaterThanOrEqualTo(4.5));
        }

        await tester.pumpWidget(host(const Column(children: [
          SurveyProgressHeader(currentStep: 2, onBack: null),
        ])));
        await tester.pumpAndSettle();
        final caption = find.text('Câu hỏi 2 trên 4');
        final captionColor = tester.widget<RichText>(
            child(caption, find.byType(RichText))).text.style!.color!;
        expect(captionColor, colors.primary);
        expect(contrast(captionColor, theme.scaffoldBackgroundColor),
            greaterThanOrEqualTo(4.5));

        // Build the real header's asset-error callback with a synthetic error
        // rather than changing the original logo or forcing asset failures.
        final logo = tester.widget<Image>(find.byType(Image));
        await tester.pumpWidget(host(Builder(
            builder: (context) => logo.errorBuilder!(
                context, StateError('fixture asset unavailable'), null))));
        await tester.pumpAndSettle();
        final fallback = find.byIcon(Icons.style);
        final icon = tester.widget<Icon>(fallback);
        final container = tester.element(fallback)
            .findAncestorWidgetOfExactType<Container>()!;
        final background = (container.decoration! as BoxDecoration).color!;
        expect(icon.color, colors.onPrimary);
        expect(background, colors.primary);
        expect(contrast(icon.color!, background), greaterThanOrEqualTo(3));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0, 800.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('components fit dark=$dark width=$width scale=$scale',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(MaterialApp(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: Scaffold(
                  body: SafeArea(
                      child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OnboardingProgressBar(
                          currentStep: 2, totalSteps: 6),
                      PrimaryButton(
                          label: 'Lưu lựa chọn và tiếp tục hành trình học tập',
                          onPressed: () {}),
                      SecondaryButton(
                          label: 'Chọn lại mục tiêu học tập', onPressed: () {}),
                      GoogleSignInButton(onPressed: () {}),
                      SelectionCard(
                          title:
                              'Học để giao tiếp tự tin trong công việc hàng ngày',
                          subtitle:
                              'Lựa chọn dài phải xuống dòng đầy đủ và giữ nguyên cỡ chữ.',
                          icon: Icons.school_outlined,
                          selected: true,
                          onPressed: () {}),
                      Wrap(spacing: 8, children: [
                        for (final area in LearningArea.values)
                          SkillChip(
                              area: area,
                              label: area.name,
                              selected: true,
                              onSelected: (_) {})
                      ]),
                      const EmptyState(),
                      ErrorState(onRetry: () {}),
                      OfflineState(onRetry: () {}),
                    ]),
              )))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final text in tester.widgetList<Text>(find.byType(Text))) {
            expect(text.maxLines, isNull);
          }
          final context = tester.element(find.byType(SelectionCard));
          for (final area in LearningArea.values) {
            expect(
                contrast(
                    area.foregroundFor(context), area.backgroundFor(context)),
                greaterThanOrEqualTo(4.5),
                reason: '$area dark=$dark');
          }
          for (final b in [
            find.byType(FilledButton).first,
            find.byType(OutlinedButton).first
          ]) {
            expect(tester.getSize(b).height, greaterThanOrEqualTo(52));
          }
        });
      }
    }

    testWidgets(
        'radio/multi selection and disabled/loading cannot submit dark=$dark',
        (tester) async {
      var calls = 0;
      var selected = false;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: StatefulBuilder(
              builder: (context, update) => Scaffold(
                      body: ListView(children: [
                    PrimaryButton(
                        label: 'Đang lưu',
                        loading: true,
                        onPressed: () => calls++),
                    GoogleSignInButton(loading: true, onPressed: () => calls++),
                    SelectionCard(
                        key: const ValueKey('multi'),
                        title: 'Writing',
                        icon: Icons.edit,
                        multiple: true,
                        selected: selected,
                        onPressed: () => update(() => selected = !selected)),
                    const SelectionCard(
                        title: 'Không khả dụng',
                        icon: Icons.school,
                        selected: false,
                        onPressed: null),
                    ErrorState(onRetry: () => calls++),
                  ])))));
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull);
      expect(
          tester
              .widget<OutlinedButton>(find.byType(OutlinedButton).first)
              .onPressed,
          isNull);
      await tester.tap(find.text('Writing'));
      await tester.pump();
      expect(selected, isTrue);
      expect(
          tester
              .getSemantics(find.byKey(const ValueKey('multi')))
              .flagsCollection
              .isSelected,
          Tristate.isTrue);
      await tester.tap(find.text('Thử lại'));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    });
  }
}

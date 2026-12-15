import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../app/theme_mode_provider.dart';

String themeModeLabel(ThemeMode mode) => switch (mode) {
      ThemeMode.system => 'Theo thiết bị',
      ThemeMode.light => 'Sáng',
      ThemeMode.dark => 'Tối',
    };

class ThemeModePicker extends ConsumerWidget {
  const ThemeModePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        leading: const Icon(Icons.brightness_6_outlined),
        title: const Text('Giao diện'),
        subtitle: Text(themeModeLabel(ref.watch(themeModeProvider))),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          final mode = await showModalBottomSheet<ThemeMode>(
            context: context,
            showDragHandle: true,
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            builder: (context) => SafeArea(
                child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Giao diện',
                    style: Theme.of(context).textTheme.titleLarge),
                for (final mode in ThemeMode.values)
                  ListTile(
                      title: Text(themeModeLabel(mode)),
                      selected: ref.read(themeModeProvider) == mode,
                      trailing: ref.read(themeModeProvider) == mode
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () => Navigator.pop(context, mode)),
              ]),
            )),
          );
          if (mode == null || !context.mounted) return;
          try {
            await ref.read(themeModeProvider.notifier).setMode(mode);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Chưa lưu được giao diện. Vui lòng thử lại.')));
            }
          }
        },
      );
}

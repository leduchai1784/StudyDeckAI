import 'package:flutter/material.dart';

import '../../services/roadmap_preferences_service.dart';

/// Shared edit-only priority selector. Empty means the learner explicitly
/// wants all skills eligible; legacy saved larger sets are never truncated.
class PreferredSkillsPicker extends StatefulWidget {
  const PreferredSkillsPicker({
    super.key,
    required this.skills,
    required this.onChanged,
    this.enabled = true,
  });

  final Set<String> skills;
  final ValueChanged<Set<String>> onChanged;
  final bool enabled;

  @override
  State<PreferredSkillsPicker> createState() => _PreferredSkillsPickerState();
}

class _PreferredSkillsPickerState extends State<PreferredSkillsPicker> {
  bool _limitNotice = false;

  void _select(String key, bool selected) {
    if (!widget.enabled) return;
    final next = {...widget.skills};
    if (selected && !next.contains(key) &&
        next.length >= RoadmapPreferencesService.maxPreferredSkills) {
      setState(() => _limitNotice = true);
      return;
    }
    setState(() => _limitNotice = false);
    if (selected) {
      next.add(key);
    } else {
      next.remove(key);
    }
    widget.onChanged(Set.unmodifiable(next));
  }

  @override
  Widget build(BuildContext context) {
    const max = RoadmapPreferencesService.maxPreferredSkills;
    final legacy = widget.skills.length > max;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            legacy
                ? 'Đang ưu tiên ${widget.skills.length} kỹ năng. Bỏ bớt còn tối đa $max hoặc chọn học đều.'
                : _limitNotice
                    ? 'Chỉ chọn tối đa $max kỹ năng ưu tiên.'
                    : 'Chọn tối đa $max kỹ năng hoặc học đều.',
            key: const ValueKey('preferred-skills-notice'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: legacy || _limitNotice ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          FilterChip(
            key: const ValueKey('preferred-skills-all'),
            label: const Text('Học đều tất cả'),
            selected: widget.skills.isEmpty,
            onSelected: !widget.enabled ? null : (_) {
              setState(() => _limitNotice = false);
              widget.onChanged(const <String>{});
            },
          ),
          for (final entry in RoadmapPreferencesService.skillLabels.entries)
            FilterChip(
              key: ValueKey('preferred-skill-${entry.key}'),
              label: Text(entry.value),
              selected: widget.skills.contains(entry.key),
              onSelected: !widget.enabled ? null : (selected) => _select(entry.key, selected),
            ),
        ]),
      ],
    );
  }
}

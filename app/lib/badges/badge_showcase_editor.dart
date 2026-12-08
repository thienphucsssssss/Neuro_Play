import 'package:material_ui/material_ui.dart';

import 'badge_controller.dart';
import 'badge_icon.dart';
import 'badge_models.dart';
import 'badge_widgets.dart';

Future<void> editBadgeShowcase(
  BuildContext context,
  BadgeController controller,
) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _BadgeShowcaseEditor(controller: controller),
);

class _BadgeShowcaseEditor extends StatefulWidget {
  const _BadgeShowcaseEditor({required this.controller});

  final BadgeController controller;

  @override
  State<_BadgeShowcaseEditor> createState() => _BadgeShowcaseEditorState();
}

class _BadgeShowcaseEditorState extends State<_BadgeShowcaseEditor> {
  static const _slotCount = 3;
  List<BadgeShowcaseEntry?>? _draft;
  int? _selectedSlot;
  bool _saving = false;
  bool _failed = false;

  void _choose(int index, BadgeShowcaseEntry badge) => setState(() {
    _draft![index] = badge;
    _selectedSlot = null;
    _failed = false;
  });

  void _moveLeft(int index) => setState(() {
    final previous = _draft![index - 1];
    _draft![index - 1] = _draft![index];
    _draft![index] = previous;
    _selectedSlot = null;
    _failed = false;
  });

  void _remove(int index) => setState(() {
    _draft![index] = null;
    _selectedSlot = null;
    _failed = false;
  });

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final saved = await widget.controller.saveShowcase([
      for (final badge in _draft!)
        if (badge != null) badge.badgeId,
    ]);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .72,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          final snapshot = controller.snapshot;
          final type = Theme.of(context).textTheme;
          final colors = Theme.of(context).colorScheme;
          if (_draft == null && snapshot != null) {
            _draft = List.generate(
              _slotCount,
              (index) => index < snapshot.showcase.length
                  ? snapshot.showcase[index]
                  : null,
            );
          }
          final draft = _draft;
          final firstEmpty = draft?.indexOf(null) ?? -1;
          final target = _selectedSlot ?? (firstEmpty < 0 ? null : firstEmpty);
          final selectedIds =
              draft
                  ?.whereType<BadgeShowcaseEntry>()
                  .map((badge) => badge.badgeId)
                  .toSet() ??
              const <String>{};
          final choices = [
            if (snapshot != null)
              for (final badge in snapshot.enabledCatalog)
                if (snapshot.progressFor(badge.id).tier case final tier
                    when tier > 0)
                  BadgeShowcaseEntry(
                    badgeId: badge.id,
                    nameVi: badge.nameVi,
                    icon: badge.icon,
                    tier: tier,
                  ),
          ];

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Trang trí huy hiệu', style: type.titleLarge),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      if (draft == null && controller.isLoading)
                        const LinearProgressIndicator(
                          semanticsLabel: 'Đang tải huy hiệu',
                        )
                      else if (draft == null)
                        BadgeLoadError(onRetry: controller.refresh)
                      else ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var index = 0; index < _slotCount; index++)
                              Expanded(child: _slot(index, draft[index])),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (choices.isEmpty)
                          const Text('Bạn chưa mở khóa huy hiệu nào.')
                        else ...[
                          Text('Huy hiệu đã mở khóa', style: type.titleMedium),
                          if (target == null)
                            const Text('Chạm vào huy hiệu phía trên để thay.'),
                          for (final badge in choices)
                            _choice(
                              badge,
                              selected: selectedIds.contains(badge.badgeId),
                              target: target,
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
                if (_failed)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Chưa lưu được huy hiệu. Hãy thử lại.',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _saving || draft == null ? null : _save,
                  child: Text(_saving ? 'Đang lưu…' : 'Lưu'),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _choice(
    BadgeShowcaseEntry badge, {
    required bool selected,
    required int? target,
  }) {
    final canChoose = !_saving && !selected && target != null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: BadgeIcon(icon: badge.icon, tier: badge.tier, size: 40),
      title: Text(badge.nameVi),
      subtitle: Text('Cấp ${badgeTierLabel(badge.tier)}'),
      trailing: selected ? const Icon(Icons.check) : null,
      selected: selected,
      enabled: canChoose,
      onTap: canChoose ? () => _choose(target, badge) : null,
    );
  }

  Widget _slot(int index, BadgeShowcaseEntry? badge) {
    final colors = Theme.of(context).colorScheme;
    final selected = _selectedSlot == index;
    return Column(
      children: [
        IconButton(
          tooltip: badge == null
              ? 'Thêm huy hiệu vào vị trí ${index + 1}'
              : 'Thay ${badge.nameVi}',
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            backgroundColor: selected ? colors.secondaryContainer : null,
          ),
          onPressed: _saving
              ? null
              : () => setState(() => _selectedSlot = index),
          icon: badge == null
              ? const Icon(Icons.add_circle_outline)
              : BadgeIcon(icon: badge.icon, tier: badge.tier, size: 36),
        ),
        if (badge != null)
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              if (index > 0)
                IconButton(
                  tooltip: 'Đưa ${badge.nameVi} sang trái',
                  onPressed: _saving ? null : () => _moveLeft(index),
                  icon: const Icon(Icons.arrow_back),
                ),
              IconButton(
                tooltip: 'Bỏ ${badge.nameVi}',
                onPressed: _saving ? null : () => _remove(index),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
      ],
    );
  }
}

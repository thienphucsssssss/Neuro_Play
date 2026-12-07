import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../core/neuro_theme.dart';
import 'score_widgets.dart';

class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({required this.user, super.key});

  final AuthUser user;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  static const _storage = FlutterSecureStorage();
  static const _names = ['Minh', 'An', 'Linh', 'Robot'];
  int? _choice;
  String get _key => 'neuro_play_profile_avatar_${widget.user.id}';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final choice = int.tryParse(await _storage.read(key: _key) ?? '');
      if (mounted && choice != null && choice >= 0 && choice < _names.length) {
        setState(() => _choice = choice);
      }
    } on Exception {
      // The default portrait is available even if storage cannot be read.
    }
  }

  Future<void> _choose() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'Chọn ảnh đại diện',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 12,
              children: [
                for (final (index, name) in _names.indexed)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.pop(context, index),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          _Portrait(index: index, size: 64),
                          Text(name),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      await _storage.write(key: _key, value: '$choice');
      if (mounted) setState(() => _choice = choice);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa lưu được ảnh đại diện. Hãy thử lại.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.user.avatarUrl;
    return SizedBox(
      width: 78,
      height: 78,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: NeuroTheme.card,
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: _choice == null && url != null && url.isNotEmpty
                    ? ScoreAvatar(
                        name: widget.user.displayName,
                        url: url,
                        size: 68,
                      )
                    : _Portrait(index: _choice ?? 0, size: 68),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: IconButton(
              tooltip: 'Đổi ảnh đại diện',
              onPressed: _choose,
              padding: EdgeInsets.zero,
              icon: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NeuroTheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: NeuroTheme.card, width: 2),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait({required this.index, required this.size});

  final int index;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: SizedBox.square(
      dimension: size,
      child: OverflowBox(
        maxWidth: size * 2,
        maxHeight: size * 2,
        alignment: Alignment(index.isEven ? -1 : 1, index < 2 ? -1 : 1),
        child: Image.asset(
          'assets/home/profile-portraits.png',
          width: size * 2,
          height: size * 2,
          excludeFromSemantics: true,
          fit: BoxFit.fill,
        ),
      ),
    ),
  );
}

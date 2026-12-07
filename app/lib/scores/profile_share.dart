import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../core/neuro_theme.dart';
import 'profile_api.dart';
import 'profile_avatar.dart';
import 'score_widgets.dart';

Future<void> shareCapturedCard(GlobalKey preview) async {
  await WidgetsBinding.instance.endOfFrame;
  final boundary = preview.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) {
    throw StateError('Preview unavailable');
  }
  final picture = await boundary.toImage(pixelRatio: 2);
  try {
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('No preview image');
    await const MethodChannel('neuro_play/profile_share').invokeMethod<void>(
      'shareImage',
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
    );
  } finally {
    picture.dispose();
  }
}

class ProfileShareSheet extends StatefulWidget {
  const ProfileShareSheet({
    required this.user,
    required this.details,
    required this.portrait,
    required this.level,
    required this.streak,
    required this.totalScore,
    super.key,
  });

  final AuthUser user;
  final ProfileDetails details;
  final ProfilePortrait portrait;
  final int? level;
  final int? streak;
  final int? totalScore;

  @override
  State<ProfileShareSheet> createState() => _ProfileShareSheetState();
}

class _ProfileShareSheetState extends State<ProfileShareSheet> {
  final _preview = GlobalKey();
  final _selected = <int>{};
  bool _sharing = false;
  bool _failed = false;

  Future<void> _share() async {
    setState(() {
      _sharing = true;
      _failed = false;
    });
    try {
      await shareCapturedCard(_preview);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final metrics = <(String, String)>[
      if (widget.level case final level?) ('Cấp', '$level'),
      if (widget.streak case final streak?) ('Chuỗi điểm danh', '$streak ngày'),
      if (widget.totalScore case final score?)
        ('Tổng điểm', scoreNumber(score)),
      ('Ván trong tuần', '${widget.details.weeklyRounds}'),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text('Chia sẻ hồ sơ', style: type.titleLarge),
            const Text('Chọn các chỉ số bạn muốn đưa vào ảnh.'),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: RepaintBoundary(
                  key: _preview,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: NeuroTheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          Text(
                            'Neuro Play',
                            style: type.labelLarge,
                            textAlign: TextAlign.center,
                          ),
                          Center(
                            child: ProfilePicture(
                              user: widget.user,
                              portrait: widget.portrait,
                              size: 56,
                            ),
                          ),
                          Text(
                            widget.details.displayName,
                            style: type.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          if (_selected.isNotEmpty)
                            Wrap(
                              spacing: 12,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final i in _selected)
                                  Text(
                                    '${metrics[i].$1} · ${metrics[i].$2}',
                                    style: type.labelLarge,
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final (index, metric) in metrics.indexed)
                  FilterChip(
                    label: Text(metric.$1),
                    selected: _selected.contains(index),
                    onSelected: _sharing
                        ? null
                        : (selected) => setState(() {
                            if (selected) {
                              _selected.add(index);
                            } else {
                              _selected.remove(index);
                            }
                          }),
                  ),
              ],
            ),
            if (_failed)
              const Text(
                'Chưa mở được bảng chia sẻ. Hãy thử lại.',
                style: TextStyle(color: NeuroTheme.error),
              ),
            FilledButton.icon(
              onPressed: _sharing ? null : _share,
              icon: const Icon(Icons.share_outlined),
              label: Text(_sharing ? 'Đang chuẩn bị…' : 'Chia sẻ ảnh'),
            ),
          ],
        ),
      ),
    );
  }
}

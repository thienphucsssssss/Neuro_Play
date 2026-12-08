import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../badges/badge_showcase.dart';
import '../core/neuro_theme.dart';
import '../sudoku/sudoku_board.dart';
import '../sudoku/sudoku_grid.dart';
import '../sudoku/sudoku_keypad.dart';
import '../sudoku/sudoku_puzzle.dart';
import 'elo_badge.dart';
import 'elo_leaderboard_screen.dart';
import 'match_api.dart';
import 'match_controller.dart';

class MatchScreen extends StatefulWidget {
  const MatchScreen({required this.controller, super.key});

  final MatchController controller;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final _username = TextEditingController();
  final _form = GlobalKey<FormState>();
  SudokuDifficulty _difficulty = SudokuDifficulty.easy;
  String? _selected;
  String? _refreshError;

  MatchController get controller => widget.controller;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshError = null);
    try {
      await controller.refresh();
    } on AuthRequestException catch (error) {
      if (mounted) setState(() => _refreshError = error.message);
    }
  }

  Future<void> _invite() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await controller.invite(_username.text.trim().toLowerCase(), _difficulty);
    if (mounted && controller.message == null) _username.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      _selected ??= controller.active?.id;
      final current = controller.match(_selected ?? '');
      return Scaffold(
        appBar: AppBar(
          title: const Text('Thách đấu Sudoku'),
          actions: [
            if (current == null)
              IconButton(
                tooltip: 'Tải lại lời mời',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: current == null
                  ? _lobby(context)
                  : _MatchRound(
                      key: ValueKey(current.id),
                      match: current,
                      controller: controller,
                      onLobby: () => setState(() => _selected = null),
                    ),
            ),
          ),
        ),
      );
    },
  );

  Widget _lobby(BuildContext context) => ListView(
    padding: const EdgeInsets.all(NeuroTheme.gutter),
    children: [
      if (!controller.connected)
        const _Notice(Icons.cloud_off_outlined, 'Đang kết nối thách đấu…'),
      if (_refreshError ?? controller.message case final message?)
        _Notice(Icons.info_outline, message),
      if (controller.api case final EloLeaderboardApi api) ...[
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  EloLeaderboardScreen(api: api, auth: controller.auth),
            ),
          ),
          icon: const Icon(Icons.leaderboard_outlined),
          label: const Text('Bảng ELO'),
        ),
        const SizedBox(height: 12),
      ],
      if (controller.invitations.isNotEmpty) ...[
        Text('Lời mời', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final match in controller.invitations) ...[
          ListTile(
            tileColor: NeuroTheme.card,
            leading: Icon(
              match.isHost ? Icons.outbox_outlined : Icons.inbox_outlined,
            ),
            title: Text('@${match.opponent.username}'),
            subtitle: Text(
              '${match.isHost ? 'Đã gửi' : 'Đã mời bạn'} · ${match.difficulty.label}',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              if (match.isHost)
                TextButton(
                  onPressed: controller.sending
                      ? null
                      : () => controller.decide(match.id, MatchDecision.cancel),
                  child: const Text('Hủy lời mời'),
                )
              else ...[
                FilledButton(
                  onPressed: controller.sending
                      ? null
                      : () async {
                          await controller.decide(
                            match.id,
                            MatchDecision.accept,
                          );
                          if (mounted &&
                              controller.match(match.id)?.active == true) {
                            setState(() => _selected = match.id);
                          }
                        },
                  child: const Text('Chấp nhận'),
                ),
                TextButton(
                  onPressed: controller.sending
                      ? null
                      : () =>
                            controller.decide(match.id, MatchDecision.decline),
                  child: const Text('Từ chối'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 16),
      ],
      Text('Mời bạn chơi', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text(
        'Hai người giải cùng một đề. Hoàn thành và so tài qua điểm, thời gian và ELO.',
      ),
      const SizedBox(height: 16),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('match-username'),
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'Tên tài khoản đối thủ',
                prefixIcon: Icon(Icons.person_search_outlined),
              ),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              maxLength: 32,
              validator: (value) =>
                  RegExp(r'^[a-zA-Z0-9_]{3,32}$').hasMatch(value?.trim() ?? '')
                  ? null
                  : 'Nhập tên tài khoản hợp lệ.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final difficulty in SudokuDifficulty.values)
                  ChoiceChip(
                    label: Text(difficulty.label),
                    selected: _difficulty == difficulty,
                    onSelected: (_) => setState(() => _difficulty = difficulty),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: controller.sending ? null : _invite,
              icon: const Icon(Icons.send_outlined),
              label: const Text('Gửi lời mời'),
            ),
          ],
        ),
      ),
      if (controller.recent.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('Trận gần đây', style: Theme.of(context).textTheme.titleLarge),
        for (final match in controller.recent) _recentMatch(match),
      ],
    ],
  );

  Widget _recentMatch(MatchSnapshot match) {
    final rating = match.rating;
    final decided = rating != null && rating.outcome != MatchOutcome.cancelled;
    return ListTile(
      onTap: () => setState(() => _selected = match.id),
      leading: decided
          ? _OutcomeMark(outcome: rating.outcome, size: 40)
          : const Icon(Icons.history),
      title: Text('@${match.opponent.username}'),
      subtitle: Text(
        decided
            ? match.difficulty.label
            : '${_endStatus(match)} · ${match.difficulty.label}',
      ),
      trailing: decided
          ? EloDeltaBadge(delta: rating.after - rating.before)
          : const Icon(Icons.chevron_right),
    );
  }
}

class _MatchRound extends StatefulWidget {
  const _MatchRound({
    required this.match,
    required this.controller,
    required this.onLobby,
    super.key,
  });

  final MatchSnapshot match;
  final MatchController controller;
  final VoidCallback onLobby;

  @override
  State<_MatchRound> createState() => _MatchRoundState();
}

class _MatchRoundState extends State<_MatchRound> {
  SudokuBoard? _board;
  Timer? _clock;
  MatchSnapshot get match => widget.match;
  MatchController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _syncBoard();
    _syncClock();
  }

  @override
  void didUpdateWidget(_MatchRound oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.match.revision != match.revision) {
      _syncBoard();
      _syncClock();
    }
  }

  void _syncBoard() {
    if (match.puzzle case final puzzle?) {
      final board = _board ??= SudokuBoard(puzzle);
      board.restoreValues(match.board!, match.wrongCells);
    }
  }

  void _syncClock() {
    if (match.status == MatchStatus.countdown ||
        match.status == MatchStatus.playing) {
      _clock ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => setState(() {}),
      );
    } else {
      _clock?.cancel();
      _clock = null;
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _forfeit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ cuộc?'),
        content: const Text(
          'Đối thủ sẽ thắng và ELO của bạn sẽ được cập nhật.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xác nhận bỏ cuộc'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await controller.decide(match.id, MatchDecision.forfeit);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(NeuroTheme.gutter),
    children: [
      if (match.active)
        _participants()
      else
        Text(
          '@${match.opponent.username} · ${match.difficulty.label}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      const SizedBox(height: 8),
      if (match.active && !controller.joined(match.id))
        const _Notice(Icons.cloud_off_outlined, 'Đang kết nối lại…'),
      if (controller.message case final message?)
        _Notice(Icons.info_outline, message),
      switch (match.status) {
        MatchStatus.waiting => _waiting(),
        MatchStatus.countdown => _countdown(),
        MatchStatus.playing => _playing(),
        MatchStatus.ended => _result(),
        MatchStatus.invited => const _Notice(
          Icons.hourglass_top,
          'Đang chờ phản hồi.',
        ),
      },
    ],
  );

  Widget _participants() {
    final type = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final player in [match.me, match.opponent])
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '@${player.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.titleMedium,
                ),
                BadgeShowcaseStrip(badges: player.showcase, iconSize: 18),
              ],
            ),
          ),
        Text(match.difficulty.label, style: type.bodyMedium),
      ],
    );
  }

  Widget _waiting() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Notice(
        match.opponent.ready ? Icons.check_circle_outline : Icons.hourglass_top,
        match.opponent.ready
            ? 'Đối thủ đã sẵn sàng.'
            : 'Đang chờ đối thủ sẵn sàng.',
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: controller.joined(match.id) && !match.me.ready
            ? () => controller.ready(match.id)
            : null,
        child: Text(match.me.ready ? 'Bạn đã sẵn sàng' : 'Sẵn sàng'),
      ),
    ],
  );

  Widget _countdown() {
    final seconds = ((match.startsAt! - controller.serverNow) / 1000)
        .ceil()
        .clamp(0, 3);
    return _Notice(
      Icons.timer_outlined,
      seconds > 0 ? 'Bắt đầu sau $seconds giây' : 'Đang mở đề…',
    );
  }

  Widget _playing() {
    final board = _board!;
    final filled = match.puzzle!.where((value) => value == 0).length;
    final seconds =
        match.me.durationSec ??
        ((controller.serverNow - match.startsAt!) ~/ 1000).clamp(0, 1200);
    final canPlay =
        match.me.durationSec == null &&
        controller.joined(match.id) &&
        !controller.moving(match.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(
              'Thời gian ${_time(seconds)}',
              style: const TextStyle(fontFeatures: NeuroTheme.digits),
            ),
            Text('Lỗi ${match.me.mistakes}'),
            Text('Đối thủ ${match.opponent.correctCells}/$filled ô đúng'),
          ],
        ),
        const SizedBox(height: 8),
        if (match.me.durationSec != null) ...[
          _Notice(Icons.task_alt, 'Đã hoàn thành · ${match.me.score} điểm'),
          const SizedBox(height: 8),
          const Text('Đang chờ kết quả của đối thủ.'),
        ] else ...[
          SudokuGrid(
            board: board,
            onSelect: (index) => setState(() => board.selected = index),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: const Text('Ghi chú'),
              selected: board.noteMode,
              onSelected: canPlay
                  ? (value) => setState(() => board.noteMode = value)
                  : null,
            ),
          ),
          SudokuKeypad(
            digitsEnabled: canPlay && board.canEdit,
            eraseEnabled: canPlay && board.canEdit,
            onDigit: (digit) {
              if (board.noteMode) {
                setState(() => board.enter(digit));
              } else {
                unawaited(controller.move(match.id, board.selected!, digit));
              }
            },
            onErase: () {
              final index = board.selected!;
              if (board.valueAt(index) == 0) {
                setState(board.erase);
              } else {
                unawaited(controller.move(match.id, index, 0));
              }
            },
          ),
          TextButton(
            onPressed: controller.sending || !controller.joined(match.id)
                ? null
                : _forfeit,
            child: const Text('Bỏ cuộc'),
          ),
        ],
      ],
    );
  }

  Widget _result() {
    final rating = match.rating;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rating == null || rating.outcome == MatchOutcome.cancelled)
          _Notice(Icons.info_outline, _endStatus(match)),
        if (rating != null) ...[
          _RatingResult(rating: rating),
          const SizedBox(height: 8),
        ],
        if (match.startsAt != null)
          for (final (label, player) in [
            ('Bạn', match.me),
            ('@${match.opponent.username}', match.opponent),
          ])
            ListTile(
              title: Text(label),
              subtitle: Text(
                player.durationSec == null
                    ? 'Chưa hoàn thành · ${player.mistakes} lỗi'
                    : '${player.score} điểm · ${_time(player.durationSec!)} · ${player.mistakes} lỗi',
              ),
            ),
        if (match.reason
            case 'forfeit' || 'disconnected' || 'deadline' || 'no_contest')
          Text(switch (match.reason) {
            'forfeit' => 'Trận kết thúc do một người bỏ cuộc.',
            'disconnected' => 'Trận kết thúc sau khi hết thời gian nối lại.',
            'deadline' => 'Trận kết thúc khi hết giờ.',
            _ => 'Trận kết thúc mà chưa có kết quả tính ELO.',
          }),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: widget.onLobby,
          child: const Text('Về sảnh thách đấu'),
        ),
      ],
    );
  }
}

String _time(int seconds) =>
    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

String _endStatus(MatchSnapshot match) => switch (match.reason) {
  'declined' => 'Lời mời đã bị từ chối',
  'invite_expired' => 'Lời mời đã hết hạn',
  'ready_expired' => 'Hết thời gian sẵn sàng',
  _ => 'Trận đã hủy',
};

class _RatingResult extends StatelessWidget {
  const _RatingResult({required this.rating});

  final MatchRating rating;

  @override
  Widget build(BuildContext context) {
    final delta = EloDeltaBadge(delta: rating.after - rating.before);
    final type = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.card,
        border: Border.all(color: NeuroTheme.rule),
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            if (rating.outcome != MatchOutcome.cancelled)
              _OutcomeMark(outcome: rating.outcome, size: 56, announce: true),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      'ELO',
                      style: type.labelMedium?.copyWith(
                        color: NeuroTheme.muted,
                      ),
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Semantics(
                        label: 'ELO hiện tại ${rating.after}',
                        excludeSemantics: true,
                        child: Text(
                          '${rating.after}',
                          style: NeuroTheme.score.copyWith(color: delta.color),
                        ),
                      ),
                      delta,
                    ],
                  ),
                  Text(
                    'Trước trận ${rating.before}',
                    style: type.bodySmall?.copyWith(color: NeuroTheme.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutcomeMark extends StatelessWidget {
  const _OutcomeMark({
    required this.outcome,
    required this.size,
    this.announce = false,
  });

  final MatchOutcome outcome;
  final double size;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final (glyph, label, color, fill) = switch (outcome) {
      MatchOutcome.win => (
        '✓',
        'Thắng',
        NeuroTheme.success,
        NeuroTheme.successFill,
      ),
      MatchOutcome.loss => (
        '✕',
        'Thua',
        NeuroTheme.error,
        NeuroTheme.errorFill,
      ),
      MatchOutcome.draw => ('=', 'Hòa', NeuroTheme.muted, NeuroTheme.inset),
      MatchOutcome.cancelled => (
        '–',
        'Trận đã hủy',
        NeuroTheme.muted,
        NeuroTheme.inset,
      ),
    };
    return Semantics(
      label: label,
      excludeSemantics: true,
      liveRegion: announce,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            glyph,
            style: TextStyle(
              color: color,
              fontSize: size / 2,
              height: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: ListTile(
      tileColor: NeuroTheme.card,
      leading: Icon(icon, color: NeuroTheme.primary),
      title: Text(label),
    ),
  );
}

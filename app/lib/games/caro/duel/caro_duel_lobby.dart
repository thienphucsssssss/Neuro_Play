import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../auth/auth_controller.dart';
import '../../../badges/badge_showcase.dart';
import '../../../core/neuro_theme.dart';
import '../../../matches/elo_badge.dart';
import '../../../matches/match_api.dart';
import '../caro_board.dart';
import '../caro_grid.dart';
import '../caro_zoom.dart';
import 'caro_duel_api.dart';
import 'caro_duel_controller.dart';

class CaroDuelLobby extends StatefulWidget {
  const CaroDuelLobby({this.onOpenLeaderboard, this.api, super.key});

  final VoidCallback? onOpenLeaderboard;
  final CaroDuelApi? api;

  @override
  State<CaroDuelLobby> createState() => _CaroDuelLobbyState();
}

class _CaroDuelLobbyState extends State<CaroDuelLobby> {
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  late final AppLifecycleListener _lifecycle;
  late final CaroDuelController _controller;
  CaroDuelHttpApi? _ownedApi;
  String? _viewedMatch;
  bool _stayInLobby = false;

  @override
  void initState() {
    super.initState();
    final api = widget.api ?? (_ownedApi = CaroDuelHttpApi());
    _controller = CaroDuelController(
      api: api,
      auth: context.read<AuthController>(),
    );
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) =>
          _controller.setForeground(state == AppLifecycleState.resumed),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.start();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.dispose();
    _ownedApi?.close();
    _name.dispose();
    super.dispose();
  }

  void _openMatch(String id) => setState(() {
    _stayInLobby = false;
    _viewedMatch = id;
  });

  void _showLobby() => setState(() {
    _stayInLobby = true;
    _viewedMatch = null;
  });

  Future<void> _invite() async {
    if (_form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    await _controller.invite(_name.text.trim().toLowerCase());
    if (mounted && _controller.message == null) _name.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final active = _controller.active;
      if (!_stayInLobby && active != null && _viewedMatch == null) {
        _viewedMatch = active.id;
      }
      final current = _viewedMatch == null
          ? null
          : _controller.match(_viewedMatch!);
      return PopScope(
        canPop: current == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && current != null) _showLobby();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: current != null ? BackButton(onPressed: _showLobby) : null,
            title: Text(current == null ? 'Caro đối kháng' : 'Trận Caro 1–1'),
            actions: [
              if (current == null)
                IconButton(
                  tooltip: 'Tải lại lời mời',
                  onPressed: () {
                    unawaited(_controller.refresh());
                    unawaited(_controller.connect());
                  },
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: current == null
                    ? _lobby(active)
                    : _CaroDuelRound(
                        key: ValueKey(current.id),
                        match: current,
                        controller: _controller,
                        onLobby: _showLobby,
                        onOpenLeaderboard: widget.onOpenLeaderboard,
                      ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _lobby(CaroDuel? active) {
    final invitations = _controller.invitations;
    final recent = _controller.recent;
    final type = Theme.of(context).textTheme;
    final elo = recent
        .map((match) => match.rating)
        .whereType<MatchRating>()
        .where((rating) => rating.outcome != MatchOutcome.cancelled)
        .firstOrNull
        ?.after;
    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(NeuroTheme.gutter),
        children: [
          _CaroHero(elo: elo, onOpenLeaderboard: widget.onOpenLeaderboard),
          if (!_controller.connected && !_controller.loading) ...[
            const SizedBox(height: 12),
            const _DuelNotice(
              icon: Icons.cloud_off_outlined,
              text: 'Đang kết nối lại. Lời mời có thể cập nhật chậm.',
            ),
          ],
          if (_controller.message case final message?) ...[
            const SizedBox(height: 12),
            _DuelNotice(icon: Icons.info_outline, text: message),
          ],
          if (active != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _openMatch(active.id),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Vào trận với @${active.opponent.username}'),
            ),
          ],
          if (_controller.loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(semanticsLabel: 'Đang tải trận Caro'),
          ],
          if (invitations.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Lời mời', style: type.titleLarge),
            const SizedBox(height: 8),
            for (final match in invitations)
              _InvitationTile(
                match: match,
                busy: _controller.busy,
                onDecision: (decision) async {
                  await _controller.decide(match.id, decision);
                  if (mounted &&
                      decision == MatchDecision.accept &&
                      _controller.match(match.id)?.active == true) {
                    _openMatch(match.id);
                  }
                },
              ),
          ],
          if (active == null) ...[
            const SizedBox(height: 24),
            Text('Mời đối thủ', style: type.titleLarge),
            const SizedBox(height: 10),
            Form(
              key: _form,
              child: TextFormField(
                key: const ValueKey('caro-duel-username'),
                controller: _name,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.send,
                onFieldSubmitted: (_) {
                  if (!_controller.busy) unawaited(_invite());
                },
                decoration: const InputDecoration(
                  labelText: 'Tên tài khoản đối thủ',
                  prefixIcon: Icon(Icons.person_search_outlined),
                ),
                maxLength: 32,
                validator: (value) =>
                    RegExp(r'^[a-zA-Z0-9_]{3,32}$')
                        .hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Nhập tên tài khoản hợp lệ.',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _controller.busy ? null : _invite,
              icon: const Icon(Icons.send_outlined),
              label: const Text('Gửi lời mời'),
            ),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Trận gần đây', style: type.titleLarge),
            const SizedBox(height: 8),
            for (final match in recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _DuelOutcomeIcon(outcome: match.rating?.outcome),
                title: Text(match.opponent.displayName),
                subtitle: Text('@${match.opponent.username}'),
                trailing: switch (match.rating) {
                  final rating? when rating.outcome != MatchOutcome.cancelled =>
                    EloDeltaBadge(delta: rating.after - rating.before),
                  _ => const Icon(Icons.chevron_right),
                },
                onTap: () => _openMatch(match.id),
              ),
          ],
        ],
      ),
    );
  }
}

class _CaroHero extends StatelessWidget {
  const _CaroHero({required this.elo, this.onOpenLeaderboard});

  final int? elo;
  final VoidCallback? onOpenLeaderboard;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.caroFill,
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text('Caro 1–1', style: type.headlineSmall),
                      Text(
                        'Luân phiên đặt quân. Nối 5 quân liên tiếp để thắng.',
                        style: type.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.grid_on, color: NeuroTheme.caro, size: 44),
              ],
            ),
            if (elo case final rating?) EloBadge(rating: rating),
            if (onOpenLeaderboard != null)
              OutlinedButton.icon(
                onPressed: onOpenLeaderboard,
                icon: const Icon(Icons.leaderboard_outlined),
                label: const Text('Bảng ELO Caro'),
              ),
          ],
        ),
      ),
    );
  }
}

class _InvitationTile extends StatelessWidget {
  const _InvitationTile({
    required this.match,
    required this.busy,
    required this.onDecision,
  });

  final CaroDuel match;
  final bool busy;
  final ValueChanged<MatchDecision> onDecision;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.card,
        border: Border.all(color: NeuroTheme.rule),
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                match.isHost ? Icons.outbox_outlined : Icons.inbox_outlined,
              ),
              title: Text(match.opponent.displayName),
              subtitle: Text(
                "${match.isHost ? 'Đã gửi đến' : 'Lời mời từ'} @${match.opponent.username}",
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                if (match.isHost)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => onDecision(MatchDecision.cancel),
                    child: const Text('Hủy lời mời'),
                  )
                else ...[
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => onDecision(MatchDecision.accept),
                    child: const Text('Chấp nhận'),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => onDecision(MatchDecision.decline),
                    child: const Text('Từ chối'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _CaroDuelRound extends StatefulWidget {
  const _CaroDuelRound({
    required this.match,
    required this.controller,
    required this.onLobby,
    this.onOpenLeaderboard,
    super.key,
  });

  final CaroDuel match;
  final CaroDuelController controller;
  final VoidCallback onLobby;
  final VoidCallback? onOpenLeaderboard;

  @override
  State<_CaroDuelRound> createState() => _CaroDuelRoundState();
}

class _CaroDuelRoundState extends State<_CaroDuelRound> {
  int? _selected;
  Timer? _clock;

  CaroDuel get match => widget.match;
  CaroDuelController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _syncClock();
  }

  @override
  void didUpdateWidget(covariant _CaroDuelRound oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (match.moveNo != oldWidget.match.moveNo) _selected = null;
    _syncClock();
  }

  void _syncClock() {
    if (match.status == MatchStatus.countdown ||
        match.status == MatchStatus.playing) {
      _clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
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

  bool _canPlay(CaroDuel game) =>
      game.myTurn && controller.joined(game.id) && !controller.moving(game.id);

  String _status(CaroDuel game) {
    if (game.status == MatchStatus.ended) {
      return _resultLabel(game.rating?.outcome);
    }
    if (!controller.joined(game.id)) return 'Đang kết nối lại với trận…';
    if (controller.moving(game.id)) return 'Đang gửi nước đi…';
    return switch (game.status) {
      MatchStatus.invited => 'Đang chờ đối thủ chấp nhận',
      MatchStatus.waiting =>
        game.me.ready ? 'Đang chờ đối thủ sẵn sàng' : 'Xác nhận sẵn sàng',
      MatchStatus.countdown =>
        'Bắt đầu sau ${_secondsUntil(game.startsAt)} giây',
      MatchStatus.playing => game.myTurn ? 'Đến lượt bạn' : 'Đến lượt đối thủ',
      MatchStatus.ended => _resultLabel(game.rating?.outcome),
    };
  }

  int _secondsUntil(int? timestamp) =>
      (((timestamp ?? controller.serverNow) - controller.serverNow) / 1000)
          .ceil()
          .clamp(0, 3600);

  void _openZoom() {
    final id = match.id;
    final fallback = match;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CaroZoom(
        changes: controller,
        position: () {
          final current = controller.match(id) ?? fallback;
          return (
            board: current.board ?? CaroBoard.empty(),
            lastMove: current.lastCell,
            winningLine: current.winningLine,
            canPlay: _canPlay(current),
            status: _status(current),
          );
        },
        onPlay: (index) => controller.play(id, index),
      ),
    );
  }

  Future<void> _forfeit() async {
    final giveUp = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ cuộc?'),
        content: const Text('Đối thủ sẽ thắng và ELO có thể thay đổi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Tiếp tục chơi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bỏ cuộc'),
          ),
        ],
      ),
    );
    if (mounted && giveUp == true && match.status == MatchStatus.playing) {
      await controller.decide(match.id, MatchDecision.forfeit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final canPlay = _canPlay(match);
    final board = match.board;
    final reason = _endReason(match.reason);
    return ListView(
      padding: const EdgeInsets.all(NeuroTheme.gutter),
      children: [
        _DuelParticipants(match: match),
        const SizedBox(height: 12),
        if (match.status != MatchStatus.ended)
          _DuelNotice(
            icon: controller.joined(match.id)
                ? Icons.schedule
                : Icons.cloud_off_outlined,
            text: _status(match),
          ),
        if (controller.message case final message?) ...[
          const SizedBox(height: 8),
          _DuelNotice(icon: Icons.info_outline, text: message),
        ],
        if (match.status == MatchStatus.ended) ...[
          _DuelResult(rating: match.rating, reason: reason),
          const SizedBox(height: 12),
        ],
        if (board != null) ...[
          if (match.status == MatchStatus.playing && match.deadlineAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Còn ${_secondsUntil(match.deadlineAt) ~/ 60}:'
                '${(_secondsUntil(match.deadlineAt) % 60).toString().padLeft(2, '0')}',
                style: type.bodyMedium?.copyWith(
                  fontFeatures: NeuroTheme.digits,
                ),
              ),
            ),
          const SizedBox(height: 10),
          CaroGrid(
            board: board,
            lastMove: match.lastCell,
            winningLine: match.winningLine,
            selected: _selected,
            onTap: canPlay
                ? (index) => setState(() => _selected = index)
                : null,
          ),
          const SizedBox(height: 8),
          if (_selected case final square?)
            Text(
              caroCoordinates(square),
              style: type.bodyMedium,
              textAlign: TextAlign.center,
            ),
          if (match.status == MatchStatus.playing)
            FilledButton(
              onPressed:
                  canPlay && _selected != null && board.isEmpty(_selected!)
                  ? () => controller.play(match.id, _selected!)
                  : null,
              child: const Text('Đánh vào ô đã chọn'),
            ),
          OutlinedButton.icon(
            onPressed: _openZoom,
            icon: const Icon(Icons.zoom_in),
            label: const Text('Phóng to bàn cờ'),
          ),
        ],
        if (match.status == MatchStatus.waiting) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed:
                controller.joined(match.id) &&
                    !controller.busy &&
                    !match.me.ready
                ? () => controller.ready(match.id)
                : null,
            icon: Icon(match.me.ready ? Icons.check : Icons.play_arrow),
            label: Text(match.me.ready ? 'Đã sẵn sàng' : 'Sẵn sàng'),
          ),
        ],
        if (match.status == MatchStatus.playing)
          TextButton(
            onPressed: controller.busy ? null : _forfeit,
            child: const Text('Bỏ cuộc'),
          ),
        if (match.status == MatchStatus.ended) ...[
          const SizedBox(height: 8),
          FilledButton(
            onPressed: widget.onLobby,
            child: const Text('Về sảnh Caro'),
          ),
          if (widget.onOpenLeaderboard != null)
            TextButton(
              onPressed: widget.onOpenLeaderboard,
              child: const Text('Bảng ELO Caro'),
            ),
        ],
      ],
    );
  }
}

class _DuelParticipants extends StatelessWidget {
  const _DuelParticipants({required this.match});

  final CaroDuel match;

  @override
  Widget build(BuildContext context) {
    Widget player(CaroDuelPlayer player, bool mine, bool host) {
      final name = mine ? 'Bạn' : player.displayName;
      final activeTurn =
          match.status == MatchStatus.playing &&
          match.turn == (host ? CaroDuelRole.host : CaroDuelRole.guest);
      final style = Theme.of(context).textTheme;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: activeTurn ? NeuroTheme.primaryContainer : NeuroTheme.card,
            border: Border.all(color: NeuroTheme.rule),
            borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
          ),
          child: Row(
            children: [
              Semantics(
                label: host ? 'Quân X' : 'Quân O',
                child: Icon(host ? Icons.close : Icons.circle_outlined),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (match.active)
                      BadgeShowcaseStrip(badges: player.showcase, iconSize: 18),
                    if (match.status == MatchStatus.waiting)
                      Text(
                        player.ready ? 'Đã sẵn sàng' : 'Chưa sẵn sàng',
                        style: style.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        player(match.me, true, match.isHost),
        player(match.opponent, false, !match.isHost),
      ],
    );
  }
}

class _DuelNotice extends StatelessWidget {
  const _DuelNotice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: NeuroTheme.inset,
      borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, color: NeuroTheme.muted),
          const SizedBox(width: 8),
          Expanded(child: Semantics(liveRegion: true, child: Text(text))),
        ],
      ),
    ),
  );
}

class _DuelResult extends StatelessWidget {
  const _DuelResult({this.rating, this.reason});

  final MatchRating? rating;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.card,
        border: Border.all(color: NeuroTheme.rule),
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Row(
              children: [
                _DuelOutcomeIcon(outcome: rating?.outcome),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _resultLabel(rating?.outcome),
                      style: type.headlineSmall,
                    ),
                  ),
                ),
              ],
            ),
            if (reason case final message?)
              Text(message, style: type.bodyMedium),
            if (rating case final rating?
                when rating.outcome != MatchOutcome.cancelled) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  EloBadge(rating: rating.after),
                  EloDeltaBadge(delta: rating.after - rating.before),
                ],
              ),
              Text('ELO trước trận: ${rating.before}', style: type.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _DuelOutcomeIcon extends StatelessWidget {
  const _DuelOutcomeIcon({required this.outcome});

  final MatchOutcome? outcome;

  @override
  Widget build(BuildContext context) {
    final (icon, fill, color) = switch (outcome) {
      MatchOutcome.win => (
        Icons.check,
        NeuroTheme.successFill,
        NeuroTheme.success,
      ),
      MatchOutcome.loss => (
        Icons.close,
        NeuroTheme.errorFill,
        NeuroTheme.error,
      ),
      MatchOutcome.draw => (
        Icons.horizontal_rule,
        NeuroTheme.inset,
        NeuroTheme.muted,
      ),
      _ => (Icons.history, NeuroTheme.inset, NeuroTheme.muted),
    };
    return Semantics(
      label: _resultLabel(outcome),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: color),
        ),
      ),
    );
  }
}

String _resultLabel(MatchOutcome? outcome) => switch (outcome) {
  MatchOutcome.win => 'Thắng trận',
  MatchOutcome.loss => 'Thua trận',
  MatchOutcome.draw => 'Hòa',
  MatchOutcome.cancelled || null => 'Không tính ELO',
};

String? _endReason(String? reason) => switch (reason) {
  'declined' => 'Đối thủ đã từ chối lời mời.',
  'cancelled' => 'Lời mời đã được hủy.',
  'invite_expired' => 'Lời mời đã hết hạn.',
  'ready_expired' => 'Hết thời gian xác nhận sẵn sàng.',
  'forfeit' => 'Trận kết thúc do có người bỏ cuộc.',
  'disconnected' => 'Trận kết thúc do mất kết nối.',
  'deadline' => 'Trận đã hết thời gian.',
  'no_contest' => 'Trận kết thúc trước khi đủ điều kiện xếp hạng.',
  _ => null,
};

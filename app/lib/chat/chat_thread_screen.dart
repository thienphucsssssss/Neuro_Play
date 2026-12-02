import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';
import 'chat_api.dart';
import 'chat_controller.dart';

class ChatThreadScreen extends StatefulWidget {
  const ChatThreadScreen({
    required this.controller,
    required this.thread,
    super.key,
  });

  final ChatController controller;
  final ChatThread thread;

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  final _draft = TextEditingController();
  final _scroll = ScrollController();
  final _viewport = GlobalKey();
  final _bubbleKeys = <int, GlobalKey>{};
  bool _away = false;
  bool _readScheduled = false;
  int _lastReadAttempt = 0;
  DateTime? _lastAttemptAt;

  ChatThread get thread => widget.thread;
  ChatController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrollChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.activate(thread);
    });
  }

  @override
  void dispose() {
    controller.deactivate(thread);
    _scroll.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _scrollChanged() {
    final position = _scroll.position;
    final away = position.pixels > 120;
    if (away != _away) setState(() => _away = away);
    if (position.maxScrollExtent > 0 &&
        position.extentAfter < 120 &&
        thread.older &&
        thread.error == null) {
      unawaited(controller.loadOlder(thread));
    }
    _scheduleRead();
  }

  void _scheduleRead() {
    if (_readScheduled) return;
    _readScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readScheduled = false;
      if (mounted) _readVisible();
    });
  }

  void _readVisible() {
    if (!controller.foreground || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final viewport = _viewport.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize || !viewport.attached) {
      return;
    }
    final display = Offset.zero & MediaQuery.sizeOf(context);
    final visible = (viewport.localToGlobal(Offset.zero) & viewport.size)
        .intersect(display);
    var through = thread.lastRead;
    for (final entry in _bubbleKeys.entries) {
      if (entry.key <= through) continue;
      final box = entry.value.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        final bounds = box.localToGlobal(Offset.zero) & box.size;
        if (bounds.overlaps(visible)) through = max(through, entry.key);
      }
    }
    if (through <= thread.lastRead) return;
    final now = DateTime.now();
    if (through == _lastReadAttempt &&
        now.difference(_lastAttemptAt!) < const Duration(seconds: 1)) {
      return;
    }
    _lastReadAttempt = through;
    _lastAttemptAt = now;
    unawaited(controller.readVisible(thread, through));
  }

  void _jumpToLatest() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _send() {
    final text = _draft.text.trim();
    if (text.isEmpty || text.runes.length > 1000) return;
    controller.send(thread, text);
    _draft.clear();
    setState(() {});
    _jumpToLatest();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final peer = thread.conversation.peer;
      final online = controller.online(peer);
      _scheduleRead();
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: max(
            kToolbarHeight,
            MediaQuery.textScalerOf(context).scale(50),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(peer.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                !controller.connected
                    ? 'Đang kết nối…'
                    : online
                    ? 'Đang online'
                    : 'Ngoại tuyến',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: online ? NeuroTheme.success : NeuroTheme.muted,
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  if (thread.error case final error?)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(child: Text(error)),
                          TextButton(
                            onPressed: () => controller.sync(thread),
                            child: const Text('Tải lại'),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: SizedBox.expand(
                      key: _viewport,
                      child: thread.loading && !thread.loaded
                          ? const Center(
                              child: CircularProgressIndicator(
                                semanticsLabel: 'Đang tải tin nhắn',
                              ),
                            )
                          : _timeline(),
                    ),
                  ),
                  _composer(),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _timeline() {
    final messages = thread.messages.toList().reversed.toList();
    final pending = thread.pending.toList().reversed.toList();
    if (thread.loaded && messages.isEmpty && pending.isEmpty) {
      return const Center(child: Text('Hãy gửi lời chào đầu tiên.'));
    }
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        alignment: Alignment.bottomCenter,
        children: [
          ListView.builder(
            controller: _scroll,
            reverse: true,
            padding: const EdgeInsets.all(16),
            itemCount:
                messages.length + pending.length + (thread.older ? 1 : 0),
            itemBuilder: (context, index) {
              final width = constraints.maxWidth * 0.78;
              if (index < pending.length) {
                final item = pending[index];
                return _Bubble(
                  width: width,
                  mine: true,
                  content: item.content,
                  detail: item.error ?? 'Đang gửi',
                  retry: item.error == null
                      ? null
                      : () => controller.retryMessage(thread, item),
                );
              }
              index -= pending.length;
              if (index >= messages.length) {
                return TextButton(
                  onPressed: thread.loadingOlder
                      ? null
                      : () => controller.loadOlder(thread),
                  child: Text(
                    thread.loadingOlder ? 'Đang tải…' : 'Tải tin cũ hơn',
                  ),
                );
              }
              final message = messages[index];
              return _Bubble(
                key: _bubbleKeys.putIfAbsent(message.seq, GlobalKey.new),
                width: width,
                mine: message.senderId == controller.userId,
                content: message.content,
                detail: _stamp(message),
              );
            },
          ),
          if (_away)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilledButton.tonalIcon(
                onPressed: _jumpToLatest,
                icon: const Icon(Icons.arrow_downward),
                label: const Text('Tin mới'),
              ),
            ),
        ],
      ),
    );
  }

  String _stamp(ChatMessage message) => DateFormat(
    DateUtils.isSameDay(message.createdAt, DateTime.now())
        ? 'HH:mm'
        : 'HH:mm · dd/MM',
  ).format(message.createdAt);

  Widget _composer() {
    final length = _draft.text.trim().runes.length;
    return Material(
      color: NeuroTheme.card,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
        child: Row(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _draft,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Nhập tin nhắn',
                  errorText: length > 1000 ? 'Tối đa 1.000 ký tự.' : null,
                ),
              ),
            ),
            IconButton.filled(
              onPressed: length > 0 && length <= 1000 ? _send : null,
              tooltip: 'Gửi tin nhắn',
              icon: const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.width,
    required this.mine,
    required this.content,
    required this.detail,
    this.retry,
    super.key,
  });

  final double width;
  final bool mine;
  final String content;
  final String detail;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          spacing: 4,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: mine ? NeuroTheme.primaryContainer : NeuroTheme.card,
                borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
                border: mine ? null : Border.all(color: NeuroTheme.rule),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  content,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),
            Text(
              detail,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: retry == null ? NeuroTheme.muted : NeuroTheme.error,
              ),
            ),
            if (retry != null)
              TextButton(onPressed: retry, child: const Text('Thử lại')),
          ],
        ),
      ),
    ),
  );
}

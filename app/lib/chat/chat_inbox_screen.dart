import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../core/neuro_theme.dart';
import '../scores/score_widgets.dart';
import 'chat_api.dart';
import 'chat_controller.dart';
import 'chat_thread_screen.dart';

class ChatUnreadBadge extends StatelessWidget {
  const ChatUnreadBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count tin chưa đọc',
    excludeSemantics: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: NeuroTheme.onPrimary,
            fontFeatures: NeuroTheme.digits,
          ),
        ),
      ),
    ),
  );
}

class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({required this.controller, super.key});

  final ChatController controller;

  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  ChatController get controller => widget.controller;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(controller.refreshInbox());
    });
  }

  Future<void> _create() async {
    if (_opening) return;
    _opening = true;
    try {
      final conversation = await showDialog<ChatConversation>(
        context: context,
        useRootNavigator: false,
        builder: (_) => _NewChatDialog(controller: controller),
      );
      if (mounted && conversation != null) _open(conversation);
    } finally {
      _opening = false;
    }
  }

  void _open(ChatConversation conversation) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatThreadScreen(
          controller: controller,
          thread: controller.openThread(conversation),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final rows = controller.conversations;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Tin nhắn'),
          actions: [
            IconButton(
              onPressed: _create,
              tooltip: 'Tin nhắn mới',
              icon: const Icon(Icons.edit_square, color: NeuroTheme.primary),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: RefreshIndicator(
                onRefresh: controller.refreshInbox,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  children: [
                    if (!controller.connected)
                      const ListTile(
                        leading: Icon(Icons.cloud_off_outlined),
                        title: Text('Đang kết nối tin nhắn…'),
                      ),
                    if (controller.inboxError case final error?)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(error),
                            TextButton(
                              onPressed: controller.refreshInbox,
                              child: const Text('Tải lại'),
                            ),
                          ],
                        ),
                      )
                    else if (!controller.inboxLoaded)
                      const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Đang tải hộp thư',
                        ),
                      )
                    else if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [
                            Text(
                              'Chưa có tin nhắn',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const Text(
                              'Nhập tên tài khoản để bắt đầu trò chuyện.',
                            ),
                            FilledButton(
                              onPressed: _create,
                              child: const Text('Tin nhắn mới'),
                            ),
                          ],
                        ),
                      ),
                    for (final row in rows)
                      _ConversationRow(
                        row: row,
                        online: controller.online(row.peer),
                        onTap: () => _open(row),
                      ),
                    if (controller.moreConversations)
                      TextButton(
                        onPressed: controller.loadingMore
                            ? null
                            : controller.loadMoreInbox,
                        child: Text(
                          controller.loadingMore
                              ? 'Đang tải…'
                              : 'Xem thêm cuộc trò chuyện',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.row,
    required this.online,
    required this.onTap,
  });

  final ChatConversation row;
  final bool online;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final date = DateUtils.isSameDay(row.lastActivity, DateTime.now())
        ? DateFormat('HH:mm').format(row.lastActivity)
        : DateFormat('dd/MM').format(row.lastActivity);
    return Material(
      color: NeuroTheme.card,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  ScoreAvatar(name: row.peer.name, url: row.peer.avatarUrl),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          row.peer.name,
                          style: type.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (online)
                          Text(
                            'Đang online',
                            style: type.bodySmall?.copyWith(
                              color: NeuroTheme.success,
                            ),
                          ),
                        Text(
                          row.preview ?? '',
                          style: type.bodyMedium?.copyWith(
                            color: row.unread > 0
                                ? NeuroTheme.ink
                                : NeuroTheme.muted,
                            fontWeight: row.unread > 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 5,
                    children: [
                      Text(
                        date,
                        style: type.bodySmall?.copyWith(
                          color: NeuroTheme.muted,
                        ),
                      ),
                      if (row.unread > 0) ChatUnreadBadge(row.unread),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, indent: 68, endIndent: 16),
          ],
        ),
      ),
    );
  }
}

class _NewChatDialog extends StatefulWidget {
  const _NewChatDialog({required this.controller});
  final ChatController controller;

  @override
  State<_NewChatDialog> createState() => _NewChatDialogState();
}

class _NewChatDialogState extends State<_NewChatDialog> {
  final _username = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final chat = await widget.controller.startChat(_username.text.trim());
      if (mounted) Navigator.of(context).pop(chat);
    } on AuthRequestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tin nhắn mới'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _username,
        autofocus: true,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: 'Tên tài khoản',
          errorText: _error,
        ),
        validator: (value) =>
            RegExp(r'^[a-zA-Z0-9_]{3,32}$').hasMatch(value?.trim() ?? '')
            ? null
            : 'Nhập tên tài khoản hợp lệ.',
        onFieldSubmitted: (_) => _open(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _busy ? null : _open,
        child: Text(_busy ? 'Đang mở…' : 'Mở trò chuyện'),
      ),
    ],
  );
}

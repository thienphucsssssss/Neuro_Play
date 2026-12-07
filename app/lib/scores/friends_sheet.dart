import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../core/neuro_theme.dart';
import 'friends_api.dart';

class FriendsSheet extends StatefulWidget {
  const FriendsSheet({required this.api, required this.onChanged, super.key});
  final FriendsApi api;
  final VoidCallback onChanged;

  @override
  State<FriendsSheet> createState() => _FriendsSheetState();
}

class _FriendsSheetState extends State<FriendsSheet> {
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  late final AuthController _auth;
  late final FriendsApi _api;
  late final VoidCallback _onChanged;
  List<FriendConnection> _connections = const [];
  var _busy = true;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthController>();
    _api = widget.api;
    _onChanged = widget.onChanged;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load({
    Future<void> Function(String)? action,
    String? message,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      if (action != null) {
        await _auth.requestWithSession(action);
        _onChanged();
        if (mounted) setState(() => _message = message);
      }
      if (!mounted) return;
      final connections = await _auth.requestWithSession(_api.friends);
      if (mounted) setState(() => _connections = connections);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _send() {
    if (_busy || !_form.currentState!.validate()) return;
    final username = _name.text.trim();
    FocusScope.of(context).unfocus();
    unawaited(
      _load(
        action: (token) async {
          await _api.inviteFriend(token, username);
          if (mounted) _name.clear();
        },
        message: 'Đã xử lý lời mời. Xem trạng thái trong danh sách.',
      ),
    );
  }

  Future<void> _remove(FriendConnection connection) async {
    final label = switch (connection.status) {
      FriendStatus.incoming => 'Từ chối',
      FriendStatus.outgoing => 'Hủy lời mời',
      FriendStatus.accepted => 'Hủy kết bạn',
    };
    if (connection.status == FriendStatus.accepted) {
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(label),
          content: Text('Hủy kết bạn với ${connection.displayName}?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Quay lại'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(label),
            ),
          ],
        ),
      );
      if (!mounted || agreed != true || _busy) return;
    }
    await _load(
      action: (token) =>
          _api.removeFriend(token, connection.userId, connection.status),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Bạn bè', style: theme.textTheme.headlineSmall),
                ),
                IconButton(
                  tooltip: 'Tải lại bạn bè',
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Đóng bạn bè',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Form(
                    key: _form,
                    child: TextFormField(
                      controller: _name,
                      enabled: !_busy,
                      autocorrect: false,
                      textInputAction: TextInputAction.send,
                      onFieldSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        labelText: 'Tên tài khoản',
                        prefixIcon: Icon(Icons.person_search_outlined),
                      ),
                      validator: (text) =>
                          RegExp(r'^[a-zA-Z0-9_]{3,32}$')
                              .hasMatch(text?.trim() ?? '')
                          ? null
                          : 'Nhập tên tài khoản hợp lệ.',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _send,
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: const Text('Gửi lời mời'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Đang tải bạn bè',
                    ),
                  if (_message case final message?)
                    Semantics(liveRegion: true, child: Text(message)),
                  if (_error case final error?) ...[
                    Semantics(liveRegion: true, child: Text(error)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _busy ? null : _load,
                        child: const Text('Tải lại danh sách'),
                      ),
                    ),
                  ],
                  if (!_busy && _error == null && _connections.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Nhập tên tài khoản để gửi lời mời kết bạn.'),
                    ),
                  for (final connection in _connections)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: NeuroTheme.card,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              connection.displayName,
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '@${connection.username} · ${switch (connection.status) {
                                FriendStatus.incoming => 'Lời mời đến',
                                FriendStatus.outgoing => 'Đã gửi',
                                FriendStatus.accepted => 'Bạn bè',
                              }}',
                              style: theme.textTheme.bodySmall,
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (connection.status == FriendStatus.incoming)
                                  FilledButton.tonal(
                                    onPressed: _busy
                                        ? null
                                        : () => _load(
                                            action: (token) =>
                                                _api.acceptFriend(
                                                  token,
                                                  connection.userId,
                                                ),
                                          ),
                                    child: const Text('Chấp nhận'),
                                  ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _remove(connection),
                                  child: Text(switch (connection.status) {
                                    FriendStatus.incoming => 'Từ chối',
                                    FriendStatus.outgoing => 'Hủy lời mời',
                                    FriendStatus.accepted => 'Hủy kết bạn',
                                  }),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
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

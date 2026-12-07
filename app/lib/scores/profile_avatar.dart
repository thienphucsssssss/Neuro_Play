import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../auth/auth_validation.dart';
import '../badges/badge_icon.dart';
import '../badges/badge_models.dart';
import '../core/neuro_theme.dart';
import 'profile_api.dart';
import 'score_widgets.dart';

Future<ProfilePortrait?> readLegacyPortrait(String userId) async {
  try {
    final saved = await const FlutterSecureStorage().read(
      key: 'neuro_play_profile_avatar_$userId',
    );
    final index = int.tryParse(saved ?? '');
    if (index != null && index >= 0 && index < ProfileCharacter.values.length) {
      return CharacterPortrait(ProfileCharacter.values[index]);
    }
  } on Exception {
    // The preset portrait is available without local storage.
  }
  return null;
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.user,
    required this.portrait,
    this.onEdit,
    this.frameId,
    this.frameBadge,
    super.key,
  });
  final AuthUser user;
  final ProfilePortrait portrait;
  final VoidCallback? onEdit;
  final String? frameId;
  final BadgeDefinition? frameBadge;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 78,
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
              child: BadgeAvatarFrame(
                frameId: frameId,
                badge: frameBadge,
                child: ProfilePicture(user: user, portrait: portrait, size: 68),
              ),
            ),
          ),
        ),
        if (onEdit != null)
          Align(
            alignment: Alignment.bottomRight,
            child: IconButton(
              tooltip: 'Đổi ảnh đại diện',
              onPressed: onEdit,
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

class ProfilePicture extends StatelessWidget {
  const ProfilePicture({
    required this.user,
    required this.portrait,
    required this.size,
    super.key,
  });

  final AuthUser user;
  final ProfilePortrait portrait;
  final double size;

  @override
  Widget build(BuildContext context) => switch (portrait) {
    PhotoPortrait(:final jpeg) => ClipOval(
      child: Image.memory(
        jpeg,
        width: size,
        height: size,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    ),
    CharacterPortrait(:final character) => _PresetPortrait(
      character: character,
      size: size,
    ),
    DefaultPortrait() when user.avatarUrl?.isNotEmpty == true => ScoreAvatar(
      name: user.displayName,
      url: user.avatarUrl,
      size: size,
    ),
    DefaultPortrait() => _PresetPortrait(
      character: ProfileCharacter.minh,
      size: size,
    ),
  };
}

class _PresetPortrait extends StatelessWidget {
  const _PresetPortrait({required this.character, required this.size});
  final ProfileCharacter character;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: SizedBox.square(
      dimension: size,
      child: OverflowBox(
        maxWidth: size * 2,
        maxHeight: size * 2,
        alignment: Alignment(
          character.index.isEven ? -1 : 1,
          character.index < 2 ? -1 : 1,
        ),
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

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    required this.user,
    required this.displayName,
    required this.portrait,
    required this.onSave,
    super.key,
  });
  final AuthUser user;
  final String displayName;
  final ProfilePortrait portrait;
  final Future<void> Function(ProfileChanges) onSave;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final _name = TextEditingController(text: widget.displayName);
  late ProfilePortrait _portrait = widget.portrait;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photo = await _picker.pickImage(source: ImageSource.gallery);
      if (photo == null) return;
      const maxBytes = 16 * 1024 * 1024;
      if (await photo.length() > maxBytes) {
        throw const FormatException('Ảnh lớn hơn 16 MB. Hãy chọn ảnh nhỏ hơn.');
      }
      final bytes = await compute(
        normalizeProfilePhoto,
        await photo.readAsBytes(),
      );
      if (mounted) setState(() => _portrait = PhotoPortrait(bytes));
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception {
      if (mounted) setState(() => _error = 'Chưa mở được ảnh đã chọn.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final name = _name.text.trim();
    final changedName = name == widget.displayName ? null : name;
    final changedPortrait = identical(_portrait, widget.portrait)
        ? null
        : _portrait;
    if (changedName == null && changedPortrait == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(
        ProfileChanges(displayName: changedName, avatar: changedPortrait),
      );
      if (mounted) Navigator.of(context).pop();
    } on Exception catch (error) {
      if (mounted) {
        setState(
          () => _error = error is AuthRequestException
              ? error.message
              : 'Chưa lưu được hồ sơ. Hãy thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ProfilePicture(
                user: widget.user,
                portrait: _portrait,
                size: 96,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              enabled: !_busy,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Tên hiển thị'),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Nhập tên hiển thị.'
                  : validateDisplayName(value),
            ),
            const SizedBox(height: 12),
            Text(
              'Ảnh đại diện',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final character in ProfileCharacter.values)
                  ChoiceChip(
                    avatar: _PresetPortrait(character: character, size: 28),
                    label: Text(character.label),
                    selected: switch (_portrait) {
                      CharacterPortrait(character: final current) =>
                        current == character,
                      _ => false,
                    },
                    onSelected: _busy
                        ? null
                        : (_) => setState(
                            () => _portrait = CharacterPortrait(character),
                          ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _choosePhoto,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Chọn ảnh từ thư viện'),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: const TextStyle(color: NeuroTheme.error),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Đang xử lý…' : 'Lưu hồ sơ'),
            ),
          ],
        ),
      ),
    ),
  );
}

Uint8List normalizeProfilePhoto(Uint8List bytes) {
  final decoder = image.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (decoder == null ||
      info == null ||
      info.width * info.height > 28_000_000) {
    throw const FormatException('Ảnh không đọc được hoặc kích thước quá lớn.');
  }
  final decoded = decoder.decodeFrame(0);
  if (decoded == null) throw const FormatException('Ảnh không đọc được.');
  final square = image.copyResizeCropSquare(
    image.bakeOrientation(decoded),
    size: 256,
  );
  final jpeg = image.encodeJpg(square, quality: 76);
  return jpeg.length <= 48 * 1024 ? jpeg : image.encodeJpg(square, quality: 58);
}

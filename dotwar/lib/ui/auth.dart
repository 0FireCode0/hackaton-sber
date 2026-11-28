import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/session.dart';
import 'design.dart';
import 'desktop.dart';

enum AuthMode { login, register, recover }

class AuthPage extends StatefulWidget {
  const AuthPage(this.session, {super.key});
  final Session session;
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  var _mode = AuthMode.login;
  final _login = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController(),
      _repeat = TextEditingController(),
      _code = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    for (final controller in [_login, _email, _password, _repeat, _code]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _open(AuthMode mode) {
    setState(() {
      _mode = mode;
      _password.clear();
      _repeat.clear();
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_mode == AuthMode.register) {
      if (_password.text != _repeat.text) {
        toast(context, 'Пароли не совпадают');
        return;
      }
      if (_password.text.length < 8 || _password.text.length > 128) {
        toast(context, 'Пароль должен содержать от 8 до 128 символов');
        return;
      }
    }
    FocusScope.of(context).unfocus();
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final recovery = await widget.session.authenticate(
        switch (_mode) {
          AuthMode.login => '/login',
          AuthMode.register => '/register',
          AuthMode.recover => '/recover',
        },
        {
          'login': _login.text,
          'password': _password.text,
          if (_mode == AuthMode.register) 'email': _email.text,
          if (_mode == AuthMode.recover) 'recovery': _code.text,
        },
      );
      if (recovery != null && navigator.mounted) {
        await showDialog<void>(
          context: navigator.context,
          builder: (ctx) => AlertDialog(
            title: const Text('Код восстановления'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Сохраните код. С его помощью можно восстановить пароль.',
                ),
                const SizedBox(height: 16),
                SelectableText(
                  recovery,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: recovery)),
                child: const Text('Копировать'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Готово'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final register = _mode == AuthMode.register,
        recover = _mode == AuthMode.recover;
    final height = MediaQuery.sizeOf(context).height;
    final desktop = isDesktopLayout(context);
    final compact = height < 720;
    final children = [
      Brand(
        caption: 'Стратегия начинается с точки',
        action: RoundAction(
          p.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          'Тема',
          widget.session.toggleTheme,
        ),
      ),
      SizedBox(
        height: desktop
            ? 28
            : compact
            ? 22
            : 43,
      ),
      title(switch (_mode) {
        AuthMode.login => 'Вход',
        AuthMode.register => 'Регистрация',
        AuthMode.recover => 'Восстановление',
      }, fontSize: desktop ? 32.0 : 29.0),
      SizedBox(
        height: desktop
            ? 23
            : compact
            ? 16
            : 32,
      ),
      AutofillGroup(
        child: Column(
          children: [
            Field(
              _login,
              register ? 'Логин' : 'Почта или логин',
              register
                  ? Icons.person_outline_rounded
                  : Icons.mail_outline_rounded,
            ),
            if (register) ...[
              SizedBox(
                height: desktop
                    ? 16
                    : compact
                    ? 9
                    : 16,
              ),
              Field(
                _email,
                'Почта',
                Icons.mail_outline_rounded,
                type: TextInputType.emailAddress,
              ),
            ],
            if (recover) ...[
              SizedBox(
                height: desktop
                    ? 16
                    : compact
                    ? 9
                    : 16,
              ),
              Field(_code, 'Код восстановления', Icons.key_rounded),
            ],
            SizedBox(
              height: desktop
                  ? 16
                  : compact
                  ? 9
                  : 16,
            ),
            Field(
              _password,
              recover ? 'Новый пароль' : 'Пароль',
              Icons.lock_outline_rounded,
              password: true,
              onSubmit: register ? null : _submit,
            ),
            if (register) ...[
              SizedBox(height: compact ? 9 : 16),
              Field(
                _repeat,
                'Повторите пароль',
                Icons.lock_outline_rounded,
                password: true,
                onSubmit: _submit,
              ),
            ],
          ],
        ),
      ),
      SizedBox(
        height: desktop
            ? 24
            : compact
            ? 14
            : register || recover
            ? 32
            : 45,
      ),
      ActionButton(
        _busy
            ? 'Подождите…'
            : register
            ? 'Создать аккаунт'
            : recover
            ? 'Изменить пароль'
            : 'Войти',
        _busy ? null : _submit,
      ),
      if (!register && !recover) ...[
        const SizedBox(height: 15),
        TextButton(
          onPressed: _busy ? null : () => _open(AuthMode.recover),
          style: TextButton.styleFrom(foregroundColor: p.ink),
          child: const Text('Забыли пароль?', style: TextStyle(fontSize: 16)),
        ),
      ],
      if (!desktop) const Spacer(),
      SizedBox(
        height: desktop
            ? 18
            : compact
            ? 8
            : 32,
      ),
      const Divider(height: 1),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          if (!recover)
            Flexible(
              child: muted(
                context,
                register ? 'Уже есть аккаунт?' : 'Нет аккаунта?',
                size: 14,
              ),
            ),
          Flexible(
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () => _open(
                      register || recover ? AuthMode.login : AuthMode.register,
                    ),
              child: Text(
                register || recover ? 'Войти' : 'Зарегистрироваться',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    ];
    return Scaffold(
      body: desktop
          ? DesktopEntry(children: children)
          : PageBody(top: 18, bottom: compact ? 8 : 20, children: children),
    );
  }
}

class ProfileForm extends StatefulWidget {
  const ProfileForm(this.session, {super.key, this.setup = false});
  final Session session;
  final bool setup;
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.session.label,
  );
  late final _initialBio = widget.session.profile?['bio'] as String? ?? '';
  late final _bio = TextEditingController(text: _initialBio);
  late bool _invites = widget.session.profile?['allowInvites'] == true;
  late String _avatar = widget.session.profile?['avatar'] as String? ?? '';
  bool _busy = false;
  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 160,
        maxHeight: 160,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 12 * 1024 * 1024) {
        if (mounted) toast(context, 'Выберите изображение до 12 МБ');
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      if (mounted && data != null) {
        setState(() => _avatar = base64Encode(data.buffer.asUint8List()));
      }
    } catch (_) {
      if (mounted) toast(context, 'Изображение не удалось открыть');
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final bio = _bio.text.trim();
    if (bio.runes.length > 160) {
      toast(context, 'Введите описание до 160 символов');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.session.saveProfile(
        _name.text,
        _avatar,
        _invites,
        bio: bio == _initialBio ? null : bio,
      );
      if (mounted && !widget.setup) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 720;
    final desktop = isDesktopLayout(context);
    final children = [
      if (widget.setup) ...[
        Brand(
          caption: 'Профиль игрока',
          action: RoundAction(
            p.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            'Тема',
            widget.session.toggleTheme,
          ),
        ),
        SizedBox(
          height: desktop
              ? 24
              : compact
              ? 20
              : 40,
        ),
        title('Настройка профиля', fontSize: desktop ? 32 : 27),
        const SizedBox(height: 8),
        muted(
          context,
          'Заполните данные один раз',
          center: true,
          size: desktop ? 17 : 16,
        ),
        SizedBox(
          height: desktop
              ? 27
              : compact
              ? 14
              : 20,
        ),
      ],
      Center(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Avatar(
              value: _avatar,
              size: desktop
                  ? 104
                  : compact
                  ? 94
                  : 136,
            ),
            Positioned(
              right: -3,
              bottom: 0,
              child: Material(
                color: p.red,
                shape: CircleBorder(side: BorderSide(color: p.bg, width: 2)),
                child: IconButton(
                  tooltip: 'Выбрать фото',
                  onPressed: _pick,
                  color: Colors.white,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  constraints: const BoxConstraints.tightFor(
                    width: 39,
                    height: 39,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      SizedBox(
        height: desktop
            ? 27
            : compact
            ? 14
            : 22,
      ),
      Field(
        _name,
        'Никнейм',
        Icons.person_outline_rounded,
        maxLength: 16,
        trailing: Padding(
          padding: const EdgeInsets.only(right: 15),
          child: ValueListenableBuilder(
            valueListenable: _name,
            builder: (context, value, _) => Text(
              '${value.text.runes.length} / 16',
              style: TextStyle(color: p.muted, fontSize: desktop ? 14 : 12),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _bio,
        maxLength: 160,
        maxLines: 2,
        decoration: const InputDecoration(
          hintText: 'О себе',
          prefixIcon: Icon(Icons.notes_rounded),
        ),
      ),
      ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          final email = widget.session.profile?['email'] as String? ?? '';
          if (!widget.session.online || email.isEmpty) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.mail_outline_rounded),
              title: Text(email),
            ),
          );
        },
      ),
      SizedBox(
        height: desktop
            ? 31
            : compact
            ? 15
            : 24,
      ),
      const Text(
        'Общение в игре',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Приглашения в игру',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  muted(
                    context,
                    'Друзья смогут приглашать\nвас в свои партии',
                    size: 14,
                  ),
                ],
              ),
            ),
            Switch(
              value: _invites,
              onChanged: (value) => setState(() => _invites = value),
            ),
          ],
        ),
      ),
      SizedBox(height: compact ? 10 : 25),
      ActionButton(
        _busy
            ? 'Сохраняем…'
            : widget.setup
            ? 'Продолжить'
            : 'Сохранить',
        _busy ? null : _save,
      ),
    ];
    return Scaffold(
      appBar: widget.setup
          ? null
          : AppBar(title: const Text('Редактирование профиля')),
      body: desktop
          ? DesktopEntry(showcase: widget.setup, children: children)
          : PageBody(
              fill: false,
              top: widget.setup ? headerInset(context) : 12,
              bottom: compact ? 8 : 20,
              children: children,
            ),
    );
  }
}

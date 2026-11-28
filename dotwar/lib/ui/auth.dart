import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/session.dart';
import 'design.dart';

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
    if (_mode == AuthMode.register && _password.text != _repeat.text) {
      toast(context, 'Пароли не совпадают');
      return;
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
          'email': _email.text,
          'password': _password.text,
          'recovery': _code.text,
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
    final compact = MediaQuery.sizeOf(context).height < 720;
    return Scaffold(
      body: PageBody(
        desktopAside: const BrandShowcase(),
        bottom: compact ? 8 : 20,
        top: headerInset(context),
        children: [
          Brand(
            caption: 'Стратегия начинается с точки',
            action: RoundAction(
              p.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              'Тема',
              widget.session.toggleTheme,
            ),
          ),
          SizedBox(height: compact ? 22 : 68),
          title(switch (_mode) {
            AuthMode.login => 'Вход',
            AuthMode.register => 'Регистрация',
            AuthMode.recover => 'Восстановление',
          }),
          SizedBox(height: compact ? 16 : 43),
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
                  SizedBox(height: compact ? 9 : 16),
                  Field(
                    _email,
                    'Почта',
                    Icons.mail_outline_rounded,
                    type: TextInputType.emailAddress,
                  ),
                ],
                if (recover) ...[
                  SizedBox(height: compact ? 9 : 16),
                  Field(_code, 'Код восстановления', Icons.key_rounded),
                ],
                SizedBox(height: compact ? 9 : 16),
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
            height: compact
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
              child: const Text(
                'Забыли пароль?',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ],
          const Spacer(),
          SizedBox(height: compact ? 8 : 32),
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
                          register || recover
                              ? AuthMode.login
                              : AuthMode.register,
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
        ],
      ),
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
  late bool _invites = widget.session.profile?['allowInvites'] == true;
  late String _avatar = widget.session.profile?['avatar'] as String? ?? '';
  bool _busy = false;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Изображение',
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
            uniformTypeIdentifiers: ['public.image'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 12 * 1024 * 1024) {
        if (mounted) toast(context, 'Выберите изображение до 12 МБ');
        return;
      }
      final codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: 160,
        targetHeight: 160,
      );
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
    setState(() => _busy = true);
    try {
      await widget.session.saveProfile(_name.text, _avatar, _invites);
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
    return Scaffold(
      appBar: widget.setup
          ? null
          : AppBar(title: const Text('Редактирование профиля')),
      body: PageBody(
        desktopAside: widget.setup ? const BrandShowcase() : null,
        bottom: compact ? 8 : 20,
        top: widget.setup ? headerInset(context) : 12,
        children: [
          if (widget.setup) ...[
            Brand(
              caption: 'Профиль игрока',
              action: RoundAction(
                p.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                'Тема',
                widget.session.toggleTheme,
              ),
            ),
            SizedBox(height: compact ? 20 : 58),
            title('Настройка профиля', fontSize: 27),
            const SizedBox(height: 8),
            muted(context, 'Заполните данные один раз', center: true, size: 16),
            SizedBox(height: compact ? 14 : 27),
          ],
          Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Avatar(value: _avatar, size: compact ? 94 : 136),
                Positioned(
                  right: -3,
                  bottom: 0,
                  child: Material(
                    color: p.red,
                    shape: CircleBorder(
                      side: BorderSide(color: p.bg, width: 2),
                    ),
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
          SizedBox(height: compact ? 14 : 27),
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
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 15 : 31),
          const Text(
            'Общение в игре',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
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
          const Spacer(),
          SizedBox(height: compact ? 10 : 25),
          ActionButton(
            _busy
                ? 'Сохраняем…'
                : widget.setup
                ? 'Продолжить'
                : 'Сохранить',
            _busy ? null : _save,
          ),
        ],
      ),
    );
  }
}

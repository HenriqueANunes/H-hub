import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:my_platform/services/api_client.dart';
import 'package:my_platform/services/auth_service.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/autofill_text_field.dart';
import 'package:my_platform/widgets/ui.dart';

/// Tela de entrada. Serve pra login e pra cadastro — o link de baixo alterna.
/// Não navega em caso de sucesso: quem troca a tela é o `AuthGate`, que escuta
/// o `isLoggedIn` do [AuthService].
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  /// Abaixo disso o painel da marca some e fica só o formulário.
  static const _brandPanelMinWidth = 900.0;

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();

  bool _isRegistering = false;
  bool _isBusy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Link de convite (`/?convite=XXXX`): abre direto no cadastro, já preenchido.
    // Fora da web o Uri.base não tem query, então isso não faz nada.
    final code = Uri.base.queryParameters['convite'];
    if (code != null && code.trim().isNotEmpty) {
      _invite.text = code.trim();
      _isRegistering = true;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      if (_isRegistering) {
        await AuthService.instance.register(
          _name.text.trim(),
          _email.text.trim(),
          _password.text,
          _invite.text.trim(),
        );
        // A conta existe e o convite foi gasto: se o login abaixo falhar, tentar
        // de novo tem que ser só entrar, não cadastrar outra vez.
        if (mounted) {
          setState(() => _isRegistering = false);
        }
      }
      // Cadastro não devolve token, então entra logo em seguida.
      await AuthService.instance.login(_email.text.trim(), _password.text);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _toggleMode() {
    setState(() {
      _isRegistering = !_isRegistering;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= _brandPanelMinWidth;

    final form = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? Spacing.xxl : Spacing.xl,
          vertical: isWide ? Spacing.pageWide : Spacing.xxl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: _buildForm(context, showLogo: !isWide),
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Expanded(flex: 11, child: _BrandPanel()),
                  Expanded(flex: 10, child: form),
                ],
              )
            : form,
      ),
    );
  }

  Widget _buildForm(BuildContext context, {required bool showLogo}) {
    final cs = context.colors;
    final text = context.text;
    const gap = SizedBox(height: Spacing.md);

    // Os campos são AutofillTextField, não TextFormField: na web eles viram
    // <input> HTML de verdade, que o Bitwarden consegue preencher (o motivo está
    // no widget). São todos assim — também convite e nome — porque um TextField
    // do Flutter na mesma tela brigaria com eles pelo foco.
    // O AutofillGroup vale fora da web: no Android ele agrupa e-mail e senha e,
    // ao sair da tela (o AuthGate troca a página), oferece salvar a senha.
    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLogo) ...[
              const Center(child: BrandMark(size: 52)),
              const SizedBox(height: Spacing.sm),
              Center(child: Text('H-hub', style: text.titleLarge)),
              const SizedBox(height: Spacing.xxl),
            ],
            Text(_isRegistering ? 'Criar conta' : 'Entrar', style: text.headlineMedium),
            const SizedBox(height: Spacing.xs),
            Text(
              _isRegistering
                  ? 'Preencha os dados para entrar no hub.'
                  : 'Bem-vindo de volta ao seu hub.',
              style: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: Spacing.xl),
            if (_error != null) ...[
              ErrorBanner(message: _error!),
              const SizedBox(height: Spacing.lg),
            ],
            if (_isRegistering) ...[
              AutofillTextField(
                key: const ValueKey('invite'),
                controller: _invite,
                enabled: !_isBusy,
                textInputAction: TextInputAction.next,
                labelText: 'Código de convite',
                helperText: 'O cadastro é só por convite.',
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'O cadastro precisa de um convite'
                    : null,
              ),
              gap,
              AutofillTextField(
                key: const ValueKey('name'),
                controller: _name,
                enabled: !_isBusy,
                textInputAction: TextInputAction.next,
                autofillHint: AutofillHints.name,
                labelText: 'Nome',
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'É necessário preencher o nome' : null,
              ),
              gap,
            ],
            AutofillTextField(
              key: const ValueKey('email'),
              controller: _email,
              enabled: !_isBusy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHint: AutofillHints.username,
              // Na web, foca o e-mail logo de cara: assim os inputs já
              // existem no DOM e o "preencher" do popup do Bitwarden acha
              // os campos sem precisar clicar antes. Fora da web isso só
              // abriria o teclado à toa.
              autofocus: kIsWeb && !_isRegistering,
              labelText: 'E-mail',
              validator: (value) =>
                  value == null || !value.contains('@') ? 'E-mail inválido' : null,
            ),
            gap,
            AutofillTextField(
              key: const ValueKey('password'),
              controller: _password,
              enabled: !_isBusy,
              obscureText: !_showPassword,
              autofillHint: _isRegistering ? AutofillHints.newPassword : AutofillHints.password,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              labelText: 'Senha',
              suffixIcon: IconButton(
                tooltip: _showPassword ? 'Esconder senha' : 'Mostrar senha',
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                ),
              ),
              // A API exige de 8 caracteres a 72 bytes (limite do bcrypt);
              // validar aqui evita uma ida ao servidor. O teto só vale no
              // cadastro: no login, senha errada é senha errada.
              validator: (value) {
                if (value == null || value.length < 8) {
                  return 'A senha precisa ter ao menos 8 caracteres';
                }
                if (_isRegistering && utf8.encode(value).length > 72) {
                  return 'A senha pode ter no máximo 72 bytes '
                      '(uns 72 caracteres sem acento)';
                }
                return null;
              },
            ),
            const SizedBox(height: Spacing.xl),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _isBusy ? null : _submit,
                child: _isBusy
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ButtonSpinner(color: cs.onSurfaceVariant),
                          const SizedBox(width: 10),
                          Text(_isRegistering ? 'Cadastrando…' : 'Entrando…'),
                        ],
                      )
                    : Text(_isRegistering ? 'Cadastrar' : 'Entrar'),
              ),
            ),
            const SizedBox(height: Spacing.md),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!_isRegistering)
                  Text(
                    'Não tem conta?',
                    style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                TextButton(
                  onPressed: _isBusy ? null : _toggleMode,
                  style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                  child: Text(_isRegistering ? 'Já tenho conta' : 'Criar uma conta'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Painel da marca, à esquerda no desktop.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final text = context.text;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(right: BorderSide(color: cs.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: Spacing.hero, vertical: Spacing.pageWide),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const BrandMark(size: 40),
              const SizedBox(width: Spacing.sm),
              Text('H-hub', style: text.titleLarge),
            ],
          ),
          const Spacer(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              'Seu painel pessoal,\num módulo de cada vez.',
              style: text.displaySmall?.copyWith(height: 1.1, letterSpacing: -1.3),
            ),
          ),
          const SizedBox(height: Spacing.xxl),
          // Só o que existe de verdade: módulo novo entra aqui quando estiver pronto.
          const Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              _ModuleChip(
                icon: Icons.account_balance_wallet_rounded,
                label: 'Finanças',
                active: true,
              ),
            ],
          ),
          const Spacer(),
          Text(
            'Acesso só por convite.',
            style: text.bodySmall?.copyWith(color: context.hhub.textMuted),
          ),
        ],
      ),
    );
  }
}

class _ModuleChip extends StatelessWidget {
  const _ModuleChip({required this.icon, required this.label, this.active = false});
  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final color = active ? cs.onSurface : context.hhub.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: Spacing.sm),
      decoration: BoxDecoration(
        color: active ? cs.surfaceContainer : Colors.transparent,
        borderRadius: Radii.all(14),
        border: Border.all(color: active ? cs.outlineVariant : cs.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: active ? cs.primary : color),
          const SizedBox(width: 10),
          Text(
            label,
            style: context.text.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

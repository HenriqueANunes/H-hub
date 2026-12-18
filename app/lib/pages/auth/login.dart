import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:my_platform/services/api_client.dart';
import 'package:my_platform/services/auth_service.dart';

/// Tela de entrada. Serve pra login e pra cadastro — o botão de baixo alterna.
/// Não navega em caso de sucesso: quem troca a tela é o `AuthGate`, que escuta
/// o `isLoggedIn` do [AuthService].
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();

  bool _isRegistering = false;
  bool _isBusy = false;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            // O AutofillGroup é o que faz o gerenciador de senhas (Bitwarden etc.)
            // funcionar na web: o Flutter só cria `<input>` de verdade no DOM
            // enquanto um campo está focado, e só com o grupo + `autofillHints`
            // ele põe e-mail e senha juntos num `<form>` com `autocomplete`.
            // Ao sair da tela (o AuthGate troca a página) o grupo faz commit
            // do contexto, e o navegador/extensão oferece salvar a senha.
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hub, size: 64, color: theme.colorScheme.primary),
                    const SizedBox(height: 16.0),
                    Text(
                      _isRegistering ? 'Criar conta' : 'Entrar',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 32.0),
                    if (_isRegistering) ...[
                      TextFormField(
                        controller: _invite,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Código de convite',
                          helperText: 'O cadastro é só por convite.',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'O cadastro precisa de um convite'
                            : null,
                      ),
                      const SizedBox(height: 20.0),
                      TextFormField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Nome',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'É necessário preencher o nome'
                            : null,
                      ),
                      const SizedBox(height: 20.0),
                    ],
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      // Na web, foca o e-mail logo de cara: assim os inputs já
                      // existem no DOM e o "preencher" do popup do Bitwarden acha
                      // os campos sem precisar clicar antes. Fora da web isso só
                      // abriria o teclado à toa.
                      autofocus: kIsWeb && !_isRegistering,
                      decoration: const InputDecoration(
                        labelText: 'E-mail',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          value == null || !value.contains('@')
                          ? 'E-mail inválido'
                          : null,
                    ),
                    const SizedBox(height: 20.0),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: [
                        _isRegistering
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Senha',
                        border: OutlineInputBorder(),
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
                    if (_error != null) ...[
                      const SizedBox(height: 20.0),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 32.0),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isBusy ? null : _submit,
                        child: _isBusy
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(_isRegistering ? 'Cadastrar' : 'Entrar'),
                      ),
                    ),
                    const SizedBox(height: 12.0),
                    TextButton(
                      onPressed: _isBusy
                          ? null
                          : () => setState(() {
                              _isRegistering = !_isRegistering;
                              _error = null;
                            }),
                      child: Text(
                        _isRegistering ? 'Já tenho conta' : 'Criar uma conta',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

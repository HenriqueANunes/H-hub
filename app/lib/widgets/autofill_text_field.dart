import 'package:flutter/material.dart';

import 'autofill_text_field_io.dart'
    if (dart.library.js_interop) 'autofill_text_field_web.dart'
    as impl;

/// Campo de login (usuário ou senha) que gerenciadores de senha conseguem preencher.
///
/// Fora da web é só um [TextFormField] com `autofillHints`: o autofill nativo do
/// Android/iOS já funciona assim, desde que esteja num [AutofillGroup].
///
/// Na web o Flutter desenha os campos no canvas e só põe um `<input>` de verdade
/// no DOM para o campo **focado**; os outros do grupo ficam com 0×0 px fora da
/// tela. O Bitwarden só preenche campos que ele considera visíveis (≥ 10 px,
/// dentro da página e por cima do que estiver no centro deles), então com o
/// e-mail focado ele não acha a senha e dá "Unable to autofill". Por isso, na
/// web, o texto fica num `<input>` HTML real embutido na moldura do Flutter.
class AutofillTextField extends StatelessWidget {
  const AutofillTextField({
    super.key,
    required this.controller,
    required this.labelText,
    this.helperText,
    this.autofillHint,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.validator,
    this.suffixIcon,
  });

  final TextEditingController controller;
  final String labelText;
  final String? helperText;

  /// [AutofillHints.username], [AutofillHints.email], [AutofillHints.password],
  /// [AutofillHints.newPassword] ou [AutofillHints.name]; `null` desliga o
  /// autofill (`autocomplete="off"`), como no código de convite.
  final String? autofillHint;

  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) => impl.PlatformAutofillTextField(field: this);
}

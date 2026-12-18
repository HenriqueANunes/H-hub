import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'autofill_text_field.dart';

/// `id` do `<form>` escondido ao qual os inputs se associam (atributo `form`).
/// Gerenciadores de senha agrupam usuário e senha pelo formulário, e o
/// navegador usa ele para oferecer salvar a senha.
const _formId = 'hhub-auth-form';

/// Na web: um `<input>` HTML real dentro da moldura do Flutter (ver
/// [AutofillTextField] para o porquê).
///
/// O foco é amarrado nos dois sentidos com um [FocusNode] do Flutter, para que
/// Tab/Shift+Tab e o `autofocus` sigam a ordem normal da tela. Por isso, na tela
/// em que este campo é usado, não pode haver `TextField` do Flutter: o motor
/// web "segura" o foco do input dele e brigaria com este.
class PlatformAutofillTextField extends StatefulWidget {
  const PlatformAutofillTextField({super.key, required this.field});

  final AutofillTextField field;

  @override
  State<PlatformAutofillTextField> createState() => _PlatformAutofillTextFieldState();
}

class _PlatformAutofillTextFieldState extends State<PlatformAutofillTextField> {
  final _focusNode = FocusNode(debugLabel: 'AutofillTextField');
  final _formFieldKey = GlobalKey<FormFieldState<String>>();
  web.HTMLInputElement? _input;

  AutofillTextField get _field => widget.field;

  @override
  void initState() {
    super.initState();
    _ensureSupportDom();
    _focusNode.addListener(_onFrameworkFocusChange);
    _field.controller.addListener(_onControllerChange);
  }

  @override
  void didUpdateWidget(PlatformAutofillTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.field.controller != _field.controller) {
      oldWidget.field.controller.removeListener(_onControllerChange);
      _field.controller.addListener(_onControllerChange);
      _onControllerChange();
    }
  }

  @override
  void dispose() {
    _field.controller.removeListener(_onControllerChange);
    _focusNode.dispose();
    super.dispose();
  }

  // ---- Flutter → DOM -------------------------------------------------------

  void _onFrameworkFocusChange() {
    setState(() {}); // borda de foco do InputDecorator
    final input = _input;
    if (input == null) return; // o autofocus chega antes do elemento existir
    final domHasFocus = web.document.activeElement == input;
    if (_focusNode.hasFocus && !domHasFocus) {
      _focusInputWhenAttached();
    } else if (!_focusNode.hasFocus && domHasFocus) {
      input.blur();
    }
  }

  /// `focus()` num elemento fora do DOM não faz nada, e o Flutter só pendura o
  /// platform view na página no frame seguinte à criação. Tenta por ~1 s.
  void _focusInputWhenAttached([int attempt = 0]) {
    final input = _input;
    if (!mounted || input == null || !_focusNode.hasFocus) return;
    if (input.isConnected) {
      input.focus();
    } else if (attempt < 20) {
      Future.delayed(const Duration(milliseconds: 50), () => _focusInputWhenAttached(attempt + 1));
    }
  }

  void _onControllerChange() {
    final input = _input;
    final text = _field.controller.text;
    if (input != null && input.value != text) {
      input.value = text;
    }
    final state = _formFieldKey.currentState;
    if (state != null && state.value != text) {
      state.didChange(text);
    }
  }

  // ---- DOM → Flutter -------------------------------------------------------

  void _onElementCreated(Object element) {
    final input = element as web.HTMLInputElement;
    _input = input;

    input
      ..className = 'hhub-autofill-input'
      ..value = _field.controller.text
      ..setAttribute('form', _formId)
      ..setAttribute('spellcheck', 'false')
      ..setAttribute('autocorrect', 'off');
    _applyAttributes();

    // O valor muda por digitação, colar e também pelo preenchimento do
    // gerenciador de senhas, que dispara `input`/`change` no elemento.
    void onValue(web.Event _) {
      if (!mounted) return;
      final value = input.value;
      if (_field.controller.text != value) {
        _field.controller.text = value; // _onControllerChange avisa o FormField
      }
      setState(() {}); // isEmpty do rótulo
    }

    input
      ..addEventListener('input', onValue.toJS)
      ..addEventListener('change', onValue.toJS)
      ..addEventListener(
        'focus',
        ((web.Event _) {
          if (mounted && !_focusNode.hasFocus) _focusNode.requestFocus();
        }).toJS,
      )
      ..addEventListener(
        'blur',
        ((web.FocusEvent event) {
          // relatedTarget nulo = a janela perdeu o foco (ex.: abriu o popup do
          // Bitwarden). Aí o foco do Flutter fica onde está, para voltar ao
          // campo quando a janela voltar.
          if (!mounted || event.relatedTarget == null) return;
          if (_focusNode.hasFocus) _focusNode.unfocus();
        }).toJS,
      );

    // O elemento ainda não está no DOM aqui; o foco (autofocus) vai depois.
    _focusInputWhenAttached();
  }

  /// Atributos que dependem dos parâmetros do widget e do tema.
  void _applyAttributes() {
    final input = _input;
    if (input == null) return;

    final autocomplete = _autocompleteFor(_field.autofillHint);
    final type = _field.obscureText
        ? 'password'
        : _field.keyboardType == TextInputType.emailAddress
        ? 'email'
        : 'text';
    if (input.type != type) input.type = type;
    // Sem autofill (convite) o campo fica sem name/id, para nenhum gerenciador
    // de senha achar que é usuário.
    if (autocomplete == 'off') {
      input
        ..removeAttribute('name')
        ..removeAttribute('id');
    } else {
      input
        ..name = autocomplete
        ..id = 'hhub-$autocomplete';
    }
    input
      ..autocomplete = autocomplete
      ..disabled = !_field.enabled
      ..setAttribute('aria-label', _field.labelText)
      ..setAttribute('autocapitalize', type == 'text' ? 'sentences' : 'off')
      ..setAttribute('enterkeyhint', _enterKeyHint(_field.textInputAction));

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final style = theme.textTheme.bodyLarge;
    final fontSize = style?.fontSize ?? 15;
    final lineHeight = fontSize * (style?.height ?? 1.4);
    input.style
      ..setProperty(
        '--hhub-text',
        _css(_field.enabled ? cs.onSurface : cs.onSurface.withValues(alpha: 0.38)),
      )
      ..setProperty('--hhub-fill', _css(theme.inputDecorationTheme.fillColor ?? cs.surface))
      ..setProperty('--hhub-caret', _css(cs.primary))
      ..setProperty('--hhub-selection', _css(cs.primary.withValues(alpha: 0.35)))
      ..fontSize = '${fontSize}px'
      ..lineHeight = '${lineHeight}px';
  }

  // ---- Teclado -------------------------------------------------------------

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    // Tab segue a navegação de foco do Flutter (que leva o foco do DOM junto).
    if (key == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) {
        if (_field.textInputAction == TextInputAction.next) {
          node.nextFocus();
        } else {
          _field.onSubmitted?.call(_field.controller.text);
        }
      }
      return KeyEventResult.handled;
    }
    // Todo o resto (letras, setas, Ctrl+V, Backspace...) é do <input>: não deixa
    // os atalhos do Flutter (setas rolam a tela, por exemplo) engolirem a tecla.
    return KeyEventResult.skipRemainingHandlers;
  }

  // ---- Build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    _applyAttributes();

    return FormField<String>(
      key: _formFieldKey,
      initialValue: _field.controller.text,
      validator: _field.validator,
      enabled: _field.enabled,
      builder: (state) => Focus(
        focusNode: _focusNode,
        autofocus: _field.autofocus,
        canRequestFocus: _field.enabled,
        onKeyEvent: _onKeyEvent,
        child: GestureDetector(
          // Clicar no padding da moldura (fora do <input>) também foca.
          onTap: _field.enabled ? _focusNode.requestFocus : null,
          child: MouseRegion(
            cursor: _field.enabled ? SystemMouseCursors.text : SystemMouseCursors.basic,
            child: InputDecorator(
              isFocused: _focusNode.hasFocus,
              isEmpty: _field.controller.text.isEmpty,
              decoration: InputDecoration(
                labelText: _field.labelText,
                helperText: _field.helperText,
                suffixIcon: _field.suffixIcon,
                errorText: state.errorText,
                enabled: _field.enabled,
              ),
              child: SizedBox(
                height:
                    (Theme.of(context).textTheme.bodyLarge?.fontSize ?? 15) *
                    (Theme.of(context).textTheme.bodyLarge?.height ?? 1.4),
                // O HtmlElementView tem um nó de foco próprio; sem o ExcludeFocus o
                // Tab pararia nele em vez de ir para o próximo campo.
                child: ExcludeFocus(
                  child: HtmlElementView.fromTagName(
                    tagName: 'input',
                    onElementCreated: _onElementCreated,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Utilitários ---------------------------------------------------------

  static String _autocompleteFor(String? hint) => switch (hint) {
    AutofillHints.username => 'username',
    AutofillHints.email => 'email',
    AutofillHints.password => 'current-password',
    AutofillHints.newPassword => 'new-password',
    AutofillHints.name => 'name',
    _ => 'off',
  };

  static String _enterKeyHint(TextInputAction? action) => switch (action) {
    TextInputAction.next => 'next',
    TextInputAction.go => 'go',
    TextInputAction.send => 'send',
    TextInputAction.search => 'search',
    _ => 'done',
  };

  static String _css(Color c) =>
      'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, ${(c.b * 255).round()}, ${c.a.toStringAsFixed(3)})';

  /// Cria (uma vez por página) o `<form>` escondido e a folha de estilo dos inputs.
  static void _ensureSupportDom() {
    final doc = web.document;
    if (doc.getElementById(_formId) != null) return;

    final form = doc.createElement('form') as web.HTMLFormElement
      ..id = _formId
      ..method = 'post'
      ..action = '#';
    form.style.display = 'none';
    // Nunca navega: quem envia é o botão "Entrar" do Flutter.
    form.addEventListener('submit', ((web.Event e) => e.preventDefault()).toJS);
    doc.body!.append(form);

    final style = doc.createElement('style')
      ..id = '$_formId-style'
      ..textContent = '''
.hhub-autofill-input {
  box-sizing: border-box;
  width: 100%;
  height: 100%;
  margin: 0;
  padding: 0;
  border: none;
  outline: none;
  background: transparent;
  color: var(--hhub-text);
  caret-color: var(--hhub-caret);
  font-family: Inter, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
  font-weight: 400;
}
.hhub-autofill-input::selection { background: var(--hhub-selection); }
/* O Chrome pinta campo preenchido automaticamente de azul/amarelo claro. */
.hhub-autofill-input:-webkit-autofill,
.hhub-autofill-input:-webkit-autofill:hover,
.hhub-autofill-input:-webkit-autofill:focus {
  -webkit-text-fill-color: var(--hhub-text);
  box-shadow: 0 0 0 1000px var(--hhub-fill) inset;
  caret-color: var(--hhub-caret);
}
.hhub-autofill-input::-ms-reveal { display: none; }
''';
    doc.head!.append(style);
  }
}

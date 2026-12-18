import 'package:flutter/material.dart';

import 'autofill_text_field.dart';

/// Fora da web: o [TextFormField] de sempre, com a dica de autofill.
class PlatformAutofillTextField extends StatelessWidget {
  const PlatformAutofillTextField({super.key, required this.field});

  final AutofillTextField field;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: field.controller,
      enabled: field.enabled,
      autofocus: field.autofocus,
      obscureText: field.obscureText,
      keyboardType: field.keyboardType,
      textInputAction: field.textInputAction,
      autofillHints: [?field.autofillHint],
      onFieldSubmitted: field.onSubmitted,
      validator: field.validator,
      decoration: InputDecoration(
        labelText: field.labelText,
        helperText: field.helperText,
        suffixIcon: field.suffixIcon,
      ),
    );
  }
}

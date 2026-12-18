import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:my_platform/themes/theme.dart';
import 'package:my_platform/themes/tokens.dart';
import 'package:my_platform/widgets/auth_gate.dart';

/// O `AuthGate` precisa esvaziar a pilha de telas quando a sessão cai, e isso
/// acontece fora de qualquer `BuildContext` de tela.
final appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  // Nomes de dia e mês ("quinta, 18 de dezembro") no DateFormat.
  Intl.defaultLocale = 'pt_BR';
  await initializeDateFormatting('pt_BR');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // Na web isso vira o título da aba do navegador e sobrescreve o <title> do
      // web/index.html — por isso o nome definitivo tem que estar aqui também.
      title: 'H-hub',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      theme: CustomTheme.lightThemeData(),
      darkTheme: CustomTheme.darkThemeData(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // No celular, títulos e números grandes usam a escala menor dos tokens.
      builder: (context, child) {
        if (MediaQuery.sizeOf(context).width >= Breakpoints.tablet) return child!;
        final theme = Theme.of(context);
        return Theme(
          data: theme.copyWith(textTheme: CustomTheme.compactTextTheme(theme.textTheme)),
          child: child!,
        );
      },
      home: const AuthGate(),
    );
  }
}

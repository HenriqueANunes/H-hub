import 'package:flutter/material.dart';

/// Tokens do design "Grafite azul" (canvas H-hub · Direções visuais, página
/// "A · Todas as telas", artboard Design tokens). Mudou lá, muda aqui.
abstract final class HhubPalette {
  // Escuro (tema principal)
  static const darkPrimary = Color(0xFF5B9BFF);
  static const darkOnPrimary = Color(0xFF04172F);
  static const darkPrimaryContainer = Color(0xFF16243A);
  static const darkOnPrimaryContainer = Color(0xFFA9C8FF);
  static const darkPrimaryBorder = Color(0xFF2B4570);
  static const darkSecondary = Color(0xFFF5B95F);
  static const darkOnSecondary = Color(0xFF2B1C02);
  static const darkSecondaryContainer = Color(0xFF352A17);
  static const darkOnSecondaryContainer = Color(0xFFFFD9A0);
  static const darkSurface = Color(0xFF0E1113);
  static const darkSurfaceContainerLow = Color(0xFF121619);
  static const darkSurfaceContainer = Color(0xFF171B1F);
  static const darkSurfaceContainerHigh = Color(0xFF1E2429);
  static const darkSurfaceContainerHighest = Color(0xFF262D33);
  static const darkOnSurface = Color(0xFFECEFF1);
  static const darkOnSurfaceVariant = Color(0xFFA3ADB5);
  static const darkTextMuted = Color(0xFF7D8790);
  static const darkOutline = Color(0xFF2F373E);
  static const darkOutlineVariant = Color(0xFF262D33);
  static const darkSuccess = Color(0xFF3DDC97);
  static const darkError = Color(0xFFFF7A7A);
  static const darkOnError = Color(0xFF3A0B0B);
  static const darkErrorContainer = Color(0xFF3A1D1F);
  static const darkOnErrorContainer = Color(0xFFFFB4B0);
  static const darkInverseSurface = Color(0xFFECEFF1);
  static const darkOnInverseSurface = Color(0xFF111518);
  static const darkInversePrimary = Color(0xFF1F5FD6);
  static const darkScrim = Color(0xB8050708); // #050708 a 72%

  // Claro (segue o tema do sistema)
  static const lightPrimary = Color(0xFF1F5FD6);
  static const lightOnPrimary = Color(0xFFFFFFFF);
  static const lightPrimaryContainer = Color(0xFFDCE7FD);
  static const lightOnPrimaryContainer = Color(0xFF0B2F6B);
  static const lightPrimaryBorder = Color(0xFFB7CCF7);
  static const lightSecondary = Color(0xFF9A5B00);
  static const lightOnSecondary = Color(0xFFFFFFFF);
  static const lightSecondaryContainer = Color(0xFFFCEBD2);
  static const lightOnSecondaryContainer = Color(0xFF4A2C00);
  static const lightSurface = Color(0xFFF7F8F8);
  static const lightSurfaceContainerLow = Color(0xFFF1F3F4);
  static const lightSurfaceContainer = Color(0xFFFFFFFF);
  static const lightSurfaceContainerHigh = Color(0xFFFFFFFF);
  static const lightSurfaceContainerHighest = Color(0xFFE9ECEE);
  static const lightOnSurface = Color(0xFF111518);
  static const lightOnSurfaceVariant = Color(0xFF4B565E);
  static const lightTextMuted = Color(0xFF66717A);
  static const lightOutline = Color(0xFFC9D0D5);
  static const lightOutlineVariant = Color(0xFFE2E6E9);
  static const lightSuccess = Color(0xFF0A7D57);
  static const lightError = Color(0xFFC62828);
  static const lightOnError = Color(0xFFFFFFFF);
  static const lightErrorContainer = Color(0xFFFDE7E7);
  static const lightOnErrorContainer = Color(0xFF7F1D1D);
  static const lightInverseSurface = Color(0xFF1E2429);
  static const lightOnInverseSurface = Color(0xFFECEFF1);
  static const lightInversePrimary = Color(0xFF5B9BFF);
  static const lightScrim = Color(0x66111518); // #111518 a 40%
}

/// Escala de espaçamento, base 4.
abstract final class Spacing {
  static const double xxs = 4; // ícone ↔ texto
  static const double xs = 8; // entre chips
  static const double sm = 12; // entre campos lado a lado
  static const double md = 16; // entre cards
  static const double lg = 20; // padding de card
  static const double xl = 24; // padding de diálogo
  static const double xxl = 32; // entre seções
  static const double page = 40; // margem desktop
  static const double pageWide = 48; // margem desktop larga
  static const double hero = 64; // painel da marca (login)
}

/// Raios de borda.
abstract final class Radii {
  static const double skeleton = 6;
  static const double iconButton = 8;
  static const double control = 10; // botões, campos
  static const double tab = 12; // abas, checkbox em card
  static const double card = 16; // cards, FAB
  static const double dialog = 20; // diálogo desktop
  static const double sheet = 24; // bottom sheet, diálogo no celular
  static const double pill = 999; // badges, filtros

  static BorderRadius all(double r) => BorderRadius.all(Radius.circular(r));
}

/// Sombras: cards não têm sombra (usam borda); só o que flutua tem.
abstract final class Shadows {
  static const overlay = [
    BoxShadow(color: Color(0x73000000), blurRadius: 32, offset: Offset(0, 12)),
  ];
  static const snackbar = [
    BoxShadow(color: Color(0x59000000), blurRadius: 16, offset: Offset(0, 6)),
  ];
}

/// Pontos de quebra de layout.
abstract final class Breakpoints {
  /// Abaixo disso é celular: NavigationBar inferior, bottom sheet, lista em cards.
  static const double tablet = 600;

  /// A partir disso é desktop: menu lateral fixo, tabela, diálogo ou painel lateral.
  static const double desktop = 1024;

  /// Largura máxima da área de conteúdo no desktop.
  static const double contentMaxWidth = 1080;

  static const double sidebarWidth = 248;
  static const double sidePanelWidth = 480;
  static const double dialogWidth = 520;

  static bool isMobile(BuildContext context) => MediaQuery.sizeOf(context).width < tablet;
  static bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= desktop;
}

/// Cores que o ColorScheme do Material não tem. Use com
/// `Theme.of(context).extension<HhubColors>()!`.
@immutable
class HhubColors extends ThemeExtension<HhubColors> {
  const HhubColors({
    required this.textMuted,
    required this.success,
    required this.primaryBorder,
    required this.neutralBadge,
    required this.onNeutralBadge,
  });

  /// Texto terciário (legendas apagadas, "Em breve").
  final Color textMuted;

  /// Valor positivo, confirmação de sucesso.
  final Color success;

  /// Borda dos cards em destaque (total, módulo ativo).
  final Color primaryBorder;

  /// Etiqueta "Sem data". "Recorrente" usa primaryContainer/primary e
  /// "Por período" usa secondaryContainer/secondary.
  final Color neutralBadge;
  final Color onNeutralBadge;

  static const dark = HhubColors(
    textMuted: HhubPalette.darkTextMuted,
    success: HhubPalette.darkSuccess,
    primaryBorder: HhubPalette.darkPrimaryBorder,
    neutralBadge: Color(0xFF242A2F),
    onNeutralBadge: Color(0xFFC5CDD3),
  );

  static const light = HhubColors(
    textMuted: HhubPalette.lightTextMuted,
    success: HhubPalette.lightSuccess,
    primaryBorder: HhubPalette.lightPrimaryBorder,
    neutralBadge: Color(0xFFE9ECEE),
    onNeutralBadge: Color(0xFF4B565E),
  );

  @override
  HhubColors copyWith({
    Color? textMuted,
    Color? success,
    Color? primaryBorder,
    Color? neutralBadge,
    Color? onNeutralBadge,
  }) {
    return HhubColors(
      textMuted: textMuted ?? this.textMuted,
      success: success ?? this.success,
      primaryBorder: primaryBorder ?? this.primaryBorder,
      neutralBadge: neutralBadge ?? this.neutralBadge,
      onNeutralBadge: onNeutralBadge ?? this.onNeutralBadge,
    );
  }

  @override
  HhubColors lerp(HhubColors? other, double t) {
    if (other == null) return this;
    return HhubColors(
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      success: Color.lerp(success, other.success, t)!,
      primaryBorder: Color.lerp(primaryBorder, other.primaryBorder, t)!,
      neutralBadge: Color.lerp(neutralBadge, other.neutralBadge, t)!,
      onNeutralBadge: Color.lerp(onNeutralBadge, other.onNeutralBadge, t)!,
    );
  }
}

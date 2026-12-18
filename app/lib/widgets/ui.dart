import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:my_platform/models/expense_model.dart';
import 'package:my_platform/themes/tokens.dart';

/// Peças visuais repetidas entre as telas (design "Grafite azul").

final NumberFormat _brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
final DateFormat _date = DateFormat('dd/MM/yyyy');

String formatBrl(double value) => _brl.format(value);
String formatDate(DateTime date) => _date.format(date);

extension ThemeShortcuts on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  /// Cai no padrão do brilho quando o tema não tem a extensão (testes).
  HhubColors get hhub {
    final theme = Theme.of(this);
    return theme.extension<HhubColors>() ??
        (theme.brightness == Brightness.dark ? HhubColors.dark : HhubColors.light);
  }
}

/// Módulos que ainda vão entrar no hub. Aparecem como "Em breve".
class SoonModule {
  const SoonModule(this.icon, this.name, this.description);
  final IconData icon;
  final String name;
  final String description;
}

const soonModules = [
  SoonModule(Icons.checklist_rounded, 'Tarefas', 'Listas e lembretes'),
  SoonModule(Icons.favorite_border_rounded, 'Saúde', 'Treinos e hábitos'),
  SoonModule(Icons.menu_book_rounded, 'Leituras', 'Livros e anotações'),
  SoonModule(Icons.cottage_outlined, 'Casa', 'Contas e manutenção'),
  SoonModule(Icons.flight_rounded, 'Viagens', 'Roteiros e gastos'),
];

/// O quadradinho "H" da marca.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: Radii.all(size / 4),
      ),
      child: Text(
        'H',
        style: TextStyle(
          color: context.colors.onPrimary,
          fontWeight: FontWeight.w700,
          fontSize: size / 2,
        ),
      ),
    );
  }
}

/// Área de conteúdo rolável, centralizada e com a margem do ponto de quebra.
class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.child, this.bottomPadding});
  final Widget child;
  final double? bottomPadding;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width >= Breakpoints.desktop
        ? Spacing.pageWide
        : width >= Breakpoints.tablet
            ? Spacing.xl
            : Spacing.md;
    final vertical = width >= Breakpoints.desktop ? Spacing.page : Spacing.md;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(horizontal, vertical, horizontal, bottomPadding ?? vertical),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Breakpoints.contentMaxWidth),
          child: child,
        ),
      ),
    );
  }
}

/// Card do design: superfície com borda de 1px e raio 16. `highlighted` usa a
/// borda azul (total, módulo ativo).
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Spacing.xl),
    this.highlighted = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = Radii.all(Radii.card);
    return Material(
      color: context.colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: highlighted ? context.hhub.primaryBorder : context.colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Ícone dentro de um quadrado colorido (cards de módulo, estados vazios).
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.size = 40,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? context.colors.primaryContainer,
        borderRadius: Radii.all(size >= 52 ? 14 : 10),
      ),
      child: Icon(icon, size: size * 0.5, color: foreground ?? context.colors.primary),
    );
  }
}

/// Etiqueta em pílula.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.foreground, required this.background});
  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: Radii.all(Radii.pill)),
      child: Text(
        label,
        style: context.text.labelMedium?.copyWith(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// As regras de data da despesa, como o formulário as entende.
enum ExpenseKind { recurring, period, always }

extension ExpenseDisplay on ExpenseModel {
  ExpenseKind get kind {
    if (dateStart == null && dateEnd == null) return ExpenseKind.always;
    if (dateStart != null && dateEnd == null) return ExpenseKind.recurring;
    return ExpenseKind.period;
  }

  /// "desde 01/01/2026", "01/06/2026 a 01/11/2026", "vale sempre"…
  String get datesLabel {
    switch (kind) {
      case ExpenseKind.always:
        return 'vale sempre';
      case ExpenseKind.recurring:
        return 'desde ${formatDate(dateStart!)}';
      case ExpenseKind.period:
        if (dateStart == null) return 'até ${formatDate(dateEnd!)}';
        return '${formatDate(dateStart!)} a ${formatDate(dateEnd!)}';
    }
  }
}

class ExpenseKindBadge extends StatelessWidget {
  const ExpenseKindBadge({super.key, required this.kind});
  final ExpenseKind kind;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return switch (kind) {
      ExpenseKind.recurring =>
        Pill(label: 'Recorrente', foreground: cs.primary, background: cs.primaryContainer),
      ExpenseKind.period =>
        Pill(label: 'Por período', foreground: cs.secondary, background: cs.secondaryContainer),
      ExpenseKind.always => Pill(
          label: 'Sem data',
          foreground: context.hhub.onNeutralBadge,
          background: context.hhub.neutralBadge,
        ),
    };
  }
}

/// "Crédito" com o ícone do cartão, na cor secundária.
class CreditTag extends StatelessWidget {
  const CreditTag({super.key, this.label = 'Crédito'});
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.secondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.credit_card_rounded, size: 16, color: color),
        const SizedBox(width: 4),
        Text(label, style: context.text.labelMedium?.copyWith(color: color)),
      ],
    );
  }
}

/// Abas lado a lado em pílula (Despesas | Cálculo mensal).
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.expand = false,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// No celular as abas dividem a largura toda.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tabs = [
      for (var i = 0; i < labels.length; i++)
        _tab(context, labels[i], i == selected, () => onChanged(i)),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: Radii.all(Radii.tab),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final tab in tabs) expand ? Expanded(child: tab) : tab,
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, String label, bool isSelected, VoidCallback onTap) {
    final cs = context.colors;
    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? cs.primaryContainer : Colors.transparent,
        borderRadius: Radii.all(9),
        child: InkWell(
          borderRadius: Radii.all(9),
          onTap: isSelected ? null : onTap,
          child: Container(
            height: 38,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Text(
              label,
              style: context.text.labelLarge?.copyWith(
                color: isSelected ? cs.primary : cs.onSurfaceVariant,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado vazio, de erro ou qualquer aviso centralizado com ícone.
class MessageState extends StatelessWidget {
  const MessageState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.page, horizontal: Spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTile(
            icon: icon,
            size: 56,
            background: isError ? cs.errorContainer : cs.primaryContainer,
            foreground: isError ? cs.onErrorContainer : cs.primary,
          ),
          const SizedBox(height: Spacing.md),
          Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: Spacing.xs),
            Text(
              message!,
              style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: Spacing.md),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Faixa de erro em cima de formulários ("E-mail ou senha inválidos").
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Spacing.sm),
        decoration: BoxDecoration(color: cs.errorContainer, borderRadius: Radii.all(Radii.control)),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 20, color: cs.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: context.text.bodyMedium?.copyWith(
                  color: cs.onErrorContainer,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Spinner pequeno para dentro de botões em carregamento.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: color ?? context.colors.onPrimary,
      ),
    );
  }
}

/// Snackbar de sucesso (ícone verde) ou de erro.
void showAppSnackBar(BuildContext context, String message, {bool isError = false}) {
  final messenger = ScaffoldMessenger.of(context);
  final cs = Theme.of(context).colorScheme;
  final hhub = context.hhub;
  // No snackbar (fundo invertido) as cores do tema claro é que têm contraste.
  final iconColor = isError
      ? (cs.brightness == Brightness.dark ? HhubPalette.lightError : HhubPalette.darkError)
      : (cs.brightness == Brightness.dark ? HhubPalette.lightSuccess : hhub.success);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              color: iconColor,
              size: 20,
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

/// "Excluir despesa?" — devolve true se a pessoa confirmou.
Future<bool> confirmDeleteExpense(BuildContext context, ExpenseModel expense) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final cs = Theme.of(dialogContext).colorScheme;
      final text = Theme.of(dialogContext).textTheme;
      return AlertDialog(
        icon: Icon(Icons.delete_outline_rounded, color: cs.onErrorContainer),
        title: const Text('Excluir despesa?'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Tem certeza que você quer deletar essa despesa?', textAlign: TextAlign.center),
              const SizedBox(height: Spacing.md),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Spacing.sm),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: Radii.all(Radii.tab),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(expense.name, style: text.bodyMedium)),
                    Text(
                      formatBrl(expense.value),
                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: cs.onSurface),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
            child: const Text('Excluir'),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

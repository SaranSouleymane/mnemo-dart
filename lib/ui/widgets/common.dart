import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Vrai sur les bureaux Flutter (Windows/macOS/Linux) : la mise en page
/// adopte alors les codes desktop (barre latérale, dialogues, densité).
bool estBureau(BuildContext context) =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Feuille contextuelle sur mobile, boîte de dialogue centrée sur bureau.
Future<T?> ouvrirFeuille<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool showDragHandle = true,
  Color? backgroundColor,
  double largeurMax = 560,
}) {
  if (estBureau(context)) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: backgroundColor ?? MnemoColors.surface,
        insetPadding: const EdgeInsets.all(40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: MnemoColors.border),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: largeurMax, maxHeight: 680),
          child: SingleChildScrollView(child: Builder(builder: builder)),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    builder: builder,
  );
}

/// Marque Memora Prime : l'icône de l'application, générée depuis
/// `iconmnemo.jpg` (carré sarcelle arrondi, cerveau, crayon et livre).
class MnemoMark extends StatelessWidget {
  const MnemoMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/icon/icon_mark.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// Centre et borne la colonne de travail sur bureau : les écrans poussés
/// (détail d'un cours, examens, révision, aperçus) gardent une largeur lisible
/// au lieu de s'étirer sur toute la fenêtre. Sans effet sur mobile.
Widget colonneBureau(BuildContext context, Widget child, {double max = 1040}) {
  if (!estBureau(context)) return child;
  return Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: child,
    ),
  );
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.radius,
    this.onTap,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final double? radius;
  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final bureau = estBureau(context);
    final rayon = radius ?? (bureau ? 8 : 16);
    final marge = padding ?? EdgeInsets.all(bureau ? 12 : 16);
    final decoration = BoxDecoration(
      color: color ?? palette.surface,
      borderRadius: BorderRadius.circular(rayon),
      // Mobile Material You : cartes tonales sans bordure (sauf bordure demandée).
      border: borderColor != null
          ? Border.all(color: borderColor!)
          : (bureau ? Border.all(color: palette.border) : null),
    );
    if (onTap == null) {
      return Container(padding: marge, decoration: decoration, child: child);
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(rayon),
        child: Ink(padding: marge, decoration: decoration, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    return Padding(
      padding: EdgeInsets.only(bottom: bureau ? 8 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: bureau
                      ? Theme.of(context).textTheme.headlineSmall
                      : Theme.of(context).textTheme.titleMedium,
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
          if (action != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    this.background,
    this.foreground,
    this.icon,
  });

  final String label;
  final Color? background;
  final Color? foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final bureau = estBureau(context);
    final color = foreground ??
        (bureau ? palette.textMuted : palette.onSecondaryContainer);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: bureau ? 8 : 10,
        vertical: bureau ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: background ??
            (bureau ? palette.background : palette.secondaryContainer),
        borderRadius: BorderRadius.circular(bureau ? 4 : 999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: bureau ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    this.accent,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final accentColor = accent ?? MnemoColors.primary;
    final bureau = estBureau(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: bureau ? 12 : 14,
        vertical: bureau ? 10 : 14,
      ),
      decoration: BoxDecoration(
        color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
        borderRadius: BorderRadius.circular(bureau ? 8 : 16),
        border: bureau ? Border.all(color: MnemoColors.border) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accentColor),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontSize: bureau ? 20 : 22),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 28,
          vertical: bureau ? 24 : 36,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: bureau ? 48 : 64,
              height: bureau ? 48 : 64,
              decoration: BoxDecoration(
                color: MnemoColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: bureau
                    ? MnemoColors.primary
                    : MnemoColors.onSecondaryContainer,
                size: bureau ? 22 : 28,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style:
                  (bureau
                          ? Theme.of(context).textTheme.bodySmall
                          : Theme.of(context).textTheme.bodyMedium)
                      ?.copyWith(height: 1.5, color: MnemoColors.textMuted),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class AiDisclaimer extends StatelessWidget {
  const AiDisclaimer({super.key, this.note});

  final String? note;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final bureau = estBureau(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bureau ? palette.background : palette.surfaceContainer,
        borderRadius: BorderRadius.circular(bureau ? 8 : 12),
        border: bureau ? Border.all(color: palette.border) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_outlined, size: 16, color: palette.textMuted),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              note == null
                  ? 'Contenu généré par IA à partir de ton cours. Garde ton cours comme référence et vérifie les points importants.'
                  : '$note Contenu généré par IA : garde ton cours comme référence et vérifie les points importants.',
              style: TextStyle(
                fontSize: bureau ? 11.5 : 12,
                height: 1.45,
                color: palette.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final bureau = estBureau(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 16,
        vertical: compact ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: palette.sandSoft,
        borderRadius: BorderRadius.circular(bureau ? 8 : 12),
        border: bureau
            ? Border.all(color: palette.sand.withValues(alpha: 0.6))
            : null,
      ),
      child: Row(
        children: [
          Icon(Icons.science_outlined, size: 18, color: palette.sandIcon),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Mode démonstration : le serveur utilise des contenus d\'exemple, sans IA.',
              style: TextStyle(
                fontSize: compact ? 12 : 12.5,
                height: 1.4,
                color: palette.sandInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.size,
    required this.center,
    this.trackColor = Colors.white24,
    this.color,
    this.stroke = 7,
  });

  final double value;
  final double size;
  final Widget center;
  final Color trackColor;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          value: value.clamp(0, 1),
          track: trackColor,
          color: color ?? palette.sand,
          stroke: stroke,
        ),
        child: Center(child: center),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.track,
    required this.color,
    required this.stroke,
  });

  final double value;
  final Color track;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final valuePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (value > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        valuePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

/// Message d'erreur doux, réutilisé par tous les écrans.
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.message, this.onClose});

  final String message;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final bureau = estBureau(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.dangerSoft,
        borderRadius: BorderRadius.circular(bureau ? 8 : 12),
        border: bureau
            ? Border.all(color: palette.danger.withValues(alpha: 0.25))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: palette.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: palette.danger,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
          if (onClose != null)
            InkWell(
              onTap: onClose,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: EdgeInsets.all(2),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: palette.danger,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

void showToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
}

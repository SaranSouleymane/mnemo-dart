import 'package:flutter/material.dart';

import '../services/stockage_commun.dart' show tailleLisibleStockage;
import 'format.dart';
import 'widgets/common.dart';

/// Choix d'export de sauvegarde : true = fichiers des cours inclus.
Future<bool?> demanderSauvegardeAvecFichiers(
  BuildContext context, {
  required int count,
  required int bytes,
}) {
  return ouvrirFeuille<bool>(
    context: context,
    builder: (ctx) => _ChoixFeuille(
      title: 'Sauvegarder les données',
      message: 'Cours, supports et examens sont toujours sauvegardés.',
      choix: [
        _Option(
          icon: Icons.inventory_2_outlined,
          title: 'Contenu seulement',
          detail:
              'QCM, flashcards, fiches, exercices et progression. '
              'Les fichiers des cours ne seront pas relis après restauration.',
          value: false,
        ),
        _Option(
          icon: Icons.attach_file_rounded,
          title: 'Contenu + fichiers des cours',
          detail:
              '$count ${plural(count, 'fichier')} PDF, Word, PowerPoint '
              '(${tailleLisibleStockage(bytes)}). Plus lourd, mais les cours '
              'restent lisibles après restauration.',
          value: true,
        ),
      ],
    ),
  );
}

/// Choix de partage d'un cours : true = fichier d'origine joint.
Future<bool?> demanderPartageAvecFichier(
  BuildContext context, {
  required String titre,
  required String fileName,
  required int bytes,
}) {
  return ouvrirFeuille<bool>(
    context: context,
    builder: (ctx) => _ChoixFeuille(
      title: 'Partager « $titre »',
      message:
          'Ce cours a un fichier d\'origine : $fileName '
          '(${tailleLisibleStockage(bytes)}).',
      choix: [
        _Option(
          icon: Icons.attach_file_rounded,
          title: 'Supports + fichier d\'origine',
          detail:
              'Un seul fichier à envoyer. Après import, Memora Prime rattache le '
              'fichier au cours : il reste lisible.',
          value: true,
        ),
        _Option(
          icon: Icons.description_outlined,
          title: 'Supports seulement',
          detail:
              'Plus léger. Le fichier PDF, Word ou PowerPoint n\'est pas joint.',
          value: false,
        ),
      ],
    ),
  );
}

class _Option {
  const _Option({
    required this.icon,
    required this.title,
    required this.detail,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool value;
}

class _ChoixFeuille extends StatelessWidget {
  const _ChoixFeuille({
    required this.title,
    required this.message,
    required this.choix,
  });

  final String title;
  final String message;
  final List<_Option> choix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(message, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            for (final option in choix) ...[
              _Choix(
                icon: option.icon,
                title: option.title,
                detail: option.detail,
                onTap: () => Navigator.pop(context, option.value),
              ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Annuler'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choix extends StatelessWidget {
  const _Choix({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(detail, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

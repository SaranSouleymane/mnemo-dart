import 'package:flutter/material.dart';

import '../services/stockage_commun.dart' show tailleLisibleStockage;
import 'format.dart';

/// Choix d'export de sauvegarde : true = fichiers des cours inclus.
Future<bool?> demanderSauvegardeAvecFichiers(
  BuildContext context, {
  required int count,
  required int bytes,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sauvegarder les données'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cours, supports et examens sont toujours sauvegardés.',
            ),
            const SizedBox(height: 10),
            _Choix(
              icon: Icons.inventory_2_outlined,
              title: 'Contenu seulement',
              detail:
                  'QCM, flashcards, fiches, exercices et progression. '
                  'Les fichiers des cours ne seront pas relis après restauration.',
              onTap: () => Navigator.pop(context, false),
            ),
            _Choix(
              icon: Icons.attach_file_rounded,
              title: 'Contenu + fichiers des cours',
              detail:
                  '$count ${plural(count, 'fichier')} PDF, Word, PowerPoint '
                  '(${tailleLisibleStockage(bytes)}). Plus lourd, mais les cours '
                  'restent lisibles après restauration.',
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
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
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Partager « $titre »'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ce cours a un fichier d\'origine : $fileName '
              '(${tailleLisibleStockage(bytes)}).',
            ),
            const SizedBox(height: 10),
            _Choix(
              icon: Icons.attach_file_rounded,
              title: 'Supports + fichier d\'origine',
              detail:
                  'Un seul fichier à envoyer. Après import, Memora Prime rattache le '
                  'fichier au cours : il reste lisible.',
              onTap: () => Navigator.pop(context, true),
            ),
            _Choix(
              icon: Icons.description_outlined,
              title: 'Supports seulement',
              detail:
                  'Plus léger. Le fichier PDF, Word ou PowerPoint n\'est pas joint.',
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    ),
  );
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
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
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
    );
  }
}

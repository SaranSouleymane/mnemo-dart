import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/source.dart';
import '../services/source_scope.dart';
import 'format.dart';
import 'widgets/common.dart';

class SourceScopeChoice {
  const SourceScopeChoice(this.selection);

  /// `null` = tout le cours.
  final Set<int>? selection;
}

Future<SourceScopeChoice?> showSourceScopeSheet(
  BuildContext context, {
  required SourceDoc source,
  required List<SourcePart> parts,
  required Set<int>? selection,
}) {
  return ouvrirFeuille<SourceScopeChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: MnemoColors.background,
    builder: (_) =>
        _SourceScopeSheet(source: source, parts: parts, initial: selection),
  );
}

class _SourceScopeSheet extends StatefulWidget {
  const _SourceScopeSheet({
    required this.source,
    required this.parts,
    required this.initial,
  });

  final SourceDoc source;
  final List<SourcePart> parts;
  final Set<int>? initial;

  @override
  State<_SourceScopeSheet> createState() => _SourceScopeSheetState();
}

class _SourceScopeSheetState extends State<_SourceScopeSheet> {
  late Set<int> _selected = _selectionInitiale();

  Set<int> _selectionInitiale() {
    final utilisables = {
      for (final part in widget.parts)
        if (!part.isEmpty &&
            (widget.initial == null || widget.initial!.contains(part.index)))
          part.index,
    };
    if (SourceScope.charCount(widget.parts, utilisables) <=
        SourceScope.maxCaracteres) {
      return utilisables;
    }
    return SourceScope.dansLaLimite(widget.parts, parmi: utilisables);
  }

  Iterable<SourcePart> get _usable =>
      widget.parts.where((part) => !part.isEmpty);

  bool get _allSelected {
    final usable = _usable;
    return usable.isNotEmpty && usable.every((part) => _selected.contains(part.index));
  }

  bool get _noneSelected => _selected.isEmpty;

  void _toggleAll() {
    if (_allSelected) {
      setState(() => _selected = {});
      return;
    }
    final tous = {for (final part in _usable) part.index};
    if (SourceScope.charCount(widget.parts, tous) <= SourceScope.maxCaracteres) {
      setState(() => _selected = tous);
      return;
    }
    final retenues = SourceScope.dansLaLimite(widget.parts);
    setState(() => _selected = retenues);
    showToast(
      context,
      "Limite de ${charsLabel(SourceScope.maxCaracteres)} : "
      '${retenues.length} ${SourceScope.unit(widget.source.partsKind, retenues.length)} '
      "sur ${tous.length} cochées. Génère le reste dans une autre passe.",
    );
  }

  void _basculer(SourcePart part, bool cochee) {
    if (!cochee) {
      setState(() => _selected.remove(part.index));
      return;
    }
    if (!SourceScope.peutAjouter(widget.parts, _selected, part.index)) {
      showToast(
        context,
        "Limite de ${charsLabel(SourceScope.maxCaracteres)} par génération atteinte : "
        "décoche une partie avant d'en ajouter une autre.",
      );
      return;
    }
    setState(() => _selected.add(part.index));
  }

  Future<void> _preview(SourcePart part) async {
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: MnemoColors.background,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(estBureau(context) ? 8 : 20),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            part.label,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            charsLabel(part.text.length),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Fermer',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      part.isEmpty ? 'Aucun texte dans cette partie.' : part.text,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(height: 1.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chosen = SourceScope.selected(widget.parts, _selected);
    final chars = SourceScope.charCount(widget.parts, _selected);
    final totalChars = SourceScope.charCount(widget.parts, null);
    final trop = SourceScope.isVolumineux(widget.parts);
    final usableCount = _usable.length;
    final unit = SourceScope.unit(widget.source.partsKind, chosen.length);
    final height = MediaQuery.sizeOf(context).height * 0.82;
    final bool? allValue = _allSelected
        ? true
        : _noneSelected
            ? false
            : null;

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Parties à utiliser',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Le texte est déjà extrait et enregistré sur ton appareil. '
                  'Seules les parties cochées seront envoyées à l\'IA, et elles '
                  'ne seront jamais réextraites.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(height: 1.45),
                ),
                if (trop) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: MnemoColors.sandSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: MnemoColors.sand.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: MnemoColors.sandIcon,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cours très volumineux (${charsLabel(totalChars)}) : tout ne peut '
                            'pas être généré en une seule fois. Une génération envoie au maximum '
                            '${charsLabel(SourceScope.maxCaracteres)} de texte, découpé par lots. '
                            'Coche ici les ${SourceScope.unit(widget.source.partsKind, 2)} à traiter maintenant, '
                            'puis génère les autres dans une autre génération.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.45,
                              color: MnemoColors.sandInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  trop
                      ? '${chosen.length} $unit · ${charsLabel(chars)} sur ${charsLabel(SourceScope.maxCaracteres)}'
                      : '${chosen.length} $unit · ${charsLabel(chars)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: MnemoColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          CheckboxListTile(
            tristate: true,
            value: allValue,
            onChanged: usableCount == 0 ? null : (_) => _toggleAll(),
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: const Text(
              'Tout sélectionner',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: Text(
              '$usableCount ${SourceScope.unit(widget.source.partsKind, usableCount)}',
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              itemCount: widget.parts.length,
              itemBuilder: (context, index) {
                final part = widget.parts[index];
                final disabled = part.isEmpty;
                return CheckboxListTile(
                  value: !disabled && _selected.contains(part.index),
                  onChanged: disabled
                      ? null
                      : (value) => _basculer(part, value == true),
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(
                    part.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    disabled
                        ? 'Aucun texte dans cette partie'
                        : '${_apercu(part.text)} · ${charsLabel(part.text.length)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, height: 1.4),
                  ),
                  secondary: disabled
                      ? null
                      : IconButton(
                          onPressed: () => _preview(part),
                          tooltip: 'Prévisualiser',
                          icon: Icon(
                            Icons.visibility_outlined,
                            size: 20,
                            color: MnemoColors.textMuted,
                          ),
                        ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annuler'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(
                            SourceScopeChoice(
                              SourceScope.normalized(widget.parts, _selected),
                            ),
                          ),
                    child: const Text('Utiliser ces parties'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _apercu(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 90) return clean;
    return '${clean.substring(0, 90)}…';
  }
}

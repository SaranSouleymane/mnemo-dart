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
  late Set<int> _selected = {
    for (final part in widget.parts)
      if (!part.isEmpty &&
          (widget.initial == null || widget.initial!.contains(part.index)))
        part.index,
  };

  bool get _allSelected {
    final usable = widget.parts
        .where((part) => !part.isEmpty)
        .map((part) => part.index);
    return usable.every(_selected.contains);
  }

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected = {};
      } else {
        _selected = {
          for (final part in widget.parts)
            if (!part.isEmpty) part.index,
        };
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final unit = SourceScope.unit(widget.source.partsKind, widget.parts.length);
    final chosen = SourceScope.selected(widget.parts, _selected);
    final chars = SourceScope.charCount(widget.parts, _selected);
    final height = MediaQuery.sizeOf(context).height * 0.82;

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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      '${chosen.length} $unit · ${charsLabel(chars)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: MnemoColors.primary,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _toggleAll,
                      child: Text(_allSelected ? 'Aucune' : 'Tout cocher'),
                    ),
                  ],
                ),
              ],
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
                      : (value) => setState(() {
                          if (value == true) {
                            _selected.add(part.index);
                          } else {
                            _selected.remove(part.index);
                          }
                        }),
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
                        : '${_preview(part.text)} · ${charsLabel(part.text.length)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, height: 1.4),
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

  static String _preview(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 90) return clean;
    return '${clean.substring(0, 90)}…';
  }
}

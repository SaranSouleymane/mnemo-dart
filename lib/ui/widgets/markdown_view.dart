import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Rendu Markdown volontairement minimal : titres, listes, citations et gras.
/// L'IA produit toujours ce sous-ensemble, donc une librairie complète
/// alourdirait l'app pour aucun gain visuel.
class MarkdownView extends StatelessWidget {
  const MarkdownView({super.key, required this.markdown, this.compact = false});

  final String markdown;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = _parse(markdown);
    final widgets = <Widget>[];
    for (final block in blocks) {
      switch (block.type) {
        case _BlockType.h1:
          widgets.add(Padding(
            padding: EdgeInsets.only(top: widgets.isEmpty ? 0 : 14, bottom: 8),
            child: _rich(context, block.text, theme.textTheme.titleLarge?.copyWith(fontSize: 20)),
          ));
          break;
        case _BlockType.h2:
          widgets.add(Padding(
            padding: EdgeInsets.only(top: widgets.isEmpty ? 0 : 16, bottom: 6),
            child: _rich(context, block.text, theme.textTheme.titleMedium?.copyWith(fontSize: 16)),
          ));
          break;
        case _BlockType.h3:
          widgets.add(Padding(
            padding: EdgeInsets.only(top: widgets.isEmpty ? 0 : 12, bottom: 4),
            child: _rich(context, block.text, theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 14)),
          ));
          break;
        case _BlockType.bullet:
          widgets.add(Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 8, right: 10),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: MnemoColors.primary, shape: BoxShape.circle),
                ),
                Expanded(
                  child: _rich(
                    context,
                    block.text,
                    theme.textTheme.bodyMedium?.copyWith(fontSize: compact ? 13.5 : 14.5, height: 1.55),
                  ),
                ),
              ],
            ),
          ));
          break;
        case _BlockType.numbered:
          widgets.add(Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '${block.index}.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: MnemoColors.primary,
                      fontSize: 13.5,
                      height: 1.55,
                    ),
                  ),
                ),
                Expanded(
                  child: _rich(
                    context,
                    block.text,
                    theme.textTheme.bodyMedium?.copyWith(fontSize: compact ? 13.5 : 14.5, height: 1.55),
                  ),
                ),
              ],
            ),
          ));
          break;
        case _BlockType.quote:
          widgets.add(Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: MnemoColors.sand, width: 3)),
            ),
            child: _rich(
              context,
              block.text,
              theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
                color: MnemoColors.textMuted,
                fontSize: 13.5,
                height: 1.5,
              ),
            ),
          ));
          break;
        case _BlockType.divider:
          widgets.add(const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(),
          ));
          break;
        case _BlockType.paragraph:
          widgets.add(Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: _rich(
              context,
              block.text,
              theme.textTheme.bodyMedium?.copyWith(fontSize: compact ? 13.5 : 14.5, height: 1.6),
            ),
          ));
          break;
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
  }

  Text _rich(BuildContext context, String text, TextStyle? style) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium!;
    final spans = <TextSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|`(.+?)`');
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(TextSpan(
          text: match.group(1),
          style: base.copyWith(fontWeight: FontWeight.w700, color: MnemoColors.text),
        ));
      } else {
        spans.add(TextSpan(
          text: match.group(2),
          style: base.copyWith(
            fontFamily: 'monospace',
            fontSize: base.fontSize != null ? base.fontSize! - 1 : null,
            backgroundColor: MnemoColors.background,
          ),
        ));
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(TextSpan(style: base, children: spans), textAlign: TextAlign.start);
  }

  List<_Block> _parse(String source) {
    final blocks = <_Block>[];
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    final buffer = <String>[];

    void flush() {
      if (buffer.isEmpty) return;
      final text = buffer.join(' ').trim();
      if (text.isNotEmpty) blocks.add(_Block(_BlockType.paragraph, _clean(text)));
      buffer.clear();
    }

    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        flush();
        continue;
      }
      if (trimmed == '---' || trimmed == '***') {
        flush();
        blocks.add(const _Block(_BlockType.divider, ''));
        continue;
      }
      if (trimmed.startsWith('### ')) {
        flush();
        blocks.add(_Block(_BlockType.h3, _clean(trimmed.substring(4))));
        continue;
      }
      if (trimmed.startsWith('## ')) {
        flush();
        blocks.add(_Block(_BlockType.h2, _clean(trimmed.substring(3))));
        continue;
      }
      if (trimmed.startsWith('# ')) {
        flush();
        blocks.add(_Block(_BlockType.h1, _clean(trimmed.substring(2))));
        continue;
      }
      if (trimmed.startsWith('> ')) {
        flush();
        blocks.add(_Block(_BlockType.quote, _clean(trimmed.substring(2))));
        continue;
      }
      final bullet = RegExp(r'^[-*•]\s+(.*)$').firstMatch(trimmed);
      if (bullet != null) {
        flush();
        blocks.add(_Block(_BlockType.bullet, _clean(bullet.group(1)!)));
        continue;
      }
      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(trimmed);
      if (numbered != null) {
        flush();
        blocks.add(_Block(_BlockType.numbered, _clean(numbered.group(2)!), index: numbered.group(1)));
        continue;
      }
      buffer.add(trimmed);
    }
    flush();
    return blocks;
  }

  /// Retire les liens Markdown en gardant le libellé lisible.
  String _clean(String text) => text.replaceAllMapped(
        RegExp(r'\[([^\]]+)\]\([^)]+\)'),
        (match) => match.group(1) ?? '',
      );
}

enum _BlockType { h1, h2, h3, paragraph, bullet, numbered, quote, divider }

class _Block {
  const _Block(this.type, this.text, {this.index});
  final _BlockType type;
  final String text;
  final String? index;
}

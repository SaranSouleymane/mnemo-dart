import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/common.dart';
import '../format.dart';
import 'common.dart';

/// Marqueur affiché dans une case du calendrier (icône colorée, fond teinté).
class MarqueurJour {
  const MarqueurJour({required this.icone, required this.couleur, this.fond});

  final IconData icone;
  final Color couleur;
  final Color? fond;
}

/// Calendrier mensuel réel : grille de 6 semaines de hauteur fixe, lundi en
/// premier. Sert à cocher des jours ou à afficher des marqueurs.
class CalendrierMois extends StatelessWidget {
  const CalendrierMois({
    super.key,
    required this.annee,
    required this.mois,
    this.debut,
    this.fin,
    this.selection = const <String>{},
    this.marqueurs = const <String, MarqueurJour>{},
    this.onJour,
    this.cadre = true,
  });

  final int annee;
  final int mois;
  final DateTime? debut;
  final DateTime? fin;
  final Set<String> selection;
  final Map<String, MarqueurJour> marqueurs;
  final ValueChanged<String>? onJour;
  final bool cadre;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final contenu = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          capitalize(monthTitle(DateTime(annee, mois))),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: bureau ? 8 : 10),
        Row(
          children: [
            for (final label in weekdaysShort)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: MnemoColors.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (final semaine in _semaines()) ...[
          _ligne(context, semaine, bureau),
          const SizedBox(height: 4),
        ],
      ],
    );
    if (!cadre) return contenu;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
        borderRadius: BorderRadius.circular(bureau ? 8 : 20),
        border: bureau ? Border.all(color: MnemoColors.border) : null,
      ),
      child: contenu,
    );
  }

  List<List<DateTime>> _semaines() {
    final premier = DateTime(annee, mois, 1);
    final decalage = premier.weekday - 1;
    return [
      for (var semaine = 0; semaine < 6; semaine++)
        [
          for (var jour = 0; jour < 7; jour++)
            DateTime(annee, mois, 1 - decalage + semaine * 7 + jour),
        ],
    ];
  }

  Widget _ligne(BuildContext context, List<DateTime> jours, bool bureau) {
    final cellules = <Widget>[];
    for (var i = 0; i < jours.length; i++) {
      if (i > 0) cellules.add(const SizedBox(width: 3));
      cellules.add(Expanded(child: _cellule(jours[i], bureau)));
    }
    return Row(children: cellules);
  }

  Widget _cellule(DateTime jour, bool bureau) {
    final aujourdHui = dateOnly(DateTime.now());
    final date = dateOnly(jour);
    final iso = dayKey(date);
    final dansMois = jour.month == mois && jour.year == annee;
    final today = isSameDay(date, aujourdHui);
    final passe = date.isBefore(aujourdHui);
    final disponible = dansMois &&
        (debut == null || !date.isBefore(dateOnly(debut!))) &&
        (fin == null || !date.isAfter(dateOnly(fin!)));
    final choisi = dansMois && selection.contains(iso);
    final marqueur = dansMois ? marqueurs[iso] : null;

    final double opacite;
    if (!dansMois) {
      opacite = 0.30;
    } else if (!disponible) {
      opacite = 0.38;
    } else if (passe) {
      opacite = 0.55;
    } else {
      opacite = 1;
    }

    final Widget? icone;
    if (choisi) {
      icone = Icon(
        Icons.check_circle_rounded,
        size: bureau ? 11 : 14,
        color: MnemoColors.primary,
      );
    } else if (marqueur != null) {
      icone = Icon(
        marqueur.icone,
        size: bureau ? 11 : 14,
        color: marqueur.couleur,
      );
    } else {
      icone = null;
    }

    return Opacity(
      opacity: opacite,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: (disponible && onJour != null) ? () => onJour!(iso) : null,
          borderRadius: BorderRadius.circular(bureau ? 6 : 10),
          child: Container(
            height: bureau ? 38 : 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: choisi
                  ? (bureau
                      ? MnemoColors.primary.withValues(alpha: 0.12)
                      : MnemoColors.secondaryContainer)
                  : marqueur?.fond,
              borderRadius: BorderRadius.circular(bureau ? 6 : 10),
              border: today
                  ? Border.all(color: MnemoColors.primary, width: 1.2)
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  dansMois ? '${jour.day}' : '',
                  style: TextStyle(
                    fontSize: bureau ? 12 : 12.5,
                    fontWeight: (choisi || today)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: (passe || !dansMois)
                        ? MnemoColors.textMuted
                        : MnemoColors.text,
                  ),
                ),
                if (icone != null) ...[
                  SizedBox(height: bureau ? 2 : 3),
                  icone,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un calendrier mensuel par mois entre [debut] et [fin] inclus.
List<Widget> moisDeLIntervalle({
  required DateTime debut,
  required DateTime fin,
  Set<String> selection = const <String>{},
  Map<String, MarqueurJour> marqueurs = const <String, MarqueurJour>{},
  ValueChanged<String>? onJour,
  bool cadre = true,
}) {
  final widgets = <Widget>[];
  var courant = DateTime(debut.year, debut.month);
  final dernier = DateTime(fin.year, fin.month);
  while (!courant.isAfter(dernier)) {
    if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 12));
    widgets.add(
      CalendrierMois(
        annee: courant.year,
        mois: courant.month,
        debut: debut,
        fin: fin,
        selection: selection,
        marqueurs: marqueurs,
        onJour: onJour,
        cadre: cadre,
      ),
    );
    courant = DateTime(courant.year, courant.month + 1);
  }
  return widgets;
}

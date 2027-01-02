import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'calendar_screen.dart';
import 'create_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'widgets/barre_titre.dart';
import 'widgets/common.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _go(int index) => setState(() => _index = index);

  @override
  void initState() {
    super.initState();
    RechercheGlobale.controleur.addListener(_surRecherche);
  }

  @override
  void dispose() {
    RechercheGlobale.controleur.removeListener(_surRecherche);
    super.dispose();
  }

  /// Taper dans la recherche globale de la barre de titre ouvre l'écran Cours.
  void _surRecherche() {
    if (!mounted) return;
    if (RechercheGlobale.controleur.text.trim().isNotEmpty && _index != 1) {
      setState(() => _index = 1);
    }
  }

  Widget _pages() => IndexedStack(
    index: _index,
    children: [
      HomeScreen(
        onOpenLibrary: () => _go(1),
        onOpenReview: () => _go(3),
        onOpenCalendar: () => _go(4),
      ),
      const LibraryScreen(),
      const CreateScreen(),
      ReviewScreen(onOpenCreate: () => _go(2)),
      CalendarScreen(onOpenLibrary: () => _go(1)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (estBureau(context)) {
      return Scaffold(
        body: Row(
          children: [
            _BarreLaterale(
              index: _index,
              onSelect: _go,
              onSettings: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            Expanded(
              child: ColoredBox(
                color: MnemoColors.background,
                child: LayoutBuilder(
                  builder: (context, contraintes) => Center(
                    child: SizedBox(
                      width: math.min(contraintes.maxWidth, 1180),
                      height: contraintes.maxHeight,
                      child: _pages(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: _pages(),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: MnemoColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _go,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today_rounded),
              label: 'Aujourd\'hui',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book_rounded),
              label: 'Cours',
            ),
            NavigationDestination(
              icon: Icon(Icons.add_circle_outline_rounded),
              selectedIcon: Icon(Icons.add_circle_rounded),
              label: 'Créer',
            ),
            NavigationDestination(
              icon: Icon(Icons.style_outlined),
              selectedIcon: Icon(Icons.style_rounded),
              label: 'Réviser',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month_rounded),
              label: 'Calendrier',
            ),
          ],
        ),
      ),
    );
  }
}

/// NavigationView Fluent : panneau latéral déployé (~240 px) ou réduit à ses
/// icônes (~48 px), items compacts avec indicateur d'accent, réglages en bas.
class _BarreLaterale extends StatelessWidget {
  const _BarreLaterale({
    required this.index,
    required this.onSelect,
    required this.onSettings,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;

  static const _destinations = <(IconData, String)>[
    (Icons.today_outlined, 'Aujourd\'hui'),
    (Icons.menu_book_outlined, 'Cours'),
    (Icons.add_circle_outline_rounded, 'Créer'),
    (Icons.style_outlined, 'Réviser'),
    (Icons.calendar_month_outlined, 'Calendrier'),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: EtatNavigation.reduite,
      builder: (context, reduite, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        width: reduite ? 48 : 240,
        decoration: BoxDecoration(
          color: MnemoColors.background,
          border: Border(right: BorderSide(color: MnemoColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            for (var i = 0; i < _destinations.length; i++)
              _ElementBarre(
                icone: _destinations[i].$1,
                libelle: _destinations[i].$2,
                actif: index == i,
                reduite: reduite,
                onTap: () => onSelect(i),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Divider(color: MnemoColors.border, height: 1),
            ),
            _ElementBarre(
              icone: Icons.settings_outlined,
              libelle: 'Réglages',
              actif: false,
              reduite: reduite,
              onTap: onSettings,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _ElementBarre extends StatefulWidget {
  const _ElementBarre({
    required this.icone,
    required this.libelle,
    required this.actif,
    required this.reduite,
    required this.onTap,
  });

  final IconData icone;
  final String libelle;
  final bool actif;
  final bool reduite;
  final VoidCallback onTap;

  @override
  State<_ElementBarre> createState() => _ElementBarreState();
}

class _ElementBarreState extends State<_ElementBarre> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    final actif = widget.actif;
    final couleur = actif ? MnemoColors.primary : MnemoColors.textMuted;
    final fondActif = MnemoColors.isDark
        ? const Color(0x14FFFFFF)
        : const Color(0x0D000000);
    final fondSurvol = MnemoColors.isDark
        ? const Color(0x0DFFFFFF)
        : const Color(0x08000000);
    final element = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              height: 36,
              decoration: BoxDecoration(
                color: actif
                    ? fondActif
                    : _survol
                    ? fondSurvol
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  if (actif)
                    Container(
                      width: 3,
                      height: 16,
                      decoration: BoxDecoration(
                        color: MnemoColors.primary,
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(left: widget.reduite ? 0 : 12),
                    child: Row(
                      mainAxisAlignment: widget.reduite
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      children: [
                        Icon(widget.icone, size: 18, color: couleur),
                        if (!widget.reduite) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.libelle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: actif
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: actif
                                    ? MnemoColors.primary
                                    : MnemoColors.text,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.reduite) return element;
    return Tooltip(
      message: widget.libelle,
      waitDuration: const Duration(milliseconds: 500),
      child: element,
    );
  }
}

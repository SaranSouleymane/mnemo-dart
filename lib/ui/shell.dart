import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'calendar_screen.dart';
import 'create_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'widgets/common.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _go(int index) => setState(() => _index = index);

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

class _BarreLaterale extends StatelessWidget {
  const _BarreLaterale({
    required this.index,
    required this.onSelect,
    required this.onSettings,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;

  static const _destinations = <(IconData, IconData, String)>[
    (Icons.today_outlined, Icons.today_rounded, 'Aujourd\'hui'),
    (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Cours'),
    (Icons.add_circle_outline_rounded, Icons.add_circle_rounded, 'Créer'),
    (Icons.style_outlined, Icons.style_rounded, 'Réviser'),
    (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Calendrier'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 244,
      decoration: BoxDecoration(
        color: MnemoColors.surface,
        border: Border(right: BorderSide(color: MnemoColors.border)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
              child: Row(
                children: [
                  const MnemoMark(size: 32),
                  const SizedBox(width: 10),
                  Text(
                    'Memora Prime',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      letterSpacing: -0.6,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                'NAVIGATION',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: MnemoColors.textMuted.withValues(alpha: 0.75),
                ),
              ),
            ),
            for (var i = 0; i < _destinations.length; i++)
              _ElementBarre(
                icone: _destinations[i].$1,
                iconeActive: _destinations[i].$2,
                libelle: _destinations[i].$3,
                actif: index == i,
                onTap: () => onSelect(i),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Divider(color: MnemoColors.border, height: 1),
            ),
            _ElementBarre(
              icone: Icons.settings_outlined,
              iconeActive: Icons.settings_rounded,
              libelle: 'Réglages',
              actif: false,
              onTap: onSettings,
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _ElementBarre extends StatefulWidget {
  const _ElementBarre({
    required this.icone,
    required this.iconeActive,
    required this.libelle,
    required this.actif,
    required this.onTap,
  });

  final IconData icone;
  final IconData iconeActive;
  final String libelle;
  final bool actif;
  final VoidCallback onTap;

  @override
  State<_ElementBarre> createState() => _ElementBarreState();
}

class _ElementBarreState extends State<_ElementBarre> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    final couleur = widget.actif ? MnemoColors.primary : MnemoColors.textMuted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(11),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: widget.actif
                    ? MnemoColors.primarySoft
                    : _survol
                    ? MnemoColors.background
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.actif ? widget.iconeActive : widget.icone,
                    size: 20,
                    color: couleur,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    widget.libelle,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: widget.actif
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: widget.actif
                          ? MnemoColors.primary
                          : MnemoColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../services/export_service.dart';
import '../services/import_service.dart';
import '../services/stockage.dart';
import '../state/app_state.dart';
import 'error_handling.dart';
import 'explorateur_screen.dart';
import 'export_dialogs.dart';
import 'widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _initialized = false;
  late int _goal;
  late int _minutes;
  late int _planDays;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final settings = context.read<AppState>().settings;
    _goal = settings.dailyGoal;
    _minutes = settings.dailyMinutes;
    _planDays = settings.planDays;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final settings = app.settings;
    final health = app.health;

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: colonneBureau(
        context,
        ListView(
        padding: EdgeInsets.fromLTRB(
          estBureau(context) ? 24 : 20,
          4,
          estBureau(context) ? 24 : 20,
          32,
        ),
        children: [
          const SectionHeader(title: 'Serveur'),
          AppCard(
            padding: EdgeInsets.all(estBureau(context) ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: health == null
                            ? MnemoColors.dangerSoft
                            : health.demo
                                ? MnemoColors.sandSoft
                                : MnemoColors.primarySoft,
                        borderRadius: BorderRadius.circular(estBureau(context) ? 6 : 12),
                      ),
                      child: Icon(
                        health == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
                        size: 19,
                        color: health == null
                            ? MnemoColors.danger
                            : health.demo
                                ? MnemoColors.sandIcon
                                : MnemoColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            health == null
                                ? 'Serveur injoignable'
                                : health.demo
                                    ? 'Serveur en mode démonstration'
                                    : 'Serveur connecté',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            app.serverUrl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await app.refreshHealth();
                        if (!context.mounted) return;
                        showToast(
                          context,
                          app.health == null
                              ? (app.lastServerError ?? 'Serveur injoignable.')
                              : '${app.health!.provider} · ${app.health!.model}',
                        );
                      },
                      child: const Text('Vérifier'),
                    ),
                  ],
                ),
                if (health != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    health.demo
                        ? 'Aucune clé IA configurée : les supports sont des exemples fixes.'
                        : 'Fournisseur : ${health.provider} · modèle ${health.model}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.5),
                  ),
                ],
                const Divider(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bolt_outlined, size: 20),
                  title: const Text('Générations restantes'),
                  subtitle: Text(
                    app.quota == null
                        ? 'Compteur indisponible pour le moment.'
                        : '${app.quota!.remaining} sur ${app.quota!.limit} · fenêtre glissante de 24 h. '
                            'Un cours long consomme une génération par partie.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.5),
                  ),
                  trailing: app.quota == null
                      ? null
                      : Text(
                          '${app.quota!.remaining}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: app.quota!.remaining <= 5 ? MnemoColors.danger : MnemoColors.primary,
                          ),
                        ),
                  onTap: app.refreshQuota,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.dns_outlined, size: 20),
                  title: const Text('Adresse du serveur'),
                  subtitle: Text(
                    'La modifier te demandera de saisir à nouveau ton code.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => _editServer(app),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(
            title: 'Apparence',
            subtitle: 'Clair, sombre, ou comme le téléphone',
          ),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    style: estBureau(context)
                        ? SegmentedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          )
                        : null,
                    segments: const [
                      ButtonSegment(value: 'system', label: Text('Système')),
                      ButtonSegment(value: 'light', label: Text('Clair')),
                      ButtonSegment(value: 'dark', label: Text('Sombre')),
                    ],
                    selected: {settings.themeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (values) =>
                        app.updateThemeMode(values.first),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Le mode sombre s\'applique à toute l\'application, y compris au lecteur de PDF.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Rappels'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  value: settings.notificationsEnabled,
                  onChanged: kIsWeb
                      ? null
                      : (value) async {
                          final enabled = await app.setNotificationsEnabled(value);
                          if (!enabled && context.mounted && value) {
                            showToast(
                              context,
                              estBureau(context)
                                  ? 'Impossible d\'activer les notifications. Vérifie qu\'elles sont autorisées pour Memora Prime dans Windows.'
                                  : 'Autorise les notifications dans les réglages Android de Memora Prime.',
                            );
                          }
                        },
                  title: const Text('Notifications'),
                  subtitle: Text(
                    kIsWeb
                        ? 'Disponibles uniquement dans la version Android.'
                        : 'Un rappel quotidien et les rappels d\'examen.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  activeThumbColor: MnemoColors.primary,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.schedule_rounded, size: 20),
                  title: const Text('Heure du rappel'),
                  subtitle: Text(
                    'Tous les jours à ${settings.reminderHour.toString().padLeft(2, '0')}:${settings.reminderMinute.toString().padLeft(2, '0')}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: settings.reminderHour, minute: settings.reminderMinute),
                    );
                    if (picked != null) await app.updateReminderTime(picked);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Objectifs', subtitle: 'Le planning s\'adapte à ces réglages'),
          AppCard(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Column(
              children: [
                _SliderRow(
                  label: 'Cartes par jour',
                  value: '$_goal',
                  slider: Slider(
                    value: _goal.toDouble(),
                    min: 5,
                    max: 200,
                    divisions: 39,
                    label: '$_goal',
                    onChanged: (value) => setState(() => _goal = value.round()),
                    onChangeEnd: (value) => app.updateDailyGoal(value.round()),
                  ),
                ),
                _SliderRow(
                  label: 'Temps disponible',
                  value: '$_minutes min',
                  slider: Slider(
                    value: _minutes.toDouble(),
                    min: 15,
                    max: 240,
                    divisions: 45,
                    label: '$_minutes',
                    onChanged: (value) => setState(() => _minutes = value.round()),
                    onChangeEnd: (value) => app.updateDailyMinutes(value.round()),
                  ),
                ),
                _SliderRow(
                  label: 'Horizon du planning',
                  value: '$_planDays jours',
                  slider: Slider(
                    value: _planDays.toDouble(),
                    min: 7,
                    max: 60,
                    divisions: 53,
                    label: '$_planDays',
                    onChanged: (value) => setState(() => _planDays = value.round()),
                    onChangeEnd: (value) => app.updatePlanDays(value.round()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Sauvegarde'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.ios_share_rounded, size: 20),
                  title: const Text('Exporter mes données'),
                  subtitle: Text(
                    'Cours, supports, progression et examens en un fichier JSON.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  onTap: () => _exportBackup(context, app),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.file_download_outlined, size: 20),
                  title: const Text('Importer une sauvegarde'),
                  subtitle: Text(
                    'Les identifiants sont régénérés pour ne rien écraser.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  onTap: () => _importBackup(context, app),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Compte'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded, size: 20),
                  title: const Text('Verrouiller l\'application'),
                  subtitle: Text(
                    'Ton code sera redemandé à la prochaine ouverture.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  onTap: () async {
                    Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
                    await app.lock();
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Icon(Icons.delete_outline_rounded, size: 20, color: MnemoColors.danger),
                  title: Text('Effacer toutes mes données', style: TextStyle(color: MnemoColors.danger)),
                  subtitle: Text(
                    'Supprime cours, supports, planning et progression de cet appareil.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                  onTap: () => _deleteAll(context, app),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'À propos'),
          AppCard(
            padding: EdgeInsets.all(estBureau(context) ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const MnemoMark(size: 38),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Memora Prime', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text('Version 1.9.0-test', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Tes cours restent sur cet appareil. Le serveur reçoit seulement le texte à '
                  'transformer, et refuse toute donnée de patient ou tout sujet hors apprentissage scientifique.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.55),
                ),
                const SizedBox(height: 10),
                Text(
                  'Le code d\'accès est défini côté serveur (variable ACCESS_CODE). '
                  'Pour le changer, modifie le serveur puis reconnecte-toi.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.55),
                ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }

  Future<void> _editServer(AppState app) async {
    final controller = TextEditingController(text: app.serverUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adresse du serveur'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'https://mon-serveur.onrender.com'),
            ),
            const SizedBox(height: 10),
            Text(
              'Après modification, tu devras saisir ton code d\'accès.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (saved == true) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
      await app.setServerUrl(controller.text);
      await app.lock();
    }
    controller.dispose();
  }

  Future<void> _exportBackup(BuildContext context, AppState app) async {
    if (app.sources.isEmpty && app.sets.isEmpty && app.exams.isEmpty) {
      showToast(context, 'Il n\'y a encore rien à sauvegarder.');
      return;
    }
    var withFiles = false;
    final info = await ExportService.sourceFilesInfo(app.sources);
    if (!context.mounted) return;
    if (info.count > 0) {
      final choix = await demanderSauvegardeAvecFichiers(
        context,
        count: info.count,
        bytes: info.bytes,
      );
      if (choix == null || !context.mounted) return;
      withFiles = choix;
    }
    if (withFiles) {
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const AlertDialog(
            content: Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                SizedBox(width: 16),
                Expanded(child: Text('Préparation des fichiers des cours…')),
              ],
            ),
          ),
        ),
      );
    }
    try {
      await ExportService.shareBackup(
        sources: app.sources,
        sets: app.sets,
        exams: app.exams,
        withFiles: withFiles,
      );
    } catch (_) {
      if (context.mounted) showToast(context, 'Export impossible.');
    } finally {
      if (withFiles && context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  Future<void> _importBackup(BuildContext context, AppState app) async {
    Uint8List? bytes;
    if (explorateurStockageSupported) {
      final choix = await ouvrirExplorateur(
        context,
        extensions: extensionsJson,
        titre: 'Choisir une sauvegarde Memora Prime',
        detail: 'import dans Memora Prime',
      );
      if (choix == null || !context.mounted) return;
      if (!choix.versSelecteur) {
        if (choix.fichiers.isEmpty) return;
        bytes = await lireFichierLocal(choix.fichiers.first.chemin);
        if (bytes == null) {
          if (context.mounted) {
            showToast(context, 'Impossible de lire ce fichier.');
          }
          return;
        }
      }
    }
    if (bytes == null) {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Choisir une sauvegarde Memora Prime',
        type: FileType.custom,
        allowedExtensions: const ['json', 'zip'],
      );
      if (picked == null || !context.mounted) return;
      bytes = await picked.readAsBytes();
    }
    try {
      final parsed = await ImportService.parseBytes(bytes);
      final payload = await ImportService.restoreFiles(parsed);
      await app.importPayload(payload);
      if (!context.mounted) return;
      final files = parsed.files.length;
      showToast(
        context,
        'Sauvegarde importée : ${payload.total} élément${payload.total > 1 ? 's' : ''}'
        '${files == 0 ? '' : ' avec $files fichier${files > 1 ? 's' : ''} de cours'}.',
      );
    } catch (error) {
      if (context.mounted) await handleAppError(context, app, error);
    }
  }

  Future<void> _deleteAll(BuildContext context, AppState app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Effacer toutes les données ?'),
        content: const Text(
          'Cours, supports, progression, examens et réglages de planning seront supprimés '
          'de cet appareil. Cette action est irréversible.\n\n'
          'Pense à exporter une sauvegarde avant de continuer.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: MnemoColors.danger),
            child: const Text('Tout effacer'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await app.deleteAllData();
      if (context.mounted) showToast(context, 'Toutes les données ont été effacées.');
    }
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({required this.label, required this.value, required this.slider});

  final String label;
  final String value;
  final Widget slider;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
            Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
        ),
        slider,
      ],
    );
  }
}

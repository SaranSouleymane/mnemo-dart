import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import 'widgets/common.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _code = TextEditingController();
  late final TextEditingController _server =
      TextEditingController(text: context.read<AppState>().serverUrl);
  bool _obscure = true;
  bool _serverOpen = false;
  bool _testing = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Saisis ton code d\'accès.');
      return;
    }
    setState(() => _error = null);
    final app = context.read<AppState>();
    try {
      await app.unlock(code, _server.text);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.isNetwork
            ? '${error.message}\nVérifie l\'adresse du serveur ci-dessous.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'La connexion a échoué. Réessaie dans un instant.');
    }
  }

  Future<void> _testServer() async {
    setState(() => _testing = true);
    try {
      final health = await context.read<AppState>().testServer(_server.text);
      if (!mounted) return;
      showToast(
        context,
        health.demo
            ? 'Serveur joignable · mode démonstration'
            : 'Serveur joignable · ${health.provider} / ${health.model}',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showToast(context, error.message);
    } catch (_) {
      if (!mounted) return;
      showToast(context, 'Serveur injoignable.');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final width = MediaQuery.sizeOf(context).width;
    final bureau = estBureau(context);
    return Scaffold(
      body: Stack(
        children: [
          if (bureau) ...[
            Positioned(
              top: -90,
              right: -70,
              child: Container(
                width: width < 600 ? 230 : 340,
                height: width < 600 ? 230 : 340,
                decoration: BoxDecoration(color: MnemoColors.sandSoft, shape: BoxShape.circle),
              ),
            ),
            Positioned(
              bottom: -120,
              left: -100,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(color: MnemoColors.primarySoft, shape: BoxShape.circle),
              ),
            ),
          ],
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const MnemoMark(size: 42),
                          const SizedBox(width: 12),
                          Text(
                            'Memora Prime',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontSize: 22,
                                  letterSpacing: -0.7,
                                ),
                          ),
                        ],
                      ),
                      SizedBox(height: bureau ? 26 : 44),
                      Text(
                        'Ton espace\nde révision.',
                        style: bureau
                            ? Theme.of(context).textTheme.displaySmall?.copyWith(
                                  fontSize: 28,
                                  height: 1.08,
                                )
                            : Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  fontSize: width < 380 ? 28 : 32,
                                  height: 1.12,
                                  letterSpacing: -0.4,
                                ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Cours, fiches, flashcards et QCM réunis au même endroit, '
                        'avec un planning qui s\'adapte à ton rythme.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: MnemoColors.textMuted,
                              height: 1.55,
                            ),
                      ),
                      const SizedBox(height: 28),
                      Container(
                        padding: EdgeInsets.all(bureau ? 18 : 20),
                        decoration: BoxDecoration(
                          color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(bureau ? 14 : 16),
                          border: bureau ? Border.all(color: MnemoColors.border) : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Code d\'accès', style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 4),
                            Text(
                              'Le même code que sur ton serveur personnel.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _code,
                              obscureText: _obscure,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                hintText: '••••••••',
                                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                                suffixIcon: IconButton(
                                  tooltip: _obscure ? 'Afficher' : 'Masquer',
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 14),
                              InlineError(message: _error!),
                            ],
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: app.busy ? null : _submit,
                                child: app.busy
                                    ? SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: MnemoColors.onPrimary,
                                        ),
                                      )
                                    : const Text('Entrer dans Memora Prime'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _serverSection(),
                      const SizedBox(height: 26),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.shield_outlined, size: 15, color: MnemoColors.textMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Accès personnel. Le code n\'est pas stocké dans l\'application : '
                              'il est vérifié par ton serveur.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _serverSection() {
    final bureau = estBureau(context);
    return Container(
      decoration: BoxDecoration(
        color: bureau
            ? MnemoColors.surface.withValues(alpha: 0.75)
            : MnemoColors.surfaceContainer,
        borderRadius: BorderRadius.circular(bureau ? 18 : 16),
        border: bureau ? Border.all(color: MnemoColors.border) : null,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _serverOpen,
          onExpansionChanged: (value) => setState(() => _serverOpen = value),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Row(
            children: [
              Icon(Icons.dns_outlined, size: 18, color: MnemoColors.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Serveur',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Flexible(
                child: Text(
                  AppConfig.normalizeServerUrl(_server.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
          children: [
            TextField(
              controller: _server,
              keyboardType: TextInputType.url,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Adresse du serveur',
                hintText: 'https://mon-serveur.onrender.com',
                prefixIcon: Icon(Icons.link_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Émulateur : 10.0.2.2:8000 · Téléphone : IP du PC ou URL Render.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ),
                TextButton(
                  onPressed: _testing ? null : _testServer,
                  child: _testing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Tester'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

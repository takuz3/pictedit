import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../about/about_config.dart';

/// "About this app" screen: app identity, version, contact links and OSS
/// licenses.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  PackageInfo? _info;

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) setState(() => _info = info);
  }

  // --- Links ----------------------------------------------------------------

  Future<void> _openUri(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) _snack('リンクを開けませんでした');
  }

  void _contact() => _openUri(
    Uri(
      scheme: 'mailto',
      path: AboutConfig.contactEmail,
      query: 'subject=${Uri.encodeComponent(AboutConfig.contactSubject)}',
    ),
  );

  void _privacy() => _openUri(Uri.parse(AboutConfig.privacyPolicyUrl));

  void _licenses() => showLicensePage(
    context: context,
    applicationName: AboutConfig.appName,
    applicationVersion: _versionLabel,
    applicationIcon: _appIcon(size: 64),
  );

  // --- Feedback -------------------------------------------------------------

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // --- Build ----------------------------------------------------------------

  String get _versionLabel => _info == null
      ? '—'
      : '${_info!.version} (${_info!.buildNumber})';

  Widget _appIcon({required double size}) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: Image.asset(
      AboutConfig.iconAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('このアプリについて')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            // --- Identity ---
            Center(child: _appIcon(size: 96)),
            const SizedBox(height: 12),
            Center(
              child: Text(
                AboutConfig.appName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                'バージョン $_versionLabel',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // --- Info / links ---
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('制作者'),
              subtitle: const Text(AboutConfig.authorName),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: const Text('お問い合わせ'),
              subtitle: const Text(AboutConfig.contactEmail),
              onTap: _contact,
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('プライバシーポリシー'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: _privacy,
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('オープンソースライセンス'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _licenses,
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../about/about_config.dart';
import '../about/support_controller.dart';

/// "About this app" screen: app identity, version, contact links, OSS licenses
/// and a "support the developer" tip section backed by consumable IAPs.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final SupportController _support = SupportController();
  PackageInfo? _info;

  @override
  void initState() {
    super.initState();
    _support
      ..onThanks = _showThanks
      ..onError = _snack
      ..addListener(_onSupportChanged)
      ..init();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) setState(() => _info = info);
  }

  void _onSupportChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _support
      ..removeListener(_onSupportChanged)
      ..dispose();
    super.dispose();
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

  void _showThanks() {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ありがとうございます 💛'),
        content: const Text(
          'あたたかいご支援に感謝します。開発の励みになります！',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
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
              // TODO(about): real name comes from AboutConfig.authorName.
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

            const Divider(height: 32),

            // --- Support / tip ---
            _SupportSection(controller: _support, onBuy: _support.buy),
          ],
        ),
      ),
    );
  }
}

/// "Support the developer 💛" section. Hidden entirely when the store is
/// unavailable; shows a spinner while loading, then a price-labelled button per
/// product.
class _SupportSection extends StatelessWidget {
  const _SupportSection({required this.controller, required this.onBuy});

  final SupportController controller;
  final Future<void> Function(ProductDetails) onBuy;

  @override
  Widget build(BuildContext context) {
    // On devices/stores where IAP isn't available, omit the section.
    if (controller.availability == SupportAvailability.unavailable) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '開発者を応援する 💛',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'いただいたサポートは今後の開発に活用させていただきます。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (controller.availability == SupportAvailability.loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (controller.products.isEmpty)
            Text(
              'ただいまサポート項目を利用できません。',
              style: theme.textTheme.bodySmall,
            )
          else
            for (final product in controller.products)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.tonal(
                  // Block taps while a purchase is in flight.
                  onPressed: controller.purchasePending
                      ? null
                      : () => onBuy(product),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text(product.title)),
                      // Store-localized price (e.g. ¥100 / $0.99).
                      Text(product.price),
                    ],
                  ),
                ),
              ),
          if (controller.purchasePending)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('購入処理中…'),
            ),
        ],
      ),
    );
  }
}

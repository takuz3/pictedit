/// Static, easy-to-swap configuration shown on the About screen.
class AboutConfig {
  AboutConfig._();

  /// Display name shown on the About screen and license page.
  static const String appName = 'PictEdit';

  /// Author name shown on the About screen.
  static const String authorName = 'takuz3';

  /// Public support address (same as the store listing contact).
  static const String contactEmail = 'takuz3.dev@gmail.com';

  /// Subject line pre-filled in the mailto: draft.
  static const String contactSubject = 'PictEdit お問い合わせ';

  /// Published privacy policy (also used for the store listing).
  static const String privacyPolicyUrl =
      'https://tech.team-gs.com/pictedit-privacy-policy/';

  /// App icon asset (also the launcher icon source). Declared in pubspec assets.
  static const String iconAsset = 'assets/icon/app_icon.png';
}

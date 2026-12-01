/// The documents a user agrees to when creating an account.
///
/// Their text ships inside the app (see the `assets` list in `pubspec.yaml`),
/// so both open offline and always match the build the user is running.
/// `docs/` stays the single source: there is no second copy to keep in sync.
enum LegalDocument {
  terms('Terms of Service', 'docs/TERMS_OF_SERVICE.md'),
  privacy('Privacy Policy', 'docs/PRIVACY_POLICY.md');

  const LegalDocument(this.title, this.assetPath);

  final String title;
  final String assetPath;
}

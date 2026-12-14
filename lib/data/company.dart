/// Seller details printed on invoices and exports.
class Company {
  Company._();
  static const name = 'Aflah Tech Trading and Contracting and Services';
  static const email = 'info@aflah.qa';
  static const phone = '(974) 4447 8864';
  static const mobile = '(974) 5586 0572';
  static const addressLine = 'Doha, State of Qatar';

  /// The store that goes with the copy of the panel in use: the GitHub
  /// Pages copy links to the GitHub Pages store, the Firebase test address
  /// to the store's test address, and everything else to aflah.net.
  static String get storefrontUrl => storefrontFor(Uri.base.host);

  static String storefrontFor(String host) {
    if (host.endsWith('github.io')) {
      return 'https://udaytejach.github.io/aflah/';
    }
    if (host.endsWith('.web.app') || host.endsWith('.firebaseapp.com')) {
      return 'https://aflahecom.web.app/';
    }
    return 'https://aflah.net/';
  }
}

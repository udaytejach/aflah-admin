import 'package:aflah_admin/data/company.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the exact claim admin: true opens the admin panel', () {
    expect(FirebaseAuthBackend.isAdminClaims({'admin': true}), isTrue);
    for (final claims in <Map<String, dynamic>?>[
      null,
      {},
      {'admin': false},
      {'admin': 'true'},
      {'admin': 1},
      {'role': 'admin'},
    ]) {
      expect(
        FirebaseAuthBackend.isAdminClaims(claims),
        isFalse,
        reason: '$claims',
      );
    }
  });

  test('the store link follows where the panel is hosted', () {
    expect(
      Company.storefrontFor('udaytejach.github.io'),
      'https://udaytejach.github.io/aflah/',
    );
    expect(
      Company.storefrontFor('aflah-admin.web.app'),
      'https://aflahecom.web.app/',
    );
    expect(Company.storefrontFor('admin.aflah.net'), 'https://aflah.net/');
  });
}

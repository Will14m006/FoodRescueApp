// Persistence test: apa yang benar-benar disimpan di perangkat.
//
// Setelah sesi 6, data pesanan tinggal di server dan bukti foto dihapus.
// Yang masih lokal hanya sesi -> `SessionStore` (token di vault, profil di
// SharedPreferences).
//
// P12: token **tidak boleh** ada di SharedPreferences plaintext, dan sesi lama
// yang masih menyimpannya harus dimigrasikan sekali baca.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:food_rescue_app/core/session/secret_vault.dart';
import 'package:food_rescue_app/core/session/session_store.dart';
import 'package:food_rescue_app/models/user_role.dart';
import 'package:food_rescue_app/repositories/auth_repository.dart';

import 'support/fakes.dart';

const _user = AuthUser(
  id: 7,
  name: 'William',
  email: 'william@foodrescue.id',
  role: UserRole.buyer,
  token: 'token-abc',
);

Future<SessionStore> _store([SecretVault? vault]) async =>
    SessionStore(prefs: SharedPreferencesAsync(), vault: vault ?? InMemorySecretVault());

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('SessionStore', () {
    test('sesi bertahan setelah store dibuka ulang', () async {
      final vault = InMemorySecretVault();
      await (await _store(vault)).write(StoredSession.fromUser(_user));

      final restored = await (await _store(vault)).read();

      expect(restored?.token, 'token-abc');
      expect(restored?.name, 'William');
      expect(restored?.role, UserRole.buyer);
    });

    test('telepon & alamat ikut tersimpan', () async {
      final vault = InMemorySecretVault();
      await (await _store(vault)).write(
        StoredSession.fromUser(
          const AuthUser(
            id: 8,
            name: 'Ani',
            email: 'ani@foodrescue.id',
            role: UserRole.buyer,
            token: 'token-ani',
            phone: '081234567890',
            address: 'Jl. Melati 12, Depok',
          ),
        ),
      );

      final restored = (await (await _store(vault)).read())!.toUser();
      expect(restored.phone, '081234567890');
      expect(restored.address, 'Jl. Melati 12, Depok');
    });

    test('token tidak pernah ditulis ke SharedPreferences', () async {
      final vault = InMemorySecretVault();
      await (await _store(vault)).write(StoredSession.fromUser(_user));

      final raw = await SharedPreferencesAsync().getString(
        'food_rescue_session',
      );

      expect(raw, isNotNull);
      expect(raw, contains('william@foodrescue.id'));
      expect(raw, isNot(contains('token-abc')));
      expect(await vault.read('food_rescue_token'), 'token-abc');
    });

    test('sesi lama dengan token di JSON dimigrasikan ke vault', () async {      await SharedPreferencesAsync().setString(
        'food_rescue_session',
        '{"token":"token-lama","id":7,"name":"William",'
            '"email":"william@foodrescue.id","role":"buyer"}',
      );

      final vault = InMemorySecretVault();
      final restored = await (await _store(vault)).read();

      expect(restored?.token, 'token-lama');
      expect(await vault.read('food_rescue_token'), 'token-lama');

      // JSON lama ditulis ulang tanpa token.
      final raw = await SharedPreferencesAsync().getString(
        'food_rescue_session',
      );
      expect(raw, isNot(contains('token-lama')));
      expect(raw, contains('william@foodrescue.id'));
    });

    test('logout menghapus sesi di prefs dan vault', () async {
      final vault = InMemorySecretVault();
      final store = await _store(vault);
      await store.write(StoredSession.fromUser(_user));
      await store.clear();

      expect(await store.read(), isNull);
      expect(await vault.read('food_rescue_token'), isNull);
      expect(
        await SharedPreferencesAsync().getString('food_rescue_session'),
        isNull,
      );
    });

    test('sesi tanpa token ditolak', () async {
      await SharedPreferencesAsync()
          .setString('food_rescue_session', '{"id":1,"name":"X"}');

      expect(await (await _store()).read(), isNull);
    });

    test('vault berisi token tapi JSON hilang = belum login', () async {
      final vault = InMemorySecretVault({'food_rescue_token': 'token-yatim'});

      expect(await (await _store(vault)).read(), isNull);
    });

    test('vault gagal ditulis: token lama tetap di JSON, tidak logout',
        () async {
      await SharedPreferencesAsync().setString(
        'food_rescue_session',
        '{"token":"token-lama","id":7,"name":"William",'
            '"email":"william@foodrescue.id","role":"buyer"}',
      );

      final vault = _BrokenSecretVault();
      final restored = await (await _store(vault)).read();

      expect(restored?.token, 'token-lama');
      // Migrasi dibatalkan: JSON masih memuat token untuk percobaan berikutnya.
      final raw = await SharedPreferencesAsync().getString(
        'food_rescue_session',
      );
      expect(raw, contains('token-lama'));
    });
  });
}

/// Vault yang selalu gagal menulis — meniru Keystore rusak.
class _BrokenSecretVault implements SecretVault {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

// Persistence test: apa yang benar-benar disimpan di perangkat.
//
// Setelah sesi 6, data pesanan tinggal di server dan bukti foto dihapus.
// Yang masih lokal hanya sesi (token + profil ringkas) -> `SessionStore`.
//
// Test ini menjaga sesi tetap bertahan setelah aplikasi "dibuka ulang".

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:food_rescue_app/core/session/session_store.dart';
import 'package:food_rescue_app/models/user_role.dart';
import 'package:food_rescue_app/repositories/auth_repository.dart';

const _user = AuthUser(
  id: 7,
  name: 'William',
  email: 'william@foodrescue.id',
  role: UserRole.buyer,
  token: 'token-abc',
);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('SessionStore', () {
    test('sesi bertahan setelah store dibuka ulang', () async {
      await SessionStore().write(StoredSession.fromUser(_user));

      final restored = await SessionStore().read();

      expect(restored?.token, 'token-abc');
      expect(restored?.name, 'William');
      expect(restored?.role, UserRole.buyer);
    });

    test('telepon & alamat ikut tersimpan', () async {
      await SessionStore().write(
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

      final restored = (await SessionStore().read())!.toUser();
      expect(restored.phone, '081234567890');
      expect(restored.address, 'Jl. Melati 12, Depok');
    });

    test('logout menghapus sesi', () async {
      final store = SessionStore();
      await store.write(StoredSession.fromUser(_user));
      await store.clear();

      expect(await store.read(), isNull);
    });

    test('sesi tanpa token ditolak', () async {
      await SharedPreferencesAsync()
          .setString('food_rescue_session', '{"id":1,"name":"X"}');

      expect(await SessionStore().read(), isNull);
    });
  });
}

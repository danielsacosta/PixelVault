import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/connections_repository.dart';
import 'package:pixelvault/data/identity.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/engine_provider.dart';
import 'package:pixelvault/engine/fake_engine.dart';
import 'package:pixelvault/features/connect/application/connect_controller.dart';
import 'package:pixelvault/features/connect/application/request_controller.dart';
import 'package:pixelvault/features/connect/domain/name_rules.dart';

import '../helpers/harness.dart';

Uint8List _key(int b) => Uint8List(32)..fillRange(0, 32, b);

ProviderContainer _container({String name = '', List<VaultItem> vault = const [], MemoryStorage? storage, FakeEngine? engine}) {
  final e = engine ?? FakeEngine();
  final c = ProviderContainer(
    overrides: [
      engineProvider.overrideWithValue(e),
      identityProvider.overrideWithValue(identityOf(e)),
      storageProvider.overrideWithValue(storage ?? MemoryStorage()),
      vaultSeedProvider.overrideWithValue(vault),
      settingsProvider.overrideWith(() => SettingsNotifier(Settings(onboardingDone: true, name: name))),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

VaultItem _received({String id = 'r1', RequestState request = RequestState.pending, Uint8List? key}) => VaultItem(
  id: id,
  format: MediaFormat.image,
  lock: LockType.open,
  mine: false,
  createdAt: DateTime(2026),
  fingerprint: 1,
  senderName: 'Dani',
  senderKey: key ?? _key(9),
  request: request,
);

void main() {
  group('name rules', () {
    test('trims, needs something, max 40 bytes, no control characters', () {
      expect(nameError('  '), 'Escribe tu nombre.');
      expect(nameError(' Ana '), isNull);
      expect(nameError('a' * 40), isNull);
      expect(nameError('ñ' * 21), 'Ese nombre es muy largo.'); // 42 bytes
      expect(nameError('A\u0007na'), 'Usa solo letras, números y espacios.');
    });
  });

  group('ConnectController', () {
    test('no name, no code; saving a bad name explains why, a good one gives a QR', () async {
      final c = _container();
      final sub = c.listen(connectControllerProvider, (_, _) {});
      addTearDown(sub.close);
      final ctl = c.read(connectControllerProvider.notifier);
      expect(ctl.code, isNull);
      expect(ctl.qr, isNull);

      expect(await ctl.saveName(''), isFalse);
      expect(c.read(connectControllerProvider).nameError, 'Escribe tu nombre.');

      expect(await ctl.saveName(' Ana '), isTrue);
      expect(c.read(settingsProvider).name, 'Ana');
      expect(c.read(connectControllerProvider).nameError, isNull);
      expect(ctl.code, startsWith('pixelvault:c1:'));
      expect(ctl.qr!.size, 21);
    });

    test('scanning: not ours, added, already, and your own code', () async {
      final e = FakeEngine();
      final storage = MemoryStorage();
      final c = _container(name: 'Ana', engine: e, storage: storage);
      final sub = c.listen(connectControllerProvider, (_, _) {});
      addTearDown(sub.close);
      final ctl = c.read(connectControllerProvider.notifier);
      ConnectState s() => c.read(connectControllerProvider);

      await ctl.scanned('https://example.com');
      expect(s().notice, 'Ese código no es de PixelVault.');
      expect(s().ok, isFalse);

      final bea = e.connectionCode(_key(3), 'Bea');
      await ctl.scanned(bea);
      expect(s().notice, 'Listo: ya puedes mandarle secretos a Bea. Que escanee tu código también.');
      expect(s().ok, isTrue);
      final saved = c.read(connectionsProvider).single;
      expect(saved.name, 'Bea');
      expect(saved.inPerson, isTrue);

      await ctl.scanned(bea);
      expect(s().notice, 'Ya estás conectado con Bea.');

      await ctl.scanned(ctl.code!);
      expect(s().notice, 'Ese es tu propio código.');
      expect(c.read(connectionsProvider), hasLength(1));

      expect(ctl.safetyWith(saved), e.safetyCode(c.read(identityProvider).public, saved.public));

      await ctl.remove(saved.id);
      expect(c.read(connectionsProvider), isEmpty);
      await c.read(connectionsProvider.notifier).flush();
      expect(await storage.readConnections(), isEmpty);
    });
  });

  group('RequestController', () {
    test('an item without a sender card is missing', () {
      final plain = VaultItem(id: 'x', format: MediaFormat.image, lock: LockType.open, mine: false, createdAt: DateTime(2026), fingerprint: 1);
      final c = _container(vault: [plain]);
      expect(c.read(requestControllerProvider('x')).status, RequestStatus.missing);
      expect(c.read(requestControllerProvider('nope')).status, RequestStatus.missing);
    });

    test('shows the name and safety code; already answered requests say so', () {
      final c = _container(
        vault: [
          _received(),
          _received(id: 'a', request: RequestState.accepted),
          _received(id: 'd', request: RequestState.declined),
        ],
      );
      final s = c.read(requestControllerProvider('r1'));
      expect(s.status, RequestStatus.open);
      expect(s.name, 'Dani');
      expect(s.safety, matches(RegExp(r'^\d{4} \d{4} \d{4}$')));
      expect(c.read(requestControllerProvider('a')).status, RequestStatus.accepted);
      expect(c.read(requestControllerProvider('d')).status, RequestStatus.declined);
    });

    test('accepting without a name of your own asks for one first', () async {
      final c = _container(vault: [_received()]);
      final sub = c.listen(requestControllerProvider('r1'), (_, _) {});
      addTearDown(sub.close);
      final ctl = c.read(requestControllerProvider('r1').notifier);

      await ctl.accept(myName: '');
      expect(c.read(requestControllerProvider('r1')).nameError, 'Escribe tu nombre.');
      expect(c.read(connectionsProvider), isEmpty);

      await ctl.accept(myName: 'Ana');
      expect(c.read(settingsProvider).name, 'Ana');
      expect(c.read(requestControllerProvider('r1')).status, RequestStatus.accepted);
      final saved = c.read(connectionsProvider).single;
      expect(saved.name, 'Dani');
      expect(saved.inPerson, isFalse);
      expect(c.read(vaultProvider.notifier).byId('r1')!.request, RequestState.accepted);
      expect(c.read(vaultProvider.notifier).pendingRequests, isEmpty);
    });

    test('accepting with a name keeps it; declining marks the item', () async {
      final c = _container(
        name: 'Ana',
        vault: [
          _received(),
          _received(id: 'r2', key: _key(7)),
        ],
      );
      final s1 = c.listen(requestControllerProvider('r1'), (_, _) {});
      final s2 = c.listen(requestControllerProvider('r2'), (_, _) {});
      addTearDown(s1.close);
      addTearDown(s2.close);

      await c.read(requestControllerProvider('r1').notifier).accept();
      expect(c.read(settingsProvider).name, 'Ana');
      expect(c.read(connectionsProvider), hasLength(1));

      await c.read(requestControllerProvider('r2').notifier).decline();
      expect(c.read(requestControllerProvider('r2')).status, RequestStatus.declined);
      expect(c.read(vaultProvider.notifier).byId('r2')!.request, RequestState.declined);
      expect(c.read(connectionsProvider), hasLength(1));
    });
  });
}

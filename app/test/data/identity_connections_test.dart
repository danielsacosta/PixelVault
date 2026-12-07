import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/data/code_scanner.dart';
import 'package:pixelvault/data/connections_repository.dart';
import 'package:pixelvault/data/identity.dart';
import 'package:pixelvault/data/key_store.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/engine/fake_engine.dart';

import '../helpers/harness.dart';

Uint8List _key(int b) => Uint8List(32)..fillRange(0, 32, b);

void main() {
  test('the identity is made once and read back after that', () async {
    final e = FakeEngine();
    final keys = MemoryKeyStore();
    final first = await loadIdentity(engine: e, keys: keys);
    expect(await keys.read(KeyName.identity), first.secret);
    expect(await keys.read(KeyName.vault), isNull); // separate slots
    final again = await loadIdentity(engine: e, keys: keys);
    expect(sameKey(again.secret, first.secret), isTrue);
    expect(sameKey(again.public, first.public), isTrue);
  });

  test('sameKey compares bytes', () {
    expect(sameKey(_key(1), Uint8List.fromList(List.filled(32, 1))), isTrue);
    expect(sameKey(_key(1), _key(2)), isFalse);
    expect(sameKey(_key(1), Uint8List(3)), isFalse);
    expect(sameKey(null, _key(1)), isFalse);
  });

  test('the identity must be provided by buildApp', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(() => c.read(identityProvider), throwsA(anything));
  });

  test('connections: JSON round trip keeps everything', () {
    final c = Connection(id: 'c1', name: 'Bea', public: _key(4), since: DateTime.fromMillisecondsSinceEpoch(1000), inPerson: true);
    final back = Connection.fromJson(c.toJson());
    expect(back.id, 'c1');
    expect(back.name, 'Bea');
    expect(sameKey(back.public, c.public), isTrue);
    expect(back.since, c.since);
    expect(back.inPerson, isTrue);
    expect(Connection.fromJson({...c.toJson()}..remove('inPerson')).inPerson, isFalse);
  });

  test('connections: add, already, self, lookups, remove and persist in order', () async {
    final e = FakeEngine();
    final me = identityOf(e);
    final storage = MemoryStorage();
    final c = ProviderContainer(overrides: [identityProvider.overrideWithValue(me), storageProvider.overrideWithValue(storage)]);
    addTearDown(c.dispose);
    final n = c.read(connectionsProvider.notifier);

    expect(await n.add(name: 'Bea', public: _key(4), inPerson: true), AddResult.added);
    expect(await n.add(name: 'Carlos', public: _key(5), inPerson: false), AddResult.added);
    expect(await n.add(name: 'Bea otra vez', public: _key(4), inPerson: false), AddResult.already);
    expect(await n.add(name: 'Yo', public: me.public, inPerson: true), AddResult.self);

    expect(c.read(connectionsProvider).map((x) => x.name), ['Carlos', 'Bea']);
    final bea = n.byKey(_key(4))!;
    expect(n.byId(bea.id)!.name, 'Bea');
    expect(n.byKey(_key(9)), isNull);

    await n.remove(bea.id);
    await n.flush();
    final saved = await storage.readConnections();
    expect(saved.map((x) => x.name), ['Carlos']);
  });

  test('settings: the name is trimmed and saved', () async {
    final storage = MemoryStorage();
    final c = ProviderContainer(overrides: [storageProvider.overrideWithValue(storage)]);
    addTearDown(c.dispose);
    expect(c.read(settingsProvider).hasName, isFalse);
    await c.read(settingsProvider.notifier).setName('  Ana ');
    expect(c.read(settingsProvider).name, 'Ana');
    expect((await storage.readSettings()).name, 'Ana');
    expect(const Settings(name: 'x').copyWith(onboardingDone: true).name, 'x');
  });

  testWidgets('MemoryCodeScanner reads queued codes, one per tap', (t) async {
    final scanner = MemoryCodeScanner(['a']);
    scanner.willScan('b');
    final read = <String>[];
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: scanner.view(onCode: read.add),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byKey(MemoryCodeScanner.tapKey));
    }
    expect(read, ['a', 'b']);
  });

  test('the default scanner is the scripted one', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(codeScannerProvider), isA<MemoryCodeScanner>());
  });
}

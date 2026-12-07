import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/connections_repository.dart';
import 'package:pixelvault/data/encrypted_storage.dart';
import 'package:pixelvault/data/key_store.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

VaultItem item(String id) => VaultItem(id: id, format: MediaFormat.image, lock: LockType.open, mine: true, createdAt: DateTime(2026, 12, 7));

void main() {
  late Directory root;
  final engine = FakeEngine();

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pv_vault_');
    addTearDown(() => root.delete(recursive: true));
  });

  test('first open creates the key once; data survives reopening', () async {
    final keys = MemoryKeyStore();
    final a = await EncryptedStorage.open(root: root, engine: engine, keys: keys);
    final key = await keys.read(KeyName.vault);
    expect(key, hasLength(32));
    await a.writeFile('v1', Uint8List.fromList([5, 6, 7]));
    await a.writeIndex([item('v1')]);
    await a.writeSettings(const Settings(onboardingDone: true));

    final b = await EncryptedStorage.open(root: root, engine: engine, keys: keys);
    expect(await keys.read(KeyName.vault), key);
    expect((await b.readIndex()).single.id, 'v1');
    expect(await b.readFile('v1'), [5, 6, 7]);
    expect((await b.readSettings()).onboardingDone, isTrue);
  });

  test('connections persist encrypted', () async {
    final a = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    expect(await a.readConnections(), isEmpty);
    final ana = Connection(id: 'c1', name: 'Ana', public: Uint8List.fromList(List.filled(32, 7)), since: DateTime(2026), inPerson: true);
    await a.writeConnections([ana]);
    final back = (await a.readConnections()).single;
    expect(back.name, 'Ana');
    expect(back.public, ana.public);
    expect(back.inPerson, isTrue);
  });

  test('nothing is stored in the clear', () async {
    final s = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    await s.writeFile('v1', Uint8List.fromList([5, 6, 7]));
    final raw = await File('${root.path}/vault/v1.pv').readAsBytes();
    expect(raw, isNot([5, 6, 7]));
    expect(Directory('${root.path}/vault').listSync().map((f) => f.path).where((p) => p.endsWith('.tmp')), isEmpty);
  });

  test('empty vault reads as empty', () async {
    final s = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    expect(await s.readIndex(), isEmpty);
    expect(await s.readFile('nope'), isNull);
    expect((await s.readSettings()).onboardingDone, isFalse);
  });

  test('items whose file is gone are dropped; delete removes files', () async {
    final s = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    await s.writeFile('v1', Uint8List.fromList([1]));
    await s.writeIndex([item('v1'), item('v2')]);
    expect((await s.readIndex()).map((i) => i.id), ['v1']);
    await s.deleteFile('v1');
    await s.deleteFile('v1');
    expect(await s.readIndex(), isEmpty);
  });

  test('files sealed with another key are wiped, not crashed on', () async {
    final s = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    await s.writeFile('v1', Uint8List.fromList([1]));
    await s.writeIndex([item('v1')]);
    final other = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    expect(await other.readIndex(), isEmpty);
    expect(Directory('${root.path}/vault').listSync(), isEmpty);
  });

  test('a damaged file reads as missing', () async {
    final s = await EncryptedStorage.open(root: root, engine: engine, keys: MemoryKeyStore());
    await File('${root.path}/vault/v9.pv').writeAsBytes([1, 2, 3]);
    expect(await s.readFile('v9'), isNull);
  });

  test('secure key store round-trips through the platform keystore', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const store = SecureKeyStore();
    expect(await store.read(KeyName.vault), isNull);
    await store.write(KeyName.vault, Uint8List.fromList([1, 2, 3]));
    await store.write(KeyName.identity, Uint8List.fromList([4]));
    expect(await store.read(KeyName.vault), [1, 2, 3]);
    expect(await store.read(KeyName.identity), [4]);
  });
}

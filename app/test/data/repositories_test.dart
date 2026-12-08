import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';

Uint8List bytes(List<int> b) => Uint8List.fromList(b);

void main() {
  late MemoryStorage storage;
  late ProviderContainer c;

  setUp(() {
    storage = MemoryStorage();
    c = ProviderContainer(overrides: [storageProvider.overrideWithValue(storage)]);
    addTearDown(c.dispose);
  });

  test('vault adds newest first, stores files and the index', () async {
    final v = c.read(vaultProvider.notifier);
    final a = await v.add(format: MediaFormat.image, lock: LockType.open, mine: true, file: bytes([1, 2]));
    final b = await v.add(format: MediaFormat.image, lock: LockType.password, mine: false, file: bytes([3]));
    expect(c.read(vaultProvider).map((i) => i.id), [b.id, a.id]);
    expect(a.id, isNot(b.id));
    expect(await v.fileOf(a.id), [1, 2]);
    expect((await storage.readIndex()).map((i) => i.id), [b.id, a.id]);
    expect(v.byId('nope'), isNull);
    expect(v.byFile(bytes([3]))?.id, b.id);
    expect(v.byFile(bytes([9])), isNull);
  });

  test('marking opened and removing are persisted', () async {
    final v = c.read(vaultProvider.notifier);
    final a = await v.add(format: MediaFormat.image, lock: LockType.open, mine: true, file: bytes([1]));
    await v.markOpened(a.id);
    await v.markOpened(a.id); // already opened: no extra write
    await v.markOpened('nope');
    expect(v.byId(a.id)!.opened, isTrue);
    expect((await storage.readIndex()).single.opened, isTrue);
    await v.remove(a.id);
    await v.flush();
    expect(c.read(vaultProvider), isEmpty);
    expect(await storage.readIndex(), isEmpty);
    expect(await v.fileOf(a.id), isNull);
  });

  test('the vault starts from the seed loaded at start-up', () {
    final item = VaultItem(id: 'x', format: MediaFormat.image, lock: LockType.open, mine: false, createdAt: DateTime(2026));
    final seeded = ProviderContainer(
      overrides: [
        vaultSeedProvider.overrideWithValue([item]),
      ],
    );
    addTearDown(seeded.dispose);
    expect(seeded.read(vaultProvider).single.id, 'x');
  });

  test('items survive JSON', () {
    final item = VaultItem(
      id: 'v1',
      format: MediaFormat.image,
      lock: LockType.password,
      mine: true,
      createdAt: DateTime.fromMillisecondsSinceEpoch(1234),
      fingerprint: 42,
      opened: true,
    );
    final back = VaultItem.fromJson(item.toJson());
    expect(
      (back.id, back.format, back.lock, back.mine, back.createdAt, back.fingerprint, back.opened),
      ('v1', MediaFormat.image, LockType.password, true, DateTime.fromMillisecondsSinceEpoch(1234), 42, true),
    );
    final minimal = VaultItem.fromJson({'id': 'a', 'format': 'image', 'lock': 'open', 'mine': false, 'created': 0});
    expect((minimal.fingerprint, minimal.opened), (0, false));
  });

  test('Tiempo progress is persisted and survives JSON; file names follow the format', () async {
    final v = c.read(vaultProvider.notifier);
    final a = await v.add(format: MediaFormat.audio, lock: LockType.timeLock, mine: false, file: bytes([1]));
    expect((a.timeDone, a.timeX, a.fileName), (0, null, 'pixelvault-${a.id}.wav'));
    await v.setTimeProgress(a.id, 12, bytes([4, 5]));
    await v.flush();
    final saved = (await storage.readIndex()).single;
    expect(saved.timeDone, 12);
    expect(saved.timeX, [4, 5]);
    final back = VaultItem.fromJson(saved.toJson());
    expect((back.format, back.timeDone), (MediaFormat.audio, 12));
    expect(back.timeX, [4, 5]);
    expect(back.copyWith(opened: true).timeDone, 12);
  });

  test('fingerprint tells files apart', () {
    expect(fingerprintOf(bytes([1, 2, 3])), fingerprintOf(bytes([1, 2, 3])));
    expect(fingerprintOf(bytes([1, 2, 3])), isNot(fingerprintOf(bytes([3, 2, 1]))));
    expect(fingerprintOf(bytes([])), isNot(fingerprintOf(bytes([0]))));
  });

  test('settings complete onboarding and persist it', () async {
    expect(c.read(settingsProvider).onboardingDone, isFalse);
    await c.read(settingsProvider.notifier).completeOnboarding();
    expect(c.read(settingsProvider).onboardingDone, isTrue);
    expect((await storage.readSettings()).onboardingDone, isTrue);
    expect(Settings.fromJson(const {}).onboardingDone, isFalse);
  });
}

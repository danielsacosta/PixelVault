import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/engine_gateway.dart';

/// A secret in the vault: one you hid or one you received.
class VaultItem {
  const VaultItem({required this.id, required this.format, required this.lock, required this.from, required this.image, this.opened = false});

  final String id;
  final MediaFormat format;
  final LockType lock;
  final String from;
  final PvImage image;
  final bool opened;

  VaultItem copyWith({bool? opened}) => VaultItem(id: id, format: format, lock: lock, from: from, image: image, opened: opened ?? this.opened);
}

/// In-memory vault. Persistence is milestone M2 (spec/08-roadmap.md); the API stays the same.
class VaultNotifier extends Notifier<List<VaultItem>> {
  int _seq = 0;

  @override
  List<VaultItem> build() => const [];

  VaultItem add({required MediaFormat format, required LockType lock, required String from, required PvImage image}) {
    final item = VaultItem(id: 'v${++_seq}', format: format, lock: lock, from: from, image: image);
    state = [item, ...state];
    return item;
  }

  VaultItem? byId(String id) => state.where((i) => i.id == id).firstOrNull;

  void markOpened(String id) => state = [for (final i in state) i.id == id ? i.copyWith(opened: true) : i];
}

final vaultProvider = NotifierProvider<VaultNotifier, List<VaultItem>>(VaultNotifier.new);

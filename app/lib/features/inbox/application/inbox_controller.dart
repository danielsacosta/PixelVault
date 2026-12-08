import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/carriers.dart';
import '../../../data/media_port.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';

enum InboxStatus { idle, working, received, failed, cancelled }

class InboxState {
  const InboxState(this.status, {this.itemId, this.error});

  final InboxStatus status;
  final String? itemId;
  final String? error;
}

/// "Revelar" from a file (photo, audio or video): one you pick, or one
/// another app sends you.
/// Checks it really holds a secret before it enters the vault.
class InboxController extends Notifier<InboxState> {
  @override
  InboxState build() => const InboxState(InboxStatus.idle);

  /// Lets the user pick a photo, an audio or a video and receives it.
  Future<void> pick() async {
    state = const InboxState(InboxStatus.working);
    final file = await ref.read(mediaPortProvider).pick();
    if (file == null) {
      state = const InboxState(InboxStatus.cancelled);
      return;
    }
    await receive(file);
  }

  /// Validates [file] and stores it as a received secret (once per file).
  Future<void> receive(Uint8List file) async {
    state = const InboxState(InboxStatus.working);
    final vault = ref.read(vaultProvider.notifier);
    final known = vault.byFile(file);
    if (known != null) {
      state = InboxState(InboxStatus.received, itemId: known.id);
      return;
    }
    final engine = ref.read(engineProvider);
    try {
      final format = engine.mediaKind(file) ?? (throw const EngineFailure(EngineFailureKind.unreadable));
      final info = await engine.inspectFile(format, file);
      final item = await vault.add(format: format, lock: info.lock, mine: false, file: file);
      state = InboxState(InboxStatus.received, itemId: item.id);
    } on EngineFailure catch (e) {
      state = InboxState(
        InboxStatus.failed,
        error: switch (e.kind) {
          EngineFailureKind.unreadable => 'No podemos abrir ese archivo. Prueba con una foto, un audio o un video.',
          EngineFailureKind.tooLong => 'Ese archivo es demasiado largo para guardar un secreto.',
          EngineFailureKind.corrupted => 'El secreto está demasiado dañado para abrirlo.',
          EngineFailureKind.unsupported => 'Este secreto es de una versión más nueva. Actualiza la app.',
          _ => 'Este archivo no guarda ningún secreto.',
        },
      );
    }
  }

  /// Back to idle once the screen acted on the result.
  void reset() => state = const InboxState(InboxStatus.idle);
}

final inboxProvider = NotifierProvider<InboxController, InboxState>(InboxController.new);

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/connections_repository.dart';
import '../../../data/identity.dart';
import '../../../data/settings_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';
import '../domain/name_rules.dart';

class ConnectState {
  const ConnectState({this.notice, this.ok = false, this.nameError});

  /// What happened with the last scan.
  final String? notice;
  final bool ok;
  final String? nameError;
}

/// "Conectar": your name and QR, scanning someone else's, your connections.
class ConnectController extends Notifier<ConnectState> {
  @override
  ConnectState build() => const ConnectState();

  EngineGateway get _engine => ref.read(engineProvider);

  /// Saves your display name. Your code exists only once you have one.
  Future<bool> saveName(String raw) async {
    final error = nameError(raw);
    if (error != null) {
      state = ConnectState(nameError: error);
      return false;
    }
    await ref.read(settingsProvider.notifier).setName(raw);
    if (ref.mounted) state = const ConnectState();
    return true;
  }

  /// The text your QR carries, or null without a name.
  String? get code {
    final name = ref.read(settingsProvider).name;
    return name.isEmpty ? null : _engine.connectionCode(ref.read(identityProvider).public, name);
  }

  QrMatrix? get qr {
    final c = code;
    return c == null ? null : _engine.qrMatrix(c);
  }

  /// Handles a scanned QR.
  Future<void> scanned(String raw) async {
    final ConnectionCard card;
    try {
      card = _engine.parseConnectionCode(raw);
    } on EngineFailure {
      state = const ConnectState(notice: 'Ese código no es de PixelVault.');
      return;
    }
    final result = await ref.read(connectionsProvider.notifier).add(name: card.name, public: card.public, inPerson: true);
    if (!ref.mounted) return;
    state = switch (result) {
      AddResult.added => ConnectState(notice: 'Listo: ya puedes mandarle secretos a ${card.name}. Que escanee tu código también.', ok: true),
      AddResult.already => ConnectState(notice: 'Ya estás conectado con ${card.name}.'),
      AddResult.self => const ConnectState(notice: 'Ese es tu propio código.'),
    };
  }

  /// The 12 digits to compare with [c] in person.
  String safetyWith(Connection c) => _engine.safetyCode(ref.read(identityProvider).public, c.public);

  Future<void> remove(String id) => ref.read(connectionsProvider.notifier).remove(id);
}

final connectControllerProvider = NotifierProvider.autoDispose<ConnectController, ConnectState>(ConnectController.new);

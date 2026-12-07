import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/connections_repository.dart';
import '../../../data/identity.dart';
import '../../../data/settings_repository.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_provider.dart';
import '../domain/name_rules.dart';

enum RequestStatus { open, accepted, declined, missing }

class RequestViewState {
  const RequestViewState({required this.status, this.name = '', this.safety = '', this.verified = false, this.nameError});

  final RequestStatus status;

  /// The sender's name, as their card says.
  final String name;

  /// 12 digits to compare with them, if you want to be sure.
  final String safety;
  final bool verified;
  final String? nameError;

  RequestViewState copyWith({RequestStatus? status, String? nameError}) =>
      RequestViewState(status: status ?? this.status, name: name, safety: safety, verified: verified, nameError: nameError);
}

/// "Solicitud": someone sent you a secret with their card; you decide
/// whether to save them as a connection.
class RequestController extends Notifier<RequestViewState> {
  RequestController(this.itemId);

  final String itemId;

  @override
  RequestViewState build() {
    final item = ref.read(vaultProvider.notifier).byId(itemId);
    final key = item?.senderKey;
    if (item == null || key == null) return const RequestViewState(status: RequestStatus.missing);
    return RequestViewState(
      status: switch (item.request) {
        RequestState.accepted => RequestStatus.accepted,
        RequestState.declined => RequestStatus.declined,
        _ => RequestStatus.open,
      },
      name: item.senderName ?? '',
      safety: ref.read(engineProvider).safetyCode(ref.read(identityProvider).public, key),
      verified: item.verified,
    );
  }

  /// Saves the sender. Without a name of your own yet, [myName] sets it first
  /// (your secrets to them carry it).
  Future<void> accept({String? myName}) async {
    final item = ref.read(vaultProvider.notifier).byId(itemId);
    final key = item?.senderKey;
    if (item == null || key == null) return;
    final settings = ref.read(settingsProvider.notifier);
    final vault = ref.read(vaultProvider.notifier);
    final connections = ref.read(connectionsProvider.notifier);
    if (!ref.read(settingsProvider).hasName) {
      final error = nameError(myName ?? '');
      if (error != null) {
        state = state.copyWith(nameError: error);
        return;
      }
      await settings.setName(myName!);
    }
    await connections.add(name: item.senderName ?? '', public: key, inPerson: false);
    await vault.setRequest(itemId, RequestState.accepted);
    if (ref.mounted) state = state.copyWith(status: RequestStatus.accepted);
  }

  Future<void> decline() async {
    final vault = ref.read(vaultProvider.notifier);
    await vault.setRequest(itemId, RequestState.declined);
    if (ref.mounted) state = state.copyWith(status: RequestStatus.declined);
  }
}

final requestControllerProvider = NotifierProvider.autoDispose.family<RequestController, RequestViewState, String>(RequestController.new);

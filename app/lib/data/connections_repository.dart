import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'identity.dart';
import 'storage.dart';

/// Someone you can send "Solo para" secrets to: their name and public key.
class Connection {
  const Connection({required this.id, required this.name, required this.public, required this.since, this.inPerson = false});

  final String id;
  final String name;
  final Uint8List public;
  final DateTime since;

  /// True if you scanned their code face to face; false if they invited you
  /// with a secret.
  final bool inPerson;

  Map<String, Object> toJson() => {'id': id, 'name': name, 'key': base64Encode(public), 'since': since.millisecondsSinceEpoch, 'inPerson': inPerson};

  static Connection fromJson(Map<String, dynamic> j) => Connection(
    id: j['id'] as String,
    name: j['name'] as String,
    public: base64Decode(j['key'] as String),
    since: DateTime.fromMillisecondsSinceEpoch(j['since'] as int),
    inPerson: j['inPerson'] as bool? ?? false,
  );
}

/// What happened when you tried to add someone.
enum AddResult { added, already, self }

/// Loaded at start-up. Overridden in `buildApp`.
final connectionsSeedProvider = Provider<List<Connection>>((ref) => const []);

/// Your connections, newest first, persisted in order like the vault.
class ConnectionsNotifier extends Notifier<List<Connection>> {
  int _seq = 0;
  Future<void> _writes = Future.value();

  @override
  List<Connection> build() => ref.read(connectionsSeedProvider);

  Connection? byKey(Uint8List public) => state.where((c) => sameKey(c.public, public)).firstOrNull;
  Connection? byId(String id) => state.where((c) => c.id == id).firstOrNull;

  Future<void> _save() {
    final items = state;
    final storage = ref.read(storageProvider);
    return _writes = _writes.then((_) => storage.writeConnections(items));
  }

  /// Adds [name] with [public] unless it is you or already saved.
  Future<AddResult> add({required String name, required Uint8List public, required bool inPerson}) async {
    if (sameKey(public, ref.read(identityProvider).public)) return AddResult.self;
    if (byKey(public) != null) return AddResult.already;
    final c = Connection(id: 'c${DateTime.now().microsecondsSinceEpoch}${++_seq}', name: name, public: public, since: DateTime.now(), inPerson: inPerson);
    state = [c, ...state];
    await _save();
    return AddResult.added;
  }

  Future<void> remove(String id) {
    state = [
      for (final c in state)
        if (c.id != id) c,
    ];
    return _save();
  }

  Future<void> flush() => _writes;
}

final connectionsProvider = NotifierProvider<ConnectionsNotifier, List<Connection>>(ConnectionsNotifier.new);

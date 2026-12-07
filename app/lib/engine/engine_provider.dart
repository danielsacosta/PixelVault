import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'engine_gateway.dart';

/// Overridden at start-up: `RustEngine` in the app, `FakeEngine` in widget tests.
final engineProvider = Provider<EngineGateway>((ref) => throw UnimplementedError('engineProvider must be overridden'));

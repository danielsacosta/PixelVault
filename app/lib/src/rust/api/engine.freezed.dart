// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'engine.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CarrierLayout {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CarrierLayout);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CarrierLayout()';
}


}

/// @nodoc
class $CarrierLayoutCopyWith<$Res>  {
$CarrierLayoutCopyWith(CarrierLayout _, $Res Function(CarrierLayout) __);
}


/// Adds pattern-matching-related methods to [CarrierLayout].
extension CarrierLayoutPatterns on CarrierLayout {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CarrierLayout_Blocks value)?  blocks,TResult Function( CarrierLayout_Cells value)?  cells,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CarrierLayout_Blocks() when blocks != null:
return blocks(_that);case CarrierLayout_Cells() when cells != null:
return cells(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CarrierLayout_Blocks value)  blocks,required TResult Function( CarrierLayout_Cells value)  cells,}){
final _that = this;
switch (_that) {
case CarrierLayout_Blocks():
return blocks(_that);case CarrierLayout_Cells():
return cells(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CarrierLayout_Blocks value)?  blocks,TResult? Function( CarrierLayout_Cells value)?  cells,}){
final _that = this;
switch (_that) {
case CarrierLayout_Blocks() when blocks != null:
return blocks(_that);case CarrierLayout_Cells() when cells != null:
return cells(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( int columns,  int rows,  Uint32List frames)?  blocks,TResult Function( int blockMs,  Uint32List bands,  int pilotEvery,  int chunkBlocks,  Uint32List cells)?  cells,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CarrierLayout_Blocks() when blocks != null:
return blocks(_that.columns,_that.rows,_that.frames);case CarrierLayout_Cells() when cells != null:
return cells(_that.blockMs,_that.bands,_that.pilotEvery,_that.chunkBlocks,_that.cells);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( int columns,  int rows,  Uint32List frames)  blocks,required TResult Function( int blockMs,  Uint32List bands,  int pilotEvery,  int chunkBlocks,  Uint32List cells)  cells,}) {final _that = this;
switch (_that) {
case CarrierLayout_Blocks():
return blocks(_that.columns,_that.rows,_that.frames);case CarrierLayout_Cells():
return cells(_that.blockMs,_that.bands,_that.pilotEvery,_that.chunkBlocks,_that.cells);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( int columns,  int rows,  Uint32List frames)?  blocks,TResult? Function( int blockMs,  Uint32List bands,  int pilotEvery,  int chunkBlocks,  Uint32List cells)?  cells,}) {final _that = this;
switch (_that) {
case CarrierLayout_Blocks() when blocks != null:
return blocks(_that.columns,_that.rows,_that.frames);case CarrierLayout_Cells() when cells != null:
return cells(_that.blockMs,_that.bands,_that.pilotEvery,_that.chunkBlocks,_that.cells);case _:
  return null;

}
}

}

/// @nodoc


class CarrierLayout_Blocks extends CarrierLayout {
  const CarrierLayout_Blocks({required this.columns, required this.rows, required this.frames}): super._();
  

 final  int columns;
 final  int rows;
 final  Uint32List frames;

/// Create a copy of CarrierLayout
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CarrierLayout_BlocksCopyWith<CarrierLayout_Blocks> get copyWith => _$CarrierLayout_BlocksCopyWithImpl<CarrierLayout_Blocks>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CarrierLayout_Blocks&&(identical(other.columns, columns) || other.columns == columns)&&(identical(other.rows, rows) || other.rows == rows)&&const DeepCollectionEquality().equals(other.frames, frames));
}


@override
int get hashCode {
    return Object.hash(runtimeType,columns,rows,const DeepCollectionEquality().hash(frames));
}

@override
String toString() {
    return 'CarrierLayout.blocks(columns: $columns, rows: $rows, frames: $frames)';
}


}

/// @nodoc
abstract mixin class $CarrierLayout_BlocksCopyWith<$Res> implements $CarrierLayoutCopyWith<$Res> {
  factory $CarrierLayout_BlocksCopyWith(CarrierLayout_Blocks value, $Res Function(CarrierLayout_Blocks) _then) = _$CarrierLayout_BlocksCopyWithImpl;
@useResult
$Res call({
 int columns, int rows, Uint32List frames
});




}
/// @nodoc
class _$CarrierLayout_BlocksCopyWithImpl<$Res>
    implements $CarrierLayout_BlocksCopyWith<$Res> {
  _$CarrierLayout_BlocksCopyWithImpl(this._self, this._then);

  final CarrierLayout_Blocks _self;
  final $Res Function(CarrierLayout_Blocks) _then;

/// Create a copy of CarrierLayout
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? columns = null,Object? rows = null,Object? frames = null,}) {
  return _then(CarrierLayout_Blocks(
columns: null == columns ? _self.columns : columns // ignore: cast_nullable_to_non_nullable
as int,rows: null == rows ? _self.rows : rows // ignore: cast_nullable_to_non_nullable
as int,frames: null == frames ? _self.frames : frames // ignore: cast_nullable_to_non_nullable
as Uint32List,
  ));
}


}

/// @nodoc


class CarrierLayout_Cells extends CarrierLayout {
  const CarrierLayout_Cells({required this.blockMs, required this.bands, required this.pilotEvery, required this.chunkBlocks, required this.cells}): super._();
  

 final  int blockMs;
 final  Uint32List bands;
 final  int pilotEvery;
 final  int chunkBlocks;
 final  Uint32List cells;

/// Create a copy of CarrierLayout
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CarrierLayout_CellsCopyWith<CarrierLayout_Cells> get copyWith => _$CarrierLayout_CellsCopyWithImpl<CarrierLayout_Cells>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CarrierLayout_Cells&&(identical(other.blockMs, blockMs) || other.blockMs == blockMs)&&const DeepCollectionEquality().equals(other.bands, bands)&&(identical(other.pilotEvery, pilotEvery) || other.pilotEvery == pilotEvery)&&(identical(other.chunkBlocks, chunkBlocks) || other.chunkBlocks == chunkBlocks)&&const DeepCollectionEquality().equals(other.cells, cells));
}


@override
int get hashCode {
    return Object.hash(runtimeType,blockMs,const DeepCollectionEquality().hash(bands),pilotEvery,chunkBlocks,const DeepCollectionEquality().hash(cells));
}

@override
String toString() {
    return 'CarrierLayout.cells(blockMs: $blockMs, bands: $bands, pilotEvery: $pilotEvery, chunkBlocks: $chunkBlocks, cells: $cells)';
}


}

/// @nodoc
abstract mixin class $CarrierLayout_CellsCopyWith<$Res> implements $CarrierLayoutCopyWith<$Res> {
  factory $CarrierLayout_CellsCopyWith(CarrierLayout_Cells value, $Res Function(CarrierLayout_Cells) _then) = _$CarrierLayout_CellsCopyWithImpl;
@useResult
$Res call({
 int blockMs, Uint32List bands, int pilotEvery, int chunkBlocks, Uint32List cells
});




}
/// @nodoc
class _$CarrierLayout_CellsCopyWithImpl<$Res>
    implements $CarrierLayout_CellsCopyWith<$Res> {
  _$CarrierLayout_CellsCopyWithImpl(this._self, this._then);

  final CarrierLayout_Cells _self;
  final $Res Function(CarrierLayout_Cells) _then;

/// Create a copy of CarrierLayout
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? blockMs = null,Object? bands = null,Object? pilotEvery = null,Object? chunkBlocks = null,Object? cells = null,}) {
  return _then(CarrierLayout_Cells(
blockMs: null == blockMs ? _self.blockMs : blockMs // ignore: cast_nullable_to_non_nullable
as int,bands: null == bands ? _self.bands : bands // ignore: cast_nullable_to_non_nullable
as Uint32List,pilotEvery: null == pilotEvery ? _self.pilotEvery : pilotEvery // ignore: cast_nullable_to_non_nullable
as int,chunkBlocks: null == chunkBlocks ? _self.chunkBlocks : chunkBlocks // ignore: cast_nullable_to_non_nullable
as int,cells: null == cells ? _self.cells : cells // ignore: cast_nullable_to_non_nullable
as Uint32List,
  ));
}


}

/// @nodoc
mixin _$EngineError {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EngineError()';
}


}

/// @nodoc
class $EngineErrorCopyWith<$Res>  {
$EngineErrorCopyWith(EngineError _, $Res Function(EngineError) __);
}


/// Adds pattern-matching-related methods to [EngineError].
extension EngineErrorPatterns on EngineError {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( EngineError_CapacityExceeded value)?  capacityExceeded,TResult Function( EngineError_NotFound value)?  notFound,TResult Function( EngineError_Corrupted value)?  corrupted,TResult Function( EngineError_WrongKey value)?  wrongKey,TResult Function( EngineError_NotForYou value)?  notForYou,TResult Function( EngineError_UnsupportedVersion value)?  unsupportedVersion,TResult Function( EngineError_Unsupported value)?  unsupported,TResult Function( EngineError_InvalidInput value)?  invalidInput,TResult Function( EngineError_UnreadableMedia value)?  unreadableMedia,TResult Function( EngineError_TooLong value)?  tooLong,required TResult orElse(),}){
final _that = this;
switch (_that) {
case EngineError_CapacityExceeded() when capacityExceeded != null:
return capacityExceeded(_that);case EngineError_NotFound() when notFound != null:
return notFound(_that);case EngineError_Corrupted() when corrupted != null:
return corrupted(_that);case EngineError_WrongKey() when wrongKey != null:
return wrongKey(_that);case EngineError_NotForYou() when notForYou != null:
return notForYou(_that);case EngineError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that);case EngineError_Unsupported() when unsupported != null:
return unsupported(_that);case EngineError_InvalidInput() when invalidInput != null:
return invalidInput(_that);case EngineError_UnreadableMedia() when unreadableMedia != null:
return unreadableMedia(_that);case EngineError_TooLong() when tooLong != null:
return tooLong(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( EngineError_CapacityExceeded value)  capacityExceeded,required TResult Function( EngineError_NotFound value)  notFound,required TResult Function( EngineError_Corrupted value)  corrupted,required TResult Function( EngineError_WrongKey value)  wrongKey,required TResult Function( EngineError_NotForYou value)  notForYou,required TResult Function( EngineError_UnsupportedVersion value)  unsupportedVersion,required TResult Function( EngineError_Unsupported value)  unsupported,required TResult Function( EngineError_InvalidInput value)  invalidInput,required TResult Function( EngineError_UnreadableMedia value)  unreadableMedia,required TResult Function( EngineError_TooLong value)  tooLong,}){
final _that = this;
switch (_that) {
case EngineError_CapacityExceeded():
return capacityExceeded(_that);case EngineError_NotFound():
return notFound(_that);case EngineError_Corrupted():
return corrupted(_that);case EngineError_WrongKey():
return wrongKey(_that);case EngineError_NotForYou():
return notForYou(_that);case EngineError_UnsupportedVersion():
return unsupportedVersion(_that);case EngineError_Unsupported():
return unsupported(_that);case EngineError_InvalidInput():
return invalidInput(_that);case EngineError_UnreadableMedia():
return unreadableMedia(_that);case EngineError_TooLong():
return tooLong(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( EngineError_CapacityExceeded value)?  capacityExceeded,TResult? Function( EngineError_NotFound value)?  notFound,TResult? Function( EngineError_Corrupted value)?  corrupted,TResult? Function( EngineError_WrongKey value)?  wrongKey,TResult? Function( EngineError_NotForYou value)?  notForYou,TResult? Function( EngineError_UnsupportedVersion value)?  unsupportedVersion,TResult? Function( EngineError_Unsupported value)?  unsupported,TResult? Function( EngineError_InvalidInput value)?  invalidInput,TResult? Function( EngineError_UnreadableMedia value)?  unreadableMedia,TResult? Function( EngineError_TooLong value)?  tooLong,}){
final _that = this;
switch (_that) {
case EngineError_CapacityExceeded() when capacityExceeded != null:
return capacityExceeded(_that);case EngineError_NotFound() when notFound != null:
return notFound(_that);case EngineError_Corrupted() when corrupted != null:
return corrupted(_that);case EngineError_WrongKey() when wrongKey != null:
return wrongKey(_that);case EngineError_NotForYou() when notForYou != null:
return notForYou(_that);case EngineError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that);case EngineError_Unsupported() when unsupported != null:
return unsupported(_that);case EngineError_InvalidInput() when invalidInput != null:
return invalidInput(_that);case EngineError_UnreadableMedia() when unreadableMedia != null:
return unreadableMedia(_that);case EngineError_TooLong() when tooLong != null:
return tooLong(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( int needed,  int available)?  capacityExceeded,TResult Function()?  notFound,TResult Function()?  corrupted,TResult Function()?  wrongKey,TResult Function()?  notForYou,TResult Function( int version)?  unsupportedVersion,TResult Function( String feature)?  unsupported,TResult Function( String reason)?  invalidInput,TResult Function()?  unreadableMedia,TResult Function( int maxSeconds)?  tooLong,required TResult orElse(),}) {final _that = this;
switch (_that) {
case EngineError_CapacityExceeded() when capacityExceeded != null:
return capacityExceeded(_that.needed,_that.available);case EngineError_NotFound() when notFound != null:
return notFound();case EngineError_Corrupted() when corrupted != null:
return corrupted();case EngineError_WrongKey() when wrongKey != null:
return wrongKey();case EngineError_NotForYou() when notForYou != null:
return notForYou();case EngineError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that.version);case EngineError_Unsupported() when unsupported != null:
return unsupported(_that.feature);case EngineError_InvalidInput() when invalidInput != null:
return invalidInput(_that.reason);case EngineError_UnreadableMedia() when unreadableMedia != null:
return unreadableMedia();case EngineError_TooLong() when tooLong != null:
return tooLong(_that.maxSeconds);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( int needed,  int available)  capacityExceeded,required TResult Function()  notFound,required TResult Function()  corrupted,required TResult Function()  wrongKey,required TResult Function()  notForYou,required TResult Function( int version)  unsupportedVersion,required TResult Function( String feature)  unsupported,required TResult Function( String reason)  invalidInput,required TResult Function()  unreadableMedia,required TResult Function( int maxSeconds)  tooLong,}) {final _that = this;
switch (_that) {
case EngineError_CapacityExceeded():
return capacityExceeded(_that.needed,_that.available);case EngineError_NotFound():
return notFound();case EngineError_Corrupted():
return corrupted();case EngineError_WrongKey():
return wrongKey();case EngineError_NotForYou():
return notForYou();case EngineError_UnsupportedVersion():
return unsupportedVersion(_that.version);case EngineError_Unsupported():
return unsupported(_that.feature);case EngineError_InvalidInput():
return invalidInput(_that.reason);case EngineError_UnreadableMedia():
return unreadableMedia();case EngineError_TooLong():
return tooLong(_that.maxSeconds);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( int needed,  int available)?  capacityExceeded,TResult? Function()?  notFound,TResult? Function()?  corrupted,TResult? Function()?  wrongKey,TResult? Function()?  notForYou,TResult? Function( int version)?  unsupportedVersion,TResult? Function( String feature)?  unsupported,TResult? Function( String reason)?  invalidInput,TResult? Function()?  unreadableMedia,TResult? Function( int maxSeconds)?  tooLong,}) {final _that = this;
switch (_that) {
case EngineError_CapacityExceeded() when capacityExceeded != null:
return capacityExceeded(_that.needed,_that.available);case EngineError_NotFound() when notFound != null:
return notFound();case EngineError_Corrupted() when corrupted != null:
return corrupted();case EngineError_WrongKey() when wrongKey != null:
return wrongKey();case EngineError_NotForYou() when notForYou != null:
return notForYou();case EngineError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that.version);case EngineError_Unsupported() when unsupported != null:
return unsupported(_that.feature);case EngineError_InvalidInput() when invalidInput != null:
return invalidInput(_that.reason);case EngineError_UnreadableMedia() when unreadableMedia != null:
return unreadableMedia();case EngineError_TooLong() when tooLong != null:
return tooLong(_that.maxSeconds);case _:
  return null;

}
}

}

/// @nodoc


class EngineError_CapacityExceeded extends EngineError {
  const EngineError_CapacityExceeded({required this.needed, required this.available}): super._();
  

 final  int needed;
 final  int available;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EngineError_CapacityExceededCopyWith<EngineError_CapacityExceeded> get copyWith => _$EngineError_CapacityExceededCopyWithImpl<EngineError_CapacityExceeded>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_CapacityExceeded&&(identical(other.needed, needed) || other.needed == needed)&&(identical(other.available, available) || other.available == available));
}


@override
int get hashCode {
    return Object.hash(runtimeType,needed,available);
}

@override
String toString() {
    return 'EngineError.capacityExceeded(needed: $needed, available: $available)';
}


}

/// @nodoc
abstract mixin class $EngineError_CapacityExceededCopyWith<$Res> implements $EngineErrorCopyWith<$Res> {
  factory $EngineError_CapacityExceededCopyWith(EngineError_CapacityExceeded value, $Res Function(EngineError_CapacityExceeded) _then) = _$EngineError_CapacityExceededCopyWithImpl;
@useResult
$Res call({
 int needed, int available
});




}
/// @nodoc
class _$EngineError_CapacityExceededCopyWithImpl<$Res>
    implements $EngineError_CapacityExceededCopyWith<$Res> {
  _$EngineError_CapacityExceededCopyWithImpl(this._self, this._then);

  final EngineError_CapacityExceeded _self;
  final $Res Function(EngineError_CapacityExceeded) _then;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? needed = null,Object? available = null,}) {
  return _then(EngineError_CapacityExceeded(
needed: null == needed ? _self.needed : needed // ignore: cast_nullable_to_non_nullable
as int,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class EngineError_NotFound extends EngineError {
  const EngineError_NotFound(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_NotFound);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EngineError.notFound()';
}


}




/// @nodoc


class EngineError_Corrupted extends EngineError {
  const EngineError_Corrupted(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_Corrupted);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EngineError.corrupted()';
}


}




/// @nodoc


class EngineError_WrongKey extends EngineError {
  const EngineError_WrongKey(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_WrongKey);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EngineError.wrongKey()';
}


}




/// @nodoc


class EngineError_NotForYou extends EngineError {
  const EngineError_NotForYou(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_NotForYou);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EngineError.notForYou()';
}


}




/// @nodoc


class EngineError_UnsupportedVersion extends EngineError {
  const EngineError_UnsupportedVersion({required this.version}): super._();
  

 final  int version;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EngineError_UnsupportedVersionCopyWith<EngineError_UnsupportedVersion> get copyWith => _$EngineError_UnsupportedVersionCopyWithImpl<EngineError_UnsupportedVersion>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_UnsupportedVersion&&(identical(other.version, version) || other.version == version));
}


@override
int get hashCode {
    return Object.hash(runtimeType,version);
}

@override
String toString() {
    return 'EngineError.unsupportedVersion(version: $version)';
}


}

/// @nodoc
abstract mixin class $EngineError_UnsupportedVersionCopyWith<$Res> implements $EngineErrorCopyWith<$Res> {
  factory $EngineError_UnsupportedVersionCopyWith(EngineError_UnsupportedVersion value, $Res Function(EngineError_UnsupportedVersion) _then) = _$EngineError_UnsupportedVersionCopyWithImpl;
@useResult
$Res call({
 int version
});




}
/// @nodoc
class _$EngineError_UnsupportedVersionCopyWithImpl<$Res>
    implements $EngineError_UnsupportedVersionCopyWith<$Res> {
  _$EngineError_UnsupportedVersionCopyWithImpl(this._self, this._then);

  final EngineError_UnsupportedVersion _self;
  final $Res Function(EngineError_UnsupportedVersion) _then;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? version = null,}) {
  return _then(EngineError_UnsupportedVersion(
version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class EngineError_Unsupported extends EngineError {
  const EngineError_Unsupported({required this.feature}): super._();
  

 final  String feature;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EngineError_UnsupportedCopyWith<EngineError_Unsupported> get copyWith => _$EngineError_UnsupportedCopyWithImpl<EngineError_Unsupported>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_Unsupported&&(identical(other.feature, feature) || other.feature == feature));
}


@override
int get hashCode {
    return Object.hash(runtimeType,feature);
}

@override
String toString() {
    return 'EngineError.unsupported(feature: $feature)';
}


}

/// @nodoc
abstract mixin class $EngineError_UnsupportedCopyWith<$Res> implements $EngineErrorCopyWith<$Res> {
  factory $EngineError_UnsupportedCopyWith(EngineError_Unsupported value, $Res Function(EngineError_Unsupported) _then) = _$EngineError_UnsupportedCopyWithImpl;
@useResult
$Res call({
 String feature
});




}
/// @nodoc
class _$EngineError_UnsupportedCopyWithImpl<$Res>
    implements $EngineError_UnsupportedCopyWith<$Res> {
  _$EngineError_UnsupportedCopyWithImpl(this._self, this._then);

  final EngineError_Unsupported _self;
  final $Res Function(EngineError_Unsupported) _then;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? feature = null,}) {
  return _then(EngineError_Unsupported(
feature: null == feature ? _self.feature : feature // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class EngineError_InvalidInput extends EngineError {
  const EngineError_InvalidInput({required this.reason}): super._();
  

 final  String reason;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EngineError_InvalidInputCopyWith<EngineError_InvalidInput> get copyWith => _$EngineError_InvalidInputCopyWithImpl<EngineError_InvalidInput>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_InvalidInput&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,reason);
}

@override
String toString() {
    return 'EngineError.invalidInput(reason: $reason)';
}


}

/// @nodoc
abstract mixin class $EngineError_InvalidInputCopyWith<$Res> implements $EngineErrorCopyWith<$Res> {
  factory $EngineError_InvalidInputCopyWith(EngineError_InvalidInput value, $Res Function(EngineError_InvalidInput) _then) = _$EngineError_InvalidInputCopyWithImpl;
@useResult
$Res call({
 String reason
});




}
/// @nodoc
class _$EngineError_InvalidInputCopyWithImpl<$Res>
    implements $EngineError_InvalidInputCopyWith<$Res> {
  _$EngineError_InvalidInputCopyWithImpl(this._self, this._then);

  final EngineError_InvalidInput _self;
  final $Res Function(EngineError_InvalidInput) _then;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,}) {
  return _then(EngineError_InvalidInput(
reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class EngineError_UnreadableMedia extends EngineError {
  const EngineError_UnreadableMedia(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_UnreadableMedia);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EngineError.unreadableMedia()';
}


}




/// @nodoc


class EngineError_TooLong extends EngineError {
  const EngineError_TooLong({required this.maxSeconds}): super._();
  

 final  int maxSeconds;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EngineError_TooLongCopyWith<EngineError_TooLong> get copyWith => _$EngineError_TooLongCopyWithImpl<EngineError_TooLong>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EngineError_TooLong&&(identical(other.maxSeconds, maxSeconds) || other.maxSeconds == maxSeconds));
}


@override
int get hashCode {
    return Object.hash(runtimeType,maxSeconds);
}

@override
String toString() {
    return 'EngineError.tooLong(maxSeconds: $maxSeconds)';
}


}

/// @nodoc
abstract mixin class $EngineError_TooLongCopyWith<$Res> implements $EngineErrorCopyWith<$Res> {
  factory $EngineError_TooLongCopyWith(EngineError_TooLong value, $Res Function(EngineError_TooLong) _then) = _$EngineError_TooLongCopyWithImpl;
@useResult
$Res call({
 int maxSeconds
});




}
/// @nodoc
class _$EngineError_TooLongCopyWithImpl<$Res>
    implements $EngineError_TooLongCopyWith<$Res> {
  _$EngineError_TooLongCopyWithImpl(this._self, this._then);

  final EngineError_TooLong _self;
  final $Res Function(EngineError_TooLong) _then;

/// Create a copy of EngineError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? maxSeconds = null,}) {
  return _then(EngineError_TooLong(
maxSeconds: null == maxSeconds ? _self.maxSeconds : maxSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$SealLock {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SealLock);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SealLock()';
}


}

/// @nodoc
class $SealLockCopyWith<$Res>  {
$SealLockCopyWith(SealLock _, $Res Function(SealLock) __);
}


/// Adds pattern-matching-related methods to [SealLock].
extension SealLockPatterns on SealLock {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SealLock_Open value)?  open,TResult Function( SealLock_Password value)?  password,TResult Function( SealLock_Recipient value)?  recipient,TResult Function( SealLock_Time value)?  time,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SealLock_Open() when open != null:
return open(_that);case SealLock_Password() when password != null:
return password(_that);case SealLock_Recipient() when recipient != null:
return recipient(_that);case SealLock_Time() when time != null:
return time(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SealLock_Open value)  open,required TResult Function( SealLock_Password value)  password,required TResult Function( SealLock_Recipient value)  recipient,required TResult Function( SealLock_Time value)  time,}){
final _that = this;
switch (_that) {
case SealLock_Open():
return open(_that);case SealLock_Password():
return password(_that);case SealLock_Recipient():
return recipient(_that);case SealLock_Time():
return time(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SealLock_Open value)?  open,TResult? Function( SealLock_Password value)?  password,TResult? Function( SealLock_Recipient value)?  recipient,TResult? Function( SealLock_Time value)?  time,}){
final _that = this;
switch (_that) {
case SealLock_Open() when open != null:
return open(_that);case SealLock_Password() when password != null:
return password(_that);case SealLock_Recipient() when recipient != null:
return recipient(_that);case SealLock_Time() when time != null:
return time(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  open,TResult Function( String password,  String hint)?  password,TResult Function( Uint8List public)?  recipient,TResult Function( BigInt squarings)?  time,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SealLock_Open() when open != null:
return open();case SealLock_Password() when password != null:
return password(_that.password,_that.hint);case SealLock_Recipient() when recipient != null:
return recipient(_that.public);case SealLock_Time() when time != null:
return time(_that.squarings);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  open,required TResult Function( String password,  String hint)  password,required TResult Function( Uint8List public)  recipient,required TResult Function( BigInt squarings)  time,}) {final _that = this;
switch (_that) {
case SealLock_Open():
return open();case SealLock_Password():
return password(_that.password,_that.hint);case SealLock_Recipient():
return recipient(_that.public);case SealLock_Time():
return time(_that.squarings);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  open,TResult? Function( String password,  String hint)?  password,TResult? Function( Uint8List public)?  recipient,TResult? Function( BigInt squarings)?  time,}) {final _that = this;
switch (_that) {
case SealLock_Open() when open != null:
return open();case SealLock_Password() when password != null:
return password(_that.password,_that.hint);case SealLock_Recipient() when recipient != null:
return recipient(_that.public);case SealLock_Time() when time != null:
return time(_that.squarings);case _:
  return null;

}
}

}

/// @nodoc


class SealLock_Open extends SealLock {
  const SealLock_Open(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SealLock_Open);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SealLock.open()';
}


}




/// @nodoc


class SealLock_Password extends SealLock {
  const SealLock_Password({required this.password, required this.hint}): super._();
  

 final  String password;
 final  String hint;

/// Create a copy of SealLock
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SealLock_PasswordCopyWith<SealLock_Password> get copyWith => _$SealLock_PasswordCopyWithImpl<SealLock_Password>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SealLock_Password&&(identical(other.password, password) || other.password == password)&&(identical(other.hint, hint) || other.hint == hint));
}


@override
int get hashCode {
    return Object.hash(runtimeType,password,hint);
}

@override
String toString() {
    return 'SealLock.password(password: $password, hint: $hint)';
}


}

/// @nodoc
abstract mixin class $SealLock_PasswordCopyWith<$Res> implements $SealLockCopyWith<$Res> {
  factory $SealLock_PasswordCopyWith(SealLock_Password value, $Res Function(SealLock_Password) _then) = _$SealLock_PasswordCopyWithImpl;
@useResult
$Res call({
 String password, String hint
});




}
/// @nodoc
class _$SealLock_PasswordCopyWithImpl<$Res>
    implements $SealLock_PasswordCopyWith<$Res> {
  _$SealLock_PasswordCopyWithImpl(this._self, this._then);

  final SealLock_Password _self;
  final $Res Function(SealLock_Password) _then;

/// Create a copy of SealLock
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? password = null,Object? hint = null,}) {
  return _then(SealLock_Password(
password: null == password ? _self.password : password // ignore: cast_nullable_to_non_nullable
as String,hint: null == hint ? _self.hint : hint // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SealLock_Recipient extends SealLock {
  const SealLock_Recipient({required this.public}): super._();
  

 final  Uint8List public;

/// Create a copy of SealLock
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SealLock_RecipientCopyWith<SealLock_Recipient> get copyWith => _$SealLock_RecipientCopyWithImpl<SealLock_Recipient>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SealLock_Recipient&&const DeepCollectionEquality().equals(other.public, public));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(public));
}

@override
String toString() {
    return 'SealLock.recipient(public: $public)';
}


}

/// @nodoc
abstract mixin class $SealLock_RecipientCopyWith<$Res> implements $SealLockCopyWith<$Res> {
  factory $SealLock_RecipientCopyWith(SealLock_Recipient value, $Res Function(SealLock_Recipient) _then) = _$SealLock_RecipientCopyWithImpl;
@useResult
$Res call({
 Uint8List public
});




}
/// @nodoc
class _$SealLock_RecipientCopyWithImpl<$Res>
    implements $SealLock_RecipientCopyWith<$Res> {
  _$SealLock_RecipientCopyWithImpl(this._self, this._then);

  final SealLock_Recipient _self;
  final $Res Function(SealLock_Recipient) _then;

/// Create a copy of SealLock
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? public = null,}) {
  return _then(SealLock_Recipient(
public: null == public ? _self.public : public // ignore: cast_nullable_to_non_nullable
as Uint8List,
  ));
}


}

/// @nodoc


class SealLock_Time extends SealLock {
  const SealLock_Time({required this.squarings}): super._();
  

 final  BigInt squarings;

/// Create a copy of SealLock
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SealLock_TimeCopyWith<SealLock_Time> get copyWith => _$SealLock_TimeCopyWithImpl<SealLock_Time>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SealLock_Time&&(identical(other.squarings, squarings) || other.squarings == squarings));
}


@override
int get hashCode {
    return Object.hash(runtimeType,squarings);
}

@override
String toString() {
    return 'SealLock.time(squarings: $squarings)';
}


}

/// @nodoc
abstract mixin class $SealLock_TimeCopyWith<$Res> implements $SealLockCopyWith<$Res> {
  factory $SealLock_TimeCopyWith(SealLock_Time value, $Res Function(SealLock_Time) _then) = _$SealLock_TimeCopyWithImpl;
@useResult
$Res call({
 BigInt squarings
});




}
/// @nodoc
class _$SealLock_TimeCopyWithImpl<$Res>
    implements $SealLock_TimeCopyWith<$Res> {
  _$SealLock_TimeCopyWithImpl(this._self, this._then);

  final SealLock_Time _self;
  final $Res Function(SealLock_Time) _then;

/// Create a copy of SealLock
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? squarings = null,}) {
  return _then(SealLock_Time(
squarings: null == squarings ? _self.squarings : squarings // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

// dart format on

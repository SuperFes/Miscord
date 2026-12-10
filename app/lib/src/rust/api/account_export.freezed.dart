// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'account_export.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$RoomComeback {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is RoomComeback);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'RoomComeback()';
}


}

/// @nodoc
class $RoomComebackCopyWith<$Res>  {
$RoomComebackCopyWith(RoomComeback _, $Res Function(RoomComeback) __);
}


/// Adds pattern-matching-related methods to [RoomComeback].
extension RoomComebackPatterns on RoomComeback {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( RoomComeback_Joined value)?  joined,TResult Function( RoomComeback_AlreadyIn value)?  alreadyIn,TResult Function( RoomComeback_NeedsInvite value)?  needsInvite,TResult Function( RoomComeback_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case RoomComeback_Joined() when joined != null:
return joined(_that);case RoomComeback_AlreadyIn() when alreadyIn != null:
return alreadyIn(_that);case RoomComeback_NeedsInvite() when needsInvite != null:
return needsInvite(_that);case RoomComeback_Failed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( RoomComeback_Joined value)  joined,required TResult Function( RoomComeback_AlreadyIn value)  alreadyIn,required TResult Function( RoomComeback_NeedsInvite value)  needsInvite,required TResult Function( RoomComeback_Failed value)  failed,}){
final _that = this;
switch (_that) {
case RoomComeback_Joined():
return joined(_that);case RoomComeback_AlreadyIn():
return alreadyIn(_that);case RoomComeback_NeedsInvite():
return needsInvite(_that);case RoomComeback_Failed():
return failed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( RoomComeback_Joined value)?  joined,TResult? Function( RoomComeback_AlreadyIn value)?  alreadyIn,TResult? Function( RoomComeback_NeedsInvite value)?  needsInvite,TResult? Function( RoomComeback_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case RoomComeback_Joined() when joined != null:
return joined(_that);case RoomComeback_AlreadyIn() when alreadyIn != null:
return alreadyIn(_that);case RoomComeback_NeedsInvite() when needsInvite != null:
return needsInvite(_that);case RoomComeback_Failed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  joined,TResult Function()?  alreadyIn,TResult Function()?  needsInvite,TResult Function( String field0)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case RoomComeback_Joined() when joined != null:
return joined();case RoomComeback_AlreadyIn() when alreadyIn != null:
return alreadyIn();case RoomComeback_NeedsInvite() when needsInvite != null:
return needsInvite();case RoomComeback_Failed() when failed != null:
return failed(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  joined,required TResult Function()  alreadyIn,required TResult Function()  needsInvite,required TResult Function( String field0)  failed,}) {final _that = this;
switch (_that) {
case RoomComeback_Joined():
return joined();case RoomComeback_AlreadyIn():
return alreadyIn();case RoomComeback_NeedsInvite():
return needsInvite();case RoomComeback_Failed():
return failed(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  joined,TResult? Function()?  alreadyIn,TResult? Function()?  needsInvite,TResult? Function( String field0)?  failed,}) {final _that = this;
switch (_that) {
case RoomComeback_Joined() when joined != null:
return joined();case RoomComeback_AlreadyIn() when alreadyIn != null:
return alreadyIn();case RoomComeback_NeedsInvite() when needsInvite != null:
return needsInvite();case RoomComeback_Failed() when failed != null:
return failed(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class RoomComeback_Joined extends RoomComeback {
  const RoomComeback_Joined(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is RoomComeback_Joined);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'RoomComeback.joined()';
}


}




/// @nodoc


class RoomComeback_AlreadyIn extends RoomComeback {
  const RoomComeback_AlreadyIn(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is RoomComeback_AlreadyIn);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'RoomComeback.alreadyIn()';
}


}




/// @nodoc


class RoomComeback_NeedsInvite extends RoomComeback {
  const RoomComeback_NeedsInvite(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is RoomComeback_NeedsInvite);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'RoomComeback.needsInvite()';
}


}




/// @nodoc


class RoomComeback_Failed extends RoomComeback {
  const RoomComeback_Failed(this.field0): super._();
  

 final  String field0;

/// Create a copy of RoomComeback
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RoomComeback_FailedCopyWith<RoomComeback_Failed> get copyWith => _$RoomComeback_FailedCopyWithImpl<RoomComeback_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is RoomComeback_Failed&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'RoomComeback.failed(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $RoomComeback_FailedCopyWith<$Res> implements $RoomComebackCopyWith<$Res> {
  factory $RoomComeback_FailedCopyWith(RoomComeback_Failed value, $Res Function(RoomComeback_Failed) _then) = _$RoomComeback_FailedCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$RoomComeback_FailedCopyWithImpl<$Res>
    implements $RoomComeback_FailedCopyWith<$Res> {
  _$RoomComeback_FailedCopyWithImpl(this._self, this._then);

  final RoomComeback_Failed _self;
  final $Res Function(RoomComeback_Failed) _then;

/// Create a copy of RoomComeback
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(RoomComeback_Failed(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

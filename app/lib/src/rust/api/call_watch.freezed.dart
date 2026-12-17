// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'call_watch.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WatchHeard {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WatchHeard);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WatchHeard()';
}


}

/// @nodoc
class $WatchHeardCopyWith<$Res>  {
$WatchHeardCopyWith(WatchHeard _, $Res Function(WatchHeard) __);
}


/// Adds pattern-matching-related methods to [WatchHeard].
extension WatchHeardPatterns on WatchHeard {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( WatchHeard_State value)?  state,TResult Function( WatchHeard_Ask value)?  ask,TResult Function( WatchHeard_Joined value)?  joined,required TResult orElse(),}){
final _that = this;
switch (_that) {
case WatchHeard_State() when state != null:
return state(_that);case WatchHeard_Ask() when ask != null:
return ask(_that);case WatchHeard_Joined() when joined != null:
return joined(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( WatchHeard_State value)  state,required TResult Function( WatchHeard_Ask value)  ask,required TResult Function( WatchHeard_Joined value)  joined,}){
final _that = this;
switch (_that) {
case WatchHeard_State():
return state(_that);case WatchHeard_Ask():
return ask(_that);case WatchHeard_Joined():
return joined(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( WatchHeard_State value)?  state,TResult? Function( WatchHeard_Ask value)?  ask,TResult? Function( WatchHeard_Joined value)?  joined,}){
final _that = this;
switch (_that) {
case WatchHeard_State() when state != null:
return state(_that);case WatchHeard_Ask() when ask != null:
return ask(_that);case WatchHeard_Joined() when joined != null:
return joined(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String from,  BigInt seq,  WatchState? state)?  state,TResult Function( String from)?  ask,TResult Function( String identity)?  joined,required TResult orElse(),}) {final _that = this;
switch (_that) {
case WatchHeard_State() when state != null:
return state(_that.from,_that.seq,_that.state);case WatchHeard_Ask() when ask != null:
return ask(_that.from);case WatchHeard_Joined() when joined != null:
return joined(_that.identity);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String from,  BigInt seq,  WatchState? state)  state,required TResult Function( String from)  ask,required TResult Function( String identity)  joined,}) {final _that = this;
switch (_that) {
case WatchHeard_State():
return state(_that.from,_that.seq,_that.state);case WatchHeard_Ask():
return ask(_that.from);case WatchHeard_Joined():
return joined(_that.identity);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String from,  BigInt seq,  WatchState? state)?  state,TResult? Function( String from)?  ask,TResult? Function( String identity)?  joined,}) {final _that = this;
switch (_that) {
case WatchHeard_State() when state != null:
return state(_that.from,_that.seq,_that.state);case WatchHeard_Ask() when ask != null:
return ask(_that.from);case WatchHeard_Joined() when joined != null:
return joined(_that.identity);case _:
  return null;

}
}

}

/// @nodoc


class WatchHeard_State extends WatchHeard {
  const WatchHeard_State({required this.from, required this.seq, this.state}): super._();
  

 final  String from;
 final  BigInt seq;
 final  WatchState? state;

/// Create a copy of WatchHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WatchHeard_StateCopyWith<WatchHeard_State> get copyWith => _$WatchHeard_StateCopyWithImpl<WatchHeard_State>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WatchHeard_State&&(identical(other.from, from) || other.from == from)&&(identical(other.seq, seq) || other.seq == seq)&&(identical(other.state, state) || other.state == state));
}


@override
int get hashCode {
    return Object.hash(runtimeType,from,seq,state);
}

@override
String toString() {
    return 'WatchHeard.state(from: $from, seq: $seq, state: $state)';
}


}

/// @nodoc
abstract mixin class $WatchHeard_StateCopyWith<$Res> implements $WatchHeardCopyWith<$Res> {
  factory $WatchHeard_StateCopyWith(WatchHeard_State value, $Res Function(WatchHeard_State) _then) = _$WatchHeard_StateCopyWithImpl;
@useResult
$Res call({
 String from, BigInt seq, WatchState? state
});




}
/// @nodoc
class _$WatchHeard_StateCopyWithImpl<$Res>
    implements $WatchHeard_StateCopyWith<$Res> {
  _$WatchHeard_StateCopyWithImpl(this._self, this._then);

  final WatchHeard_State _self;
  final $Res Function(WatchHeard_State) _then;

/// Create a copy of WatchHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? from = null,Object? seq = null,Object? state = freezed,}) {
  return _then(WatchHeard_State(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as String,seq: null == seq ? _self.seq : seq // ignore: cast_nullable_to_non_nullable
as BigInt,state: freezed == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as WatchState?,
  ));
}


}

/// @nodoc


class WatchHeard_Ask extends WatchHeard {
  const WatchHeard_Ask({required this.from}): super._();
  

 final  String from;

/// Create a copy of WatchHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WatchHeard_AskCopyWith<WatchHeard_Ask> get copyWith => _$WatchHeard_AskCopyWithImpl<WatchHeard_Ask>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WatchHeard_Ask&&(identical(other.from, from) || other.from == from));
}


@override
int get hashCode {
    return Object.hash(runtimeType,from);
}

@override
String toString() {
    return 'WatchHeard.ask(from: $from)';
}


}

/// @nodoc
abstract mixin class $WatchHeard_AskCopyWith<$Res> implements $WatchHeardCopyWith<$Res> {
  factory $WatchHeard_AskCopyWith(WatchHeard_Ask value, $Res Function(WatchHeard_Ask) _then) = _$WatchHeard_AskCopyWithImpl;
@useResult
$Res call({
 String from
});




}
/// @nodoc
class _$WatchHeard_AskCopyWithImpl<$Res>
    implements $WatchHeard_AskCopyWith<$Res> {
  _$WatchHeard_AskCopyWithImpl(this._self, this._then);

  final WatchHeard_Ask _self;
  final $Res Function(WatchHeard_Ask) _then;

/// Create a copy of WatchHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? from = null,}) {
  return _then(WatchHeard_Ask(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class WatchHeard_Joined extends WatchHeard {
  const WatchHeard_Joined({required this.identity}): super._();
  

 final  String identity;

/// Create a copy of WatchHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WatchHeard_JoinedCopyWith<WatchHeard_Joined> get copyWith => _$WatchHeard_JoinedCopyWithImpl<WatchHeard_Joined>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WatchHeard_Joined&&(identical(other.identity, identity) || other.identity == identity));
}


@override
int get hashCode {
    return Object.hash(runtimeType,identity);
}

@override
String toString() {
    return 'WatchHeard.joined(identity: $identity)';
}


}

/// @nodoc
abstract mixin class $WatchHeard_JoinedCopyWith<$Res> implements $WatchHeardCopyWith<$Res> {
  factory $WatchHeard_JoinedCopyWith(WatchHeard_Joined value, $Res Function(WatchHeard_Joined) _then) = _$WatchHeard_JoinedCopyWithImpl;
@useResult
$Res call({
 String identity
});




}
/// @nodoc
class _$WatchHeard_JoinedCopyWithImpl<$Res>
    implements $WatchHeard_JoinedCopyWith<$Res> {
  _$WatchHeard_JoinedCopyWithImpl(this._self, this._then);

  final WatchHeard_Joined _self;
  final $Res Function(WatchHeard_Joined) _then;

/// Create a copy of WatchHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? identity = null,}) {
  return _then(WatchHeard_Joined(
identity: null == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

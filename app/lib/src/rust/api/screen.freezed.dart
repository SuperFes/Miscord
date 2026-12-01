// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'screen.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ScreenEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenEvent()';
}


}

/// @nodoc
class $ScreenEventCopyWith<$Res>  {
$ScreenEventCopyWith(ScreenEvent _, $Res Function(ScreenEvent) __);
}


/// Adds pattern-matching-related methods to [ScreenEvent].
extension ScreenEventPatterns on ScreenEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ScreenEvent_Started value)?  started,TResult Function( ScreenEvent_Ended value)?  ended,TResult Function( ScreenEvent_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ScreenEvent_Started() when started != null:
return started(_that);case ScreenEvent_Ended() when ended != null:
return ended(_that);case ScreenEvent_Failed() when failed != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ScreenEvent_Started value)  started,required TResult Function( ScreenEvent_Ended value)  ended,required TResult Function( ScreenEvent_Failed value)  failed,}){
final _that = this;
switch (_that) {
case ScreenEvent_Started():
return started(_that);case ScreenEvent_Ended():
return ended(_that);case ScreenEvent_Failed():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ScreenEvent_Started value)?  started,TResult? Function( ScreenEvent_Ended value)?  ended,TResult? Function( ScreenEvent_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case ScreenEvent_Started() when started != null:
return started(_that);case ScreenEvent_Ended() when ended != null:
return ended(_that);case ScreenEvent_Failed() when failed != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  started,TResult Function()?  ended,TResult Function( String reason)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ScreenEvent_Started() when started != null:
return started();case ScreenEvent_Ended() when ended != null:
return ended();case ScreenEvent_Failed() when failed != null:
return failed(_that.reason);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  started,required TResult Function()  ended,required TResult Function( String reason)  failed,}) {final _that = this;
switch (_that) {
case ScreenEvent_Started():
return started();case ScreenEvent_Ended():
return ended();case ScreenEvent_Failed():
return failed(_that.reason);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  started,TResult? Function()?  ended,TResult? Function( String reason)?  failed,}) {final _that = this;
switch (_that) {
case ScreenEvent_Started() when started != null:
return started();case ScreenEvent_Ended() when ended != null:
return ended();case ScreenEvent_Failed() when failed != null:
return failed(_that.reason);case _:
  return null;

}
}

}

/// @nodoc


class ScreenEvent_Started extends ScreenEvent {
  const ScreenEvent_Started(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenEvent_Started);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenEvent.started()';
}


}




/// @nodoc


class ScreenEvent_Ended extends ScreenEvent {
  const ScreenEvent_Ended(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenEvent_Ended);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenEvent.ended()';
}


}




/// @nodoc


class ScreenEvent_Failed extends ScreenEvent {
  const ScreenEvent_Failed({required this.reason}): super._();
  

 final  String reason;

/// Create a copy of ScreenEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ScreenEvent_FailedCopyWith<ScreenEvent_Failed> get copyWith => _$ScreenEvent_FailedCopyWithImpl<ScreenEvent_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenEvent_Failed&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,reason);
}

@override
String toString() {
    return 'ScreenEvent.failed(reason: $reason)';
}


}

/// @nodoc
abstract mixin class $ScreenEvent_FailedCopyWith<$Res> implements $ScreenEventCopyWith<$Res> {
  factory $ScreenEvent_FailedCopyWith(ScreenEvent_Failed value, $Res Function(ScreenEvent_Failed) _then) = _$ScreenEvent_FailedCopyWithImpl;
@useResult
$Res call({
 String reason
});




}
/// @nodoc
class _$ScreenEvent_FailedCopyWithImpl<$Res>
    implements $ScreenEvent_FailedCopyWith<$Res> {
  _$ScreenEvent_FailedCopyWithImpl(this._self, this._then);

  final ScreenEvent_Failed _self;
  final $Res Function(ScreenEvent_Failed) _then;

/// Create a copy of ScreenEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,}) {
  return _then(ScreenEvent_Failed(
reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

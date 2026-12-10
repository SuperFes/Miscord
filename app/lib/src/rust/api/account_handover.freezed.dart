// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'account_handover.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$HandoverReach {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HandoverReach);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'HandoverReach()';
}


}

/// @nodoc
class $HandoverReachCopyWith<$Res>  {
$HandoverReachCopyWith(HandoverReach _, $Res Function(HandoverReach) __);
}


/// Adds pattern-matching-related methods to [HandoverReach].
extension HandoverReachPatterns on HandoverReach {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( HandoverReach_Invited value)?  invited,TResult Function( HandoverReach_AlreadyIn value)?  alreadyIn,TResult Function( HandoverReach_NoPower value)?  noPower,TResult Function( HandoverReach_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case HandoverReach_Invited() when invited != null:
return invited(_that);case HandoverReach_AlreadyIn() when alreadyIn != null:
return alreadyIn(_that);case HandoverReach_NoPower() when noPower != null:
return noPower(_that);case HandoverReach_Failed() when failed != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( HandoverReach_Invited value)  invited,required TResult Function( HandoverReach_AlreadyIn value)  alreadyIn,required TResult Function( HandoverReach_NoPower value)  noPower,required TResult Function( HandoverReach_Failed value)  failed,}){
final _that = this;
switch (_that) {
case HandoverReach_Invited():
return invited(_that);case HandoverReach_AlreadyIn():
return alreadyIn(_that);case HandoverReach_NoPower():
return noPower(_that);case HandoverReach_Failed():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( HandoverReach_Invited value)?  invited,TResult? Function( HandoverReach_AlreadyIn value)?  alreadyIn,TResult? Function( HandoverReach_NoPower value)?  noPower,TResult? Function( HandoverReach_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case HandoverReach_Invited() when invited != null:
return invited(_that);case HandoverReach_AlreadyIn() when alreadyIn != null:
return alreadyIn(_that);case HandoverReach_NoPower() when noPower != null:
return noPower(_that);case HandoverReach_Failed() when failed != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  invited,TResult Function()?  alreadyIn,TResult Function()?  noPower,TResult Function( String field0)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case HandoverReach_Invited() when invited != null:
return invited();case HandoverReach_AlreadyIn() when alreadyIn != null:
return alreadyIn();case HandoverReach_NoPower() when noPower != null:
return noPower();case HandoverReach_Failed() when failed != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  invited,required TResult Function()  alreadyIn,required TResult Function()  noPower,required TResult Function( String field0)  failed,}) {final _that = this;
switch (_that) {
case HandoverReach_Invited():
return invited();case HandoverReach_AlreadyIn():
return alreadyIn();case HandoverReach_NoPower():
return noPower();case HandoverReach_Failed():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  invited,TResult? Function()?  alreadyIn,TResult? Function()?  noPower,TResult? Function( String field0)?  failed,}) {final _that = this;
switch (_that) {
case HandoverReach_Invited() when invited != null:
return invited();case HandoverReach_AlreadyIn() when alreadyIn != null:
return alreadyIn();case HandoverReach_NoPower() when noPower != null:
return noPower();case HandoverReach_Failed() when failed != null:
return failed(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class HandoverReach_Invited extends HandoverReach {
  const HandoverReach_Invited(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HandoverReach_Invited);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'HandoverReach.invited()';
}


}




/// @nodoc


class HandoverReach_AlreadyIn extends HandoverReach {
  const HandoverReach_AlreadyIn(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HandoverReach_AlreadyIn);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'HandoverReach.alreadyIn()';
}


}




/// @nodoc


class HandoverReach_NoPower extends HandoverReach {
  const HandoverReach_NoPower(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HandoverReach_NoPower);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'HandoverReach.noPower()';
}


}




/// @nodoc


class HandoverReach_Failed extends HandoverReach {
  const HandoverReach_Failed(this.field0): super._();
  

 final  String field0;

/// Create a copy of HandoverReach
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HandoverReach_FailedCopyWith<HandoverReach_Failed> get copyWith => _$HandoverReach_FailedCopyWithImpl<HandoverReach_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HandoverReach_Failed&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'HandoverReach.failed(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $HandoverReach_FailedCopyWith<$Res> implements $HandoverReachCopyWith<$Res> {
  factory $HandoverReach_FailedCopyWith(HandoverReach_Failed value, $Res Function(HandoverReach_Failed) _then) = _$HandoverReach_FailedCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$HandoverReach_FailedCopyWithImpl<$Res>
    implements $HandoverReach_FailedCopyWith<$Res> {
  _$HandoverReach_FailedCopyWithImpl(this._self, this._then);

  final HandoverReach_Failed _self;
  final $Res Function(HandoverReach_Failed) _then;

/// Create a copy of HandoverReach
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(HandoverReach_Failed(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

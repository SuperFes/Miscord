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

/// @nodoc
mixin _$ScreenSound {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenSound);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenSound()';
}


}

/// @nodoc
class $ScreenSoundCopyWith<$Res>  {
$ScreenSoundCopyWith(ScreenSound _, $Res Function(ScreenSound) __);
}


/// Adds pattern-matching-related methods to [ScreenSound].
extension ScreenSoundPatterns on ScreenSound {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ScreenSound_None value)?  none,TResult Function( ScreenSound_Everything value)?  everything,TResult Function( ScreenSound_App value)?  app,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ScreenSound_None() when none != null:
return none(_that);case ScreenSound_Everything() when everything != null:
return everything(_that);case ScreenSound_App() when app != null:
return app(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ScreenSound_None value)  none,required TResult Function( ScreenSound_Everything value)  everything,required TResult Function( ScreenSound_App value)  app,}){
final _that = this;
switch (_that) {
case ScreenSound_None():
return none(_that);case ScreenSound_Everything():
return everything(_that);case ScreenSound_App():
return app(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ScreenSound_None value)?  none,TResult? Function( ScreenSound_Everything value)?  everything,TResult? Function( ScreenSound_App value)?  app,}){
final _that = this;
switch (_that) {
case ScreenSound_None() when none != null:
return none(_that);case ScreenSound_Everything() when everything != null:
return everything(_that);case ScreenSound_App() when app != null:
return app(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  none,TResult Function()?  everything,TResult Function( String name)?  app,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ScreenSound_None() when none != null:
return none();case ScreenSound_Everything() when everything != null:
return everything();case ScreenSound_App() when app != null:
return app(_that.name);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  none,required TResult Function()  everything,required TResult Function( String name)  app,}) {final _that = this;
switch (_that) {
case ScreenSound_None():
return none();case ScreenSound_Everything():
return everything();case ScreenSound_App():
return app(_that.name);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  none,TResult? Function()?  everything,TResult? Function( String name)?  app,}) {final _that = this;
switch (_that) {
case ScreenSound_None() when none != null:
return none();case ScreenSound_Everything() when everything != null:
return everything();case ScreenSound_App() when app != null:
return app(_that.name);case _:
  return null;

}
}

}

/// @nodoc


class ScreenSound_None extends ScreenSound {
  const ScreenSound_None(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenSound_None);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenSound.none()';
}


}




/// @nodoc


class ScreenSound_Everything extends ScreenSound {
  const ScreenSound_Everything(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenSound_Everything);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ScreenSound.everything()';
}


}




/// @nodoc


class ScreenSound_App extends ScreenSound {
  const ScreenSound_App({required this.name}): super._();
  

 final  String name;

/// Create a copy of ScreenSound
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ScreenSound_AppCopyWith<ScreenSound_App> get copyWith => _$ScreenSound_AppCopyWithImpl<ScreenSound_App>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ScreenSound_App&&(identical(other.name, name) || other.name == name));
}


@override
int get hashCode {
    return Object.hash(runtimeType,name);
}

@override
String toString() {
    return 'ScreenSound.app(name: $name)';
}


}

/// @nodoc
abstract mixin class $ScreenSound_AppCopyWith<$Res> implements $ScreenSoundCopyWith<$Res> {
  factory $ScreenSound_AppCopyWith(ScreenSound_App value, $Res Function(ScreenSound_App) _then) = _$ScreenSound_AppCopyWithImpl;
@useResult
$Res call({
 String name
});




}
/// @nodoc
class _$ScreenSound_AppCopyWithImpl<$Res>
    implements $ScreenSound_AppCopyWith<$Res> {
  _$ScreenSound_AppCopyWithImpl(this._self, this._then);

  final ScreenSound_App _self;
  final $Res Function(ScreenSound_App) _then;

/// Create a copy of ScreenSound
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? name = null,}) {
  return _then(ScreenSound_App(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

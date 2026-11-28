// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'types.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SessionEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SessionEvent()';
}


}

/// @nodoc
class $SessionEventCopyWith<$Res>  {
$SessionEventCopyWith(SessionEvent _, $Res Function(SessionEvent) __);
}


/// Adds pattern-matching-related methods to [SessionEvent].
extension SessionEventPatterns on SessionEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SessionEvent_TokensRefreshed value)?  tokensRefreshed,TResult Function( SessionEvent_SignedOut value)?  signedOut,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SessionEvent_TokensRefreshed() when tokensRefreshed != null:
return tokensRefreshed(_that);case SessionEvent_SignedOut() when signedOut != null:
return signedOut(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SessionEvent_TokensRefreshed value)  tokensRefreshed,required TResult Function( SessionEvent_SignedOut value)  signedOut,}){
final _that = this;
switch (_that) {
case SessionEvent_TokensRefreshed():
return tokensRefreshed(_that);case SessionEvent_SignedOut():
return signedOut(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SessionEvent_TokensRefreshed value)?  tokensRefreshed,TResult? Function( SessionEvent_SignedOut value)?  signedOut,}){
final _that = this;
switch (_that) {
case SessionEvent_TokensRefreshed() when tokensRefreshed != null:
return tokensRefreshed(_that);case SessionEvent_SignedOut() when signedOut != null:
return signedOut(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  tokensRefreshed,TResult Function( bool softLogout)?  signedOut,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SessionEvent_TokensRefreshed() when tokensRefreshed != null:
return tokensRefreshed();case SessionEvent_SignedOut() when signedOut != null:
return signedOut(_that.softLogout);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  tokensRefreshed,required TResult Function( bool softLogout)  signedOut,}) {final _that = this;
switch (_that) {
case SessionEvent_TokensRefreshed():
return tokensRefreshed();case SessionEvent_SignedOut():
return signedOut(_that.softLogout);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  tokensRefreshed,TResult? Function( bool softLogout)?  signedOut,}) {final _that = this;
switch (_that) {
case SessionEvent_TokensRefreshed() when tokensRefreshed != null:
return tokensRefreshed();case SessionEvent_SignedOut() when signedOut != null:
return signedOut(_that.softLogout);case _:
  return null;

}
}

}

/// @nodoc


class SessionEvent_TokensRefreshed extends SessionEvent {
  const SessionEvent_TokensRefreshed(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionEvent_TokensRefreshed);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SessionEvent.tokensRefreshed()';
}


}




/// @nodoc


class SessionEvent_SignedOut extends SessionEvent {
  const SessionEvent_SignedOut({required this.softLogout}): super._();
  

 final  bool softLogout;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionEvent_SignedOutCopyWith<SessionEvent_SignedOut> get copyWith => _$SessionEvent_SignedOutCopyWithImpl<SessionEvent_SignedOut>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionEvent_SignedOut&&(identical(other.softLogout, softLogout) || other.softLogout == softLogout));
}


@override
int get hashCode {
    return Object.hash(runtimeType,softLogout);
}

@override
String toString() {
    return 'SessionEvent.signedOut(softLogout: $softLogout)';
}


}

/// @nodoc
abstract mixin class $SessionEvent_SignedOutCopyWith<$Res> implements $SessionEventCopyWith<$Res> {
  factory $SessionEvent_SignedOutCopyWith(SessionEvent_SignedOut value, $Res Function(SessionEvent_SignedOut) _then) = _$SessionEvent_SignedOutCopyWithImpl;
@useResult
$Res call({
 bool softLogout
});




}
/// @nodoc
class _$SessionEvent_SignedOutCopyWithImpl<$Res>
    implements $SessionEvent_SignedOutCopyWith<$Res> {
  _$SessionEvent_SignedOutCopyWithImpl(this._self, this._then);

  final SessionEvent_SignedOut _self;
  final $Res Function(SessionEvent_SignedOut) _then;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? softLogout = null,}) {
  return _then(SessionEvent_SignedOut(
softLogout: null == softLogout ? _self.softLogout : softLogout // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$SyncStatus {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncStatus);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SyncStatus()';
}


}

/// @nodoc
class $SyncStatusCopyWith<$Res>  {
$SyncStatusCopyWith(SyncStatus _, $Res Function(SyncStatus) __);
}


/// Adds pattern-matching-related methods to [SyncStatus].
extension SyncStatusPatterns on SyncStatus {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SyncStatus_Running value)?  running,TResult Function( SyncStatus_Reconnecting value)?  reconnecting,TResult Function( SyncStatus_Stopped value)?  stopped,TResult Function( SyncStatus_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SyncStatus_Running() when running != null:
return running(_that);case SyncStatus_Reconnecting() when reconnecting != null:
return reconnecting(_that);case SyncStatus_Stopped() when stopped != null:
return stopped(_that);case SyncStatus_Failed() when failed != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SyncStatus_Running value)  running,required TResult Function( SyncStatus_Reconnecting value)  reconnecting,required TResult Function( SyncStatus_Stopped value)  stopped,required TResult Function( SyncStatus_Failed value)  failed,}){
final _that = this;
switch (_that) {
case SyncStatus_Running():
return running(_that);case SyncStatus_Reconnecting():
return reconnecting(_that);case SyncStatus_Stopped():
return stopped(_that);case SyncStatus_Failed():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SyncStatus_Running value)?  running,TResult? Function( SyncStatus_Reconnecting value)?  reconnecting,TResult? Function( SyncStatus_Stopped value)?  stopped,TResult? Function( SyncStatus_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case SyncStatus_Running() when running != null:
return running(_that);case SyncStatus_Reconnecting() when reconnecting != null:
return reconnecting(_that);case SyncStatus_Stopped() when stopped != null:
return stopped(_that);case SyncStatus_Failed() when failed != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  running,TResult Function( String message)?  reconnecting,TResult Function()?  stopped,TResult Function( String message)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SyncStatus_Running() when running != null:
return running();case SyncStatus_Reconnecting() when reconnecting != null:
return reconnecting(_that.message);case SyncStatus_Stopped() when stopped != null:
return stopped();case SyncStatus_Failed() when failed != null:
return failed(_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  running,required TResult Function( String message)  reconnecting,required TResult Function()  stopped,required TResult Function( String message)  failed,}) {final _that = this;
switch (_that) {
case SyncStatus_Running():
return running();case SyncStatus_Reconnecting():
return reconnecting(_that.message);case SyncStatus_Stopped():
return stopped();case SyncStatus_Failed():
return failed(_that.message);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  running,TResult? Function( String message)?  reconnecting,TResult? Function()?  stopped,TResult? Function( String message)?  failed,}) {final _that = this;
switch (_that) {
case SyncStatus_Running() when running != null:
return running();case SyncStatus_Reconnecting() when reconnecting != null:
return reconnecting(_that.message);case SyncStatus_Stopped() when stopped != null:
return stopped();case SyncStatus_Failed() when failed != null:
return failed(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class SyncStatus_Running extends SyncStatus {
  const SyncStatus_Running(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncStatus_Running);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SyncStatus.running()';
}


}




/// @nodoc


class SyncStatus_Reconnecting extends SyncStatus {
  const SyncStatus_Reconnecting({required this.message}): super._();
  

 final  String message;

/// Create a copy of SyncStatus
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SyncStatus_ReconnectingCopyWith<SyncStatus_Reconnecting> get copyWith => _$SyncStatus_ReconnectingCopyWithImpl<SyncStatus_Reconnecting>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncStatus_Reconnecting&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode {
    return Object.hash(runtimeType,message);
}

@override
String toString() {
    return 'SyncStatus.reconnecting(message: $message)';
}


}

/// @nodoc
abstract mixin class $SyncStatus_ReconnectingCopyWith<$Res> implements $SyncStatusCopyWith<$Res> {
  factory $SyncStatus_ReconnectingCopyWith(SyncStatus_Reconnecting value, $Res Function(SyncStatus_Reconnecting) _then) = _$SyncStatus_ReconnectingCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$SyncStatus_ReconnectingCopyWithImpl<$Res>
    implements $SyncStatus_ReconnectingCopyWith<$Res> {
  _$SyncStatus_ReconnectingCopyWithImpl(this._self, this._then);

  final SyncStatus_Reconnecting _self;
  final $Res Function(SyncStatus_Reconnecting) _then;

/// Create a copy of SyncStatus
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(SyncStatus_Reconnecting(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SyncStatus_Stopped extends SyncStatus {
  const SyncStatus_Stopped(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncStatus_Stopped);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SyncStatus.stopped()';
}


}




/// @nodoc


class SyncStatus_Failed extends SyncStatus {
  const SyncStatus_Failed({required this.message}): super._();
  

 final  String message;

/// Create a copy of SyncStatus
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SyncStatus_FailedCopyWith<SyncStatus_Failed> get copyWith => _$SyncStatus_FailedCopyWithImpl<SyncStatus_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SyncStatus_Failed&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode {
    return Object.hash(runtimeType,message);
}

@override
String toString() {
    return 'SyncStatus.failed(message: $message)';
}


}

/// @nodoc
abstract mixin class $SyncStatus_FailedCopyWith<$Res> implements $SyncStatusCopyWith<$Res> {
  factory $SyncStatus_FailedCopyWith(SyncStatus_Failed value, $Res Function(SyncStatus_Failed) _then) = _$SyncStatus_FailedCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$SyncStatus_FailedCopyWithImpl<$Res>
    implements $SyncStatus_FailedCopyWith<$Res> {
  _$SyncStatus_FailedCopyWithImpl(this._self, this._then);

  final SyncStatus_Failed _self;
  final $Res Function(SyncStatus_Failed) _then;

/// Create a copy of SyncStatus
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(SyncStatus_Failed(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

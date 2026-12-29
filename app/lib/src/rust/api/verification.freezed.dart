// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'verification.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$VerificationStep {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep()';
}


}

/// @nodoc
class $VerificationStepCopyWith<$Res>  {
$VerificationStepCopyWith(VerificationStep _, $Res Function(VerificationStep) __);
}


/// Adds pattern-matching-related methods to [VerificationStep].
extension VerificationStepPatterns on VerificationStep {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( VerificationStep_Waiting value)?  waiting,TResult Function( VerificationStep_Incoming value)?  incoming,TResult Function( VerificationStep_Ready value)?  ready,TResult Function( VerificationStep_ShowQr value)?  showQr,TResult Function( VerificationStep_ScanQr value)?  scanQr,TResult Function( VerificationStep_QrReciprocated value)?  qrReciprocated,TResult Function( VerificationStep_QrScanned value)?  qrScanned,TResult Function( VerificationStep_Emojis value)?  emojis,TResult Function( VerificationStep_Confirmed value)?  confirmed,TResult Function( VerificationStep_Done value)?  done,TResult Function( VerificationStep_Cancelled value)?  cancelled,required TResult orElse(),}){
final _that = this;
switch (_that) {
case VerificationStep_Waiting() when waiting != null:
return waiting(_that);case VerificationStep_Incoming() when incoming != null:
return incoming(_that);case VerificationStep_Ready() when ready != null:
return ready(_that);case VerificationStep_ShowQr() when showQr != null:
return showQr(_that);case VerificationStep_ScanQr() when scanQr != null:
return scanQr(_that);case VerificationStep_QrReciprocated() when qrReciprocated != null:
return qrReciprocated(_that);case VerificationStep_QrScanned() when qrScanned != null:
return qrScanned(_that);case VerificationStep_Emojis() when emojis != null:
return emojis(_that);case VerificationStep_Confirmed() when confirmed != null:
return confirmed(_that);case VerificationStep_Done() when done != null:
return done(_that);case VerificationStep_Cancelled() when cancelled != null:
return cancelled(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( VerificationStep_Waiting value)  waiting,required TResult Function( VerificationStep_Incoming value)  incoming,required TResult Function( VerificationStep_Ready value)  ready,required TResult Function( VerificationStep_ShowQr value)  showQr,required TResult Function( VerificationStep_ScanQr value)  scanQr,required TResult Function( VerificationStep_QrReciprocated value)  qrReciprocated,required TResult Function( VerificationStep_QrScanned value)  qrScanned,required TResult Function( VerificationStep_Emojis value)  emojis,required TResult Function( VerificationStep_Confirmed value)  confirmed,required TResult Function( VerificationStep_Done value)  done,required TResult Function( VerificationStep_Cancelled value)  cancelled,}){
final _that = this;
switch (_that) {
case VerificationStep_Waiting():
return waiting(_that);case VerificationStep_Incoming():
return incoming(_that);case VerificationStep_Ready():
return ready(_that);case VerificationStep_ShowQr():
return showQr(_that);case VerificationStep_ScanQr():
return scanQr(_that);case VerificationStep_QrReciprocated():
return qrReciprocated(_that);case VerificationStep_QrScanned():
return qrScanned(_that);case VerificationStep_Emojis():
return emojis(_that);case VerificationStep_Confirmed():
return confirmed(_that);case VerificationStep_Done():
return done(_that);case VerificationStep_Cancelled():
return cancelled(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( VerificationStep_Waiting value)?  waiting,TResult? Function( VerificationStep_Incoming value)?  incoming,TResult? Function( VerificationStep_Ready value)?  ready,TResult? Function( VerificationStep_ShowQr value)?  showQr,TResult? Function( VerificationStep_ScanQr value)?  scanQr,TResult? Function( VerificationStep_QrReciprocated value)?  qrReciprocated,TResult? Function( VerificationStep_QrScanned value)?  qrScanned,TResult? Function( VerificationStep_Emojis value)?  emojis,TResult? Function( VerificationStep_Confirmed value)?  confirmed,TResult? Function( VerificationStep_Done value)?  done,TResult? Function( VerificationStep_Cancelled value)?  cancelled,}){
final _that = this;
switch (_that) {
case VerificationStep_Waiting() when waiting != null:
return waiting(_that);case VerificationStep_Incoming() when incoming != null:
return incoming(_that);case VerificationStep_Ready() when ready != null:
return ready(_that);case VerificationStep_ShowQr() when showQr != null:
return showQr(_that);case VerificationStep_ScanQr() when scanQr != null:
return scanQr(_that);case VerificationStep_QrReciprocated() when qrReciprocated != null:
return qrReciprocated(_that);case VerificationStep_QrScanned() when qrScanned != null:
return qrScanned(_that);case VerificationStep_Emojis() when emojis != null:
return emojis(_that);case VerificationStep_Confirmed() when confirmed != null:
return confirmed(_that);case VerificationStep_Done() when done != null:
return done(_that);case VerificationStep_Cancelled() when cancelled != null:
return cancelled(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  waiting,TResult Function()?  incoming,TResult Function()?  ready,TResult Function( List<bool> modules,  int width,  bool canScan,  bool theyScan)?  showQr,TResult Function()?  scanQr,TResult Function()?  qrReciprocated,TResult Function()?  qrScanned,TResult Function( List<VerificationEmoji> field0)?  emojis,TResult Function()?  confirmed,TResult Function()?  done,TResult Function( String field0)?  cancelled,required TResult orElse(),}) {final _that = this;
switch (_that) {
case VerificationStep_Waiting() when waiting != null:
return waiting();case VerificationStep_Incoming() when incoming != null:
return incoming();case VerificationStep_Ready() when ready != null:
return ready();case VerificationStep_ShowQr() when showQr != null:
return showQr(_that.modules,_that.width,_that.canScan,_that.theyScan);case VerificationStep_ScanQr() when scanQr != null:
return scanQr();case VerificationStep_QrReciprocated() when qrReciprocated != null:
return qrReciprocated();case VerificationStep_QrScanned() when qrScanned != null:
return qrScanned();case VerificationStep_Emojis() when emojis != null:
return emojis(_that.field0);case VerificationStep_Confirmed() when confirmed != null:
return confirmed();case VerificationStep_Done() when done != null:
return done();case VerificationStep_Cancelled() when cancelled != null:
return cancelled(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  waiting,required TResult Function()  incoming,required TResult Function()  ready,required TResult Function( List<bool> modules,  int width,  bool canScan,  bool theyScan)  showQr,required TResult Function()  scanQr,required TResult Function()  qrReciprocated,required TResult Function()  qrScanned,required TResult Function( List<VerificationEmoji> field0)  emojis,required TResult Function()  confirmed,required TResult Function()  done,required TResult Function( String field0)  cancelled,}) {final _that = this;
switch (_that) {
case VerificationStep_Waiting():
return waiting();case VerificationStep_Incoming():
return incoming();case VerificationStep_Ready():
return ready();case VerificationStep_ShowQr():
return showQr(_that.modules,_that.width,_that.canScan,_that.theyScan);case VerificationStep_ScanQr():
return scanQr();case VerificationStep_QrReciprocated():
return qrReciprocated();case VerificationStep_QrScanned():
return qrScanned();case VerificationStep_Emojis():
return emojis(_that.field0);case VerificationStep_Confirmed():
return confirmed();case VerificationStep_Done():
return done();case VerificationStep_Cancelled():
return cancelled(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  waiting,TResult? Function()?  incoming,TResult? Function()?  ready,TResult? Function( List<bool> modules,  int width,  bool canScan,  bool theyScan)?  showQr,TResult? Function()?  scanQr,TResult? Function()?  qrReciprocated,TResult? Function()?  qrScanned,TResult? Function( List<VerificationEmoji> field0)?  emojis,TResult? Function()?  confirmed,TResult? Function()?  done,TResult? Function( String field0)?  cancelled,}) {final _that = this;
switch (_that) {
case VerificationStep_Waiting() when waiting != null:
return waiting();case VerificationStep_Incoming() when incoming != null:
return incoming();case VerificationStep_Ready() when ready != null:
return ready();case VerificationStep_ShowQr() when showQr != null:
return showQr(_that.modules,_that.width,_that.canScan,_that.theyScan);case VerificationStep_ScanQr() when scanQr != null:
return scanQr();case VerificationStep_QrReciprocated() when qrReciprocated != null:
return qrReciprocated();case VerificationStep_QrScanned() when qrScanned != null:
return qrScanned();case VerificationStep_Emojis() when emojis != null:
return emojis(_that.field0);case VerificationStep_Confirmed() when confirmed != null:
return confirmed();case VerificationStep_Done() when done != null:
return done();case VerificationStep_Cancelled() when cancelled != null:
return cancelled(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class VerificationStep_Waiting extends VerificationStep {
  const VerificationStep_Waiting(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Waiting);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.waiting()';
}


}




/// @nodoc


class VerificationStep_Incoming extends VerificationStep {
  const VerificationStep_Incoming(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Incoming);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.incoming()';
}


}




/// @nodoc


class VerificationStep_Ready extends VerificationStep {
  const VerificationStep_Ready(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Ready);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.ready()';
}


}




/// @nodoc


class VerificationStep_ShowQr extends VerificationStep {
  const VerificationStep_ShowQr({required  List<bool> modules, required this.width, required this.canScan, required this.theyScan}): _modules = modules,super._();
  

 final  List<bool> _modules;
 List<bool> get modules {
  if (_modules is EqualUnmodifiableListView) return _modules;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_modules);
}

 final  int width;
 final  bool canScan;
 final  bool theyScan;

/// Create a copy of VerificationStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VerificationStep_ShowQrCopyWith<VerificationStep_ShowQr> get copyWith => _$VerificationStep_ShowQrCopyWithImpl<VerificationStep_ShowQr>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_ShowQr&&const DeepCollectionEquality().equals(other.modules, _modules)&&(identical(other.width, width) || other.width == width)&&(identical(other.canScan, canScan) || other.canScan == canScan)&&(identical(other.theyScan, theyScan) || other.theyScan == theyScan));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_modules),width,canScan,theyScan);
}

@override
String toString() {
    return 'VerificationStep.showQr(modules: $modules, width: $width, canScan: $canScan, theyScan: $theyScan)';
}


}

/// @nodoc
abstract mixin class $VerificationStep_ShowQrCopyWith<$Res> implements $VerificationStepCopyWith<$Res> {
  factory $VerificationStep_ShowQrCopyWith(VerificationStep_ShowQr value, $Res Function(VerificationStep_ShowQr) _then) = _$VerificationStep_ShowQrCopyWithImpl;
@useResult
$Res call({
 List<bool> modules, int width, bool canScan, bool theyScan
});




}
/// @nodoc
class _$VerificationStep_ShowQrCopyWithImpl<$Res>
    implements $VerificationStep_ShowQrCopyWith<$Res> {
  _$VerificationStep_ShowQrCopyWithImpl(this._self, this._then);

  final VerificationStep_ShowQr _self;
  final $Res Function(VerificationStep_ShowQr) _then;

/// Create a copy of VerificationStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? modules = null,Object? width = null,Object? canScan = null,Object? theyScan = null,}) {
  return _then(VerificationStep_ShowQr(
modules: null == modules ? _self._modules : modules // ignore: cast_nullable_to_non_nullable
as List<bool>,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,canScan: null == canScan ? _self.canScan : canScan // ignore: cast_nullable_to_non_nullable
as bool,theyScan: null == theyScan ? _self.theyScan : theyScan // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class VerificationStep_ScanQr extends VerificationStep {
  const VerificationStep_ScanQr(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_ScanQr);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.scanQr()';
}


}




/// @nodoc


class VerificationStep_QrReciprocated extends VerificationStep {
  const VerificationStep_QrReciprocated(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_QrReciprocated);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.qrReciprocated()';
}


}




/// @nodoc


class VerificationStep_QrScanned extends VerificationStep {
  const VerificationStep_QrScanned(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_QrScanned);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.qrScanned()';
}


}




/// @nodoc


class VerificationStep_Emojis extends VerificationStep {
  const VerificationStep_Emojis( List<VerificationEmoji> field0): _field0 = field0,super._();
  

 final  List<VerificationEmoji> _field0;
 List<VerificationEmoji> get field0 {
  if (_field0 is EqualUnmodifiableListView) return _field0;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_field0);
}


/// Create a copy of VerificationStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VerificationStep_EmojisCopyWith<VerificationStep_Emojis> get copyWith => _$VerificationStep_EmojisCopyWithImpl<VerificationStep_Emojis>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Emojis&&const DeepCollectionEquality().equals(other.field0, _field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_field0));
}

@override
String toString() {
    return 'VerificationStep.emojis(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $VerificationStep_EmojisCopyWith<$Res> implements $VerificationStepCopyWith<$Res> {
  factory $VerificationStep_EmojisCopyWith(VerificationStep_Emojis value, $Res Function(VerificationStep_Emojis) _then) = _$VerificationStep_EmojisCopyWithImpl;
@useResult
$Res call({
 List<VerificationEmoji> field0
});




}
/// @nodoc
class _$VerificationStep_EmojisCopyWithImpl<$Res>
    implements $VerificationStep_EmojisCopyWith<$Res> {
  _$VerificationStep_EmojisCopyWithImpl(this._self, this._then);

  final VerificationStep_Emojis _self;
  final $Res Function(VerificationStep_Emojis) _then;

/// Create a copy of VerificationStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(VerificationStep_Emojis(
null == field0 ? _self._field0 : field0 // ignore: cast_nullable_to_non_nullable
as List<VerificationEmoji>,
  ));
}


}

/// @nodoc


class VerificationStep_Confirmed extends VerificationStep {
  const VerificationStep_Confirmed(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Confirmed);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.confirmed()';
}


}




/// @nodoc


class VerificationStep_Done extends VerificationStep {
  const VerificationStep_Done(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Done);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VerificationStep.done()';
}


}




/// @nodoc


class VerificationStep_Cancelled extends VerificationStep {
  const VerificationStep_Cancelled(this.field0): super._();
  

 final  String field0;

/// Create a copy of VerificationStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VerificationStep_CancelledCopyWith<VerificationStep_Cancelled> get copyWith => _$VerificationStep_CancelledCopyWithImpl<VerificationStep_Cancelled>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VerificationStep_Cancelled&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'VerificationStep.cancelled(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $VerificationStep_CancelledCopyWith<$Res> implements $VerificationStepCopyWith<$Res> {
  factory $VerificationStep_CancelledCopyWith(VerificationStep_Cancelled value, $Res Function(VerificationStep_Cancelled) _then) = _$VerificationStep_CancelledCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$VerificationStep_CancelledCopyWithImpl<$Res>
    implements $VerificationStep_CancelledCopyWith<$Res> {
  _$VerificationStep_CancelledCopyWithImpl(this._self, this._then);

  final VerificationStep_Cancelled _self;
  final $Res Function(VerificationStep_Cancelled) _then;

/// Create a copy of VerificationStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(VerificationStep_Cancelled(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

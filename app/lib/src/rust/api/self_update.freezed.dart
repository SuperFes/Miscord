// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'self_update.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$PieceUpdate {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PieceUpdate);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PieceUpdate()';
}


}

/// @nodoc
class $PieceUpdateCopyWith<$Res>  {
$PieceUpdateCopyWith(PieceUpdate _, $Res Function(PieceUpdate) __);
}


/// Adds pattern-matching-related methods to [PieceUpdate].
extension PieceUpdatePatterns on PieceUpdate {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( PieceUpdate_Progress value)?  progress,TResult Function( PieceUpdate_Done value)?  done,TResult Function( PieceUpdate_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case PieceUpdate_Progress() when progress != null:
return progress(_that);case PieceUpdate_Done() when done != null:
return done(_that);case PieceUpdate_Failed() when failed != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( PieceUpdate_Progress value)  progress,required TResult Function( PieceUpdate_Done value)  done,required TResult Function( PieceUpdate_Failed value)  failed,}){
final _that = this;
switch (_that) {
case PieceUpdate_Progress():
return progress(_that);case PieceUpdate_Done():
return done(_that);case PieceUpdate_Failed():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( PieceUpdate_Progress value)?  progress,TResult? Function( PieceUpdate_Done value)?  done,TResult? Function( PieceUpdate_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case PieceUpdate_Progress() when progress != null:
return progress(_that);case PieceUpdate_Done() when done != null:
return done(_that);case PieceUpdate_Failed() when failed != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( PlatformInt64 got,  PlatformInt64 total)?  progress,TResult Function( PlatformInt64 fetched,  PlatformInt64 length)?  done,TResult Function( String reason)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case PieceUpdate_Progress() when progress != null:
return progress(_that.got,_that.total);case PieceUpdate_Done() when done != null:
return done(_that.fetched,_that.length);case PieceUpdate_Failed() when failed != null:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( PlatformInt64 got,  PlatformInt64 total)  progress,required TResult Function( PlatformInt64 fetched,  PlatformInt64 length)  done,required TResult Function( String reason)  failed,}) {final _that = this;
switch (_that) {
case PieceUpdate_Progress():
return progress(_that.got,_that.total);case PieceUpdate_Done():
return done(_that.fetched,_that.length);case PieceUpdate_Failed():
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( PlatformInt64 got,  PlatformInt64 total)?  progress,TResult? Function( PlatformInt64 fetched,  PlatformInt64 length)?  done,TResult? Function( String reason)?  failed,}) {final _that = this;
switch (_that) {
case PieceUpdate_Progress() when progress != null:
return progress(_that.got,_that.total);case PieceUpdate_Done() when done != null:
return done(_that.fetched,_that.length);case PieceUpdate_Failed() when failed != null:
return failed(_that.reason);case _:
  return null;

}
}

}

/// @nodoc


class PieceUpdate_Progress extends PieceUpdate {
  const PieceUpdate_Progress({required this.got, required this.total}): super._();
  

 final  PlatformInt64 got;
 final  PlatformInt64 total;

/// Create a copy of PieceUpdate
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PieceUpdate_ProgressCopyWith<PieceUpdate_Progress> get copyWith => _$PieceUpdate_ProgressCopyWithImpl<PieceUpdate_Progress>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PieceUpdate_Progress&&(identical(other.got, got) || other.got == got)&&(identical(other.total, total) || other.total == total));
}


@override
int get hashCode {
    return Object.hash(runtimeType,got,total);
}

@override
String toString() {
    return 'PieceUpdate.progress(got: $got, total: $total)';
}


}

/// @nodoc
abstract mixin class $PieceUpdate_ProgressCopyWith<$Res> implements $PieceUpdateCopyWith<$Res> {
  factory $PieceUpdate_ProgressCopyWith(PieceUpdate_Progress value, $Res Function(PieceUpdate_Progress) _then) = _$PieceUpdate_ProgressCopyWithImpl;
@useResult
$Res call({
 PlatformInt64 got, PlatformInt64 total
});




}
/// @nodoc
class _$PieceUpdate_ProgressCopyWithImpl<$Res>
    implements $PieceUpdate_ProgressCopyWith<$Res> {
  _$PieceUpdate_ProgressCopyWithImpl(this._self, this._then);

  final PieceUpdate_Progress _self;
  final $Res Function(PieceUpdate_Progress) _then;

/// Create a copy of PieceUpdate
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? got = null,Object? total = null,}) {
  return _then(PieceUpdate_Progress(
got: null == got ? _self.got : got // ignore: cast_nullable_to_non_nullable
as PlatformInt64,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as PlatformInt64,
  ));
}


}

/// @nodoc


class PieceUpdate_Done extends PieceUpdate {
  const PieceUpdate_Done({required this.fetched, required this.length}): super._();
  

 final  PlatformInt64 fetched;
 final  PlatformInt64 length;

/// Create a copy of PieceUpdate
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PieceUpdate_DoneCopyWith<PieceUpdate_Done> get copyWith => _$PieceUpdate_DoneCopyWithImpl<PieceUpdate_Done>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PieceUpdate_Done&&(identical(other.fetched, fetched) || other.fetched == fetched)&&(identical(other.length, length) || other.length == length));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fetched,length);
}

@override
String toString() {
    return 'PieceUpdate.done(fetched: $fetched, length: $length)';
}


}

/// @nodoc
abstract mixin class $PieceUpdate_DoneCopyWith<$Res> implements $PieceUpdateCopyWith<$Res> {
  factory $PieceUpdate_DoneCopyWith(PieceUpdate_Done value, $Res Function(PieceUpdate_Done) _then) = _$PieceUpdate_DoneCopyWithImpl;
@useResult
$Res call({
 PlatformInt64 fetched, PlatformInt64 length
});




}
/// @nodoc
class _$PieceUpdate_DoneCopyWithImpl<$Res>
    implements $PieceUpdate_DoneCopyWith<$Res> {
  _$PieceUpdate_DoneCopyWithImpl(this._self, this._then);

  final PieceUpdate_Done _self;
  final $Res Function(PieceUpdate_Done) _then;

/// Create a copy of PieceUpdate
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fetched = null,Object? length = null,}) {
  return _then(PieceUpdate_Done(
fetched: null == fetched ? _self.fetched : fetched // ignore: cast_nullable_to_non_nullable
as PlatformInt64,length: null == length ? _self.length : length // ignore: cast_nullable_to_non_nullable
as PlatformInt64,
  ));
}


}

/// @nodoc


class PieceUpdate_Failed extends PieceUpdate {
  const PieceUpdate_Failed({required this.reason}): super._();
  

 final  String reason;

/// Create a copy of PieceUpdate
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PieceUpdate_FailedCopyWith<PieceUpdate_Failed> get copyWith => _$PieceUpdate_FailedCopyWithImpl<PieceUpdate_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PieceUpdate_Failed&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,reason);
}

@override
String toString() {
    return 'PieceUpdate.failed(reason: $reason)';
}


}

/// @nodoc
abstract mixin class $PieceUpdate_FailedCopyWith<$Res> implements $PieceUpdateCopyWith<$Res> {
  factory $PieceUpdate_FailedCopyWith(PieceUpdate_Failed value, $Res Function(PieceUpdate_Failed) _then) = _$PieceUpdate_FailedCopyWithImpl;
@useResult
$Res call({
 String reason
});




}
/// @nodoc
class _$PieceUpdate_FailedCopyWithImpl<$Res>
    implements $PieceUpdate_FailedCopyWith<$Res> {
  _$PieceUpdate_FailedCopyWithImpl(this._self, this._then);

  final PieceUpdate_Failed _self;
  final $Res Function(PieceUpdate_Failed) _then;

/// Create a copy of PieceUpdate
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,}) {
  return _then(PieceUpdate_Failed(
reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

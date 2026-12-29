// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'auth.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LinkStep {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkStep()';
}


}

/// @nodoc
class $LinkStepCopyWith<$Res>  {
$LinkStepCopyWith(LinkStep _, $Res Function(LinkStep) __);
}


/// Adds pattern-matching-related methods to [LinkStep].
extension LinkStepPatterns on LinkStep {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( LinkStep_Show value)?  show_,TResult Function( LinkStep_EnterCheckCode value)?  enterCheckCode,TResult Function( LinkStep_ShowCheckCode value)?  showCheckCode,TResult Function( LinkStep_Approve value)?  approve,TResult Function( LinkStep_SyncingSecrets value)?  syncingSecrets,TResult Function( LinkStep_Done value)?  done,required TResult orElse(),}){
final _that = this;
switch (_that) {
case LinkStep_Show() when show_ != null:
return show_(_that);case LinkStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode(_that);case LinkStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that);case LinkStep_Approve() when approve != null:
return approve(_that);case LinkStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets(_that);case LinkStep_Done() when done != null:
return done(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( LinkStep_Show value)  show_,required TResult Function( LinkStep_EnterCheckCode value)  enterCheckCode,required TResult Function( LinkStep_ShowCheckCode value)  showCheckCode,required TResult Function( LinkStep_Approve value)  approve,required TResult Function( LinkStep_SyncingSecrets value)  syncingSecrets,required TResult Function( LinkStep_Done value)  done,}){
final _that = this;
switch (_that) {
case LinkStep_Show():
return show_(_that);case LinkStep_EnterCheckCode():
return enterCheckCode(_that);case LinkStep_ShowCheckCode():
return showCheckCode(_that);case LinkStep_Approve():
return approve(_that);case LinkStep_SyncingSecrets():
return syncingSecrets(_that);case LinkStep_Done():
return done(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( LinkStep_Show value)?  show_,TResult? Function( LinkStep_EnterCheckCode value)?  enterCheckCode,TResult? Function( LinkStep_ShowCheckCode value)?  showCheckCode,TResult? Function( LinkStep_Approve value)?  approve,TResult? Function( LinkStep_SyncingSecrets value)?  syncingSecrets,TResult? Function( LinkStep_Done value)?  done,}){
final _that = this;
switch (_that) {
case LinkStep_Show() when show_ != null:
return show_(_that);case LinkStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode(_that);case LinkStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that);case LinkStep_Approve() when approve != null:
return approve(_that);case LinkStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets(_that);case LinkStep_Done() when done != null:
return done(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( List<bool> modules,  int width)?  show_,TResult Function()?  enterCheckCode,TResult Function( int code)?  showCheckCode,TResult Function( String url)?  approve,TResult Function()?  syncingSecrets,TResult Function()?  done,required TResult orElse(),}) {final _that = this;
switch (_that) {
case LinkStep_Show() when show_ != null:
return show_(_that.modules,_that.width);case LinkStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode();case LinkStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that.code);case LinkStep_Approve() when approve != null:
return approve(_that.url);case LinkStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets();case LinkStep_Done() when done != null:
return done();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( List<bool> modules,  int width)  show_,required TResult Function()  enterCheckCode,required TResult Function( int code)  showCheckCode,required TResult Function( String url)  approve,required TResult Function()  syncingSecrets,required TResult Function()  done,}) {final _that = this;
switch (_that) {
case LinkStep_Show():
return show_(_that.modules,_that.width);case LinkStep_EnterCheckCode():
return enterCheckCode();case LinkStep_ShowCheckCode():
return showCheckCode(_that.code);case LinkStep_Approve():
return approve(_that.url);case LinkStep_SyncingSecrets():
return syncingSecrets();case LinkStep_Done():
return done();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( List<bool> modules,  int width)?  show_,TResult? Function()?  enterCheckCode,TResult? Function( int code)?  showCheckCode,TResult? Function( String url)?  approve,TResult? Function()?  syncingSecrets,TResult? Function()?  done,}) {final _that = this;
switch (_that) {
case LinkStep_Show() when show_ != null:
return show_(_that.modules,_that.width);case LinkStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode();case LinkStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that.code);case LinkStep_Approve() when approve != null:
return approve(_that.url);case LinkStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets();case LinkStep_Done() when done != null:
return done();case _:
  return null;

}
}

}

/// @nodoc


class LinkStep_Show extends LinkStep {
  const LinkStep_Show({required  List<bool> modules, required this.width}): _modules = modules,super._();
  

 final  List<bool> _modules;
 List<bool> get modules {
  if (_modules is EqualUnmodifiableListView) return _modules;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_modules);
}

 final  int width;

/// Create a copy of LinkStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkStep_ShowCopyWith<LinkStep_Show> get copyWith => _$LinkStep_ShowCopyWithImpl<LinkStep_Show>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep_Show&&const DeepCollectionEquality().equals(other.modules, _modules)&&(identical(other.width, width) || other.width == width));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_modules),width);
}

@override
String toString() {
    return 'LinkStep.show_(modules: $modules, width: $width)';
}


}

/// @nodoc
abstract mixin class $LinkStep_ShowCopyWith<$Res> implements $LinkStepCopyWith<$Res> {
  factory $LinkStep_ShowCopyWith(LinkStep_Show value, $Res Function(LinkStep_Show) _then) = _$LinkStep_ShowCopyWithImpl;
@useResult
$Res call({
 List<bool> modules, int width
});




}
/// @nodoc
class _$LinkStep_ShowCopyWithImpl<$Res>
    implements $LinkStep_ShowCopyWith<$Res> {
  _$LinkStep_ShowCopyWithImpl(this._self, this._then);

  final LinkStep_Show _self;
  final $Res Function(LinkStep_Show) _then;

/// Create a copy of LinkStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? modules = null,Object? width = null,}) {
  return _then(LinkStep_Show(
modules: null == modules ? _self._modules : modules // ignore: cast_nullable_to_non_nullable
as List<bool>,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class LinkStep_EnterCheckCode extends LinkStep {
  const LinkStep_EnterCheckCode(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep_EnterCheckCode);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkStep.enterCheckCode()';
}


}




/// @nodoc


class LinkStep_ShowCheckCode extends LinkStep {
  const LinkStep_ShowCheckCode({required this.code}): super._();
  

 final  int code;

/// Create a copy of LinkStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkStep_ShowCheckCodeCopyWith<LinkStep_ShowCheckCode> get copyWith => _$LinkStep_ShowCheckCodeCopyWithImpl<LinkStep_ShowCheckCode>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep_ShowCheckCode&&(identical(other.code, code) || other.code == code));
}


@override
int get hashCode {
    return Object.hash(runtimeType,code);
}

@override
String toString() {
    return 'LinkStep.showCheckCode(code: $code)';
}


}

/// @nodoc
abstract mixin class $LinkStep_ShowCheckCodeCopyWith<$Res> implements $LinkStepCopyWith<$Res> {
  factory $LinkStep_ShowCheckCodeCopyWith(LinkStep_ShowCheckCode value, $Res Function(LinkStep_ShowCheckCode) _then) = _$LinkStep_ShowCheckCodeCopyWithImpl;
@useResult
$Res call({
 int code
});




}
/// @nodoc
class _$LinkStep_ShowCheckCodeCopyWithImpl<$Res>
    implements $LinkStep_ShowCheckCodeCopyWith<$Res> {
  _$LinkStep_ShowCheckCodeCopyWithImpl(this._self, this._then);

  final LinkStep_ShowCheckCode _self;
  final $Res Function(LinkStep_ShowCheckCode) _then;

/// Create a copy of LinkStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? code = null,}) {
  return _then(LinkStep_ShowCheckCode(
code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class LinkStep_Approve extends LinkStep {
  const LinkStep_Approve({required this.url}): super._();
  

 final  String url;

/// Create a copy of LinkStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkStep_ApproveCopyWith<LinkStep_Approve> get copyWith => _$LinkStep_ApproveCopyWithImpl<LinkStep_Approve>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep_Approve&&(identical(other.url, url) || other.url == url));
}


@override
int get hashCode {
    return Object.hash(runtimeType,url);
}

@override
String toString() {
    return 'LinkStep.approve(url: $url)';
}


}

/// @nodoc
abstract mixin class $LinkStep_ApproveCopyWith<$Res> implements $LinkStepCopyWith<$Res> {
  factory $LinkStep_ApproveCopyWith(LinkStep_Approve value, $Res Function(LinkStep_Approve) _then) = _$LinkStep_ApproveCopyWithImpl;
@useResult
$Res call({
 String url
});




}
/// @nodoc
class _$LinkStep_ApproveCopyWithImpl<$Res>
    implements $LinkStep_ApproveCopyWith<$Res> {
  _$LinkStep_ApproveCopyWithImpl(this._self, this._then);

  final LinkStep_Approve _self;
  final $Res Function(LinkStep_Approve) _then;

/// Create a copy of LinkStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? url = null,}) {
  return _then(LinkStep_Approve(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class LinkStep_SyncingSecrets extends LinkStep {
  const LinkStep_SyncingSecrets(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep_SyncingSecrets);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkStep.syncingSecrets()';
}


}




/// @nodoc


class LinkStep_Done extends LinkStep {
  const LinkStep_Done(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkStep_Done);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkStep.done()';
}


}




/// @nodoc
mixin _$QrStep {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'QrStep()';
}


}

/// @nodoc
class $QrStepCopyWith<$Res>  {
$QrStepCopyWith(QrStep _, $Res Function(QrStep) __);
}


/// Adds pattern-matching-related methods to [QrStep].
extension QrStepPatterns on QrStep {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( QrStep_Show value)?  show_,TResult Function( QrStep_EnterCheckCode value)?  enterCheckCode,TResult Function( QrStep_ShowCheckCode value)?  showCheckCode,TResult Function( QrStep_WaitingForApproval value)?  waitingForApproval,TResult Function( QrStep_SyncingSecrets value)?  syncingSecrets,TResult Function( QrStep_Done value)?  done,required TResult orElse(),}){
final _that = this;
switch (_that) {
case QrStep_Show() when show_ != null:
return show_(_that);case QrStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode(_that);case QrStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that);case QrStep_WaitingForApproval() when waitingForApproval != null:
return waitingForApproval(_that);case QrStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets(_that);case QrStep_Done() when done != null:
return done(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( QrStep_Show value)  show_,required TResult Function( QrStep_EnterCheckCode value)  enterCheckCode,required TResult Function( QrStep_ShowCheckCode value)  showCheckCode,required TResult Function( QrStep_WaitingForApproval value)  waitingForApproval,required TResult Function( QrStep_SyncingSecrets value)  syncingSecrets,required TResult Function( QrStep_Done value)  done,}){
final _that = this;
switch (_that) {
case QrStep_Show():
return show_(_that);case QrStep_EnterCheckCode():
return enterCheckCode(_that);case QrStep_ShowCheckCode():
return showCheckCode(_that);case QrStep_WaitingForApproval():
return waitingForApproval(_that);case QrStep_SyncingSecrets():
return syncingSecrets(_that);case QrStep_Done():
return done(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( QrStep_Show value)?  show_,TResult? Function( QrStep_EnterCheckCode value)?  enterCheckCode,TResult? Function( QrStep_ShowCheckCode value)?  showCheckCode,TResult? Function( QrStep_WaitingForApproval value)?  waitingForApproval,TResult? Function( QrStep_SyncingSecrets value)?  syncingSecrets,TResult? Function( QrStep_Done value)?  done,}){
final _that = this;
switch (_that) {
case QrStep_Show() when show_ != null:
return show_(_that);case QrStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode(_that);case QrStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that);case QrStep_WaitingForApproval() when waitingForApproval != null:
return waitingForApproval(_that);case QrStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets(_that);case QrStep_Done() when done != null:
return done(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( List<bool> modules,  int width)?  show_,TResult Function()?  enterCheckCode,TResult Function( int code)?  showCheckCode,TResult Function( String userCode)?  waitingForApproval,TResult Function()?  syncingSecrets,TResult Function()?  done,required TResult orElse(),}) {final _that = this;
switch (_that) {
case QrStep_Show() when show_ != null:
return show_(_that.modules,_that.width);case QrStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode();case QrStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that.code);case QrStep_WaitingForApproval() when waitingForApproval != null:
return waitingForApproval(_that.userCode);case QrStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets();case QrStep_Done() when done != null:
return done();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( List<bool> modules,  int width)  show_,required TResult Function()  enterCheckCode,required TResult Function( int code)  showCheckCode,required TResult Function( String userCode)  waitingForApproval,required TResult Function()  syncingSecrets,required TResult Function()  done,}) {final _that = this;
switch (_that) {
case QrStep_Show():
return show_(_that.modules,_that.width);case QrStep_EnterCheckCode():
return enterCheckCode();case QrStep_ShowCheckCode():
return showCheckCode(_that.code);case QrStep_WaitingForApproval():
return waitingForApproval(_that.userCode);case QrStep_SyncingSecrets():
return syncingSecrets();case QrStep_Done():
return done();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( List<bool> modules,  int width)?  show_,TResult? Function()?  enterCheckCode,TResult? Function( int code)?  showCheckCode,TResult? Function( String userCode)?  waitingForApproval,TResult? Function()?  syncingSecrets,TResult? Function()?  done,}) {final _that = this;
switch (_that) {
case QrStep_Show() when show_ != null:
return show_(_that.modules,_that.width);case QrStep_EnterCheckCode() when enterCheckCode != null:
return enterCheckCode();case QrStep_ShowCheckCode() when showCheckCode != null:
return showCheckCode(_that.code);case QrStep_WaitingForApproval() when waitingForApproval != null:
return waitingForApproval(_that.userCode);case QrStep_SyncingSecrets() when syncingSecrets != null:
return syncingSecrets();case QrStep_Done() when done != null:
return done();case _:
  return null;

}
}

}

/// @nodoc


class QrStep_Show extends QrStep {
  const QrStep_Show({required  List<bool> modules, required this.width}): _modules = modules,super._();
  

 final  List<bool> _modules;
 List<bool> get modules {
  if (_modules is EqualUnmodifiableListView) return _modules;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_modules);
}

 final  int width;

/// Create a copy of QrStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$QrStep_ShowCopyWith<QrStep_Show> get copyWith => _$QrStep_ShowCopyWithImpl<QrStep_Show>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep_Show&&const DeepCollectionEquality().equals(other.modules, _modules)&&(identical(other.width, width) || other.width == width));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_modules),width);
}

@override
String toString() {
    return 'QrStep.show_(modules: $modules, width: $width)';
}


}

/// @nodoc
abstract mixin class $QrStep_ShowCopyWith<$Res> implements $QrStepCopyWith<$Res> {
  factory $QrStep_ShowCopyWith(QrStep_Show value, $Res Function(QrStep_Show) _then) = _$QrStep_ShowCopyWithImpl;
@useResult
$Res call({
 List<bool> modules, int width
});




}
/// @nodoc
class _$QrStep_ShowCopyWithImpl<$Res>
    implements $QrStep_ShowCopyWith<$Res> {
  _$QrStep_ShowCopyWithImpl(this._self, this._then);

  final QrStep_Show _self;
  final $Res Function(QrStep_Show) _then;

/// Create a copy of QrStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? modules = null,Object? width = null,}) {
  return _then(QrStep_Show(
modules: null == modules ? _self._modules : modules // ignore: cast_nullable_to_non_nullable
as List<bool>,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class QrStep_EnterCheckCode extends QrStep {
  const QrStep_EnterCheckCode(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep_EnterCheckCode);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'QrStep.enterCheckCode()';
}


}




/// @nodoc


class QrStep_ShowCheckCode extends QrStep {
  const QrStep_ShowCheckCode({required this.code}): super._();
  

 final  int code;

/// Create a copy of QrStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$QrStep_ShowCheckCodeCopyWith<QrStep_ShowCheckCode> get copyWith => _$QrStep_ShowCheckCodeCopyWithImpl<QrStep_ShowCheckCode>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep_ShowCheckCode&&(identical(other.code, code) || other.code == code));
}


@override
int get hashCode {
    return Object.hash(runtimeType,code);
}

@override
String toString() {
    return 'QrStep.showCheckCode(code: $code)';
}


}

/// @nodoc
abstract mixin class $QrStep_ShowCheckCodeCopyWith<$Res> implements $QrStepCopyWith<$Res> {
  factory $QrStep_ShowCheckCodeCopyWith(QrStep_ShowCheckCode value, $Res Function(QrStep_ShowCheckCode) _then) = _$QrStep_ShowCheckCodeCopyWithImpl;
@useResult
$Res call({
 int code
});




}
/// @nodoc
class _$QrStep_ShowCheckCodeCopyWithImpl<$Res>
    implements $QrStep_ShowCheckCodeCopyWith<$Res> {
  _$QrStep_ShowCheckCodeCopyWithImpl(this._self, this._then);

  final QrStep_ShowCheckCode _self;
  final $Res Function(QrStep_ShowCheckCode) _then;

/// Create a copy of QrStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? code = null,}) {
  return _then(QrStep_ShowCheckCode(
code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class QrStep_WaitingForApproval extends QrStep {
  const QrStep_WaitingForApproval({required this.userCode}): super._();
  

 final  String userCode;

/// Create a copy of QrStep
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$QrStep_WaitingForApprovalCopyWith<QrStep_WaitingForApproval> get copyWith => _$QrStep_WaitingForApprovalCopyWithImpl<QrStep_WaitingForApproval>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep_WaitingForApproval&&(identical(other.userCode, userCode) || other.userCode == userCode));
}


@override
int get hashCode {
    return Object.hash(runtimeType,userCode);
}

@override
String toString() {
    return 'QrStep.waitingForApproval(userCode: $userCode)';
}


}

/// @nodoc
abstract mixin class $QrStep_WaitingForApprovalCopyWith<$Res> implements $QrStepCopyWith<$Res> {
  factory $QrStep_WaitingForApprovalCopyWith(QrStep_WaitingForApproval value, $Res Function(QrStep_WaitingForApproval) _then) = _$QrStep_WaitingForApprovalCopyWithImpl;
@useResult
$Res call({
 String userCode
});




}
/// @nodoc
class _$QrStep_WaitingForApprovalCopyWithImpl<$Res>
    implements $QrStep_WaitingForApprovalCopyWith<$Res> {
  _$QrStep_WaitingForApprovalCopyWithImpl(this._self, this._then);

  final QrStep_WaitingForApproval _self;
  final $Res Function(QrStep_WaitingForApproval) _then;

/// Create a copy of QrStep
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? userCode = null,}) {
  return _then(QrStep_WaitingForApproval(
userCode: null == userCode ? _self.userCode : userCode // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class QrStep_SyncingSecrets extends QrStep {
  const QrStep_SyncingSecrets(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep_SyncingSecrets);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'QrStep.syncingSecrets()';
}


}




/// @nodoc


class QrStep_Done extends QrStep {
  const QrStep_Done(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is QrStep_Done);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'QrStep.done()';
}


}




// dart format on

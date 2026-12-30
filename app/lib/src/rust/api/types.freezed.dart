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
mixin _$BridgeAsk {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BridgeAsk);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BridgeAsk()';
}


}

/// @nodoc
class $BridgeAskCopyWith<$Res>  {
$BridgeAskCopyWith(BridgeAsk _, $Res Function(BridgeAsk) __);
}


/// Adds pattern-matching-related methods to [BridgeAsk].
extension BridgeAskPatterns on BridgeAsk {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( BridgeAsk_Fields value)?  fields,TResult Function( BridgeAsk_Show value)?  show_,TResult Function( BridgeAsk_Cookies value)?  cookies,TResult Function( BridgeAsk_Done value)?  done,TResult Function( BridgeAsk_Unsupported value)?  unsupported,required TResult orElse(),}){
final _that = this;
switch (_that) {
case BridgeAsk_Fields() when fields != null:
return fields(_that);case BridgeAsk_Show() when show_ != null:
return show_(_that);case BridgeAsk_Cookies() when cookies != null:
return cookies(_that);case BridgeAsk_Done() when done != null:
return done(_that);case BridgeAsk_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( BridgeAsk_Fields value)  fields,required TResult Function( BridgeAsk_Show value)  show_,required TResult Function( BridgeAsk_Cookies value)  cookies,required TResult Function( BridgeAsk_Done value)  done,required TResult Function( BridgeAsk_Unsupported value)  unsupported,}){
final _that = this;
switch (_that) {
case BridgeAsk_Fields():
return fields(_that);case BridgeAsk_Show():
return show_(_that);case BridgeAsk_Cookies():
return cookies(_that);case BridgeAsk_Done():
return done(_that);case BridgeAsk_Unsupported():
return unsupported(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( BridgeAsk_Fields value)?  fields,TResult? Function( BridgeAsk_Show value)?  show_,TResult? Function( BridgeAsk_Cookies value)?  cookies,TResult? Function( BridgeAsk_Done value)?  done,TResult? Function( BridgeAsk_Unsupported value)?  unsupported,}){
final _that = this;
switch (_that) {
case BridgeAsk_Fields() when fields != null:
return fields(_that);case BridgeAsk_Show() when show_ != null:
return show_(_that);case BridgeAsk_Cookies() when cookies != null:
return cookies(_that);case BridgeAsk_Done() when done != null:
return done(_that);case BridgeAsk_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( List<BridgeField> fields)?  fields,TResult Function( String kind,  String data,  String imageUrl,  List<bool> modules,  int width)?  show_,TResult Function( String url,  String script,  List<BridgeField> fields,  BridgePage page)?  cookies,TResult Function( String loginId)?  done,TResult Function( String kind)?  unsupported,required TResult orElse(),}) {final _that = this;
switch (_that) {
case BridgeAsk_Fields() when fields != null:
return fields(_that.fields);case BridgeAsk_Show() when show_ != null:
return show_(_that.kind,_that.data,_that.imageUrl,_that.modules,_that.width);case BridgeAsk_Cookies() when cookies != null:
return cookies(_that.url,_that.script,_that.fields,_that.page);case BridgeAsk_Done() when done != null:
return done(_that.loginId);case BridgeAsk_Unsupported() when unsupported != null:
return unsupported(_that.kind);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( List<BridgeField> fields)  fields,required TResult Function( String kind,  String data,  String imageUrl,  List<bool> modules,  int width)  show_,required TResult Function( String url,  String script,  List<BridgeField> fields,  BridgePage page)  cookies,required TResult Function( String loginId)  done,required TResult Function( String kind)  unsupported,}) {final _that = this;
switch (_that) {
case BridgeAsk_Fields():
return fields(_that.fields);case BridgeAsk_Show():
return show_(_that.kind,_that.data,_that.imageUrl,_that.modules,_that.width);case BridgeAsk_Cookies():
return cookies(_that.url,_that.script,_that.fields,_that.page);case BridgeAsk_Done():
return done(_that.loginId);case BridgeAsk_Unsupported():
return unsupported(_that.kind);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( List<BridgeField> fields)?  fields,TResult? Function( String kind,  String data,  String imageUrl,  List<bool> modules,  int width)?  show_,TResult? Function( String url,  String script,  List<BridgeField> fields,  BridgePage page)?  cookies,TResult? Function( String loginId)?  done,TResult? Function( String kind)?  unsupported,}) {final _that = this;
switch (_that) {
case BridgeAsk_Fields() when fields != null:
return fields(_that.fields);case BridgeAsk_Show() when show_ != null:
return show_(_that.kind,_that.data,_that.imageUrl,_that.modules,_that.width);case BridgeAsk_Cookies() when cookies != null:
return cookies(_that.url,_that.script,_that.fields,_that.page);case BridgeAsk_Done() when done != null:
return done(_that.loginId);case BridgeAsk_Unsupported() when unsupported != null:
return unsupported(_that.kind);case _:
  return null;

}
}

}

/// @nodoc


class BridgeAsk_Fields extends BridgeAsk {
  const BridgeAsk_Fields({required  List<BridgeField> fields}): _fields = fields,super._();
  

 final  List<BridgeField> _fields;
 List<BridgeField> get fields {
  if (_fields is EqualUnmodifiableListView) return _fields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fields);
}


/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BridgeAsk_FieldsCopyWith<BridgeAsk_Fields> get copyWith => _$BridgeAsk_FieldsCopyWithImpl<BridgeAsk_Fields>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BridgeAsk_Fields&&const DeepCollectionEquality().equals(other.fields, _fields));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_fields));
}

@override
String toString() {
    return 'BridgeAsk.fields(fields: $fields)';
}


}

/// @nodoc
abstract mixin class $BridgeAsk_FieldsCopyWith<$Res> implements $BridgeAskCopyWith<$Res> {
  factory $BridgeAsk_FieldsCopyWith(BridgeAsk_Fields value, $Res Function(BridgeAsk_Fields) _then) = _$BridgeAsk_FieldsCopyWithImpl;
@useResult
$Res call({
 List<BridgeField> fields
});




}
/// @nodoc
class _$BridgeAsk_FieldsCopyWithImpl<$Res>
    implements $BridgeAsk_FieldsCopyWith<$Res> {
  _$BridgeAsk_FieldsCopyWithImpl(this._self, this._then);

  final BridgeAsk_Fields _self;
  final $Res Function(BridgeAsk_Fields) _then;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fields = null,}) {
  return _then(BridgeAsk_Fields(
fields: null == fields ? _self._fields : fields // ignore: cast_nullable_to_non_nullable
as List<BridgeField>,
  ));
}


}

/// @nodoc


class BridgeAsk_Show extends BridgeAsk {
  const BridgeAsk_Show({required this.kind, required this.data, required this.imageUrl, required  List<bool> modules, required this.width}): _modules = modules,super._();
  

 final  String kind;
 final  String data;
 final  String imageUrl;
 final  List<bool> _modules;
 List<bool> get modules {
  if (_modules is EqualUnmodifiableListView) return _modules;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_modules);
}

 final  int width;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BridgeAsk_ShowCopyWith<BridgeAsk_Show> get copyWith => _$BridgeAsk_ShowCopyWithImpl<BridgeAsk_Show>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BridgeAsk_Show&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.data, data) || other.data == data)&&(identical(other.imageUrl, imageUrl) || other.imageUrl == imageUrl)&&const DeepCollectionEquality().equals(other.modules, _modules)&&(identical(other.width, width) || other.width == width));
}


@override
int get hashCode {
    return Object.hash(runtimeType,kind,data,imageUrl,const DeepCollectionEquality().hash(_modules),width);
}

@override
String toString() {
    return 'BridgeAsk.show_(kind: $kind, data: $data, imageUrl: $imageUrl, modules: $modules, width: $width)';
}


}

/// @nodoc
abstract mixin class $BridgeAsk_ShowCopyWith<$Res> implements $BridgeAskCopyWith<$Res> {
  factory $BridgeAsk_ShowCopyWith(BridgeAsk_Show value, $Res Function(BridgeAsk_Show) _then) = _$BridgeAsk_ShowCopyWithImpl;
@useResult
$Res call({
 String kind, String data, String imageUrl, List<bool> modules, int width
});




}
/// @nodoc
class _$BridgeAsk_ShowCopyWithImpl<$Res>
    implements $BridgeAsk_ShowCopyWith<$Res> {
  _$BridgeAsk_ShowCopyWithImpl(this._self, this._then);

  final BridgeAsk_Show _self;
  final $Res Function(BridgeAsk_Show) _then;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? data = null,Object? imageUrl = null,Object? modules = null,Object? width = null,}) {
  return _then(BridgeAsk_Show(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,data: null == data ? _self.data : data // ignore: cast_nullable_to_non_nullable
as String,imageUrl: null == imageUrl ? _self.imageUrl : imageUrl // ignore: cast_nullable_to_non_nullable
as String,modules: null == modules ? _self._modules : modules // ignore: cast_nullable_to_non_nullable
as List<bool>,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class BridgeAsk_Cookies extends BridgeAsk {
  const BridgeAsk_Cookies({required this.url, required this.script, required  List<BridgeField> fields, required this.page}): _fields = fields,super._();
  

 final  String url;
 final  String script;
 final  List<BridgeField> _fields;
 List<BridgeField> get fields {
  if (_fields is EqualUnmodifiableListView) return _fields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fields);
}

 final  BridgePage page;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BridgeAsk_CookiesCopyWith<BridgeAsk_Cookies> get copyWith => _$BridgeAsk_CookiesCopyWithImpl<BridgeAsk_Cookies>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BridgeAsk_Cookies&&(identical(other.url, url) || other.url == url)&&(identical(other.script, script) || other.script == script)&&const DeepCollectionEquality().equals(other.fields, _fields)&&(identical(other.page, page) || other.page == page));
}


@override
int get hashCode {
    return Object.hash(runtimeType,url,script,const DeepCollectionEquality().hash(_fields),page);
}

@override
String toString() {
    return 'BridgeAsk.cookies(url: $url, script: $script, fields: $fields, page: $page)';
}


}

/// @nodoc
abstract mixin class $BridgeAsk_CookiesCopyWith<$Res> implements $BridgeAskCopyWith<$Res> {
  factory $BridgeAsk_CookiesCopyWith(BridgeAsk_Cookies value, $Res Function(BridgeAsk_Cookies) _then) = _$BridgeAsk_CookiesCopyWithImpl;
@useResult
$Res call({
 String url, String script, List<BridgeField> fields, BridgePage page
});




}
/// @nodoc
class _$BridgeAsk_CookiesCopyWithImpl<$Res>
    implements $BridgeAsk_CookiesCopyWith<$Res> {
  _$BridgeAsk_CookiesCopyWithImpl(this._self, this._then);

  final BridgeAsk_Cookies _self;
  final $Res Function(BridgeAsk_Cookies) _then;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? url = null,Object? script = null,Object? fields = null,Object? page = null,}) {
  return _then(BridgeAsk_Cookies(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,script: null == script ? _self.script : script // ignore: cast_nullable_to_non_nullable
as String,fields: null == fields ? _self._fields : fields // ignore: cast_nullable_to_non_nullable
as List<BridgeField>,page: null == page ? _self.page : page // ignore: cast_nullable_to_non_nullable
as BridgePage,
  ));
}


}

/// @nodoc


class BridgeAsk_Done extends BridgeAsk {
  const BridgeAsk_Done({required this.loginId}): super._();
  

 final  String loginId;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BridgeAsk_DoneCopyWith<BridgeAsk_Done> get copyWith => _$BridgeAsk_DoneCopyWithImpl<BridgeAsk_Done>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BridgeAsk_Done&&(identical(other.loginId, loginId) || other.loginId == loginId));
}


@override
int get hashCode {
    return Object.hash(runtimeType,loginId);
}

@override
String toString() {
    return 'BridgeAsk.done(loginId: $loginId)';
}


}

/// @nodoc
abstract mixin class $BridgeAsk_DoneCopyWith<$Res> implements $BridgeAskCopyWith<$Res> {
  factory $BridgeAsk_DoneCopyWith(BridgeAsk_Done value, $Res Function(BridgeAsk_Done) _then) = _$BridgeAsk_DoneCopyWithImpl;
@useResult
$Res call({
 String loginId
});




}
/// @nodoc
class _$BridgeAsk_DoneCopyWithImpl<$Res>
    implements $BridgeAsk_DoneCopyWith<$Res> {
  _$BridgeAsk_DoneCopyWithImpl(this._self, this._then);

  final BridgeAsk_Done _self;
  final $Res Function(BridgeAsk_Done) _then;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? loginId = null,}) {
  return _then(BridgeAsk_Done(
loginId: null == loginId ? _self.loginId : loginId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class BridgeAsk_Unsupported extends BridgeAsk {
  const BridgeAsk_Unsupported({required this.kind}): super._();
  

 final  String kind;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BridgeAsk_UnsupportedCopyWith<BridgeAsk_Unsupported> get copyWith => _$BridgeAsk_UnsupportedCopyWithImpl<BridgeAsk_Unsupported>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BridgeAsk_Unsupported&&(identical(other.kind, kind) || other.kind == kind));
}


@override
int get hashCode {
    return Object.hash(runtimeType,kind);
}

@override
String toString() {
    return 'BridgeAsk.unsupported(kind: $kind)';
}


}

/// @nodoc
abstract mixin class $BridgeAsk_UnsupportedCopyWith<$Res> implements $BridgeAskCopyWith<$Res> {
  factory $BridgeAsk_UnsupportedCopyWith(BridgeAsk_Unsupported value, $Res Function(BridgeAsk_Unsupported) _then) = _$BridgeAsk_UnsupportedCopyWithImpl;
@useResult
$Res call({
 String kind
});




}
/// @nodoc
class _$BridgeAsk_UnsupportedCopyWithImpl<$Res>
    implements $BridgeAsk_UnsupportedCopyWith<$Res> {
  _$BridgeAsk_UnsupportedCopyWithImpl(this._self, this._then);

  final BridgeAsk_Unsupported _self;
  final $Res Function(BridgeAsk_Unsupported) _then;

/// Create a copy of BridgeAsk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? kind = null,}) {
  return _then(BridgeAsk_Unsupported(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$IdentityResetAuth {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityResetAuth);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'IdentityResetAuth()';
}


}

/// @nodoc
class $IdentityResetAuthCopyWith<$Res>  {
$IdentityResetAuthCopyWith(IdentityResetAuth _, $Res Function(IdentityResetAuth) __);
}


/// Adds pattern-matching-related methods to [IdentityResetAuth].
extension IdentityResetAuthPatterns on IdentityResetAuth {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( IdentityResetAuth_None value)?  none,TResult Function( IdentityResetAuth_Password value)?  password,TResult Function( IdentityResetAuth_Browser value)?  browser,TResult Function( IdentityResetAuth_Unsupported value)?  unsupported,required TResult orElse(),}){
final _that = this;
switch (_that) {
case IdentityResetAuth_None() when none != null:
return none(_that);case IdentityResetAuth_Password() when password != null:
return password(_that);case IdentityResetAuth_Browser() when browser != null:
return browser(_that);case IdentityResetAuth_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( IdentityResetAuth_None value)  none,required TResult Function( IdentityResetAuth_Password value)  password,required TResult Function( IdentityResetAuth_Browser value)  browser,required TResult Function( IdentityResetAuth_Unsupported value)  unsupported,}){
final _that = this;
switch (_that) {
case IdentityResetAuth_None():
return none(_that);case IdentityResetAuth_Password():
return password(_that);case IdentityResetAuth_Browser():
return browser(_that);case IdentityResetAuth_Unsupported():
return unsupported(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( IdentityResetAuth_None value)?  none,TResult? Function( IdentityResetAuth_Password value)?  password,TResult? Function( IdentityResetAuth_Browser value)?  browser,TResult? Function( IdentityResetAuth_Unsupported value)?  unsupported,}){
final _that = this;
switch (_that) {
case IdentityResetAuth_None() when none != null:
return none(_that);case IdentityResetAuth_Password() when password != null:
return password(_that);case IdentityResetAuth_Browser() when browser != null:
return browser(_that);case IdentityResetAuth_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  none,TResult Function()?  password,TResult Function( String url)?  browser,TResult Function()?  unsupported,required TResult orElse(),}) {final _that = this;
switch (_that) {
case IdentityResetAuth_None() when none != null:
return none();case IdentityResetAuth_Password() when password != null:
return password();case IdentityResetAuth_Browser() when browser != null:
return browser(_that.url);case IdentityResetAuth_Unsupported() when unsupported != null:
return unsupported();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  none,required TResult Function()  password,required TResult Function( String url)  browser,required TResult Function()  unsupported,}) {final _that = this;
switch (_that) {
case IdentityResetAuth_None():
return none();case IdentityResetAuth_Password():
return password();case IdentityResetAuth_Browser():
return browser(_that.url);case IdentityResetAuth_Unsupported():
return unsupported();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  none,TResult? Function()?  password,TResult? Function( String url)?  browser,TResult? Function()?  unsupported,}) {final _that = this;
switch (_that) {
case IdentityResetAuth_None() when none != null:
return none();case IdentityResetAuth_Password() when password != null:
return password();case IdentityResetAuth_Browser() when browser != null:
return browser(_that.url);case IdentityResetAuth_Unsupported() when unsupported != null:
return unsupported();case _:
  return null;

}
}

}

/// @nodoc


class IdentityResetAuth_None extends IdentityResetAuth {
  const IdentityResetAuth_None(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityResetAuth_None);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'IdentityResetAuth.none()';
}


}




/// @nodoc


class IdentityResetAuth_Password extends IdentityResetAuth {
  const IdentityResetAuth_Password(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityResetAuth_Password);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'IdentityResetAuth.password()';
}


}




/// @nodoc


class IdentityResetAuth_Browser extends IdentityResetAuth {
  const IdentityResetAuth_Browser({required this.url}): super._();
  

 final  String url;

/// Create a copy of IdentityResetAuth
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$IdentityResetAuth_BrowserCopyWith<IdentityResetAuth_Browser> get copyWith => _$IdentityResetAuth_BrowserCopyWithImpl<IdentityResetAuth_Browser>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityResetAuth_Browser&&(identical(other.url, url) || other.url == url));
}


@override
int get hashCode {
    return Object.hash(runtimeType,url);
}

@override
String toString() {
    return 'IdentityResetAuth.browser(url: $url)';
}


}

/// @nodoc
abstract mixin class $IdentityResetAuth_BrowserCopyWith<$Res> implements $IdentityResetAuthCopyWith<$Res> {
  factory $IdentityResetAuth_BrowserCopyWith(IdentityResetAuth_Browser value, $Res Function(IdentityResetAuth_Browser) _then) = _$IdentityResetAuth_BrowserCopyWithImpl;
@useResult
$Res call({
 String url
});




}
/// @nodoc
class _$IdentityResetAuth_BrowserCopyWithImpl<$Res>
    implements $IdentityResetAuth_BrowserCopyWith<$Res> {
  _$IdentityResetAuth_BrowserCopyWithImpl(this._self, this._then);

  final IdentityResetAuth_Browser _self;
  final $Res Function(IdentityResetAuth_Browser) _then;

/// Create a copy of IdentityResetAuth
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? url = null,}) {
  return _then(IdentityResetAuth_Browser(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class IdentityResetAuth_Unsupported extends IdentityResetAuth {
  const IdentityResetAuth_Unsupported(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityResetAuth_Unsupported);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'IdentityResetAuth.unsupported()';
}


}




/// @nodoc
mixin _$ProfileEdit {

 Object? get field0;



@override
bool operator ==(Object other) {
  final _this = this as ProfileEdit;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit&&const DeepCollectionEquality().equals(other.field0, _this.field0));
}


@override
int get hashCode {
  final _this = this as ProfileEdit;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.field0));
}

@override
String toString() {
  final _this = this as ProfileEdit;
  return 'ProfileEdit(field0: ${_this.field0})';
}


}

/// @nodoc
class $ProfileEditCopyWith<$Res>  {
$ProfileEditCopyWith(ProfileEdit _, $Res Function(ProfileEdit) __);
}


/// Adds pattern-matching-related methods to [ProfileEdit].
extension ProfileEditPatterns on ProfileEdit {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ProfileEdit_DisplayName value)?  displayName,TResult Function( ProfileEdit_Pronouns value)?  pronouns,TResult Function( ProfileEdit_Bio value)?  bio,TResult Function( ProfileEdit_AccentColor value)?  accentColor,TResult Function( ProfileEdit_ThemeColors value)?  themeColors,TResult Function( ProfileEdit_AvatarDecoration value)?  avatarDecoration,TResult Function( ProfileEdit_Nameplate value)?  nameplate,TResult Function( ProfileEdit_ProfileEffect value)?  profileEffect,TResult Function( ProfileEdit_NameColor value)?  nameColor,TResult Function( ProfileEdit_Status value)?  status,TResult Function( ProfileEdit_ShareTimeZone value)?  shareTimeZone,TResult Function( ProfileEdit_Links value)?  links,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ProfileEdit_DisplayName() when displayName != null:
return displayName(_that);case ProfileEdit_Pronouns() when pronouns != null:
return pronouns(_that);case ProfileEdit_Bio() when bio != null:
return bio(_that);case ProfileEdit_AccentColor() when accentColor != null:
return accentColor(_that);case ProfileEdit_ThemeColors() when themeColors != null:
return themeColors(_that);case ProfileEdit_AvatarDecoration() when avatarDecoration != null:
return avatarDecoration(_that);case ProfileEdit_Nameplate() when nameplate != null:
return nameplate(_that);case ProfileEdit_ProfileEffect() when profileEffect != null:
return profileEffect(_that);case ProfileEdit_NameColor() when nameColor != null:
return nameColor(_that);case ProfileEdit_Status() when status != null:
return status(_that);case ProfileEdit_ShareTimeZone() when shareTimeZone != null:
return shareTimeZone(_that);case ProfileEdit_Links() when links != null:
return links(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ProfileEdit_DisplayName value)  displayName,required TResult Function( ProfileEdit_Pronouns value)  pronouns,required TResult Function( ProfileEdit_Bio value)  bio,required TResult Function( ProfileEdit_AccentColor value)  accentColor,required TResult Function( ProfileEdit_ThemeColors value)  themeColors,required TResult Function( ProfileEdit_AvatarDecoration value)  avatarDecoration,required TResult Function( ProfileEdit_Nameplate value)  nameplate,required TResult Function( ProfileEdit_ProfileEffect value)  profileEffect,required TResult Function( ProfileEdit_NameColor value)  nameColor,required TResult Function( ProfileEdit_Status value)  status,required TResult Function( ProfileEdit_ShareTimeZone value)  shareTimeZone,required TResult Function( ProfileEdit_Links value)  links,}){
final _that = this;
switch (_that) {
case ProfileEdit_DisplayName():
return displayName(_that);case ProfileEdit_Pronouns():
return pronouns(_that);case ProfileEdit_Bio():
return bio(_that);case ProfileEdit_AccentColor():
return accentColor(_that);case ProfileEdit_ThemeColors():
return themeColors(_that);case ProfileEdit_AvatarDecoration():
return avatarDecoration(_that);case ProfileEdit_Nameplate():
return nameplate(_that);case ProfileEdit_ProfileEffect():
return profileEffect(_that);case ProfileEdit_NameColor():
return nameColor(_that);case ProfileEdit_Status():
return status(_that);case ProfileEdit_ShareTimeZone():
return shareTimeZone(_that);case ProfileEdit_Links():
return links(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ProfileEdit_DisplayName value)?  displayName,TResult? Function( ProfileEdit_Pronouns value)?  pronouns,TResult? Function( ProfileEdit_Bio value)?  bio,TResult? Function( ProfileEdit_AccentColor value)?  accentColor,TResult? Function( ProfileEdit_ThemeColors value)?  themeColors,TResult? Function( ProfileEdit_AvatarDecoration value)?  avatarDecoration,TResult? Function( ProfileEdit_Nameplate value)?  nameplate,TResult? Function( ProfileEdit_ProfileEffect value)?  profileEffect,TResult? Function( ProfileEdit_NameColor value)?  nameColor,TResult? Function( ProfileEdit_Status value)?  status,TResult? Function( ProfileEdit_ShareTimeZone value)?  shareTimeZone,TResult? Function( ProfileEdit_Links value)?  links,}){
final _that = this;
switch (_that) {
case ProfileEdit_DisplayName() when displayName != null:
return displayName(_that);case ProfileEdit_Pronouns() when pronouns != null:
return pronouns(_that);case ProfileEdit_Bio() when bio != null:
return bio(_that);case ProfileEdit_AccentColor() when accentColor != null:
return accentColor(_that);case ProfileEdit_ThemeColors() when themeColors != null:
return themeColors(_that);case ProfileEdit_AvatarDecoration() when avatarDecoration != null:
return avatarDecoration(_that);case ProfileEdit_Nameplate() when nameplate != null:
return nameplate(_that);case ProfileEdit_ProfileEffect() when profileEffect != null:
return profileEffect(_that);case ProfileEdit_NameColor() when nameColor != null:
return nameColor(_that);case ProfileEdit_Status() when status != null:
return status(_that);case ProfileEdit_ShareTimeZone() when shareTimeZone != null:
return shareTimeZone(_that);case ProfileEdit_Links() when links != null:
return links(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String? field0)?  displayName,TResult Function( String? field0)?  pronouns,TResult Function( String? field0)?  bio,TResult Function( String? field0)?  accentColor,TResult Function( List<String> field0)?  themeColors,TResult Function( String? field0)?  avatarDecoration,TResult Function( String? field0)?  nameplate,TResult Function( String? field0)?  profileEffect,TResult Function( NameColor? field0)?  nameColor,TResult Function( UserStatus? field0)?  status,TResult Function( bool field0)?  shareTimeZone,TResult Function( List<LinkedAccount> field0)?  links,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ProfileEdit_DisplayName() when displayName != null:
return displayName(_that.field0);case ProfileEdit_Pronouns() when pronouns != null:
return pronouns(_that.field0);case ProfileEdit_Bio() when bio != null:
return bio(_that.field0);case ProfileEdit_AccentColor() when accentColor != null:
return accentColor(_that.field0);case ProfileEdit_ThemeColors() when themeColors != null:
return themeColors(_that.field0);case ProfileEdit_AvatarDecoration() when avatarDecoration != null:
return avatarDecoration(_that.field0);case ProfileEdit_Nameplate() when nameplate != null:
return nameplate(_that.field0);case ProfileEdit_ProfileEffect() when profileEffect != null:
return profileEffect(_that.field0);case ProfileEdit_NameColor() when nameColor != null:
return nameColor(_that.field0);case ProfileEdit_Status() when status != null:
return status(_that.field0);case ProfileEdit_ShareTimeZone() when shareTimeZone != null:
return shareTimeZone(_that.field0);case ProfileEdit_Links() when links != null:
return links(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String? field0)  displayName,required TResult Function( String? field0)  pronouns,required TResult Function( String? field0)  bio,required TResult Function( String? field0)  accentColor,required TResult Function( List<String> field0)  themeColors,required TResult Function( String? field0)  avatarDecoration,required TResult Function( String? field0)  nameplate,required TResult Function( String? field0)  profileEffect,required TResult Function( NameColor? field0)  nameColor,required TResult Function( UserStatus? field0)  status,required TResult Function( bool field0)  shareTimeZone,required TResult Function( List<LinkedAccount> field0)  links,}) {final _that = this;
switch (_that) {
case ProfileEdit_DisplayName():
return displayName(_that.field0);case ProfileEdit_Pronouns():
return pronouns(_that.field0);case ProfileEdit_Bio():
return bio(_that.field0);case ProfileEdit_AccentColor():
return accentColor(_that.field0);case ProfileEdit_ThemeColors():
return themeColors(_that.field0);case ProfileEdit_AvatarDecoration():
return avatarDecoration(_that.field0);case ProfileEdit_Nameplate():
return nameplate(_that.field0);case ProfileEdit_ProfileEffect():
return profileEffect(_that.field0);case ProfileEdit_NameColor():
return nameColor(_that.field0);case ProfileEdit_Status():
return status(_that.field0);case ProfileEdit_ShareTimeZone():
return shareTimeZone(_that.field0);case ProfileEdit_Links():
return links(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String? field0)?  displayName,TResult? Function( String? field0)?  pronouns,TResult? Function( String? field0)?  bio,TResult? Function( String? field0)?  accentColor,TResult? Function( List<String> field0)?  themeColors,TResult? Function( String? field0)?  avatarDecoration,TResult? Function( String? field0)?  nameplate,TResult? Function( String? field0)?  profileEffect,TResult? Function( NameColor? field0)?  nameColor,TResult? Function( UserStatus? field0)?  status,TResult? Function( bool field0)?  shareTimeZone,TResult? Function( List<LinkedAccount> field0)?  links,}) {final _that = this;
switch (_that) {
case ProfileEdit_DisplayName() when displayName != null:
return displayName(_that.field0);case ProfileEdit_Pronouns() when pronouns != null:
return pronouns(_that.field0);case ProfileEdit_Bio() when bio != null:
return bio(_that.field0);case ProfileEdit_AccentColor() when accentColor != null:
return accentColor(_that.field0);case ProfileEdit_ThemeColors() when themeColors != null:
return themeColors(_that.field0);case ProfileEdit_AvatarDecoration() when avatarDecoration != null:
return avatarDecoration(_that.field0);case ProfileEdit_Nameplate() when nameplate != null:
return nameplate(_that.field0);case ProfileEdit_ProfileEffect() when profileEffect != null:
return profileEffect(_that.field0);case ProfileEdit_NameColor() when nameColor != null:
return nameColor(_that.field0);case ProfileEdit_Status() when status != null:
return status(_that.field0);case ProfileEdit_ShareTimeZone() when shareTimeZone != null:
return shareTimeZone(_that.field0);case ProfileEdit_Links() when links != null:
return links(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class ProfileEdit_DisplayName extends ProfileEdit {
  const ProfileEdit_DisplayName([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_DisplayNameCopyWith<ProfileEdit_DisplayName> get copyWith => _$ProfileEdit_DisplayNameCopyWithImpl<ProfileEdit_DisplayName>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_DisplayName&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.displayName(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_DisplayNameCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_DisplayNameCopyWith(ProfileEdit_DisplayName value, $Res Function(ProfileEdit_DisplayName) _then) = _$ProfileEdit_DisplayNameCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_DisplayNameCopyWithImpl<$Res>
    implements $ProfileEdit_DisplayNameCopyWith<$Res> {
  _$ProfileEdit_DisplayNameCopyWithImpl(this._self, this._then);

  final ProfileEdit_DisplayName _self;
  final $Res Function(ProfileEdit_DisplayName) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_DisplayName(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_Pronouns extends ProfileEdit {
  const ProfileEdit_Pronouns([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_PronounsCopyWith<ProfileEdit_Pronouns> get copyWith => _$ProfileEdit_PronounsCopyWithImpl<ProfileEdit_Pronouns>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_Pronouns&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.pronouns(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_PronounsCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_PronounsCopyWith(ProfileEdit_Pronouns value, $Res Function(ProfileEdit_Pronouns) _then) = _$ProfileEdit_PronounsCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_PronounsCopyWithImpl<$Res>
    implements $ProfileEdit_PronounsCopyWith<$Res> {
  _$ProfileEdit_PronounsCopyWithImpl(this._self, this._then);

  final ProfileEdit_Pronouns _self;
  final $Res Function(ProfileEdit_Pronouns) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_Pronouns(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_Bio extends ProfileEdit {
  const ProfileEdit_Bio([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_BioCopyWith<ProfileEdit_Bio> get copyWith => _$ProfileEdit_BioCopyWithImpl<ProfileEdit_Bio>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_Bio&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.bio(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_BioCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_BioCopyWith(ProfileEdit_Bio value, $Res Function(ProfileEdit_Bio) _then) = _$ProfileEdit_BioCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_BioCopyWithImpl<$Res>
    implements $ProfileEdit_BioCopyWith<$Res> {
  _$ProfileEdit_BioCopyWithImpl(this._self, this._then);

  final ProfileEdit_Bio _self;
  final $Res Function(ProfileEdit_Bio) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_Bio(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_AccentColor extends ProfileEdit {
  const ProfileEdit_AccentColor([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_AccentColorCopyWith<ProfileEdit_AccentColor> get copyWith => _$ProfileEdit_AccentColorCopyWithImpl<ProfileEdit_AccentColor>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_AccentColor&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.accentColor(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_AccentColorCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_AccentColorCopyWith(ProfileEdit_AccentColor value, $Res Function(ProfileEdit_AccentColor) _then) = _$ProfileEdit_AccentColorCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_AccentColorCopyWithImpl<$Res>
    implements $ProfileEdit_AccentColorCopyWith<$Res> {
  _$ProfileEdit_AccentColorCopyWithImpl(this._self, this._then);

  final ProfileEdit_AccentColor _self;
  final $Res Function(ProfileEdit_AccentColor) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_AccentColor(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_ThemeColors extends ProfileEdit {
  const ProfileEdit_ThemeColors( List<String> field0): _field0 = field0,super._();
  

 final  List<String> _field0;
@override List<String> get field0 {
  if (_field0 is EqualUnmodifiableListView) return _field0;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_field0);
}


/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_ThemeColorsCopyWith<ProfileEdit_ThemeColors> get copyWith => _$ProfileEdit_ThemeColorsCopyWithImpl<ProfileEdit_ThemeColors>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_ThemeColors&&const DeepCollectionEquality().equals(other.field0, _field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_field0));
}

@override
String toString() {
    return 'ProfileEdit.themeColors(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_ThemeColorsCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_ThemeColorsCopyWith(ProfileEdit_ThemeColors value, $Res Function(ProfileEdit_ThemeColors) _then) = _$ProfileEdit_ThemeColorsCopyWithImpl;
@useResult
$Res call({
 List<String> field0
});




}
/// @nodoc
class _$ProfileEdit_ThemeColorsCopyWithImpl<$Res>
    implements $ProfileEdit_ThemeColorsCopyWith<$Res> {
  _$ProfileEdit_ThemeColorsCopyWithImpl(this._self, this._then);

  final ProfileEdit_ThemeColors _self;
  final $Res Function(ProfileEdit_ThemeColors) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(ProfileEdit_ThemeColors(
null == field0 ? _self._field0 : field0 // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

/// @nodoc


class ProfileEdit_AvatarDecoration extends ProfileEdit {
  const ProfileEdit_AvatarDecoration([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_AvatarDecorationCopyWith<ProfileEdit_AvatarDecoration> get copyWith => _$ProfileEdit_AvatarDecorationCopyWithImpl<ProfileEdit_AvatarDecoration>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_AvatarDecoration&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.avatarDecoration(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_AvatarDecorationCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_AvatarDecorationCopyWith(ProfileEdit_AvatarDecoration value, $Res Function(ProfileEdit_AvatarDecoration) _then) = _$ProfileEdit_AvatarDecorationCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_AvatarDecorationCopyWithImpl<$Res>
    implements $ProfileEdit_AvatarDecorationCopyWith<$Res> {
  _$ProfileEdit_AvatarDecorationCopyWithImpl(this._self, this._then);

  final ProfileEdit_AvatarDecoration _self;
  final $Res Function(ProfileEdit_AvatarDecoration) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_AvatarDecoration(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_Nameplate extends ProfileEdit {
  const ProfileEdit_Nameplate([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_NameplateCopyWith<ProfileEdit_Nameplate> get copyWith => _$ProfileEdit_NameplateCopyWithImpl<ProfileEdit_Nameplate>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_Nameplate&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.nameplate(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_NameplateCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_NameplateCopyWith(ProfileEdit_Nameplate value, $Res Function(ProfileEdit_Nameplate) _then) = _$ProfileEdit_NameplateCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_NameplateCopyWithImpl<$Res>
    implements $ProfileEdit_NameplateCopyWith<$Res> {
  _$ProfileEdit_NameplateCopyWithImpl(this._self, this._then);

  final ProfileEdit_Nameplate _self;
  final $Res Function(ProfileEdit_Nameplate) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_Nameplate(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_ProfileEffect extends ProfileEdit {
  const ProfileEdit_ProfileEffect([this.field0]): super._();
  

@override final  String? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_ProfileEffectCopyWith<ProfileEdit_ProfileEffect> get copyWith => _$ProfileEdit_ProfileEffectCopyWithImpl<ProfileEdit_ProfileEffect>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_ProfileEffect&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.profileEffect(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_ProfileEffectCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_ProfileEffectCopyWith(ProfileEdit_ProfileEffect value, $Res Function(ProfileEdit_ProfileEffect) _then) = _$ProfileEdit_ProfileEffectCopyWithImpl;
@useResult
$Res call({
 String? field0
});




}
/// @nodoc
class _$ProfileEdit_ProfileEffectCopyWithImpl<$Res>
    implements $ProfileEdit_ProfileEffectCopyWith<$Res> {
  _$ProfileEdit_ProfileEffectCopyWithImpl(this._self, this._then);

  final ProfileEdit_ProfileEffect _self;
  final $Res Function(ProfileEdit_ProfileEffect) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_ProfileEffect(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class ProfileEdit_NameColor extends ProfileEdit {
  const ProfileEdit_NameColor([this.field0]): super._();
  

@override final  NameColor? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_NameColorCopyWith<ProfileEdit_NameColor> get copyWith => _$ProfileEdit_NameColorCopyWithImpl<ProfileEdit_NameColor>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_NameColor&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.nameColor(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_NameColorCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_NameColorCopyWith(ProfileEdit_NameColor value, $Res Function(ProfileEdit_NameColor) _then) = _$ProfileEdit_NameColorCopyWithImpl;
@useResult
$Res call({
 NameColor? field0
});




}
/// @nodoc
class _$ProfileEdit_NameColorCopyWithImpl<$Res>
    implements $ProfileEdit_NameColorCopyWith<$Res> {
  _$ProfileEdit_NameColorCopyWithImpl(this._self, this._then);

  final ProfileEdit_NameColor _self;
  final $Res Function(ProfileEdit_NameColor) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_NameColor(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as NameColor?,
  ));
}


}

/// @nodoc


class ProfileEdit_Status extends ProfileEdit {
  const ProfileEdit_Status([this.field0]): super._();
  

@override final  UserStatus? field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_StatusCopyWith<ProfileEdit_Status> get copyWith => _$ProfileEdit_StatusCopyWithImpl<ProfileEdit_Status>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_Status&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.status(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_StatusCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_StatusCopyWith(ProfileEdit_Status value, $Res Function(ProfileEdit_Status) _then) = _$ProfileEdit_StatusCopyWithImpl;
@useResult
$Res call({
 UserStatus? field0
});




}
/// @nodoc
class _$ProfileEdit_StatusCopyWithImpl<$Res>
    implements $ProfileEdit_StatusCopyWith<$Res> {
  _$ProfileEdit_StatusCopyWithImpl(this._self, this._then);

  final ProfileEdit_Status _self;
  final $Res Function(ProfileEdit_Status) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = freezed,}) {
  return _then(ProfileEdit_Status(
freezed == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as UserStatus?,
  ));
}


}

/// @nodoc


class ProfileEdit_ShareTimeZone extends ProfileEdit {
  const ProfileEdit_ShareTimeZone(this.field0): super._();
  

@override final  bool field0;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_ShareTimeZoneCopyWith<ProfileEdit_ShareTimeZone> get copyWith => _$ProfileEdit_ShareTimeZoneCopyWithImpl<ProfileEdit_ShareTimeZone>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_ShareTimeZone&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ProfileEdit.shareTimeZone(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_ShareTimeZoneCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_ShareTimeZoneCopyWith(ProfileEdit_ShareTimeZone value, $Res Function(ProfileEdit_ShareTimeZone) _then) = _$ProfileEdit_ShareTimeZoneCopyWithImpl;
@useResult
$Res call({
 bool field0
});




}
/// @nodoc
class _$ProfileEdit_ShareTimeZoneCopyWithImpl<$Res>
    implements $ProfileEdit_ShareTimeZoneCopyWith<$Res> {
  _$ProfileEdit_ShareTimeZoneCopyWithImpl(this._self, this._then);

  final ProfileEdit_ShareTimeZone _self;
  final $Res Function(ProfileEdit_ShareTimeZone) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(ProfileEdit_ShareTimeZone(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class ProfileEdit_Links extends ProfileEdit {
  const ProfileEdit_Links( List<LinkedAccount> field0): _field0 = field0,super._();
  

 final  List<LinkedAccount> _field0;
@override List<LinkedAccount> get field0 {
  if (_field0 is EqualUnmodifiableListView) return _field0;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_field0);
}


/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEdit_LinksCopyWith<ProfileEdit_Links> get copyWith => _$ProfileEdit_LinksCopyWithImpl<ProfileEdit_Links>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEdit_Links&&const DeepCollectionEquality().equals(other.field0, _field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_field0));
}

@override
String toString() {
    return 'ProfileEdit.links(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ProfileEdit_LinksCopyWith<$Res> implements $ProfileEditCopyWith<$Res> {
  factory $ProfileEdit_LinksCopyWith(ProfileEdit_Links value, $Res Function(ProfileEdit_Links) _then) = _$ProfileEdit_LinksCopyWithImpl;
@useResult
$Res call({
 List<LinkedAccount> field0
});




}
/// @nodoc
class _$ProfileEdit_LinksCopyWithImpl<$Res>
    implements $ProfileEdit_LinksCopyWith<$Res> {
  _$ProfileEdit_LinksCopyWithImpl(this._self, this._then);

  final ProfileEdit_Links _self;
  final $Res Function(ProfileEdit_Links) _then;

/// Create a copy of ProfileEdit
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(ProfileEdit_Links(
null == field0 ? _self._field0 : field0 // ignore: cast_nullable_to_non_nullable
as List<LinkedAccount>,
  ));
}


}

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
mixin _$SignOut {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SignOut);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SignOut()';
}


}

/// @nodoc
class $SignOutCopyWith<$Res>  {
$SignOutCopyWith(SignOut _, $Res Function(SignOut) __);
}


/// Adds pattern-matching-related methods to [SignOut].
extension SignOutPatterns on SignOut {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SignOut_Done value)?  done,TResult Function( SignOut_NeedsPassword value)?  needsPassword,TResult Function( SignOut_WrongPassword value)?  wrongPassword,TResult Function( SignOut_AccountPage value)?  accountPage,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SignOut_Done() when done != null:
return done(_that);case SignOut_NeedsPassword() when needsPassword != null:
return needsPassword(_that);case SignOut_WrongPassword() when wrongPassword != null:
return wrongPassword(_that);case SignOut_AccountPage() when accountPage != null:
return accountPage(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SignOut_Done value)  done,required TResult Function( SignOut_NeedsPassword value)  needsPassword,required TResult Function( SignOut_WrongPassword value)  wrongPassword,required TResult Function( SignOut_AccountPage value)  accountPage,}){
final _that = this;
switch (_that) {
case SignOut_Done():
return done(_that);case SignOut_NeedsPassword():
return needsPassword(_that);case SignOut_WrongPassword():
return wrongPassword(_that);case SignOut_AccountPage():
return accountPage(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SignOut_Done value)?  done,TResult? Function( SignOut_NeedsPassword value)?  needsPassword,TResult? Function( SignOut_WrongPassword value)?  wrongPassword,TResult? Function( SignOut_AccountPage value)?  accountPage,}){
final _that = this;
switch (_that) {
case SignOut_Done() when done != null:
return done(_that);case SignOut_NeedsPassword() when needsPassword != null:
return needsPassword(_that);case SignOut_WrongPassword() when wrongPassword != null:
return wrongPassword(_that);case SignOut_AccountPage() when accountPage != null:
return accountPage(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  done,TResult Function()?  needsPassword,TResult Function()?  wrongPassword,TResult Function( String field0)?  accountPage,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SignOut_Done() when done != null:
return done();case SignOut_NeedsPassword() when needsPassword != null:
return needsPassword();case SignOut_WrongPassword() when wrongPassword != null:
return wrongPassword();case SignOut_AccountPage() when accountPage != null:
return accountPage(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  done,required TResult Function()  needsPassword,required TResult Function()  wrongPassword,required TResult Function( String field0)  accountPage,}) {final _that = this;
switch (_that) {
case SignOut_Done():
return done();case SignOut_NeedsPassword():
return needsPassword();case SignOut_WrongPassword():
return wrongPassword();case SignOut_AccountPage():
return accountPage(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  done,TResult? Function()?  needsPassword,TResult? Function()?  wrongPassword,TResult? Function( String field0)?  accountPage,}) {final _that = this;
switch (_that) {
case SignOut_Done() when done != null:
return done();case SignOut_NeedsPassword() when needsPassword != null:
return needsPassword();case SignOut_WrongPassword() when wrongPassword != null:
return wrongPassword();case SignOut_AccountPage() when accountPage != null:
return accountPage(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class SignOut_Done extends SignOut {
  const SignOut_Done(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SignOut_Done);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SignOut.done()';
}


}




/// @nodoc


class SignOut_NeedsPassword extends SignOut {
  const SignOut_NeedsPassword(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SignOut_NeedsPassword);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SignOut.needsPassword()';
}


}




/// @nodoc


class SignOut_WrongPassword extends SignOut {
  const SignOut_WrongPassword(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SignOut_WrongPassword);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SignOut.wrongPassword()';
}


}




/// @nodoc


class SignOut_AccountPage extends SignOut {
  const SignOut_AccountPage(this.field0): super._();
  

 final  String field0;

/// Create a copy of SignOut
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SignOut_AccountPageCopyWith<SignOut_AccountPage> get copyWith => _$SignOut_AccountPageCopyWithImpl<SignOut_AccountPage>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SignOut_AccountPage&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'SignOut.accountPage(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $SignOut_AccountPageCopyWith<$Res> implements $SignOutCopyWith<$Res> {
  factory $SignOut_AccountPageCopyWith(SignOut_AccountPage value, $Res Function(SignOut_AccountPage) _then) = _$SignOut_AccountPageCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$SignOut_AccountPageCopyWithImpl<$Res>
    implements $SignOut_AccountPageCopyWith<$Res> {
  _$SignOut_AccountPageCopyWithImpl(this._self, this._then);

  final SignOut_AccountPage _self;
  final $Res Function(SignOut_AccountPage) _then;

/// Create a copy of SignOut
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(SignOut_AccountPage(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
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

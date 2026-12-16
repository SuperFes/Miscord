// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'camera.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CameraBackground {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraBackground);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraBackground()';
}


}

/// @nodoc
class $CameraBackgroundCopyWith<$Res>  {
$CameraBackgroundCopyWith(CameraBackground _, $Res Function(CameraBackground) __);
}


/// Adds pattern-matching-related methods to [CameraBackground].
extension CameraBackgroundPatterns on CameraBackground {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CameraBackground_None value)?  none,TResult Function( CameraBackground_Blur value)?  blur,TResult Function( CameraBackground_BuiltIn value)?  builtIn,TResult Function( CameraBackground_Picture value)?  picture,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CameraBackground_None() when none != null:
return none(_that);case CameraBackground_Blur() when blur != null:
return blur(_that);case CameraBackground_BuiltIn() when builtIn != null:
return builtIn(_that);case CameraBackground_Picture() when picture != null:
return picture(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CameraBackground_None value)  none,required TResult Function( CameraBackground_Blur value)  blur,required TResult Function( CameraBackground_BuiltIn value)  builtIn,required TResult Function( CameraBackground_Picture value)  picture,}){
final _that = this;
switch (_that) {
case CameraBackground_None():
return none(_that);case CameraBackground_Blur():
return blur(_that);case CameraBackground_BuiltIn():
return builtIn(_that);case CameraBackground_Picture():
return picture(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CameraBackground_None value)?  none,TResult? Function( CameraBackground_Blur value)?  blur,TResult? Function( CameraBackground_BuiltIn value)?  builtIn,TResult? Function( CameraBackground_Picture value)?  picture,}){
final _that = this;
switch (_that) {
case CameraBackground_None() when none != null:
return none(_that);case CameraBackground_Blur() when blur != null:
return blur(_that);case CameraBackground_BuiltIn() when builtIn != null:
return builtIn(_that);case CameraBackground_Picture() when picture != null:
return picture(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  none,TResult Function()?  blur,TResult Function( String name)?  builtIn,TResult Function( String path)?  picture,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CameraBackground_None() when none != null:
return none();case CameraBackground_Blur() when blur != null:
return blur();case CameraBackground_BuiltIn() when builtIn != null:
return builtIn(_that.name);case CameraBackground_Picture() when picture != null:
return picture(_that.path);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  none,required TResult Function()  blur,required TResult Function( String name)  builtIn,required TResult Function( String path)  picture,}) {final _that = this;
switch (_that) {
case CameraBackground_None():
return none();case CameraBackground_Blur():
return blur();case CameraBackground_BuiltIn():
return builtIn(_that.name);case CameraBackground_Picture():
return picture(_that.path);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  none,TResult? Function()?  blur,TResult? Function( String name)?  builtIn,TResult? Function( String path)?  picture,}) {final _that = this;
switch (_that) {
case CameraBackground_None() when none != null:
return none();case CameraBackground_Blur() when blur != null:
return blur();case CameraBackground_BuiltIn() when builtIn != null:
return builtIn(_that.name);case CameraBackground_Picture() when picture != null:
return picture(_that.path);case _:
  return null;

}
}

}

/// @nodoc


class CameraBackground_None extends CameraBackground {
  const CameraBackground_None(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraBackground_None);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraBackground.none()';
}


}




/// @nodoc


class CameraBackground_Blur extends CameraBackground {
  const CameraBackground_Blur(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraBackground_Blur);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraBackground.blur()';
}


}




/// @nodoc


class CameraBackground_BuiltIn extends CameraBackground {
  const CameraBackground_BuiltIn({required this.name}): super._();
  

 final  String name;

/// Create a copy of CameraBackground
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraBackground_BuiltInCopyWith<CameraBackground_BuiltIn> get copyWith => _$CameraBackground_BuiltInCopyWithImpl<CameraBackground_BuiltIn>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraBackground_BuiltIn&&(identical(other.name, name) || other.name == name));
}


@override
int get hashCode {
    return Object.hash(runtimeType,name);
}

@override
String toString() {
    return 'CameraBackground.builtIn(name: $name)';
}


}

/// @nodoc
abstract mixin class $CameraBackground_BuiltInCopyWith<$Res> implements $CameraBackgroundCopyWith<$Res> {
  factory $CameraBackground_BuiltInCopyWith(CameraBackground_BuiltIn value, $Res Function(CameraBackground_BuiltIn) _then) = _$CameraBackground_BuiltInCopyWithImpl;
@useResult
$Res call({
 String name
});




}
/// @nodoc
class _$CameraBackground_BuiltInCopyWithImpl<$Res>
    implements $CameraBackground_BuiltInCopyWith<$Res> {
  _$CameraBackground_BuiltInCopyWithImpl(this._self, this._then);

  final CameraBackground_BuiltIn _self;
  final $Res Function(CameraBackground_BuiltIn) _then;

/// Create a copy of CameraBackground
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? name = null,}) {
  return _then(CameraBackground_BuiltIn(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CameraBackground_Picture extends CameraBackground {
  const CameraBackground_Picture({required this.path}): super._();
  

 final  String path;

/// Create a copy of CameraBackground
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraBackground_PictureCopyWith<CameraBackground_Picture> get copyWith => _$CameraBackground_PictureCopyWithImpl<CameraBackground_Picture>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraBackground_Picture&&(identical(other.path, path) || other.path == path));
}


@override
int get hashCode {
    return Object.hash(runtimeType,path);
}

@override
String toString() {
    return 'CameraBackground.picture(path: $path)';
}


}

/// @nodoc
abstract mixin class $CameraBackground_PictureCopyWith<$Res> implements $CameraBackgroundCopyWith<$Res> {
  factory $CameraBackground_PictureCopyWith(CameraBackground_Picture value, $Res Function(CameraBackground_Picture) _then) = _$CameraBackground_PictureCopyWithImpl;
@useResult
$Res call({
 String path
});




}
/// @nodoc
class _$CameraBackground_PictureCopyWithImpl<$Res>
    implements $CameraBackground_PictureCopyWith<$Res> {
  _$CameraBackground_PictureCopyWithImpl(this._self, this._then);

  final CameraBackground_Picture _self;
  final $Res Function(CameraBackground_Picture) _then;

/// Create a copy of CameraBackground
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? path = null,}) {
  return _then(CameraBackground_Picture(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

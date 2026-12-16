// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'call_ink.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BoardBackground {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BoardBackground);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BoardBackground()';
}


}

/// @nodoc
class $BoardBackgroundCopyWith<$Res>  {
$BoardBackgroundCopyWith(BoardBackground _, $Res Function(BoardBackground) __);
}


/// Adds pattern-matching-related methods to [BoardBackground].
extension BoardBackgroundPatterns on BoardBackground {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( BoardBackground_Color value)?  color,TResult Function( BoardBackground_Picture value)?  picture,required TResult orElse(),}){
final _that = this;
switch (_that) {
case BoardBackground_Color() when color != null:
return color(_that);case BoardBackground_Picture() when picture != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( BoardBackground_Color value)  color,required TResult Function( BoardBackground_Picture value)  picture,}){
final _that = this;
switch (_that) {
case BoardBackground_Color():
return color(_that);case BoardBackground_Picture():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( BoardBackground_Color value)?  color,TResult? Function( BoardBackground_Picture value)?  picture,}){
final _that = this;
switch (_that) {
case BoardBackground_Color() when color != null:
return color(_that);case BoardBackground_Picture() when picture != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( int argb)?  color,TResult Function( String id)?  picture,required TResult orElse(),}) {final _that = this;
switch (_that) {
case BoardBackground_Color() when color != null:
return color(_that.argb);case BoardBackground_Picture() when picture != null:
return picture(_that.id);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( int argb)  color,required TResult Function( String id)  picture,}) {final _that = this;
switch (_that) {
case BoardBackground_Color():
return color(_that.argb);case BoardBackground_Picture():
return picture(_that.id);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( int argb)?  color,TResult? Function( String id)?  picture,}) {final _that = this;
switch (_that) {
case BoardBackground_Color() when color != null:
return color(_that.argb);case BoardBackground_Picture() when picture != null:
return picture(_that.id);case _:
  return null;

}
}

}

/// @nodoc


class BoardBackground_Color extends BoardBackground {
  const BoardBackground_Color({required this.argb}): super._();
  

 final  int argb;

/// Create a copy of BoardBackground
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BoardBackground_ColorCopyWith<BoardBackground_Color> get copyWith => _$BoardBackground_ColorCopyWithImpl<BoardBackground_Color>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BoardBackground_Color&&(identical(other.argb, argb) || other.argb == argb));
}


@override
int get hashCode {
    return Object.hash(runtimeType,argb);
}

@override
String toString() {
    return 'BoardBackground.color(argb: $argb)';
}


}

/// @nodoc
abstract mixin class $BoardBackground_ColorCopyWith<$Res> implements $BoardBackgroundCopyWith<$Res> {
  factory $BoardBackground_ColorCopyWith(BoardBackground_Color value, $Res Function(BoardBackground_Color) _then) = _$BoardBackground_ColorCopyWithImpl;
@useResult
$Res call({
 int argb
});




}
/// @nodoc
class _$BoardBackground_ColorCopyWithImpl<$Res>
    implements $BoardBackground_ColorCopyWith<$Res> {
  _$BoardBackground_ColorCopyWithImpl(this._self, this._then);

  final BoardBackground_Color _self;
  final $Res Function(BoardBackground_Color) _then;

/// Create a copy of BoardBackground
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? argb = null,}) {
  return _then(BoardBackground_Color(
argb: null == argb ? _self.argb : argb // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class BoardBackground_Picture extends BoardBackground {
  const BoardBackground_Picture({required this.id}): super._();
  

 final  String id;

/// Create a copy of BoardBackground
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BoardBackground_PictureCopyWith<BoardBackground_Picture> get copyWith => _$BoardBackground_PictureCopyWithImpl<BoardBackground_Picture>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BoardBackground_Picture&&(identical(other.id, id) || other.id == id));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id);
}

@override
String toString() {
    return 'BoardBackground.picture(id: $id)';
}


}

/// @nodoc
abstract mixin class $BoardBackground_PictureCopyWith<$Res> implements $BoardBackgroundCopyWith<$Res> {
  factory $BoardBackground_PictureCopyWith(BoardBackground_Picture value, $Res Function(BoardBackground_Picture) _then) = _$BoardBackground_PictureCopyWithImpl;
@useResult
$Res call({
 String id
});




}
/// @nodoc
class _$BoardBackground_PictureCopyWithImpl<$Res>
    implements $BoardBackground_PictureCopyWith<$Res> {
  _$BoardBackground_PictureCopyWithImpl(this._self, this._then);

  final BoardBackground_Picture _self;
  final $Res Function(BoardBackground_Picture) _then;

/// Create a copy of BoardBackground
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? id = null,}) {
  return _then(BoardBackground_Picture(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$CallInk {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CallInk);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CallInk()';
}


}

/// @nodoc
class $CallInkCopyWith<$Res>  {
$CallInkCopyWith(CallInk _, $Res Function(CallInk) __);
}


/// Adds pattern-matching-related methods to [CallInk].
extension CallInkPatterns on CallInk {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CallInk_Stroke value)?  stroke,TResult Function( CallInk_Pointer value)?  pointer,TResult Function( CallInk_Clear value)?  clear,TResult Function( CallInk_Board value)?  board,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CallInk_Stroke() when stroke != null:
return stroke(_that);case CallInk_Pointer() when pointer != null:
return pointer(_that);case CallInk_Clear() when clear != null:
return clear(_that);case CallInk_Board() when board != null:
return board(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CallInk_Stroke value)  stroke,required TResult Function( CallInk_Pointer value)  pointer,required TResult Function( CallInk_Clear value)  clear,required TResult Function( CallInk_Board value)  board,}){
final _that = this;
switch (_that) {
case CallInk_Stroke():
return stroke(_that);case CallInk_Pointer():
return pointer(_that);case CallInk_Clear():
return clear(_that);case CallInk_Board():
return board(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CallInk_Stroke value)?  stroke,TResult? Function( CallInk_Pointer value)?  pointer,TResult? Function( CallInk_Clear value)?  clear,TResult? Function( CallInk_Board value)?  board,}){
final _that = this;
switch (_that) {
case CallInk_Stroke() when stroke != null:
return stroke(_that);case CallInk_Pointer() when pointer != null:
return pointer(_that);case CallInk_Clear() when clear != null:
return clear(_that);case CallInk_Board() when board != null:
return board(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String surface,  int id,  int color,  double width,  Float32List points,  bool end,  String? by)?  stroke,TResult Function( String surface,  double? x,  double? y)?  pointer,TResult Function( String surface)?  clear,TResult Function( bool open,  BoardBackground? background)?  board,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CallInk_Stroke() when stroke != null:
return stroke(_that.surface,_that.id,_that.color,_that.width,_that.points,_that.end,_that.by);case CallInk_Pointer() when pointer != null:
return pointer(_that.surface,_that.x,_that.y);case CallInk_Clear() when clear != null:
return clear(_that.surface);case CallInk_Board() when board != null:
return board(_that.open,_that.background);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String surface,  int id,  int color,  double width,  Float32List points,  bool end,  String? by)  stroke,required TResult Function( String surface,  double? x,  double? y)  pointer,required TResult Function( String surface)  clear,required TResult Function( bool open,  BoardBackground? background)  board,}) {final _that = this;
switch (_that) {
case CallInk_Stroke():
return stroke(_that.surface,_that.id,_that.color,_that.width,_that.points,_that.end,_that.by);case CallInk_Pointer():
return pointer(_that.surface,_that.x,_that.y);case CallInk_Clear():
return clear(_that.surface);case CallInk_Board():
return board(_that.open,_that.background);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String surface,  int id,  int color,  double width,  Float32List points,  bool end,  String? by)?  stroke,TResult? Function( String surface,  double? x,  double? y)?  pointer,TResult? Function( String surface)?  clear,TResult? Function( bool open,  BoardBackground? background)?  board,}) {final _that = this;
switch (_that) {
case CallInk_Stroke() when stroke != null:
return stroke(_that.surface,_that.id,_that.color,_that.width,_that.points,_that.end,_that.by);case CallInk_Pointer() when pointer != null:
return pointer(_that.surface,_that.x,_that.y);case CallInk_Clear() when clear != null:
return clear(_that.surface);case CallInk_Board() when board != null:
return board(_that.open,_that.background);case _:
  return null;

}
}

}

/// @nodoc


class CallInk_Stroke extends CallInk {
  const CallInk_Stroke({required this.surface, required this.id, required this.color, required this.width, required this.points, required this.end, this.by}): super._();
  

 final  String surface;
 final  int id;
 final  int color;
 final  double width;
 final  Float32List points;
 final  bool end;
 final  String? by;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CallInk_StrokeCopyWith<CallInk_Stroke> get copyWith => _$CallInk_StrokeCopyWithImpl<CallInk_Stroke>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CallInk_Stroke&&(identical(other.surface, surface) || other.surface == surface)&&(identical(other.id, id) || other.id == id)&&(identical(other.color, color) || other.color == color)&&(identical(other.width, width) || other.width == width)&&const DeepCollectionEquality().equals(other.points, points)&&(identical(other.end, end) || other.end == end)&&(identical(other.by, by) || other.by == by));
}


@override
int get hashCode {
    return Object.hash(runtimeType,surface,id,color,width,const DeepCollectionEquality().hash(points),end,by);
}

@override
String toString() {
    return 'CallInk.stroke(surface: $surface, id: $id, color: $color, width: $width, points: $points, end: $end, by: $by)';
}


}

/// @nodoc
abstract mixin class $CallInk_StrokeCopyWith<$Res> implements $CallInkCopyWith<$Res> {
  factory $CallInk_StrokeCopyWith(CallInk_Stroke value, $Res Function(CallInk_Stroke) _then) = _$CallInk_StrokeCopyWithImpl;
@useResult
$Res call({
 String surface, int id, int color, double width, Float32List points, bool end, String? by
});




}
/// @nodoc
class _$CallInk_StrokeCopyWithImpl<$Res>
    implements $CallInk_StrokeCopyWith<$Res> {
  _$CallInk_StrokeCopyWithImpl(this._self, this._then);

  final CallInk_Stroke _self;
  final $Res Function(CallInk_Stroke) _then;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? surface = null,Object? id = null,Object? color = null,Object? width = null,Object? points = null,Object? end = null,Object? by = freezed,}) {
  return _then(CallInk_Stroke(
surface: null == surface ? _self.surface : surface // ignore: cast_nullable_to_non_nullable
as String,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as int,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as double,points: null == points ? _self.points : points // ignore: cast_nullable_to_non_nullable
as Float32List,end: null == end ? _self.end : end // ignore: cast_nullable_to_non_nullable
as bool,by: freezed == by ? _self.by : by // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class CallInk_Pointer extends CallInk {
  const CallInk_Pointer({required this.surface, this.x, this.y}): super._();
  

 final  String surface;
 final  double? x;
 final  double? y;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CallInk_PointerCopyWith<CallInk_Pointer> get copyWith => _$CallInk_PointerCopyWithImpl<CallInk_Pointer>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CallInk_Pointer&&(identical(other.surface, surface) || other.surface == surface)&&(identical(other.x, x) || other.x == x)&&(identical(other.y, y) || other.y == y));
}


@override
int get hashCode {
    return Object.hash(runtimeType,surface,x,y);
}

@override
String toString() {
    return 'CallInk.pointer(surface: $surface, x: $x, y: $y)';
}


}

/// @nodoc
abstract mixin class $CallInk_PointerCopyWith<$Res> implements $CallInkCopyWith<$Res> {
  factory $CallInk_PointerCopyWith(CallInk_Pointer value, $Res Function(CallInk_Pointer) _then) = _$CallInk_PointerCopyWithImpl;
@useResult
$Res call({
 String surface, double? x, double? y
});




}
/// @nodoc
class _$CallInk_PointerCopyWithImpl<$Res>
    implements $CallInk_PointerCopyWith<$Res> {
  _$CallInk_PointerCopyWithImpl(this._self, this._then);

  final CallInk_Pointer _self;
  final $Res Function(CallInk_Pointer) _then;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? surface = null,Object? x = freezed,Object? y = freezed,}) {
  return _then(CallInk_Pointer(
surface: null == surface ? _self.surface : surface // ignore: cast_nullable_to_non_nullable
as String,x: freezed == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double?,y: freezed == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}


}

/// @nodoc


class CallInk_Clear extends CallInk {
  const CallInk_Clear({required this.surface}): super._();
  

 final  String surface;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CallInk_ClearCopyWith<CallInk_Clear> get copyWith => _$CallInk_ClearCopyWithImpl<CallInk_Clear>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CallInk_Clear&&(identical(other.surface, surface) || other.surface == surface));
}


@override
int get hashCode {
    return Object.hash(runtimeType,surface);
}

@override
String toString() {
    return 'CallInk.clear(surface: $surface)';
}


}

/// @nodoc
abstract mixin class $CallInk_ClearCopyWith<$Res> implements $CallInkCopyWith<$Res> {
  factory $CallInk_ClearCopyWith(CallInk_Clear value, $Res Function(CallInk_Clear) _then) = _$CallInk_ClearCopyWithImpl;
@useResult
$Res call({
 String surface
});




}
/// @nodoc
class _$CallInk_ClearCopyWithImpl<$Res>
    implements $CallInk_ClearCopyWith<$Res> {
  _$CallInk_ClearCopyWithImpl(this._self, this._then);

  final CallInk_Clear _self;
  final $Res Function(CallInk_Clear) _then;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? surface = null,}) {
  return _then(CallInk_Clear(
surface: null == surface ? _self.surface : surface // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CallInk_Board extends CallInk {
  const CallInk_Board({required this.open, this.background}): super._();
  

 final  bool open;
 final  BoardBackground? background;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CallInk_BoardCopyWith<CallInk_Board> get copyWith => _$CallInk_BoardCopyWithImpl<CallInk_Board>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CallInk_Board&&(identical(other.open, open) || other.open == open)&&(identical(other.background, background) || other.background == background));
}


@override
int get hashCode {
    return Object.hash(runtimeType,open,background);
}

@override
String toString() {
    return 'CallInk.board(open: $open, background: $background)';
}


}

/// @nodoc
abstract mixin class $CallInk_BoardCopyWith<$Res> implements $CallInkCopyWith<$Res> {
  factory $CallInk_BoardCopyWith(CallInk_Board value, $Res Function(CallInk_Board) _then) = _$CallInk_BoardCopyWithImpl;
@useResult
$Res call({
 bool open, BoardBackground? background
});


$BoardBackgroundCopyWith<$Res>? get background;

}
/// @nodoc
class _$CallInk_BoardCopyWithImpl<$Res>
    implements $CallInk_BoardCopyWith<$Res> {
  _$CallInk_BoardCopyWithImpl(this._self, this._then);

  final CallInk_Board _self;
  final $Res Function(CallInk_Board) _then;

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? open = null,Object? background = freezed,}) {
  return _then(CallInk_Board(
open: null == open ? _self.open : open // ignore: cast_nullable_to_non_nullable
as bool,background: freezed == background ? _self.background : background // ignore: cast_nullable_to_non_nullable
as BoardBackground?,
  ));
}

/// Create a copy of CallInk
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$BoardBackgroundCopyWith<$Res>? get background {
    if (_self.background == null) {
    return null;
  }

  return $BoardBackgroundCopyWith<$Res>(_self.background!, (value) {
    return _then(_self.copyWith(background: value));
  });
}
}

/// @nodoc
mixin _$InkHeard {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is InkHeard);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'InkHeard()';
}


}

/// @nodoc
class $InkHeardCopyWith<$Res>  {
$InkHeardCopyWith(InkHeard _, $Res Function(InkHeard) __);
}


/// Adds pattern-matching-related methods to [InkHeard].
extension InkHeardPatterns on InkHeard {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( InkHeard_Ink value)?  ink,TResult Function( InkHeard_Picture value)?  picture,TResult Function( InkHeard_Joined value)?  joined,TResult Function( InkHeard_Left value)?  left,required TResult orElse(),}){
final _that = this;
switch (_that) {
case InkHeard_Ink() when ink != null:
return ink(_that);case InkHeard_Picture() when picture != null:
return picture(_that);case InkHeard_Joined() when joined != null:
return joined(_that);case InkHeard_Left() when left != null:
return left(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( InkHeard_Ink value)  ink,required TResult Function( InkHeard_Picture value)  picture,required TResult Function( InkHeard_Joined value)  joined,required TResult Function( InkHeard_Left value)  left,}){
final _that = this;
switch (_that) {
case InkHeard_Ink():
return ink(_that);case InkHeard_Picture():
return picture(_that);case InkHeard_Joined():
return joined(_that);case InkHeard_Left():
return left(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( InkHeard_Ink value)?  ink,TResult? Function( InkHeard_Picture value)?  picture,TResult? Function( InkHeard_Joined value)?  joined,TResult? Function( InkHeard_Left value)?  left,}){
final _that = this;
switch (_that) {
case InkHeard_Ink() when ink != null:
return ink(_that);case InkHeard_Picture() when picture != null:
return picture(_that);case InkHeard_Joined() when joined != null:
return joined(_that);case InkHeard_Left() when left != null:
return left(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String from,  CallInk ink)?  ink,TResult Function( String from,  String id,  Uint8List bytes)?  picture,TResult Function( String identity)?  joined,TResult Function( String identity)?  left,required TResult orElse(),}) {final _that = this;
switch (_that) {
case InkHeard_Ink() when ink != null:
return ink(_that.from,_that.ink);case InkHeard_Picture() when picture != null:
return picture(_that.from,_that.id,_that.bytes);case InkHeard_Joined() when joined != null:
return joined(_that.identity);case InkHeard_Left() when left != null:
return left(_that.identity);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String from,  CallInk ink)  ink,required TResult Function( String from,  String id,  Uint8List bytes)  picture,required TResult Function( String identity)  joined,required TResult Function( String identity)  left,}) {final _that = this;
switch (_that) {
case InkHeard_Ink():
return ink(_that.from,_that.ink);case InkHeard_Picture():
return picture(_that.from,_that.id,_that.bytes);case InkHeard_Joined():
return joined(_that.identity);case InkHeard_Left():
return left(_that.identity);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String from,  CallInk ink)?  ink,TResult? Function( String from,  String id,  Uint8List bytes)?  picture,TResult? Function( String identity)?  joined,TResult? Function( String identity)?  left,}) {final _that = this;
switch (_that) {
case InkHeard_Ink() when ink != null:
return ink(_that.from,_that.ink);case InkHeard_Picture() when picture != null:
return picture(_that.from,_that.id,_that.bytes);case InkHeard_Joined() when joined != null:
return joined(_that.identity);case InkHeard_Left() when left != null:
return left(_that.identity);case _:
  return null;

}
}

}

/// @nodoc


class InkHeard_Ink extends InkHeard {
  const InkHeard_Ink({required this.from, required this.ink}): super._();
  

 final  String from;
 final  CallInk ink;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InkHeard_InkCopyWith<InkHeard_Ink> get copyWith => _$InkHeard_InkCopyWithImpl<InkHeard_Ink>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is InkHeard_Ink&&(identical(other.from, from) || other.from == from)&&(identical(other.ink, ink) || other.ink == ink));
}


@override
int get hashCode {
    return Object.hash(runtimeType,from,ink);
}

@override
String toString() {
    return 'InkHeard.ink(from: $from, ink: $ink)';
}


}

/// @nodoc
abstract mixin class $InkHeard_InkCopyWith<$Res> implements $InkHeardCopyWith<$Res> {
  factory $InkHeard_InkCopyWith(InkHeard_Ink value, $Res Function(InkHeard_Ink) _then) = _$InkHeard_InkCopyWithImpl;
@useResult
$Res call({
 String from, CallInk ink
});


$CallInkCopyWith<$Res> get ink;

}
/// @nodoc
class _$InkHeard_InkCopyWithImpl<$Res>
    implements $InkHeard_InkCopyWith<$Res> {
  _$InkHeard_InkCopyWithImpl(this._self, this._then);

  final InkHeard_Ink _self;
  final $Res Function(InkHeard_Ink) _then;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? from = null,Object? ink = null,}) {
  return _then(InkHeard_Ink(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as String,ink: null == ink ? _self.ink : ink // ignore: cast_nullable_to_non_nullable
as CallInk,
  ));
}

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CallInkCopyWith<$Res> get ink {
  
  return $CallInkCopyWith<$Res>(_self.ink, (value) {
    return _then(_self.copyWith(ink: value));
  });
}
}

/// @nodoc


class InkHeard_Picture extends InkHeard {
  const InkHeard_Picture({required this.from, required this.id, required this.bytes}): super._();
  

 final  String from;
 final  String id;
 final  Uint8List bytes;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InkHeard_PictureCopyWith<InkHeard_Picture> get copyWith => _$InkHeard_PictureCopyWithImpl<InkHeard_Picture>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is InkHeard_Picture&&(identical(other.from, from) || other.from == from)&&(identical(other.id, id) || other.id == id)&&const DeepCollectionEquality().equals(other.bytes, bytes));
}


@override
int get hashCode {
    return Object.hash(runtimeType,from,id,const DeepCollectionEquality().hash(bytes));
}

@override
String toString() {
    return 'InkHeard.picture(from: $from, id: $id, bytes: $bytes)';
}


}

/// @nodoc
abstract mixin class $InkHeard_PictureCopyWith<$Res> implements $InkHeardCopyWith<$Res> {
  factory $InkHeard_PictureCopyWith(InkHeard_Picture value, $Res Function(InkHeard_Picture) _then) = _$InkHeard_PictureCopyWithImpl;
@useResult
$Res call({
 String from, String id, Uint8List bytes
});




}
/// @nodoc
class _$InkHeard_PictureCopyWithImpl<$Res>
    implements $InkHeard_PictureCopyWith<$Res> {
  _$InkHeard_PictureCopyWithImpl(this._self, this._then);

  final InkHeard_Picture _self;
  final $Res Function(InkHeard_Picture) _then;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? from = null,Object? id = null,Object? bytes = null,}) {
  return _then(InkHeard_Picture(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as String,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,bytes: null == bytes ? _self.bytes : bytes // ignore: cast_nullable_to_non_nullable
as Uint8List,
  ));
}


}

/// @nodoc


class InkHeard_Joined extends InkHeard {
  const InkHeard_Joined({required this.identity}): super._();
  

 final  String identity;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InkHeard_JoinedCopyWith<InkHeard_Joined> get copyWith => _$InkHeard_JoinedCopyWithImpl<InkHeard_Joined>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is InkHeard_Joined&&(identical(other.identity, identity) || other.identity == identity));
}


@override
int get hashCode {
    return Object.hash(runtimeType,identity);
}

@override
String toString() {
    return 'InkHeard.joined(identity: $identity)';
}


}

/// @nodoc
abstract mixin class $InkHeard_JoinedCopyWith<$Res> implements $InkHeardCopyWith<$Res> {
  factory $InkHeard_JoinedCopyWith(InkHeard_Joined value, $Res Function(InkHeard_Joined) _then) = _$InkHeard_JoinedCopyWithImpl;
@useResult
$Res call({
 String identity
});




}
/// @nodoc
class _$InkHeard_JoinedCopyWithImpl<$Res>
    implements $InkHeard_JoinedCopyWith<$Res> {
  _$InkHeard_JoinedCopyWithImpl(this._self, this._then);

  final InkHeard_Joined _self;
  final $Res Function(InkHeard_Joined) _then;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? identity = null,}) {
  return _then(InkHeard_Joined(
identity: null == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class InkHeard_Left extends InkHeard {
  const InkHeard_Left({required this.identity}): super._();
  

 final  String identity;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InkHeard_LeftCopyWith<InkHeard_Left> get copyWith => _$InkHeard_LeftCopyWithImpl<InkHeard_Left>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is InkHeard_Left&&(identical(other.identity, identity) || other.identity == identity));
}


@override
int get hashCode {
    return Object.hash(runtimeType,identity);
}

@override
String toString() {
    return 'InkHeard.left(identity: $identity)';
}


}

/// @nodoc
abstract mixin class $InkHeard_LeftCopyWith<$Res> implements $InkHeardCopyWith<$Res> {
  factory $InkHeard_LeftCopyWith(InkHeard_Left value, $Res Function(InkHeard_Left) _then) = _$InkHeard_LeftCopyWithImpl;
@useResult
$Res call({
 String identity
});




}
/// @nodoc
class _$InkHeard_LeftCopyWithImpl<$Res>
    implements $InkHeard_LeftCopyWith<$Res> {
  _$InkHeard_LeftCopyWithImpl(this._self, this._then);

  final InkHeard_Left _self;
  final $Res Function(InkHeard_Left) _then;

/// Create a copy of InkHeard
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? identity = null,}) {
  return _then(InkHeard_Left(
identity: null == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

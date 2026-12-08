// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'server_events.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$EventPlace {

 String get field0;
/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventPlaceCopyWith<EventPlace> get copyWith => _$EventPlaceCopyWithImpl<EventPlace>(this as EventPlace, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as EventPlace;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EventPlace&&(identical(other.field0, _this.field0) || other.field0 == _this.field0));
}


@override
int get hashCode {
  final _this = this as EventPlace;
  return Object.hash(runtimeType,_this.field0);
}

@override
String toString() {
  final _this = this as EventPlace;
  return 'EventPlace(field0: ${_this.field0})';
}


}

/// @nodoc
abstract mixin class $EventPlaceCopyWith<$Res>  {
  factory $EventPlaceCopyWith(EventPlace value, $Res Function(EventPlace) _then) = _$EventPlaceCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$EventPlaceCopyWithImpl<$Res>
    implements $EventPlaceCopyWith<$Res> {
  _$EventPlaceCopyWithImpl(this._self, this._then);

  final EventPlace _self;
  final $Res Function(EventPlace) _then;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? field0 = null,}) {
  return _then(_self.copyWith(
field0: null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [EventPlace].
extension EventPlacePatterns on EventPlace {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( EventPlace_Channel value)?  channel,TResult Function( EventPlace_Somewhere value)?  somewhere,TResult Function( EventPlace_Link value)?  link,required TResult orElse(),}){
final _that = this;
switch (_that) {
case EventPlace_Channel() when channel != null:
return channel(_that);case EventPlace_Somewhere() when somewhere != null:
return somewhere(_that);case EventPlace_Link() when link != null:
return link(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( EventPlace_Channel value)  channel,required TResult Function( EventPlace_Somewhere value)  somewhere,required TResult Function( EventPlace_Link value)  link,}){
final _that = this;
switch (_that) {
case EventPlace_Channel():
return channel(_that);case EventPlace_Somewhere():
return somewhere(_that);case EventPlace_Link():
return link(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( EventPlace_Channel value)?  channel,TResult? Function( EventPlace_Somewhere value)?  somewhere,TResult? Function( EventPlace_Link value)?  link,}){
final _that = this;
switch (_that) {
case EventPlace_Channel() when channel != null:
return channel(_that);case EventPlace_Somewhere() when somewhere != null:
return somewhere(_that);case EventPlace_Link() when link != null:
return link(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String field0)?  channel,TResult Function( String field0)?  somewhere,TResult Function( String field0)?  link,required TResult orElse(),}) {final _that = this;
switch (_that) {
case EventPlace_Channel() when channel != null:
return channel(_that.field0);case EventPlace_Somewhere() when somewhere != null:
return somewhere(_that.field0);case EventPlace_Link() when link != null:
return link(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String field0)  channel,required TResult Function( String field0)  somewhere,required TResult Function( String field0)  link,}) {final _that = this;
switch (_that) {
case EventPlace_Channel():
return channel(_that.field0);case EventPlace_Somewhere():
return somewhere(_that.field0);case EventPlace_Link():
return link(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String field0)?  channel,TResult? Function( String field0)?  somewhere,TResult? Function( String field0)?  link,}) {final _that = this;
switch (_that) {
case EventPlace_Channel() when channel != null:
return channel(_that.field0);case EventPlace_Somewhere() when somewhere != null:
return somewhere(_that.field0);case EventPlace_Link() when link != null:
return link(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class EventPlace_Channel extends EventPlace {
  const EventPlace_Channel(this.field0): super._();
  

@override final  String field0;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventPlace_ChannelCopyWith<EventPlace_Channel> get copyWith => _$EventPlace_ChannelCopyWithImpl<EventPlace_Channel>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EventPlace_Channel&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EventPlace.channel(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EventPlace_ChannelCopyWith<$Res> implements $EventPlaceCopyWith<$Res> {
  factory $EventPlace_ChannelCopyWith(EventPlace_Channel value, $Res Function(EventPlace_Channel) _then) = _$EventPlace_ChannelCopyWithImpl;
@override @useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$EventPlace_ChannelCopyWithImpl<$Res>
    implements $EventPlace_ChannelCopyWith<$Res> {
  _$EventPlace_ChannelCopyWithImpl(this._self, this._then);

  final EventPlace_Channel _self;
  final $Res Function(EventPlace_Channel) _then;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EventPlace_Channel(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class EventPlace_Somewhere extends EventPlace {
  const EventPlace_Somewhere(this.field0): super._();
  

@override final  String field0;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventPlace_SomewhereCopyWith<EventPlace_Somewhere> get copyWith => _$EventPlace_SomewhereCopyWithImpl<EventPlace_Somewhere>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EventPlace_Somewhere&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EventPlace.somewhere(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EventPlace_SomewhereCopyWith<$Res> implements $EventPlaceCopyWith<$Res> {
  factory $EventPlace_SomewhereCopyWith(EventPlace_Somewhere value, $Res Function(EventPlace_Somewhere) _then) = _$EventPlace_SomewhereCopyWithImpl;
@override @useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$EventPlace_SomewhereCopyWithImpl<$Res>
    implements $EventPlace_SomewhereCopyWith<$Res> {
  _$EventPlace_SomewhereCopyWithImpl(this._self, this._then);

  final EventPlace_Somewhere _self;
  final $Res Function(EventPlace_Somewhere) _then;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EventPlace_Somewhere(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class EventPlace_Link extends EventPlace {
  const EventPlace_Link(this.field0): super._();
  

@override final  String field0;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventPlace_LinkCopyWith<EventPlace_Link> get copyWith => _$EventPlace_LinkCopyWithImpl<EventPlace_Link>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EventPlace_Link&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EventPlace.link(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EventPlace_LinkCopyWith<$Res> implements $EventPlaceCopyWith<$Res> {
  factory $EventPlace_LinkCopyWith(EventPlace_Link value, $Res Function(EventPlace_Link) _then) = _$EventPlace_LinkCopyWithImpl;
@override @useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$EventPlace_LinkCopyWithImpl<$Res>
    implements $EventPlace_LinkCopyWith<$Res> {
  _$EventPlace_LinkCopyWithImpl(this._self, this._then);

  final EventPlace_Link _self;
  final $Res Function(EventPlace_Link) _then;

/// Create a copy of EventPlace
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EventPlace_Link(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

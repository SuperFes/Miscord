// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'workflows.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WorkflowWhen {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WorkflowWhen()';
}


}

/// @nodoc
class $WorkflowWhenCopyWith<$Res>  {
$WorkflowWhenCopyWith(WorkflowWhen _, $Res Function(WorkflowWhen) __);
}


/// Adds pattern-matching-related methods to [WorkflowWhen].
extension WorkflowWhenPatterns on WorkflowWhen {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( WorkflowWhen_Join value)?  join,TResult Function( WorkflowWhen_Schedule value)?  schedule,TResult Function( WorkflowWhen_Form value)?  form,TResult Function( WorkflowWhen_Follow value)?  follow,TResult Function( WorkflowWhen_GameServer value)?  gameServer,TResult Function( WorkflowWhen_Live value)?  live,required TResult orElse(),}){
final _that = this;
switch (_that) {
case WorkflowWhen_Join() when join != null:
return join(_that);case WorkflowWhen_Schedule() when schedule != null:
return schedule(_that);case WorkflowWhen_Form() when form != null:
return form(_that);case WorkflowWhen_Follow() when follow != null:
return follow(_that);case WorkflowWhen_GameServer() when gameServer != null:
return gameServer(_that);case WorkflowWhen_Live() when live != null:
return live(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( WorkflowWhen_Join value)  join,required TResult Function( WorkflowWhen_Schedule value)  schedule,required TResult Function( WorkflowWhen_Form value)  form,required TResult Function( WorkflowWhen_Follow value)  follow,required TResult Function( WorkflowWhen_GameServer value)  gameServer,required TResult Function( WorkflowWhen_Live value)  live,}){
final _that = this;
switch (_that) {
case WorkflowWhen_Join():
return join(_that);case WorkflowWhen_Schedule():
return schedule(_that);case WorkflowWhen_Form():
return form(_that);case WorkflowWhen_Follow():
return follow(_that);case WorkflowWhen_GameServer():
return gameServer(_that);case WorkflowWhen_Live():
return live(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( WorkflowWhen_Join value)?  join,TResult? Function( WorkflowWhen_Schedule value)?  schedule,TResult? Function( WorkflowWhen_Form value)?  form,TResult? Function( WorkflowWhen_Follow value)?  follow,TResult? Function( WorkflowWhen_GameServer value)?  gameServer,TResult? Function( WorkflowWhen_Live value)?  live,}){
final _that = this;
switch (_that) {
case WorkflowWhen_Join() when join != null:
return join(_that);case WorkflowWhen_Schedule() when schedule != null:
return schedule(_that);case WorkflowWhen_Form() when form != null:
return form(_that);case WorkflowWhen_Follow() when follow != null:
return follow(_that);case WorkflowWhen_GameServer() when gameServer != null:
return gameServer(_that);case WorkflowWhen_Live() when live != null:
return live(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  join,TResult Function( bool weekly,  int weekday,  String time,  String tz)?  schedule,TResult Function( String room,  String text,  String button,  String title,  List<WorkflowField> fields)?  form,TResult Function( String room,  String server,  List<String> via,  String source)?  follow,TResult Function( String game,  String address,  String name)?  gameServer,TResult Function( String platform,  String channel,  String name)?  live,required TResult orElse(),}) {final _that = this;
switch (_that) {
case WorkflowWhen_Join() when join != null:
return join();case WorkflowWhen_Schedule() when schedule != null:
return schedule(_that.weekly,_that.weekday,_that.time,_that.tz);case WorkflowWhen_Form() when form != null:
return form(_that.room,_that.text,_that.button,_that.title,_that.fields);case WorkflowWhen_Follow() when follow != null:
return follow(_that.room,_that.server,_that.via,_that.source);case WorkflowWhen_GameServer() when gameServer != null:
return gameServer(_that.game,_that.address,_that.name);case WorkflowWhen_Live() when live != null:
return live(_that.platform,_that.channel,_that.name);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  join,required TResult Function( bool weekly,  int weekday,  String time,  String tz)  schedule,required TResult Function( String room,  String text,  String button,  String title,  List<WorkflowField> fields)  form,required TResult Function( String room,  String server,  List<String> via,  String source)  follow,required TResult Function( String game,  String address,  String name)  gameServer,required TResult Function( String platform,  String channel,  String name)  live,}) {final _that = this;
switch (_that) {
case WorkflowWhen_Join():
return join();case WorkflowWhen_Schedule():
return schedule(_that.weekly,_that.weekday,_that.time,_that.tz);case WorkflowWhen_Form():
return form(_that.room,_that.text,_that.button,_that.title,_that.fields);case WorkflowWhen_Follow():
return follow(_that.room,_that.server,_that.via,_that.source);case WorkflowWhen_GameServer():
return gameServer(_that.game,_that.address,_that.name);case WorkflowWhen_Live():
return live(_that.platform,_that.channel,_that.name);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  join,TResult? Function( bool weekly,  int weekday,  String time,  String tz)?  schedule,TResult? Function( String room,  String text,  String button,  String title,  List<WorkflowField> fields)?  form,TResult? Function( String room,  String server,  List<String> via,  String source)?  follow,TResult? Function( String game,  String address,  String name)?  gameServer,TResult? Function( String platform,  String channel,  String name)?  live,}) {final _that = this;
switch (_that) {
case WorkflowWhen_Join() when join != null:
return join();case WorkflowWhen_Schedule() when schedule != null:
return schedule(_that.weekly,_that.weekday,_that.time,_that.tz);case WorkflowWhen_Form() when form != null:
return form(_that.room,_that.text,_that.button,_that.title,_that.fields);case WorkflowWhen_Follow() when follow != null:
return follow(_that.room,_that.server,_that.via,_that.source);case WorkflowWhen_GameServer() when gameServer != null:
return gameServer(_that.game,_that.address,_that.name);case WorkflowWhen_Live() when live != null:
return live(_that.platform,_that.channel,_that.name);case _:
  return null;

}
}

}

/// @nodoc


class WorkflowWhen_Join extends WorkflowWhen {
  const WorkflowWhen_Join(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen_Join);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'WorkflowWhen.join()';
}


}




/// @nodoc


class WorkflowWhen_Schedule extends WorkflowWhen {
  const WorkflowWhen_Schedule({required this.weekly, required this.weekday, required this.time, required this.tz}): super._();
  

 final  bool weekly;
 final  int weekday;
 final  String time;
 final  String tz;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowWhen_ScheduleCopyWith<WorkflowWhen_Schedule> get copyWith => _$WorkflowWhen_ScheduleCopyWithImpl<WorkflowWhen_Schedule>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen_Schedule&&(identical(other.weekly, weekly) || other.weekly == weekly)&&(identical(other.weekday, weekday) || other.weekday == weekday)&&(identical(other.time, time) || other.time == time)&&(identical(other.tz, tz) || other.tz == tz));
}


@override
int get hashCode {
    return Object.hash(runtimeType,weekly,weekday,time,tz);
}

@override
String toString() {
    return 'WorkflowWhen.schedule(weekly: $weekly, weekday: $weekday, time: $time, tz: $tz)';
}


}

/// @nodoc
abstract mixin class $WorkflowWhen_ScheduleCopyWith<$Res> implements $WorkflowWhenCopyWith<$Res> {
  factory $WorkflowWhen_ScheduleCopyWith(WorkflowWhen_Schedule value, $Res Function(WorkflowWhen_Schedule) _then) = _$WorkflowWhen_ScheduleCopyWithImpl;
@useResult
$Res call({
 bool weekly, int weekday, String time, String tz
});




}
/// @nodoc
class _$WorkflowWhen_ScheduleCopyWithImpl<$Res>
    implements $WorkflowWhen_ScheduleCopyWith<$Res> {
  _$WorkflowWhen_ScheduleCopyWithImpl(this._self, this._then);

  final WorkflowWhen_Schedule _self;
  final $Res Function(WorkflowWhen_Schedule) _then;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? weekly = null,Object? weekday = null,Object? time = null,Object? tz = null,}) {
  return _then(WorkflowWhen_Schedule(
weekly: null == weekly ? _self.weekly : weekly // ignore: cast_nullable_to_non_nullable
as bool,weekday: null == weekday ? _self.weekday : weekday // ignore: cast_nullable_to_non_nullable
as int,time: null == time ? _self.time : time // ignore: cast_nullable_to_non_nullable
as String,tz: null == tz ? _self.tz : tz // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class WorkflowWhen_Form extends WorkflowWhen {
  const WorkflowWhen_Form({required this.room, required this.text, required this.button, required this.title, required  List<WorkflowField> fields}): _fields = fields,super._();
  

 final  String room;
 final  String text;
 final  String button;
 final  String title;
 final  List<WorkflowField> _fields;
 List<WorkflowField> get fields {
  if (_fields is EqualUnmodifiableListView) return _fields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fields);
}


/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowWhen_FormCopyWith<WorkflowWhen_Form> get copyWith => _$WorkflowWhen_FormCopyWithImpl<WorkflowWhen_Form>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen_Form&&(identical(other.room, room) || other.room == room)&&(identical(other.text, text) || other.text == text)&&(identical(other.button, button) || other.button == button)&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other.fields, _fields));
}


@override
int get hashCode {
    return Object.hash(runtimeType,room,text,button,title,const DeepCollectionEquality().hash(_fields));
}

@override
String toString() {
    return 'WorkflowWhen.form(room: $room, text: $text, button: $button, title: $title, fields: $fields)';
}


}

/// @nodoc
abstract mixin class $WorkflowWhen_FormCopyWith<$Res> implements $WorkflowWhenCopyWith<$Res> {
  factory $WorkflowWhen_FormCopyWith(WorkflowWhen_Form value, $Res Function(WorkflowWhen_Form) _then) = _$WorkflowWhen_FormCopyWithImpl;
@useResult
$Res call({
 String room, String text, String button, String title, List<WorkflowField> fields
});




}
/// @nodoc
class _$WorkflowWhen_FormCopyWithImpl<$Res>
    implements $WorkflowWhen_FormCopyWith<$Res> {
  _$WorkflowWhen_FormCopyWithImpl(this._self, this._then);

  final WorkflowWhen_Form _self;
  final $Res Function(WorkflowWhen_Form) _then;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? room = null,Object? text = null,Object? button = null,Object? title = null,Object? fields = null,}) {
  return _then(WorkflowWhen_Form(
room: null == room ? _self.room : room // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,button: null == button ? _self.button : button // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,fields: null == fields ? _self._fields : fields // ignore: cast_nullable_to_non_nullable
as List<WorkflowField>,
  ));
}


}

/// @nodoc


class WorkflowWhen_Follow extends WorkflowWhen {
  const WorkflowWhen_Follow({required this.room, required this.server, required  List<String> via, required this.source}): _via = via,super._();
  

 final  String room;
 final  String server;
 final  List<String> _via;
 List<String> get via {
  if (_via is EqualUnmodifiableListView) return _via;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_via);
}

 final  String source;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowWhen_FollowCopyWith<WorkflowWhen_Follow> get copyWith => _$WorkflowWhen_FollowCopyWithImpl<WorkflowWhen_Follow>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen_Follow&&(identical(other.room, room) || other.room == room)&&(identical(other.server, server) || other.server == server)&&const DeepCollectionEquality().equals(other.via, _via)&&(identical(other.source, source) || other.source == source));
}


@override
int get hashCode {
    return Object.hash(runtimeType,room,server,const DeepCollectionEquality().hash(_via),source);
}

@override
String toString() {
    return 'WorkflowWhen.follow(room: $room, server: $server, via: $via, source: $source)';
}


}

/// @nodoc
abstract mixin class $WorkflowWhen_FollowCopyWith<$Res> implements $WorkflowWhenCopyWith<$Res> {
  factory $WorkflowWhen_FollowCopyWith(WorkflowWhen_Follow value, $Res Function(WorkflowWhen_Follow) _then) = _$WorkflowWhen_FollowCopyWithImpl;
@useResult
$Res call({
 String room, String server, List<String> via, String source
});




}
/// @nodoc
class _$WorkflowWhen_FollowCopyWithImpl<$Res>
    implements $WorkflowWhen_FollowCopyWith<$Res> {
  _$WorkflowWhen_FollowCopyWithImpl(this._self, this._then);

  final WorkflowWhen_Follow _self;
  final $Res Function(WorkflowWhen_Follow) _then;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? room = null,Object? server = null,Object? via = null,Object? source = null,}) {
  return _then(WorkflowWhen_Follow(
room: null == room ? _self.room : room // ignore: cast_nullable_to_non_nullable
as String,server: null == server ? _self.server : server // ignore: cast_nullable_to_non_nullable
as String,via: null == via ? _self._via : via // ignore: cast_nullable_to_non_nullable
as List<String>,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class WorkflowWhen_GameServer extends WorkflowWhen {
  const WorkflowWhen_GameServer({required this.game, required this.address, required this.name}): super._();
  

 final  String game;
 final  String address;
 final  String name;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowWhen_GameServerCopyWith<WorkflowWhen_GameServer> get copyWith => _$WorkflowWhen_GameServerCopyWithImpl<WorkflowWhen_GameServer>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen_GameServer&&(identical(other.game, game) || other.game == game)&&(identical(other.address, address) || other.address == address)&&(identical(other.name, name) || other.name == name));
}


@override
int get hashCode {
    return Object.hash(runtimeType,game,address,name);
}

@override
String toString() {
    return 'WorkflowWhen.gameServer(game: $game, address: $address, name: $name)';
}


}

/// @nodoc
abstract mixin class $WorkflowWhen_GameServerCopyWith<$Res> implements $WorkflowWhenCopyWith<$Res> {
  factory $WorkflowWhen_GameServerCopyWith(WorkflowWhen_GameServer value, $Res Function(WorkflowWhen_GameServer) _then) = _$WorkflowWhen_GameServerCopyWithImpl;
@useResult
$Res call({
 String game, String address, String name
});




}
/// @nodoc
class _$WorkflowWhen_GameServerCopyWithImpl<$Res>
    implements $WorkflowWhen_GameServerCopyWith<$Res> {
  _$WorkflowWhen_GameServerCopyWithImpl(this._self, this._then);

  final WorkflowWhen_GameServer _self;
  final $Res Function(WorkflowWhen_GameServer) _then;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? game = null,Object? address = null,Object? name = null,}) {
  return _then(WorkflowWhen_GameServer(
game: null == game ? _self.game : game // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class WorkflowWhen_Live extends WorkflowWhen {
  const WorkflowWhen_Live({required this.platform, required this.channel, required this.name}): super._();
  

 final  String platform;
 final  String channel;
 final  String name;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkflowWhen_LiveCopyWith<WorkflowWhen_Live> get copyWith => _$WorkflowWhen_LiveCopyWithImpl<WorkflowWhen_Live>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkflowWhen_Live&&(identical(other.platform, platform) || other.platform == platform)&&(identical(other.channel, channel) || other.channel == channel)&&(identical(other.name, name) || other.name == name));
}


@override
int get hashCode {
    return Object.hash(runtimeType,platform,channel,name);
}

@override
String toString() {
    return 'WorkflowWhen.live(platform: $platform, channel: $channel, name: $name)';
}


}

/// @nodoc
abstract mixin class $WorkflowWhen_LiveCopyWith<$Res> implements $WorkflowWhenCopyWith<$Res> {
  factory $WorkflowWhen_LiveCopyWith(WorkflowWhen_Live value, $Res Function(WorkflowWhen_Live) _then) = _$WorkflowWhen_LiveCopyWithImpl;
@useResult
$Res call({
 String platform, String channel, String name
});




}
/// @nodoc
class _$WorkflowWhen_LiveCopyWithImpl<$Res>
    implements $WorkflowWhen_LiveCopyWith<$Res> {
  _$WorkflowWhen_LiveCopyWithImpl(this._self, this._then);

  final WorkflowWhen_Live _self;
  final $Res Function(WorkflowWhen_Live) _then;

/// Create a copy of WorkflowWhen
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? platform = null,Object? channel = null,Object? name = null,}) {
  return _then(WorkflowWhen_Live(
platform: null == platform ? _self.platform : platform // ignore: cast_nullable_to_non_nullable
as String,channel: null == channel ? _self.channel : channel // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on

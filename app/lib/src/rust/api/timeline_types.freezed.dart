// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'timeline_types.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BotPromptKind {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BotPromptKind);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BotPromptKind()';
}


}

/// @nodoc
class $BotPromptKindCopyWith<$Res>  {
$BotPromptKindCopyWith(BotPromptKind _, $Res Function(BotPromptKind) __);
}


/// Adds pattern-matching-related methods to [BotPromptKind].
extension BotPromptKindPatterns on BotPromptKind {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( BotPromptKind_Button value)?  button,TResult Function( BotPromptKind_Input value)?  input,TResult Function( BotPromptKind_Select value)?  select,TResult Function( BotPromptKind_Form value)?  form,required TResult orElse(),}){
final _that = this;
switch (_that) {
case BotPromptKind_Button() when button != null:
return button(_that);case BotPromptKind_Input() when input != null:
return input(_that);case BotPromptKind_Select() when select != null:
return select(_that);case BotPromptKind_Form() when form != null:
return form(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( BotPromptKind_Button value)  button,required TResult Function( BotPromptKind_Input value)  input,required TResult Function( BotPromptKind_Select value)  select,required TResult Function( BotPromptKind_Form value)  form,}){
final _that = this;
switch (_that) {
case BotPromptKind_Button():
return button(_that);case BotPromptKind_Input():
return input(_that);case BotPromptKind_Select():
return select(_that);case BotPromptKind_Form():
return form(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( BotPromptKind_Button value)?  button,TResult? Function( BotPromptKind_Input value)?  input,TResult? Function( BotPromptKind_Select value)?  select,TResult? Function( BotPromptKind_Form value)?  form,}){
final _that = this;
switch (_that) {
case BotPromptKind_Button() when button != null:
return button(_that);case BotPromptKind_Input() when input != null:
return input(_that);case BotPromptKind_Select() when select != null:
return select(_that);case BotPromptKind_Form() when form != null:
return form(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( PromptStyle style,  String? url,  String? emoji,  int? row,  String? copy,  ButtonCommand? command,  bool disabled)?  button,TResult Function( String? validator,  String? placeholder)?  input,TResult Function( List<PromptOption> options,  int min,  int max,  String? placeholder)?  select,TResult Function( String title,  List<PromptField> fields)?  form,required TResult orElse(),}) {final _that = this;
switch (_that) {
case BotPromptKind_Button() when button != null:
return button(_that.style,_that.url,_that.emoji,_that.row,_that.copy,_that.command,_that.disabled);case BotPromptKind_Input() when input != null:
return input(_that.validator,_that.placeholder);case BotPromptKind_Select() when select != null:
return select(_that.options,_that.min,_that.max,_that.placeholder);case BotPromptKind_Form() when form != null:
return form(_that.title,_that.fields);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( PromptStyle style,  String? url,  String? emoji,  int? row,  String? copy,  ButtonCommand? command,  bool disabled)  button,required TResult Function( String? validator,  String? placeholder)  input,required TResult Function( List<PromptOption> options,  int min,  int max,  String? placeholder)  select,required TResult Function( String title,  List<PromptField> fields)  form,}) {final _that = this;
switch (_that) {
case BotPromptKind_Button():
return button(_that.style,_that.url,_that.emoji,_that.row,_that.copy,_that.command,_that.disabled);case BotPromptKind_Input():
return input(_that.validator,_that.placeholder);case BotPromptKind_Select():
return select(_that.options,_that.min,_that.max,_that.placeholder);case BotPromptKind_Form():
return form(_that.title,_that.fields);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( PromptStyle style,  String? url,  String? emoji,  int? row,  String? copy,  ButtonCommand? command,  bool disabled)?  button,TResult? Function( String? validator,  String? placeholder)?  input,TResult? Function( List<PromptOption> options,  int min,  int max,  String? placeholder)?  select,TResult? Function( String title,  List<PromptField> fields)?  form,}) {final _that = this;
switch (_that) {
case BotPromptKind_Button() when button != null:
return button(_that.style,_that.url,_that.emoji,_that.row,_that.copy,_that.command,_that.disabled);case BotPromptKind_Input() when input != null:
return input(_that.validator,_that.placeholder);case BotPromptKind_Select() when select != null:
return select(_that.options,_that.min,_that.max,_that.placeholder);case BotPromptKind_Form() when form != null:
return form(_that.title,_that.fields);case _:
  return null;

}
}

}

/// @nodoc


class BotPromptKind_Button extends BotPromptKind {
  const BotPromptKind_Button({required this.style, this.url, this.emoji, this.row, this.copy, this.command, required this.disabled}): super._();
  

 final  PromptStyle style;
 final  String? url;
 final  String? emoji;
/// Which row, from 1, where the bot says.
 final  int? row;
 final  String? copy;
 final  ButtonCommand? command;
 final  bool disabled;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BotPromptKind_ButtonCopyWith<BotPromptKind_Button> get copyWith => _$BotPromptKind_ButtonCopyWithImpl<BotPromptKind_Button>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BotPromptKind_Button&&(identical(other.style, style) || other.style == style)&&(identical(other.url, url) || other.url == url)&&(identical(other.emoji, emoji) || other.emoji == emoji)&&(identical(other.row, row) || other.row == row)&&(identical(other.copy, copy) || other.copy == copy)&&(identical(other.command, command) || other.command == command)&&(identical(other.disabled, disabled) || other.disabled == disabled));
}


@override
int get hashCode {
    return Object.hash(runtimeType,style,url,emoji,row,copy,command,disabled);
}

@override
String toString() {
    return 'BotPromptKind.button(style: $style, url: $url, emoji: $emoji, row: $row, copy: $copy, command: $command, disabled: $disabled)';
}


}

/// @nodoc
abstract mixin class $BotPromptKind_ButtonCopyWith<$Res> implements $BotPromptKindCopyWith<$Res> {
  factory $BotPromptKind_ButtonCopyWith(BotPromptKind_Button value, $Res Function(BotPromptKind_Button) _then) = _$BotPromptKind_ButtonCopyWithImpl;
@useResult
$Res call({
 PromptStyle style, String? url, String? emoji, int? row, String? copy, ButtonCommand? command, bool disabled
});




}
/// @nodoc
class _$BotPromptKind_ButtonCopyWithImpl<$Res>
    implements $BotPromptKind_ButtonCopyWith<$Res> {
  _$BotPromptKind_ButtonCopyWithImpl(this._self, this._then);

  final BotPromptKind_Button _self;
  final $Res Function(BotPromptKind_Button) _then;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? style = null,Object? url = freezed,Object? emoji = freezed,Object? row = freezed,Object? copy = freezed,Object? command = freezed,Object? disabled = null,}) {
  return _then(BotPromptKind_Button(
style: null == style ? _self.style : style // ignore: cast_nullable_to_non_nullable
as PromptStyle,url: freezed == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String?,emoji: freezed == emoji ? _self.emoji : emoji // ignore: cast_nullable_to_non_nullable
as String?,row: freezed == row ? _self.row : row // ignore: cast_nullable_to_non_nullable
as int?,copy: freezed == copy ? _self.copy : copy // ignore: cast_nullable_to_non_nullable
as String?,command: freezed == command ? _self.command : command // ignore: cast_nullable_to_non_nullable
as ButtonCommand?,disabled: null == disabled ? _self.disabled : disabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class BotPromptKind_Input extends BotPromptKind {
  const BotPromptKind_Input({this.validator, this.placeholder}): super._();
  

 final  String? validator;
 final  String? placeholder;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BotPromptKind_InputCopyWith<BotPromptKind_Input> get copyWith => _$BotPromptKind_InputCopyWithImpl<BotPromptKind_Input>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BotPromptKind_Input&&(identical(other.validator, validator) || other.validator == validator)&&(identical(other.placeholder, placeholder) || other.placeholder == placeholder));
}


@override
int get hashCode {
    return Object.hash(runtimeType,validator,placeholder);
}

@override
String toString() {
    return 'BotPromptKind.input(validator: $validator, placeholder: $placeholder)';
}


}

/// @nodoc
abstract mixin class $BotPromptKind_InputCopyWith<$Res> implements $BotPromptKindCopyWith<$Res> {
  factory $BotPromptKind_InputCopyWith(BotPromptKind_Input value, $Res Function(BotPromptKind_Input) _then) = _$BotPromptKind_InputCopyWithImpl;
@useResult
$Res call({
 String? validator, String? placeholder
});




}
/// @nodoc
class _$BotPromptKind_InputCopyWithImpl<$Res>
    implements $BotPromptKind_InputCopyWith<$Res> {
  _$BotPromptKind_InputCopyWithImpl(this._self, this._then);

  final BotPromptKind_Input _self;
  final $Res Function(BotPromptKind_Input) _then;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? validator = freezed,Object? placeholder = freezed,}) {
  return _then(BotPromptKind_Input(
validator: freezed == validator ? _self.validator : validator // ignore: cast_nullable_to_non_nullable
as String?,placeholder: freezed == placeholder ? _self.placeholder : placeholder // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class BotPromptKind_Select extends BotPromptKind {
  const BotPromptKind_Select({required  List<PromptOption> options, required this.min, required this.max, this.placeholder}): _options = options,super._();
  

 final  List<PromptOption> _options;
 List<PromptOption> get options {
  if (_options is EqualUnmodifiableListView) return _options;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_options);
}

 final  int min;
 final  int max;
 final  String? placeholder;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BotPromptKind_SelectCopyWith<BotPromptKind_Select> get copyWith => _$BotPromptKind_SelectCopyWithImpl<BotPromptKind_Select>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BotPromptKind_Select&&const DeepCollectionEquality().equals(other.options, _options)&&(identical(other.min, min) || other.min == min)&&(identical(other.max, max) || other.max == max)&&(identical(other.placeholder, placeholder) || other.placeholder == placeholder));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_options),min,max,placeholder);
}

@override
String toString() {
    return 'BotPromptKind.select(options: $options, min: $min, max: $max, placeholder: $placeholder)';
}


}

/// @nodoc
abstract mixin class $BotPromptKind_SelectCopyWith<$Res> implements $BotPromptKindCopyWith<$Res> {
  factory $BotPromptKind_SelectCopyWith(BotPromptKind_Select value, $Res Function(BotPromptKind_Select) _then) = _$BotPromptKind_SelectCopyWithImpl;
@useResult
$Res call({
 List<PromptOption> options, int min, int max, String? placeholder
});




}
/// @nodoc
class _$BotPromptKind_SelectCopyWithImpl<$Res>
    implements $BotPromptKind_SelectCopyWith<$Res> {
  _$BotPromptKind_SelectCopyWithImpl(this._self, this._then);

  final BotPromptKind_Select _self;
  final $Res Function(BotPromptKind_Select) _then;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? options = null,Object? min = null,Object? max = null,Object? placeholder = freezed,}) {
  return _then(BotPromptKind_Select(
options: null == options ? _self._options : options // ignore: cast_nullable_to_non_nullable
as List<PromptOption>,min: null == min ? _self.min : min // ignore: cast_nullable_to_non_nullable
as int,max: null == max ? _self.max : max // ignore: cast_nullable_to_non_nullable
as int,placeholder: freezed == placeholder ? _self.placeholder : placeholder // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class BotPromptKind_Form extends BotPromptKind {
  const BotPromptKind_Form({required this.title, required  List<PromptField> fields}): _fields = fields,super._();
  

 final  String title;
 final  List<PromptField> _fields;
 List<PromptField> get fields {
  if (_fields is EqualUnmodifiableListView) return _fields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fields);
}


/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BotPromptKind_FormCopyWith<BotPromptKind_Form> get copyWith => _$BotPromptKind_FormCopyWithImpl<BotPromptKind_Form>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BotPromptKind_Form&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other.fields, _fields));
}


@override
int get hashCode {
    return Object.hash(runtimeType,title,const DeepCollectionEquality().hash(_fields));
}

@override
String toString() {
    return 'BotPromptKind.form(title: $title, fields: $fields)';
}


}

/// @nodoc
abstract mixin class $BotPromptKind_FormCopyWith<$Res> implements $BotPromptKindCopyWith<$Res> {
  factory $BotPromptKind_FormCopyWith(BotPromptKind_Form value, $Res Function(BotPromptKind_Form) _then) = _$BotPromptKind_FormCopyWithImpl;
@useResult
$Res call({
 String title, List<PromptField> fields
});




}
/// @nodoc
class _$BotPromptKind_FormCopyWithImpl<$Res>
    implements $BotPromptKind_FormCopyWith<$Res> {
  _$BotPromptKind_FormCopyWithImpl(this._self, this._then);

  final BotPromptKind_Form _self;
  final $Res Function(BotPromptKind_Form) _then;

/// Create a copy of BotPromptKind
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? title = null,Object? fields = null,}) {
  return _then(BotPromptKind_Form(
title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,fields: null == fields ? _self._fields : fields // ignore: cast_nullable_to_non_nullable
as List<PromptField>,
  ));
}


}

/// @nodoc
mixin _$EntryContent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EntryContent()';
}


}

/// @nodoc
class $EntryContentCopyWith<$Res>  {
$EntryContentCopyWith(EntryContent _, $Res Function(EntryContent) __);
}


/// Adds pattern-matching-related methods to [EntryContent].
extension EntryContentPatterns on EntryContent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( EntryContent_Text value)?  text,TResult Function( EntryContent_Media value)?  media,TResult Function( EntryContent_Gallery value)?  gallery,TResult Function( EntryContent_Sticker value)?  sticker,TResult Function( EntryContent_Gif value)?  gif,TResult Function( EntryContent_Poll value)?  poll,TResult Function( EntryContent_Location value)?  location,TResult Function( EntryContent_EventAnnouncement value)?  eventAnnouncement,TResult Function( EntryContent_Checklist value)?  checklist,TResult Function( EntryContent_Lfg value)?  lfg,TResult Function( EntryContent_GameServer value)?  gameServer,TResult Function( EntryContent_VerificationRequest value)?  verificationRequest,TResult Function( EntryContent_Redacted value)?  redacted,TResult Function( EntryContent_UnableToDecrypt value)?  unableToDecrypt,TResult Function( EntryContent_Notice value)?  notice,TResult Function( EntryContent_Joined value)?  joined,TResult Function( EntryContent_Unsupported value)?  unsupported,required TResult orElse(),}){
final _that = this;
switch (_that) {
case EntryContent_Text() when text != null:
return text(_that);case EntryContent_Media() when media != null:
return media(_that);case EntryContent_Gallery() when gallery != null:
return gallery(_that);case EntryContent_Sticker() when sticker != null:
return sticker(_that);case EntryContent_Gif() when gif != null:
return gif(_that);case EntryContent_Poll() when poll != null:
return poll(_that);case EntryContent_Location() when location != null:
return location(_that);case EntryContent_EventAnnouncement() when eventAnnouncement != null:
return eventAnnouncement(_that);case EntryContent_Checklist() when checklist != null:
return checklist(_that);case EntryContent_Lfg() when lfg != null:
return lfg(_that);case EntryContent_GameServer() when gameServer != null:
return gameServer(_that);case EntryContent_VerificationRequest() when verificationRequest != null:
return verificationRequest(_that);case EntryContent_Redacted() when redacted != null:
return redacted(_that);case EntryContent_UnableToDecrypt() when unableToDecrypt != null:
return unableToDecrypt(_that);case EntryContent_Notice() when notice != null:
return notice(_that);case EntryContent_Joined() when joined != null:
return joined(_that);case EntryContent_Unsupported() when unsupported != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( EntryContent_Text value)  text,required TResult Function( EntryContent_Media value)  media,required TResult Function( EntryContent_Gallery value)  gallery,required TResult Function( EntryContent_Sticker value)  sticker,required TResult Function( EntryContent_Gif value)  gif,required TResult Function( EntryContent_Poll value)  poll,required TResult Function( EntryContent_Location value)  location,required TResult Function( EntryContent_EventAnnouncement value)  eventAnnouncement,required TResult Function( EntryContent_Checklist value)  checklist,required TResult Function( EntryContent_Lfg value)  lfg,required TResult Function( EntryContent_GameServer value)  gameServer,required TResult Function( EntryContent_VerificationRequest value)  verificationRequest,required TResult Function( EntryContent_Redacted value)  redacted,required TResult Function( EntryContent_UnableToDecrypt value)  unableToDecrypt,required TResult Function( EntryContent_Notice value)  notice,required TResult Function( EntryContent_Joined value)  joined,required TResult Function( EntryContent_Unsupported value)  unsupported,}){
final _that = this;
switch (_that) {
case EntryContent_Text():
return text(_that);case EntryContent_Media():
return media(_that);case EntryContent_Gallery():
return gallery(_that);case EntryContent_Sticker():
return sticker(_that);case EntryContent_Gif():
return gif(_that);case EntryContent_Poll():
return poll(_that);case EntryContent_Location():
return location(_that);case EntryContent_EventAnnouncement():
return eventAnnouncement(_that);case EntryContent_Checklist():
return checklist(_that);case EntryContent_Lfg():
return lfg(_that);case EntryContent_GameServer():
return gameServer(_that);case EntryContent_VerificationRequest():
return verificationRequest(_that);case EntryContent_Redacted():
return redacted(_that);case EntryContent_UnableToDecrypt():
return unableToDecrypt(_that);case EntryContent_Notice():
return notice(_that);case EntryContent_Joined():
return joined(_that);case EntryContent_Unsupported():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( EntryContent_Text value)?  text,TResult? Function( EntryContent_Media value)?  media,TResult? Function( EntryContent_Gallery value)?  gallery,TResult? Function( EntryContent_Sticker value)?  sticker,TResult? Function( EntryContent_Gif value)?  gif,TResult? Function( EntryContent_Poll value)?  poll,TResult? Function( EntryContent_Location value)?  location,TResult? Function( EntryContent_EventAnnouncement value)?  eventAnnouncement,TResult? Function( EntryContent_Checklist value)?  checklist,TResult? Function( EntryContent_Lfg value)?  lfg,TResult? Function( EntryContent_GameServer value)?  gameServer,TResult? Function( EntryContent_VerificationRequest value)?  verificationRequest,TResult? Function( EntryContent_Redacted value)?  redacted,TResult? Function( EntryContent_UnableToDecrypt value)?  unableToDecrypt,TResult? Function( EntryContent_Notice value)?  notice,TResult? Function( EntryContent_Joined value)?  joined,TResult? Function( EntryContent_Unsupported value)?  unsupported,}){
final _that = this;
switch (_that) {
case EntryContent_Text() when text != null:
return text(_that);case EntryContent_Media() when media != null:
return media(_that);case EntryContent_Gallery() when gallery != null:
return gallery(_that);case EntryContent_Sticker() when sticker != null:
return sticker(_that);case EntryContent_Gif() when gif != null:
return gif(_that);case EntryContent_Poll() when poll != null:
return poll(_that);case EntryContent_Location() when location != null:
return location(_that);case EntryContent_EventAnnouncement() when eventAnnouncement != null:
return eventAnnouncement(_that);case EntryContent_Checklist() when checklist != null:
return checklist(_that);case EntryContent_Lfg() when lfg != null:
return lfg(_that);case EntryContent_GameServer() when gameServer != null:
return gameServer(_that);case EntryContent_VerificationRequest() when verificationRequest != null:
return verificationRequest(_that);case EntryContent_Redacted() when redacted != null:
return redacted(_that);case EntryContent_UnableToDecrypt() when unableToDecrypt != null:
return unableToDecrypt(_that);case EntryContent_Notice() when notice != null:
return notice(_that);case EntryContent_Joined() when joined != null:
return joined(_that);case EntryContent_Unsupported() when unsupported != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String body,  String? html,  bool emote,  bool notice,  bool edited,  bool emojiOnly,  String? effect)?  text,TResult Function( MediaKind kind,  String filename,  String? caption,  String? captionHtml,  BigInt? size,  String? sourceJson,  int? width,  int? height,  String? mimetype,  BigInt? durationMs,  String? thumbnailJson,  bool animated,  bool voice,  Uint16List? waveform,  String? alt)?  media,TResult Function( String? caption,  String? captionHtml,  List<GalleryPart> items)?  gallery,TResult Function( String body,  String? sourceJson,  int? width,  int? height)?  sticker,TResult Function( ExternalGif field0)?  gif,TResult Function( Poll field0)?  poll,TResult Function( SharedLocation field0)?  location,TResult Function( String serverId,  String event,  String body)?  eventAnnouncement,TResult Function( Checklist field0)?  checklist,TResult Function( LfgGroup field0)?  lfg,TResult Function( GameServerStatus field0)?  gameServer,TResult Function( String to)?  verificationRequest,TResult Function()?  redacted,TResult Function( Undecryptable reason)?  unableToDecrypt,TResult Function( String text,  String? room)?  notice,TResult Function()?  joined,TResult Function( String description)?  unsupported,required TResult orElse(),}) {final _that = this;
switch (_that) {
case EntryContent_Text() when text != null:
return text(_that.body,_that.html,_that.emote,_that.notice,_that.edited,_that.emojiOnly,_that.effect);case EntryContent_Media() when media != null:
return media(_that.kind,_that.filename,_that.caption,_that.captionHtml,_that.size,_that.sourceJson,_that.width,_that.height,_that.mimetype,_that.durationMs,_that.thumbnailJson,_that.animated,_that.voice,_that.waveform,_that.alt);case EntryContent_Gallery() when gallery != null:
return gallery(_that.caption,_that.captionHtml,_that.items);case EntryContent_Sticker() when sticker != null:
return sticker(_that.body,_that.sourceJson,_that.width,_that.height);case EntryContent_Gif() when gif != null:
return gif(_that.field0);case EntryContent_Poll() when poll != null:
return poll(_that.field0);case EntryContent_Location() when location != null:
return location(_that.field0);case EntryContent_EventAnnouncement() when eventAnnouncement != null:
return eventAnnouncement(_that.serverId,_that.event,_that.body);case EntryContent_Checklist() when checklist != null:
return checklist(_that.field0);case EntryContent_Lfg() when lfg != null:
return lfg(_that.field0);case EntryContent_GameServer() when gameServer != null:
return gameServer(_that.field0);case EntryContent_VerificationRequest() when verificationRequest != null:
return verificationRequest(_that.to);case EntryContent_Redacted() when redacted != null:
return redacted();case EntryContent_UnableToDecrypt() when unableToDecrypt != null:
return unableToDecrypt(_that.reason);case EntryContent_Notice() when notice != null:
return notice(_that.text,_that.room);case EntryContent_Joined() when joined != null:
return joined();case EntryContent_Unsupported() when unsupported != null:
return unsupported(_that.description);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String body,  String? html,  bool emote,  bool notice,  bool edited,  bool emojiOnly,  String? effect)  text,required TResult Function( MediaKind kind,  String filename,  String? caption,  String? captionHtml,  BigInt? size,  String? sourceJson,  int? width,  int? height,  String? mimetype,  BigInt? durationMs,  String? thumbnailJson,  bool animated,  bool voice,  Uint16List? waveform,  String? alt)  media,required TResult Function( String? caption,  String? captionHtml,  List<GalleryPart> items)  gallery,required TResult Function( String body,  String? sourceJson,  int? width,  int? height)  sticker,required TResult Function( ExternalGif field0)  gif,required TResult Function( Poll field0)  poll,required TResult Function( SharedLocation field0)  location,required TResult Function( String serverId,  String event,  String body)  eventAnnouncement,required TResult Function( Checklist field0)  checklist,required TResult Function( LfgGroup field0)  lfg,required TResult Function( GameServerStatus field0)  gameServer,required TResult Function( String to)  verificationRequest,required TResult Function()  redacted,required TResult Function( Undecryptable reason)  unableToDecrypt,required TResult Function( String text,  String? room)  notice,required TResult Function()  joined,required TResult Function( String description)  unsupported,}) {final _that = this;
switch (_that) {
case EntryContent_Text():
return text(_that.body,_that.html,_that.emote,_that.notice,_that.edited,_that.emojiOnly,_that.effect);case EntryContent_Media():
return media(_that.kind,_that.filename,_that.caption,_that.captionHtml,_that.size,_that.sourceJson,_that.width,_that.height,_that.mimetype,_that.durationMs,_that.thumbnailJson,_that.animated,_that.voice,_that.waveform,_that.alt);case EntryContent_Gallery():
return gallery(_that.caption,_that.captionHtml,_that.items);case EntryContent_Sticker():
return sticker(_that.body,_that.sourceJson,_that.width,_that.height);case EntryContent_Gif():
return gif(_that.field0);case EntryContent_Poll():
return poll(_that.field0);case EntryContent_Location():
return location(_that.field0);case EntryContent_EventAnnouncement():
return eventAnnouncement(_that.serverId,_that.event,_that.body);case EntryContent_Checklist():
return checklist(_that.field0);case EntryContent_Lfg():
return lfg(_that.field0);case EntryContent_GameServer():
return gameServer(_that.field0);case EntryContent_VerificationRequest():
return verificationRequest(_that.to);case EntryContent_Redacted():
return redacted();case EntryContent_UnableToDecrypt():
return unableToDecrypt(_that.reason);case EntryContent_Notice():
return notice(_that.text,_that.room);case EntryContent_Joined():
return joined();case EntryContent_Unsupported():
return unsupported(_that.description);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String body,  String? html,  bool emote,  bool notice,  bool edited,  bool emojiOnly,  String? effect)?  text,TResult? Function( MediaKind kind,  String filename,  String? caption,  String? captionHtml,  BigInt? size,  String? sourceJson,  int? width,  int? height,  String? mimetype,  BigInt? durationMs,  String? thumbnailJson,  bool animated,  bool voice,  Uint16List? waveform,  String? alt)?  media,TResult? Function( String? caption,  String? captionHtml,  List<GalleryPart> items)?  gallery,TResult? Function( String body,  String? sourceJson,  int? width,  int? height)?  sticker,TResult? Function( ExternalGif field0)?  gif,TResult? Function( Poll field0)?  poll,TResult? Function( SharedLocation field0)?  location,TResult? Function( String serverId,  String event,  String body)?  eventAnnouncement,TResult? Function( Checklist field0)?  checklist,TResult? Function( LfgGroup field0)?  lfg,TResult? Function( GameServerStatus field0)?  gameServer,TResult? Function( String to)?  verificationRequest,TResult? Function()?  redacted,TResult? Function( Undecryptable reason)?  unableToDecrypt,TResult? Function( String text,  String? room)?  notice,TResult? Function()?  joined,TResult? Function( String description)?  unsupported,}) {final _that = this;
switch (_that) {
case EntryContent_Text() when text != null:
return text(_that.body,_that.html,_that.emote,_that.notice,_that.edited,_that.emojiOnly,_that.effect);case EntryContent_Media() when media != null:
return media(_that.kind,_that.filename,_that.caption,_that.captionHtml,_that.size,_that.sourceJson,_that.width,_that.height,_that.mimetype,_that.durationMs,_that.thumbnailJson,_that.animated,_that.voice,_that.waveform,_that.alt);case EntryContent_Gallery() when gallery != null:
return gallery(_that.caption,_that.captionHtml,_that.items);case EntryContent_Sticker() when sticker != null:
return sticker(_that.body,_that.sourceJson,_that.width,_that.height);case EntryContent_Gif() when gif != null:
return gif(_that.field0);case EntryContent_Poll() when poll != null:
return poll(_that.field0);case EntryContent_Location() when location != null:
return location(_that.field0);case EntryContent_EventAnnouncement() when eventAnnouncement != null:
return eventAnnouncement(_that.serverId,_that.event,_that.body);case EntryContent_Checklist() when checklist != null:
return checklist(_that.field0);case EntryContent_Lfg() when lfg != null:
return lfg(_that.field0);case EntryContent_GameServer() when gameServer != null:
return gameServer(_that.field0);case EntryContent_VerificationRequest() when verificationRequest != null:
return verificationRequest(_that.to);case EntryContent_Redacted() when redacted != null:
return redacted();case EntryContent_UnableToDecrypt() when unableToDecrypt != null:
return unableToDecrypt(_that.reason);case EntryContent_Notice() when notice != null:
return notice(_that.text,_that.room);case EntryContent_Joined() when joined != null:
return joined();case EntryContent_Unsupported() when unsupported != null:
return unsupported(_that.description);case _:
  return null;

}
}

}

/// @nodoc


class EntryContent_Text extends EntryContent {
  const EntryContent_Text({required this.body, this.html, required this.emote, required this.notice, required this.edited, required this.emojiOnly, this.effect}): super._();
  

 final  String body;
 final  String? html;
 final  bool emote;
 final  bool notice;
 final  bool edited;
 final  bool emojiOnly;
 final  String? effect;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_TextCopyWith<EntryContent_Text> get copyWith => _$EntryContent_TextCopyWithImpl<EntryContent_Text>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Text&&(identical(other.body, body) || other.body == body)&&(identical(other.html, html) || other.html == html)&&(identical(other.emote, emote) || other.emote == emote)&&(identical(other.notice, notice) || other.notice == notice)&&(identical(other.edited, edited) || other.edited == edited)&&(identical(other.emojiOnly, emojiOnly) || other.emojiOnly == emojiOnly)&&(identical(other.effect, effect) || other.effect == effect));
}


@override
int get hashCode {
    return Object.hash(runtimeType,body,html,emote,notice,edited,emojiOnly,effect);
}

@override
String toString() {
    return 'EntryContent.text(body: $body, html: $html, emote: $emote, notice: $notice, edited: $edited, emojiOnly: $emojiOnly, effect: $effect)';
}


}

/// @nodoc
abstract mixin class $EntryContent_TextCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_TextCopyWith(EntryContent_Text value, $Res Function(EntryContent_Text) _then) = _$EntryContent_TextCopyWithImpl;
@useResult
$Res call({
 String body, String? html, bool emote, bool notice, bool edited, bool emojiOnly, String? effect
});




}
/// @nodoc
class _$EntryContent_TextCopyWithImpl<$Res>
    implements $EntryContent_TextCopyWith<$Res> {
  _$EntryContent_TextCopyWithImpl(this._self, this._then);

  final EntryContent_Text _self;
  final $Res Function(EntryContent_Text) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? body = null,Object? html = freezed,Object? emote = null,Object? notice = null,Object? edited = null,Object? emojiOnly = null,Object? effect = freezed,}) {
  return _then(EntryContent_Text(
body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,html: freezed == html ? _self.html : html // ignore: cast_nullable_to_non_nullable
as String?,emote: null == emote ? _self.emote : emote // ignore: cast_nullable_to_non_nullable
as bool,notice: null == notice ? _self.notice : notice // ignore: cast_nullable_to_non_nullable
as bool,edited: null == edited ? _self.edited : edited // ignore: cast_nullable_to_non_nullable
as bool,emojiOnly: null == emojiOnly ? _self.emojiOnly : emojiOnly // ignore: cast_nullable_to_non_nullable
as bool,effect: freezed == effect ? _self.effect : effect // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class EntryContent_Media extends EntryContent {
  const EntryContent_Media({required this.kind, required this.filename, this.caption, this.captionHtml, this.size, this.sourceJson, this.width, this.height, this.mimetype, this.durationMs, this.thumbnailJson, required this.animated, required this.voice, this.waveform, this.alt}): super._();
  

 final  MediaKind kind;
 final  String filename;
 final  String? caption;
 final  String? captionHtml;
 final  BigInt? size;
 final  String? sourceJson;
 final  int? width;
 final  int? height;
 final  String? mimetype;
 final  BigInt? durationMs;
 final  String? thumbnailJson;
 final  bool animated;
/// A voice message, recorded to be heard.
 final  bool voice;
/// Loudness over time, each 0 to 1024.
 final  Uint16List? waveform;
/// A picture's description for those who can't see it.
 final  String? alt;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_MediaCopyWith<EntryContent_Media> get copyWith => _$EntryContent_MediaCopyWithImpl<EntryContent_Media>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Media&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.filename, filename) || other.filename == filename)&&(identical(other.caption, caption) || other.caption == caption)&&(identical(other.captionHtml, captionHtml) || other.captionHtml == captionHtml)&&(identical(other.size, size) || other.size == size)&&(identical(other.sourceJson, sourceJson) || other.sourceJson == sourceJson)&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height)&&(identical(other.mimetype, mimetype) || other.mimetype == mimetype)&&(identical(other.durationMs, durationMs) || other.durationMs == durationMs)&&(identical(other.thumbnailJson, thumbnailJson) || other.thumbnailJson == thumbnailJson)&&(identical(other.animated, animated) || other.animated == animated)&&(identical(other.voice, voice) || other.voice == voice)&&const DeepCollectionEquality().equals(other.waveform, waveform)&&(identical(other.alt, alt) || other.alt == alt));
}


@override
int get hashCode {
    return Object.hash(runtimeType,kind,filename,caption,captionHtml,size,sourceJson,width,height,mimetype,durationMs,thumbnailJson,animated,voice,const DeepCollectionEquality().hash(waveform),alt);
}

@override
String toString() {
    return 'EntryContent.media(kind: $kind, filename: $filename, caption: $caption, captionHtml: $captionHtml, size: $size, sourceJson: $sourceJson, width: $width, height: $height, mimetype: $mimetype, durationMs: $durationMs, thumbnailJson: $thumbnailJson, animated: $animated, voice: $voice, waveform: $waveform, alt: $alt)';
}


}

/// @nodoc
abstract mixin class $EntryContent_MediaCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_MediaCopyWith(EntryContent_Media value, $Res Function(EntryContent_Media) _then) = _$EntryContent_MediaCopyWithImpl;
@useResult
$Res call({
 MediaKind kind, String filename, String? caption, String? captionHtml, BigInt? size, String? sourceJson, int? width, int? height, String? mimetype, BigInt? durationMs, String? thumbnailJson, bool animated, bool voice, Uint16List? waveform, String? alt
});




}
/// @nodoc
class _$EntryContent_MediaCopyWithImpl<$Res>
    implements $EntryContent_MediaCopyWith<$Res> {
  _$EntryContent_MediaCopyWithImpl(this._self, this._then);

  final EntryContent_Media _self;
  final $Res Function(EntryContent_Media) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? filename = null,Object? caption = freezed,Object? captionHtml = freezed,Object? size = freezed,Object? sourceJson = freezed,Object? width = freezed,Object? height = freezed,Object? mimetype = freezed,Object? durationMs = freezed,Object? thumbnailJson = freezed,Object? animated = null,Object? voice = null,Object? waveform = freezed,Object? alt = freezed,}) {
  return _then(EntryContent_Media(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as MediaKind,filename: null == filename ? _self.filename : filename // ignore: cast_nullable_to_non_nullable
as String,caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,captionHtml: freezed == captionHtml ? _self.captionHtml : captionHtml // ignore: cast_nullable_to_non_nullable
as String?,size: freezed == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as BigInt?,sourceJson: freezed == sourceJson ? _self.sourceJson : sourceJson // ignore: cast_nullable_to_non_nullable
as String?,width: freezed == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int?,height: freezed == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int?,mimetype: freezed == mimetype ? _self.mimetype : mimetype // ignore: cast_nullable_to_non_nullable
as String?,durationMs: freezed == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as BigInt?,thumbnailJson: freezed == thumbnailJson ? _self.thumbnailJson : thumbnailJson // ignore: cast_nullable_to_non_nullable
as String?,animated: null == animated ? _self.animated : animated // ignore: cast_nullable_to_non_nullable
as bool,voice: null == voice ? _self.voice : voice // ignore: cast_nullable_to_non_nullable
as bool,waveform: freezed == waveform ? _self.waveform : waveform // ignore: cast_nullable_to_non_nullable
as Uint16List?,alt: freezed == alt ? _self.alt : alt // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class EntryContent_Gallery extends EntryContent {
  const EntryContent_Gallery({this.caption, this.captionHtml, required  List<GalleryPart> items}): _items = items,super._();
  

 final  String? caption;
 final  String? captionHtml;
 final  List<GalleryPart> _items;
 List<GalleryPart> get items {
  if (_items is EqualUnmodifiableListView) return _items;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_items);
}


/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_GalleryCopyWith<EntryContent_Gallery> get copyWith => _$EntryContent_GalleryCopyWithImpl<EntryContent_Gallery>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Gallery&&(identical(other.caption, caption) || other.caption == caption)&&(identical(other.captionHtml, captionHtml) || other.captionHtml == captionHtml)&&const DeepCollectionEquality().equals(other.items, _items));
}


@override
int get hashCode {
    return Object.hash(runtimeType,caption,captionHtml,const DeepCollectionEquality().hash(_items));
}

@override
String toString() {
    return 'EntryContent.gallery(caption: $caption, captionHtml: $captionHtml, items: $items)';
}


}

/// @nodoc
abstract mixin class $EntryContent_GalleryCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_GalleryCopyWith(EntryContent_Gallery value, $Res Function(EntryContent_Gallery) _then) = _$EntryContent_GalleryCopyWithImpl;
@useResult
$Res call({
 String? caption, String? captionHtml, List<GalleryPart> items
});




}
/// @nodoc
class _$EntryContent_GalleryCopyWithImpl<$Res>
    implements $EntryContent_GalleryCopyWith<$Res> {
  _$EntryContent_GalleryCopyWithImpl(this._self, this._then);

  final EntryContent_Gallery _self;
  final $Res Function(EntryContent_Gallery) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? caption = freezed,Object? captionHtml = freezed,Object? items = null,}) {
  return _then(EntryContent_Gallery(
caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,captionHtml: freezed == captionHtml ? _self.captionHtml : captionHtml // ignore: cast_nullable_to_non_nullable
as String?,items: null == items ? _self._items : items // ignore: cast_nullable_to_non_nullable
as List<GalleryPart>,
  ));
}


}

/// @nodoc


class EntryContent_Sticker extends EntryContent {
  const EntryContent_Sticker({required this.body, this.sourceJson, this.width, this.height}): super._();
  

 final  String body;
 final  String? sourceJson;
 final  int? width;
 final  int? height;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_StickerCopyWith<EntryContent_Sticker> get copyWith => _$EntryContent_StickerCopyWithImpl<EntryContent_Sticker>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Sticker&&(identical(other.body, body) || other.body == body)&&(identical(other.sourceJson, sourceJson) || other.sourceJson == sourceJson)&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height));
}


@override
int get hashCode {
    return Object.hash(runtimeType,body,sourceJson,width,height);
}

@override
String toString() {
    return 'EntryContent.sticker(body: $body, sourceJson: $sourceJson, width: $width, height: $height)';
}


}

/// @nodoc
abstract mixin class $EntryContent_StickerCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_StickerCopyWith(EntryContent_Sticker value, $Res Function(EntryContent_Sticker) _then) = _$EntryContent_StickerCopyWithImpl;
@useResult
$Res call({
 String body, String? sourceJson, int? width, int? height
});




}
/// @nodoc
class _$EntryContent_StickerCopyWithImpl<$Res>
    implements $EntryContent_StickerCopyWith<$Res> {
  _$EntryContent_StickerCopyWithImpl(this._self, this._then);

  final EntryContent_Sticker _self;
  final $Res Function(EntryContent_Sticker) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? body = null,Object? sourceJson = freezed,Object? width = freezed,Object? height = freezed,}) {
  return _then(EntryContent_Sticker(
body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,sourceJson: freezed == sourceJson ? _self.sourceJson : sourceJson // ignore: cast_nullable_to_non_nullable
as String?,width: freezed == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int?,height: freezed == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}

/// @nodoc


class EntryContent_Gif extends EntryContent {
  const EntryContent_Gif(this.field0): super._();
  

 final  ExternalGif field0;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_GifCopyWith<EntryContent_Gif> get copyWith => _$EntryContent_GifCopyWithImpl<EntryContent_Gif>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Gif&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EntryContent.gif(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EntryContent_GifCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_GifCopyWith(EntryContent_Gif value, $Res Function(EntryContent_Gif) _then) = _$EntryContent_GifCopyWithImpl;
@useResult
$Res call({
 ExternalGif field0
});




}
/// @nodoc
class _$EntryContent_GifCopyWithImpl<$Res>
    implements $EntryContent_GifCopyWith<$Res> {
  _$EntryContent_GifCopyWithImpl(this._self, this._then);

  final EntryContent_Gif _self;
  final $Res Function(EntryContent_Gif) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EntryContent_Gif(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as ExternalGif,
  ));
}


}

/// @nodoc


class EntryContent_Poll extends EntryContent {
  const EntryContent_Poll(this.field0): super._();
  

 final  Poll field0;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_PollCopyWith<EntryContent_Poll> get copyWith => _$EntryContent_PollCopyWithImpl<EntryContent_Poll>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Poll&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EntryContent.poll(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EntryContent_PollCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_PollCopyWith(EntryContent_Poll value, $Res Function(EntryContent_Poll) _then) = _$EntryContent_PollCopyWithImpl;
@useResult
$Res call({
 Poll field0
});




}
/// @nodoc
class _$EntryContent_PollCopyWithImpl<$Res>
    implements $EntryContent_PollCopyWith<$Res> {
  _$EntryContent_PollCopyWithImpl(this._self, this._then);

  final EntryContent_Poll _self;
  final $Res Function(EntryContent_Poll) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EntryContent_Poll(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as Poll,
  ));
}


}

/// @nodoc


class EntryContent_Location extends EntryContent {
  const EntryContent_Location(this.field0): super._();
  

 final  SharedLocation field0;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_LocationCopyWith<EntryContent_Location> get copyWith => _$EntryContent_LocationCopyWithImpl<EntryContent_Location>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Location&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EntryContent.location(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EntryContent_LocationCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_LocationCopyWith(EntryContent_Location value, $Res Function(EntryContent_Location) _then) = _$EntryContent_LocationCopyWithImpl;
@useResult
$Res call({
 SharedLocation field0
});




}
/// @nodoc
class _$EntryContent_LocationCopyWithImpl<$Res>
    implements $EntryContent_LocationCopyWith<$Res> {
  _$EntryContent_LocationCopyWithImpl(this._self, this._then);

  final EntryContent_Location _self;
  final $Res Function(EntryContent_Location) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EntryContent_Location(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as SharedLocation,
  ));
}


}

/// @nodoc


class EntryContent_EventAnnouncement extends EntryContent {
  const EntryContent_EventAnnouncement({required this.serverId, required this.event, required this.body}): super._();
  

 final  String serverId;
 final  String event;
 final  String body;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_EventAnnouncementCopyWith<EntryContent_EventAnnouncement> get copyWith => _$EntryContent_EventAnnouncementCopyWithImpl<EntryContent_EventAnnouncement>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_EventAnnouncement&&(identical(other.serverId, serverId) || other.serverId == serverId)&&(identical(other.event, event) || other.event == event)&&(identical(other.body, body) || other.body == body));
}


@override
int get hashCode {
    return Object.hash(runtimeType,serverId,event,body);
}

@override
String toString() {
    return 'EntryContent.eventAnnouncement(serverId: $serverId, event: $event, body: $body)';
}


}

/// @nodoc
abstract mixin class $EntryContent_EventAnnouncementCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_EventAnnouncementCopyWith(EntryContent_EventAnnouncement value, $Res Function(EntryContent_EventAnnouncement) _then) = _$EntryContent_EventAnnouncementCopyWithImpl;
@useResult
$Res call({
 String serverId, String event, String body
});




}
/// @nodoc
class _$EntryContent_EventAnnouncementCopyWithImpl<$Res>
    implements $EntryContent_EventAnnouncementCopyWith<$Res> {
  _$EntryContent_EventAnnouncementCopyWithImpl(this._self, this._then);

  final EntryContent_EventAnnouncement _self;
  final $Res Function(EntryContent_EventAnnouncement) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? serverId = null,Object? event = null,Object? body = null,}) {
  return _then(EntryContent_EventAnnouncement(
serverId: null == serverId ? _self.serverId : serverId // ignore: cast_nullable_to_non_nullable
as String,event: null == event ? _self.event : event // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class EntryContent_Checklist extends EntryContent {
  const EntryContent_Checklist(this.field0): super._();
  

 final  Checklist field0;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_ChecklistCopyWith<EntryContent_Checklist> get copyWith => _$EntryContent_ChecklistCopyWithImpl<EntryContent_Checklist>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Checklist&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EntryContent.checklist(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EntryContent_ChecklistCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_ChecklistCopyWith(EntryContent_Checklist value, $Res Function(EntryContent_Checklist) _then) = _$EntryContent_ChecklistCopyWithImpl;
@useResult
$Res call({
 Checklist field0
});




}
/// @nodoc
class _$EntryContent_ChecklistCopyWithImpl<$Res>
    implements $EntryContent_ChecklistCopyWith<$Res> {
  _$EntryContent_ChecklistCopyWithImpl(this._self, this._then);

  final EntryContent_Checklist _self;
  final $Res Function(EntryContent_Checklist) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EntryContent_Checklist(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as Checklist,
  ));
}


}

/// @nodoc


class EntryContent_Lfg extends EntryContent {
  const EntryContent_Lfg(this.field0): super._();
  

 final  LfgGroup field0;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_LfgCopyWith<EntryContent_Lfg> get copyWith => _$EntryContent_LfgCopyWithImpl<EntryContent_Lfg>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Lfg&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EntryContent.lfg(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EntryContent_LfgCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_LfgCopyWith(EntryContent_Lfg value, $Res Function(EntryContent_Lfg) _then) = _$EntryContent_LfgCopyWithImpl;
@useResult
$Res call({
 LfgGroup field0
});




}
/// @nodoc
class _$EntryContent_LfgCopyWithImpl<$Res>
    implements $EntryContent_LfgCopyWith<$Res> {
  _$EntryContent_LfgCopyWithImpl(this._self, this._then);

  final EntryContent_Lfg _self;
  final $Res Function(EntryContent_Lfg) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EntryContent_Lfg(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as LfgGroup,
  ));
}


}

/// @nodoc


class EntryContent_GameServer extends EntryContent {
  const EntryContent_GameServer(this.field0): super._();
  

 final  GameServerStatus field0;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_GameServerCopyWith<EntryContent_GameServer> get copyWith => _$EntryContent_GameServerCopyWithImpl<EntryContent_GameServer>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_GameServer&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'EntryContent.gameServer(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $EntryContent_GameServerCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_GameServerCopyWith(EntryContent_GameServer value, $Res Function(EntryContent_GameServer) _then) = _$EntryContent_GameServerCopyWithImpl;
@useResult
$Res call({
 GameServerStatus field0
});




}
/// @nodoc
class _$EntryContent_GameServerCopyWithImpl<$Res>
    implements $EntryContent_GameServerCopyWith<$Res> {
  _$EntryContent_GameServerCopyWithImpl(this._self, this._then);

  final EntryContent_GameServer _self;
  final $Res Function(EntryContent_GameServer) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(EntryContent_GameServer(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as GameServerStatus,
  ));
}


}

/// @nodoc


class EntryContent_VerificationRequest extends EntryContent {
  const EntryContent_VerificationRequest({required this.to}): super._();
  

 final  String to;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_VerificationRequestCopyWith<EntryContent_VerificationRequest> get copyWith => _$EntryContent_VerificationRequestCopyWithImpl<EntryContent_VerificationRequest>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_VerificationRequest&&(identical(other.to, to) || other.to == to));
}


@override
int get hashCode {
    return Object.hash(runtimeType,to);
}

@override
String toString() {
    return 'EntryContent.verificationRequest(to: $to)';
}


}

/// @nodoc
abstract mixin class $EntryContent_VerificationRequestCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_VerificationRequestCopyWith(EntryContent_VerificationRequest value, $Res Function(EntryContent_VerificationRequest) _then) = _$EntryContent_VerificationRequestCopyWithImpl;
@useResult
$Res call({
 String to
});




}
/// @nodoc
class _$EntryContent_VerificationRequestCopyWithImpl<$Res>
    implements $EntryContent_VerificationRequestCopyWith<$Res> {
  _$EntryContent_VerificationRequestCopyWithImpl(this._self, this._then);

  final EntryContent_VerificationRequest _self;
  final $Res Function(EntryContent_VerificationRequest) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? to = null,}) {
  return _then(EntryContent_VerificationRequest(
to: null == to ? _self.to : to // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class EntryContent_Redacted extends EntryContent {
  const EntryContent_Redacted(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Redacted);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EntryContent.redacted()';
}


}




/// @nodoc


class EntryContent_UnableToDecrypt extends EntryContent {
  const EntryContent_UnableToDecrypt({required this.reason}): super._();
  

 final  Undecryptable reason;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_UnableToDecryptCopyWith<EntryContent_UnableToDecrypt> get copyWith => _$EntryContent_UnableToDecryptCopyWithImpl<EntryContent_UnableToDecrypt>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_UnableToDecrypt&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,reason);
}

@override
String toString() {
    return 'EntryContent.unableToDecrypt(reason: $reason)';
}


}

/// @nodoc
abstract mixin class $EntryContent_UnableToDecryptCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_UnableToDecryptCopyWith(EntryContent_UnableToDecrypt value, $Res Function(EntryContent_UnableToDecrypt) _then) = _$EntryContent_UnableToDecryptCopyWithImpl;
@useResult
$Res call({
 Undecryptable reason
});




}
/// @nodoc
class _$EntryContent_UnableToDecryptCopyWithImpl<$Res>
    implements $EntryContent_UnableToDecryptCopyWith<$Res> {
  _$EntryContent_UnableToDecryptCopyWithImpl(this._self, this._then);

  final EntryContent_UnableToDecrypt _self;
  final $Res Function(EntryContent_UnableToDecrypt) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,}) {
  return _then(EntryContent_UnableToDecrypt(
reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as Undecryptable,
  ));
}


}

/// @nodoc


class EntryContent_Notice extends EntryContent {
  const EntryContent_Notice({required this.text, this.room}): super._();
  

 final  String text;
 final  String? room;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_NoticeCopyWith<EntryContent_Notice> get copyWith => _$EntryContent_NoticeCopyWithImpl<EntryContent_Notice>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Notice&&(identical(other.text, text) || other.text == text)&&(identical(other.room, room) || other.room == room));
}


@override
int get hashCode {
    return Object.hash(runtimeType,text,room);
}

@override
String toString() {
    return 'EntryContent.notice(text: $text, room: $room)';
}


}

/// @nodoc
abstract mixin class $EntryContent_NoticeCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_NoticeCopyWith(EntryContent_Notice value, $Res Function(EntryContent_Notice) _then) = _$EntryContent_NoticeCopyWithImpl;
@useResult
$Res call({
 String text, String? room
});




}
/// @nodoc
class _$EntryContent_NoticeCopyWithImpl<$Res>
    implements $EntryContent_NoticeCopyWith<$Res> {
  _$EntryContent_NoticeCopyWithImpl(this._self, this._then);

  final EntryContent_Notice _self;
  final $Res Function(EntryContent_Notice) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? text = null,Object? room = freezed,}) {
  return _then(EntryContent_Notice(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,room: freezed == room ? _self.room : room // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class EntryContent_Joined extends EntryContent {
  const EntryContent_Joined(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Joined);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'EntryContent.joined()';
}


}




/// @nodoc


class EntryContent_Unsupported extends EntryContent {
  const EntryContent_Unsupported({required this.description}): super._();
  

 final  String description;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EntryContent_UnsupportedCopyWith<EntryContent_Unsupported> get copyWith => _$EntryContent_UnsupportedCopyWithImpl<EntryContent_Unsupported>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is EntryContent_Unsupported&&(identical(other.description, description) || other.description == description));
}


@override
int get hashCode {
    return Object.hash(runtimeType,description);
}

@override
String toString() {
    return 'EntryContent.unsupported(description: $description)';
}


}

/// @nodoc
abstract mixin class $EntryContent_UnsupportedCopyWith<$Res> implements $EntryContentCopyWith<$Res> {
  factory $EntryContent_UnsupportedCopyWith(EntryContent_Unsupported value, $Res Function(EntryContent_Unsupported) _then) = _$EntryContent_UnsupportedCopyWithImpl;
@useResult
$Res call({
 String description
});




}
/// @nodoc
class _$EntryContent_UnsupportedCopyWithImpl<$Res>
    implements $EntryContent_UnsupportedCopyWith<$Res> {
  _$EntryContent_UnsupportedCopyWithImpl(this._self, this._then);

  final EntryContent_Unsupported _self;
  final $Res Function(EntryContent_Unsupported) _then;

/// Create a copy of EntryContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? description = null,}) {
  return _then(EntryContent_Unsupported(
description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$ItemId {

 String get field0;
/// Create a copy of ItemId
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ItemIdCopyWith<ItemId> get copyWith => _$ItemIdCopyWithImpl<ItemId>(this as ItemId, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ItemId;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ItemId&&(identical(other.field0, _this.field0) || other.field0 == _this.field0));
}


@override
int get hashCode {
  final _this = this as ItemId;
  return Object.hash(runtimeType,_this.field0);
}

@override
String toString() {
  final _this = this as ItemId;
  return 'ItemId(field0: ${_this.field0})';
}


}

/// @nodoc
abstract mixin class $ItemIdCopyWith<$Res>  {
  factory $ItemIdCopyWith(ItemId value, $Res Function(ItemId) _then) = _$ItemIdCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$ItemIdCopyWithImpl<$Res>
    implements $ItemIdCopyWith<$Res> {
  _$ItemIdCopyWithImpl(this._self, this._then);

  final ItemId _self;
  final $Res Function(ItemId) _then;

/// Create a copy of ItemId
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? field0 = null,}) {
  return _then(_self.copyWith(
field0: null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ItemId].
extension ItemIdPatterns on ItemId {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ItemId_Event value)?  event,TResult Function( ItemId_Transaction value)?  transaction,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ItemId_Event() when event != null:
return event(_that);case ItemId_Transaction() when transaction != null:
return transaction(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ItemId_Event value)  event,required TResult Function( ItemId_Transaction value)  transaction,}){
final _that = this;
switch (_that) {
case ItemId_Event():
return event(_that);case ItemId_Transaction():
return transaction(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ItemId_Event value)?  event,TResult? Function( ItemId_Transaction value)?  transaction,}){
final _that = this;
switch (_that) {
case ItemId_Event() when event != null:
return event(_that);case ItemId_Transaction() when transaction != null:
return transaction(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String field0)?  event,TResult Function( String field0)?  transaction,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ItemId_Event() when event != null:
return event(_that.field0);case ItemId_Transaction() when transaction != null:
return transaction(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String field0)  event,required TResult Function( String field0)  transaction,}) {final _that = this;
switch (_that) {
case ItemId_Event():
return event(_that.field0);case ItemId_Transaction():
return transaction(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String field0)?  event,TResult? Function( String field0)?  transaction,}) {final _that = this;
switch (_that) {
case ItemId_Event() when event != null:
return event(_that.field0);case ItemId_Transaction() when transaction != null:
return transaction(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class ItemId_Event extends ItemId {
  const ItemId_Event(this.field0): super._();
  

@override final  String field0;

/// Create a copy of ItemId
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ItemId_EventCopyWith<ItemId_Event> get copyWith => _$ItemId_EventCopyWithImpl<ItemId_Event>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ItemId_Event&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ItemId.event(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ItemId_EventCopyWith<$Res> implements $ItemIdCopyWith<$Res> {
  factory $ItemId_EventCopyWith(ItemId_Event value, $Res Function(ItemId_Event) _then) = _$ItemId_EventCopyWithImpl;
@override @useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$ItemId_EventCopyWithImpl<$Res>
    implements $ItemId_EventCopyWith<$Res> {
  _$ItemId_EventCopyWithImpl(this._self, this._then);

  final ItemId_Event _self;
  final $Res Function(ItemId_Event) _then;

/// Create a copy of ItemId
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(ItemId_Event(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class ItemId_Transaction extends ItemId {
  const ItemId_Transaction(this.field0): super._();
  

@override final  String field0;

/// Create a copy of ItemId
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ItemId_TransactionCopyWith<ItemId_Transaction> get copyWith => _$ItemId_TransactionCopyWithImpl<ItemId_Transaction>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ItemId_Transaction&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'ItemId.transaction(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $ItemId_TransactionCopyWith<$Res> implements $ItemIdCopyWith<$Res> {
  factory $ItemId_TransactionCopyWith(ItemId_Transaction value, $Res Function(ItemId_Transaction) _then) = _$ItemId_TransactionCopyWithImpl;
@override @useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$ItemId_TransactionCopyWithImpl<$Res>
    implements $ItemId_TransactionCopyWith<$Res> {
  _$ItemId_TransactionCopyWithImpl(this._self, this._then);

  final ItemId_Transaction _self;
  final $Res Function(ItemId_Transaction) _then;

/// Create a copy of ItemId
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(ItemId_Transaction(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$PromptAnswer {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PromptAnswer);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PromptAnswer()';
}


}

/// @nodoc
class $PromptAnswerCopyWith<$Res>  {
$PromptAnswerCopyWith(PromptAnswer _, $Res Function(PromptAnswer) __);
}


/// Adds pattern-matching-related methods to [PromptAnswer].
extension PromptAnswerPatterns on PromptAnswer {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( PromptAnswer_Pressed value)?  pressed,TResult Function( PromptAnswer_Typed value)?  typed,TResult Function( PromptAnswer_Picked value)?  picked,TResult Function( PromptAnswer_Filled value)?  filled,required TResult orElse(),}){
final _that = this;
switch (_that) {
case PromptAnswer_Pressed() when pressed != null:
return pressed(_that);case PromptAnswer_Typed() when typed != null:
return typed(_that);case PromptAnswer_Picked() when picked != null:
return picked(_that);case PromptAnswer_Filled() when filled != null:
return filled(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( PromptAnswer_Pressed value)  pressed,required TResult Function( PromptAnswer_Typed value)  typed,required TResult Function( PromptAnswer_Picked value)  picked,required TResult Function( PromptAnswer_Filled value)  filled,}){
final _that = this;
switch (_that) {
case PromptAnswer_Pressed():
return pressed(_that);case PromptAnswer_Typed():
return typed(_that);case PromptAnswer_Picked():
return picked(_that);case PromptAnswer_Filled():
return filled(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( PromptAnswer_Pressed value)?  pressed,TResult? Function( PromptAnswer_Typed value)?  typed,TResult? Function( PromptAnswer_Picked value)?  picked,TResult? Function( PromptAnswer_Filled value)?  filled,}){
final _that = this;
switch (_that) {
case PromptAnswer_Pressed() when pressed != null:
return pressed(_that);case PromptAnswer_Typed() when typed != null:
return typed(_that);case PromptAnswer_Picked() when picked != null:
return picked(_that);case PromptAnswer_Filled() when filled != null:
return filled(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  pressed,TResult Function( String text)?  typed,TResult Function( List<String> ids)?  picked,TResult Function( List<PromptFieldValue> fields)?  filled,required TResult orElse(),}) {final _that = this;
switch (_that) {
case PromptAnswer_Pressed() when pressed != null:
return pressed();case PromptAnswer_Typed() when typed != null:
return typed(_that.text);case PromptAnswer_Picked() when picked != null:
return picked(_that.ids);case PromptAnswer_Filled() when filled != null:
return filled(_that.fields);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  pressed,required TResult Function( String text)  typed,required TResult Function( List<String> ids)  picked,required TResult Function( List<PromptFieldValue> fields)  filled,}) {final _that = this;
switch (_that) {
case PromptAnswer_Pressed():
return pressed();case PromptAnswer_Typed():
return typed(_that.text);case PromptAnswer_Picked():
return picked(_that.ids);case PromptAnswer_Filled():
return filled(_that.fields);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  pressed,TResult? Function( String text)?  typed,TResult? Function( List<String> ids)?  picked,TResult? Function( List<PromptFieldValue> fields)?  filled,}) {final _that = this;
switch (_that) {
case PromptAnswer_Pressed() when pressed != null:
return pressed();case PromptAnswer_Typed() when typed != null:
return typed(_that.text);case PromptAnswer_Picked() when picked != null:
return picked(_that.ids);case PromptAnswer_Filled() when filled != null:
return filled(_that.fields);case _:
  return null;

}
}

}

/// @nodoc


class PromptAnswer_Pressed extends PromptAnswer {
  const PromptAnswer_Pressed(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PromptAnswer_Pressed);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PromptAnswer.pressed()';
}


}




/// @nodoc


class PromptAnswer_Typed extends PromptAnswer {
  const PromptAnswer_Typed({required this.text}): super._();
  

 final  String text;

/// Create a copy of PromptAnswer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PromptAnswer_TypedCopyWith<PromptAnswer_Typed> get copyWith => _$PromptAnswer_TypedCopyWithImpl<PromptAnswer_Typed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PromptAnswer_Typed&&(identical(other.text, text) || other.text == text));
}


@override
int get hashCode {
    return Object.hash(runtimeType,text);
}

@override
String toString() {
    return 'PromptAnswer.typed(text: $text)';
}


}

/// @nodoc
abstract mixin class $PromptAnswer_TypedCopyWith<$Res> implements $PromptAnswerCopyWith<$Res> {
  factory $PromptAnswer_TypedCopyWith(PromptAnswer_Typed value, $Res Function(PromptAnswer_Typed) _then) = _$PromptAnswer_TypedCopyWithImpl;
@useResult
$Res call({
 String text
});




}
/// @nodoc
class _$PromptAnswer_TypedCopyWithImpl<$Res>
    implements $PromptAnswer_TypedCopyWith<$Res> {
  _$PromptAnswer_TypedCopyWithImpl(this._self, this._then);

  final PromptAnswer_Typed _self;
  final $Res Function(PromptAnswer_Typed) _then;

/// Create a copy of PromptAnswer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? text = null,}) {
  return _then(PromptAnswer_Typed(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class PromptAnswer_Picked extends PromptAnswer {
  const PromptAnswer_Picked({required  List<String> ids}): _ids = ids,super._();
  

 final  List<String> _ids;
 List<String> get ids {
  if (_ids is EqualUnmodifiableListView) return _ids;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ids);
}


/// Create a copy of PromptAnswer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PromptAnswer_PickedCopyWith<PromptAnswer_Picked> get copyWith => _$PromptAnswer_PickedCopyWithImpl<PromptAnswer_Picked>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PromptAnswer_Picked&&const DeepCollectionEquality().equals(other.ids, _ids));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_ids));
}

@override
String toString() {
    return 'PromptAnswer.picked(ids: $ids)';
}


}

/// @nodoc
abstract mixin class $PromptAnswer_PickedCopyWith<$Res> implements $PromptAnswerCopyWith<$Res> {
  factory $PromptAnswer_PickedCopyWith(PromptAnswer_Picked value, $Res Function(PromptAnswer_Picked) _then) = _$PromptAnswer_PickedCopyWithImpl;
@useResult
$Res call({
 List<String> ids
});




}
/// @nodoc
class _$PromptAnswer_PickedCopyWithImpl<$Res>
    implements $PromptAnswer_PickedCopyWith<$Res> {
  _$PromptAnswer_PickedCopyWithImpl(this._self, this._then);

  final PromptAnswer_Picked _self;
  final $Res Function(PromptAnswer_Picked) _then;

/// Create a copy of PromptAnswer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? ids = null,}) {
  return _then(PromptAnswer_Picked(
ids: null == ids ? _self._ids : ids // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

/// @nodoc


class PromptAnswer_Filled extends PromptAnswer {
  const PromptAnswer_Filled({required  List<PromptFieldValue> fields}): _fields = fields,super._();
  

 final  List<PromptFieldValue> _fields;
 List<PromptFieldValue> get fields {
  if (_fields is EqualUnmodifiableListView) return _fields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fields);
}


/// Create a copy of PromptAnswer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PromptAnswer_FilledCopyWith<PromptAnswer_Filled> get copyWith => _$PromptAnswer_FilledCopyWithImpl<PromptAnswer_Filled>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PromptAnswer_Filled&&const DeepCollectionEquality().equals(other.fields, _fields));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_fields));
}

@override
String toString() {
    return 'PromptAnswer.filled(fields: $fields)';
}


}

/// @nodoc
abstract mixin class $PromptAnswer_FilledCopyWith<$Res> implements $PromptAnswerCopyWith<$Res> {
  factory $PromptAnswer_FilledCopyWith(PromptAnswer_Filled value, $Res Function(PromptAnswer_Filled) _then) = _$PromptAnswer_FilledCopyWithImpl;
@useResult
$Res call({
 List<PromptFieldValue> fields
});




}
/// @nodoc
class _$PromptAnswer_FilledCopyWithImpl<$Res>
    implements $PromptAnswer_FilledCopyWith<$Res> {
  _$PromptAnswer_FilledCopyWithImpl(this._self, this._then);

  final PromptAnswer_Filled _self;
  final $Res Function(PromptAnswer_Filled) _then;

/// Create a copy of PromptAnswer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fields = null,}) {
  return _then(PromptAnswer_Filled(
fields: null == fields ? _self._fields : fields // ignore: cast_nullable_to_non_nullable
as List<PromptFieldValue>,
  ));
}


}

/// @nodoc
mixin _$SendState {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SendState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SendState()';
}


}

/// @nodoc
class $SendStateCopyWith<$Res>  {
$SendStateCopyWith(SendState _, $Res Function(SendState) __);
}


/// Adds pattern-matching-related methods to [SendState].
extension SendStatePatterns on SendState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SendState_Sent value)?  sent,TResult Function( SendState_Sending value)?  sending,TResult Function( SendState_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SendState_Sent() when sent != null:
return sent(_that);case SendState_Sending() when sending != null:
return sending(_that);case SendState_Failed() when failed != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SendState_Sent value)  sent,required TResult Function( SendState_Sending value)  sending,required TResult Function( SendState_Failed value)  failed,}){
final _that = this;
switch (_that) {
case SendState_Sent():
return sent(_that);case SendState_Sending():
return sending(_that);case SendState_Failed():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SendState_Sent value)?  sent,TResult? Function( SendState_Sending value)?  sending,TResult? Function( SendState_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case SendState_Sent() when sent != null:
return sent(_that);case SendState_Sending() when sending != null:
return sending(_that);case SendState_Failed() when failed != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  sent,TResult Function( BigInt sent,  BigInt total)?  sending,TResult Function( String message,  bool recoverable)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SendState_Sent() when sent != null:
return sent();case SendState_Sending() when sending != null:
return sending(_that.sent,_that.total);case SendState_Failed() when failed != null:
return failed(_that.message,_that.recoverable);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  sent,required TResult Function( BigInt sent,  BigInt total)  sending,required TResult Function( String message,  bool recoverable)  failed,}) {final _that = this;
switch (_that) {
case SendState_Sent():
return sent();case SendState_Sending():
return sending(_that.sent,_that.total);case SendState_Failed():
return failed(_that.message,_that.recoverable);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  sent,TResult? Function( BigInt sent,  BigInt total)?  sending,TResult? Function( String message,  bool recoverable)?  failed,}) {final _that = this;
switch (_that) {
case SendState_Sent() when sent != null:
return sent();case SendState_Sending() when sending != null:
return sending(_that.sent,_that.total);case SendState_Failed() when failed != null:
return failed(_that.message,_that.recoverable);case _:
  return null;

}
}

}

/// @nodoc


class SendState_Sent extends SendState {
  const SendState_Sent(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SendState_Sent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SendState.sent()';
}


}




/// @nodoc


class SendState_Sending extends SendState {
  const SendState_Sending({required this.sent, required this.total}): super._();
  

 final  BigInt sent;
 final  BigInt total;

/// Create a copy of SendState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SendState_SendingCopyWith<SendState_Sending> get copyWith => _$SendState_SendingCopyWithImpl<SendState_Sending>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SendState_Sending&&(identical(other.sent, sent) || other.sent == sent)&&(identical(other.total, total) || other.total == total));
}


@override
int get hashCode {
    return Object.hash(runtimeType,sent,total);
}

@override
String toString() {
    return 'SendState.sending(sent: $sent, total: $total)';
}


}

/// @nodoc
abstract mixin class $SendState_SendingCopyWith<$Res> implements $SendStateCopyWith<$Res> {
  factory $SendState_SendingCopyWith(SendState_Sending value, $Res Function(SendState_Sending) _then) = _$SendState_SendingCopyWithImpl;
@useResult
$Res call({
 BigInt sent, BigInt total
});




}
/// @nodoc
class _$SendState_SendingCopyWithImpl<$Res>
    implements $SendState_SendingCopyWith<$Res> {
  _$SendState_SendingCopyWithImpl(this._self, this._then);

  final SendState_Sending _self;
  final $Res Function(SendState_Sending) _then;

/// Create a copy of SendState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? sent = null,Object? total = null,}) {
  return _then(SendState_Sending(
sent: null == sent ? _self.sent : sent // ignore: cast_nullable_to_non_nullable
as BigInt,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

/// @nodoc


class SendState_Failed extends SendState {
  const SendState_Failed({required this.message, required this.recoverable}): super._();
  

 final  String message;
 final  bool recoverable;

/// Create a copy of SendState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SendState_FailedCopyWith<SendState_Failed> get copyWith => _$SendState_FailedCopyWithImpl<SendState_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SendState_Failed&&(identical(other.message, message) || other.message == message)&&(identical(other.recoverable, recoverable) || other.recoverable == recoverable));
}


@override
int get hashCode {
    return Object.hash(runtimeType,message,recoverable);
}

@override
String toString() {
    return 'SendState.failed(message: $message, recoverable: $recoverable)';
}


}

/// @nodoc
abstract mixin class $SendState_FailedCopyWith<$Res> implements $SendStateCopyWith<$Res> {
  factory $SendState_FailedCopyWith(SendState_Failed value, $Res Function(SendState_Failed) _then) = _$SendState_FailedCopyWithImpl;
@useResult
$Res call({
 String message, bool recoverable
});




}
/// @nodoc
class _$SendState_FailedCopyWithImpl<$Res>
    implements $SendState_FailedCopyWith<$Res> {
  _$SendState_FailedCopyWithImpl(this._self, this._then);

  final SendState_Failed _self;
  final $Res Function(SendState_Failed) _then;

/// Create a copy of SendState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,Object? recoverable = null,}) {
  return _then(SendState_Failed(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,recoverable: null == recoverable ? _self.recoverable : recoverable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$TimelineDiff {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineDiff()';
}


}

/// @nodoc
class $TimelineDiffCopyWith<$Res>  {
$TimelineDiffCopyWith(TimelineDiff _, $Res Function(TimelineDiff) __);
}


/// Adds pattern-matching-related methods to [TimelineDiff].
extension TimelineDiffPatterns on TimelineDiff {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TimelineDiff_Append value)?  append,TResult Function( TimelineDiff_Clear value)?  clear,TResult Function( TimelineDiff_PushFront value)?  pushFront,TResult Function( TimelineDiff_PushBack value)?  pushBack,TResult Function( TimelineDiff_PopFront value)?  popFront,TResult Function( TimelineDiff_PopBack value)?  popBack,TResult Function( TimelineDiff_Insert value)?  insert,TResult Function( TimelineDiff_Set value)?  set_,TResult Function( TimelineDiff_Remove value)?  remove,TResult Function( TimelineDiff_Truncate value)?  truncate,TResult Function( TimelineDiff_Reset value)?  reset,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TimelineDiff_Append() when append != null:
return append(_that);case TimelineDiff_Clear() when clear != null:
return clear(_that);case TimelineDiff_PushFront() when pushFront != null:
return pushFront(_that);case TimelineDiff_PushBack() when pushBack != null:
return pushBack(_that);case TimelineDiff_PopFront() when popFront != null:
return popFront(_that);case TimelineDiff_PopBack() when popBack != null:
return popBack(_that);case TimelineDiff_Insert() when insert != null:
return insert(_that);case TimelineDiff_Set() when set_ != null:
return set_(_that);case TimelineDiff_Remove() when remove != null:
return remove(_that);case TimelineDiff_Truncate() when truncate != null:
return truncate(_that);case TimelineDiff_Reset() when reset != null:
return reset(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TimelineDiff_Append value)  append,required TResult Function( TimelineDiff_Clear value)  clear,required TResult Function( TimelineDiff_PushFront value)  pushFront,required TResult Function( TimelineDiff_PushBack value)  pushBack,required TResult Function( TimelineDiff_PopFront value)  popFront,required TResult Function( TimelineDiff_PopBack value)  popBack,required TResult Function( TimelineDiff_Insert value)  insert,required TResult Function( TimelineDiff_Set value)  set_,required TResult Function( TimelineDiff_Remove value)  remove,required TResult Function( TimelineDiff_Truncate value)  truncate,required TResult Function( TimelineDiff_Reset value)  reset,}){
final _that = this;
switch (_that) {
case TimelineDiff_Append():
return append(_that);case TimelineDiff_Clear():
return clear(_that);case TimelineDiff_PushFront():
return pushFront(_that);case TimelineDiff_PushBack():
return pushBack(_that);case TimelineDiff_PopFront():
return popFront(_that);case TimelineDiff_PopBack():
return popBack(_that);case TimelineDiff_Insert():
return insert(_that);case TimelineDiff_Set():
return set_(_that);case TimelineDiff_Remove():
return remove(_that);case TimelineDiff_Truncate():
return truncate(_that);case TimelineDiff_Reset():
return reset(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TimelineDiff_Append value)?  append,TResult? Function( TimelineDiff_Clear value)?  clear,TResult? Function( TimelineDiff_PushFront value)?  pushFront,TResult? Function( TimelineDiff_PushBack value)?  pushBack,TResult? Function( TimelineDiff_PopFront value)?  popFront,TResult? Function( TimelineDiff_PopBack value)?  popBack,TResult? Function( TimelineDiff_Insert value)?  insert,TResult? Function( TimelineDiff_Set value)?  set_,TResult? Function( TimelineDiff_Remove value)?  remove,TResult? Function( TimelineDiff_Truncate value)?  truncate,TResult? Function( TimelineDiff_Reset value)?  reset,}){
final _that = this;
switch (_that) {
case TimelineDiff_Append() when append != null:
return append(_that);case TimelineDiff_Clear() when clear != null:
return clear(_that);case TimelineDiff_PushFront() when pushFront != null:
return pushFront(_that);case TimelineDiff_PushBack() when pushBack != null:
return pushBack(_that);case TimelineDiff_PopFront() when popFront != null:
return popFront(_that);case TimelineDiff_PopBack() when popBack != null:
return popBack(_that);case TimelineDiff_Insert() when insert != null:
return insert(_that);case TimelineDiff_Set() when set_ != null:
return set_(_that);case TimelineDiff_Remove() when remove != null:
return remove(_that);case TimelineDiff_Truncate() when truncate != null:
return truncate(_that);case TimelineDiff_Reset() when reset != null:
return reset(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( List<TimelineEntry> values)?  append,TResult Function()?  clear,TResult Function( TimelineEntry value)?  pushFront,TResult Function( TimelineEntry value)?  pushBack,TResult Function()?  popFront,TResult Function()?  popBack,TResult Function( int index,  TimelineEntry value)?  insert,TResult Function( int index,  TimelineEntry value)?  set_,TResult Function( int index)?  remove,TResult Function( int length)?  truncate,TResult Function( List<TimelineEntry> values)?  reset,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TimelineDiff_Append() when append != null:
return append(_that.values);case TimelineDiff_Clear() when clear != null:
return clear();case TimelineDiff_PushFront() when pushFront != null:
return pushFront(_that.value);case TimelineDiff_PushBack() when pushBack != null:
return pushBack(_that.value);case TimelineDiff_PopFront() when popFront != null:
return popFront();case TimelineDiff_PopBack() when popBack != null:
return popBack();case TimelineDiff_Insert() when insert != null:
return insert(_that.index,_that.value);case TimelineDiff_Set() when set_ != null:
return set_(_that.index,_that.value);case TimelineDiff_Remove() when remove != null:
return remove(_that.index);case TimelineDiff_Truncate() when truncate != null:
return truncate(_that.length);case TimelineDiff_Reset() when reset != null:
return reset(_that.values);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( List<TimelineEntry> values)  append,required TResult Function()  clear,required TResult Function( TimelineEntry value)  pushFront,required TResult Function( TimelineEntry value)  pushBack,required TResult Function()  popFront,required TResult Function()  popBack,required TResult Function( int index,  TimelineEntry value)  insert,required TResult Function( int index,  TimelineEntry value)  set_,required TResult Function( int index)  remove,required TResult Function( int length)  truncate,required TResult Function( List<TimelineEntry> values)  reset,}) {final _that = this;
switch (_that) {
case TimelineDiff_Append():
return append(_that.values);case TimelineDiff_Clear():
return clear();case TimelineDiff_PushFront():
return pushFront(_that.value);case TimelineDiff_PushBack():
return pushBack(_that.value);case TimelineDiff_PopFront():
return popFront();case TimelineDiff_PopBack():
return popBack();case TimelineDiff_Insert():
return insert(_that.index,_that.value);case TimelineDiff_Set():
return set_(_that.index,_that.value);case TimelineDiff_Remove():
return remove(_that.index);case TimelineDiff_Truncate():
return truncate(_that.length);case TimelineDiff_Reset():
return reset(_that.values);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( List<TimelineEntry> values)?  append,TResult? Function()?  clear,TResult? Function( TimelineEntry value)?  pushFront,TResult? Function( TimelineEntry value)?  pushBack,TResult? Function()?  popFront,TResult? Function()?  popBack,TResult? Function( int index,  TimelineEntry value)?  insert,TResult? Function( int index,  TimelineEntry value)?  set_,TResult? Function( int index)?  remove,TResult? Function( int length)?  truncate,TResult? Function( List<TimelineEntry> values)?  reset,}) {final _that = this;
switch (_that) {
case TimelineDiff_Append() when append != null:
return append(_that.values);case TimelineDiff_Clear() when clear != null:
return clear();case TimelineDiff_PushFront() when pushFront != null:
return pushFront(_that.value);case TimelineDiff_PushBack() when pushBack != null:
return pushBack(_that.value);case TimelineDiff_PopFront() when popFront != null:
return popFront();case TimelineDiff_PopBack() when popBack != null:
return popBack();case TimelineDiff_Insert() when insert != null:
return insert(_that.index,_that.value);case TimelineDiff_Set() when set_ != null:
return set_(_that.index,_that.value);case TimelineDiff_Remove() when remove != null:
return remove(_that.index);case TimelineDiff_Truncate() when truncate != null:
return truncate(_that.length);case TimelineDiff_Reset() when reset != null:
return reset(_that.values);case _:
  return null;

}
}

}

/// @nodoc


class TimelineDiff_Append extends TimelineDiff {
  const TimelineDiff_Append({required  List<TimelineEntry> values}): _values = values,super._();
  

 final  List<TimelineEntry> _values;
 List<TimelineEntry> get values {
  if (_values is EqualUnmodifiableListView) return _values;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_values);
}


/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_AppendCopyWith<TimelineDiff_Append> get copyWith => _$TimelineDiff_AppendCopyWithImpl<TimelineDiff_Append>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Append&&const DeepCollectionEquality().equals(other.values, _values));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_values));
}

@override
String toString() {
    return 'TimelineDiff.append(values: $values)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_AppendCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_AppendCopyWith(TimelineDiff_Append value, $Res Function(TimelineDiff_Append) _then) = _$TimelineDiff_AppendCopyWithImpl;
@useResult
$Res call({
 List<TimelineEntry> values
});




}
/// @nodoc
class _$TimelineDiff_AppendCopyWithImpl<$Res>
    implements $TimelineDiff_AppendCopyWith<$Res> {
  _$TimelineDiff_AppendCopyWithImpl(this._self, this._then);

  final TimelineDiff_Append _self;
  final $Res Function(TimelineDiff_Append) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? values = null,}) {
  return _then(TimelineDiff_Append(
values: null == values ? _self._values : values // ignore: cast_nullable_to_non_nullable
as List<TimelineEntry>,
  ));
}


}

/// @nodoc


class TimelineDiff_Clear extends TimelineDiff {
  const TimelineDiff_Clear(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Clear);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineDiff.clear()';
}


}




/// @nodoc


class TimelineDiff_PushFront extends TimelineDiff {
  const TimelineDiff_PushFront({required this.value}): super._();
  

 final  TimelineEntry value;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_PushFrontCopyWith<TimelineDiff_PushFront> get copyWith => _$TimelineDiff_PushFrontCopyWithImpl<TimelineDiff_PushFront>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_PushFront&&(identical(other.value, value) || other.value == value));
}


@override
int get hashCode {
    return Object.hash(runtimeType,value);
}

@override
String toString() {
    return 'TimelineDiff.pushFront(value: $value)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_PushFrontCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_PushFrontCopyWith(TimelineDiff_PushFront value, $Res Function(TimelineDiff_PushFront) _then) = _$TimelineDiff_PushFrontCopyWithImpl;
@useResult
$Res call({
 TimelineEntry value
});


$TimelineEntryCopyWith<$Res> get value;

}
/// @nodoc
class _$TimelineDiff_PushFrontCopyWithImpl<$Res>
    implements $TimelineDiff_PushFrontCopyWith<$Res> {
  _$TimelineDiff_PushFrontCopyWithImpl(this._self, this._then);

  final TimelineDiff_PushFront _self;
  final $Res Function(TimelineDiff_PushFront) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? value = null,}) {
  return _then(TimelineDiff_PushFront(
value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as TimelineEntry,
  ));
}

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TimelineEntryCopyWith<$Res> get value {
  
  return $TimelineEntryCopyWith<$Res>(_self.value, (value) {
    return _then(_self.copyWith(value: value));
  });
}
}

/// @nodoc


class TimelineDiff_PushBack extends TimelineDiff {
  const TimelineDiff_PushBack({required this.value}): super._();
  

 final  TimelineEntry value;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_PushBackCopyWith<TimelineDiff_PushBack> get copyWith => _$TimelineDiff_PushBackCopyWithImpl<TimelineDiff_PushBack>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_PushBack&&(identical(other.value, value) || other.value == value));
}


@override
int get hashCode {
    return Object.hash(runtimeType,value);
}

@override
String toString() {
    return 'TimelineDiff.pushBack(value: $value)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_PushBackCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_PushBackCopyWith(TimelineDiff_PushBack value, $Res Function(TimelineDiff_PushBack) _then) = _$TimelineDiff_PushBackCopyWithImpl;
@useResult
$Res call({
 TimelineEntry value
});


$TimelineEntryCopyWith<$Res> get value;

}
/// @nodoc
class _$TimelineDiff_PushBackCopyWithImpl<$Res>
    implements $TimelineDiff_PushBackCopyWith<$Res> {
  _$TimelineDiff_PushBackCopyWithImpl(this._self, this._then);

  final TimelineDiff_PushBack _self;
  final $Res Function(TimelineDiff_PushBack) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? value = null,}) {
  return _then(TimelineDiff_PushBack(
value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as TimelineEntry,
  ));
}

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TimelineEntryCopyWith<$Res> get value {
  
  return $TimelineEntryCopyWith<$Res>(_self.value, (value) {
    return _then(_self.copyWith(value: value));
  });
}
}

/// @nodoc


class TimelineDiff_PopFront extends TimelineDiff {
  const TimelineDiff_PopFront(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_PopFront);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineDiff.popFront()';
}


}




/// @nodoc


class TimelineDiff_PopBack extends TimelineDiff {
  const TimelineDiff_PopBack(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_PopBack);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineDiff.popBack()';
}


}




/// @nodoc


class TimelineDiff_Insert extends TimelineDiff {
  const TimelineDiff_Insert({required this.index, required this.value}): super._();
  

 final  int index;
 final  TimelineEntry value;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_InsertCopyWith<TimelineDiff_Insert> get copyWith => _$TimelineDiff_InsertCopyWithImpl<TimelineDiff_Insert>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Insert&&(identical(other.index, index) || other.index == index)&&(identical(other.value, value) || other.value == value));
}


@override
int get hashCode {
    return Object.hash(runtimeType,index,value);
}

@override
String toString() {
    return 'TimelineDiff.insert(index: $index, value: $value)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_InsertCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_InsertCopyWith(TimelineDiff_Insert value, $Res Function(TimelineDiff_Insert) _then) = _$TimelineDiff_InsertCopyWithImpl;
@useResult
$Res call({
 int index, TimelineEntry value
});


$TimelineEntryCopyWith<$Res> get value;

}
/// @nodoc
class _$TimelineDiff_InsertCopyWithImpl<$Res>
    implements $TimelineDiff_InsertCopyWith<$Res> {
  _$TimelineDiff_InsertCopyWithImpl(this._self, this._then);

  final TimelineDiff_Insert _self;
  final $Res Function(TimelineDiff_Insert) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? index = null,Object? value = null,}) {
  return _then(TimelineDiff_Insert(
index: null == index ? _self.index : index // ignore: cast_nullable_to_non_nullable
as int,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as TimelineEntry,
  ));
}

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TimelineEntryCopyWith<$Res> get value {
  
  return $TimelineEntryCopyWith<$Res>(_self.value, (value) {
    return _then(_self.copyWith(value: value));
  });
}
}

/// @nodoc


class TimelineDiff_Set extends TimelineDiff {
  const TimelineDiff_Set({required this.index, required this.value}): super._();
  

 final  int index;
 final  TimelineEntry value;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_SetCopyWith<TimelineDiff_Set> get copyWith => _$TimelineDiff_SetCopyWithImpl<TimelineDiff_Set>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Set&&(identical(other.index, index) || other.index == index)&&(identical(other.value, value) || other.value == value));
}


@override
int get hashCode {
    return Object.hash(runtimeType,index,value);
}

@override
String toString() {
    return 'TimelineDiff.set_(index: $index, value: $value)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_SetCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_SetCopyWith(TimelineDiff_Set value, $Res Function(TimelineDiff_Set) _then) = _$TimelineDiff_SetCopyWithImpl;
@useResult
$Res call({
 int index, TimelineEntry value
});


$TimelineEntryCopyWith<$Res> get value;

}
/// @nodoc
class _$TimelineDiff_SetCopyWithImpl<$Res>
    implements $TimelineDiff_SetCopyWith<$Res> {
  _$TimelineDiff_SetCopyWithImpl(this._self, this._then);

  final TimelineDiff_Set _self;
  final $Res Function(TimelineDiff_Set) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? index = null,Object? value = null,}) {
  return _then(TimelineDiff_Set(
index: null == index ? _self.index : index // ignore: cast_nullable_to_non_nullable
as int,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as TimelineEntry,
  ));
}

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TimelineEntryCopyWith<$Res> get value {
  
  return $TimelineEntryCopyWith<$Res>(_self.value, (value) {
    return _then(_self.copyWith(value: value));
  });
}
}

/// @nodoc


class TimelineDiff_Remove extends TimelineDiff {
  const TimelineDiff_Remove({required this.index}): super._();
  

 final  int index;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_RemoveCopyWith<TimelineDiff_Remove> get copyWith => _$TimelineDiff_RemoveCopyWithImpl<TimelineDiff_Remove>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Remove&&(identical(other.index, index) || other.index == index));
}


@override
int get hashCode {
    return Object.hash(runtimeType,index);
}

@override
String toString() {
    return 'TimelineDiff.remove(index: $index)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_RemoveCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_RemoveCopyWith(TimelineDiff_Remove value, $Res Function(TimelineDiff_Remove) _then) = _$TimelineDiff_RemoveCopyWithImpl;
@useResult
$Res call({
 int index
});




}
/// @nodoc
class _$TimelineDiff_RemoveCopyWithImpl<$Res>
    implements $TimelineDiff_RemoveCopyWith<$Res> {
  _$TimelineDiff_RemoveCopyWithImpl(this._self, this._then);

  final TimelineDiff_Remove _self;
  final $Res Function(TimelineDiff_Remove) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? index = null,}) {
  return _then(TimelineDiff_Remove(
index: null == index ? _self.index : index // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class TimelineDiff_Truncate extends TimelineDiff {
  const TimelineDiff_Truncate({required this.length}): super._();
  

 final  int length;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_TruncateCopyWith<TimelineDiff_Truncate> get copyWith => _$TimelineDiff_TruncateCopyWithImpl<TimelineDiff_Truncate>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Truncate&&(identical(other.length, length) || other.length == length));
}


@override
int get hashCode {
    return Object.hash(runtimeType,length);
}

@override
String toString() {
    return 'TimelineDiff.truncate(length: $length)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_TruncateCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_TruncateCopyWith(TimelineDiff_Truncate value, $Res Function(TimelineDiff_Truncate) _then) = _$TimelineDiff_TruncateCopyWithImpl;
@useResult
$Res call({
 int length
});




}
/// @nodoc
class _$TimelineDiff_TruncateCopyWithImpl<$Res>
    implements $TimelineDiff_TruncateCopyWith<$Res> {
  _$TimelineDiff_TruncateCopyWithImpl(this._self, this._then);

  final TimelineDiff_Truncate _self;
  final $Res Function(TimelineDiff_Truncate) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? length = null,}) {
  return _then(TimelineDiff_Truncate(
length: null == length ? _self.length : length // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class TimelineDiff_Reset extends TimelineDiff {
  const TimelineDiff_Reset({required  List<TimelineEntry> values}): _values = values,super._();
  

 final  List<TimelineEntry> _values;
 List<TimelineEntry> get values {
  if (_values is EqualUnmodifiableListView) return _values;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_values);
}


/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineDiff_ResetCopyWith<TimelineDiff_Reset> get copyWith => _$TimelineDiff_ResetCopyWithImpl<TimelineDiff_Reset>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineDiff_Reset&&const DeepCollectionEquality().equals(other.values, _values));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_values));
}

@override
String toString() {
    return 'TimelineDiff.reset(values: $values)';
}


}

/// @nodoc
abstract mixin class $TimelineDiff_ResetCopyWith<$Res> implements $TimelineDiffCopyWith<$Res> {
  factory $TimelineDiff_ResetCopyWith(TimelineDiff_Reset value, $Res Function(TimelineDiff_Reset) _then) = _$TimelineDiff_ResetCopyWithImpl;
@useResult
$Res call({
 List<TimelineEntry> values
});




}
/// @nodoc
class _$TimelineDiff_ResetCopyWithImpl<$Res>
    implements $TimelineDiff_ResetCopyWith<$Res> {
  _$TimelineDiff_ResetCopyWithImpl(this._self, this._then);

  final TimelineDiff_Reset _self;
  final $Res Function(TimelineDiff_Reset) _then;

/// Create a copy of TimelineDiff
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? values = null,}) {
  return _then(TimelineDiff_Reset(
values: null == values ? _self._values : values // ignore: cast_nullable_to_non_nullable
as List<TimelineEntry>,
  ));
}


}

/// @nodoc
mixin _$TimelineEntry {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineEntry);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineEntry()';
}


}

/// @nodoc
class $TimelineEntryCopyWith<$Res>  {
$TimelineEntryCopyWith(TimelineEntry _, $Res Function(TimelineEntry) __);
}


/// Adds pattern-matching-related methods to [TimelineEntry].
extension TimelineEntryPatterns on TimelineEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TimelineEntry_Event value)?  event,TResult Function( TimelineEntry_DateDivider value)?  dateDivider,TResult Function( TimelineEntry_ReadMarker value)?  readMarker,TResult Function( TimelineEntry_TimelineStart value)?  timelineStart,TResult Function( TimelineEntry_Other value)?  other,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TimelineEntry_Event() when event != null:
return event(_that);case TimelineEntry_DateDivider() when dateDivider != null:
return dateDivider(_that);case TimelineEntry_ReadMarker() when readMarker != null:
return readMarker(_that);case TimelineEntry_TimelineStart() when timelineStart != null:
return timelineStart(_that);case TimelineEntry_Other() when other != null:
return other(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TimelineEntry_Event value)  event,required TResult Function( TimelineEntry_DateDivider value)  dateDivider,required TResult Function( TimelineEntry_ReadMarker value)  readMarker,required TResult Function( TimelineEntry_TimelineStart value)  timelineStart,required TResult Function( TimelineEntry_Other value)  other,}){
final _that = this;
switch (_that) {
case TimelineEntry_Event():
return event(_that);case TimelineEntry_DateDivider():
return dateDivider(_that);case TimelineEntry_ReadMarker():
return readMarker(_that);case TimelineEntry_TimelineStart():
return timelineStart(_that);case TimelineEntry_Other():
return other(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TimelineEntry_Event value)?  event,TResult? Function( TimelineEntry_DateDivider value)?  dateDivider,TResult? Function( TimelineEntry_ReadMarker value)?  readMarker,TResult? Function( TimelineEntry_TimelineStart value)?  timelineStart,TResult? Function( TimelineEntry_Other value)?  other,}){
final _that = this;
switch (_that) {
case TimelineEntry_Event() when event != null:
return event(_that);case TimelineEntry_DateDivider() when dateDivider != null:
return dateDivider(_that);case TimelineEntry_ReadMarker() when readMarker != null:
return readMarker(_that);case TimelineEntry_TimelineStart() when timelineStart != null:
return timelineStart(_that);case TimelineEntry_Other() when other != null:
return other(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( EventEntry field0)?  event,TResult Function( BigInt timestampMs)?  dateDivider,TResult Function()?  readMarker,TResult Function()?  timelineStart,TResult Function()?  other,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TimelineEntry_Event() when event != null:
return event(_that.field0);case TimelineEntry_DateDivider() when dateDivider != null:
return dateDivider(_that.timestampMs);case TimelineEntry_ReadMarker() when readMarker != null:
return readMarker();case TimelineEntry_TimelineStart() when timelineStart != null:
return timelineStart();case TimelineEntry_Other() when other != null:
return other();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( EventEntry field0)  event,required TResult Function( BigInt timestampMs)  dateDivider,required TResult Function()  readMarker,required TResult Function()  timelineStart,required TResult Function()  other,}) {final _that = this;
switch (_that) {
case TimelineEntry_Event():
return event(_that.field0);case TimelineEntry_DateDivider():
return dateDivider(_that.timestampMs);case TimelineEntry_ReadMarker():
return readMarker();case TimelineEntry_TimelineStart():
return timelineStart();case TimelineEntry_Other():
return other();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( EventEntry field0)?  event,TResult? Function( BigInt timestampMs)?  dateDivider,TResult? Function()?  readMarker,TResult? Function()?  timelineStart,TResult? Function()?  other,}) {final _that = this;
switch (_that) {
case TimelineEntry_Event() when event != null:
return event(_that.field0);case TimelineEntry_DateDivider() when dateDivider != null:
return dateDivider(_that.timestampMs);case TimelineEntry_ReadMarker() when readMarker != null:
return readMarker();case TimelineEntry_TimelineStart() when timelineStart != null:
return timelineStart();case TimelineEntry_Other() when other != null:
return other();case _:
  return null;

}
}

}

/// @nodoc


class TimelineEntry_Event extends TimelineEntry {
  const TimelineEntry_Event(this.field0): super._();
  

 final  EventEntry field0;

/// Create a copy of TimelineEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineEntry_EventCopyWith<TimelineEntry_Event> get copyWith => _$TimelineEntry_EventCopyWithImpl<TimelineEntry_Event>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineEntry_Event&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'TimelineEntry.event(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TimelineEntry_EventCopyWith<$Res> implements $TimelineEntryCopyWith<$Res> {
  factory $TimelineEntry_EventCopyWith(TimelineEntry_Event value, $Res Function(TimelineEntry_Event) _then) = _$TimelineEntry_EventCopyWithImpl;
@useResult
$Res call({
 EventEntry field0
});




}
/// @nodoc
class _$TimelineEntry_EventCopyWithImpl<$Res>
    implements $TimelineEntry_EventCopyWith<$Res> {
  _$TimelineEntry_EventCopyWithImpl(this._self, this._then);

  final TimelineEntry_Event _self;
  final $Res Function(TimelineEntry_Event) _then;

/// Create a copy of TimelineEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TimelineEntry_Event(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as EventEntry,
  ));
}


}

/// @nodoc


class TimelineEntry_DateDivider extends TimelineEntry {
  const TimelineEntry_DateDivider({required this.timestampMs}): super._();
  

 final  BigInt timestampMs;

/// Create a copy of TimelineEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimelineEntry_DateDividerCopyWith<TimelineEntry_DateDivider> get copyWith => _$TimelineEntry_DateDividerCopyWithImpl<TimelineEntry_DateDivider>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineEntry_DateDivider&&(identical(other.timestampMs, timestampMs) || other.timestampMs == timestampMs));
}


@override
int get hashCode {
    return Object.hash(runtimeType,timestampMs);
}

@override
String toString() {
    return 'TimelineEntry.dateDivider(timestampMs: $timestampMs)';
}


}

/// @nodoc
abstract mixin class $TimelineEntry_DateDividerCopyWith<$Res> implements $TimelineEntryCopyWith<$Res> {
  factory $TimelineEntry_DateDividerCopyWith(TimelineEntry_DateDivider value, $Res Function(TimelineEntry_DateDivider) _then) = _$TimelineEntry_DateDividerCopyWithImpl;
@useResult
$Res call({
 BigInt timestampMs
});




}
/// @nodoc
class _$TimelineEntry_DateDividerCopyWithImpl<$Res>
    implements $TimelineEntry_DateDividerCopyWith<$Res> {
  _$TimelineEntry_DateDividerCopyWithImpl(this._self, this._then);

  final TimelineEntry_DateDivider _self;
  final $Res Function(TimelineEntry_DateDivider) _then;

/// Create a copy of TimelineEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? timestampMs = null,}) {
  return _then(TimelineEntry_DateDivider(
timestampMs: null == timestampMs ? _self.timestampMs : timestampMs // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

/// @nodoc


class TimelineEntry_ReadMarker extends TimelineEntry {
  const TimelineEntry_ReadMarker(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineEntry_ReadMarker);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineEntry.readMarker()';
}


}




/// @nodoc


class TimelineEntry_TimelineStart extends TimelineEntry {
  const TimelineEntry_TimelineStart(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineEntry_TimelineStart);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineEntry.timelineStart()';
}


}




/// @nodoc


class TimelineEntry_Other extends TimelineEntry {
  const TimelineEntry_Other(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is TimelineEntry_Other);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'TimelineEntry.other()';
}


}




// dart format on

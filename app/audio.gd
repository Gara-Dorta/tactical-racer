class_name Audio
extends Node
## Music and sound effects. app/boot.gd adds one Audio node for the game; everything else calls
## the static functions, which do nothing when there is none (tools and tests stay silent).
##
## Sound effects are the .wav files in assets/audio/sfx (made by tools/gen_sfx.py): play(&"name")
## picks one at random among name_1, name_2… when there is no plain `name`. Music is
## assets/audio/music/<style>/ (made by tools/fetch_music.py): menu_*.ogg loops on the title and
## setup screens, and the race_*.ogg play one after another, in order, through races; the next
## race carries on where the last one stopped. The player picks the style in Settings.

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
## Music styles (their folders) in the order Settings offers them, and their names there.
const STYLES: Array[String] = ["synthwave", "funk", "jazz", "rock", "chiptune"]
const STYLE_NAMES := ["Synthwave", "Funk", "Jazz", "Rock", "Chiptune"]
const DEFAULT_STYLE := "synthwave"
## The buses the volume sliders set. Master exists already; the others are made in _ready.
const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
## How many effects can sound at once.
const VOICES := 16
const FADE_TIME := 1.2
## The music's low-pass cutoff while the pause menu is open, and with it closed.
const MUFFLED_HZ := 900.0
const CLEAR_HZ := 20000.0

enum Mood { NONE, MENU, RACE }

static var _instance: Audio

var _effects := {}  # StringName -> Array[AudioStream]
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
## Two music players, so one track can fade out while the next fades in.
var _decks: Array[AudioStreamPlayer] = []
var _deck := 0
var _mood := Mood.NONE
var _style := ""
## The race playlist's track playing, or last played (-1 before the first).
var _race_track := -1
## The style's tracks (see tracks()), listed when the style is set.
var _tracks := {}
var _low_pass: AudioEffectLowPassFilter
var _muffle_tween: Tween


## Plays effect `name`, a little higher or lower each time (`pitch_jitter`, as a fraction) so
## repeats don't sound mechanical.
static func play(name: StringName, volume_db := 0.0, pitch_jitter := 0.04) -> void:
	if _instance:
		_instance._play(name, volume_db, pitch_jitter)


## Plays effect `name` after `delay` seconds of game time (so not while paused).
static func play_after(name: StringName, delay: float, volume_db := 0.0) -> void:
	if _instance:
		_instance.get_tree().create_timer(delay, false).timeout.connect(play.bind(name, volume_db))


## The title and setup screens' music.
static func menu_music() -> void:
	if _instance:
		_instance._set_mood(Mood.MENU)


## The race playlist.
static func race_music() -> void:
	if _instance:
		_instance._set_mood(Mood.RACE)


## Muffles the music (the pause menu is open) or clears it again.
static func muffle(on: bool) -> void:
	if _instance:
		_instance._muffle(on)


## The music style changed in Settings: switch to it now.
static func style_changed() -> void:
	if _instance:
		_instance._apply_style()


## The volume sliders moved: apply UserSettings' volumes to the buses.
static func apply_volumes() -> void:
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			AudioServer.set_bus_volume_linear(index, UserSettings.volume(bus))
			AudioServer.set_bus_mute(index, UserSettings.volume(bus) <= 0.0)


## The effects there are, by the name play() takes.
static func effect_names() -> Array[StringName]:
	var names: Array[StringName] = []
	names.assign(_load_effects().keys())
	return names


## A style's tracks: {"menu": path, "race": [paths in playing order]}.
static func tracks(style: String) -> Dictionary:
	var dir := MUSIC_DIR + style + "/"
	var menu := ""
	var race: Array[String] = []
	var files := Array(ResourceLoader.list_directory(dir))
	files.sort()
	for file: String in files:
		if not file.ends_with(".ogg"):
			continue
		if file.begins_with("menu_"):
			menu = dir + file
		elif file.begins_with("race_"):
			race.append(dir + file)
	return {"menu": menu, "race": race}


static func _load_effects() -> Dictionary:
	var effects := {}
	var digits := RegEx.create_from_string("_\\d+$")
	for file in ResourceLoader.list_directory(SFX_DIR):
		if not file.ends_with(".wav"):
			continue
		var stream: AudioStream = load(SFX_DIR + file)
		var name := file.get_basename()
		effects[StringName(name)] = [stream]
		if digits.search(name):  # a variant: also one of the picks for the name without the number
			var group := StringName(digits.sub(name, ""))
			effects[group] = effects.get(group, []) + [stream]
	return effects


func _enter_tree() -> void:
	_instance = self


func _exit_tree() -> void:
	if _instance == self:
		_instance = null
	for player in _decks + _voices:
		player.stop()
	# The bus outlives this node; its filter should not.
	var music := AudioServer.get_bus_index(&"Music")
	for i in range(AudioServer.get_bus_effect_count(music) - 1, -1, -1):
		if AudioServer.get_bus_effect(music, i) == _low_pass:
			AudioServer.remove_bus_effect(music, i)


func _ready() -> void:
	# Menus pause the tree: clicks there still sound, and the music plays on.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	apply_volumes()
	_effects = _load_effects()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"SFX"
		add_child(voice)
		_voices.append(voice)
	for i in 2:
		var deck := AudioStreamPlayer.new()
		deck.bus = &"Music"
		deck.finished.connect(_on_track_finished.bind(deck))
		add_child(deck)
		_decks.append(deck)
	_set_style(UserSettings.music_style())


func _set_style(style: String) -> void:
	_style = style
	_tracks = tracks(style)
	_race_track = -1


func _make_buses() -> void:
	for bus in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, &"Master")
	var music := AudioServer.get_bus_index(&"Music")
	_low_pass = AudioEffectLowPassFilter.new()
	_low_pass.cutoff_hz = CLEAR_HZ
	AudioServer.add_bus_effect(music, _low_pass)


func _play(name: StringName, volume_db: float, pitch_jitter: float) -> void:
	var streams: Array = _effects.get(name, [])
	if streams.is_empty():
		push_warning("Audio: no sound effect %s" % name)
		return
	# The next free voice; with all busy, the one started longest ago.
	var voice := _voices[_next_voice]
	for i in VOICES:
		var candidate := _voices[(_next_voice + i) % VOICES]
		if not candidate.playing:
			voice = candidate
			break
	_next_voice = (_voices.find(voice) + 1) % VOICES
	voice.stream = streams.pick_random()
	voice.volume_db = volume_db
	voice.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	voice.play()


func _set_mood(mood: Mood) -> void:
	if mood == _mood and _decks[_deck].playing:
		return
	if mood == Mood.RACE and _mood != Mood.RACE:
		# A new race carries on with the next song rather than the one the last race ended on.
		_race_track += 1
	_mood = mood
	_play_current(true)


func _apply_style() -> void:
	var style := UserSettings.music_style()
	if style == _style:
		return
	_set_style(style)
	if _mood != Mood.NONE:
		_play_current(true)


## Starts the track the mood and style call for, fading over from what was playing.
func _play_current(fade: bool) -> void:
	var path := ""
	if _mood == Mood.MENU:
		path = _tracks["menu"]
	elif _mood == Mood.RACE and not _tracks["race"].is_empty():
		_race_track = posmod(maxi(_race_track, 0), _tracks["race"].size())
		path = _tracks["race"][_race_track]
	if path.is_empty():
		return
	var old := _decks[_deck]
	_deck = 1 - _deck
	var new := _decks[_deck]
	new.stream = load(path)
	new.volume_db = -40.0 if fade and old.playing else 0.0
	new.play()
	if not fade or not old.playing:
		old.stop()
		return
	var tween := create_tween().set_parallel()
	tween.tween_property(new, "volume_db", 0.0, FADE_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_property(old, "volume_db", -40.0, FADE_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_callback(old.stop)


## The track the music is on ("" for none), for tests.
func _playing_path() -> String:
	var deck := _decks[_deck]
	return deck.stream.resource_path if deck.stream and deck.playing else ""


func _on_track_finished(deck: AudioStreamPlayer) -> void:
	if deck != _decks[_deck]:
		return  # the old track of a crossfade
	if _mood == Mood.RACE:
		_race_track += 1
	_play_current(false)


func _muffle(on: bool) -> void:
	if _muffle_tween:
		_muffle_tween.kill()
	_muffle_tween = create_tween()
	_muffle_tween.tween_property(_low_pass, "cutoff_hz", MUFFLED_HZ if on else CLEAR_HZ, 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if on else Tween.EASE_IN)

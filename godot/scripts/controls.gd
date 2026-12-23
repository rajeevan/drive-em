class_name Controls
extends RefCounted
## Keyboard and gamepad controls, as Godot input actions. Touch controls are drawn by the Hud.
## The actions are made in code (not in project.godot) so the mapping below and the
## real behaviour can't drift apart. Call Controls.setup() once; it is safe to call again.

## Shown in the settings menu and the README.
const HELP_KEYBOARD := [
	["Drive, steer", "Arrow keys or W A S D"],
	["Brake or reverse", "Down arrow, S or Space"],
	["Horn", "H"],
	["Boost (race track)", "B or Shift"],
	["Siren and lights (police car)", "E and L"],
	["Pause menu", "Esc or P"],
]
const HELP_GAMEPAD := [
	["Steer", "Left stick or D-pad"],
	["Go / brake or reverse", "Right trigger or A / left trigger or B"],
	["Horn", "X"],
	["Boost (race track)", "Y"],
	["Siren and lights (police car)", "Right bumper and left bumper"],
	["Pause menu", "Start"],
]

const STICK_DEADZONE := 0.2

static func setup() -> void:
	if InputMap.has_action("horn"):
		return
	_action("steer_left", [_key(KEY_LEFT), _key(KEY_A), _btn(JOY_BUTTON_DPAD_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_action("steer_right", [_key(KEY_RIGHT), _key(KEY_D), _btn(JOY_BUTTON_DPAD_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_action("drive_forward", [_key(KEY_UP), _key(KEY_W), _btn(JOY_BUTTON_A), _btn(JOY_BUTTON_DPAD_UP),
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_action("drive_back", [_key(KEY_DOWN), _key(KEY_S), _key(KEY_SPACE), _btn(JOY_BUTTON_B), _btn(JOY_BUTTON_DPAD_DOWN),
		_axis(JOY_AXIS_TRIGGER_LEFT, 1.0), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_action("horn", [_key(KEY_H), _btn(JOY_BUTTON_X)])
	_action("boost", [_key(KEY_B), _key(KEY_SHIFT), _btn(JOY_BUTTON_Y)])
	_action("jump", [_key(KEY_J), _btn(JOY_BUTTON_Y)])
	_action("siren", [_key(KEY_E), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_action("lights", [_key(KEY_L), _btn(JOY_BUTTON_LEFT_SHOULDER)])
	_action("pause", [_key(KEY_ESCAPE), _key(KEY_P), _btn(JOY_BUTTON_START)])

static func _action(name: String, events: Array) -> void:
	InputMap.add_action(name, STICK_DEADZONE)
	for e in events:
		InputMap.action_add_event(name, e)

static func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

static func _btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e

static func _axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e

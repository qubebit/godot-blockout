@tool
class_name BlockoutToolbar
extends HBoxContainer

signal edit_mode_toggled(enabled: bool)
signal convert_requested()

@onready var _edit_mode_button: Button = $EditModeButton
@onready var _convert_button: Button = $ConvertButton


func _ready() -> void:
    _edit_mode_button.toggled.connect(edit_mode_toggled.emit)
    _convert_button.pressed.connect(convert_requested.emit)
    _update_icons()


func _notification(what: int) -> void:
    if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
        _update_icons()


func set_available_tools(can_edit: bool, can_convert: bool) -> void:
    _edit_mode_button.visible = can_edit
    _convert_button.visible = can_convert
    visible = can_edit or can_convert


func set_edit_mode_pressed(enabled: bool) -> void:
    _edit_mode_button.set_pressed_no_signal(enabled)


func set_edit_mode_shortcut(shortcut: Shortcut) -> void:
    _edit_mode_button.shortcut = shortcut


func _update_icons() -> void:
    _edit_mode_button.icon = get_theme_icon("Edit", "EditorIcons")
    _convert_button.icon = get_theme_icon("ReparentToNewNode", "EditorIcons")

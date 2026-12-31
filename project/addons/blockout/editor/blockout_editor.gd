@tool
class_name BlockoutEditor
extends RefCounted

const BlockoutEditModeBannerScene: PackedScene = preload(
    "res://addons/blockout/editor/blockout_edit_mode_banner.tscn"
)
const EDIT_MODE_ACTION := "Toggle Edit Mode"
const CONVERT_ACTION := "Convert to CSGInstance3D"
const EDIT_MODE_SHORTCUT := "blockout/toggle_edit_mode"
const EDIT_MODE_BANNER_NAME := "BlockoutEditModeBanner"

var _plugin: EditorPlugin
var _toolbar: BlockoutToolbar
var _edited_node: CSGInstance3D = null
var _banners: Array[BlockoutEditModeBanner] = []


func _init(plugin: EditorPlugin, toolbar: BlockoutToolbar) -> void:
    _plugin = plugin
    _toolbar = toolbar


func register_edit_mode_shortcut() -> Shortcut:
    var key_event := InputEventKey.new()
    key_event.keycode = KEY_E
    key_event.command_or_control_autoremap = true

    var shortcut := Shortcut.new()
    shortcut.resource_name = "Toggle Edit Mode"
    shortcut.events = [key_event]

    var settings := EditorInterface.get_editor_settings()
    settings.add_shortcut(EDIT_MODE_SHORTCUT, shortcut)
    return settings.get_shortcut(EDIT_MODE_SHORTCUT)


func handles(object: Object) -> bool:
    return _get_csg_instance(object) != null


func edit(object: Object) -> void:
    var node := _get_csg_instance(object)
    if node == null:
        _clear_edit_state()
        return

    _set_edited_node(node)
    _update_available_tools()
    _refresh_edit_mode()


func make_visible(visible: bool) -> void:
    if visible:
        return

    _clear_edit_state()


func on_selection_changed() -> void:
    call_deferred("_sync_edit_state_with_selection")


func on_edit_mode_toggled(enabled: bool) -> void:
    _set_edit_mode(enabled)


func on_convert_requested() -> void:
    var shapes := _get_convertible_shapes()
    if shapes.is_empty():
        return

    var instance := _commit_conversion(shapes)
    var selection := EditorInterface.get_selection()
    selection.clear()
    selection.add_node(instance)
    EditorInterface.edit_node(instance)


func update_viewport_overlay(overlay: Control) -> void:
    var banner := _get_or_create_edit_mode_banner(overlay)
    if not _is_edited_node_current():
        banner.hide()
        return

    var shortcut := EditorInterface.get_editor_settings().get_shortcut(EDIT_MODE_SHORTCUT)
    banner.update_text(_edited_node.is_edit_mode(), shortcut)
    banner.show()


func _sync_edit_state_with_selection() -> void:
    if _edited_node != null and not _is_edited_node_selected():
        _clear_edit_state()
        return

    _update_available_tools()


func _clear_edit_state() -> void:
    for banner in _banners:
        banner.hide()
    _set_edited_node(null)
    _update_available_tools()
    _plugin.update_overlays()


func _update_available_tools() -> void:
    _toolbar.set_available_tools(_edited_node != null, not _get_convertible_shapes().is_empty())


func _set_edited_node(node: CSGInstance3D) -> void:
    # Edit mode adds or removes the CSG root, so this also catches undo, redo and automatic changes.
    if is_instance_valid(_edited_node):
        _edited_node.child_order_changed.disconnect(_refresh_edit_mode)
    _edited_node = node
    if _edited_node != null:
        _edited_node.child_order_changed.connect(_refresh_edit_mode, CONNECT_DEFERRED)


func _refresh_edit_mode() -> void:
    if not is_instance_valid(_edited_node):
        return

    _toolbar.set_edit_mode_pressed(_edited_node.is_edit_mode())
    _plugin.update_overlays()


func _set_edit_mode(enabled: bool) -> void:
    if _is_edited_node_current():
        _select_edited_node()
        _commit_edit_mode_change(enabled)
    _refresh_edit_mode()


func _select_edited_node() -> void:
    var selection := _plugin.get_editor_interface().get_selection()
    selection.clear()
    selection.add_node(_edited_node)


func _commit_edit_mode_change(enabled: bool) -> void:
    var undo_redo := _plugin.get_undo_redo()
    undo_redo.create_action(EDIT_MODE_ACTION)
    undo_redo.add_do_method(_edited_node, "set_edit_mode", enabled)
    undo_redo.add_undo_method(_edited_node, "set_edit_mode", not enabled)
    undo_redo.commit_action()


## Returns the selected root CSG shapes in tree order, or nothing if any selected node can't be converted.
func _get_convertible_shapes() -> Array[CSGShape3D]:
    var shapes: Array[CSGShape3D] = []
    var scene_root := EditorInterface.get_edited_scene_root()
    for node in EditorInterface.get_selection().get_top_selected_nodes():
        var shape := node as CSGShape3D
        if shape == null or not shape.is_root_shape() or shape.owner != scene_root:
            return []
        if _get_csg_instance(shape) != null:
            return []
        shapes.append(shape)

    shapes.sort_custom(func(a: Node, b: Node) -> bool: return b.is_greater_than(a))
    return shapes


func _commit_conversion(shapes: Array[CSGShape3D]) -> CSGInstance3D:
    var scene_root := EditorInterface.get_edited_scene_root()
    var first := shapes[0]
    var parent := first.get_parent()
    var instance := CSGInstance3D.new()
    instance.name = "CSGInstance3D"
    instance.position = first.position

    var undo_redo := _plugin.get_undo_redo()
    undo_redo.create_action(CONVERT_ACTION, UndoRedo.MERGE_DISABLE, scene_root)
    undo_redo.add_do_reference(instance)
    undo_redo.add_do_method(parent, "add_child", instance, true)
    undo_redo.add_do_method(parent, "move_child", instance, first.get_index())
    undo_redo.add_do_method(instance, "set_owner", scene_root)

    var target: Node = instance
    if shapes.size() > 1:
        target = CSGCombiner3D.new()
        target.name = "CSGCombiner3D"
        instance.add_child(target)
        undo_redo.add_do_method(target, "set_owner", scene_root)

    var used_names: Array[StringName] = []
    for shape in shapes:
        undo_redo.add_do_property(shape, "name", _make_unique_name(shape.name, used_names))
        undo_redo.add_do_method(shape, "reparent", target)
        undo_redo.add_undo_method(shape, "reparent", shape.get_parent())
        undo_redo.add_undo_property(shape, "name", shape.name)
        undo_redo.add_undo_property(shape, "transform", shape.transform)

    # Sibling indices are only valid again once the instance is gone and every shape is back.
    undo_redo.add_undo_method(parent, "remove_child", instance)
    for shape in shapes:
        undo_redo.add_undo_method(shape.get_parent(), "move_child", shape, shape.get_index())
    undo_redo.commit_action()
    return instance


func _make_unique_name(base_name: StringName, used_names: Array[StringName]) -> StringName:
    var unique_name := base_name
    var suffix := 2
    while used_names.has(unique_name):
        unique_name = StringName("%s_%d" % [base_name, suffix])
        suffix += 1
    used_names.append(unique_name)
    return unique_name


func _is_edited_node_current() -> bool:
    if _edited_node == null:
        return false
    if not is_instance_valid(_edited_node):
        return false
    if not _is_edited_node_selected():
        return false

    var scene_root := _plugin.get_editor_interface().get_edited_scene_root()
    if scene_root == null:
        return false
    return scene_root == _edited_node or scene_root.is_ancestor_of(_edited_node)


func _is_edited_node_selected() -> bool:
    var selection := _plugin.get_editor_interface().get_selection()
    for selected_node: Node in selection.get_selected_nodes():
        if _get_csg_instance(selected_node) == _edited_node:
            return true
    return false


func _get_or_create_edit_mode_banner(overlay: Control) -> BlockoutEditModeBanner:
    var banner := overlay.get_node_or_null(EDIT_MODE_BANNER_NAME) as BlockoutEditModeBanner
    if banner == null:
        banner = BlockoutEditModeBannerScene.instantiate() as BlockoutEditModeBanner
        overlay.add_child(banner)
    if not _banners.has(banner):
        _banners.append(banner)
    return banner


func _get_csg_instance(object: Object) -> CSGInstance3D:
    if not object is Node:
        return null
    return _find_csg_instance_ancestor(object as Node)


func _find_csg_instance_ancestor(node: Node) -> CSGInstance3D:
    var current: Node = node
    while current != null:
        if current is CSGInstance3D:
            return current as CSGInstance3D
        current = current.get_parent()
    return null

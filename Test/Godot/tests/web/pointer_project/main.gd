extends Node

func _ready():
    print("POINTER_READY")

func _input(event):
    if event is InputEventMouseButton:
        print("POINTER_BUTTON %d %d %d %d %d %d %d" % [
            event.button_index, int(event.pressed), int(event.double_click),
            int(event.button_mask), int(event.position.x), int(event.position.y), int(event.shift_pressed)])
    elif event is InputEventMouseMotion:
        if event.button_mask:
            print("POINTER_DRAG %d %d %d" % [
                int(event.button_mask), int(event.position.x), int(event.position.y)])
        else:
            print("POINTER_HOVER %d %d" % [int(event.position.x), int(event.position.y)])

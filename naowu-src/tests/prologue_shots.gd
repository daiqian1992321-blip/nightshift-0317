extends "res://tests/prologue_test.gd"
## 截图自检：xvfb-run -a $GODOT --path . --resolution 1688x780 -s tests/prologue_shots.gd -- --test
var n := 0
func snap(name: String) -> void:
	await process_frame; await process_frame
	var img := root.get_viewport().get_texture().get_image()
	n += 1
	DirAccess.make_dir_recursive_absolute("user://pshots")
	img.save_jpg("user://pshots/%02d_%s.jpg" % [n, name], 0.8)

func _initialize() -> void:
	var scene: Node = load("res://prologue.tscn").instantiate()
	root.add_child(scene)
	P = scene
	await process_frame
	P.start(); await idle(10)
	await snap("pod")
	P.look = Vector2(1, 0.3); await idle(5); await snap("pod_look_right"); P.look = Vector2.ZERO
	await tap(at("pod", "near", Vector2(1750, 620))); await snap("lever_cu")
	await back()
	await tap(at("pod", "near", Vector2(300, 850))); await snap("cuff")
	await back()
	P.down(at("pod", "near", P.BUCKLE_REST)); await process_frame
	for k in 10:
		P.move(at("pod", "near", P.BUCKLE_REST.lerp(Vector2(1500, 600), k / 10.0))); await process_frame
	for k in 20: await process_frame
	await snap("strap_drag")
	var ring: Vector2 = P.ring_pos()
	for k in 10:
		P.move(at("pod", "near", Vector2(1500, 600).lerp(ring, k / 10.0))); await process_frame
	var half: Vector2 = P.PIVOT + Vector2(-16, P.LEVER_LEN).rotated(P.THETA_MAX * 0.6)
	for k in 10:
		P.move(at("pod", "near", ring.lerp(half, k / 10.0))); await process_frame
	for k in 20: await process_frame
	await snap("lever_half")
	var full: Vector2 = P.PIVOT + Vector2(-16, P.LEVER_LEN).rotated(P.THETA_MAX * 1.2)
	for k in 10:
		P.move(at("pod", "near", half.lerp(full, k / 10.0))); await process_frame
	P.up(at("pod", "near", full)); await idle(30)
	await snap("unlocked")
	await tap(at("pod", "far", Vector2(900, 420))); await idle(10)
	await snap("lab")
	P.ghost.modulate.a = 0.55; await snap("ghost"); P.ghost.modulate.a = 0.0
	await tap(at("lab", "near", Vector2(1360, 600))); await snap("term"); await back()
	await tap(at("lab", "near", Vector2(910, 800))); await snap("plate")
	await drag([Vector2(470, 300), Vector2(760, 430)]); await snap("plate_half")
	await back()
	await tap(at("lab", "near", Vector2(900, 500))); await snap("podcu"); await back()
	await tap(at("lab", "far", Vector2(1760, 500))); await idle(10); await snap("end")
	print("shots ", n)
	quit(0)

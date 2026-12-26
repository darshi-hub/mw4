extends RigidBody3D
class_name FlashbangProjectile

var fuse_time: float = 1.65
var bounced: bool = false
var _exploded: bool = false


func _ready() -> void:
	mass = 0.28
	collision_layer = 0
	collision_mask = 1
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(_on_hit)

	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.032
	cs.height = 0.125
	col.shape = cs
	add_child(col)

	var scene = load("res://assets/models/flashbang_m84.glb")
	if scene:
		var inst = scene.instantiate()
		add_child(inst)

	var phys := PhysicsMaterial.new()
	phys.bounce = 0.48
	phys.friction = 0.6
	physics_material_override = phys


func _on_hit(_body: Node) -> void:
	if not bounced:
		bounced = true
	AudioMgr.play_3d("grenade_bounce", global_position, -4.0, 24.0, 0.12)


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	fuse_time -= delta
	if fuse_time <= 0.0:
		_explode()


func _explode() -> void:
	_exploded = true
	AudioMgr.play_3d("flashbang_blast", global_position, 2.0, 80.0, 0.03)
	FxSpawner.spawn_decal(get_parent(), "scorch_mark.png", global_position - Vector3(0, 0.03, 0), Vector3.UP, 1.35)
	FxSpawner._spawn_dust(get_parent(), global_position + Vector3(0, 0.2, 0), Vector3.UP, Color(0.92, 0.92, 0.88), 10, 1.6)

	# Dynamic intense flash light
	var l := OmniLight3D.new()
	l.light_color = Color(0.95, 0.97, 1.0)
	l.light_energy = 16.0
	l.omni_range = 24.0
	get_parent().add_child(l)
	l.global_position = global_position + Vector3(0, 0.35, 0)
	var tw = get_parent().create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.22)
	tw.tween_callback(l.queue_free)

	GameState.flash_event.emit(global_position, 1.0)

	# Stun nearby enemies
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.has_method("apply_flashbang"):
			var d = global_position.distance_to(enemy.global_position)
			if d < 14.0:
				enemy.apply_flashbang(lerpf(4.8, 1.6, d / 14.0))

	queue_free()

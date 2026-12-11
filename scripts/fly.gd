extends CharacterBody3D
# The player's fly: flies, lands, walks on its own six legs and feeds like a real fly.
# The model is "Fly" by Lukas Hahn Graphics (CC BY 4.0), prepared by tools/prepare_fly.py.

const SPEED := 5.0
const WALK_SPEED := 1.1
const ACCEL := 7.0
const RADIUS := 0.13
const MODEL_SCALE := 0.34
const SPIT_TIME := 0.9        # saliva first, then sucking
const Cosmetics := preload("res://scripts/cosmetics.gd")
const DASH_TIME := 0.5
const DASH_COOLDOWN := 6.0

var is_local := false
var color := Color(0.2, 0.7, 1.0)
var throttle := 0.0           # 0..1, set by the left half of the screen
var jump := false
var yaw := 0.0
var pitch := -0.2
var stun := 0.0
var walking := false
var food_top := -INF          # surface of the food under us, set by the game
var feed_time := 0.0
var feeding := ""             # "", "spit", "suck"
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var first_person := false
var pull := Vector3.ZERO      # vacuum suction, set every frame by the game
var dizzy := 0.0              # after a fast crash into another fly
var _bump_wait := 0.0
var dash := 0.0
var dash_cool := 0.0
var shake := 0.0
var hat_id := "":
	set(value):
		hat_id = value
		_refresh_hat()
var squashed := false:
	set(value):
		if value and not squashed:
			_splat()
		squashed = value
		if visual:
			visual.scale = Vector3(1.9, 0.06, 1.9) if value else Vector3.ONE
var _hat: Node3D
var wing_lost := "":
	set(value):
		if value != "" and wing_lost == "":
			_detach_wing(value)
		wing_lost = value
var _sparks: CPUParticles3D
var _buzz: AudioStreamPlayer3D
var _slurp: AudioStreamPlayer3D
var _stars: Label3D

var visual: Node3D
var camera: Camera3D
var _parts := {}              # third person model
var _fp: Node3D               # your own front legs and mouth, seen from the eyes
var _fp_parts := {}
var _rest := {}
var _puddle: MeshInstance3D
var _time := 0.0
var _step := 0.0
var _last := Vector3.ZERO
var _moving := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	shape.shape = sphere
	add_child(shape)
	visual = Node3D.new()
	visual.position.y = 0.03      # feet touch the ground
	add_child(visual)
	_parts = _make_model(visual)
	var marker := Label3D.new()
	marker.text = "▼"
	marker.modulate = color
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.pixel_size = 0.0022
	marker.position.y = 0.3
	marker.visible = not is_local
	add_child(marker)
	_build_puddle()
	_sparks = CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.005
	dot.height = 0.01
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.9, 0.3)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.8, 0.2)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = glow
	_sparks.mesh = dot
	_sparks.amount = 14
	_sparks.lifetime = 0.55
	_sparks.direction = Vector3(0, 1, 0)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 0.25
	_sparks.initial_velocity_max = 0.55
	_sparks.gravity = Vector3(0, -0.8, 0)
	_sparks.emitting = false
	_sparks.position = Vector3(0, 0.05, -0.12)
	add_child(_sparks)
	_refresh_hat()
	add_to_group("flies")
	_buzz = _sound("res://assets/sfx/buzz.mp3", -10.0)
	_slurp = _sound("res://assets/sfx/slurp.mp3", -4.0)
	_stars = Label3D.new()
	_stars.text = "* * *"
	_stars.modulate = Color(1, 0.9, 0.2)
	_stars.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_stars.pixel_size = 0.003
	_stars.position.y = 0.2
	_stars.no_depth_test = true
	_stars.visible = false
	add_child(_stars)
	target_pos = position
	_last = position
	if is_local:
		var arm := SpringArm3D.new()
		arm.name = "Arm"
		arm.spring_length = 1.05
		arm.margin = 0.08
		arm.collision_mask = 1
		arm.top_level = true
		add_child(arm)
		camera = Camera3D.new()
		camera.fov = 76
		camera.near = 0.012
		arm.add_child(camera)
		camera.current = true
		_fp = Node3D.new()
		_fp.position = Vector3(0, -0.03, -0.028)
		_fp.scale = Vector3.ONE * 0.82
		camera.add_child(_fp)
		_fp_parts = _make_model(_fp)
		for name_ in _fp_parts:
			var shown: bool = name_ in ["leg_L0", "leg_R0", "proboscis"]
			_fp_parts[name_].visible = shown
			if shown:
				(_fp_parts[name_] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		set_first_person(true)


func _sound(path: String, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var stream := load(path) as AudioStream
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	p.stream = stream
	p.volume_db = db
	p.unit_size = 1.5
	p.max_distance = 25.0
	add_child(p)
	return p


# Two flies that hit each other at speed get dizzy and bounce apart.
func _check_bump(delta: float) -> void:
	_bump_wait = maxf(_bump_wait - delta, 0.0)
	dizzy = maxf(dizzy - delta, 0.0)
	if _bump_wait > 0.0 or walking:
		return
	for o in get_tree().get_nodes_in_group("flies"):
		if o == self or o.walking:
			continue
		var d: Vector3 = global_position - o.global_position
		if d.length() < RADIUS * 2.3 and maxf(_moving, o._moving) > 2.5:
			dizzy = 2.2
			_bump_wait = 3.0
			if is_local:
				velocity = d.normalized() * 4.0
			return


func _refresh_hat() -> void:
	if visual == null:
		return
	if _hat:
		_hat.queue_free()
		_hat = null
	if hat_id != "":
		_hat = Cosmetics.make(hat_id)
		visual.add_child(_hat)


func start_dash() -> bool:
	if dash_cool > 0.0 or walking or stun > 0.0:
		return false
	dash = DASH_TIME
	dash_cool = DASH_COOLDOWN
	return true


# A flat dark smear where a fly was squashed.
func _splat() -> void:
	var holder := get_parent()
	if holder == null:
		return
	var smear := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.2
	disc.bottom_radius = 0.2
	disc.height = 0.003
	smear.mesh = disc
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.38, 0.05, 0.04)
	wet.roughness = 0.12
	smear.material_override = wet
	for i in 6:
		var drop := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		var r := randf_range(0.02, 0.05)
		dm.top_radius = r
		dm.bottom_radius = r
		dm.height = 0.003
		drop.mesh = dm
		drop.material_override = wet
		var a := randf() * TAU
		drop.position = Vector3(cos(a), 0, sin(a)) * randf_range(0.2, 0.34)
		smear.add_child(drop)
	smear.top_level = true
	add_child(smear)
	smear.global_position = Vector3(global_position.x, global_position.y - RADIUS + 0.004, global_position.z)
	var tw := create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(smear, "scale", Vector3(0.01, 1, 0.01), 1.0)
	tw.tween_callback(smear.queue_free)


func lose_wing(side: String) -> void:
	if wing_lost != "" or squashed:
		return
	wing_lost = side
	stun = 0.6
	walking = false


# The torn wing tumbles away under real physics.
func _detach_wing(side: String) -> void:
	var wing = _parts.get("wing_" + side)
	var holder := get_parent()
	if wing == null or holder == null:
		return
	var piece := RigidBody3D.new()
	piece.collision_layer = 0
	piece.collision_mask = 1
	piece.mass = 0.002
	piece.gravity_scale = 0.25
	piece.linear_damp = 1.5
	piece.angular_damp = 0.6
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.1, 0.01, 0.12)
	shape.shape = box
	piece.add_child(shape)
	var copy := (wing as MeshInstance3D).duplicate() as MeshInstance3D
	copy.position = Vector3.ZERO
	copy.rotation = Vector3.ZERO
	piece.add_child(copy)
	holder.add_child(piece)
	piece.global_transform = (wing as Node3D).global_transform
	var out := 1.0 if side == "L" else -1.0
	piece.linear_velocity = Vector3(out * 0.9, 0.8, randf_range(-0.4, 0.4))
	piece.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	(wing as Node3D).visible = false
	var fp = _fp_parts.get("wing_" + side)
	if fp:
		(fp as Node3D).visible = false
	var tw := create_tween()
	tw.tween_interval(8.0)
	tw.tween_callback(piece.queue_free)


func _make_model(parent: Node3D) -> Dictionary:
	var model := (load("res://assets/fly_game.glb") as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * MODEL_SCALE
	parent.add_child(model)
	var parts := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		parts[String(node.name)] = node
		_rest[String(node.name)] = (node as Node3D).position
	for name_ in parts:
		if String(name_).begins_with("leg_"):
			_split_leg(parts[name_] as MeshInstance3D)
	# a hint of the player's colour on the body so friends can tell each other apart
	if parts.has("body"):
		var body := parts["body"] as MeshInstance3D
		for i in body.mesh.get_surface_count():
			var source := body.get_active_material(i) as BaseMaterial3D
			if source:
				var tinted := source.duplicate() as BaseMaterial3D
				tinted.emission_enabled = true
				tinted.emission = color * 0.06
				tinted.rim_enabled = true
				tinted.rim = 0.4
				body.set_surface_override_material(i, tinted)
	return parts


# Each leg is one rigid mesh: cut it in two at the middle so it can bend at a knee.
func _split_leg(leg: MeshInstance3D) -> void:
	var mesh := leg.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var order: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null and (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
		order = arrays[Mesh.ARRAY_INDEX]
	else:
		for i in verts.size():
			order.append(i)
	var tip := Vector3.ZERO
	for v in verts:
		if v.length() > tip.length():
			tip = v
	var axis := tip.normalized()
	var knee := tip * 0.5
	var reach := tip.length()
	var material := leg.get_active_material(0)
	var upper := SurfaceTool.new()
	var lower := SurfaceTool.new()
	upper.begin(Mesh.PRIMITIVE_TRIANGLES)
	lower.begin(Mesh.PRIMITIVE_TRIANGLES)
	upper.set_material(material)
	lower.set_material(material)
	for t in range(0, order.size() - 2, 3):
		var centre := (verts[order[t]] + verts[order[t + 1]] + verts[order[t + 2]]) / 3.0
		var low := axis.dot(centre) > axis.dot(knee)
		var st := lower if low else upper
		var shift := knee if low else Vector3.ZERO
		for k in 3:
			var vi := order[t + k]
			if vi < norms.size():
				st.set_normal(norms[vi])
			if vi < uvs.size():
				st.set_uv(uvs[vi])
			var along := axis.dot(verts[vi])
			var radial := verts[vi] - axis * along
			var fat := lerpf(2.2, 0.95, clampf(along / reach, 0.0, 1.0))   # thick thigh, thin foot
			st.add_vertex(axis * along + radial * fat - shift)
	leg.mesh = upper.commit()
	var shin := MeshInstance3D.new()
	shin.mesh = lower.commit()
	shin.position = knee
	leg.add_child(shin)
	var bend := axis.cross(Vector3.UP)
	bend = bend.normalized() if bend.length() > 0.01 else Vector3.RIGHT
	if (Quaternion(bend, 0.1) * axis).y < axis.y:
		bend = -bend                       # a positive angle lifts the foot
	# tiny claws and a foot pad at the tip
	var dark: Material = (material.duplicate() as BaseMaterial3D) if material is BaseMaterial3D else StandardMaterial3D.new()
	if dark is BaseMaterial3D:
		(dark as BaseMaterial3D).albedo_color = Color(0.12, 0.08, 0.05)
		(dark as BaseMaterial3D).albedo_texture = null
	var pad := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.014
	ball.height = 0.028
	pad.mesh = ball
	pad.material_override = dark
	pad.position = tip - knee
	shin.add_child(pad)
	var side_axis := axis.cross(Vector3.UP)
	side_axis = side_axis.normalized() if side_axis.length() > 0.01 else Vector3.RIGHT
	for sign_: float in [-1.0, 1.0]:
		var claw := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.008
		cone.height = 0.06
		claw.mesh = cone
		claw.material_override = dark
		var dir: Vector3 = (axis + Vector3.DOWN * 0.6 + side_axis * 0.3 * sign_).normalized()
		claw.basis = Basis(Quaternion(Vector3.UP, dir))
		claw.position = tip - knee + dir * 0.025
		shin.add_child(claw)
	leg.set_meta("shin", shin)
	leg.set_meta("bend", bend)


func _build_puddle() -> void:
	_puddle = MeshInstance3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.048
	drop.height = 0.096
	_puddle.mesh = drop
	var liquid := StandardMaterial3D.new()
	liquid.albedo_color = Color(0.78, 0.95, 0.7, 0.45)
	liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid.roughness = 0.02
	liquid.metallic_specular = 1.0
	liquid.emission_enabled = true
	liquid.emission = Color(0.1, 0.16, 0.07)
	_puddle.material_override = liquid
	_puddle.top_level = true
	_puddle.visible = false
	add_child(_puddle)


func look(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.006
	pitch = clampf(pitch - delta_px.y * 0.004, -1.25, 1.1)


func set_first_person(on: bool) -> void:
	first_person = on
	visual.visible = not on
	if _fp:
		_fp.visible = on
	var arm := get_node("Arm") as SpringArm3D
	arm.spring_length = 0.0 if on else 1.05


func swatted() -> void:
	squashed = walking          # hit while standing on a surface: flat as a pancake
	stun = 2.0
	walking = false
	dash = 0.0


# Called every frame by the game: over_food is true when food is within reach.
func feed(delta: float, over_food: bool) -> void:
	var still := walking and _moving < 0.5 or _moving < 0.25
	if over_food and still and stun <= 0.0:
		feed_time += delta
	else:
		feed_time = 0.0
	feeding = "" if feed_time <= 0.0 else ("spit" if feed_time < SPIT_TIME else "suck")


func _ground_below(reach: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.05, 0),
		global_position - Vector3(0, reach, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var y: float = hit.position.y if hit else -INF
	if food_top > -INF and global_position.y - food_top < reach:
		y = maxf(y, food_top)
	return y


func _physics_process(delta: float) -> void:
	_time += delta
	if not is_local:
		position = position.lerp(target_pos, minf(delta * 12.0, 1.0))
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, minf(delta * 12.0, 1.0))
	else:
		_move(delta)
	_check_bump(delta)
	var speed := (position - _last).length() / delta
	_last = position
	_moving = lerpf(_moving, speed, minf(delta * 10.0, 1.0))
	_animate(delta)
	if is_local:
		_update_camera(delta)


func _move(delta: float) -> void:
	dash_cool = maxf(dash_cool - delta, 0.0)
	var heading := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	if stun > 0.0:
		stun -= delta
		walking = false
		if squashed:
			velocity = Vector3.ZERO
		else:
			velocity = velocity.lerp(Vector3(0, -3.0, 0), minf(delta * ACCEL, 1.0))
			visual.rotation.z += delta * 14.0
			move_and_slide()
		if stun <= 0.0:
			squashed = false
	elif walking:
		var ground := _ground_below(0.55)
		var take_off := jump or (pitch > 0.4 and throttle > 0.3)
		if take_off or ground == -INF:
			walking = false
			velocity = heading * throttle * 1.5 + Vector3(0, (1.0 if wing_lost != "" else 2.6) if take_off else 0.0, 0)
		else:
			velocity = heading * throttle * WALK_SPEED
			velocity.y = clampf((ground + RADIUS - global_position.y) * 12.0, -2.0, 2.5)
			move_and_slide()
	else:
		var wish := Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw) * throttle * SPEED
		if jump:
			wish.y += 3.0
		# letting go close to a surface settles you down on it
		var near := _ground_below(0.7)
		if throttle < 0.2 and not jump and near > -INF:
			wish.y = -0.9
		if wing_lost != "":
			# one wing short: slower, sinking, and it veers towards the missing side
			wish *= 0.65
			wish.y -= 1.1
			if throttle > 0.1:
				yaw += (1.0 if wing_lost == "L" else -1.0) * 0.75 * delta
		velocity = velocity.lerp(wish, minf(delta * ACCEL, 1.0))
		move_and_slide()
		if not jump and velocity.y <= 0.05 and near > -INF and global_position.y - near < RADIUS + 0.05 and throttle < 0.6:
			walking = true
	jump = false
	pull = Vector3.ZERO
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, minf(delta * 12.0, 1.0))
	if stun <= 0.0:
		var tilt := sin(_time * 8.0) * 0.5 if dizzy > 0.0 else 0.0
		if wing_lost != "" and not walking:
			tilt = 0.7 if wing_lost == "L" else -0.7
		visual.rotation.z = lerpf(visual.rotation.z, tilt, minf(delta * 8.0, 1.0))


func _animate(delta: float) -> void:
	_step += delta * clampf(_moving * 22.0, 0.0, 26.0)
	var gait := clampf(_moving * 2.0, 0.0, 1.0)
	var flying := not walking
	var idle := walking and _moving < 0.12 and feeding == "" and stun <= 0.0
	for set_ in [_parts, _fp_parts]:
		if set_.is_empty():
			continue
		var own: bool = set_ == _fp_parts
		if not own and set_.has("body"):
			# the body rises in the middle of each step and sways from side to side
			var model := (set_["body"] as Node3D).get_parent() as Node3D
			var stepping := walking and not idle and stun <= 0.0
			var lift := (0.5 + 0.5 * cos(_step * 2.0)) * 0.01 * gait if stepping else 0.0
			var base := -0.012 if walking else 0.0
			model.position.y = lerpf(model.position.y, base + lift, minf(delta * 20.0, 1.0))
			var sway := sin(_step) * 0.03 * gait if stepping else 0.0
			model.rotation.z = lerpf(model.rotation.z, sway, minf(delta * 12.0, 1.0))
		for side in ["L", "R"]:
			var s := 1.0 if side == "L" else -1.0
			for i in 3:
				var leg: Node3D = set_.get("leg_%s%d" % [side, i])
				if leg == null:
					continue
				# tripod gait: front+back of one side move with the middle of the other
				var phase := _step + (0.0 if (i % 2 == 0) == (side == "L") else PI)
				var turn := Vector3.ZERO
				if walking and not idle:
					# the real fly keeps a short, steady stride: the rear legs swing least
					var reach: float = [0.4, 0.3, 0.2][i]
					turn.y = sin(phase) * reach * gait
					turn.z = -s * maxf(cos(phase), 0.0) * 0.4 * gait
					turn.x = 0.0
				elif idle:
					if i == 0:
						# front legs rubbed together like a real fly cleaning itself
						turn.x = -0.85 + sin(_time * 16.0 + (0.0 if side == "L" else PI)) * 0.22
						turn.y = s * (0.35 + sin(_time * 16.0) * 0.2)
					elif i == 2 and fmod(_time, 7.0) > 4.0:
						# now and then the back legs brush the wings
						turn.x = 0.55 + sin(_time * 13.0 + (0.0 if side == "L" else PI)) * 0.3
				else:
					turn.x = -0.35 if i > 0 else 0.0
				if own and i == 0:
					turn.x += 1.1                       # reach forward into view
					turn.y += s * 0.05
					if feeding != "":
						turn.y += -s * absf(sin(_time * 9.0)) * 0.12
				leg.rotation = leg.rotation.lerp(turn, minf(delta * 25.0, 1.0))
				if leg.has_meta("shin"):
					var flex := 0.1
					if walking and not idle:
						flex += maxf(cos(phase), 0.0) * 0.5 * gait     # the knee folds while the foot swings forward
					elif idle and i == 0:
						flex += 0.5 + sin(_time * 16.0) * 0.15
					elif not walking and i > 0:
						flex += 0.5                                    # legs tucked up in flight
					var now: float = leg.get_meta("flex", 0.0)
					now = lerpf(now, flex, minf(delta * 25.0, 1.0))
					leg.set_meta("flex", now)
					(leg.get_meta("shin") as Node3D).basis = Basis(leg.get_meta("bend") as Vector3, now)
			var wing: Node3D = set_.get("wing_%s" % side)
			if wing and wing_lost != side:
				var twitch := sin(_time * 40.0) * 0.06 if idle and fmod(_time, 3.0) > 2.6 else 0.0
				wing.rotation = Vector3(0, 0, -s * sin(_time * 75.0) * 0.55) if flying else Vector3(0, -s * 0.55 + twitch, 0)
		var tube: Node3D = set_.get("proboscis")
		if tube:
			var out := feeding != ""
			var full := 1.45 if own else 1.75
			var thick := 1.0 if own or not out else 1.8
			tube.scale.x = thick
			tube.scale.z = thick
			var length := full if out else 0.12
			if feeding == "suck":
				length = full + sin(_time * 16.0) * 0.09
			tube.scale.y = lerpf(tube.scale.y, length, minf(delta * 9.0, 1.0))
			tube.rotation.x = lerpf(tube.rotation.x, (0.8 if own else 0.25) if out else 0.0, minf(delta * 9.0, 1.0))
			tube.visible = out or tube.scale.y > 0.2
	_stars.visible = dizzy > 0.0 and not (is_local and first_person)
	var flat := Vector3(1.9, 0.06, 1.9) if squashed else Vector3.ONE
	visual.scale = visual.scale.lerp(flat, minf(delta * 30.0, 1.0))
	_sparks.emitting = feeding == "suck"
	var flying_now := not walking and stun <= 0.0
	if flying_now and not _buzz.playing:
		_buzz.play()
	elif not flying_now and _buzz.playing:
		_buzz.stop()
	_buzz.pitch_scale = 0.8 + clampf(_moving / SPEED, 0.0, 1.0) * 0.5
	if feeding == "suck" and not _slurp.playing:
		_slurp.play()
	elif feeding != "suck" and _slurp.playing:
		_slurp.stop()
	# the saliva pool: spreads while spitting, drawn back in while sucking
	_puddle.visible = feeding != ""
	if _puddle.visible:
		var grow := clampf(feed_time / SPIT_TIME, 0.0, 1.0)
		if feeding == "suck":
			grow = 0.65 + 0.35 * absf(sin((feed_time - SPIT_TIME) * 3.0))
		var heading := Vector3.FORWARD.rotated(Vector3.UP, visual.rotation.y)
		var at := global_position + heading * 0.15
		at.y = maxf(food_top, global_position.y - RADIUS) + 0.008
		_puddle.global_position = at
		_puddle.scale = Vector3(grow, grow * 0.22, grow)


func _update_camera(delta: float) -> void:
	var arm := get_node("Arm") as SpringArm3D
	arm.global_position = global_position + Vector3(0, 0.02 if first_person else 0.18, 0)
	shake = maxf(shake - delta * 2.0, 0.0)
	camera.h_offset = randf_range(-1.0, 1.0) * shake * 0.012
	camera.v_offset = randf_range(-1.0, 1.0) * shake * 0.012
	var bank := 0.0
	if (stun > 0.0 or dizzy > 0.0) and first_person:
		bank = sin(_time * 11.0) * (0.9 if stun > 0.0 else 0.5)
	arm.rotation = Vector3(pitch, yaw, lerpf(arm.rotation.z, bank, minf(delta * 8.0, 1.0)))
	var fov := (92.0 if first_person else 74.0) + (0.0 if walking else velocity.length() * 1.6)
	camera.fov = lerpf(camera.fov, fov, minf(delta * 4.0, 1.0))

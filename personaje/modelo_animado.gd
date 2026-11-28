extends Node3D

# Raíz de los modelos de personaje (personaje/*.glb, hechos en Blender con
# herramientas/personajes_blender.py). glTF no guarda si una animación se repite:
# aquí se marcan las que van en bucle (caminar, correr, quieto, comer). Las demás
# (golpe, morir, recoger) se reproducen una vez.
const EN_BUCLE = ["idle", "walk", "sprint", "crouch"]

# Velocidad de cada animación, por si un modelo se ve muy rápido o muy lento.
@export var velocidad = 1.0

func _ready():
	var anim = get_node_or_null("AnimationPlayer")
	if anim == null:
		return
	anim.speed_scale = velocidad
	for nombre in EN_BUCLE:
		if anim.has_animation(nombre):
			anim.get_animation(nombre).loop_mode = Animation.LOOP_LINEAR
	if anim.has_animation("idle"):
		anim.play("idle")

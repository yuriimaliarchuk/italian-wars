class_name WarSystem
extends RefCounted
## Основа системи бою. war — сам бій: стан (battle_state.gd), накази (battle.gd) і решта систем (war.fire, war.mood…).
## Системи одна одну не успадковують: правка однієї не може мовчки перекрити іншу, а чужу функцію видно з виклику.

const U := preload("res://scripts/data_util.gd")
const Formation := preload("res://scripts/sim/formation.gd")
const Doctrine := preload("res://scripts/sim/doctrine.gd")
const Dice := preload("res://scripts/sim/dice.gd")

var war: War


func _init(w: War) -> void:
	war = w

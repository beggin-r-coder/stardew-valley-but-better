class_name EnemyDefinition
extends Resource
## Everything that makes an enemy type, as data. The behaviour archetype picks the
## script (Slime / Boar / Spirit); numbers, senses, territory, attacks and rewards
## are tuned here.

enum Archetype { SLIME, BOAR, SPIRIT }

@export var coat := Color.WHITE
@export var id: StringName = &""
@export var display_name := ""
@export var archetype: Archetype = Archetype.SLIME
@export_file("*.json") var sprite_manifest := ""

@export_group("Stats")
@export var max_health := 30.0
@export var attack := 0.0
@export var defense := 0.0
@export var move_speed := 2.0
@export var chase_speed := 2.8
## Knockback taken is divided by mass.
@export var mass := 1.0
## Takes no stagger while committed to an attack (boar charge).
@export var super_armor_when_attacking := false

@export_group("Senses and territory")
@export var detect_radius := 7.0
## Beyond this distance from home the enemy gives up and returns.
@export var territory_radius := 12.0
@export var attack_trigger_range := 1.4
@export var wander_radius := 4.0
## Seconds between "think" updates when the player is near (AI LOD scales it).
@export var think_interval := 0.12

@export_group("Attacks")
@export var attack_def: AttackDefinition
## Seconds the danger telegraph is shown before the attack becomes active.
@export var telegraph_time := 0.6
@export var recover_time := 0.8
@export var attack_cooldown := 1.2

@export_group("Rewards")
@export var xp := 10
@export var loot: LootTable

@export_group("Traits")
## Regional behaviours layered on the archetype (see Enemy):
##   chill        hits slow the player for a few seconds
##   split        bursts into two smaller copies on death
##   shell        takes little damage unless struck while recovering or staggered
##   blink        relocates around the player after each cast
##   double_charge  follows a charge with a second, quicker one
##   glow         carries its own small light
##   summon       calls allies at 2/3 and 1/3 health
@export var traits: PackedStringArray = []
## Visual scale (bosses, split offspring). Hurtbox and body come from the
## fields below and are not scaled.
@export var size := 1.0
@export var boss := false
## Enemy ids summoned by the "summon" trait.
@export var summons: PackedStringArray = []

@export_group("Look")
@export var hit_flash_color := Color(1, 1, 1)
@export var shadow_size := Vector2(0.8, 0.42)
@export var hurtbox_radius := 0.4
@export var hurtbox_height := 0.8
@export var body_radius := 0.35
@export var health_bar_height := 1.0

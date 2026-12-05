class_name DefenderController
extends RefCounted
## Produces the level an attacker faces. Implementations: ScriptedDefender (campaign),
## AIDefender (easy/normal/hard), HumanDefender (a player-built DefenseLoadout).
## req: { attackerRace, seed, template?, tier?, depth?, kind?, scouting?: SwarmLoadout, limits?: {archetypes, maxTier} }

var kind: String = "abstract"


func level(_req: Dictionary) -> Dictionary:
	return {}

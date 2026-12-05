extends Node
## Global signals between screens / widgets.

signal screen_requested(screen: String, params: Dictionary)
signal save_changed
signal run_changed
signal toast(text: String)
signal battle_finished(result: Dictionary)

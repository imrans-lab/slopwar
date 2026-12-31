@abstract
class_name CampaignScene
extends Node3D
## The player's active campaign scene, whether in an encounter or between stars.

@abstract func is_scene() -> bool


@abstract func handle(event: InputEvent, direction: Vector2i) -> bool


@abstract func show_captions(enabled: bool) -> void


@abstract func release_input() -> void

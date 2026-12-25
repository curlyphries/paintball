class_name ModeFactory
extends RefCounted
## Turns a ModeConfig into the rules object that plays it.


static func create(config: ModeConfig) -> ModeRules:
	match config.kind:
		ModeConfig.Kind.ELIMINATION:
			return EliminationRules.new()
		ModeConfig.Kind.FREE_FOR_ALL:
			return FfaRules.new()
		_:
			return TdmRules.new()

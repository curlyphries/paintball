extends GutTest
## ModeFactory: every ModeConfig.Kind gets the rules class that plays it.


func test_team_deathmatch_gets_tdm_rules() -> void:
	assert_true(_rules_for(ModeConfig.Kind.TEAM_DEATHMATCH) is TdmRules)


func test_elimination_gets_elimination_rules() -> void:
	assert_true(_rules_for(ModeConfig.Kind.ELIMINATION) is EliminationRules)


func test_free_for_all_gets_ffa_rules() -> void:
	assert_true(_rules_for(ModeConfig.Kind.FREE_FOR_ALL) is FfaRules)


func test_every_kind_gets_some_rules() -> void:
	for kind: ModeConfig.Kind in ModeConfig.Kind.values():
		assert_not_null(_rules_for(kind), "kind %d has no rules" % kind)


func test_each_call_makes_a_fresh_rules_object() -> void:
	var first: ModeRules = _rules_for(ModeConfig.Kind.TEAM_DEATHMATCH)
	var second: ModeRules = _rules_for(ModeConfig.Kind.TEAM_DEATHMATCH)
	assert_ne(first, second)


func test_kinds_do_not_share_a_rules_class_by_accident() -> void:
	assert_false(_rules_for(ModeConfig.Kind.TEAM_DEATHMATCH) is EliminationRules)
	assert_false(_rules_for(ModeConfig.Kind.TEAM_DEATHMATCH) is FfaRules)
	assert_false(_rules_for(ModeConfig.Kind.ELIMINATION) is TdmRules)
	assert_false(_rules_for(ModeConfig.Kind.FREE_FOR_ALL) is TdmRules)


func _rules_for(kind: ModeConfig.Kind) -> ModeRules:
	var config := ModeConfig.new()
	config.kind = kind
	return ModeFactory.create(config)

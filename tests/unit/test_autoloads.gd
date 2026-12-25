extends GutTest
## The two autoloads the new game path relies on exist while unit tests run.


func test_game_settings_autoload_is_in_the_tree() -> void:
	var node: Node = get_tree().root.get_node_or_null(^"GameSettings")
	assert_not_null(node, "GameSettings autoload should be under /root during tests")


func test_network_manager_autoload_is_in_the_tree() -> void:
	var node: Node = get_tree().root.get_node_or_null(^"NetworkManager")
	assert_not_null(node, "NetworkManager autoload should be under /root during tests")


func test_autoload_names_resolve_in_scripts() -> void:
	assert_true(GameSettings is Node, "the GameSettings name should resolve to the autoload")
	assert_true(NetworkManager is Node, "the NetworkManager name should resolve to the autoload")

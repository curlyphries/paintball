class_name MapIssue
extends RefCounted
## One problem the map validator found, written so whoever builds the map can fix it.

enum Severity { WARNING, ERROR }

## Short machine name, such as &"marker_off_navmesh". Tests match on this.
var code: StringName = &""
var severity: Severity = Severity.ERROR
var message: String = ""
## Where in the map the problem is. Zero when it isn't about one spot.
var position: Vector3 = Vector3.ZERO


static func error(issue_code: StringName, text: String, where := Vector3.ZERO) -> MapIssue:
	return _make(issue_code, Severity.ERROR, text, where)


static func warning(issue_code: StringName, text: String, where := Vector3.ZERO) -> MapIssue:
	return _make(issue_code, Severity.WARNING, text, where)


func is_error() -> bool:
	return severity == Severity.ERROR


## One line for a log.
func describe() -> String:
	var label: String = "ERROR" if is_error() else "WARNING"
	if position == Vector3.ZERO:
		return "%s %s: %s" % [label, code, message]
	return "%s %s: %s at %s" % [label, code, message, position.snapped(Vector3.ONE * 0.1)]


static func _make(
	issue_code: StringName, level: Severity, text: String, where: Vector3
) -> MapIssue:
	var issue := MapIssue.new()
	issue.code = issue_code
	issue.severity = level
	issue.message = text
	issue.position = where
	return issue

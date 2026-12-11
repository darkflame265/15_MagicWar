extends RefCounted
## Explicit fixture-owned counters. No global collector or wall-clock input.
## Units are named by operation; never sum unlike units into a score.
var _counts: Dictionary={}

func add(metric: String,amount: int=1) -> void:
	assert(amount>=0)
	_counts[metric]=int(_counts.get(metric,0))+amount

func snapshot() -> Dictionary:
	return _counts.duplicate()

func reset() -> void:
	_counts.clear()

func initialize(metrics: Array) -> void:
	reset()
	for metric in metrics:add(metric,0)

# Existing native cumulative statistics, captured after a synchronized tick.
# Do not import elapsed time, thread scheduling or render FPS fields.
func import_native(stats: Dictionary,metrics: Array) -> bool:
	for metric in metrics:
		if not stats.has(metric) or typeof(stats[metric])!=TYPE_INT or stats[metric]<0:
			return false
	for metric in metrics:
		_counts["native."+metric]=stats[metric]
	return true

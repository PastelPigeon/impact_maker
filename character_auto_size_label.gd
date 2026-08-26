class_name CharacterAutoSizeLabel
extends Label

## 文本渲染的目标尺寸。
## 如果设置为 (0,0)，则禁用自动缩放，保持原始大小。
@export var target_size: Vector2 = Vector2.ZERO:
	set(value):
		target_size = value
		update_scale()

func _ready() -> void:
	update_scale()

## 更新缩放，使文本渲染范围匹配 target_size。
## 可在需要时手动调用（如文本内容改变后）。
func update_scale() -> void:
	# 目标尺寸无效时恢复原始缩放
	if target_size.x <= 0 or target_size.y <= 0:
		scale = Vector2.ONE
		return

	# 获取文本在 scale=1 时的最小渲染尺寸
	var content_min_size := get_minimum_size()
	if content_min_size.x <= 0 or content_min_size.y <= 0:
		return

	# 计算非均匀缩放因子，使文本完全填充目标区域
	scale = Vector2(
		target_size.x / content_min_size.x,
		target_size.y / content_min_size.y
	)

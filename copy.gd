extends Button


func _on_pressed() -> void:
	copy_image_to_clipboard(%ImpactViewport.get_texture().get_image())


func copy_image_to_clipboard(image: Image) -> void:
	# 1. 将图片数据保存为 PNG 格式的字节数组
	var png_data: PackedByteArray = image.save_png_to_buffer()
	
	# 2. 将字节数组转换为 Base64 编码的字符串，以便传递给 JavaScript
	var base64_string = Marshalls.raw_to_base64(png_data)
	
	# 3. 构建 JavaScript 代码字符串
	var js_code = """
        // 将 Base64 字符串转换为 Blob 对象
        var base64String = "%s";
        var byteCharacters = atob(base64String);
        var byteNumbers = new Array(byteCharacters.length);
        for (var i = 0; i < byteCharacters.length; i++) {
            byteNumbers[i] = byteCharacters.charCodeAt(i);
        }
        var byteArray = new Uint8Array(byteNumbers);
        var blob = new Blob([byteArray], {type: 'image/png'});

        // 使用 Clipboard API 写入图片
        navigator.clipboard.write([
            new ClipboardItem({
                'image/png': blob
            })
        ]).then(function() {
            console.log('图片已成功复制到剪贴板');
        }).catch(function(err) {
            console.error('复制图片失败: ', err);
        });
	""" % base64_string

	# 4. 在 Godot 中执行这段 JavaScript 代码
	JavaScriptBridge.eval(js_code)

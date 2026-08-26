extends HTTPRequest

## Meting API base url
const METING_API_BASE_URL := "https://meting.mikus.ink/api"
## TheAudioDB API base url
const THEAUDIODB_API_BASE_URL := "https://www.theaudiodb.com/api/v1/json"
## TheAudioDB API key (free tier: "2")
const THEAUDIODB_API_KEY := "2"
## 单次 HTTP 请求超时（秒）
const HTTP_TIMEOUT := 5.0
## 请求失败时的最大重试次数
const HTTP_RETRY_COUNT := 2
## 重试前等待时间（秒）
const RETRY_DELAY := 0.5
## Web 平台图片代理前缀（用于绕过 CORS 限制）
const IMAGE_PROXY_PREFIX := "https://wsrv.nl/?url="


## 根据网易云歌曲 ID 或分享链接获取歌曲、艺术家、专辑信息。
## 使用协程，调用时必须使用 await get_impact_data(input)。
## 成功返回包含 track、artist、album 的字典，结构如下：
## [codeblock]
## {
##     "track": {
##         "name": String,       # 歌曲名称
##         "thumb": ImageTexture, # 歌曲封面（若获取失败则回退到专辑封面），可能为 null
##         "genre": String,      # 流派（若歌曲无此字段则回退到专辑流派）
##         "style": String       # 风格（若歌曲无此字段则回退到专辑风格）
##     },
##     "artist": {
##         "name": String,       # 艺术家名称
##         "thumb": ImageTexture, # 艺术家头像，可能为 null
##         "country": String     # 国家中文名，可能为 null
##     },
##     "album": {
##         "name": String,       # 专辑名称
##         "year_released": String # 发行年份
##     }
## }
## [/codeblock]
## 任何内部接口失败或数据缺失返回 null。
func get_impact_data(input: String) -> Variant:
	var song_id := _parse_netease_id(input)
	if song_id.is_empty():
		push_warning("[ImpactDataHelper] 无法解析网易云歌曲 ID: " + input)
		return null

	# 1. 调用 Meting API 获取歌曲名和艺术家
	var meting_url := "%s?server=netease&type=song&id=%s" % [METING_API_BASE_URL, song_id]
	var meting_res := await _http_get(meting_url)
	if meting_res.status != 200:
		push_warning("[ImpactDataHelper] Meting API 请求失败，HTTP 状态码: %d" % meting_res.status)
		return null
	var meting_json = JSON.parse_string(meting_res.body.get_string_from_utf8())
	if meting_json == null or not (meting_json is Array) or meting_json.is_empty():
		push_warning("[ImpactDataHelper] Meting API 返回数据无效或为空")
		return null
	var meting_item: Dictionary = meting_json[0]

	var song_name_value: Variant = meting_item.get("title")
	if not (song_name_value is String) or song_name_value.is_empty():
		push_warning("[ImpactDataHelper] Meting API 数据缺少歌曲名")
		return null
	var artist_value: Variant = meting_item.get("author")
	if not (artist_value is String) or artist_value.is_empty():
		push_warning("[ImpactDataHelper] Meting API 数据缺少艺术家")
		return null
	var song_name: String = song_name_value
	var artist_str: String = artist_value

	# 处理艺术家：取第一个（网易云多艺术家格式为 A / B）
	var artist_name := artist_str.split(" / ")[0].strip_edges()
	if artist_name.is_empty():
		push_warning("[ImpactDataHelper] 艺术家名为空")
		return null

	# 2. TheAudioDB 搜索歌曲
	var track_url := "%s/%s/searchtrack.php?s=%s&t=%s" % [
		THEAUDIODB_API_BASE_URL,
		THEAUDIODB_API_KEY,
		artist_name.uri_encode(),
		song_name.uri_encode()
	]
	var track_res := await _http_get(track_url)
	if track_res.status != 200:
		push_warning("[ImpactDataHelper] TheAudioDB searchtrack 请求失败，HTTP 状态码: %d" % track_res.status)
		return null
	var track_json = JSON.parse_string(track_res.body.get_string_from_utf8())
	if track_json == null or not (track_json is Dictionary) or not track_json.has("track") or track_json["track"].is_empty():
		push_warning("[ImpactDataHelper] TheAudioDB searchtrack 未找到歌曲")
		return null
	var track_data: Dictionary = track_json["track"][0]

	var track_name_value: Variant = track_data.get("strTrack")
	if not (track_name_value is String) or track_name_value.is_empty():
		push_warning("[ImpactDataHelper] TheAudioDB 歌曲数据缺少 strTrack")
		return null
	var track_name: String = track_name_value
	var track_thumb_value: Variant = track_data.get("strTrackThumb")
	var track_thumb_url: String = track_thumb_value if track_thumb_value is String else ""
	var track_genre_value: Variant = track_data.get("strGenre")
	var track_genre: String = track_genre_value if track_genre_value is String else ""
	var track_style_value: Variant = track_data.get("strStyle")
	var track_style: String = track_style_value if track_style_value is String else ""
	var album_name_value: Variant = track_data.get("strAlbum")
	var album_name: String = album_name_value if album_name_value is String else ""

	# 3. TheAudioDB 获取艺术家详情
	var artist_url := "%s/%s/search.php?s=%s" % [
		THEAUDIODB_API_BASE_URL,
		THEAUDIODB_API_KEY,
		artist_name.uri_encode()
	]
	var artist_res := await _http_get(artist_url)
	if artist_res.status != 200:
		push_warning("[ImpactDataHelper] TheAudioDB search artist 请求失败，HTTP 状态码: %d" % artist_res.status)
		return null
	var artist_json = JSON.parse_string(artist_res.body.get_string_from_utf8())
	if artist_json == null or not (artist_json is Dictionary) or not artist_json.has("artists") or artist_json["artists"].is_empty():
		push_warning("[ImpactDataHelper] TheAudioDB 未找到艺术家")
		return null
	var artist_data: Dictionary = artist_json["artists"][0]

	var artist_full_name_value: Variant = artist_data.get("strArtist")
	if not (artist_full_name_value is String) or artist_full_name_value.is_empty():
		push_warning("[ImpactDataHelper] TheAudioDB 艺术家数据缺少 strArtist")
		return null
	var artist_full_name: String = artist_full_name_value
	var artist_thumb_value: Variant = artist_data.get("strArtistThumb")
	var artist_thumb_url: String = artist_thumb_value if artist_thumb_value is String else ""
	var country_code_value: Variant = artist_data.get("strCountryCode")
	var country_code: String = country_code_value if country_code_value is String else ""

	# 4. TheAudioDB 获取专辑详情
	var album_url := "%s/%s/searchalbum.php?s=%s&a=%s" % [
		THEAUDIODB_API_BASE_URL,
		THEAUDIODB_API_KEY,
		artist_name.uri_encode(),
		album_name.uri_encode()
	]
	var album_res := await _http_get(album_url)
	if album_res.status != 200:
		push_warning("[ImpactDataHelper] TheAudioDB searchalbum 请求失败，HTTP 状态码: %d" % album_res.status)
		return null
	var album_json = JSON.parse_string(album_res.body.get_string_from_utf8())
	if album_json == null or not (album_json is Dictionary) or not album_json.has("album") or album_json["album"].is_empty():
		push_warning("[ImpactDataHelper] TheAudioDB 未找到专辑")
		return null
	var album_data: Dictionary = album_json["album"][0]

	var album_name_from_db_value: Variant = album_data.get("strAlbum")
	var album_full_name: String = album_name_from_db_value if album_name_from_db_value is String else ""
	var year_value: Variant = album_data.get("intYearReleased")
	var album_year_str: String = ""
	if year_value != null:
		album_year_str = str(year_value)

	# 降级：如果歌曲的流派/风格为空，则从专辑对应字段获取
	if track_genre.is_empty():
		var album_genre_value: Variant = album_data.get("strGenre")
		if album_genre_value is String:
			track_genre = album_genre_value
	if track_style.is_empty():
		var album_style_value: Variant = album_data.get("strStyle")
		if album_style_value is String:
			track_style = album_style_value

	# 5. 加载图片纹理
	var track_texture: ImageTexture = null
	if track_thumb_url != "":
		track_texture = await _load_image_texture(track_thumb_url)
	# 降级：若歌曲缩略图不可用，则使用专辑封面
	if track_texture == null:
		var album_thumb_value: Variant = album_data.get("strAlbumThumb")
		if album_thumb_value is String and album_thumb_value != "":
			track_texture = await _load_image_texture(album_thumb_value)
	var artist_texture: ImageTexture = null
	if artist_thumb_url != "":
		artist_texture = await _load_image_texture(artist_thumb_url)

	# 6. 组装结果
	return {
		"track": {
			"name": track_name,
			"thumb": track_texture,
			"genre": track_genre,
			"style": track_style,
		},
		"artist": {
			"name": artist_full_name,
			"thumb": artist_texture,
			"country": _country_code_to_chinese(country_code),
		},
		"album": {
			"name": album_full_name,
			"year_released": album_year_str,
		},
	}


## 从输入字符串解析网易云歌曲 ID。
## 支持纯数字 ID 或网易云分享链接（包含 song?id= 参数）。
## 返回解析出的 ID 字符串；若无法解析则返回空字符串。
func _parse_netease_id(input: String) -> String:
	var stripped := input.strip_edges()
	if stripped.is_valid_int():
		return stripped
	var regex := RegEx.new()
	regex.compile("song\\?id=(\\d+)")
	var match := regex.search(stripped)
	if match:
		return match.get_string(1)
	return ""


## 发起 HTTP GET 请求，支持超时与重试。
## 参数 url 为请求地址。
## 返回 Dictionary，包含 status（HTTP 状态码，请求失败为 -1）和 body（响应体字节数组）。
## 若多次重试后仍失败，返回 status 为最后一次尝试的响应码，body 可能为空。
func _http_get(url: String) -> Dictionary:
	var status_code := -1
	var body := PackedByteArray()
	for attempt in range(HTTP_RETRY_COUNT + 1):
		var http := HTTPRequest.new()
		http.timeout = HTTP_TIMEOUT
		add_child(http)
		var err := http.request(url)
		if err != OK:
			http.queue_free()
			push_warning("[ImpactDataHelper] HTTP 请求初始化失败: %s" % url)
			return {"status": -1, "body": PackedByteArray()}
		var result: Array = await http.request_completed
		status_code = result[1]
		body = result[3] as PackedByteArray
		http.queue_free()
		if status_code == 200:
			return {"status": status_code, "body": body}
		if attempt < HTTP_RETRY_COUNT:
			await get_tree().create_timer(RETRY_DELAY).timeout
	return {"status": status_code, "body": body}


## 下载图片并创建 ImageTexture。
## 参数 url 为图片地址。
## 成功返回 ImageTexture；若下载失败、数据为空或格式不支持则返回 null。
## 在 Web 平台，自动使用图片代理服务（wsrv.nl）以避免 CORS 错误。
func _load_image_texture(url: String) -> ImageTexture:
	if url.is_empty():
		return null
	var final_url := url
	if OS.get_name() == "Web":
		final_url = IMAGE_PROXY_PREFIX + url.uri_encode()
	var res := await _http_get(final_url)
	if res.status != 200 or res.body.is_empty():
		return null
	var data: PackedByteArray = res.body
	var image := Image.new()

	if data.size() < 3:
		return null

	if data.size() >= 8 and data[0] == 0x89 and data[1] == 0x50 and data[2] == 0x4E and data[3] == 0x47 \
			and data[4] == 0x0D and data[5] == 0x0A and data[6] == 0x1A and data[7] == 0x0A:
		if image.load_png_from_buffer(data) == OK:
			return ImageTexture.create_from_image(image)
		return null

	if data[0] == 0xFF and data[1] == 0xD8 and data[2] == 0xFF:
		if image.load_jpg_from_buffer(data) == OK:
			return ImageTexture.create_from_image(image)
		return null

	if data.size() >= 12 and data[0] == 0x52 and data[1] == 0x49 and data[2] == 0x46 and data[3] == 0x46 \
			and data[8] == 0x57 and data[9] == 0x45 and data[10] == 0x42 and data[11] == 0x50:
		if image.load_webp_from_buffer(data) == OK:
			return ImageTexture.create_from_image(image)
		return null

	return null


## 将 ISO 3166-1 alpha-2 国家代码翻译为中文名。
## 参数 code 为国家代码（不区分大小写）。
## 若代码为空或不在映射表中，返回 null。
func _country_code_to_chinese(code: String) -> Variant:
	if code.is_empty():
		return null
	var mapping := {
		"US": "美国", "GB": "英国", "CN": "中国", "JP": "日本", "KR": "韩国",
		"CA": "加拿大", "AU": "澳大利亚", "DE": "德国", "FR": "法国", "IT": "意大利",
		"ES": "西班牙", "PT": "葡萄牙", "NL": "荷兰", "SE": "瑞典", "NO": "挪威",
		"DK": "丹麦", "FI": "芬兰", "RU": "俄罗斯", "BR": "巴西", "MX": "墨西哥",
		"IN": "印度", "ID": "印度尼西亚", "MY": "马来西亚", "SG": "新加坡", "TH": "泰国",
		"VN": "越南", "PH": "菲律宾", "NZ": "新西兰", "IE": "爱尔兰", "AT": "奥地利",
		"CH": "瑞士", "BE": "比利时", "PL": "波兰", "CZ": "捷克", "GR": "希腊",
		"TR": "土耳其", "IL": "以色列", "ZA": "南非", "AR": "阿根廷", "CL": "智利",
	}
	return mapping.get(code.to_upper(), null)

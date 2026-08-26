extends Control


## 输入
var input: String:
	set(value):
		input = value
		
		%Wait.visible = true
		var data = await ImpactDataHelper.get_impact_data(input)
		if data != null:
			%Genre.text = data["track"]["genre"]
			%TrackThumb.texture = data["track"]["thumb"] if data["track"]["thumb"] != null else PlaceholderTexture2D.new()
			%ArtistThumb.texture = data["artist"]["thumb"] if data["artist"]["thumb"] != null else PlaceholderTexture2D.new()
			%YearReleased.text = data["album"]["year_released"]
			%Country.text = data["artist"]["country"]
			%Track.text = data["track"]["name"]
			%Artist.text = data["artist"]["name"]
			%Style.text = data["track"]["style"]
			%Wait.visible = false
		else:
			%Wait.visible = false
			%Error.visible = true

local love = require("love")

love.filesystem.setIdentity("love-font-image-rasterizer")

local canvas, monoFont, monoText, highDPIFont, smoothFont, imageFont
local expectedMonoPixels

local function assertPixel(data, x, y, red, green, blue, alpha)
	local width = data:getWidth()
	local offset = (y * width + x) * 4 + 1
	local r, g, b, a = data:getString():byte(offset, offset + 3)
	assert(r == red and g == green and b == blue and a == alpha,
		("unexpected pixel at %d,%d: %s,%s,%s,%s"):format(x, y, r, g, b, a))
end

function love.load()
	local atlas = love.image.newImageData(8, 2)
	for y = 0, 1 do
		for x = 0, 7 do atlas:setPixel(x, y, 1, 0, 0, 1) end
		for x = 1, 2 do atlas:setPixel(x, y, 1, 1, 1, 1) end
		for x = 4, 6 do atlas:setPixel(x, y, 0, 1, 0, 1) end
	end

	local rasterizer = love.font.newImageRasterizer(atlas, "A猫", 2, 1.5)
	assert(rasterizer:type() == "Rasterizer" and rasterizer:typeOf("Object"))
	assert(rasterizer:getHeight() == 2 and rasterizer:getGlyphCount() == 2)
	assert(rasterizer:hasGlyphs("A", 0x732b) and not rasterizer:hasGlyphs("Z"))

	local a = love.font.newGlyphData(rasterizer, "A")
	assert(a:type() == "GlyphData" and a:typeOf("Data") and a:typeOf("Object"))
	local width, height = a:getDimensions()
	assert(width == 2 and height == 2 and a:getAdvance() == 4)
	assert(a:getGlyph() == 65 and a:getGlyphString() == "A" and a:getFormat() == "rgba8")
	assert(a:getSize() == 16 and love.data.newByteData(a):getSize() == 16)
	local minX, minY, maxX, maxY = a:getBoundingBox()
	assert(minX == 0 and minY == 2 and maxX == 2 and maxY == -2)

	local cat = rasterizer:getGlyphData(0x732b)
	assert(cat:getWidth() == 3 and cat:getAdvance() == 5 and cat:getGlyphString() == "猫")
	assertPixel(cat, 0, 0, 0, 255, 0, 255)

	-- ImageRasterizer retains the source and reads its current pixels for each GlyphData.
	atlas:setPixel(1, 0, 1, 0, 0, 1)
	atlas = nil
	collectgarbage("collect")
	local changed = rasterizer:getGlyphData("A")
	assertPixel(changed, 0, 0, 0, 0, 0, 0)
	assertPixel(changed, 1, 0, 255, 255, 255, 255)

	local missing = rasterizer:getGlyphData("Z")
	assert(missing:getWidth() == 0 and missing:getHeight() == 2 and missing:getSize() == 0)

	local trueType = love.font.newTrueTypeRasterizer(18, "normal", 1)
	assert(trueType:getHeight() > 0 and trueType:getAscent() > 0 and trueType:getDescent() < 0)
	assert(trueType:hasGlyphs("A猫") and trueType:getGlyphCount() > 100)
	local trueGlyph = trueType:getGlyphData("猫")
	local tw, th = trueGlyph:getDimensions()
	assert(trueGlyph:getFormat() == "la8" and tw > 0 and th > 0)
	assert(trueGlyph:getSize() == tw * th * 2 and love.data.newByteData(trueGlyph):getSize() == trueGlyph:getSize())
	assert(love.font.newRasterizer(16, "none", 1):hasGlyphs("Love"))

	local monoRasterizer = love.font.newTrueTypeRasterizer(24, "mono", 1)
	local monoGlyph = monoRasterizer:getGlyphData("猫"):getString()
	expectedMonoPixels = 0
	for offset = 2, #monoGlyph, 2 do
		local alpha = monoGlyph:byte(offset)
		assert(alpha == 0 or alpha == 255)
		if alpha == 255 then expectedMonoPixels = expectedMonoPixels + 1 end
	end
	assert(expectedMonoPixels > 0)
	local graphics = love.graphics
	graphics.setDefaultFilter("nearest")
	monoFont = graphics.newFont(monoRasterizer)
	monoText = graphics.newText(monoFont, "猫")
	highDPIFont = graphics.newFont(12, "mono", 2)
	smoothFont = graphics.newFont(24, "none", 1)
	graphics.setDefaultFilter("linear")
	local filterAtlas = love.image.newImageData(3, 1)
	filterAtlas:setPixel(0, 0, 1, 0, 1, 1)
	filterAtlas:setPixel(1, 0, 1, 1, 1, 1)
	filterAtlas:setPixel(2, 0, 1, 0, 1, 1)
	imageFont = graphics.newImageFont(filterAtlas, "A")
	canvas = graphics.newCanvas(144, 42)

	local bmAtlas = love.image.newImageData(4, 2)
	for y = 0, 1 do
		for x = 0, 1 do bmAtlas:setPixel(x, y, 1, 0, 0, 1) end
		for x = 2, 3 do bmAtlas:setPixel(x, y, 0, 1, 0, 1) end
	end
	assert(love.filesystem.createDirectory("bmfont"))
	bmAtlas:encode("png", "bmfont/page.png")
	local descriptor = table.concat({
		"info face=\"Fixture\" size=16 unicode=1",
		"common lineHeight=3 base=2 pages=1",
		"page id=0 file=\"page.png\"",
		"chars count=2",
		"char id=65 x=0 y=0 width=2 height=2 xoffset=1 yoffset=1 xadvance=3 page=0",
		"char id=29483 x=2 y=0 width=2 height=2 xoffset=0 yoffset=0 xadvance=3 page=0",
	}, "\n")
	local bmFile = love.filesystem.newFileData(descriptor, "bmfont/font.fnt")
	local bm = love.font.newBMFontRasterizer(bmFile)
	assert(bm:getGlyphCount() == 2 and bm:hasGlyphs("A猫"))
	local bmGlyph = bm:getGlyphData("A")
	assert(bmGlyph:getFormat() == "rgba8" and bmGlyph:getWidth() == 2 and bmGlyph:getAdvance() == 3)
	assert(love.font.newRasterizer(bmFile):getGlyphData("猫"):getSize() == 16)
end

local rendered = false
function love.draw()
	if rendered then return end
	local graphics = love.graphics
	graphics.setCanvas(canvas)
	graphics.clear(0, 0, 0, 0)
	graphics.setColor(1, 1, 1, 1)
	graphics.print("猫", monoFont, 1, 0)
	graphics.draw(monoText, 37, 0)
	graphics.print("猫", highDPIFont, 73, 0, 0, 2, 2)
	graphics.print("猫", smoothFont, 109, 0)
	graphics.print("A", imageFont, 1, 36, 0, 4, 4)
	imageFont:setFilter("linear", "nearest")
	graphics.print("A", imageFont, 9, 36, 0, 4, 4)
	graphics.setCanvas()
	rendered = true
end

function love.update()
	if not rendered then return end
	local data = canvas:newImageData()
	local pixels = data:getString()
	local opaque, partial = {}, {}
	for group = 0, 3 do
		opaque[group], partial[group] = 0, 0
		for y = 0, 34 do
			for x = group * 36, (group + 1) * 36 - 1 do
				local alpha = pixels:byte((y * 144 + x) * 4 + 4)
				if alpha == 255 then opaque[group] = opaque[group] + 1
				elseif alpha ~= 0 then partial[group] = partial[group] + 1 end
			end
		end
	end
	for group = 0, 2 do
		assert(partial[group] == 0 and opaque[group] == expectedMonoPixels,
			("mono draw %d: expected %d opaque pixels, got %d opaque and %d partial")
				:format(group, expectedMonoPixels, opaque[group], partial[group]))
	end
	assert(partial[3] > 0, "smooth font must retain partial alpha")
	assert(highDPIFont:getDPIScale() == 2)
	local _, _, _, linear = data:getPixel(1, 37)
	assert(linear > 0 and linear < 1, "default linear filter must blend near the atlas edge")
	assertPixel(data, 9, 37, 255, 255, 255, 255)
	assert(love.filesystem.write("status.txt", "font=pass image=2 truetype=pass bmfont=pass retention=pass data=pass mono=pass filters=pass"))
	assert(love.event.quit())
end

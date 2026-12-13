#!/usr/bin/env node

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import {doraSourceRoot} from "./TestPaths.mjs";

const loveRoot = path.join(doraSourceRoot, "3rdParty/Love");

const expected = new Set([
	"DORA_SOURCE.md",
	"changes.txt",
	"license.txt",
	"readme.md",
	"xmake.lua",
	...[
		"Color.h", "Data.cpp", "Data.h", "Exception.cpp", "Exception.h", "Matrix.cpp", "Matrix.h", "Module.cpp", "Module.h",
		"Object.cpp", "Object.h", "Reference.cpp", "Reference.h", "Stream.cpp", "Stream.h",
		"StringMap.cpp", "StringMap.h", "config.h", "deprecation.cpp", "deprecation.h",
		"floattypes.cpp", "floattypes.h", "int.h", "math.h", "Optional.h", "runtime.cpp", "runtime.h", "types.cpp",
		"types.h", "Variant.cpp", "Variant.h", "Vector.h", "b64.cpp", "b64.h",
	].map(file => `src/common/${file}`),
	...[
		"lz4.c", "lz4.h", "lz4hc.c", "lz4hc.h", "lz4opt.h",
	].map(file => `src/libraries/lz4/${file}`),
	...[
		"noise1234.cpp", "noise1234.h", "simplexnoise1234.cpp", "simplexnoise1234.h",
	].map(file => `src/libraries/noise1234/${file}`),
	"src/modules/audio/Filter.cpp",
	"src/modules/audio/Filter.h",
	"src/modules/audio/Source.cpp",
	"src/modules/audio/Source.h",
	"src/modules/audio/wrap_Source.h",
	"src/modules/data/HashFunction.cpp",
	"src/modules/data/HashFunction.h",
	"src/modules/data/ByteData.cpp",
	"src/modules/data/ByteData.h",
	"src/modules/data/CompressedData.cpp",
	"src/modules/data/CompressedData.h",
	"src/modules/data/Compressor.cpp",
	"src/modules/data/Compressor.h",
	"src/modules/data/DataModule.cpp",
	"src/modules/data/DataModule.h",
	"src/modules/data/DataView.cpp",
	"src/modules/data/DataView.h",
	"src/modules/data/wrap_ByteData.h",
	"src/modules/data/wrap_CompressedData.h",
	"src/modules/data/wrap_Data.h",
	"src/modules/data/wrap_Data.lua",
	"src/modules/data/wrap_DataModule.h",
	"src/modules/data/wrap_DataView.h",
	"src/common/config.h",
	"src/common/pixelformat.cpp",
	"src/common/pixelformat.h",
	"src/libraries/utf8/utf8.h",
	"src/libraries/utf8/utf8/checked.h",
	"src/libraries/utf8/utf8/core.h",
	"src/libraries/utf8/utf8/unchecked.h",
	"src/modules/filesystem/File.cpp",
	"src/modules/filesystem/File.h",
	"src/modules/filesystem/FileData.cpp",
	"src/modules/filesystem/FileData.h",
	"src/modules/filesystem/Filesystem.cpp",
	"src/modules/filesystem/Filesystem.h",
	"src/modules/filesystem/wrap_File.h",
	"src/modules/filesystem/wrap_FileData.h",
	"src/modules/filesystem/wrap_Filesystem.h",
	"src/modules/font/GlyphData.cpp",
	"src/modules/font/GlyphData.h",
	"src/modules/font/Font.h",
	"src/modules/font/Rasterizer.cpp",
	"src/modules/font/Rasterizer.h",
	"src/modules/font/TrueTypeRasterizer.cpp",
	"src/modules/font/TrueTypeRasterizer.h",
	"src/modules/font/wrap_Font.h",
	"src/modules/font/wrap_GlyphData.h",
	"src/modules/font/wrap_Rasterizer.h",
	"src/modules/graphics/Drawable.cpp",
	"src/modules/graphics/Drawable.h",
	"src/modules/graphics/Font.cpp",
	"src/modules/graphics/Font.h",
	"src/modules/graphics/Shader.cpp",
	"src/modules/graphics/Shader.h",
	"src/modules/graphics/Text.cpp",
	"src/modules/graphics/Text.h",
	"src/modules/graphics/vertex.cpp",
	"src/modules/graphics/vertex.h",
	"src/modules/graphics/Mesh.cpp",
	"src/modules/graphics/Mesh.h",
	"src/modules/graphics/SpriteBatch.cpp",
	"src/modules/graphics/SpriteBatch.h",
	"src/modules/graphics/ParticleSystem.cpp",
	"src/modules/graphics/ParticleSystem.h",
	"src/modules/graphics/Canvas.cpp",
	"src/modules/graphics/Canvas.h",
	"src/modules/graphics/Image.cpp",
	"src/modules/graphics/Image.h",
	"src/modules/graphics/Quad.cpp",
	"src/modules/graphics/Quad.h",
	"src/modules/graphics/Resource.h",
	"src/modules/graphics/Texture.cpp",
	"src/modules/graphics/Texture.h",
	"src/modules/graphics/Video.cpp",
	"src/modules/graphics/Video.h",
	"src/modules/graphics/depthstencil.cpp",
	"src/modules/graphics/depthstencil.h",
	"src/modules/graphics/wrap_Image.h",
	"src/modules/graphics/wrap_Font.h",
	"src/modules/graphics/wrap_Shader.h",
	"src/modules/graphics/wrap_Text.h",
	"src/modules/graphics/wrap_Mesh.h",
	"src/modules/graphics/wrap_SpriteBatch.h",
	"src/modules/graphics/wrap_ParticleSystem.h",
	"src/modules/graphics/wrap_Canvas.cpp",
	"src/modules/graphics/wrap_Canvas.h",
	"src/modules/graphics/wrap_GraphicsCanvasConstructor.cpp",
	"src/modules/graphics/wrap_GraphicsCanvasConstructor.h",
	"src/modules/graphics/wrap_GraphicsTransform.h",
	"src/modules/graphics/wrap_GraphicsDraw.cpp",
	"src/modules/graphics/wrap_GraphicsDraw.h",
	"src/modules/graphics/wrap_GraphicsDisplayState.cpp",
	"src/modules/graphics/wrap_GraphicsDisplayState.h",
	"src/modules/graphics/wrap_GraphicsCapabilities.cpp",
	"src/modules/graphics/wrap_GraphicsCapabilities.h",
	"src/modules/graphics/wrap_GraphicsInfo.cpp",
	"src/modules/graphics/wrap_GraphicsInfo.h",
	"src/modules/graphics/wrap_GraphicsFontState.cpp",
	"src/modules/graphics/wrap_GraphicsFontState.h",
	"src/modules/graphics/wrap_GraphicsFontConstructor.cpp",
	"src/modules/graphics/wrap_GraphicsFontConstructor.h",
	"src/modules/graphics/wrap_GraphicsImageConstructor.cpp",
	"src/modules/graphics/wrap_GraphicsImageConstructor.h",
	"src/modules/graphics/wrap_GraphicsScreenshot.cpp",
	"src/modules/graphics/wrap_GraphicsScreenshot.h",
	"src/modules/graphics/wrap_GraphicsPrimitives.cpp",
	"src/modules/graphics/wrap_GraphicsPrimitives.h",
	"src/modules/graphics/wrap_GraphicsPrint.cpp",
	"src/modules/graphics/wrap_GraphicsPrint.h",
	"src/modules/graphics/wrap_GraphicsQuad.cpp",
	"src/modules/graphics/wrap_GraphicsQuad.h",
	"src/modules/graphics/wrap_GraphicsShaderConstructor.cpp",
	"src/modules/graphics/wrap_GraphicsShaderConstructor.h",
	"src/modules/graphics/wrap_GraphicsState.cpp",
	"src/modules/graphics/wrap_GraphicsState.h",
	"src/modules/graphics/wrap_GraphicsShaderState.cpp",
	"src/modules/graphics/wrap_GraphicsShaderState.h",
	"src/modules/graphics/wrap_Quad.h",
	"src/modules/graphics/wrap_Texture.h",
	"src/modules/graphics/wrap_Video.h",
	"src/modules/graphics/wrap_Video.lua",
	"src/modules/image/CompressedSlice.cpp",
	"src/modules/image/CompressedSlice.h",
	"src/modules/image/CompressedImageData.cpp",
	"src/modules/image/CompressedImageData.h",
	"src/modules/image/FormatHandler.cpp",
	"src/modules/image/FormatHandler.h",
	"src/modules/image/Image.cpp",
	"src/modules/image/Image.h",
	"src/modules/image/ImageData.cpp",
	"src/modules/image/ImageData.h",
	"src/modules/image/ImageDataBase.cpp",
	"src/modules/image/ImageDataBase.h",
	"src/modules/image/wrap_ImageData.h",
	"src/modules/image/wrap_ImageData.lua",
	"src/modules/image/wrap_CompressedImageData.h",
	"src/modules/image/wrap_Image.h",
	"src/modules/keyboard/Keyboard.cpp",
	"src/modules/keyboard/Keyboard.h",
	"src/modules/keyboard/wrap_Keyboard.h",
	"src/modules/mouse/Cursor.cpp",
	"src/modules/mouse/Cursor.h",
	"src/modules/mouse/Mouse.h",
	"src/modules/mouse/wrap_Cursor.h",
	"src/modules/mouse/wrap_Mouse.h",
	"src/modules/touch/Touch.h",
	"src/modules/touch/wrap_Touch.h",
	"src/modules/joystick/Joystick.cpp",
	"src/modules/joystick/Joystick.h",
	"src/modules/joystick/JoystickModule.h",
	"src/modules/joystick/wrap_Joystick.h",
	"src/modules/joystick/wrap_JoystickModule.h",
	"src/modules/physics/Body.cpp",
	"src/modules/physics/Body.h",
	"src/modules/physics/Shape.cpp",
	"src/modules/physics/Shape.h",
	"src/modules/physics/Joint.cpp",
	"src/modules/physics/Joint.h",
	"src/modules/math/BezierCurve.cpp",
	"src/modules/math/BezierCurve.h",
	"src/modules/math/wrap_BezierCurve.h",
	"src/modules/math/MathModule.cpp",
	"src/modules/math/MathModule.h",
	"src/modules/math/wrap_Math.h",
	"src/modules/sound/Decoder.cpp",
	"src/modules/sound/Decoder.h",
	"src/modules/sound/Sound.cpp",
	"src/modules/sound/Sound.h",
	"src/modules/sound/SoundData.cpp",
	"src/modules/sound/SoundData.h",
	"src/modules/sound/wrap_Decoder.h",
	"src/modules/sound/wrap_Sound.h",
	"src/modules/sound/wrap_SoundData.h",
	"src/modules/sound/wrap_SoundData.lua",
	"src/modules/math/wrap_Math.lua",
	"src/modules/math/RandomGenerator.cpp",
	"src/modules/math/RandomGenerator.h",
	"src/modules/math/wrap_RandomGenerator.h",
	"src/modules/math/wrap_RandomGenerator.lua",
	"src/modules/math/Transform.cpp",
	"src/modules/math/Transform.h",
	"src/modules/math/wrap_Transform.h",
	"src/modules/event/Event.cpp",
	"src/modules/event/Event.h",
	"src/modules/event/wrap_Event.h",
	"src/modules/event/wrap_Event.lua",
	"src/modules/system/System.cpp",
	"src/modules/system/System.h",
	"src/modules/system/wrap_System.h",
	"src/modules/timer/Timer.h",
	"src/modules/timer/wrap_Timer.h",
	"src/modules/window/Window.cpp",
	"src/modules/window/Window.h",
	"src/modules/window/wrap_Window.h",
	"src/modules/thread/Thread.h",
	"src/modules/thread/Channel.cpp",
	"src/modules/thread/Channel.h",
	"src/modules/thread/LuaThread.cpp",
	"src/modules/thread/LuaThread.h",
	"src/modules/thread/ThreadModule.h",
	"src/modules/thread/threads.cpp",
	"src/modules/thread/threads.h",
	"src/modules/thread/wrap_Channel.h",
	"src/modules/thread/wrap_LuaThread.h",
	"src/modules/thread/wrap_ThreadModule.h",
	"src/modules/video/VideoStream.cpp",
	"src/modules/video/VideoStream.h",
	"src/modules/video/wrap_VideoStream.h",
	"src/modules/video/theora/OggDemuxer.cpp",
	"src/modules/video/theora/OggDemuxer.h",
	"src/modules/video/theora/TheoraVideoStream.cpp",
	"src/modules/video/theora/TheoraVideoStream.h",
]);

for (const wrapper of [
	"audio/wrap_Audio.cpp", "audio/wrap_RecordingDevice.cpp", "audio/wrap_Source.cpp",
	"data/wrap_ByteData.cpp", "data/wrap_CompressedData.cpp", "data/wrap_Data.cpp",
	"data/wrap_DataModule.cpp", "data/wrap_DataView.cpp", "event/wrap_Event.cpp",
	"filesystem/wrap_File.cpp", "filesystem/wrap_FileData.cpp", "filesystem/wrap_Filesystem.cpp",
	"font/wrap_Font.cpp", "font/wrap_GlyphData.cpp", "font/wrap_Rasterizer.cpp",
	"image/wrap_CompressedImageData.cpp", "image/wrap_Image.cpp", "image/wrap_ImageData.cpp",
	"joystick/wrap_Joystick.cpp", "joystick/wrap_JoystickModule.cpp",
	"keyboard/wrap_Keyboard.cpp", "math/wrap_BezierCurve.cpp", "math/wrap_Math.cpp",
	"math/wrap_RandomGenerator.cpp", "math/wrap_Transform.cpp", "mouse/wrap_Cursor.cpp",
	"mouse/wrap_Mouse.cpp", "sound/wrap_Decoder.cpp", "sound/wrap_Sound.cpp",
	"sound/wrap_SoundData.cpp", "system/wrap_System.cpp", "thread/wrap_Channel.cpp",
	"thread/wrap_LuaThread.cpp", "thread/wrap_ThreadModule.cpp", "timer/wrap_Timer.cpp",
	"touch/wrap_Touch.cpp", "video/wrap_Video.cpp", "video/wrap_VideoStream.cpp",
	"window/wrap_Window.cpp",
]) expected.add(`src/modules/${wrapper}`);

for (const type of [
	"Canvas", "Font", "Graphics", "Image", "Mesh", "ParticleSystem", "Quad", "Shader",
	"SpriteBatch", "Text", "Texture", "Video",
]) expected.add(`src/modules/graphics/wrap_${type}.cpp`);

// LOVE uses its vendored Box2D implementation. Pin the complete directory
// inventories, including file names and contents, to the reviewed checkout.
// Normalize text line endings to keep the digest stable on Windows.
const physicsInventories = [
	["src/libraries/Box2D", 94, "030b443623c0950a434eafdbea77b6f0a9f30a8d3cfa87181b094f68a7047a38"],
	["src/modules/physics/box2d", 88, "498a662359e88e871f2a85c8b56d1cefe3bf6ad773a26930787f6fe43cd6743a"],
];
for (const [directory, count, expectedHash] of physicsInventories) {
	const entries = collect(path.join(loveRoot, directory), directory).sort();
	const hash = crypto.createHash("sha256");
	for (const file of entries) {
		const text = fs.readFileSync(path.join(loveRoot, file), "utf8").replaceAll("\r\n", "\n");
		const digest = crypto.createHash("sha256").update(text).digest("hex");
		hash.update(`${file}\0${digest}\n`);
		expected.add(file);
	}
	if (entries.length !== count || hash.digest("hex") !== expectedHash)
		throw new Error(`Unexpected LOVE 11.5 physics inventory in ${directory}`);
}

function collect(directory, prefix = "") {
	const result = [];
	for (const entry of fs.readdirSync(directory, {withFileTypes: true})) {
		if (entry.name === "Artifacts" || entry.name === "build" || entry.name === ".xmake"
			|| (entry.isFile() && entry.name === ".DS_Store"))
			continue;
		const relative = prefix ? `${prefix}/${entry.name}` : entry.name;
		const absolute = path.join(directory, entry.name);
		if (entry.isDirectory()) result.push(...collect(absolute, relative));
		else result.push(relative);
	}
	return result;
}

const actual = new Set(collect(loveRoot));
const missing = [...expected].filter(file => !actual.has(file)).sort();
const extra = [...actual].filter(file => !expected.has(file)).sort();
if (process.argv.includes("--prune")) {
	const license = path.join(loveRoot, "license.txt");
	if (!fs.existsSync(license) || !fs.readFileSync(license, "utf8").includes("LOVE Development Team"))
		throw new Error(`refusing to prune unexpected directory: ${loveRoot}`);
	if (missing.length)
		throw new Error(`refusing to prune an incomplete LOVE import:\n${missing.join("\n")}`);
	for (const file of extra) fs.rmSync(path.join(loveRoot, file));
	for (const directory of fs.readdirSync(loveRoot, {recursive: true, withFileTypes: true})
		.filter(entry => entry.isDirectory())
		.map(entry => path.join(entry.parentPath ?? entry.path, entry.name))
		.sort((a, b) => b.length - a.length)) {
		if (fs.existsSync(directory) && fs.readdirSync(directory).length === 0)
			fs.rmdirSync(directory);
	}
	console.log(`LOVE_UPSTREAM_SOURCE_PRUNE_PASS removed=${extra.length}`);
	process.exit(0);
}
if (missing.length || extra.length) {
	if (missing.length) console.error(`missing curated LOVE files:\n${missing.join("\n")}`);
	if (extra.length) console.error(`unexpected uncurated LOVE files:\n${extra.join("\n")}`);
	process.exit(1);
}

const upstreamHashes = new Map([
	["src/common/Variant.h", "5e59a166419d207f56c3378e69d670306d49100bfea6abfe9720468eda5e6e6d"],
	["src/modules/thread/wrap_Channel.h", "5482e9283dfd2689504ea45aa80fb58e324dec2fde11d51b8aa659ec2ca3ab57"],
	["src/modules/thread/wrap_LuaThread.h", "ee51a2df02b400de60413655280dd3f37b0617f9fee86b1f3791d827a124763f"],
	["src/modules/thread/wrap_ThreadModule.h", "aaaa65631378237c83ac245060e89ed469b04369f117399cb220251f3a0e359d"],
	["src/modules/graphics/vertex.h", "0853529abec28dd28ef087ccbf7b4ceb880717b1a47fb5149b30d52fc1a44537"],
	["src/modules/graphics/vertex.cpp", "dbd82802e74ba7877df55e7540482a4125507b8903a9ddaaf4febc596353c9a0"],
	["src/common/Color.h", "0701dc90b1181c13a543f933ca6ce4b98b8d27b2d6cdfdb346519a1a8b9fc630"],
	["src/common/Optional.h", "6e3c0468be7f3cf2c7c16b31d1f628966dcad58f41846b584aa8834791d3d7f8"],
	["src/common/math.h", "3d0550e06d208593bde3d45bed5744bc2417e9f0c823c58e56ff48daa62a83ba"],
	["src/modules/math/RandomGenerator.cpp", "c72f3c549baac7cc43ccd780da99cd69672746cce237b6c6786471b480bb841f"],
	["src/modules/math/RandomGenerator.h", "e9678a9747a6f90ecf1e6c60aff5e80f4fef37a43eebc09cec202c011821b299"],
	["src/modules/math/wrap_RandomGenerator.cpp", "f3e0ac247a9695e2d9f44579edd24f1ac8ffcd26c7399ddfa5536323b607cf05"],
	["src/modules/math/wrap_RandomGenerator.h", "b7cd9039eed0c99e3781aab6319394c7f966ccd04c07f4c0fde60c196755af8b"],
	["src/modules/math/wrap_RandomGenerator.lua", "328fde53192daec11869e6d3e3ba598ac7e9b98f180211e7e898ea7a6e355a23"],
	["src/common/Matrix.cpp", "454425f794f93942b50b9e1662816c8353bb9ff695e29ca1c9ea73c2e10f96bc"],
	["src/common/Matrix.h", "75551f20645e8d54a59f9e9fe49d6849743f910d8e4467e5559e868a53a0dab4"],
	["src/common/Vector.h", "d20e7c264aa5a6bcfc6c262398c16959a6c23894aeaae1c6364b2ecf1f333f7a"],
	["src/modules/math/Transform.cpp", "c693241ec93c366d2a4817993bd9633294bf91db7ffe7294e1ae5fe7731aedb2"],
	["src/modules/math/Transform.h", "b92f06e597aa4c75ae4afa935435f37337aae423c73a2ac191ce41e611f80d45"],
	["src/modules/math/wrap_Transform.h", "07cc7e28536271c65f8c03af4d27de9969462ca1edb351b0bbf116e63968c04c"],
	["src/modules/math/BezierCurve.cpp", "c0c46ddb45824f5ca893feea026af82fbf10f54a6737dcd336d8f5baa7aa37de"],
	["src/modules/math/BezierCurve.h", "a66a7780b785e3838213149d6bf1d20926b463ca0596cb0751b5f21f81e17227"],
	["src/modules/math/wrap_BezierCurve.cpp", "4f9f19bae4c384d2956ff9871b40a79f83b39b31d8c8cff0cc3ef42490b4e18a"],
	["src/modules/math/wrap_BezierCurve.h", "129cdd8aaa60322aea2628b37b351c566bc438c540e205abf5ae60289b8df2e8"],
	["src/modules/math/MathModule.cpp", "78769b34dc7a7a5dd2f5ae263b25ff86a268147a5e185ca858a51ba7df182525"],
	["src/modules/math/wrap_Math.h", "ad554e35fc6acad6ec6e3523a3e766eb2f2372e4e7fcee629816a6391d67529a"],
	["src/modules/math/wrap_Math.lua", "7687e99314c01d922cfeffa400f27969ed823da1a7d3b4955de144eb44cfd51f"],
	["src/common/Data.cpp", "29fd43defc1c396b1566b6b6e8c4208054a8bbaa23639f9e81f6415c6e20dc3a"],
	["src/common/Data.h", "cb47023c0e4e4cd161daadadf4e01f2c217d14ee0d378061c74ae6ec12a07470"],
	["src/common/StringMap.cpp", "92faa472426eb5cdda1ac414cffa3a6b3949bc94f0c6a9375182160f92213951"],
	["src/common/StringMap.h", "1cbef23d2c3418f5221cd95573b5b8d9a15e770b0f335eb2aa2ca054c36ab535"],
	["src/common/b64.cpp", "2f594aa2a75b774d977fcf106724740e9f736ddd569de5a4ba3cd50caace5914"],
	["src/common/b64.h", "4ca9cab3e2fdee9cf2bf5108ecbc4e7a0602633f432f467196f7fb39f9dd13cd"],
	["src/modules/data/ByteData.cpp", "b4751bbc8e82f450b8165a31886f98aaab49199530f424794dd77d7d1e77f928"],
	["src/modules/data/ByteData.h", "7eef9a5767356c73569fe7796aad1f02f80fe4d71e28d0d055a25cb8d1398f37"],
	["src/modules/data/CompressedData.cpp", "625c89de747c700d3cef4c250843ab9ab2e9c36e043e4e83ed921dbe8c78bb3e"],
	["src/modules/data/CompressedData.h", "48407369c60437d7d5fab3e24c8cb1a561e66512b6af211932543cedff2ffcb6"],
	["src/modules/data/Compressor.h", "51b6e7b7c58c1ba3a1be2002fa371a523c8c5404d860a3e0119dd53b15e82e76"],
	["src/modules/data/DataModule.cpp", "1377b68247870107fd77779c25f9344a94dc36f06478f42e07d6fd1c360c146a"],
	["src/modules/data/DataModule.h", "fac81d8bf3122a68c27724391d56b216288b4c55af715893704f011fb3eb50b3"],
	["src/modules/data/DataView.cpp", "ca442acc6eb67ca5523cb0e149e6ab55380e4e0a888176f4a962653a78dab79a"],
	["src/modules/data/DataView.h", "3ad9068142ee93dafe1faf1eba1fcfeee74e983bda3d06a9400671ba58c7ce6f"],
	["src/modules/data/HashFunction.cpp", "690ffd9eac48c2b934c18e05ea444bc4ca4873da49c524a9787e16041ac8cffb"],
	["src/modules/data/HashFunction.h", "2b502a2ebf32b1be17a8fee26dede915538dcd3af56daddecd0bb394ebb80cca"],
	["src/modules/data/wrap_ByteData.cpp", "3d0cc5ec8d05c260bef0b17c7404d0eaa70ade9c09df54c64773299e718505ac"],
	["src/modules/data/wrap_ByteData.h", "4d79ddedb2a7386a3cefb84ac8b0ea4291e43feb4c860cbb529fa4d6ea917a9e"],
	["src/modules/data/wrap_CompressedData.cpp", "bc116b9ce20b196ccdea18e8e3c1a88f19e36b6353d72c8abc9ae36ba9ec2525"],
	["src/modules/data/wrap_CompressedData.h", "3a907b7a276d44c0fb0ba524dc6be053863d1dbd250fce2b2f0f2eccd30c7cc6"],
	["src/modules/data/wrap_Data.cpp", "b8c5a93b6fcb172e5a663798f4c2d0987723e172f979db25527233e8b76dc31f"],
	["src/modules/data/wrap_Data.h", "63671f4584d5acfca9c24d26ad337accde975ae1a6dd4ec832b99b7bfdc3fe32"],
	["src/modules/data/wrap_Data.lua", "f50dc17885baf4da0aa3cec7d59138b6ca8801f47f8b4b7a5d4f71a37a6d9091"],
	["src/modules/data/wrap_DataModule.h", "dd3362c1c8f0a27533a57a822d694973923ff9e32a55538d7121a096e9c2fc89"],
	["src/modules/data/wrap_DataView.cpp", "2c9749a529019a597e1bf12e0922ec06c6a12e8ec418612988a7e5df2daba30c"],
	["src/modules/data/wrap_DataView.h", "28a7fa2c61879685c08dabaccfc17648ee446fc72981f05f4ca2f3047c016917"],
	["src/modules/filesystem/File.cpp", "881651b85a75a33e84124640c08272af99ba597374aed0eaf17aff6dc06111e4"],
	["src/modules/filesystem/File.h", "46a4988fa75aebdf7b9b5f77efbac233c82401430ea8f3f384ebf6242ce93f76"],
	["src/modules/filesystem/FileData.cpp", "9e85d679f8eee9135c84734ae14140bd7e29b40f1f8ff74516e1635ffdb3ac55"],
	["src/modules/filesystem/FileData.h", "99a95f4be2f664d5b93496a53b829e666f5129784f24c03c47a34342f1813c01"],
	["src/modules/filesystem/wrap_File.cpp", "956ff5d44b1f06fef4e74266bf5a2e9b6294fcb99c3ae2be5b5dcf7dc289d247"],
	["src/modules/filesystem/wrap_File.h", "04ba46e8061396ef782200e06f68edf8217f04e52f9ce7e03a50c08bf02f0bb5"],
	["src/modules/filesystem/wrap_FileData.cpp", "6dffcc335a3750ec99079096560dd5d46aee97956605a31a044cd2deb197804f"],
	["src/modules/filesystem/wrap_FileData.h", "f8287ad106a56fc52b28adc186fee89e2746a877d3a08e0f33410897b182cc49"],
	["src/modules/filesystem/Filesystem.h", "d371f14b64a976cc9deeb326d4871860d9be78e99c9644cd92d0ffda74db4ae8"],
	["src/modules/filesystem/wrap_Filesystem.h", "a212422bd9b765eb2dce8675681513d0f811a0620e110d48b507305385a85791"],
	["src/common/pixelformat.cpp", "b81189333675ccbda6992e8751f54cc06f7e6cae027b7c2410b3b7c79487c28e"],
	["src/common/pixelformat.h", "4330214e03ec33fcecd3be466f9dcb60451bcefacc5168e811458125ae10a394"],
	["src/libraries/utf8/utf8.h", "90643c1044a58020af389dc8eb73099fc8327a12d0731a1101acb277e03e6a3b"],
	["src/libraries/utf8/utf8/checked.h", "d2d48cc3e9609e554751e6c773e47fc8efe8a8a74f0cf4f96faf9e296969bc0b"],
	["src/libraries/utf8/utf8/core.h", "4671d437f89962283136274bb35c3138cc1173731fb5736baa85ab7c2f57bec2"],
	["src/libraries/utf8/utf8/unchecked.h", "474c36a20c3af48cc6b6e851ccfcf2f29684c0642c83231208c485a9b784a29d"],
	["src/modules/font/GlyphData.cpp", "98ba31aaf2833b92aa54b628946c1f44eb7d395ef786d86d8284e68ee09f9864"],
	["src/modules/font/GlyphData.h", "8639516f362dcd46ace3bc3664f15a5e029ad4c393e5db90c0029d590c75b783"],
	["src/modules/font/wrap_GlyphData.cpp", "52f51cae2e8edc1747aa7a098442fb0b9125bc9a6dec6bb81fea32911abbf0a1"],
	["src/modules/font/wrap_GlyphData.h", "c7857cf2fdac5b3cd3753c8ebb4b7fcba9d47bbf1dd62f6e91fdc75468a694f4"],
	["src/modules/font/Rasterizer.cpp", "eed91bc176ca821440ba104a6f8825037237bf05b460758a863a593dce6a6736"],
	["src/modules/font/Rasterizer.h", "4d4fa6316f217905824a3c00052635449e9ff5fccbcf1b98cee6dfc3ea549678"],
	["src/modules/font/wrap_Rasterizer.cpp", "882eda43bed818ae1acde9dd8d642c98fe7b661e2581e81a40ccd8e9447373f4"],
	["src/modules/font/wrap_Rasterizer.h", "3bc298267f86233c41644567ab2243707ad7a88f526c40e4ad3d0291be61b0a4"],
	["src/modules/font/TrueTypeRasterizer.cpp", "18266a09ab4bd9313d9fd4c9fa8578c4c55eb980f063f4ec61e2e98bad779cee"],
	["src/modules/font/TrueTypeRasterizer.h", "a49000bb0efa22c4870a2537768f25911b841393250096b2ce8c00b16862b778"],
	["src/modules/font/wrap_Font.h", "30a77a0d9bb5118f397613c6b159c61c301f0509d2b09149c2774fc7835588c5"],
	["src/modules/graphics/Drawable.cpp", "14d6f40f960daabbbac86e5b5ff45448135d84a7e71de19abc5a9be9c94a5734"],
	["src/modules/graphics/Drawable.h", "615a1776c0b6b182d25283616502f7b536ac0128a73d1650ace3aaf108aed616"],
	["src/modules/graphics/Canvas.h", "2a928e61d319175fe19e0d93d9fdd220dc680b4bf72415938c5219816b9c1c26"],
	["src/modules/graphics/Resource.h", "9aa83aa2b48446c2e3f83570ebb2b87e50093b5770a86cf476c9136b17f3b0bd"],
	["src/modules/graphics/depthstencil.cpp", "97f87e6fa77734ac3fd921f66e3e9f8c37f411cc0adb349e394e280d6f9b538f"],
	["src/modules/graphics/depthstencil.h", "d709be3239453e13354e1828430baed00786737385c1d62134d95e2781c57108"],
	["src/modules/graphics/wrap_Image.h", "1d88d689c27e27c37c4ba65395a76ec52eeddd6074068566e75973129e83df65"],
	["src/modules/graphics/Quad.cpp", "cfb24af4c8b62efac5a3584afa2bcb670baeb69fd453e51410ef85776d3e63f3"],
	["src/modules/graphics/Quad.h", "a0e4995f2816079e18ddf24d71738afa47d65f5047fac61fa0c636a7e60f9f2f"],
	["src/modules/graphics/wrap_Quad.cpp", "d4120f90b783696924e867836fb979936f69b73d65cc07b5cf2e67212233d510"],
	["src/modules/graphics/wrap_Quad.h", "44e1e463ae58c0e5e855b0bd1b99596151e4f9ed9f224acece5684de2cd53e47"],
	["src/modules/graphics/wrap_Texture.h", "c04d212a5eb6367ac6e8a61449783dd9f163f3cf5e57c30d01008dfae4534710"],
	["src/modules/image/ImageDataBase.h", "c20f35f05b23ce82d3d7b01c5074e9d4877f12175ef29b5fb91d17517cbd756d"],
	["src/modules/image/ImageDataBase.cpp", "5087fb430bdb8be0dbe442c582524f4628ea4a66f600b2d97daec7de26a36430"],
	["src/modules/image/CompressedSlice.h", "4f0246ba4161f76b04e13a1c4ff1782d14e4f3d1f8b026c4c81b97eaa90315e7"],
	["src/modules/image/CompressedSlice.cpp", "e30c3cf3b5e64b3c222d9c095a1ba89a436c28aeb931509b1e8a79090c3e4f23"],
	["src/modules/image/FormatHandler.h", "f87647525731327ee92d61a6730afc58c5011f96f7ecf89fbc4cf182f847dd5d"],
	["src/modules/image/FormatHandler.cpp", "7296052ecdf4a9ef6957b8fcd83d563ffa2f6916fb679fe1767abbebd34efcb5"],
	["src/modules/image/wrap_ImageData.h", "9de7de16ee35513b0956da2dec4536e5978e4d09da3c335fad4f2b81ac61d79c"],
	["src/modules/image/wrap_ImageData.lua", "fc84f9dc48383e5fb53cf56a7d178ea0a6dd862d30bb7372db36912d69d17f0c"],
	["src/modules/image/wrap_CompressedImageData.cpp", "92efddf356d817892577032bc0109b534b8fef8ef5cb90c7f69e72e5fb8c74de"],
	["src/modules/image/wrap_CompressedImageData.h", "178dda7fa7b3539554abc4cdf8dc530044d6eea281290842cf3acad98c5c8fb2"],
	["src/modules/image/wrap_Image.h", "4d49c5a979e403cc43efddaf7c47141806e476c5050f42d82d12e22b552c281e"],
	["src/modules/sound/Decoder.cpp", "57ecdec47a2ab4b7fb5653b3ec2d5df0444a311f1fbd50508824f02cbd42209a"],
	["src/modules/sound/Decoder.h", "a0c3fd7d440d2b9bc1646753586620f5d83cfd5603cb49cc99e76635593de2fd"],
	["src/modules/sound/Sound.cpp", "36d17e697d4563712a3d841abab9930bcde07b3990cbfcf19a1509772582116d"],
	["src/modules/sound/Sound.h", "55064789c6ac8ade1937cbc53f5997db415c2c147af0ce066e9f28754772a6af"],
	["src/modules/sound/SoundData.h", "9525e9a306e7e5daa49c43479b4b6678ac52b2302b60062941eae216558c0df3"],
	["src/modules/sound/wrap_Decoder.h", "ddb0f802bdfed1379f5f838c1b787421f940fc0b6ce67c591470c818b634c475"],
	["src/modules/sound/wrap_Sound.h", "5a021ba12e32d0764e5232f1e4816a9180d45c99b84eadf2600b0018581793fc"],
	["src/modules/sound/wrap_SoundData.cpp", "d2fd726071a897dc8cab4bfdb161253370d33aa3013a886638c96e140ba94805"],
	["src/modules/sound/wrap_SoundData.h", "e859cbf279ed88b405815ad92d7038797e73e590f943791e5314d30a75bb466f"],
	["src/modules/sound/wrap_SoundData.lua", "e6da7d749cc2c0e37927bd312404fb59f1cff692d9c957bf4993372933315ff8"],
]);
// Dora-owned changes to the retained sources, pinned separately from upstream.
const adaptedHashes = new Map([
	// ed2368e6fe preserves integral Variant values when transferring to Lua.
	["src/common/Variant.cpp", "c6712db1c57d7fb82fa8a9d5d54743a7bfaffb28a0d7eb04c23fe8028ba9ace3"],
	// 914041134c enables the POSIX paths on Emscripten.
	["src/common/config.h", "de8359ea73de4167724b7f7e7d08b60425269699aac4c7ac6a220fe036b2ea78"],
]);
for (const [file, expectedHash] of [...upstreamHashes, ...adaptedHashes]) {
	const actualHash = crypto.createHash("sha256")
		.update(fs.readFileSync(path.join(loveRoot, file))).digest("hex");
	if (actualHash !== expectedHash)
		throw new Error(`LOVE 11.5 source hash mismatch: ${file}`);
}

console.log(`LOVE_UPSTREAM_SOURCE_SUBSET_AUDIT_PASS files=${actual.size} physics_files=${physicsInventories.reduce((n, [, count]) => n + count, 0)} upstream_hashes=${upstreamHashes.size} adapted_hashes=${adaptedHashes.size}`);

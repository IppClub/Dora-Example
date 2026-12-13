import fs from "node:fs";
import path from "node:path";
import {doraSSRRoot, testRoot} from "./TestPaths.mjs";
const repositoryRoot = doraSSRRoot;
const loveAdapterSources = [
	"LoveRuntime.cpp",
	"LoveNode.cpp",
	"LoveVideoSources.cpp",
];

const oggSource = "Source/3rdParty/ogg/OggSources.c";
const theoraSource = "Source/3rdParty/theora/TheoraSources.c";

function findNamedFiles(root, names, result = []) {
	for (const entry of fs.readdirSync(root, {withFileTypes: true})) {
		const filename = path.join(root, entry.name);
		if (entry.isDirectory()) findNamedFiles(filename, names, result);
		else if (names.has(entry.name.toLowerCase())) result.push(path.relative(repositoryRoot, filename).split(path.sep).join("/"));
	}
	return result;
}

const minizSources = findNamedFiles(path.join(repositoryRoot, "Source"), new Set(["miniz.c", "miniz.h"])).sort();
const canonicalMinizSources = ["Source/3rdParty/Zip/miniz.c", "Source/3rdParty/Zip/miniz.h"];
const sdl = fs.existsSync(path.join(repositoryRoot, "Source/3rdParty/SDL3/xmake.lua")) ? "SDL3" : "SDL2";
if (sdl === "SDL3") {
	// SDL3's STB decoder has a private, header-only miniz. Its functions
	// must remain local to SDL_stb.c, never replacing Dora's Zip symbols.
	const header = "Source/3rdParty/SDL3/src/video/miniz.h";
	const decoder = "Source/3rdParty/SDL3/src/video/SDL_stb.c";
	canonicalMinizSources.unshift(header);
	requireCount(read(header), header, "\n#define MINIZ_STATIC_FUNCTIONS", 1);
	requireContains(read(header), header, "#define MINIZ_STATIC static");
	requireCount(read(decoder), decoder, '#include "miniz.h"', 1);
}
if (JSON.stringify(minizSources) !== JSON.stringify(canonicalMinizSources))
	throw new Error(`Dora must contain one canonical miniz source pair: ${minizSources.join(", ")}`);

if (fs.existsSync(path.join(repositoryRoot, "Source/Audio/OggSources.c")))
	throw new Error("legacy Source/Audio/OggSources.c must stay removed; libogg belongs to Source/3rdParty/ogg");

function read(relativePath) {
	return fs.readFileSync(path.join(repositoryRoot, relativePath), "utf8");
}

function readTest(relativePath) {
	return fs.readFileSync(path.join(testRoot, relativePath), "utf8");
}

function requireContains(content, relativePath, needle) {
	if (!content.includes(needle))
		throw new Error(`${relativePath} is missing Love platform build contract: ${needle}`);
}

function requireCount(content, relativePath, needle, expected) {
	const actual = content.split(needle).length - 1;
	if (actual !== expected)
		throw new Error(`${relativePath} expected ${expected} occurrence(s) of ${needle}, got ${actual}`);
}

function requireAtLeast(content, relativePath, needle, minimum) {
	const actual = content.split(needle).length - 1;
	if (actual < minimum)
		throw new Error(`${relativePath} expected at least ${minimum} occurrence(s) of ${needle}, got ${actual}`);
}

// The five native builds and the Windows C# host consume one source
// manifest. Check both its inputs and the target that compiles them.
const rootPath = "xmake.lua";
const rootBuild = read(rootPath);
const nativePlatforms = rootBuild.match(/set_allowedplats\(([^)]+)\)/)?.[1];
const enginePath = "Projects/xmake/engine.lua";
const engine = read(enginePath);
const manifestPath = "Projects/xmake/manifests/engine.lua";
const manifest = read(manifestPath);
const vendorPath = "Projects/xmake/dependencies/vendor.lua";
const vendor = read(vendorPath);
requireCount(rootBuild, rootPath, `includes("${enginePath}")`, 1);
requireCount(rootBuild, rootPath, `includes("${vendorPath}")`, 1);
for (const platform of ["linux", "windows", "android", "macosx", "iphoneos"]) {
	if (!nativePlatforms?.includes(`"${platform}"`))
		throw new Error(`${rootPath} no longer enables ${platform}`);
	requireContains(engine, enginePath, `if is_plat("${platform}") then`);
}
for (const library of [sdl, "Love", "ogg", "theora", "bgfx"])
	requireCount(vendor, vendorPath, `includes(path.join(os.projectdir(), "Source/3rdParty/${library}/xmake.lua"))`, 1);
for (const contract of [
	'target("Dora")',
	'local csharp_native = os.getenv("DORA_BUILD_CSHARP_NATIVE") == "1"',
	'set_kind((is_plat("android") or csharp_native) and "shared" or "binary")',
	'set_targetdir(rootpath("build/dora-csharp/native"))',
	'rootpath("Source/3rdParty/Lua")',
	'rootpath("Source/3rdParty/Love/src")',
	'rootpath("Source/3rdParty/Love/src/modules")',
	'add_includedirs(table.unpack(dora_includedirs))',
	`add_deps("dora-lua-bindings", "${sdl}", "love", "theoradec", "bgfx", "shaderc-lib")`,
	'import("Projects.xmake.manifests.engine",',
	'for _, source in ipairs(manifest.sources) do',
	'target:add("files", rootpath(source), config)',
	'add_defines("_ITERATOR_DEBUG_LEVEL=0")',
]) requireCount(engine, enginePath, contract, 1);
for (const source of [...loveAdapterSources.map(name => "Source/Love/" + name), oggSource, "Source/3rdParty/Zip/miniz.c"]) {
	requireCount(manifest, manifestPath, `"${source}"`, 1);
	requireCount(engine, enginePath, `"${source}"`, 0);
	if (!fs.statSync(path.join(repositoryRoot, source)).isFile())
		throw new Error(`Missing Dora source ${source}`);
}
for (const name of ["LoveRuntime", "LoveNode"]) {
	const cpp = `Source/Love/${name}.cpp`;
	requireContains(read(cpp), cpp, name + ".h");
	if (!fs.statSync(path.join(repositoryRoot, "Source/Love", name + ".h")).isFile())
		throw new Error(`Missing header for ${name}`);
}
for (const forbidden of [theoraSource, "Source/3rdParty/Love/src/", "h264bsd", "LoveObjectRuntimeSupport.cpp",
	"LoveDataAlgorithms.cpp", "LoveLZ4.c", "LoveLZ4HC.c", "Source/3rdParty/Love/Artifacts/",
	"Source/3rdParty/theora/Lib/", "set_pcxxheader("]) {
	requireCount(manifest, manifestPath, forbidden, 0);
	if (forbidden !== "Source/3rdParty/Love/src/") requireCount(engine, enginePath, forbidden, 0);
}

const loveCMakePath = "Dora-Example/Test/Love/CMakeLists.txt";
const loveCMake = fs.readFileSync(path.join(testRoot, "CMakeLists.txt"), "utf8");
for (const source of ["Object.cpp", "types.cpp", "Reference.cpp", "Module.cpp", "Exception.cpp", "deprecation.cpp", "runtime.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/common/${source}`, 1);
for (const source of ["Matrix.cpp", "Variant.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/common/${source}`, 1);
for (const source of ["Data.cpp", "StringMap.cpp", "b64.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/common/${source}`, 1);
for (const source of ["BezierCurve.cpp", "wrap_BezierCurve.cpp", "RandomGenerator.cpp", "wrap_RandomGenerator.cpp", "Transform.cpp", "wrap_Transform.cpp", "MathModule.cpp", "wrap_Math.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/math/${source}`, 1);
for (const source of ["noise1234.cpp", "simplexnoise1234.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/libraries/noise1234/${source}`, 1);
for (const source of ["lz4.c", "lz4hc.c"])
	requireCount(loveCMake, loveCMakePath, `src/libraries/lz4/${source}`, 1);
for (const source of ["ByteData.cpp", "CompressedData.cpp", "Compressor.cpp", "DataModule.cpp",
	"DataView.cpp", "HashFunction.cpp", "wrap_ByteData.cpp", "wrap_CompressedData.cpp",
	"wrap_Data.cpp", "wrap_DataModule.cpp", "wrap_DataView.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/data/${source}`, 1);
for (const source of ["File.cpp", "FileData.cpp", "Filesystem.cpp", "wrap_File.cpp", "wrap_FileData.cpp", "wrap_Filesystem.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/filesystem/${source}`, 1);
for (const source of ["GlyphData.cpp", "Rasterizer.cpp", "TrueTypeRasterizer.cpp", "wrap_Font.cpp", "wrap_GlyphData.cpp", "wrap_Rasterizer.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/font/${source}`, 1);
for (const source of ["Drawable.cpp", "vertex.cpp", "Font.cpp", "Shader.cpp", "Text.cpp", "Mesh.cpp", "SpriteBatch.cpp", "ParticleSystem.cpp", "Canvas.cpp", "Quad.cpp", "wrap_Canvas.cpp", "wrap_GraphicsCanvasConstructor.cpp", "wrap_GraphicsCapabilities.cpp", "wrap_GraphicsDraw.cpp", "wrap_GraphicsDisplayState.cpp", "wrap_GraphicsInfo.cpp", "wrap_GraphicsFontConstructor.cpp", "wrap_GraphicsImageConstructor.cpp", "wrap_GraphicsScreenshot.cpp", "wrap_GraphicsFontState.cpp", "wrap_GraphicsPrimitives.cpp", "wrap_GraphicsPrint.cpp", "wrap_GraphicsQuad.cpp", "wrap_GraphicsShaderConstructor.cpp", "wrap_GraphicsState.cpp", "wrap_GraphicsShaderState.cpp", "wrap_Font.cpp", "wrap_Shader.cpp", "wrap_Text.cpp", "wrap_Mesh.cpp", "wrap_SpriteBatch.cpp", "wrap_ParticleSystem.cpp", "wrap_Quad.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/graphics/${source}`, 1);
requireCount(loveCMake, loveCMakePath, "src/common/pixelformat.cpp", 1);
for (const source of ["Image.cpp", "ImageDataBase.cpp", "CompressedSlice.cpp", "CompressedImageData.cpp", "FormatHandler.cpp", "ImageData.cpp", "wrap_Image.cpp", "wrap_CompressedImageData.cpp", "wrap_ImageData.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/image/${source}`, 1);
for (const source of ["Decoder.cpp", "Sound.cpp", "SoundData.cpp", "wrap_Decoder.cpp", "wrap_Sound.cpp", "wrap_SoundData.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/sound/${source}`, 1);
for (const source of ["Channel.cpp", "LuaThread.cpp", "wrap_Channel.cpp", "wrap_LuaThread.cpp", "wrap_ThreadModule.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/thread/${source}`, 1);
for (const source of ["System.cpp", "wrap_System.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/system/${source}`, 1);
requireCount(loveCMake, loveCMakePath, "src/modules/timer/wrap_Timer.cpp", 1);
for (const source of ["Event.cpp", "wrap_Event.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/event/${source}`, 1);
for (const source of ["Window.cpp", "wrap_Window.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/window/${source}`, 1);
for (const source of ["Keyboard.cpp", "wrap_Keyboard.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/keyboard/${source}`, 1);
for (const source of ["Cursor.cpp", "wrap_Cursor.cpp", "wrap_Mouse.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/mouse/${source}`, 1);
requireCount(loveCMake, loveCMakePath, "src/modules/touch/wrap_Touch.cpp", 1);
for (const source of ["Joystick.cpp", "wrap_Joystick.cpp", "wrap_JoystickModule.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/joystick/${source}`, 1);
for (const source of ["Body.cpp", "Shape.cpp", "Joint.cpp"])
	requireCount(loveCMake, loveCMakePath, `src/modules/physics/${source}`, 1);
for (const removedSource of ["LoveDataAlgorithms.cpp", "LoveLZ4.c", "LoveLZ4HC.c"])
	requireCount(loveCMake, loveCMakePath, removedSource, 0);
requireContains(loveCMake, loveCMakePath, "LOVE_PROXY_USERVALUES=5");
requireCount(loveCMake, loveCMakePath, "LoveObjectRuntimeSupport.cpp", 0);
requireCount(loveCMake, loveCMakePath, '"${DORA_SOURCE_ROOT}/3rdParty/ogg/OggSources.c"', 1);
requireCount(loveCMake, loveCMakePath, '"${DORA_THEORA_ROOT}/TheoraSources.c"', 1);
requireContains(loveCMake, loveCMakePath, '"${DORA_THEORA_ROOT}/Source"');
requireCount(loveCMake, loveCMakePath, "Source/Audio/OggSources.c", 0);

const loveApiParityPath = "Dora-Example/Test/Love/LoveApiParityTests.mjs";
const loveApiParity = fs.readFileSync(path.join(testRoot, "LoveApiParityTests.mjs"), "utf8");
requireContains(loveApiParity, loveApiParityPath, '.replace(/\\r\\n?/g, "\\n")');

const bimgImagePath = "Source/3rdParty/bimg/src/image.cpp";
const bimgImage = read(bimgImagePath);
for (const [name, value, format] of [
	["PVR3_ETC2_RGB", "22", "ETC2"],
	["PVR3_ETC2_RGBA", "23", "ETC2A"],
	["PVR3_ETC2_RGBA1", "24", "ETC2A1"],
]) {
	requireContains(bimgImage, bimgImagePath, `#define ${name}`);
	requireContains(bimgImage, bimgImagePath,
		`{ ${name},`);
	requireContains(bimgImage, bimgImagePath, `TextureFormat::${format}`);
	const definition = bimgImage.match(new RegExp(`#define ${name}\\s+(\\d+)`));
	if (!definition || definition[1] !== value)
		throw new Error(`${bimgImagePath} maps ${name} to the wrong PVR3 standard id`);
}
for (const contract of [
	"const uint16_t logicalWidth = _width;",
	"const uint16_t logicalHeight = _height;",
	"_format == TextureFormat::PTC12",
	"_format == TextureFormat::PTC14",
	"_format == TextureFormat::PTC12A",
	"_format == TextureFormat::PTC14A",
	"output->m_size = parsedSize;",
	"output->m_width = imageContainer.m_width;",
	"output->m_height = imageContainer.m_height;",
	"output->m_depth = bx::max<uint32_t>(1, imageContainer.m_depth);",
	"output->m_numMips = imageContainer.m_numMips;",
]) requireContains(bimgImage, bimgImagePath, contract);

const loveNodePath = "Source/Love/LoveNode.cpp";
const loveNode = read(loveNodePath);
requireContains(loveNode, loveNodePath, "#if BX_PLATFORM_OSX");
requireContains(loveNode, loveNodePath, "format == bgfx::TextureFormat::PTC12");
requireContains(loveNode, loveNodePath, "format == bgfx::TextureFormat::PTC12A");
requireAtLeast(loveNode, loveNodePath, "isLoveCompressedTextureValid(", 4);

const playRhoFilterPath = "Source/3rdParty/playrho/Filter.hpp";
const playRhoFilter = read(playRhoFilterPath);
requireContains(playRhoFilter, playRhoFilterPath, "using index_type = std::int16_t;");
requireCount(playRhoFilter, playRhoFilterPath,
	"filterA.groupIndex == filterB.groupIndex", 0);
// LOVE 11.5 owns the Box2D collision filter. Dora's separate PlayRho
// filter must not be used to implement LOVE's signed collision groups.
const loveWorldPath = "Source/3rdParty/Love/src/modules/physics/box2d/World.cpp";
const loveWorld = read(loveWorldPath);
const filter = loveWorld.slice(loveWorld.indexOf("bool World::ContactFilter::process("), loveWorld.indexOf("World::QueryCallback::QueryCallback("));
for (const contract of [
	"filterA[2] != 0", "filterA[2] == filterB[2]", "return filterA[2] > 0;",
	"(filterA[1] & filterB[0]) == 0", "(filterB[1] & filterA[0]) == 0",
]) requireContains(filter, loveWorldPath, contract);
if (filter.indexOf("return filterA[2] > 0;") > filter.indexOf("filterA[1] & filterB[0]"))
	throw new Error("LOVE collision group precedence changed");
requireContains(loveWorld, loveWorldPath, "return filter.process(a, b);");
const adaptersPath = "Source/Love/LoveRuntimeAdapters.inc";
requireContains(read(adaptersPath), adaptersPath, "::love::physics::box2d::luaopen_love_physics(_state);");

const oggXmakePath = "Source/3rdParty/ogg/xmake.lua";
const oggXmake = read(oggXmakePath);
requireContains(oggXmake, oggXmakePath, 'target("ogg")');
requireContains(oggXmake, oggXmakePath, 'add_files("OggSources.c")');
requireContains(oggXmake, oggXmakePath, 'add_includedirs(".", {public = true})');

const loveXmakePath = "Source/3rdParty/Love/xmake.lua";
const loveXmake = read(loveXmakePath);
const loveTarget = loveXmake.slice(loveXmake.indexOf('target("love")'));
for (const contract of [
	'target("love")', 'set_kind("static")', 'add_defines("_ITERATOR_DEBUG_LEVEL=0")',
	'add_defines("LOVE_PROXY_USERVALUES=5")', 'add_deps("openmpt", "luasocket-objects", "love-box2d")',
	'add_files("../soloud/audiosource/openmpt/soloud_openmpt.cpp")',
	'"src/modules/physics/box2d/*.cpp"', '"src/libraries"', '"../Lua"',
]) requireCount(loveTarget, loveXmakePath, contract, 1);
for (const contract of [
	'target("openmpt")', 'target("love-box2d")', 'add_files("src/libraries/Box2D/**/*.cpp")',
	'add_defines("LIBOPENMPT_BUILD", "MPT_BUILD_DORA", "MPT_WITH_MINIZ")',
	'"../libopenmpt/libopenmpt/libopenmpt_impl.cpp"', '"../Zip"',
]) requireCount(loveXmake, loveXmakePath, contract, 1);
for (const rejected of ["include/miniz/miniz.c", "platform/", "src/love.cpp"])
	requireCount(loveXmake, loveXmakePath, rejected, 0);

// Compare all standalone test inputs with the production library. Scope the
// comparison to dora_love_common so legacy fallback lists cannot mask omissions.
const common = loveCMake.match(/add_library\(dora_love_common STATIC([\s\S]*?)\)/)?.[1] ?? "";
const testSources = [...common.matchAll(/"\$\{DORA_LOVE_UPSTREAM_ROOT\}\/(src\/[^"*]+\.(?:c|cpp))"/g)].map(match => match[1]).sort();
const engineSources = [...loveTarget.matchAll(/"(src\/[^"*]+\.(?:c|cpp))"/g)].map(match => match[1]).sort();
if (engineSources.length !== 131 || new Set(engineSources).size !== engineSources.length ||
	JSON.stringify(testSources) !== JSON.stringify(engineSources))
	throw new Error(`LOVE source inventory mismatch. xmake ${engineSources.length}, CMake ${testSources.length}`);
for (const file of engineSources) {
	if (!fs.statSync(path.join(repositoryRoot, "Source/3rdParty/Love", file)).isFile())
		throw new Error(`Unknown LOVE source ${file}`);
}
for (const [glob, variable, directory, expected] of [
	["GLOB", "DORA_LOVE_PHYSICS_SOURCES", "src/modules/physics/box2d", 44],
	["GLOB_RECURSE", "DORA_LOVE_BOX2D_SOURCES", "src/libraries/Box2D", 46],
]) {
	requireCount(common, loveCMakePath, "${" + variable + "}", 1);
	requireContains(loveCMake.replace(/\s+/g, " "), loveCMakePath,
		`file(${glob} ${variable} CONFIGURE_DEPENDS "\${DORA_LOVE_UPSTREAM_ROOT}/${directory}/*.cpp")`);
	const root = path.join(repositoryRoot, "Source/3rdParty/Love", directory);
	const files = fs.readdirSync(root, {recursive: glob === "GLOB_RECURSE"}).filter(name => name.endsWith(".cpp"));
	if (files.length !== expected) throw new Error(`${directory} expected ${expected} source files, got ${files.length}`);
	if (glob === "GLOB") {
		for (const type of ["Physics", "Body", "Joint", "Shape", "Fixture", "Contact", "World"])
			for (const prefix of ["", "wrap_"])
				if (!files.includes(prefix + type + ".cpp")) throw new Error(`Missing LOVE physics source ${prefix}${type}.cpp`);
	}
}

const bgfxXmakePath = "Source/3rdParty/bgfx/xmake.lua";
const bgfxXmake = read(bgfxXmakePath);
requireContains(bgfxXmake, bgfxXmakePath, 'local MINIZ_DIR = path.join(BGFX_DIR, "../Zip")');
requireContains(bgfxXmake, bgfxXmakePath, "add_includedirs(MINIZ_DIR)");
requireCount(bgfxXmake, bgfxXmakePath, "tinyexr/deps/miniz", 0);
requireCount(bgfxXmake, bgfxXmakePath, 'add_files(path.join(MINIZ_DIR, "miniz.c"))', 1);

const theoraXmakePath = "Source/3rdParty/theora/xmake.lua";
const theoraXmake = read(theoraXmakePath);
requireContains(theoraXmake, theoraXmakePath, 'target("theoradec")');
requireContains(theoraXmake, theoraXmakePath, 'set_kind("static")');
requireContains(theoraXmake, theoraXmakePath, 'add_files("TheoraSources.c")');
requireContains(theoraXmake, theoraXmakePath, '"Source"');
requireCount(theoraXmake, theoraXmakePath, '"lib"', 0);

for (const target of ["bgfx", "shaderc-lib"])
	requireCount(bgfxXmake, bgfxXmakePath, `target("${target}")`, 1);
requireCount(oggXmake, oggXmakePath, 'add_files("OggSources.c")', 1);
requireCount(theoraXmake, theoraXmakePath, 'add_files("TheoraSources.c")', 1);
requireCount(theoraXmake, theoraXmakePath, "OggSources.c", 0);

const windowsCrossToolchainPath = "Dora-Example/Test/Love/Toolchains/ZigWindowsX86.cmake";
const windowsCrossToolchain = fs.readFileSync(path.join(testRoot, "Toolchains/ZigWindowsX86.cmake"), "utf8");
requireContains(windowsCrossToolchain, windowsCrossToolchainPath, "set(CMAKE_SYSTEM_NAME Windows)");
requireContains(windowsCrossToolchain, windowsCrossToolchainPath,
	'set(DORA_LOVE_ZIG_WINDOWS_TARGET "x86-windows-gnu")');
requireContains(windowsCrossToolchain, windowsCrossToolchainPath, "zig-ar.sh");
requireContains(windowsCrossToolchain, windowsCrossToolchainPath, "zig-ranlib.sh");

const windowsCrossBuildScriptPath = "Dora-Example/Test/Love/build-windows-cross.sh";
const windowsCrossBuildScript = fs.readFileSync(path.join(testRoot, "build-windows-cross.sh"), "utf8");
requireContains(windowsCrossBuildScript, windowsCrossBuildScriptPath,
	"Toolchains/ZigWindowsX86.cmake");
for (const executable of [
	"dora_love_runtime_tests.exe",
	"dora_playrho_ghost_topology_tests.exe",
	"dora_soloud_filter_response_tests.exe",
	"dora_soloud_voice_budget_tests.exe",
]) requireContains(windowsCrossBuildScript, windowsCrossBuildScriptPath, executable);

const windowsWorkflowPath = ".github/workflows/windows.yml";
const windowsWorkflow = read(windowsWorkflowPath);
for (const removedLoveTestContract of [
	"repository: ippclub/Dora-Example",
	"pnpm --dir Tools/dora-dora install --frozen-lockfile",
	"cmake -S Dora-Example\\Test\\Love",
	"ctest --test-dir Dora-Example\\Test\\Love",
]) requireCount(windowsWorkflow, windowsWorkflowPath, removedLoveTestContract, 0);

const exampleAttributesPath = "Dora-Example/.gitattributes";
const exampleAttributes = fs.readFileSync(path.join(testRoot, "../../.gitattributes"), "utf8");
requireContains(exampleAttributes, exampleAttributesPath, "*.mock binary");

const shadercHeaderPath = "Source/3rdParty/bgfx/dora/DoraShaderc.h";
const shadercHeader = read(shadercHeaderPath);
requireContains(shadercHeader, shadercHeaderPath, "#define DORA_SHADERC_VERSION_MAJOR 1");
requireContains(shadercHeader, shadercHeaderPath, "#define DORA_SHADERC_VERSION_MINOR 1");
requireContains(shadercHeader, shadercHeaderPath, "#define DORA_SHADERC_VERSION_PATCH 0");

const shaderCompilerPath = "Source/Shader/ShaderCompiler.cpp";
const shaderCompiler = read(shaderCompilerPath);
requireContains(shaderCompiler, shaderCompilerPath, "DoraShadercGetVersion(&shadercMajor, &shadercMinor, &shadercPatch)");
requireContains(shaderCompiler, shaderCompilerPath, "DoraShaderc ABI mismatch:");
requireContains(shaderCompiler, shaderCompilerPath, "rebuild the platform bgfx/shaderc libraries");

requireContains(loveNode, loveNodePath,
	'customMain += "vec4 " + output + " = vec4_splat(0.0); ";');
requireCount(loveNode, loveNodePath,
	'customMain += "vec4 " + output + " = vec4(0.0); ";', 0);
for (const contract of [
	"rewriteLoveSingleArgumentConstructors(body, singleArgumentConstructors)",
	"rewriteLoveSingleArgumentConstructors(declarations, singleArgumentConstructors)",
	"rewriteLoveSingleArgumentConstructors(customVaryingLocals, singleArgumentConstructors)",
	"rewriteLoveSingleArgumentConstructors(customVaryingStores, singleArgumentConstructors)",
	"loveSingleArgumentConstructorHelpers(singleArgumentConstructors)",
	"renderer == bgfx::RendererType::Direct3D11",
	"renderer == bgfx::RendererType::Direct3D12",
	'? "transpose(" + storage + ")" : storage;',
	'"#define VertexColor loveVertexColor\\n#define ConstantColor vec4_splat(1.0)\\n"',
]) requireContains(loveNode, loveNodePath, contract);

const d3d11RendererPath = "Source/3rdParty/bgfx/src/renderer_d3d11.cpp";
const d3d11Renderer = read(d3d11RendererPath);
for (const contract of [
	"if (NULL != texture.m_srv)",
	"texture.m_srv->GetDesc(&srvDesc);",
	"CreateShaderResourceView(texture.m_ptr, &srvDesc, &m_srv[m_num])",
]) requireContains(d3d11Renderer, d3d11RendererPath, contract);

// Appending texture formats changes bgfx::Caps and therefore requires every
// prebuilt bgfx archive and language binding to agree on the exact enum ABI.
const bgfxHeaderPath = "Source/3rdParty/bgfx/include/bgfx/bgfx.h";
const bgfxHeader = read(bgfxHeaderPath);
for (const contract of [
	"EACR,         //!< EAC R11",
	"EACRS,        //!< EAC signed R11",
	"EACRG,        //!< EAC RG11",
	"EACRGS,       //!< EAC signed RG11",
	"uint16_t formats[TextureFormat::Count];",
]) requireContains(bgfxHeader, bgfxHeaderPath, contract);

const bgfxImplementationPath = "Source/3rdParty/bgfx/src/bgfx.cpp";
const bgfxImplementation = read(bgfxImplementationPath);
for (const contract of [
	"static_assert(uint32_t(bgfx::TextureFormat::Unknown) == 34);",
	"static_assert(uint32_t(bgfx::TextureFormat::RGBA8) == 67);",
	"static_assert(uint32_t(bgfx::TextureFormat::D0S8) == 95);",
	"static_assert(uint32_t(bgfx::TextureFormat::EACR) == 96);",
	"static_assert(uint32_t(bgfx::TextureFormat::Count) == 100);",
]) requireContains(bgfxImplementation, bgfxImplementationPath, contract);

const rustBgfxFfiPath = "Source/Rust/src/bgfx_rs/bgfx_sys/ffi.rs";
const rustBgfxFfi = read(rustBgfxFfiPath);
for (const [name, value] of [
	["EACR", 96], ["EACRS", 97], ["EACRG", 98], ["EACRGS", 99], ["COUNT", 100],
]) requireContains(rustBgfxFfi, rustBgfxFfiPath,
	`pub const BGFX_TEXTURE_FORMAT_${name}: bgfx_texture_format = ${value};`);

const rustBgfxSafePath = "Source/Rust/src/bgfx_rs/static_lib.rs";
const rustBgfxSafe = read(rustBgfxSafePath);
const textureFormatStart = rustBgfxSafe.indexOf("pub enum TextureFormat {");
const textureFormatEnd = rustBgfxSafe.indexOf("\n}", textureFormatStart);
if (textureFormatStart < 0 || textureFormatEnd < 0)
	throw new Error(`${rustBgfxSafePath} has no TextureFormat enum`);
const rustTextureFormat = rustBgfxSafe.slice(textureFormatStart, textureFormatEnd);
const rustTextureFormatOrder = ["D0S8", "EACR", "EACRS", "EACRG", "EACRGS", "Count"];
for (const name of rustTextureFormatOrder)
	requireContains(rustTextureFormat, rustBgfxSafePath, `\t${name},`);
for (let index = 1; index < rustTextureFormatOrder.length; index++) {
	if (rustTextureFormat.indexOf(`\t${rustTextureFormatOrder[index - 1]},`) >=
		rustTextureFormat.indexOf(`\t${rustTextureFormatOrder[index]},`))
		throw new Error(`${rustBgfxSafePath} TextureFormat ABI order is incorrect`);
}

const windowsDirect3DWorkflowPath = "Dora-Example/Test/Love/WindowsDirect3DWorkflowTests.ps1";
const windowsDirect3DWorkflow = readTest("WindowsDirect3DWorkflowTests.ps1");
for (const contract of [
	"Fixtures/PhysicsScene/main.lua",
	"Fixtures/MobilePhysicsScene/host.lua",
	"LOVE_WINDOWS_DIRECT3D_PHYSICS_PASS",
	"joints=11 ccd=pass pixels=pass content=pass",
	"Fixtures/MobileRuntimeScene/first.lua",
	"Fixtures/MobileRuntimeScene/second.lua",
	"LOVE_WINDOWS_MULTI_RUNTIME_PASS",
	"Fixtures/SystemScene/host.lua",
	"LOVE_WINDOWS_SYSTEM_PASS",
	"clipboard=roundtrip power=pass url-policy=pass",
]) requireContains(windowsDirect3DWorkflow, windowsDirect3DWorkflowPath, contract);
requireAtLeast(windowsDirect3DWorkflow, windowsDirect3DWorkflowPath, "Stage-TextFile", 4);

const mobileRuntimeWorkflowPath = "Dora-Example/Test/Love/MobileRuntimeWorkflowTests.mjs";
const mobileRuntimeWorkflow = readTest("MobileRuntimeWorkflowTests.mjs");
requireContains(mobileRuntimeWorkflow, mobileRuntimeWorkflowPath,
	'["iOS", "Android", "Linux", "Windows"]');

const desktopSystemScenePath = "Dora-Example/Test/Love/Fixtures/SystemScene/main.lua";
const desktopSystemScene = readTest("Fixtures/SystemScene/main.lua");
requireContains(desktopSystemScene, desktopSystemScenePath,
	'system.getOS() == "OS X" or system.getOS() == "Windows"');

const applicationPath = "Source/Basic/Application.cpp";
const application = read(applicationPath);
const linuxRendererBoundary = application.match(
	/#if BX_PLATFORM_LINUX[\s\S]*?if \(data\.context\)[\s\S]*?init\.type = bgfx::RendererType::OpenGLES;[\s\S]*?#endif \/\/ BX_PLATFORM_LINUX/);
if (!linuxRendererBoundary)
	throw new Error(`${applicationPath} changed the documented Linux renderer selection boundary`);

console.log(`LOVE_PLATFORM_BUILD_MANIFEST_AUDIT_PASS sdl=${sdl} xmake=5-native-platforms+windows-csharp love=131-explicit+44-physics+46-box2d adapters=3 shaderc-abi=1.1.0 texture-formats=100`);

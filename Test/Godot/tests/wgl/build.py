#!/usr/bin/env python3
"""Build a real Windows x64 WGL transport executable with MinGW.
Compilation is not Windows GPU execution. Run transport.exe on Windows and keep
its renderer/error output separately. Uses the pinned Godot GLAD implementation.
"""

# Resolve engine inputs separately from the external test checkout.
import sys as _test_sys
from pathlib import Path as _TestPath
_test_sys.path.insert(0, str(_TestPath(__file__).resolve().parents[4] / 'Test/support'))
from godot_paths import ENGINE_ROOT, TEST_REPO, test_path
import argparse,json,subprocess,re
from pathlib import Path
root=ENGINE_ROOT
parser=argparse.ArgumentParser()
parser.add_argument('--godot-source',type=Path,required=True)
parser.add_argument('--output',type=Path,default=root/'build/godot-windows/transport')
parser.add_argument('--cc',default='x86_64-w64-mingw32-gcc')
parser.add_argument('--cxx',default='x86_64-w64-mingw32-g++')
parser.add_argument('--dora-objects',action='store_true',help='Also compile the real Dora GodotNode and Windows loader objects')
args=parser.parse_args();out=args.output.resolve();out.mkdir(parents=True,exist_ok=True)
(out/'compilation.json').unlink(missing_ok=True)
glad=args.godot_source.resolve()/'thirdparty/glad';assert (glad/'gl.c').is_file()
for name in ['gl','egl']:
    subprocess.run([args.cc,'-O0','-g','-I',str(glad),'-c',str(glad/(name+'.c')),'-o',str(out/(name+'.o'))],check=True)
for name in ['transport','runtime']:
    sources=[str(root/((str(test_path('Tools/Godot/tests/wgl/')) + '/')+name+'.cpp'))]
    if name=='transport':sources.append(str(root/'Source/3rdParty/Godot/modules/dora_bridge/gl/wgl_transport.cpp'))
    subprocess.run([args.cxx,'-std=c++20','-O0','-g','-Wall','-Wextra','-Werror','-Wno-cast-function-type','-I',str(root),'-I',str(glad),
        *(['-municode'] if name=='runtime' else []),*sources,str(out/'gl.o'),str(out/'egl.o'),'-static','-lopengl32','-lgdi32','-luser32','-o',str(out/(name+'.exe'))],check=True)
if args.dora_objects:
    metadata=(root/'Projects/xmake/engine.lua').read_text().split('local dora_includedirs = {',1)[1].split('}',1)[0]
    includes=['-I'+str(root/name) for name in re.findall(r'rootpath\("([^"]+)"\)',metadata)]
    defines = ['-DWITH_SDL2_STATIC']
    sdl3 = root/'Source/3rdParty/SDL3/include'
    if (sdl3/'SDL3/SDL.h').is_file():
        # SDL3 include paths are appended to dora_includedirs after the initial list.
        includes.extend(['-I'+str(sdl3), '-I'+str(sdl3/'SDL3')])
        defines.extend(['-DWITH_SDL3_STATIC', '-DSDL_STATIC_LIB'])
    for name in ['GodotRuntimeGL','GodotNode','Application']:
        source=root/('Source/Basic/'+name+'.cpp' if name=='Application' else 'Source/Godot/'+name+'.cpp')
        subprocess.run([args.cxx,'-std=c++20','-O0','-DBX_CONFIG_DEBUG=1','-DSPDLOG_FMT_EXTERNAL','-DNOMINMAX','-DWIN32_LEAN_AND_MEAN','-DDORA_GODOT_NODE_TEST=1',*defines,
            *includes,'-c',str(source),'-o',str(out/(name+'.o'))],check=True)
report={'compiled':True,'target':'Windows x64','scope':'real WGL transport binary; GPU execution pending','gpu_tested':False,'native_dora_bridge_objects':args.dora_objects}
(out/'compilation.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))

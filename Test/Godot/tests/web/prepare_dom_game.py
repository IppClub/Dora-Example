#!/usr/bin/env python3
"""Stage the trusted DOM GodotNode fixture without changing ordinary packages."""

# Resolve engine inputs separately from the external test checkout.
import sys as _test_sys
from pathlib import Path as _TestPath
_test_sys.path.insert(0, str(_TestPath(__file__).resolve().parents[4] / 'Test/support'))
from godot_paths import ENGINE_ROOT
import argparse,hashlib,json,os,shutil,subprocess
from pathlib import Path
root=ENGINE_ROOT
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--package',type=Path,default=root/'build/godot-web/dom-player')
p.add_argument('--runtime-package',type=Path,default=root/'build/godot-web/package')
p.add_argument('--fixture',choices=('dom','pointer'),default='dom')
a=p.parse_args();package=a.package.resolve();stage=root/'build/godot-web'/(a.fixture+'-game-'+hashlib.sha256(str(package).encode()).hexdigest()[:12])
fixture_root=Path(__file__).resolve().parent
shutil.copytree(fixture_root/(a.fixture+'_game'),stage,dirs_exist_ok=True)
shutil.copytree(fixture_root/(a.fixture+'_project'),stage/'godot',dirs_exist_ok=True)
cache=stage/'godot/.godot';cache.mkdir(exist_ok=True);(cache/'global_script_class_cache.cfg').write_text('list=[]\n')
environment=os.environ.copy();environment.update(DORA_WEB_GAME_PROFILE=os.environ.get('DORA_WEB_GAME_PROFILE','core'),DORA_WEB_EAGER_GAME_ASSETS='0',DORA_WEB_INCLUDE_GODOT_CACHE='1')
subprocess.run(['node',str(root/'Projects/xmake/tools/web/package_web_game.mjs'),str(stage),str(package),'init.lua'],env=environment,check=True)
runtime=a.runtime_package.resolve();manifest=json.loads((runtime/'manifest.json').read_text());target=package/'godot';target.mkdir(exist_ok=True)
for name,digest in manifest['artifacts'].items():assert hashlib.sha256((runtime/name).read_bytes()).hexdigest()==digest,name
for file in runtime.iterdir():
 if file.is_file():shutil.copy2(file,target/file.name)
print('Staged trusted DOM fixture; native Godot JS/WASM hashes verified')

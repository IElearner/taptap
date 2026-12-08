#!/usr/bin/env python3
"""Run private native-Lua complete Frame CPU instrumentation, no Unity/GPU."""
import argparse,ctypes,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'.local-evidence/presentation-profile';OUT.mkdir(parents=True,exist_ok=True)
lib=ctypes.CDLL(str(ROOT/'UnityProject/Assets/Game/Plugins/macOS/libmk_lua54.dylib'));lib.mk_lua_create.restype=ctypes.c_void_p;lib.mk_lua_close.argtypes=[ctypes.c_void_p];lib.mk_lua_eval.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_void_p),ctypes.POINTER(ctypes.c_size_t)]
parser=argparse.ArgumentParser();parser.add_argument('--early-and-gc',action='store_true');args=parser.parse_args()
vm=lib.mk_lua_create()
try:
 script='Tools/delivery_presentation_early_profile.lua'if args.early_and_gc else'Tools/delivery_presentation_profile.lua';data=("return assert(loadfile('"+script+"'))()").encode();p=ctypes.c_void_p();n=ctypes.c_size_t();status=lib.mk_lua_eval(vm,data,len(data),ctypes.byref(p),ctypes.byref(n));raw=ctypes.string_at(p,n.value);assert status==0,raw.decode(errors='replace')
 report=json.loads((ROOT/'Docs/validation/delivery-presentation-cpu-profile.json').read_text());print(json.dumps({k:report[k]for k in ['passed','actors','near','far','rooms','wireBytes','baseline','instrumented']}));print(json.dumps(sorted(report['sections'].items(),key=lambda x:-x[1]['millisecondsPerFrame'])[:12]))
finally:lib.mk_lua_close(vm)

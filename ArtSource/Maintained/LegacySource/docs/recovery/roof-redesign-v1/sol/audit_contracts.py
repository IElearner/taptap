"""Read the live project contracts through Lua 5.4 and inspect model records on CPU."""
import argparse
import ctypes as C
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import struct
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ASSETS = ROOT / 'assets'


class Lua:
    def __init__(self):
        self.lib = C.CDLL('liblua5.4.so.0')
        state, integer, pointer = C.c_void_p, C.c_int, C.c_void_p
        self.callback_type = C.CFUNCTYPE(integer, state)
        signatures = {
            'luaL_newstate': (state,), 'luaL_openlibs': (None, state), 'lua_close': (None, state),
            'luaL_loadstring': (integer, state, C.c_char_p), 'lua_checkstack': (integer, state, integer),
            'lua_pcallk': (integer, state, integer, integer, integer, C.c_ssize_t, pointer),
            'lua_type': (integer, state, integer), 'lua_isinteger': (integer, state, integer),
            'lua_tointegerx': (C.c_longlong, state, integer, pointer),
            'lua_tonumberx': (C.c_double, state, integer, pointer),
            'lua_toboolean': (integer, state, integer),
            'lua_tolstring': (pointer, state, integer, C.POINTER(C.c_size_t)),
            'lua_topointer': (pointer, state, integer), 'lua_absindex': (integer, state, integer),
            'lua_pushnil': (None, state), 'lua_next': (integer, state, integer),
            'lua_settop': (None, state, integer), 'lua_createtable': (None, state, integer, integer),
            'lua_rawset': (None, state, integer), 'lua_rawseti': (None, state, integer, C.c_longlong),
            'lua_pushboolean': (None, state, integer), 'lua_pushnumber': (None, state, C.c_double),
            'lua_pushinteger': (None, state, C.c_longlong),
            'lua_pushlstring': (pointer, state, C.c_char_p, C.c_size_t),
            'lua_setglobal': (None, state, C.c_char_p),
            'lua_pushcclosure': (None, state, self.callback_type, integer),
        }
        for name, (result, *args) in signatures.items():
            symbol = getattr(self.lib, name)
            symbol.restype, symbol.argtypes = result, args
        self.state = self.lib.luaL_newstate()
        self.call('luaL_openlibs')
        self.callbacks = []
        self.dependencies = set()
        self.install_asset_bridge()

    def call(self, name, *args):
        return getattr(self.lib, name)(self.state, *args)

    def run(self, code):
        self.call('lua_settop', 0)
        if self.call('luaL_loadstring', code.encode()) or self.call('lua_pcallk', 0, 1, 0, 0, None):
            raise RuntimeError(self.read(-1))
        return self.read(-1)

    def read(self, index, ancestors=frozenset()):
        index = self.call('lua_absindex', index)
        kind = self.call('lua_type', index)
        if kind == 0:
            return None
        if kind == 1:
            return bool(self.call('lua_toboolean', index))
        if kind == 3:
            variant = 'lua_tointegerx' if self.call('lua_isinteger', index) else 'lua_tonumberx'
            return self.call(variant, index, None)
        if kind == 4:
            length = C.c_size_t()
            ptr = self.call('lua_tolstring', index, C.byref(length))
            return C.string_at(ptr, length.value).decode()
        if kind != 5:
            raise TypeError(f'Unsupported Lua type {kind}')
        pointer = self.call('lua_topointer', index)
        if pointer in ancestors:
            raise ValueError('Cyclic Lua table in contract data')
        assert self.call('lua_checkstack', 6)
        result = {}
        self.call('lua_pushnil')
        while self.call('lua_next', index):
            key = self.read(-2)
            result[key] = self.read(-1, ancestors | {pointer})
            self.call('lua_settop', -2)
        if result and set(result) == set(range(1, len(result) + 1)):
            return [result[position] for position in range(1, len(result) + 1)]
        return {str(key): value for key, value in result.items()}

    def push(self, value):
        assert self.call('lua_checkstack', 6)
        if value is None:
            self.call('lua_pushnil')
        elif isinstance(value, bool):
            self.call('lua_pushboolean', value)
        elif isinstance(value, int):
            self.call('lua_pushinteger', value)
        elif isinstance(value, float):
            self.call('lua_pushnumber', value)
        elif isinstance(value, str):
            raw = value.encode()
            self.call('lua_pushlstring', raw, len(raw))
        elif isinstance(value, list):
            self.call('lua_createtable', len(value), 0)
            for index, item in enumerate(value, 1):
                self.push(item)
                self.call('lua_rawseti', -2, index)
        elif isinstance(value, dict):
            self.call('lua_createtable', 0, len(value))
            for key, item in value.items():
                self.push(key)
                self.push(item)
                self.call('lua_rawset', -3)
        else:
            raise TypeError(type(value))

    def install_asset_bridge(self):
        def asset(action):
            def getter(_):
                try:
                    rel = self.read(1)
                    path = (ASSETS / rel).resolve()
                    assert path.is_relative_to(ASSETS) and path.suffix == '.json'
                    if action == 'exists':
                        self.push(path.is_file())
                    else:
                        self.dependencies.add(str(path.relative_to(ROOT)))
                        self.push(json.loads(path.read_bytes()))
                    return 1
                except Exception as error:
                    self.push(None)
                    self.push(str(error))
                    return 2
            self.callbacks.append(self.callback_type(getter))
            self.call('lua_pushcclosure', self.callbacks[-1], 0)
            self.call('lua_setglobal', ('audit_' + action).encode())

        asset('exists')
        asset('decode')
        self.run('''
            cjson={decode=function(path) return assert(audit_decode(path)) end}
            cache={Exists=function(_,path)return audit_exists(path)end,
              GetFile=function(_,path)return {ReadString=function()return path end,Close=function()end}end}
        ''')


@lru_cache(maxsize=None)
def file_stats(path):
    raw = path.read_bytes()
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}


def attrs(root):
    return {child.get('name'): child.get('value') for child in root.findall('attribute')}


@lru_cache(maxsize=None)
def mdl_groups(path):
    raw = path.read_bytes()
    if raw[:4] != b'UMD2':
        raise ValueError(f'{path.relative_to(ROOT)} has format {raw[:4]!r}')
    position = 4

    def parse(fmt):
        nonlocal position
        values = struct.unpack_from('<' + fmt, raw, position)
        position += struct.calcsize('<' + fmt)
        return values

    for _ in range(parse('I')[0]):
        count, elements = parse('2I')
        descriptors = parse(f'{elements}I')
        parse('2I')
        stride = sum((4, 4, 8, 12, 16, 4, 4)[element & 255] for element in descriptors)
        position += count * stride
    buffers = []
    for _ in range(parse('I')[0]):
        count, width = parse('2I')
        assert width in (2, 4)
        buffers.append(count)
        position += count * width
    geometries = []
    for _ in range(parse('I')[0]):
        palette = parse('I')[0]
        position += palette * 4
        levels = []
        for _ in range(parse('I')[0]):
            distance, primitive, vb, ib, start, count = parse('f5I')
            assert start + count <= buffers[ib]
            levels.append({'distance': distance, 'primitive': primitive, 'indexStart': start, 'indexCount': count})
        geometries.append(levels)
    return geometries


@lru_cache(maxsize=None)
def prefab_stats(rel):
    root = ET.parse(ASSETS / rel).getroot()
    rows = []

    def visit(node, parent):
        attributes = attrs(node)
        name = attributes.get('Name', '$') if parent else '$'
        row = {'name': name, 'parent': parent, 'attributes': attributes, 'models': []}
        for component in node.findall('component'):
            if component.get('type') not in ('StaticModel', 'AnimatedModel'):
                continue
            fields = attrs(component)
            path = fields['Model'].split(';')[1]
            data = {'path': path, 'attributes': fields, **file_stats(ASSETS / path)}
            data['geometries'] = mdl_groups(ASSETS / path)
            row['models'].append(data)
        rows.append(row)
        for child in node.findall('node'):
            visit(child, f'{parent}/{name}' if parent else name)

    visit(root, '')
    return {'path': rel, **file_stats(ASSETS / rel), 'nodes': rows}


def audit_assembly(profile):
    audit = {}
    path_names = {'near': 'prefab', 'far': 'lodPrefab', 'boundNear': 'boundPrefab', 'boundFar': 'boundLodPrefab'}
    for variant, assembly in profile['variants'].items():
        path = profile[path_names[variant]]
        result = {'path': path, 'rangesKeys': sorted(assembly['ranges']), 'mismatches': [], 'wholeModelRebases': []}
        for node in prefab_stats(path)['nodes']:
            for model in node['models']:
                name, stages = node['name'], len(profile['stages'])
                expected = assembly['ranges'].get(name)
                actual = model['geometries']
                temporary = bool(assembly.get('temporaryNodes', {}).get(name))
                if expected is None or len(expected) != len(actual):
                    result['mismatches'].append({'node': name, 'reason': 'geometry count'})
                    continue
                whole_stage = set()
                if not temporary:
                    for ranges in expected:
                        for counts in ranges:
                            live = [index for index, count in enumerate(counts, 1) if count]
                            if live and (live != list(range(live[0], stages + 1)) or
                                         any(counts[index - 1] != counts[-1] for index in live)):
                                whole_stage.add(None)
                            elif live:
                                whole_stage.add(live[0])
                for geometry, (ranges, levels) in enumerate(zip(expected, actual)):
                    if len(ranges) != len(levels):
                        result['mismatches'].append({'node': name, 'reason': 'LOD count', 'geometry': geometry})
                        continue
                    for lod, (counts, data) in enumerate(zip(ranges, levels)):
                        total = data['indexCount']
                        if len(whole_stage) == 1 and None not in whole_stage and counts[-1] != total:
                            result['wholeModelRebases'].append({'node': name, 'stage': next(iter(whole_stage)),
                                                                 'geometry': geometry, 'lod': lod,
                                                                 'profileIndexCount': counts[-1], 'actual': total})
                            continue
                        if len(counts) != stages or counts[-1] != (0 if temporary else total) or any(
                            count < 0 or count > total or count % 3 for count in counts
                        ):
                            result['mismatches'].append({'node': name, 'reason': 'index counts', 'geometry': geometry,
                                                        'lod': lod, 'end': counts[-1], 'actual': total,
                                                        'temporary': temporary})
        audit[variant] = result
    return audit


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=HERE / 'baseline-contracts.json')
    parser.add_argument('--kind', action='append')
    args = parser.parse_args()
    manifest = json.loads((HERE.parent / 'baseline.json').read_text())
    lua = Lua()
    scripts = ROOT / 'scripts'
    try:
        kinds = '{' + ','.join(json.dumps(kind) for kind in args.kind or []) + '}' if args.kind else 'nil'
        result = lua.run(f'package.path="{scripts}/?.lua;{scripts}/?/init.lua;"..package.path\nroofAuditKinds={kinds}\n' +
                         (HERE / 'contract_data.lua').read_text())
    finally:
        lua.call('lua_close')
    result['assetInputs'] = {path: file_stats(ROOT / path) for path in sorted(lua.dependencies)}
    result['publishedBaseline'] = manifest['publishedBaseline']
    result['scope'] = 'Original and effective Lua 5.4 contracts, local prefab XML and UMD2 draw ranges'
    for kind, data in result['buildings'].items():
        nav = data['navigation']
        for layer in nav['layers']:
            rows = layer.pop('rows')
            layer['rowsSha256'] = hashlib.sha256('\n'.join(rows).encode()).hexdigest()
            layer['gridDimensions'] = [len(rows), len(rows[0])]
        originals = manifest['buildings'].get(kind, {}).get('baselineFiles', {})
        if not originals:
            paths = {data['base']['prefab'], data['exterior']['model'], data['interior']['prefab']}
            originals = {'assets/' + path: file_stats(ASSETS / path) for path in paths}
        data['originalFiles'] = {
            path: {'expected': expected, 'actual': (actual := file_stats(ROOT / path)), 'matches': actual == expected}
            for path, expected in originals.items()
        }
        paths = {data['base']['prefab'], data['interior']['prefab']}
        paths.update(recipe['definition']['prefab'] for recipe in data['recipes'])
        paths.update(data['construction'][key] for key in ('prefab', 'lodPrefab', 'boundPrefab', 'boundLodPrefab')
                     if data['construction'].get(key))
        paths.update(path.removeprefix('assets/') for path in data['originalFiles'] if path.endswith('.xml'))
        data['prefabs'] = {rel: prefab_stats(rel) for rel in sorted(paths)}
        actual_exterior = data['exterior']['model']
        data['effectiveExterior'] = {'path': actual_exterior, **file_stats(ASSETS / actual_exterior),
                                     'geometries': mdl_groups(ASSETS / actual_exterior)}
        data['effectiveExterior']['doors'] = {
            name: {'path': path, **file_stats(ASSETS / path), 'geometries': mdl_groups(ASSETS / path)}
            for name, path in data['exterior']['doorModels'].items()
        }
        data['assemblyAudit'] = audit_assembly(data['construction'])
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
    for kind, data in result['buildings'].items():
        mismatch = sum(len(row['mismatches']) for row in data['assemblyAudit'].values())
        print(kind, [recipe['definition']['prefab'] for recipe in data['recipes']],
              data['exterior']['model'], len(data['construction']['stages']), f'{mismatch} range deviations')


if __name__ == '__main__':
    main()

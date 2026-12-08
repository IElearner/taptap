/* SPDX-License-Identifier: AGPL-3.0-only
 * Lua-only helper; no change to the exported C ABI or any arithmetic ordering.
 * Same double->float->double conversion as Lua54 string.pack('f') / unpack.
 */
#ifndef MK_FLOAT32_H
#define MK_FLOAT32_H
static int mk_float32(lua_State *L) {
    volatile float rounded = (float)luaL_checknumber(L, 1);
    lua_pushnumber(L, (lua_Number)rounded);
    return 1;
}
static void mk_install_float32(lua_State *L) {
    lua_pushcfunction(L, mk_float32);
    lua_setglobal(L, "__mk_float32");
}
#endif

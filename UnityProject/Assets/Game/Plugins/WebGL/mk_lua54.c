/* SPDX-License-Identifier: AGPL-3.0-only
 * Narrow C ABI around the unmodified, MIT-licensed Lua 5.4.8 interpreter.
 * No runtime code generation or managed reverse callbacks are required.
 */
#include <stddef.h>
#include "Lua54/lua.h"
#include "Lua54/lauxlib.h"
#include "Lua54/lualib.h"
#include "mk_presentation_binary.h"
#include "mk_float32.h"

#if defined(_WIN32)
#define MK_EXPORT __declspec(dllexport)
#else
#define MK_EXPORT __attribute__((visibility("default")))
#endif

MK_EXPORT lua_State *mk_lua_create(void) {
    lua_State *state = luaL_newstate();
    if (state) { luaL_openlibs(state); mk_install_float32(state); mk_install_presentation_binary(state); }
    return state;
}

MK_EXPORT void mk_lua_close(lua_State *state) {
    if (state) lua_close(state);
}

/* Output belongs to the VM stack, remains valid until its next call/close. */
MK_EXPORT int mk_lua_eval(lua_State *state, const char *source, size_t length,
                          const char **output, size_t *output_length) {
    if (!state || !source || !output || !output_length) return -1;
    lua_settop(state, 0);
    int result = luaL_loadbufferx(state, source, length, "@UnityAuthority", "t");
    if (!result) result = lua_pcall(state, 0, 1, 0);
    if (lua_isnil(state, -1)) { lua_pop(state, 1); lua_pushliteral(state, ""); }
    *output = lua_tolstring(state, -1, output_length);
    if (!*output) { *output = ""; *output_length = 0; }
    return result;
}

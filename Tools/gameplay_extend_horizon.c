/* SPDX-License-Identifier: AGPL-3.0-only
 * Debugger-only harness control. It never accesses an authority/world/actor.
 * Requires lawful OS debugger authorization; does not enable developer mode.
 * Every Lua stack push is balanced. Existing plain settings.limit is the only
 * persistent write, guarded by the exact experiment directory and old limit.
 */
#include <string.h>
#include <lua.h>
__attribute__((visibility("default")))
lua_Integer gameplay_extend_horizon(lua_State *L,const char *case_dir,lua_Integer expected,lua_Integer replacement){
    if(!L||!case_dir||replacement<=expected||replacement>10000000)return -1;
    int top=lua_gettop(L);lua_Debug frame;
    for(int level=0;level<64&&lua_getstack(L,level,&frame);++level){
        for(int index=1;index<256;++index){
            const char *name=lua_getlocal(L,&frame,index);if(!name)break;
            if(strcmp(name,"settings")==0&&lua_istable(L,-1)){
                lua_getfield(L,-1,"caseDir");const char *found=lua_tostring(L,-1);
                int matches=found&&strcmp(found,case_dir)==0;lua_pop(L,1);
                if(matches){
                    lua_getfield(L,-1,"limit");int integer=0;lua_Integer old=lua_tointegerx(L,-1,&integer);lua_pop(L,1);
                    if(!integer||old!=expected){lua_settop(L,top);return -2;}
                    lua_pushinteger(L,replacement);lua_setfield(L,-2,"limit");lua_settop(L,top);return old;
                }
            }
            lua_settop(L,top);
        }
    }
    lua_settop(L,top);return -3;
}

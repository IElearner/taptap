/* SPDX-License-Identifier: AGPL-3.0-only */
#include <stdio.h>
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
#include "gameplay_extend_horizon.c"
static int test(lua_State *L){
 int top=lua_gettop(L);
 if(gameplay_extend_horizon(L,"wrong",1500000,2500000)!=-3)return luaL_error(L,"wrong case accepted");
 if(lua_gettop(L)!=top)return luaL_error(L,"stack leaked on refusal");
 if(gameplay_extend_horizon(L,"owned fixture",1400000,2500000)!=-2)return luaL_error(L,"wrong old horizon accepted");
 if(lua_gettop(L)!=top)return luaL_error(L,"stack leaked on mismatch");
 if(gameplay_extend_horizon(L,"owned fixture",1500000,2500000)!=1500000)return luaL_error(L,"horizon not extended");
 if(lua_gettop(L)!=top)return luaL_error(L,"stack leaked after extension");
 return 0;
}
int main(void){
 lua_State *L=luaL_newstate();luaL_openlibs(L);lua_register(L,"test_extension",test);
 int result=luaL_dostring(L,"local settings={caseDir='owned fixture',limit=1500000};local authority={tick=1485920,people=300,death=0};test_extension();assert(settings.limit==2500000);assert(authority.tick==1485920 and authority.people==300 and authority.death==0)");
 if(result){fprintf(stderr,"%s\n",lua_tostring(L,-1));lua_close(L);return 1;}
 puts("{\"passed\":true,\"changedOnlyMatchedHarnessLimit\":true,\"wrongCaseAndOldLimitRejected\":true,\"luaStackBalanced\":true}");lua_close(L);return 0;
}

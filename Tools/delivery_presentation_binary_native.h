/* SPDX-License-Identifier: AGPL-3.0-only
 * MKP1 presentation encoder. Include after Lua headers; C99, native + WebGL.
 * All C allocations belong to a Lua 5.4 to-be-closed userdata, so Lua errors,
 * allocation failures, metamethod errors and normal return clean up immediately.
 */
#ifndef MK_PRESENTATION_BINARY_H
#define MK_PRESENTATION_BINARY_H
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#define MKPB_MT "MerchantKnights.PresentationBinary.Buffer.1"
#define MKPB_BYTES (64u*1024u*1024u)
#define MKPB_NODES (4u*1024u*1024u)
#define MKPB_STRING (8u*1024u*1024u)
#define MKPB_PAIRS (1024u*1024u)
typedef char mkpb_integer_must_be_64[(sizeof(lua_Integer)==8)?1:-1];
typedef char mkpb_number_must_be_64[(sizeof(lua_Number)==8)?1:-1];
typedef struct mkpb_Key {int kind;lua_Integer integer;const char *text;size_t length;} mkpb_Key;
typedef struct mkpb_Block {struct mkpb_Block *next;mkpb_Key *keys;size_t count,capacity;} mkpb_Block;
typedef struct mkpb_Context {
 unsigned char *data;size_t length,capacity,nodes,pending;
 size_t max_bytes,max_nodes,max_string,max_pairs;int max_depth,active_count;
 const void *active[100];mkpb_Block *blocks;
} mkpb_Context;
#ifdef MKPB_TEST_STATS
static size_t mkpb_live_allocations=0;static long mkpb_fail_after=-1;
static void *mkpb_alloc(void *old,size_t size){void *p;if(mkpb_fail_after==0)return NULL;if(mkpb_fail_after>0)--mkpb_fail_after;p=realloc(old,size);if(p&&!old)++mkpb_live_allocations;return p;}
static void mkpb_free(void *p){if(p){--mkpb_live_allocations;free(p);}}
static int mkpb_stats(lua_State *L){lua_pushinteger(L,(lua_Integer)mkpb_live_allocations);return 1;}
static int mkpb_fail(lua_State *L){mkpb_fail_after=(long)luaL_checkinteger(L,1);return 0;}
#else
static void *mkpb_alloc(void *old,size_t size){return realloc(old,size);}
static void mkpb_free(void *p){free(p);}
#endif
static void mkpb_release_block(mkpb_Block *b){mkpb_free(b->keys);mkpb_free(b);}
static int mkpb_cleanup(lua_State *L){
 mkpb_Context *c=(mkpb_Context*)lua_touserdata(L,1);mkpb_Block *b,*next;
 if(!c||lua_rawlen(L,1)!=sizeof(*c))return 0;
 for(b=c->blocks;b;b=next){next=b->next;mkpb_release_block(b);}c->blocks=NULL;
 mkpb_free(c->data);c->data=NULL;c->length=c->capacity=0;return 0;
}
static int mkpb_error(lua_State *L,const char *message){return luaL_error(L,"Presentation binary: %s",message);}
static void mkpb_append(lua_State *L,mkpb_Context *c,const void *bytes,size_t count){
 size_t required,capacity;void *p;
 if(count>c->max_bytes-c->length){mkpb_error(L,"size limit");return;}
 required=c->length+count;
 if(required>c->capacity){
  capacity=c->capacity?c->capacity:256;
  while(capacity<required)capacity=capacity>c->max_bytes/2?c->max_bytes:capacity*2;
  p=mkpb_alloc(c->data,capacity);if(!p){mkpb_error(L,"allocation failed");return;}c->data=(unsigned char*)p;c->capacity=capacity;
 }
 if(count)memcpy(c->data+c->length,bytes,count);c->length=required;
}
static void mkpb_byte(lua_State *L,mkpb_Context *c,unsigned char b){mkpb_append(L,c,&b,1);}
static void mkpb_u32(lua_State *L,mkpb_Context *c,uint32_t n){unsigned char b[4];int i;for(i=0;i<4;i++)b[i]=(unsigned char)(n>>(8*i));mkpb_append(L,c,b,4);}
static void mkpb_u64(lua_State *L,mkpb_Context *c,uint64_t n){unsigned char b[8];int i;for(i=0;i<8;i++)b[i]=(unsigned char)(n>>(8*i));mkpb_append(L,c,b,8);}
static int mkpb_utf8(const unsigned char *s,size_t n){
 size_t i=0;unsigned a,b;int tail,j;
 while(i<n){a=s[i++];if(a<128)continue;
  if(a>=0xc2&&a<=0xdf)tail=1;else if(a>=0xe0&&a<=0xef)tail=2;else if(a>=0xf0&&a<=0xf4)tail=3;else return 0;
  if((size_t)tail>n-i)return 0;b=s[i];
  if((a==0xe0&&b<0xa0)||(a==0xed&&b>=0xa0)||(a==0xf0&&b<0x90)||(a==0xf4&&b>=0x90))return 0;
  for(j=0;j<tail;j++)if((s[i++]&0xc0)!=0x80)return 0;
 }return 1;
}
static void mkpb_string(lua_State *L,mkpb_Context *c,const char *s,size_t n){
 if(n>c->max_string||!mkpb_utf8((const unsigned char*)s,n)){mkpb_error(L,"invalid UTF8 or string limit");return;}
 mkpb_byte(L,c,5);mkpb_u32(L,c,(uint32_t)n);mkpb_append(L,c,s,n);
}
static void mkpb_node(lua_State *L,mkpb_Context *c,int depth){
 if(depth>=c->max_depth||++c->nodes>c->max_nodes){mkpb_error(L,"complexity limit");return;}
}
static void mkpb_add_key(lua_State *L,mkpb_Context *c,mkpb_Block *b,int index){
 size_t capacity;mkpb_Key *p,*key;int type=lua_type(L,index);
 if(b->count>=c->max_pairs||c->nodes+c->pending+2>c->max_nodes){mkpb_error(L,"table pair or node limit");return;}
 if(type!=LUA_TSTRING&&!(type==LUA_TNUMBER&&lua_isinteger(L,index))){mkpb_error(L,"invalid table key");return;}
 if(b->count==b->capacity){
  capacity=b->capacity?b->capacity*2:16;if(capacity>c->max_pairs)capacity=c->max_pairs;
  if(capacity>SIZE_MAX/sizeof(*p)){mkpb_error(L,"key allocation overflow");return;}
  p=(mkpb_Key*)mkpb_alloc(b->keys,capacity*sizeof(*p));if(!p){mkpb_error(L,"key allocation failed");return;}b->keys=p;b->capacity=capacity;
 }
 key=&b->keys[b->count++];memset(key,0,sizeof(*key));c->pending+=2;
 if(type==LUA_TNUMBER){key->kind=3;key->integer=lua_tointeger(L,index);}else{key->kind=5;key->text=lua_tolstring(L,index,&key->length);if(key->length>c->max_string){mkpb_error(L,"key string limit");return;}}
}
static int mkpb_compare(const void *a,const void *b){
 const mkpb_Key *x=(const mkpb_Key*)a,*y=(const mkpb_Key*)b;size_t n;int cmp;
 if(x->kind!=y->kind)return x->kind<y->kind?-1:1;
 if(x->kind==3)return x->integer<y->integer?-1:x->integer>y->integer?1:0;
 n=x->length<y->length?x->length:y->length;cmp=memcmp(x->text,y->text,n);if(cmp)return cmp;
 return x->length<y->length?-1:x->length>y->length?1:0;
}
static void mkpb_collect(lua_State *L,mkpb_Context *c,mkpb_Block *b,int index){
 int custom,anchor,iter,state,var;
 custom=luaL_getmetafield(L,index,"__pairs")!=LUA_TNIL;if(custom)lua_pop(L,1);
 lua_getglobal(L,"pairs");lua_pushvalue(L,lua_upvalueindex(1));if(!lua_rawequal(L,-1,-2))custom=1;lua_pop(L,2);
 if(!custom){lua_pushnil(L);while(lua_next(L,index)){mkpb_add_key(L,c,b,-2);lua_pop(L,1);}return;}
 /* Preserve custom pairs semantics too; anchor transient string keys in Lua. */
 lua_newtable(L);anchor=lua_gettop(L);lua_getglobal(L,"pairs");lua_pushvalue(L,index);lua_call(L,1,3);
 iter=lua_gettop(L)-2;state=iter+1;var=iter+2;
 for(;;){
  lua_pushvalue(L,iter);lua_pushvalue(L,state);lua_pushvalue(L,var);lua_call(L,2,2);lua_pop(L,1);
  if(lua_isnil(L,-1)){lua_pop(L,1);break;}
  mkpb_add_key(L,c,b,-1);lua_pushvalue(L,-1);lua_rawseti(L,anchor,(lua_Integer)b->count);lua_replace(L,var);
 }
 lua_settop(L,anchor);
}
static void mkpb_value(lua_State *L,mkpb_Context *c,int index,int depth){
 int type,top,i;size_t n,k;const char *s;const void *identity;lua_Number number;uint64_t bits;mkpb_Block *block;mkpb_Key *key;
 index=lua_absindex(L,index);mkpb_node(L,c,depth);luaL_checkstack(L,8,"presentation stack limit");type=lua_type(L,index);
 if(type==LUA_TNIL){mkpb_byte(L,c,0);return;}if(type==LUA_TBOOLEAN){mkpb_byte(L,c,lua_toboolean(L,index)?2:1);return;}
 if(type==LUA_TNUMBER){
  if(lua_isinteger(L,index)){mkpb_byte(L,c,3);mkpb_u64(L,c,(uint64_t)lua_tointeger(L,index));return;}
  number=lua_tonumber(L,index);memcpy(&bits,&number,8);if((bits&UINT64_C(0x7ff0000000000000))==UINT64_C(0x7ff0000000000000)){mkpb_error(L,"nonfinite number");return;}
  mkpb_byte(L,c,4);mkpb_u64(L,c,bits);return;
 }
 if(type==LUA_TSTRING){s=lua_tolstring(L,index,&n);mkpb_string(L,c,s,n);return;}
 if(type!=LUA_TTABLE){mkpb_error(L,"unsupported value type");return;}
 identity=lua_topointer(L,index);for(i=0;i<c->active_count;i++)if(c->active[i]==identity){mkpb_error(L,"cyclic table");return;}
 if(c->active_count>=100){mkpb_error(L,"active table limit");return;}c->active[c->active_count++]=identity;top=lua_gettop(L);
 block=(mkpb_Block*)mkpb_alloc(NULL,sizeof(*block));if(!block){mkpb_error(L,"key block allocation failed");return;}memset(block,0,sizeof(*block));block->next=c->blocks;c->blocks=block;
 mkpb_collect(L,c,block,index);if(block->count>1)qsort(block->keys,block->count,sizeof(*block->keys),mkpb_compare);
 mkpb_byte(L,c,6);mkpb_u32(L,c,(uint32_t)block->count);
 for(k=0;k<block->count;k++){
  key=&block->keys[k];if(k&&mkpb_compare(key-1,key)==0){mkpb_error(L,"duplicate key");return;}
  --c->pending;mkpb_node(L,c,depth+1);
  if(key->kind==3){mkpb_byte(L,c,3);mkpb_u64(L,c,(uint64_t)key->integer);lua_pushinteger(L,key->integer);}else{mkpb_string(L,c,key->text,key->length);lua_pushlstring(L,key->text,key->length);}
  lua_gettable(L,index);--c->pending;mkpb_value(L,c,-1,depth+1);lua_pop(L,1);
 }
 c->blocks=block->next;mkpb_release_block(block);--c->active_count;lua_settop(L,top);
}
static size_t mkpb_option(lua_State *L,int options,const char *name,size_t fallback){
 lua_Integer value;
 if(lua_isnoneornil(L,options)||(lua_isboolean(L,options)&&!lua_toboolean(L,options)))return fallback;
 lua_getfield(L,options,name);if(lua_isnil(L,-1)||(lua_isboolean(L,-1)&&!lua_toboolean(L,-1))){lua_pop(L,1);return fallback;}
 if(!lua_isinteger(L,-1)){mkpb_error(L,"limit must be integer");return 0;}value=lua_tointeger(L,-1);lua_pop(L,1);
 if(value<=0||(uint64_t)value>fallback){mkpb_error(L,"invalid limit");return 0;}return(size_t)value;
}
static int mkpb_encode(lua_State *L){
 mkpb_Context *c;int slot,i;uint32_t payload;
 if(lua_gettop(L)==0)lua_pushnil(L);
 /* Parse options before pushing context: missing arg2 must stay NONE. */
 {size_t bytes=mkpb_option(L,2,"maxBytes",MKPB_BYTES),nodes=mkpb_option(L,2,"maxNodes",MKPB_NODES),strings=mkpb_option(L,2,"maxStringBytes",MKPB_STRING),pairs=mkpb_option(L,2,"maxPairs",MKPB_PAIRS);int depth=(int)mkpb_option(L,2,"maxDepth",100);
  if(bytes<9)return mkpb_error(L,"invalid byte limit");
  c=(mkpb_Context*)lua_newuserdatauv(L,sizeof(*c),0);memset(c,0,sizeof(*c));slot=lua_gettop(L);luaL_getmetatable(L,MKPB_MT);lua_setmetatable(L,slot);lua_toclose(L,slot);
  c->max_bytes=bytes;c->max_nodes=nodes;c->max_string=strings;c->max_pairs=pairs;c->max_depth=depth;
 }
 mkpb_append(L,c,"MKP1\0\0\0\0",8);mkpb_value(L,c,1,0);payload=(uint32_t)(c->length-8);for(i=0;i<4;i++)c->data[4+i]=(unsigned char)(payload>>(8*i));
 lua_pushlstring(L,(const char*)c->data,c->length);lua_closeslot(L,slot);return 1;
}
static void mk_install_presentation_binary(lua_State *L){
 if(luaL_newmetatable(L,MKPB_MT)){lua_pushcfunction(L,mkpb_cleanup);lua_setfield(L,-2,"__gc");lua_pushcfunction(L,mkpb_cleanup);lua_setfield(L,-2,"__close");}lua_pop(L,1);
 lua_getglobal(L,"pairs");lua_pushcclosure(L,mkpb_encode,1);lua_setglobal(L,"__mk_binary_encode");
#ifdef MKPB_TEST_STATS
 lua_pushcfunction(L,mkpb_stats);lua_setglobal(L,"__mk_binary_stats");lua_pushcfunction(L,mkpb_fail);lua_setglobal(L,"__mk_binary_fail_after");
#endif
}
#endif

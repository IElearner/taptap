#!/usr/bin/env python3
"""Compile unmodified controller methods from the archived MIT original, compare Lua.
Only resource/node containers are replaced by a tiny headless test host. No Unity.
"""
import random,shutil,struct,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
REF=ROOT/'ArtSource/EngineBuiltins/Urho3D-1.7.1/AnimationReference'
def block(text,start):
 at=text.index(start);left=text.index('{',at);depth=1;i=left+1
 while depth:
  if text[i]=='{':depth+=1
  elif text[i]=='}':depth-=1
  i+=1
 return text[at:i]
source=(REF/'AnimationController.cpp').read_text();header=(REF/'AnimationController.h').read_text()
methods='\n'.join(block(source,start)for start in ['void AnimationController::Update(', 'bool AnimationController::Play(', 'bool AnimationController::PlayExclusive(', 'bool AnimationController::Stop(', 'void AnimationController::StopAll(', 'bool AnimationController::FadeOthers(', 'bool AnimationController::SetTime(', 'bool AnimationController::SetSpeed('])
control=block(header,'struct URHO3D_API AnimationControl').replace('URHO3D_API ','')+';'
sort_source=(REF/'Sort.h').read_text();sort_code=sort_source[sort_source.index('static const int QUICKSORT_THRESHOLD'):sort_source.rindex('}')]
pre=r'''
#include <algorithm>
#include <climits>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <iostream>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>
using String=std::string;using StringHash=std::string;
const unsigned M_MAX_UNSIGNED=UINT_MAX;const float COMMAND_STAY_TIME=.25f;
template<class T>T Min(T a,T b){return std::min(a,b);}template<class T>T Max(T a,T b){return std::max(a,b);}template<class T>T Clamp(T a,T l,T h){return std::max(l,std::min(a,h));}
template<class T>using SharedPtr=std::shared_ptr<T>;
template<class T>using RandomAccessIterator=T*;
template<class T>void Swap(T&a,T&b){std::swap(a,b);}
template<class T>struct Vector:std::vector<T>{using Iterator=typename std::vector<T>::iterator;unsigned Size(){return this->size();}void Push(const T&v){this->push_back(v);}void Erase(unsigned i){this->erase(this->begin()+i);}Iterator Begin(){return this->begin();}Iterator End(){return this->end();}};
struct Animation{String name;const String&GetName(){return name;}const String&GetNameHash(){return name;}};
struct ResourceCache{std::unordered_map<String,Animation>files;template<class T>T*GetResource(const String&name){return &files.emplace(name,Animation{name}).first->second;}};
struct AnimationState{Animation*animation;bool*dirty;float weight=0,time=0;unsigned char layer=0;bool loop=false;float GetWeight(){return weight;}void SetWeight(float w){weight=w;}float GetTime(){return time;}float GetLength(){return 2;}bool IsLooped(){return loop;}void SetLooped(bool v){loop=v;}void SetTime(float t){time=t;}void AddTime(float t){time+=t;}void Apply(){}unsigned char GetLayer(){return layer;}void SetLayer(unsigned char v){if(v!=layer){layer=v;*dirty=true;}}};
'''
cls=r'''
class AnimationController{public:
 Vector<AnimationControl>animations_;Vector<SharedPtr<AnimationState>>nodeAnimationStates_;ResourceCache cache;std::unordered_map<String,std::unique_ptr<AnimationState>>states;std::vector<AnimationState*>order;bool dirty=false;
 template<class T>T*GetSubsystem(){return &cache;}void MarkNetworkUpdate(){}
 AnimationState*GetAnimationState(const StringHash&name){auto i=states.find(name);return i==states.end()?nullptr:i->second.get();}
 AnimationState*AddAnimationState(Animation*a){auto p=std::make_unique<AnimationState>();p->animation=a;p->dirty=&dirty;auto raw=p.get();states[a->name]=std::move(p);order.push_back(raw);dirty=true;return raw;}
 void RemoveAnimationState(AnimationState*s){auto name=s->animation->name;order.erase(std::find(order.begin(),order.end(),s));states.erase(name);}
 void FindAnimation(const String&name,unsigned&index,AnimationState*&s){index=M_MAX_UNSIGNED;for(unsigned i=0;i<animations_.size();i++)if(animations_[i].name_==name){index=i;break;}s=GetAnimationState(name);}
 void Update(float);bool Play(const String&,unsigned char,bool,float);bool PlayExclusive(const String&,unsigned char,bool,float);bool Stop(const String&,float);void StopAll(float);bool FadeOthers(const String&,float,float);bool SetTime(const String&,float);bool SetSpeed(const String&,float);
};
'''
main=r'''
int main(){AnimationController c;std::string op,file;float value;int layer,visible;long long token=-1,last=-2;while(std::cin>>op){if(op=="P"){std::cin>>file>>layer>>value;c.PlayExclusive(file,layer,true,value);}else if(op=="T"){std::cin>>file>>value;c.SetTime(file,value);}else if(op=="V"){std::cin>>file>>value;c.SetSpeed(file,value);}else if(op=="S"){std::cin>>file>>value;c.Stop(file,value);}else if(op=="A"){std::cin>>value;c.StopAll(value);}else if(op=="U"){std::cin>>value>>visible>>token;if(token!=last){last=token;if(visible)c.Update(value);}}else if(op=="O"){if(c.dirty){Sort(c.order.data(),c.order.data()+c.order.size(),[](AnimationState*a,AnimationState*b){return a->layer<b->layer;});c.dirty=false;}uint32_t n=c.order.size();fwrite(&n,4,1,stdout);for(auto*s:c.order){uint32_t len=s->animation->name.size(),layer=s->layer;fwrite(&len,4,1,stdout);fwrite(s->animation->name.data(),1,len,stdout);fwrite(&s->time,4,1,stdout);fwrite(&s->weight,4,1,stdout);fwrite(&layer,4,1,stdout);}}}}
'''
lua=r'''
local M=assert(loadfile('Tools/original_pose_transition.lua'))();M.Configure({Reference=function(_,name)return{name=name,length=2}end});local a={layers={},visible=true};local c={};a.controller=c
function c:PlayExclusive(file,layer)a.layers[layer]={file=file,excluded={}};return true end;function c:SetTime()end;function c:SetSpeed()end;function c:Stop()end;function c:StopAll()a.layers={}end;M.Wrap(a)
for line in io.lines()do local t={};for x in line:gmatch('%S+')do t[#t+1]=x end;local op=t[1]
if op=='P'then c:PlayExclusive(t[2],tonumber(t[3]),true,tonumber(t[4]))elseif op=='T'then c:SetTime(t[2],tonumber(t[3]))elseif op=='V'then c:SetSpeed(t[2],tonumber(t[3]))elseif op=='S'then c:Stop(t[2],tonumber(t[3]))elseif op=='A'then c:StopAll(tonumber(t[2]))elseif op=='U'then a.visible=t[3]=='1';M.Update(a,tonumber(t[2]),tonumber(t[4]))elseif op=='O'then local rows=M.Layers(a);io.write(string.pack('<I4',#rows));for _,row in ipairs(rows)do io.write(string.pack('<s4ffI4',row.file,row.time,row.weight,row.layer))end end end
'''
commands=['P sit 0 0','V sit 0','T sit 1.7','U 0 1 0','O','P meal 0 .12','V meal 0','T meal .3','U .03 1 1','O','P sit 0 .12','V sit 0','U .03 1 2','O','S sit .07','U .035 0 3','O','U .035 1 4','O','U .035 1 4','O','U .035 1 5','O','A 0','U 0 1 6','O']
r=random.Random(171);token=100
for step in range(120):
 # Keep all old states until the source Update removes them. This includes native
 # quicksort's >16 equal-layer case and same-file replay while fading out.
 file='clip'+str(r.randrange(24));layer=r.randrange(4);fade=r.choice([0,.07,.12,1])
 commands += [f'P {file} {layer} {fade}',f'V {file} 0',f'T {file} {r.uniform(-1,4)}']
 if step%7==0:commands += [f'S {file} .07']
 token+=1;commands += [f'U {r.choice([0,.001,.016,.03,.12])} {0 if step%13==0 else 1} {token}','O']
 # Burst states force native Sort.h's quicksort path.
 if step==50:
  for n in range(40):commands += [f'P burst{n} {n%4} 1',f'V burst{n} 0']
  commands += ['O']
payload=('\n'.join(commands)+'\n').encode()
with tempfile.TemporaryDirectory(prefix='mk-source-controller-')as d:
 cpp=Path(d)/'oracle.cpp';cpp.write_text(pre+'\n'+control+'\n'+sort_code+'\n'+cls+'\n'+methods+'\n'+main)
 binary=Path(d)/'oracle';subprocess.run([shutil.which('clang++')or'c++','-std=c++17','-ffp-contract=off',str(cpp),'-o',str(binary)],check=True)
 native=subprocess.check_output([str(binary)],input=payload)
 actual=subprocess.check_output([str(ROOT.parent/'Toolchain/bin/lua'),'-e',lua],input=payload,cwd=ROOT)
 assert native==actual,'Native source controller/order binary mismatch'
 print('Original Urho controller native oracle PASS:',len(commands),'commands;',commands.count('O'),'snapshots; float32 weights/time/order byte-identical including >16-state sort, replay, pause, frame guard')

// SPDX-License-Identifier: AGPL-3.0-only
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Runtime
{
    // Draw only the rectangles emitted by the unchanged game.Minimap.Render.
    internal sealed class TownMinimapView
    {
        private readonly LuaFrontend host;
        private VisualElement element;
        public TownMinimapView(LuaFrontend value){host=value;}
        public void Refresh(VisualElement root)
        {
            var next=root.Q<VisualElement>("world-minimap");
            if(next!=element){if(element!=null)element.generateVisualContent-=Draw;element=next;if(element!=null)element.generateVisualContent+=Draw;}
            element?.MarkDirtyRepaint();
        }
        private void Draw(MeshGenerationContext context)
        {
            var data=host.TownMinimap();var rects=new List<Rect>();var colors=new List<Color32>();
            var clip=new Rect(7,7,Mathf.Max(0,element.layout.width-14),Mathf.Max(0,element.layout.height-14));
            void Add(float x,float y,float w,float h,Color32 color)
            {
                float left=Mathf.Max(clip.xMin,x),top=Mathf.Max(clip.yMin,y),right=Mathf.Min(clip.xMax,x+w),bottom=Mathf.Min(clip.yMax,y+h);
                if(right<=left||bottom<=top)return;rects.Add(Rect.MinMaxRect(left,top,right,bottom));colors.Add(color);
            }
            foreach(LuaTable row in data.Table("rows").Values)
            {
                float x=TownValues.Number(row.Get("x")),y=TownValues.Number(row.Get("y")),w=TownValues.Number(row.Get("w")),h=TownValues.Number(row.Get("h"));
                var c=row.Table("color");var color=new Color32((byte)TownValues.Number(c[1L]),(byte)TownValues.Number(c[2L]),(byte)TownValues.Number(c[3L]),(byte)TownValues.Number(c[4L]));
                if(row.Get("stroke")is object stroke){float t=TownValues.Number(stroke);Add(x-t*.5f,y-t*.5f,w+t,t,color);Add(x-t*.5f,y+h-t*.5f,w+t,t,color);Add(x-t*.5f,y+t*.5f,t,h-t,color);Add(x+w-t*.5f,y+t*.5f,t,h-t,color);}
                else Add(x,y,w,h,color);
            }
            if(rects.Count==0)return;var mesh=context.Allocate(rects.Count*4,rects.Count*6);
            for(int i=0;i<rects.Count;i++)
            {
                var r=rects[i];var c=colors[i];ushort at=(ushort)(i*4);
                mesh.SetNextVertex(new Vertex{position=new Vector3(r.xMin,r.yMin,Vertex.nearZ),tint=c});mesh.SetNextVertex(new Vertex{position=new Vector3(r.xMax,r.yMin,Vertex.nearZ),tint=c});
                mesh.SetNextVertex(new Vertex{position=new Vector3(r.xMax,r.yMax,Vertex.nearZ),tint=c});mesh.SetNextVertex(new Vertex{position=new Vector3(r.xMin,r.yMax,Vertex.nearZ),tint=c});
                mesh.SetNextIndex(at);mesh.SetNextIndex((ushort)(at+1));mesh.SetNextIndex((ushort)(at+2));mesh.SetNextIndex(at);mesh.SetNextIndex((ushort)(at+2));mesh.SetNextIndex((ushort)(at+3));
            }
        }
    }
}

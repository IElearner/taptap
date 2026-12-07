// SPDX-License-Identifier: AGPL-3.0-only
using System;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Runtime
{
    public sealed class OriginalFrontendView:MonoBehaviour
    {
        public event Action<LuaTable> ActionRequested;
        public string Failure{get;private set;}
        public float PixelRatio=1;
        private LuaFrontend frontend;private OriginalWidgetTree tree;private UIDocument document;private PanelSettings panel;
        private int width,height;private bool dirty;private LuaTable state;private bool ownsPanel;
        public void Initialize(ISaveFiles files=null)
        {
            if(frontend!=null)return;
            document=GetComponent<UIDocument>()??gameObject.AddComponent<UIDocument>();panel=document.panelSettings;
            if(!panel){panel=ScriptableObject.CreateInstance<PanelSettings>();panel.scaleMode=PanelScaleMode.ConstantPixelSize;document.panelSettings=panel;ownsPanel=true;}
            frontend=new LuaFrontend(Resources.Load<TextAsset>("LegacyAuthority.lua").text,Resources.Load<TextAsset>("LegacyFrontend.lua").text,new GenerationSaveStore(files??new DiskSaveFiles(Application.persistentDataPath)));
            tree=new OriginalWidgetTree(document.rootVisualElement,new OriginalUiAssets(),Dispatch);
            width=Mathf.Max(1,Screen.width);height=Mathf.Max(1,Screen.height);Apply(frontend.Start(width,height,PixelRatio));
        }
        private void Start(){if(frontend==null)try{Initialize();}catch(Exception error){Fail(error);}}
        private void Dispatch(long uid,string kind,string value)
        {
            try{Apply(frontend.Event(uid,kind,value));}catch(Exception error){Fail(error);}
        }
        private void Apply(LuaTable value)
        {
            state=value;panel.scale=TownValues.Number(value.Get("scale"));tree.Render(value.Table("root"));dirty=true;
            foreach(LuaTable action in value.Table("actions").Values)ActionRequested?.Invoke(action);
        }
        private void Update()
        {
            if(frontend==null||Failure!=null)return;
            try
            {
                if(width!=Screen.width||height!=Screen.height){width=Screen.width;height=Screen.height;Apply(frontend.Resize(width,height,PixelRatio));}
                if(Input.GetKeyDown(KeyCode.Escape))Apply(frontend.Back());
                if(dirty)
                {
                    dirty=false;var previous=state.Table("root");var next=frontend.Layout(tree.Layout());
                    if(!ExactSaveCodec.Exact(previous,next.Table("root")))Apply(next);
                }
            }
            catch(Exception error){Fail(error);}
        }
        public void Restart(){frontend?.Dispose();frontend=null;Failure=null;Initialize();Show();}
        public void Show(){enabled=true;if(document)document.rootVisualElement.style.display=DisplayStyle.Flex;}
        public void Hide(){enabled=false;if(document)document.rootVisualElement.style.display=DisplayStyle.None;}
        private void Fail(Exception error){Failure=error.ToString();Debug.LogException(error);enabled=false;}
        private void OnDestroy(){frontend?.Dispose();frontend=null;if(ownsPanel&&panel)Destroy(panel);}
    }
}

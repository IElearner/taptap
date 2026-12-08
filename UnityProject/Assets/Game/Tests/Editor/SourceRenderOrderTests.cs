// SPDX-License-Identifier: AGPL-3.0-only
using System.IO;
using System.Xml.Linq;
using MerchantKnights.Editor;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class SourceRenderOrderTests
 {
  [TestCase(null,3128)][TestCase("0",3000)][TestCase("1",3001)][TestCase("128",3128)][TestCase("255",3255)]
  public void FrozenUnsignedMaterialOrderPreservesExplicitAndDefaultPriority(string value,int expected)
  {
   var material=new Material(Shader.Find("MerchantKnights/ValleyRain"));
   try
   {
    material.renderQueue=3000;
    var xml=new XElement("material");if(value!=null)xml.Add(new XElement("renderorder",new XAttribute("value",value)));
    UrhoXmlAssets.ApplyTransparentOrder(material,xml);Assert.That(material.renderQueue,Is.EqualTo(expected));
   }
   finally{Object.DestroyImmediate(material);}
  }
  [Test]public void RealConvertedTurfRoadAndRainKeepOriginalDrawingPriority()
  {
   var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,"Assets/Game/Calibration/RenderOrderRegression");
   var road=converter.Material("scheme1/environment/kam-road/StoneSurface.xml");
   var turf=converter.Material("river-meadow-v2/MeadowTurf.xml");
   Assert.That(road.renderQueue,Is.EqualTo(3128));Assert.That(turf.renderQueue,Is.EqualTo(3001));
   Assert.That(road.GetTexture("_WeatheredSetts"),Is.Not.Null);
   PrepareNightCatalog.Run();var rain=AssetDatabase.LoadAssetAtPath<Material>(PrepareNightCatalog.Root+"/ValleyRain.mat");
   Assert.That(rain.renderQueue,Is.EqualTo(3128));Assert.That(rain.renderQueue,Is.GreaterThan(turf.renderQueue));
  }
  [Test]public void ExistingWrongSerializedRoadPriorityIsCorrectedOnReimport()
  {
   const string output="Assets/Game/Calibration/RenderOrderRegression";const string source="scheme1/environment/kam-road/StoneSurface.xml";
   var old=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,output).Material(source);old.renderQueue=3000;EditorUtility.SetDirty(old);AssetDatabase.SaveAssets();
   var reimported=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,output).Material(source);Assert.That(AssetDatabase.GetAssetPath(reimported),Is.EqualTo(output+"/scheme1/environment/kam-road/StoneSurface.mat"));Assert.That(reimported.renderQueue,Is.EqualTo(3128));
  }
 }
}

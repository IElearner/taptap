// SPDX-License-Identifier: AGPL-3.0-only
using System;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public static class TownValues
    {
        public static float Number(object value)=>Convert.ToSingle(value,System.Globalization.CultureInfo.InvariantCulture);
        public static Vector3 Vector(LuaTable value)=>new Vector3(Number(value[1L]),Number(value[2L]),Number(value[3L]));
        public static float Heading(LuaTable row)
        {
            if(row.Get("nativeYaw")!=null)return Number(row.Get("nativeYaw"));
            switch(row.Get("direction")as string){case "SE":return 45;case "E":return 90;case "NE":return 135;case "N":return 180;case "NW":return 225;case "W":return 270;case "SW":return 315;default:return 0;}
        }
    }
}

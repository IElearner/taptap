-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('Tools/spatial_math.lua'))()
local function near(a,b)assert(math.abs(a-b)<.000003,tostring(a)..' != '..b)end
near(Vector3(3,4,0).length,5);near(Vector3(3,4,0).normalized.x,.6)
near(Vector3().normalized.length,0)
for _,pair in ipairs({{{0,0,1},{1,0,0}},{{1,0,0},{-1,0,0}},{{0,0,1},{0,0,-1}},{{2,4,1},{-3,2,6}},{{0,1,0},{0,1,0}}})do
 local a,b=Vector3(table.unpack(pair[1])),Vector3(table.unpack(pair[2]))
 local rotated=Quaternion(a,b)*a.normalized;local expected=b.normalized
 near(rotated.x,expected.x);near(rotated.y,expected.y);near(rotated.z,expected.z)
end
-- Preserve the existing source WXYZ and ZXY Euler overloads.
local q=Quaternion(1,0,0,0);near(q.w,1);near(q.x,0)
local a=Quaternion(0,90,0)*Vector3.FORWARD;near(a.x,1);near(a.z,0)
print('Original Urho mounted math PASS: length/normalized, rotation-to parallel/opposite/general, unchanged WXYZ/Euler')

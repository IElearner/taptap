-- Art roles are building-specific. Training and simulation roles keep their established IDs.
local jobs={
 htVineyard={'utFarmer','utVintner'},htMill={'utBaker','utMiller'},
 htTannery={'utButcher','utTanner'},htSaltWell={'utSaltWorker','utBrineDrawer'},
 htSchool={'utRecruit','utWorksClerk'},htTownHall={'utRecruit','utTownOfficer'},
}
local M={jobs=jobs}
function M.For(role,building)
 local job=jobs[building]
 if job and job[1]==role then return job[2] end
 return role
end
return M

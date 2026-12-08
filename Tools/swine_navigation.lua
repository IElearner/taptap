-- User-authorized display navigation improvement; original rules unchanged.
local Base=require('Tools.swine_navigation_base')
local factory=require('Tools.swine_navigation_factory')
return factory(Base,require('Tools.swine_cooperative_data'))

-- Keep the original feeding phases and move the displayed pig away from the worker.
local contact=require('Tools.swine_contact')
return require('Tools.swine_worker_contact_factory')(contact)

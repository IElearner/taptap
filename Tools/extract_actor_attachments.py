"""Frozen attachment decisions; bow geometry is handled once after real bones."""
def military_selection(source):
 start="    if s.military then\n        for index,weapon in ipairs(d.equipment or {}) do\n"
 assert source.count(start)==1,'Frozen military attachment entry changed'
 block=start+source.split(start,1)[1].split("    local field=s.mode=='work' and fieldAction(s)",1)[0]
 bow="                if weapon.prop=='bow' and not a.bowString then\n"
 assert block.count(bow)==1
 a=block.index(bow);end='\n                end';b=block.index(end,a)+len(end)
 return block[:a]+block[b:]
def build(source,prefix):
 body=source.split("    local field=s.mode=='work' and fieldAction(s)",1)[1].split('\nend\nfunction M.Attach',1)[0]
 rest="    if (s.mode=='rest' or s.mode=='restStart')"+source.split("    if (s.mode=='rest' or s.mode=='restStart')",1)[1].split('    if a.horse and a.horse.controller then',1)[0]
 return prefix+rest+military_selection(source)+"    local field=s.mode=='work' and fieldAction(s)"+body+"\n return a.recordedAttachments\nend\n"

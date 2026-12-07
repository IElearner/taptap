#!/usr/bin/env python3
"""Inventory actual frozen command entry points; this is static coverage, not acceptance."""
from pathlib import Path
import hashlib,json,re
G=Path(__file__).resolve().parents[1];L=G.parent/'LegacyPrivate/LegacyPublish'
def read(name):return (L/'scripts'/name).read_text()
commands=read('sim/Commands.lua');game=read('sim/Game.lua');native=read('scheme1/NativeSession.lua')
# Scope begins at public Apply, excluding helper comparisons to entity/job kinds.
apply=commands[commands.index('function C.Apply'): ] if 'function C.Apply' in commands else commands[commands.index('function M.Apply'): ]
source_kinds=sorted(set(re.findall(r"c\.kind==['\"]([^'\"]+)",apply+game[game.index('function G.Command'):game.index('local function checkReservations')])))
aliases={
 'build':'planBuilding', 'road':'planRoad or demolishRoad when erase', 'field':'planField',
 'recruit':'queueUnit in htSchool', 'train':'queueUnit in htTownHall for mercenaries, otherwise htBarracks',
 'moveTroops':'moveTroops after ArmyOrders selection/destination validation', 'stopTroops':'stop after ArmyOrders selection validation',
 'stockTarget':'setStockTarget after StockTargets.Accepts', 'cancelRecruit':'cancelQueuedUnit (index or ticketId)',
 'toggleBuilding':'setEnabled (toggle)', 'recipe':'setOrder (first output, increment by one)',
 'buy':'buyResource', 'sell':'sellResource', 'exchange':'sellResource (original fallback ware wtGoldOre, count 1)',
}
paths=['sim/Game.lua','sim/Commands.lua','sim/Combat.lua','scheme1/NativeSession.lua','scheme1/NormalPlay.lua','game/Frontend.lua','game/Interface.lua','game/Persistence.lua','scheme1/NativeSave.lua']
result={'schema':'gameplay-command-audit-1','kind':'static inventory, not runtime/UI acceptance','frozenFiles':{p:hashlib.sha256((L/'scripts'/p).read_bytes()).hexdigest() for p in paths},
 'entryChain':{'CSharp':'LuaAuthority.Command -> NativeSession.SourceCommand -> sim.Game.Command','originalHUD':'NormalPlay.Action/Command -> NativeSession.Command aliases -> SourceCommand -> sim.Game.Command','sourceHUD':'game.Interface sourceCommand -> NormalPlay.SourceCommand -> NativeSession.SourceCommand'},
 'sourceCommands':source_kinds,'nativeCommandAliases':aliases,
 'sourceRestrictions':['non-table input rejected','htMarket rejected (original excluded building)','planBuilding checked by NativeFlow.CanPlanVisual','planRoad/planField checked by NativeFlow.CanPlanTileSpace','sim.Game enforces enemy ownership/settlement/combat/command rules'],
 'actualMenu':{'newGameTabs':['peace','conquest'],'difficultyButtons':['novice','normal','master'],'peaceResolvedDifficulty':'normal','tutorialResolvedDifficulty':'novice','compatibilityOnly':['elite difficulty','invasion mode (no new-game tab)']},
 'remainingRequiredEvidence':['Full tutorial goals and full peaceful chains in migrated backend','Legal conquest victories at visible novice/normal/master difficulties','Long-running 300 demonstration and formal opening to 300 zero-death challenge','Every player command reachable via real migrated input and UI, with matching messages/results','C# alternating generation continuation and actual UI continue/build mill regression'],
 'originalBehaviorNotes':['SourceCommand and NativeSession.Command are distinct original APIs; broad source commands are intentionally supported through SourceCommand.','No new rules, supplies, units, victories, difficulty adjustments or rendering changes were made by these probes.']}
(G/'Docs/validation/gameplay-command-coverage.json').write_text(json.dumps(result,indent=2,ensure_ascii=False)+'\n')
print(len(source_kinds),'source command kinds;',len(aliases),'native aliases')

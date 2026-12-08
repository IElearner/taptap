#!/usr/bin/env python3
"""Small Editor Tool-input contract smoke; no engines or generated asset access."""
import json,shutil,subprocess,tempfile
from pathlib import Path
from delivery_inputs import ROOT,EDITOR_TEST_SOURCE_INPUTS,editor_tool_inputs,editor_tool_input_status
from delivery_verify_prepared import editor_fixture_contract

def main():
 refs=editor_tool_inputs(ROOT);tracked=set(subprocess.check_output(['git','ls-files','-z'],cwd=ROOT).decode().split('\0'))
 status=editor_tool_input_status(ROOT,tracked);assert not any(status[k]for k in ('missing','notTracked','undeclared')),status
 failures,hashes,_=editor_fixture_contract(ROOT);assert not failures,failures
 checks=['current-Editor-Tool-literals-declared-present-and-tracked']
 with tempfile.TemporaryDirectory(prefix='editor-fixture-contract-',dir=ROOT/'.local-evidence')as temp:
  root=Path(temp)
  for source in (ROOT/'UnityProject/Assets/Game/Tests/Editor').glob('*.cs'):
   dest=root/source.relative_to(ROOT);dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,dest)
  for name in hashes:
   dest=root/name;dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(ROOT/name,dest)
  assert not editor_fixture_contract(root)[0]
  name=EDITOR_TEST_SOURCE_INPUTS[0];path=root/name;raw=path.read_bytes();path.unlink()
  assert any(x['type']=='missing-editor-tool-input'for x in editor_fixture_contract(root)[0]);checks.append('missing-held-tool-fixture-rejected-before-Unity');path.write_bytes(raw)
  assert name in editor_tool_input_status(root,tracked-{name})['notTracked'];checks.append('present-but-untracked-fixture-rejected-before-clone')
  source=root/'UnityProject/Assets/Game/Tests/Editor/UnregisteredInput.cs';source.write_text('const string path="../Tools/unregistered-fixture.lua";')
  unknown=root/'Tools/unregistered-fixture.lua';unknown.write_text('return {}\n')
  assert any(x['type']=='undeclared-editor-tool-input'for x in editor_fixture_contract(root)[0]);checks.append('new-literal-Tool-fixture-must-enter-contract');source.unlink();unknown.unlink()
  assert not editor_fixture_contract(root)[0]
 report={'schema':'delivery-editor-fixture-contract-1','passed':True,'checks':checks,'literalInputs':refs,'inputHashes':hashes,'generatedFixtureScope':'existing preparation manifest; dynamic paths are not inferred','unityLaunched':False,'GPUUsed':False,'AssetsModified':False}
 (ROOT/'Docs/validation/delivery-editor-fixture-contract.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
 return 0
if __name__=='__main__':raise SystemExit(main())

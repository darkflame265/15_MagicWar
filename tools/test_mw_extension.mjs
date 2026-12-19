// node --test tools/test_mw_extension.mjs (Node 24; no Pi session or provider calls)
import test from 'node:test';
import assert from 'node:assert/strict';
import install, { project } from '../.pi/extensions/magicwar.ts';

const text = 'identical output '.repeat(120);
const system = {role:'system',content:'keep',toolsAdded:[]};
const user = {role:'user',content:'task'};
function pair(id, name='read', value=text, args={path:'a.gd'}) {
  return [{role:'assistant',content:[{type:'toolCall',id,name,arguments:args}]},
    {role:'toolResult',toolCallId:id,toolName:name,isError:false,content:[{type:'text',text:value}]}];
}

test('same arguments and exact output only, preserve session and prefix', () => {
  const initial = [system,user,...pair('1'),...pair('2')];
  const original = structuredClone(initial);
  const a = project(initial);
  assert.equal(a.folded,1); assert.ok(a.removed>1000);
  assert.deepEqual(initial,original);
  assert.deepEqual(a.messages.slice(0,-1),initial.slice(0,-1));
  assert.equal(a.messages.at(-1).toolCallId,'2');
  assert.deepEqual(project([...initial,user,...pair('3')]).messages.slice(0,initial.length),a.messages);
  assert.equal(project([...pair('1'),user,...pair('2')]).removed,0);
  assert.equal(project([...pair('1'),...pair('2','read',text,{path:'other'})]).removed,0);
  assert.equal(project([...pair('1'),...pair('2','read','new'),...pair('3')]).removed,0);
});

test('no deletion of images, failures, diagnostics or unique rows', () => {
  const p = pair('1');p[1].content.push({type:'image',data:'opaque'});
  const f = pair('2');f[1].isError=true;
  const log = 'status: done\n'.repeat(150);
  const messages = [system,user,...p,...p,...pair('3'),...f,...pair('4','bash',log+'ERROR!')];
  assert.deepEqual(project(messages).messages,messages);
  const r = project(pair('5','bash',log+'complete'));
  assert.match(r.messages.at(-1).content[0].text,/150회.*\ncomplete/s);
});

test('long numbered search results remain addressable; bypasses and faults keep all output', () => {
  const hit = 'battlefield/content/bridge.json:22:' + text;
  const query = (command,body=hit) => project(pair('1','bash',body,{command}));
  const result = query('rg -n bridge battlefield');
  assert.ok(result.removed > 1000);
  assert.match(result.messages.at(-1).content[0].text,/bridge.json:22:.*\n.*mw-full/);
  for (const cmd of ['rg -n bridge # mw-full','rg -n bridge; git status','python script.py']) assert.equal(query(cmd).removed,0);
  assert.equal(query('rg -n bridge',hit+' warning').removed,0);
});

test('opt out, usage, session-local metadata and no prompt accumulation', async () => {
  const events={},entries=[];
  let command;
  const ctx={cwd:process.cwd(),hasUI:false,sessionManager:{getBranch:()=>entries},ui:{notify(){},setStatus(){}}};
  install({on:(key,fn)=>events[key]=fn,registerCommand:(name,c)=>command=c,appendEntry:(customType,data)=>entries.push({type:'custom',customType,data})});
  events.session_start({},ctx);
  const e={systemPromptOptions:{sections:{},selectedTools:['bash']}};
  events.before_agent_start(e); events.before_agent_start(e);
  assert.deepEqual(Object.keys(e.systemPromptOptions.sections),['magicwar']);
  const request={messages:[system,user,...pair('1'),...pair('2')]};
  assert.ok(events.context_with_system(request));
  events.tool_result({toolName:'edit',input:{path:'tools/mw.py'}},ctx);
  events.message_end({message:{role:'assistant',usage:{input:10,output:4,cacheRead:50}}});
  events.agent_settled({aborted:false},ctx);
  assert.equal(entries[0].data.cacheRead,50);assert.deepEqual(entries[0].data.edits,['tools/mw.py']);
  assert(!JSON.stringify(entries).includes('identical output'));
  await command.handler('off',ctx);
  assert.equal(events.context_with_system(request),undefined);
});

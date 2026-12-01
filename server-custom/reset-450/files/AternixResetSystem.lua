-- Native server handles costs, GP, level reset, quests/skills and persistence.
-- Lua guards manual commands, then reconciles points after real counter changes.
-- An on-disk intent permits recovery if logout/restart happens between those steps.
local policy = require('Scripts\\AternixResetPolicy')
local cfg = require('Scripts\\AternixResetConfig')
local tracked, tick = {}, 0
local required = {
 'GetObjectName','GetObjectAccount','GetObjectLevel','GetObjectReset',
 'GetObjectMasterReset','GetObjectLevelUpPoint','SetObjectLevelUpPoint',
 'GetObjectStrength','GetObjectDexterity','GetObjectVitality','GetObjectEnergy',
 'GetObjectLeadership','GetObjectDefaultStrength','GetObjectDefaultDexterity',
 'GetObjectDefaultVitality','GetObjectDefaultEnergy','GetObjectDefaultLeadership',
 'SetObjectStrength','SetObjectDexterity','SetObjectVitality','SetObjectEnergy',
 'SetObjectLeadership','UserCalcAttribute','LevelUpSend',
}
local ready = true
local stats = {'Strength','Dexterity','Vitality','Energy','Leadership'}
local function integer(x) return type(x)=='number' and x==x and x>=0 and x<math.huge and x%1==0 end
local function log(s)
 if type(LogColor)=='function' then pcall(LogColor,3,'[ATERNIX RESET] '..s) end
 pcall(function()
  local f=io.open(cfg.LogPath,'a')
  if f then f:write(s,'\n');f:close() end
 end)
end
local function notice(i,s)
 if type(NoticeSend)=='function' then pcall(NoticeSend,i,0,s) end
end
local function identity(i)
 local a,n=GetObjectAccount(i),GetObjectName(i)
 if type(a)~='string' or a=='' or type(n)~='string' or n=='' then return nil end
 -- Encode every byte; character/account names never become path components.
 local function hex(s) return (s:gsub('.',function(c) return string.format('%02x',string.byte(c)) end)) end
 return hex(a)..'_'..hex(n)
end
local function counters(i)
 local gr,r=GetObjectMasterReset(i),GetObjectReset(i)
 if not integer(gr) or not integer(r) or not policy.limit(gr) then return nil end
 return {gr=gr,reset=r}
end
local function same(a,b) return a and b and a.gr==b.gr and a.reset==b.reset end
local function path(key) return cfg.StateDirectory..key..'.txt' end
local function parseRecord(s)
 if type(s)~='string' then return nil end
 local seq,kind,a,b,c,d,e=s:match('^2 (%d+) ([PCU]) (%d+) (%d+) (%d+) (%d+) ([01])%s*$')
 if not kind then
  kind,a,b,c,d,e=s:match('^1 ([PC]) (%d+) (%d+) (%d+) (%d+) ([01])%s*$')
  seq=0
 end
 if not kind then return nil end
 local old={gr=tonumber(a),reset=tonumber(b)}
 local target={gr=tonumber(c),reset=tonumber(d)}
 if not policy.limit(old.gr) or not integer(old.reset) then return nil end
 if not policy.limit(target.gr) or not integer(target.reset) then return nil end
 if kind~='U' and not policy.budget(target.gr,target.reset) then return nil end
 if not integer(tonumber(seq)) or tonumber(seq)>9007199254740991 then return nil end
 return {sequence=tonumber(seq),kind=kind,old=old,target=target,wasManaged=e=='1'}
end
local function readOne(filename)
 local f=io.open(filename,'r');if not f then return nil end
 local s=f:read('*a');f:close();return parseRecord(s)
end
local function readRecord(key)
 local best
 -- Alternating slots tolerate interrupted writes without file deletion/rename.
 for _,suffix in ipairs({'.0','.1','.next',''}) do
  local r=readOne(path(key)..suffix)
  if r and (not best or r.sequence>best.sequence) then best=r end
 end
 return best
end
local function writeRecord(key,kind,old,target,wasManaged)
 local ok,result=pcall(function()
  local previous=readRecord(key)
  local sequence=(previous and previous.sequence or 0)+1
  local filename=path(key)..'.'..tostring(sequence%2)
  local f=io.open(filename,'w')
  if not f then return false end
  local success=f:write(string.format('2 %d %s %d %d %d %d %d\n',sequence,kind,
   old.gr,old.reset,target.gr,target.reset,wasManaged and 1 or 0))
  local closed=f:close()
  if success==nil or closed==nil then return false end
  local verified=readOne(filename)
  return verified~=nil and verified.sequence==sequence and verified.kind==kind
 end)
 return ok and result
end
local function commit(t,c)
 if not writeRecord(t.key,'C',c,c,true) then
  log('ERROR cannot commit journal key='..t.key);return false
 end
 t.managed=true;t.counts=c;return true
end
local function refresh(i)
 UserCalcAttribute(i)
 -- Known Lua export; a second point argument also supports wrappers accepting it.
 LevelUpSend(i,GetObjectLevelUpPoint(i))
 if type(UserInfoSend)=='function' then UserInfoSend(i) end
end
local function totals(i)
 local used=0
 for _,name in ipairs(stats) do
  local v=_G['GetObject'..name](i)
  local base=_G['GetObjectDefault'..name](i)
  if not integer(v) or not integer(base) or v<base then return nil end
  used=used+v-base
 end
 local free=GetObjectLevelUpPoint(i)
 if not integer(free) then return nil end
 return used,free
end
local function redistribute(i,points)
 local defaults={}
 for _,name in ipairs(stats) do
  local v=_G['GetObjectDefault'..name](i)
  if not integer(v) then return false end
  defaults[name]=v
 end
 for _,name in ipairs(stats) do _G['SetObject'..name](i,defaults[name]) end
 SetObjectLevelUpPoint(i,points)
 refresh(i)
 return true
end
local function repair(i,t)
 if not t.managed or t.pending then return end
 local c=counters(i)
 if not same(c,t.counts) then
  -- A GM/external system changed counters: never silently migrate that character.
  t.managed=false;log('UNMANAGE external counter change key='..t.key);return
 end
 local budget=policy.budget(c.gr,c.reset)
 if not budget then return end
 local used,free=totals(i);if not used then return end
 local cap=(cfg.KeepLevelPoints and cfg.MaxPoints or budget)
 if used>cap then
  if redistribute(i,budget) then
   notice(i,'Nesoulad bodu: staty byly vraceny k rozdeleni bez ztraty resetoveho naroku.')
   log('RESPEC over-budget key='..t.key)
  end
 elseif used+free>cap then
  SetObjectLevelUpPoint(i,cap-used);refresh(i)
 elseif used+free<budget then
  -- Recover a native save made before Lua added the GR allowance.
  SetObjectLevelUpPoint(i,budget-used);refresh(i)
 end
end
local function settle(i,t)
 local p=t.pending;if not p then return end
 local c=counters(i)
 if same(c,p.target) then
  local points=policy.budget(c.gr,c.reset)
  if not points or not redistribute(i,points) then
   log('ERROR point reconciliation key='..t.key);return
  end
  -- No Zen/GP/reset increment here: those were already applied by the native reset.
  if not commit(t,c) then return end
  t.pending=nil
  notice(i,string.format('Aternix: %d GR, %d resetu, %d bodu k rozdeleni.',c.gr,c.reset,points))
  log(string.format('DONE key=%s gr=%d reset=%d points=%d',t.key,c.gr,c.reset,points))
 elseif same(c,p.old) then
  if tick-p.started>=cfg.PendingTimeout then
   t.pending=nil;t.managed=p.wasManaged;t.counts=c
   if t.managed then commit(t,c) else writeRecord(t.key,'U',c,c,false) end
   log('NATIVE RESET NOT COMPLETED key='..t.key)
  end
 else
  -- Never guess, roll back counters, or issue compensating rewards.
  t.pending=nil;t.managed=false
  log('ERROR unexpected native transition key='..t.key)
  notice(i,'Necekana zmena resetu. Kontaktuj administratora pred dalsim resetem.')
  t.fault=true
 end
end
local function ensure(i)
 local key=identity(i);if not key then return nil end
 local t=tracked[i]
 if t and t.key==key then return t end
 local c=counters(i);if not c then return nil end
 t={key=key,counts=c,managed=false};tracked[i]=t
 local record=readRecord(key)
 if record then
  if record.kind=='P' and same(c,record.target) then
   t.pending={old=record.old,target=record.target,wasManaged=record.wasManaged,started=tick}
   settle(i,t)
  elseif record.kind=='P' and same(c,record.old) then
   t.managed=record.wasManaged
   if t.managed then commit(t,c) else writeRecord(key,'U',c,c,false) end
  elseif record.kind=='C' and same(c,record.target) then t.managed=true end
 end
 repair(i,t)
 return t
end
local function resolve(code,arg)
 if type(code)=='number' then return code,arg or '' end
 -- Some shipped sample scripts document a combined command string instead.
 if type(code)=='string' then
  local cmd,rest=code:match('^%s*(%S+)%s*(.*)$')
  if cmd=='/reset' then return cfg.ResetCommand,rest end
  if cmd=='/mreset' then return cfg.GrandResetCommand,rest end
 end
 return nil,''
end
function AternixReset_OnCommandManager(i,code,arg)
 local command,arguments=resolve(code,arg)
 if command~=cfg.ResetCommand and command~=cfg.GrandResetCommand then
  if cfg.PointCommands[command] and ready then
   local ok,t=pcall(ensure,i)
   if ok and t and t.pending then notice(i,'Pockej na dokonceni resetu.');return 1 end
  end
  return 0
 end
 if not ready then notice(i,'Resetovy system neni pripraven. Kontaktuj administratora.');return 1 end
 local ok,result=pcall(function()
  local t=ensure(i)
  if not t or t.fault then notice(i,'Nelze overit resetovy stav. Kontaktuj administratora.');return 1 end
  if t.pending then settle(i,t) end
  if t.pending then notice(i,'Pockej na dokonceni predchoziho resetu.');return 1 end
  if type(arguments)=='string' and arguments:match('%S') then
   notice(i,'Pouzij /reset nebo /mreset bez parametru. Auto-reset je vypnuty.');return 1
  end
  local c=counters(i);if not c then return 1 end
  local target,reason
  if command==cfg.ResetCommand then target,reason=policy.nextReset(c.gr,c.reset)
  else target,reason=policy.nextGrandReset(c.gr,c.reset) end
  if not target then
   if c.gr==3 then notice(i,string.format('Maximum je 3 GR a %d resetu. Dalsi GR neni mozny.',policy.limit(3)))
   elseif command==cfg.ResetCommand then notice(i,'Dosazen limit resetu. Pouzij /mreset na levelu 400.')
   else notice(i,string.format('Pro dalsi GR potrebujes %d resetu a level 400.',policy.limit(c.gr))) end
   return 1
  end
  if GetObjectLevel(i)<cfg.RequiredLevel then notice(i,'Reset i GR vyzaduji level 400.');return 1 end
  -- The native engine still validates money, state, limits, and performs the reset.
  if not writeRecord(t.key,'P',c,target,t.managed) then
   notice(i,'Nelze zapsat resetovy stav. Reset neproveden.');return 1
  end
  t.pending={old=c,target=target,wasManaged=t.managed,started=tick}
  log(string.format('REQUEST key=%s command=%d gr=%d reset=%d',t.key,command,c.gr,c.reset))
  return 0
 end)
 if not ok then log('ERROR command '..tostring(result));notice(i,'Chyba resetoveho systemu. Kontaktuj administratora.');return 1 end
 return result
end
function AternixReset_OnCommandDone(i,code)
 if not ready or not tracked[i] then return end
 local ok,err=pcall(settle,i,tracked[i]);if not ok then log('ERROR command-done '..tostring(err)) end
end
function AternixReset_OnCharacterEntry(i)
 if ready then local ok,err=pcall(ensure,i);if not ok then log('ERROR entry '..tostring(err)) end end
end
function AternixReset_OnCharacterClose(i)
 local t=tracked[i]
 if t and ready then pcall(settle,i,t) end
 tracked[i]=nil
end
function AternixReset_OnTimerThread()
 tick=tick+1
 if not ready then return end
 for i,t in pairs(tracked) do
  local ok,err=pcall(function()
   if identity(i)~=t.key then tracked[i]=nil;return end
   settle(i,t)
   if tick%2==0 then repair(i,t) end
  end)
  if not ok then log('ERROR timer '..tostring(err)) end
 end
end
function AternixReset_OnUserLevelUp(i,...)
 if not ready then return -1 end
 local ok,value=pcall(function()
  local t=ensure(i);if not t then return -1 end
  local c=counters(i)
  if t.managed and (not cfg.KeepLevelPoints or (c.gr==3 and c.reset>=policy.limit(3))) then return 0 end
  if t.pending and same(c,t.pending.target) and not cfg.KeepLevelPoints then return 0 end
  return -1
 end)
 return ok and value or -1
end
if type(BridgeFunctionTable)=='table' and type(BridgeFunctionTable.OnUserLevelUp)=='table'
 and #BridgeFunctionTable.OnUserLevelUp>0 then
 ready=false;log('CONFLICT existing OnUserLevelUp hook; point cap requires exclusive level-point control')
end
for _,name in ipairs(required) do
 if type(_G[name])~='function' then ready=false;log('MISSING API '..name) end
end
-- Test journal writability before allowing any reset.
do
 local file=io.open(cfg.StateDirectory..'_write_test.tmp','w')
 if file then file:write('test');file:close()
 else ready=false;log('MISSING writable state directory') end
end
BridgeFunctionAttach('OnCommandManager','AternixReset_OnCommandManager')
BridgeFunctionAttach('OnCommandDone','AternixReset_OnCommandDone')
BridgeFunctionAttach('OnCharacterEntry','AternixReset_OnCharacterEntry')
BridgeFunctionAttach('OnCharacterClose','AternixReset_OnCharacterClose')
BridgeFunctionAttach('OnTimerThread','AternixReset_OnTimerThread')
BridgeFunctionAttach('OnUserLevelUp','AternixReset_OnUserLevelUp')
log('START AternixResetSystem01 ready='..tostring(ready)..' keepLevelPoints='..tostring(cfg.KeepLevelPoints))

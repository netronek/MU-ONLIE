-- Read-only kill diagnostic. No item creation, deletion, stats or drop overrides.
local logPath = 'C:/MU ONLINE/MuServer_Season_6_Update_42/Data/Script/KundunDropProbe.log'
local observed = 0
local function writeLog(message)
    if type(io) ~= 'table' or type(io.open) ~= 'function' then return end
    pcall(function()
        local f = io.open(logPath, 'a')
        if f then f:write(message, '\n'); f:close() end
    end)
end
local function readObject(name, index)
    local fn = _G[name]
    if type(fn) ~= 'function' then return '?' end
    local ok, value = pcall(fn, index)
    if not ok then return 'error' end
    if type(value) == 'number' or type(value) == 'string' then return value end
    return '?'
end
function AternixKundunProbe_OnReadScript()
    observed = 0
    writeLog('START KundunProbe; read-only; no drop overrides')
    local functions = {}
    for name, value in pairs(_G) do
        if type(name) == 'string' and type(value) == 'function'
            and (name:match('^GetObject') or name:find('ItemBag',1,true)) then
            functions[#functions + 1] = name
        end
    end
    table.sort(functions)
    writeLog('FUNCTIONS ' .. table.concat(functions, ' '))
end
function AternixKundunProbe_OnMonsterDie(aIndex, bIndex)
    if observed >= 100 then return end
    if type(aIndex) ~= 'number' or aIndex < 0 or aIndex % 1 ~= 0
        or type(bIndex) ~= 'number' or bIndex < 0 or bIndex % 1 ~= 0 then return end
    local class = readObject('GetObjectClass', aIndex)
    local map = readObject('GetObjectMap', aIndex)
    -- Restrict normal diagnostics to Kalima 7 / Kundun. If getters are absent,
    -- capture event arguments instead of claiming an identity.
    if tonumber(class) and tonumber(map)
        and tonumber(class) ~= 275 and tonumber(map) ~= 36 then return end
    observed = observed + 1
    local message = 'KUNDUN DIAG: class=' .. tostring(class)
        .. ' map=' .. tostring(map)
        .. ' monsterIndex=' .. tostring(aIndex)
        .. ' killerIndex=' .. tostring(bIndex)
    writeLog(message)
    if type(NoticeSend) == 'function' then pcall(NoticeSend,bIndex,0,message) end
end
BridgeFunctionAttach('OnReadScript','AternixKundunProbe_OnReadScript')
BridgeFunctionAttach('OnMonsterDie','AternixKundunProbe_OnMonsterDie')
writeLog('MODULE LOADED AternixKundunProbe')

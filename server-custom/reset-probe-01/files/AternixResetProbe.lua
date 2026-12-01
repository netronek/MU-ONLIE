-- Read-only discovery of the native Lua API. No native game function is called.
-- No character, reset, points, EXP, inventory, database, or command changes.
local logPath = 'C:\\MU ONLINE\\MuServer_Season_6_Update_42\\Data\\Script\\AternixResetProbe.log'
local words = {'reset', 'point', 'level', 'stat', 'strength', 'dexterity',
    'vitality', 'energy', 'leadership', 'command', 'character', 'object',
    'experience', 'quest', 'save', 'refresh', 'recalc', 'attribute', 'class'}
local function relevant(name)
    local lower = string.lower(name)
    for _, word in ipairs(words) do
        if string.find(lower, word, 1, true) then return true end
    end
    return false
end
local function discover()
    local names, seen = {}, {}
    local function add(name)
        if not seen[name] then names[#names + 1] = name; seen[name] = true end
    end
    for name, value in pairs(_G) do
        if type(name) == 'string' then
            if type(value) == 'function' and relevant(name) then
                add(name)
            elseif type(value) == 'table' and name ~= '_G' and relevant(name) then
                -- Raw enumeration only; never index or invoke a game's object.
                for key, member in next, value do
                    if type(key) == 'string' and type(member) == 'function' then
                        add(name .. '.' .. key)
                    end
                end
            end
        end
    end
    table.sort(names)
    if type(io) ~= 'table' or type(io.open) ~= 'function' then return end
    local file = io.open(logPath, 'w')
    if not file then return end
    file:write('ATERNIX RESET API PROBE 01\n')
    file:write('Read-only: function names only; no native game function called.\n')
    file:write('Lua: ', tostring(_VERSION), '\n')
    for _, name in ipairs(names) do file:write(name, '\n') end
    file:write('FUNCTION_COUNT=', tostring(#names), '\n')
    file:close()
end
-- pcall prevents an optional diagnostic from interrupting other modules.
pcall(discover)

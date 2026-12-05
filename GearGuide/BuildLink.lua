local _, ns = ...

---------------------------------------------------------------------------
-- Build links in chat. "Link in chat" (Build menu) writes "[GearGuide build: Name]" into the chat
-- box. Other GearGuide users get a clickable GearGuide line under it ("Alice linked a build: [...]");
-- clicking it asks the poster's GearGuide for the build over a hidden addon whisper, and the answer
-- is saved and opened in the simulator.
--
-- The chat lines themselves are never touched (no chat message filter): code run inside the chat
-- frame's message handling taints the lines it stores, and the game then errors on their protected
-- line IDs (reporting a player clears that player's lines). GearGuide reads the chat events on its
-- own frame and prints its own line instead.
--
-- Only builds you linked are answered (a copy of the set at the time you linked it, kept for
-- LINK_DAYS), so nobody can ask for builds you never shared. Players without GearGuide see the
-- plain "[GearGuide build: Name]" text.
--
-- Whisper messages (prefix GGBLD1):
--   Q^<id>^<name>              ask for a linked build
--   B^<id>^<i>^<n>^<data>      answer, part i of n (the build's slot list)
--   E^<id>                     no such link (expired or never linked)
---------------------------------------------------------------------------
local PREFIX = "GGBLD1"
local LINK_TYPE = "addon:gearguide:build:"
local TAG_PATTERN = "%[GearGuide build: ([^%[%]|%^:~]+)%]"
local LINK_DAYS = 7
local MAX_LINKED = 20
local CHUNK = 200
local MAX_PARTS = 4
local TIMEOUT = 15          -- seconds to wait for an answer
local ANSWER_GAP = 2        -- seconds between answers to the same player
local RESULT_OFFLINE = 12   -- Enum.SendAddonMessageResult.TargetOffline (12.x clients)

local sendAddon = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local registerPrefix = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix

local pending = {}      -- [id] = { from = short name, name = build name, parts = {}, n = parts expected }
local lastAnswer = {}   -- [sender] = GetTime() of our last answer
local counter = 0

local function short(name)
    name = tostring(name or "")
    return (Ambiguate and Ambiguate(name, "none")) or name:gsub("%-.*$", "")
end

local function isSelf(sender)
    return short(sender) == ns.Plain(UnitName("player"))
end

local function cleanName(name)
    name = tostring(name or ""):gsub("[%[%]|%^:~]", ""):match("^%s*(.-)%s*$")
    return name ~= "" and name or "My build"
end

local function linkedBuilds()
    GearGuideDB.linkedBuilds = GearGuideDB.linkedBuilds or {}
    return GearGuideDB.linkedBuilds
end

-- Drops links older than LINK_DAYS, then the oldest ones over MAX_LINKED.
local function prune()
    local list, now, names = linkedBuilds(), time(), {}
    for name, e in pairs(list) do
        if type(e) ~= "table" or now - (e.at or 0) > LINK_DAYS * 86400 then list[name] = nil
        else names[#names + 1] = name end
    end
    table.sort(names, function(a, b) return list[a].at > list[b].at end)
    for i = MAX_LINKED + 1, #names do list[names[i]] = nil end
end

local function inLockdown()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local function send(target, msg)
    if not sendAddon then return nil end
    local ok, result = pcall(sendAddon, PREFIX, msg, "WHISPER", target)
    return ok and result
end

---------------------------------------------------------------------------
-- Poster: put the tag in the chat box, answer requests
---------------------------------------------------------------------------
-- Links the simulator's current set under `name` (the active build's name). Returns ok, message.
function ns:LinkBuildInChat(name)
    local body = (self:SimExportBuild(nil)):match("~([^~]*)$")
    if not body or body == "" then return nil, "Put some items in the simulator first." end
    name = cleanName(name):sub(1, 32)
    prune()
    linkedBuilds()[name] = { s = body, at = time() }
    local tag = "[GearGuide build: " .. name .. "]"
    local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    if not (insert and insert(tag)) then
        local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
        if open then open(tag) end
    end
    return true, name
end

local function answer(sender, id, name)
    local now = GetTime()
    if lastAnswer[sender] and now - lastAnswer[sender] < ANSWER_GAP then return end
    lastAnswer[sender] = now
    prune()
    local e = linkedBuilds()[name]
    if not e then send(sender, "E^" .. id) return end
    local n = math.max(1, math.ceil(#e.s / CHUNK))
    for i = 1, n do
        send(sender, table.concat({ "B", id, i, n, e.s:sub((i - 1) * CHUNK + 1, i * CHUNK) }, "^"))
    end
end

---------------------------------------------------------------------------
-- Reader: turn tags into links, ask for the build on click, save the answer
---------------------------------------------------------------------------
local function received(p)
    local body = table.concat(p.parts, "", 1, p.n)
    local ok, msg = ns:SimImportBuild("GG1~" .. p.name:sub(1, 13) .. " (" .. p.from .. ")~" .. body)
    if ok then
        ns.Print("Build from " .. p.from .. " saved as \"" .. msg .. "\".")
        if ns.ShowWindow then ns:ShowWindow("simulator") end
    else
        ns.Print("Couldn't load " .. p.from .. "'s build: " .. tostring(msg))
    end
end

function ns:RequestLinkedBuild(sender, name)
    if isSelf(sender) then
        local e = linkedBuilds()[name]
        if e then received({ from = short(sender), name = name, parts = { e.s }, n = 1 })
        else ns.Print("That link of yours has expired.") end
        return
    end
    if inLockdown() then
        ns.Print("Addon messages are blocked right now (combat or an encounter). Click the link again later.")
        return
    end
    for _, p in pairs(pending) do
        if p.from == short(sender) and p.name == name then return end  -- already asking
    end
    counter = counter + 1
    local id = tostring(math.random(1000, 9999)) .. counter
    local p = { from = short(sender), name = name, parts = {}, got = 0 }
    pending[id] = p
    if send(sender, "Q^" .. id .. "^" .. name) == RESULT_OFFLINE then
        pending[id] = nil
        ns.Print(p.from .. " is offline: they have to be online for their build link to work.")
        return
    end
    ns.Print("Asking " .. p.from .. " for \"" .. name .. "\"...")
    C_Timer.After(TIMEOUT, function()
        if pending[id] then
            pending[id] = nil
            ns.Print("No answer from " .. p.from .. ": they may be offline, or not running GearGuide 0.18 or later.")
        end
    end)
end

local function onWhisper(message, sender)
    local kind, id, rest = message:match("^(%a)%^(%d+)%^?(.*)$")
    if kind == "Q" then
        if rest ~= "" then answer(sender, id, rest) end
        return
    end
    local p = id and pending[id]
    if not p or p.from ~= short(sender) then return end
    if kind == "E" then
        pending[id] = nil
        ns.Print(p.from .. "'s link to \"" .. p.name .. "\" has expired (links last " .. LINK_DAYS
            .. " days). Ask them to link it again.")
    elseif kind == "B" then
        local i, n, data = rest:match("^(%d+)%^(%d+)%^([%d:,/%-]*)$")
        i, n = tonumber(i), tonumber(n)
        if not i or i < 1 or n < 1 or n > MAX_PARTS or i > n then return end
        if p.n and p.n ~= n then return end  -- every part names the same count
        p.n = n
        if not p.parts[i] then p.parts[i] = data; p.got = p.got + 1 end
        if p.got == n then
            for k = 1, n do if not p.parts[k] then return end end
            pending[id] = nil
            received(p)
        end
    end
end

-- Whispers you send show the other player as author: links in them point back to you.
local SELF_AUTHORED = { CHAT_MSG_WHISPER_INFORM = true }
local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
}

local announced = {}  -- ["sender:name"] = GetTime(): one line per link, not one per repeat
local ANNOUNCE_GAP = 60

-- A chat line with build tags in it: a clickable GearGuide line per build. Your own links get one
-- too (it opens your copy), so you can check what you sent. Returns the lines printed (tests).
function ns.BuildLinkFromChat(event, msg, author)
    msg, author = ns.Plain(msg), ns.Plain(author)
    if type(msg) ~= "string" or not msg:find("[GearGuide build: ", 1, true) then return 0 end
    local mine = SELF_AUTHORED[event] or (type(author) == "string" and isSelf(author))
    if mine then author = ns.Plain(UnitName("player")) end
    if type(author) ~= "string" or author == "" then return 0 end
    local n, now = 0, GetTime()
    for name in msg:gmatch(TAG_PATTERN) do
        local key = short(author) .. ":" .. name
        if not announced[key] or now - announced[key] > ANNOUNCE_GAP then
            announced[key] = now
            n = n + 1
            local link = "|cffdca77f|H" .. LINK_TYPE .. author .. ":" .. name .. "|h[GearGuide build: " .. name .. "]|h|r"
            if mine then
                ns.Print("You linked a build: " .. link .. " (GearGuide users get a line like this to click)")
            else
                ns.Print(short(author) .. " linked a build: " .. link .. " (click to load it)")
            end
        end
    end
    return n
end

local lastLink, lastClick = nil, 0
local function onLinkClicked(link)
    link = ns.Plain(link)
    if type(link) ~= "string" then return end
    -- Both click routes may report the same click.
    if link == lastLink and GetTime() - lastClick < 0.3 then return end
    lastLink, lastClick = link, GetTime()
    local sender, name = link:match("^" .. LINK_TYPE:gsub("%p", "%%%0") .. "([^:]+):(.+)$")
    if sender then ns:RequestLinkedBuild(sender, name) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, prefix, message, channel, sender)
    if event == "PLAYER_LOGIN" then
        if registerPrefix then pcall(registerPrefix, PREFIX) end
        pcall(f.RegisterEvent, f, "CHAT_MSG_ADDON")
        for _, e in ipairs(CHAT_EVENTS) do pcall(f.RegisterEvent, f, e) end
        -- Clicks on addon links: the game's SetItemRef event, and a hook on SetItemRef itself for
        -- clients that don't pass addon links on (a secure hook: the game's own code stays clean).
        if EventRegistry and EventRegistry.RegisterCallback then
            EventRegistry:RegisterCallback("SetItemRef", function(_, link) pcall(onLinkClicked, link) end, f)
        end
        if hooksecurefunc and SetItemRef then
            hooksecurefunc("SetItemRef", function(link) pcall(onLinkClicked, link) end)
        end
        prune()
        return
    end
    if event ~= "CHAT_MSG_ADDON" then  -- a chat line: (prefix, message) are (text, author) here
        pcall(ns.BuildLinkFromChat, event, prefix, message)
        return
    end
    prefix, message, sender = ns.Plain(prefix), ns.Plain(message), ns.Plain(sender)
    if prefix == PREFIX and ns.Plain(channel) == "WHISPER" and type(message) == "string"
        and type(sender) == "string" and #message <= 255 then
        onWhisper(message, sender)
    end
end)

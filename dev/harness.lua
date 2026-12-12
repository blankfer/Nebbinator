-- Nebbinator headless harness.
--
-- STRICT on the paint methods on purpose. `cond and T.rgba(name) or shade(name)`
-- truncates a multi-return to one value; the live client throws on the spot and
-- takes the whole window with it, and a stub that accepts anything turns that
-- into a bug you only meet in a raid. Every colour setter below errors unless it
-- got real numbers, and every one of them RECORDS what it was given so tests can
-- assert on the paint rather than on the call.

local H = {}
_G.HARNESS = H
H.sent, H.prints, H.sounds, H.who = {}, {}, {}, {}

local function isnum(v) return type(v) == "number" end

--------------------------------------------------------------------
-- regions
--------------------------------------------------------------------

local function autoMethods(t)
    return setmetatable(t, { __index = function(_, k)
        -- WoW methods are UpperCamel; a lowercase miss is a plain field and
        -- must read nil, exactly like a real frame.
        if type(k) == "string" and k:match("^%u") then return function() end end
        return nil
    end })
end

-- ONE ANCHOR PER POINT, LIKE THE CLIENT (6 Oct 2026). SetPoint on a point the
-- region already has MOVES that point; it does not add a second one. The mock
-- used to append, so a region re-pinned on every paint (a slider thumb, a
-- scroll thumb) kept every place it ever was and OffsetFor answered the first.
-- The number form (SetPoint("LEFT", 8, 0)) is relative to the parent.
local function setPoint(self, point, a, b, c, d)
    self._points = self._points or {}
    local p
    if type(a) == "table" then
        p = { point = point, rel = a, relPoint = b or point, x = c or 0, y = d or 0 }
    else
        p = { point = point, rel = self._parent, relPoint = point, x = a or 0, y = b or 0 }
    end
    for i, old in ipairs(self._points) do
        if old.point == point then self._points[i] = p return end
    end
    table.insert(self._points, p)
end

-- Size and anchor are REMEMBERED (6 Oct 2026): a label pinned beside an icon
-- starts where the icon ends, and H.fitsIn cannot know that if the icon forgot
-- both. SetAllPoints keeps what it covers.
local function newTexture(owner)
    local t = { _shown = true, _parent = owner }
    function t:SetAllPoints(rel) self._all = rel or self._parent end
    t.SetPoint = setPoint
    function t:ClearAllPoints() self._points = {} self._all = nil end
    function t:SetWidth(w) self._w = w end
    function t:SetHeight(h) self._h = h end
    function t:SetSize(w, h) self._w, self._h = w, h end
    function t:SetColorTexture(r, g, b, a)
        if not (isnum(r) and isnum(g) and isnum(b)) then
            error(("SetColorTexture needs r,g,b(,a) numbers - got %s,%s,%s")
                :format(type(r), type(g), type(b)), 0)
        end
        if a ~= nil and not isnum(a) then error("SetColorTexture alpha must be a number", 0) end
        self._color = { r, g, b, a or 1 }
    end
    function t:SetVertexColor(r, g, b, a)
        if not (isnum(r) and isnum(g) and isnum(b)) then
            error("SetVertexColor needs r,g,b(,a) numbers", 0)
        end
        self._vertex = { r, g, b, a or 1 }
    end
    function t:SetTexture(...)
        if select("#", ...) > 1 then error("SetTexture(r,g,b,a) does nothing - use SetColorTexture", 0) end
        self._texture = (select(1, ...))
    end
    function t:SetTexCoord() end
    function t:Show() self._shown = true end
    function t:Hide() self._shown = false end
    function t:IsShown() return self._shown end
    return autoMethods(t)
end

-- EVERY LABEL, KEPT, WITH WHAT IT IS PINNED TO (6 Oct 2026, ported from
-- BiSTools). H.fitsIn walks this list.
H.labels = {}

local function newFontString(owner)
    local f = { _text = "", _shown = true, _alpha = 1, _size = 9, _parent = owner, _isLabel = true }
    H.labels[#H.labels + 1] = f
    function f:SetText(v) self._text = tostring(v or "") end
    function f:GetText() return self._text end
    f.SetPoint = setPoint
    function f:OffsetFor(point)
        for _, p in ipairs(self._points or {}) do
            if p.point == point then return p.x, p.y end
        end
    end
    function f:ClearAllPoints() self._points = {} end
    function f:SetWidth(w) self._w = w end
    function f:SetHeight(h) self._h = h end
    function f:SetJustifyH() end
    function f:SetWordWrap(v) self._wrap = v and true or false end
    function f:SetAlpha(a) self._alpha = a end
    function f:GetAlpha() return self._alpha end
    function f:GetParent() return self._parent end
    -- WHAT THE CLIENT ANSWERS, CALIBRATED (BiSTools' numbers, H.realWidth): capitals and digits 0.75 px per point,
    -- lowercase 0.55, spaces and punctuation 0.3, the widest line of several. Inline textures |T...:w:h...|t take their
    -- declared width; colour escapes take none. (12 Dec 2026: it was 0.6 flat - kinder than the client for
    -- capitals, so a scout card's title in capitals passed here and ran under the card's x in the real client.)
    function f:GetStringWidth() return H.realWidth(self) end   -- (below: the same numbers the fit check uses)
    -- one line's height, as the client answers it for a label with text (none for an empty one)
    function f:GetStringHeight()
        if tostring(self._text or "") == "" then return 0 end
        return (self._size or 9) + 2
    end
    function f:SetTextColor(r, g, b, a)
        if not (isnum(r) and isnum(g) and isnum(b)) then
            error(("SetTextColor needs r,g,b(,a) numbers - got %s,%s,%s")
                :format(type(r), type(g), type(b)), 0)
        end
        self._color = { r, g, b, a or 1 }
    end
    function f:SetFont(path, size)
        if type(path) ~= "string" or type(size) ~= "number" then
            error("SetFont needs a path and a size", 0)
        end
        self._font, self._size = path, size
    end
    function f:GetFont() return self._font, self._size end
    function f:SetFontObject(o) self._fontObject = o; self._font = self._font or "Fonts\\FRIZQT__.TTF" end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:IsShown() return self._shown end
    return autoMethods(f)
end

--------------------------------------------------------------------
-- frames
--------------------------------------------------------------------

H.frames = {}

local function newFrame(ftype, name, parent)
    local fr = {
        _type = ftype, _name = name, _parent = parent,
        _scripts = {}, _events = {}, _shown = true,
        _text = "", _enabled = true,
    }
    H.frames[#H.frames + 1] = fr

    function fr:GetName() return self._name end
    function fr:GetParent() return self._parent end
    -- AN UNSIZED FRAME ANSWERS 0, LIKE THE CLIENT (8 Nov 2026, the dashboard round): it used to answer 200 x 24, so
    -- a layout that divides the room it has could never meet the "no room yet" it gets before the first layout
    -- pass. _wSet says the addon really gave it a width, which is the only width H.fitsIn will trust.
    function fr:SetSize(w, h) self._w, self._h, self._wSet = w, h, true end
    function fr:SetWidth(w) self._w, self._wSet = w, true end
    function fr:SetHeight(h) self._h = h end
    function fr:GetWidth() return self._w or 0 end
    function fr:GetHeight() return self._h or 0 end
    -- which mouse buttons it listens for (the client clicks a Button with the left one only until told)
    function fr:RegisterForClicks(...) self._clicks = { ... } end
    -- Enough anchor maths to catch a window that WALKS. These used to be flat
    -- constants, so `Relayout` could drop the frame by its own height on every
    -- call and no test could ever see it. A frame anchored to UIParent's
    -- bottom-left really does know where its own top edge is; anything else
    -- keeps the old constants.
    local function anchorToUIParent(self)
        for _, p in ipairs(self._points or {}) do
            if p.rel == _G.UIParent and p.relPoint == "BOTTOMLEFT" then return p end
        end
    end
    function fr:GetTop()
        local p = anchorToUIParent(self)
        if not p then return 600 end
        if p.point == "TOPLEFT" or p.point == "TOPRIGHT" then return p.y end
        if p.point == "BOTTOMLEFT" or p.point == "BOTTOMRIGHT" then return p.y + (self._h or 0) end
        return 600
    end
    function fr:GetLeft()
        local p = anchorToUIParent(self)
        if not p then return 100 end
        if p.point == "TOPLEFT" or p.point == "BOTTOMLEFT" then return p.x end
        return 100
    end
    function fr:GetEffectiveScale() return 1 end
    function fr:GetCenter() return 100, 100 end
    fr.SetPoint = setPoint
    function fr:GetPoints() return self._points or {} end
    function fr:OffsetFor(point)
        for _, p in ipairs(self._points or {}) do
            if p.point == point then return p.x, p.y end
        end
    end
    function fr:ClearAllPoints() self._points = {} self._all = nil end
    function fr:SetAllPoints(rel) self._all = rel or self._parent end
    function fr:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
    function fr:GetNumPoints() return 1 end
    function fr:Show() self._shown = true end
    function fr:Hide() self._shown = false end
    function fr:IsShown() return self._shown end
    function fr:IsVisible()
        if not self._shown then return false end
        local up = self._parent
        while type(up) == "table" and up.IsShown do
            if not up._shown then return false end
            up = up._parent
        end
        return true
    end
    function fr:CreateTexture() local t = newTexture(self); self._regions = self._regions or {}; table.insert(self._regions, t); return t end
    function fr:CreateFontString() local f = newFontString(self); self._regions = self._regions or {}; table.insert(self._regions, f); return f end
    function fr:SetScript(k, fn) self._scripts[k] = fn end
    function fr:GetScript(k) return self._scripts[k] end
    function fr:HookScript(k, fn) self._scripts["hook_" .. k] = fn end
    function fr:RegisterEvent(e) self._events[e] = true end
    function fr:UnregisterAllEvents() self._events = {} end
    function fr:Fire(script, ...) local fn = self._scripts[script]; if fn then return fn(self, ...) end end
    -- a button the client was never told to hear the right button on ignores a right-click (default: LeftButtonUp)
    -- EnableMouse(false): the client never delivers a click to it (21 Nov 2026 - a SetScript("OnClick") replaces
    -- the kit's own enabled check, so only the mouse being off keeps a greyed button from working)
    function fr:Click(button)
        if self._mouse == false then return end
        button = button or "LeftButton"
        if button ~= "LeftButton" and self._type == "Button" then
            local hears = false
            for _, c in ipairs(self._clicks or {}) do
                if c == "AnyUp" or c == "AnyDown" or c:find("^" .. button) then hears = true end
            end
            if not hears then return end
        end
        return self:Fire("OnClick", button)
    end
    function fr:SetEnabled(v) self._enabled = v and true or false end
    function fr:IsEnabled() return self._enabled end
    function fr:EnableMouse(v) self._mouse = v end
    -- re-parent and scale the way the client does: SetParent really moves the frame (GetParent answers the new
    -- one), a frame's own scale starts at 1 and keeps what it was given - so "the page left the window alone" can fail
    function fr:SetParent(p) self._parent = p end
    function fr:SetScale(s)
        if not isnum(s) or s <= 0 then error("SetScale needs a number above 0", 0) end
        self._scale = s
    end
    function fr:GetScale() return self._scale or 1 end
    function fr:SetVerticalScroll(v) self._scroll = v end
    function fr:GetVerticalScroll() return self._scroll or 0 end
    function fr:SetScrollChild(c) self._child = c end

    if ftype == "EditBox" then
        function fr:SetText(v)
            self._text = tostring(v or "")
            local fn = self._scripts.OnTextChanged
            if fn then fn(self, false) end
        end
        function fr:GetText() return self._text end
        function fr:Insert(v) self._text = (self._text or "") .. tostring(v) end
        function fr:HasFocus() return self._focus and true or false end
        function fr:SetFocus() self._focus = true end
        function fr:ClearFocus() self._focus = false end
        function fr:HighlightText() self._highlighted = true end
        function fr:SetCursorPosition() end
        function fr:SetAutoFocus() end
        function fr:SetMaxLetters() end
        function fr:SetNumeric(v) self._numeric = v end
        function fr:SetMultiLine() end
        function fr:SetJustifyH() end
        function fr:SetTextColor(r, g, b, a)
            if not (isnum(r) and isnum(g) and isnum(b)) then
                error("EditBox SetTextColor needs r,g,b numbers", 0)
            end
            self._color = { r, g, b, a or 1 }
        end
        function fr:SetFont(path, size)
            if type(path) ~= "string" or type(size) ~= "number" then error("SetFont needs a path and a size", 0) end
            self._font, self._size = path, size
        end
        function fr:GetFont() return self._font, self._size end
        function fr:SetFontObject(o) self._font = self._font or "Fonts\\FRIZQT__.TTF" end
        -- type into it the way a player would: userInput = true
        function fr:Type(v)
            self._text = tostring(v or "")
            local fn = self._scripts.OnTextChanged
            if fn then fn(self, true) end
        end
    end

    return autoMethods(fr)
end

function _G.CreateFrame(ftype, name, parent, template)
    local f = newFrame(ftype, name, parent, template)
    if name then rawset(_G, name, f) end
    return f
end

--------------------------------------------------------------------
-- globals
--------------------------------------------------------------------

_G.UIParent = newFrame("Frame", "UIParent")
_G.UIParent._w, _G.UIParent._h = 1920, 1080
_G.Minimap  = newFrame("Frame", "Minimap")
_G.UISpecialFrames = {}
_G.StaticPopupDialogs = {}
_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.YES, _G.NO = "Yes", "No"
_G.SOUNDKIT = { TELL_MESSAGE = 3081, MURLOC_AGGRO = 416, RAID_WARNING = 8959,
                AUCTION_WINDOW_OPEN = 5274, MAP_PING = 3175, LEVELUP = 888 }
_G.SlashCmdList = {}

-- Type a line into chat the way the client routes it: walk every SlashCmdList
-- key, read SLASH_<KEY>1, 2, 3 ... and STOP at the first missing number (the
-- client does - a gap hides every alias after it). Match is case-insensitive.
-- Returns the key it reached, or nil when no addon owns the command.
function H.Slash(line)
    local cmd, rest = line:match("^(/%S+)%s*(.-)$")
    if not cmd then return nil end
    cmd = cmd:upper()
    for key, fn in pairs(_G.SlashCmdList) do
        local i = 1
        while _G["SLASH_" .. key .. i] do
            if _G["SLASH_" .. key .. i]:upper() == cmd then
                fn(rest)
                return key, fn
            end
            i = i + 1
        end
    end
    return nil
end

_G.GameTooltip = autoMethods({
    SetOwner = function() end, AddLine = function() end, Show = function() end,
    Hide = function() end, SetText = function() end,
})

_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) H.prints[#H.prints + 1] = msg end }
local realprint = print
_G.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    H.prints[#H.prints + 1] = table.concat(parts, " ")
end
H.say = realprint

_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.tinsert = table.insert
_G.time = os.time
_G.date = os.date      -- the client has date() too
_G.GetServerTime = os.time      -- the client has it on every build; the API answers in it
H.clock = 1000
_G.GetTime = function() return H.clock end
_G.GetCursorPosition = function() return 300, 400 end

_G.PlaySoundFile = function(path, channel)
    if path:find("LevelUp") then return false end
    H.sounds[#H.sounds + 1] = "file:" .. path .. "/" .. tostring(channel)
    return true
end
_G.PlaySound = function(id, channel)
    H.sounds[#H.sounds + 1] = "kit:" .. tostring(id) .. "/" .. tostring(channel)
    return true
end

H.timers = {}
_G.C_Timer = { After = function(delay, fn) H.timers[#H.timers + 1] = { delay = delay, fn = fn } end }
function H.RunTimers()
    local list = H.timers
    H.timers = {}
    for _, t in ipairs(list) do t.fn() end
end

-- A group unit is somebody in H.raid ({ name, class, guild, role, ours }): "raidN" is H.raid[N], and
-- "partyN" is H.raid[N + 1] - the client numbers a party WITHOUT you (party1..4) and a raid WITH you.
function H.Member(unit)
    unit = tostring(unit)
    if unit == "player" then return H.raid[1] end
    local r = unit:match("^raid(%d+)$")
    if r then return H.inRaid and H.raid[tonumber(r)] or nil end
    local p = unit:match("^party(%d+)$")
    if p then return (H.inParty and not H.inRaid) and tonumber(p) <= 4 and H.raid[tonumber(p) + 1] or nil end
    return nil
end
-- FOREVER'S NAMES (measured 18 Oct 2026): UnitName is the FIRST name ("Chain"), GetUnitName(unit, false) the
-- whole one ("Chain Healz"). An H.raid entry's `name` is the whole name; the player's is H.raid[1]'s.
-- KINDER THAN THE CLIENT, KNOWN: the default stand-in "Kumlust" has no surname, so for him the two answers
-- AGREE and a whisper to UnitName("player") passes. Forever has no surname-less players. Any test of a path
-- that names ME (a whisper to myself, my row's `by`) sets H.raid[1] to a whole name first - the test reply
-- buttons whispered the first name for weeks with the suite green (4.0.4). 31 lines of the suite lean on
-- the plain default; flipping it is its own change.
_G.UnitName = function(unit)
    local m = H.Member(unit or "player")
    local whole = m and m.name or "Kumlust"
    return (whole:match("^(%S+)") or whole)
end
-- the client takes (unit, showServerName); the realm never shows here (H.raid names carry none)
_G.GetUnitName = function(unit)
    local m = H.Member(unit or "player")
    return m and m.name or "Kumlust"
end
_G.UnitClass = function(unit)
    local m = H.Member(unit or "player")
    local file = (m and m.class) or "MAGE"
    return file:sub(1, 1) .. file:sub(2):lower(), file
end
-- "NONE" unless the group finder gave them one - the client's answer for a group you made yourself
_G.UnitGroupRolesAssigned = function(unit)
    local m = H.Member(unit)
    return (m and m.role) or "NONE"
end
_G.UnitIsUnit = function(a, b)
    local ma, mb = H.Member(a), H.Member(b)
    return ma ~= nil and ma == mb
end
_G.UnitIsInMyGuild = function(unit)
    local m = H.Member(unit)
    return m ~= nil and (m == H.raid[1] or m.ours == true)
end
H.resting = true
_G.IsResting = function() return H.resting end
_G.UnitLevel = function() return 70 end
-- NO REALM (Forever 1.60.1 Live Update 2, 21 Nov 2026, permanent): "APIs that return realm names or IDs now
-- instead return an empty string or zero in-place of those values. This includes - but is not limited to -
-- GetRealmName, GetRealmID, and C_BattleNet APIs." The mock said "Dreamscythe" and the guild book's key split
-- in the client while the suite stayed green. Empty, like the client.
_G.GetRealmName = function() return "" end
_G.UnitFactionGroup = function() return "Alliance" end
-- nil for a groupmate without a guild (the client's answer), ours for the player and any other unit
-- H.myGuild: this character's guild (nil = none); H.guildLate: in one, but the game has not said which yet
-- (the client answers nil for a few seconds after login). The 4th return, the guild's realm, is "" since
-- 21 Nov 2026 (the same change) - whatever realm the guild is on.
H.myGuild = "The Heathens"
_G.GetGuildInfo = function(unit)
    local m = unit and unit ~= "player" and H.Member(unit)
    if m then return m.guild end
    if not H.myGuild or H.guildLate then return nil end
    return H.myGuild, "Member", 4, ""
end
_G.IsInGuild = function() return H.myGuild ~= nil end
-- the roster: name-realm, rank name, rank index (0 = guild master) - as the client answers
H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
H.RANKS = { [0] = "Guild Master", "Officer", "Veteran", "Raider", "Member" }
-- THE ROSTER IS ONLY KNOWN AFTER THE ROSTER CALL (5 Nov 2026, guildmates on the recruit list). The client
-- answers 0 members until C_GuildInfo.GuildRoster() has asked the server AND the answer has come back
-- (GUILD_ROSTER_UPDATE). The mock used to know every member from the first line, so "a guildmate whispers
-- before the roster is in" was untestable. H.rosterAsked: the call was made; H.RosterArrives(): the server's
-- answer lands and every frame registered for GUILD_ROSTER_UPDATE hears it.
H.rosterAsked, H.rosterIn = false, false
local function rosterKnown() return H.rosterAsked and H.rosterIn end
_G.GetNumGuildMembers = function() return rosterKnown() and #H.guild or 0 end
_G.GetGuildRosterInfo = function(i)
    local m = rosterKnown() and H.guild[i]
    if not m then return nil end
    return m.name, H.RANKS[m.rank] or "Member", m.rank
end
_G.C_GuildInfo = { GuildRoster = function() H.rosterAsked = true end }
function H.RosterArrives()
    if not H.rosterAsked then return false end          -- nobody asked: the server sends nothing
    H.rosterIn = true
    for _, fr in ipairs(H.frames) do
        local fn = fr._events.GUILD_ROSTER_UPDATE and fr._scripts.OnEvent
        if fn then fn(fr, "GUILD_ROSTER_UPDATE") end
    end
    return true
end
_G.CanGuildInvite = function() return true end
_G.GuildInvite = function(n) H.guildInvited = n end
_G.InviteUnit = function(n) H.invited = n end
_G.C_PartyInfo = { InviteUnit = function(n) H.invited = n end }
_G.ChatFrame_OpenChat = function(t) H.chatOpened = t end
_G.StaticPopup_Show = function(n) H.popup = n end
H.filters = {}
_G.ChatFrame_AddMessageEventFilter = function(e, fn) H.filters[e] = fn end

_G.GetChannelList = function()
    return 1, "General - Shattrath City", false,
           2, "Trade - City", false,
           3, "LocalDefense", false,
           4, "LookingForGroup", false,
           5, "GuildRecruitment", false
end
-- id, full name - by name or by number, as the client answers (0 and nothing for a channel you are not in)
H.CHANNELS = { "General - Shattrath City", "Trade - City", "LocalDefense", "LookingForGroup", "GuildRecruitment" }
_G.GetChannelName = function(n)
    local map = { general = 1, trade = 2, localdefense = 3, lookingforgroup = 4, guildrecruitment = 5 }
    local id = tonumber(n) or map[tostring(n):lower()] or 0
    if not H.CHANNELS[id] then return 0 end
    return id, H.CHANNELS[id]
end
_G.SendChatMessage = function(msg, chatType, lang, target)
    H.sent[#H.sent + 1] = { msg = msg, chatType = chatType, target = target }
end

_G.GetPlayerInfoByGUID = function() return "Mage", "MAGE", "Gnome", "Gnome", "Male", "Kumlance", "Dreamscythe" end
_G.RAID_CLASS_COLORS = nil
_G.LOCALIZED_CLASS_NAMES_MALE = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
    PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}
_G.LOCALIZED_CLASS_NAMES_FEMALE = _G.LOCALIZED_CLASS_NAMES_MALE

_G.C_FriendList = {
    SendWho = function(q) H.who[#H.who + 1] = q end,
    SetWhoToUI = function(v) H.whoToUI = v end,
    GetNumWhoResults = function() return 0 end,
    GetWhoInfo = function() return nil end,
}

--------------------------------------------------------------------
-- what LibBiSComm reaches for
--------------------------------------------------------------------

H.wire = {}            -- every addon message this client put on the wire
H.raid = { { name = "Kumlust" } }   -- no surname: kinder than Forever, see UnitName above
H.inRaid = false

_G.C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) H.prefix = p return true end,
    SendAddonMessage = function(prefix, msg, channel)
        H.wire[#H.wire + 1] = { prefix = prefix, msg = msg, channel = channel }
    end,
}
_G.SendAddonMessage = function(prefix, msg, channel)
    H.wire[#H.wire + 1] = { prefix = prefix, msg = msg, channel = channel }
end
_G.RegisterAddonMessagePrefix = function(p) H.prefix = p return true end

_G.IsInRaid = function() return H.inRaid end
_G.IsInGroup = function() return H.inRaid or H.inParty end
_G.GetNumGroupMembers = function() return (H.inRaid or H.inParty) and #H.raid or 0 end
_G.UnitExists = function(unit)
    if unit == "player" then return true end
    return H.Member(unit) ~= nil
end
_G.UnitIsPlayer = function() return true end
_G.UnitPosition = function() return 1000, 1000, 0, 530 end
_G.IsInInstance = function() return false, "none" end
_G.GetInstanceInfo = function() return "Netherstorm", "none", 0, "", 0, 0, false, 530 end
_G.GetZoneText = function() return "Netherstorm" end
_G.GetSubZoneText = function() return "" end
_G.ConfirmSummon = function() H.confirmed = true end
_G.hooksecurefunc = function(name, fn) H.hooked = H.hooked or {}; H.hooked[name] = fn end
_G.GetAddOnMetadata = function(_, key) return key == "Version" and "test" or nil end

--------------------------------------------------------------------
-- loading, with a trap for accidental globals
--------------------------------------------------------------------

local ALLOWED_GLOBALS = {
    Nebbinator = true, NebbinatorDB = true,
    SLASH_NEBBINATOR1 = true, SLASH_NEBBINATOR2 = true, SLASH_NEBBINATOR3 = true,
    SLASH_NEBBINATOR4 = true,
    NebbinatorFrame = true, NebbinatorCopyBox = true,
    BiSMinimapNebbinator = true,     -- the shared minimap button (Libs\BiSTheme\Minimap.lua) names itself
    HARNESS = true, print = true,
    NebbinatorAPI = true,            -- API.lua: the one door other addons use (playbook 5a)
    -- shared, embedded, and global by design
    BiSTheme = true, LibBiSComm = true, SLASH_BISCOMM1 = true,
}

--- The TOC is the truth for what loads and in what order. Every suite reads it
--- rather than keeping its own copy of the list: dev/theme.lua kept one, drifted,
--- and was still loading UI/Pages/Responders.lua a day after the TOC dropped it -
--- a suite testing an addon the client does not run. Same family as landmine 0c.
function H.TOC(root, name)
    local fh = assert(io.open(root .. "/" .. name, "r"))
    local list = {}
    for line in fh:lines() do
        line = line:gsub("\r$", "")
        if line ~= "" and not line:match("^#") then list[#list + 1] = (line:gsub("\\", "/")) end
    end
    fh:close()
    return list
end

function H.Load(root, files)
    local before = {}
    for k in pairs(_G) do before[k] = true end

    local NS = {}
    for _, rel in ipairs(files) do
        local chunk, err = loadfile(root .. "/" .. rel)
        if not chunk then error("load " .. rel .. ": " .. tostring(err), 0) end
        chunk("Nebbinator", NS)
    end

    H.leaked = {}
    for k in pairs(_G) do
        if not before[k] and not ALLOWED_GLOBALS[k] then H.leaked[#H.leaked + 1] = tostring(k) end
    end
    table.sort(H.leaked)
    return NS
end

--------------------------------------------------------------------
-- assertions
--------------------------------------------------------------------

H.pass, H.fail = 0, 0

function H.ok(cond, label, extra)
    if cond then
        H.pass = H.pass + 1
    else
        H.fail = H.fail + 1
        H.say("  FAIL  " .. label .. (extra and ("   [" .. tostring(extra) .. "]") or ""))
    end
end

function H.eq(got, want, label)
    H.ok(got == want, label, "got " .. tostring(got) .. ", want " .. tostring(want))
end

-- compare a recorded paint against a palette colour
function H.isColor(recorded, r, g, b, label)
    if not recorded then return H.ok(false, label, "nothing painted") end
    local near = math.abs(recorded[1] - r) < 0.01
        and math.abs(recorded[2] - g) < 0.01
        and math.abs(recorded[3] - b) < 0.01
    H.ok(near, label, ("painted %.3f,%.3f,%.3f"):format(recorded[1], recorded[2], recorded[3]))
end

--------------------------------------------------------------------
-- does every label FIT its window (6 Oct 2026, ported from BiSTools)
--
-- Arn: "a check for cut offs or overflows that happens often". Every shown
-- label inside a window is measured where it really starts - following what it
-- is pinned to: the window's edge, a frame, a texture, another label - and must
-- end inside the window.
--
-- WIDTH, CALIBRATED ON THE CLIENT, NOT GUESSED: capitals and digits 0.75 px per
-- point ("NEED MATS", BiSCraft, 11 Sep), lowercase 0.55, spaces and punctuation
-- 0.3 (Arn's BiSTools screenshot, 6 Oct). Inline |T..:w:h|t textures take their
-- width, colour escapes none. The mock's own GetStringWidth (0.6 flat) stays as
-- it is: the addon's code trims and sizes by it, and changing it changes what
-- the addon draws.
--
-- A label pinned BOTH left and right, or given a width, is a box: its text must
-- fit the box (the client cuts it with "..." otherwise - a cut-off all the
-- same), and the box must fit the window. Only a box the code ALSO set to word
-- wrap is let off the text measure: that text goes down, not across.
--
-- A frame is followed by its own anchors and width. One that cannot be followed
-- (no width set, one anchor) counts as spanning the window, as BiSTools does.
--------------------------------------------------------------------

function H.realWidth(fs)
    local t, tex = tostring(fs._text or ""), 0
    t = t:gsub("|T[^|]-:(%d+):%d+[^|]*|t", function(w) tex = tex + tonumber(w) return "" end)
    t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local size, widest = fs._size or 9, 0
    -- a newline really breaks the line: the widest line is the width
    for line in (t .. "\n"):gmatch("([^\n]*)\n") do
        local px = 0
        for ch in line:gmatch(".") do
            if ch:match("[%u%d]") then px = px + 0.75 elseif ch:match("%l") then px = px + 0.55 else px = px + 0.3 end
        end
        if px > widest then widest = px end
    end
    return widest * size + tex
end

local function within(r, root)
    local p = r._parent
    while p do
        if p == root then return true end
        p = p._parent
    end
    return false
end

local function shownIn(r, root)
    local p = r._parent
    while p do
        if p._shown == false then return false end
        if p == root then return true end
        p = p._parent
    end
    return false
end

local function ownWidth(r)
    if r._isLabel then return r._w or H.realWidth(r) end
    if r._type then return r._wSet and r._w or nil end
    return r._w
end

-- left edge and width in px from the window's left edge; nil when the chain
-- leaves the window or cannot be followed
local function span(r, root, depth)
    if r == root then return 0, root._w end
    depth = depth or 0
    if not r or depth > 16 or r == _G.UIParent then return nil end
    if r._all then return span(r._all, root, depth + 1) end
    local L, R, C
    for _, p in ipairs(r._points or {}) do
        local rel = p.rel or r._parent
        local rl, rw = span(rel, root, depth + 1)
        if not rl then
            if rel and rel._type and within(rel, root) then rl, rw = 0, root._w else return nil end
        end
        local rp = p.relPoint or p.point
        local ax = rp:find("LEFT") and rl or rp:find("RIGHT") and (rl + rw) or (rl + rw / 2)
        ax = ax + (p.x or 0)
        if p.point:find("LEFT") then L = ax elseif p.point:find("RIGHT") then R = ax else C = ax end
    end
    if L and R then return L, R - L, true end
    local w = ownWidth(r)
    if not w then return nil end
    if L then return L, w elseif R then return R - w, w elseif C then return C - w / 2, w end
    return nil
end

local function plainText(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

H.fitLog = {}
function H.fitsIn(root, what)
    local width, bad, measured = root._w, {}, 0
    for _, fs in ipairs(H.labels) do
        if fs._shown ~= false and fs._text and fs._text ~= "" and shownIn(fs, root) then
            local l, boxW, pinned = span(fs, root)
            if l then
                measured = measured + 1
                local textW = H.realWidth(fs)
                local boxed = pinned or fs._w ~= nil
                local name = plainText(fs._text)
                if boxed and not fs._wrap and textW > boxW + 1 then
                    bad[#bad + 1] = ("%q needs %d px, its box is %d"):format(name, textW, boxW)
                end
                local right = l + (boxed and boxW or textW)
                if l < -1 or right > width + 1 then
                    bad[#bad + 1] = ("%q needs %d px from %d, the window is %d"):format(
                        name, boxed and boxW or textW, l, width)
                end
            end
        end
    end
    H.fitLog[#H.fitLog + 1] = { what = what, measured = measured }
    H.ok(measured > 0, what .. ": the fit check measured something (a check that sees nothing proves nothing)")
    H.ok(#bad == 0, what .. ": every label fits - " .. table.concat(bad, "; "))
    return measured
end

function H.section(name) H.say("\n" .. name) end

function H.report()
    H.say(("\n%d passed, %d failed"):format(H.pass, H.fail))
    if H.fail > 0 then os.exit(1) end
end

return H

-- Nebbinator :: Core/Studio.lua - THE STUDIO'S SHOT LIST (12 Dec 2026).
--
-- Arn: "a level 1 character that always has only our addons on and I click a button and either we do all or only the
-- ones that changed" - fresh pictures for the CurseForge gallery, and Claude sees each window in the real client.
-- BiS Studio (a private addon in _bisdev/studio, never published) runs the list; this file only says WHAT to shoot
-- and how to set each window up. Asked through NebbinatorAPI.StudioShots() (version 3) - the contract is
-- _bisdev/studio/README.md. Loaded last (after the UI it stages); it reaches everything through NS at call time.
--
-- A STAGE IS PRETEND, AND ONLY FOR THE EYES. The studio character is alone and maybe guildless, so the desk, the
-- guild's list, what works and the guild's needs are made up - a made-up guild with made-up recruits. They are
-- SHOWN through a pretend book laid over the live one (ST.Overlay): NS.db answers the pretend desk, list, stats,
-- needs, ad and quick replies first and the real book for everything else. Nothing is copied into the real book:
--   - a real event mid-run still lands there - a new whisper's row, a guildmate's list row (the pretend tables
--     pass a new key through to the real ones), a setting changed (any key the stage does not own);
--   - what the stage itself writes (the page it opened, the filter, a box it painted - ST.ABSORB) stays in the
--     overlay and goes with it.
-- PREVIEW IS ON in the pretend book: nothing a click or a reply does during a stage ever sends - no chat line, no
-- whisper (the header's "preview" slot is left out of the picture). The bell is lent a silent one, the Team page
-- an officer's eyes. Clear() puts the live book back in NS.db, gives back every lent function, puts the window on
-- the page it was on (shut if it was shut) and takes the card down. A stage proves how a window LOOKS, never that a
-- real whisper triggers it.
--
-- Each shot: { id, title, caption, files (what draws it - the PC's "did this change?" check), wait (seconds before
-- the picture), Stage() -> the frame to crop to (or nil, why), Clear() }.

local ADDON, NS = ...

local ST = {}
NS.Studio = ST

ST.WAIT = 2.5

-- the keys the STAGE writes (the page it opens, the desk's filter and boxes): kept in the overlay, never the book
ST.ABSORB = { uiTab = true, bookTab = true, filter = true, customText = true, customEnabled = true, logsUrl = true,
              activeTemplate = true, window = true }

ST.GUILD = "Lanterns of Dusk"            -- made up: never a real guild in a public picture
ST.OFFICER = "Brakka Stonefist"

local function now() return (time and time()) or 0 end
local function inFight() return InCombatLockdown and InCombatLockdown() end

local function classOf(file)
    for _, c in ipairs(NS.CLASSES) do if c.file == file then return c end end
end

--- The pretend book, made fresh each time, never kept. `real` is the live book (the pretend tables of rows pass
--- a NEW key through to it, so a real whisper or a guildmate's row mid-run lands where it always does).
function ST.Book(real)
    local t = now()
    local function msgs(...)
        local out = {}
        for i, text in ipairs({ ... }) do out[i] = { text = text, at = t - 600 + i * 30 } end
        return out
    end
    local rows = {
        ["Kaelra Duskmane"] = { name = "Kaelra Duskmane", status = "new", class = "PRIEST", level = 60, guild = "No guild",
            source = "whisper", note = "", timestamp = t - 90,
            messages = msgs("hi! saw your ad - holy priest, MC attuned, free Tue/Thu evenings") },
        ["Tegan Rivermist"] = { name = "Tegan Rivermist", status = "new", class = "DRUID", level = 60, source = "channel",
            channel = "LookingForGroup", note = "", timestamp = t - 300, messages = msgs("LF raiding guild, resto druid") },
        ["Thrak Bloodhoof"] = { name = "Thrak Bloodhoof", status = "contacted", class = "WARRIOR", level = 60,
            guild = "No guild", source = "whisper", note = "tank, Onyxia attuned", timestamp = t - 1800,
            messages = msgs("still need a prot warrior?", "yes I can do sundays too") },
        ["Zinja Hexbrew"] = { name = "Zinja Hexbrew", status = "invited", class = "SHAMAN", level = 58, source = "whisper",
            note = "", timestamp = t - 3600 * 3, messages = msgs("resto sham here, 58, dinging tonight") },
        ["Morgul Ashveil"] = { name = "Morgul Ashveil", status = "trial", class = "WARLOCK", level = 60, source = "whisper",
            note = "trial raid Thursday", timestamp = t - 3600 * 20, messages = msgs("hi, about the ad") },
        ["Vashti Nightsong"] = { name = "Vashti Nightsong", status = "accepted", class = "MAGE", level = 60,
            source = "whisper", note = "", timestamp = t - 3600 * 30, messages = msgs("ty for the invite!") },
        ["Oruk Stonebrow"] = { name = "Oruk Stonebrow", status = "contacted", class = "ROGUE", level = 60,
            guild = "Ironbark", source = "whisper", note = "", timestamp = t - 3600 * 40, messages = msgs("what days do you raid?") },
        ["Grusk Ironjaw"] = { name = "Grusk Ironjaw", status = "declined", class = "HUNTER", level = 55, source = "whisper",
            note = "wants a pvp guild", timestamp = t - 3600 * 50, messages = msgs("do you do pvp?") },
    }
    local team = {
        ["Thrak Bloodhoof"] = { name = "Thrak Bloodhoof", status = "contacted", by = ST.OFFICER, at = t - 1800,
                                class = "WARRIOR", level = 60, note = "tank, Onyxia attuned" },
        ["Zinja Hexbrew"] = { name = "Zinja Hexbrew", status = "invited", by = "Lune Mistwalker", at = t - 3600 * 3,
                              class = "SHAMAN", level = 58 },
        ["Morgul Ashveil"] = { name = "Morgul Ashveil", status = "trial", by = ST.OFFICER, at = t - 3600 * 20,
                               class = "WARLOCK", level = 60, note = "trial raid Thursday" },
        ["Kaelra Duskmane"] = { name = "Kaelra Duskmane", status = "contacted", by = "Saffi Dawnhoof", at = t - 3600 * 50,
                                class = "PRIEST", level = 60 },
        ["Oruk Stonebrow"] = { name = "Oruk Stonebrow", status = "contacted", by = "Odo Grimtusk", at = t - 3600 * 40,
                               class = "ROGUE", level = 60 },
        ["Vashti Nightsong"] = { name = "Vashti Nightsong", status = "accepted", by = ST.OFFICER, at = t - 3600 * 30,
                                 class = "MAGE", level = 60 },
    }
    local function pass(pretend, realT)
        if type(realT) ~= "table" then return pretend end
        return setmetatable(pretend, { __index = realT, __newindex = realT })
    end
    local needs = {}
    for _, c in ipairs(NS.CLASSES) do
        needs[c.key] = {}
        for _, s in ipairs(c.specs) do needs[c.key][s.key] = 0 end
    end
    needs.priest.holy, needs.shaman.resto, needs.druid.feral, needs.warlock.dps, needs.mage.dps = 2, 1, 1, 1, 1
    local times = {}
    for _, d in ipairs(NS.DAYS) do times[d.key] = "" end
    times.tuesday, times.thursday, times.sunday = "8-11pm", "8-11pm", "7-10pm"
    -- what works: posts over the last days, at several times of day
    local posts = {}
    local plan = {
        { "Trade", "Standard", 2, 3 }, { "LookingForGroup", "Short", 5, 2 }, { "Trade", "Standard", 26, 4 },
        { "General", "Short", 30, 0 }, { "Trade", "Roles only", 50, 2 }, { "LookingForGroup", "Standard", 54, 1 },
        { "General", "Standard", 75, 1 }, { "Trade", "Short", 98, 3 }, { "guild", "Standard", 100, 0 },
        { "LookingForGroup", "Roles only", 122, 2 }, { "Trade", "Standard", 146, 2 }, { "General", "Roles only", 150, 0 },
    }
    for i, p in ipairs(plan) do
        posts[i] = { at = t - p[3] * 3600, where = p[1], tpl = p[2], whispers = p[4], chatType = "CHANNEL", target = 2 }
    end
    local defaults = NS.Defaults()
    return {
        responders = pass(rows, real.responders),
        team = pass(team, real.team),
        scoutSeen = pass({}, real.scoutSeen),
        stats = { posts = posts, whispers = {} },
        needs = needs, needsBy = ST.OFFICER, needsAt = t - 3600 * 5,
        raidTimes = times, guildName = ST.GUILD, discord = "discord.gg/your-link", content = "Molten Core and Onyxia",
        preText = "", postText = "",
        templates = defaults.templates, activeTemplate = 1, customEnabled = false, customText = "",
        quickReplies = defaults.quickReplies,
        logsUrl = "https://fresh.warcraftlogs.com/character/us/your-realm/{name}",
        previewMode = true,                      -- nothing a stage's click or reply does ever sends
    }
end

--- The pretend book laid over the live one: pretend first, then the live book. A write of a key the stage owns
--- (ST.ABSORB) stays here; any other write goes to the live book (a real event's); writing back what was read
--- (the Team list's "keep it a table") does nothing.
function ST.Overlay(real)
    local P = ST.Book(real)
    local o = setmetatable({}, {
        __index = function(_, k)
            local v = P[k]
            if v ~= nil then return v end
            return real[k]
        end,
        __newindex = function(t, k, v)
            if ST.ABSORB[k] then rawset(t, k, v)
            elseif v ~= nil and v == P[k] then return
            else real[k] = v end
        end,
    })
    ST.pretend = P
    return o
end

-- LEND: swap one function for the stage; the first lend keeps the real one, Clear gives it back
local function lend(t, k, fn)
    ST.lent = ST.lent or {}
    for _, l in ipairs(ST.lent) do if l.t == t and l.k == k then t[k] = fn return l.real end end
    local real = t[k]
    ST.lent[#ST.lent + 1] = { t = t, k = k, real = real }
    t[k] = fn
    return real
end

local function pretend()
    if not ST.realDB then ST.realDB = NS.db end
    NS.db = ST.Overlay(ST.realDB)
    if NS.Team then lend(NS.Team, "IsOfficer", function() return true end) end      -- an officer's eyes on the list
    lend(NS.Util, "PlayAlert", function() end)                                       -- the bell keeps quiet
    local paint = lend(NS.UI, "PaintSlots", nil)
    NS.UI.PaintSlots = function(self)                                                -- preview stays out of the picture
        paint(self)
        if self.con then self.con:Set("preview", nil) end
    end
end

--- The window on a page: `tab`, and on the desk `serve` opened up.
local function page(tab, serve)
    if inFight() then return nil, "in a fight" end
    local UI = NS.UI
    if not (UI and UI.Build and type(NS.db) == "table") then return nil, "no window" end
    if not ST.realUI then
        ST.realUI = { shown = UI.frame and UI.frame:IsShown() or false, tab = UI.shown, serving = UI.serving,
                      filter = UI.filter, built = UI.frame ~= nil }
    end
    pretend()
    UI:Build()
    UI.filter = "all"
    UI.serving = serve
    UI:Open(tab)
    if not (UI.frame and UI.frame:IsShown()) then return nil, "the window would not open" end
    return UI.frame
end

--- The party scout's card about a made-up healer without a guild, whom an officer already talked to.
local function scoutCard()
    if inFight() then return nil, "in a fight" end
    if not (NS.Cards and NS.Cards.Scout) then return nil, "no cards" end
    pretend()
    if ST.card then NS.Cards.Hide(ST.card) ST.card = nil end
    local look = { name = "Kaelra Duskmane", class = classOf("PRIEST"), want = "2 Holy Priest", guild = nil, level = 60,
                   prospect = true, by = "Saffi Dawnhoof" }
    ST.card = NS.Cards.Scout(look)
    if not (ST.card and ST.card:IsShown()) then return nil, "the card would not show" end
    return ST.card
end

--- Everything back: the live book, the real functions, the page the window was on (shut if it was shut), the card.
function ST.Clear()
    local UI, u = NS.UI, ST.realUI
    -- the window's page first, while the overlay still takes the stage's own writes (ShowTab stamps uiTab)
    if u and UI and UI.frame then
        UI.serving, UI.filter = u.serving, u.filter
        if u.tab and UI.pages and UI.pages[u.tab] and UI.shown ~= u.tab then UI:ShowTab(u.tab) end
    end
    if ST.realDB then NS.db, ST.realDB = ST.realDB, nil end
    ST.pretend = nil
    if ST.lent then
        for i = #ST.lent, 1, -1 do local l = ST.lent[i] l.t[l.k] = l.real end
        ST.lent = nil
    end
    if ST.card then
        if NS.Cards and NS.Cards.Hide then NS.Cards.Hide(ST.card) end
        ST.card = nil
    end
    if u and UI and UI.frame then
        -- every page painted again from the live book (a page left on pretend rows would show them next time)
        UI:LayoutDesk()
        UI:Refresh()
        if not u.shown then UI.frame:Hide() end
    end
    ST.realUI = nil
end

ST.SHOTS = {
    { id = "desk", title = "The desk",
      caption = "The desk: everyone who answered your ad, one line each, their class already known. Click one to serve them - whisper, invite, send your Discord or a quick reply.",
      files = { "UI/Desk.lua", "UI/SendBar.lua", "UI/Window.lua" }, wait = ST.WAIT,
      Stage = function() return page("Desk", "Kaelra Duskmane") end },
    { id = "team", title = "Recruiting as a guild",
      caption = "The guild's list: every recruit anyone in the guild is talking to, how far along and who is on it, with what the officers say the guild needs.",
      files = { "UI/Pages/Team.lua", "UI/Window.lua" }, wait = ST.WAIT,
      Stage = function() return page("Team") end },
    { id = "recruit", title = "What the guild needs, and the ad",
      caption = "Set the classes and specs you need and your raid times; the ad writes itself from them, ready to post.",
      files = { "UI/Pages/Recruit.lua", "UI/Window.lua" }, wait = ST.WAIT,
      Stage = function() return page("Recruit") end },
    { id = "stats", title = "What works",
      caption = "What works: every post and the whispers it brought - by channel, by ad and by time of day, best first.",
      files = { "UI/Pages/Stats.lua", "UI/Window.lua" }, wait = ST.WAIT,
      Stage = function() return page("Stats") end },
    { id = "scout-card", title = "The party scout",
      caption = "The party scout: group with a class you need who has no guild and a card says ask them - and who in the guild already talked to them.",
      files = { "UI/Cards.lua", "Core/Scout.lua" }, wait = ST.WAIT,
      Stage = scoutCard },
}

--- The list for BiS Studio: copies of the words, the real functions (each Clear is ST.Clear).
function ST.Shots()
    local out = {}
    for _, s in ipairs(ST.SHOTS) do
        local files = {}
        for i, f in ipairs(s.files) do files[i] = f end
        out[#out + 1] = { id = s.id, title = s.title, caption = s.caption, files = files, wait = s.wait,
                          Stage = s.Stage, Clear = ST.Clear }
    end
    return out
end
